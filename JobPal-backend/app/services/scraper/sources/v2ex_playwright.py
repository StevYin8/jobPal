"""
V2EX Job Scraper with Playwright - 使用浏览器自动化抓取

V2EX 酷工作节点特点:
- 使用 Cloudflare，httpx 可能会遇到连接超时
- 使用 Playwright 可以绕过 Cloudflare 限制
- 帖子格式不统一，需要智能解析
- URL: https://www.v2ex.com/go/jobs

注意: V2EX 使用 Cloudflare Email Protection 加密邮箱
需要解码 data-cfemail 属性来还原真实邮箱
"""
import re
import asyncio
from datetime import datetime, timedelta
from typing import List, Optional, Dict, Any
from urllib.parse import urljoin

from loguru import logger
from playwright.async_api import async_playwright, Page
from bs4 import BeautifulSoup

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper
from app.services.prompts import JOB_TITLE_PARSE_PROMPT

# Import cloudflare email decoder from v2ex.py
from app.services.scraper.sources.v2ex import decode_cloudflare_email, decode_cloudflare_emails_in_soup


@register_scraper("v2ex_playwright")
class V2EXPlaywrightScraper(BaseScraper):
    """Scraper for V2EX /go/jobs using Playwright."""
    
    SOURCE_NAME = "v2ex"
    SOURCE_URL = "https://www.v2ex.com"
    JOBS_URL = "https://www.v2ex.com/go/jobs"
    RATE_LIMIT = 3.0  # 更保守的速率限制
    
    # LLM cache to avoid duplicate API calls
    _llm_cache: dict = {}
    
    def __init__(self, proxy_url: Optional[str] = None, headless: bool = True):
        super().__init__(proxy_url)
        self.headless = headless
        self.browser = None
        self.context = None
        self._ssh_tunnel = None
    
    async def _init_browser(self):
        """初始化浏览器"""
        if self.browser is None:
            try:
                playwright = await async_playwright().start()
                
                launch_options = {
                    "headless": self.headless,
                    "args": [
                        "--disable-blink-features=AutomationControlled",
                        "--disable-dev-shm-usage",
                        "--no-sandbox",
                        "--disable-setuid-sandbox",
                        "--disable-gpu",
                    ]
                }
                
                import os
                chrome_paths = [
                    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                    "/Applications/Chromium.app/Contents/MacOS/Chromium",
                ]
                
                browser_launched = False
                
                for chrome_path in chrome_paths:
                    if os.path.exists(chrome_path):
                        try:
                            launch_options["executable_path"] = chrome_path
                            self.browser = await playwright.chromium.launch(**launch_options)
                            logger.info(f"Successfully launched system Chrome from {chrome_path}")
                            browser_launched = True
                            break
                        except Exception as e:
                            logger.warning(f"Failed to launch Chrome from {chrome_path}: {e}")
                
                if not browser_launched:
                    try:
                        if "executable_path" in launch_options:
                            del launch_options["executable_path"]
                        self.browser = await playwright.chromium.launch(**launch_options)
                        logger.info("Successfully launched Playwright Chromium")
                        browser_launched = True
                    except Exception as e:
                        logger.error(f"Failed to launch Playwright Chromium: {e}")
                
                if not browser_launched:
                    raise Exception(
                        "Failed to initialize browser. Please try:\n"
                        "1. Install Google Chrome from https://www.google.com/chrome/\n"
                        "2. Or run: playwright install chromium --force"
                    )
                
                self.context = await self.browser.new_context(
                    user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                    viewport={"width": 1920, "height": 1080},
                    locale='zh-CN',
                )
                
            except Exception as e:
                logger.error(f"Failed to initialize browser: {e}")
                raise
    
    def _get_db_connection(self):
        """获取直接的 pymysql 连接"""
        try:
            import pymysql
            from app.config import get_settings
            
            settings = get_settings()
            url = settings.db_url.replace("mysql+pymysql://", "")
            user_pass, host_db = url.split("@")
            user, password = user_pass.split(":", 1)
            password = password.replace("%40", "@")
            host_port, database = host_db.split("/", 1)
            if ":" in host_port:
                host, port = host_port.split(":")
                port = int(port)
            else:
                host = host_port
                port = 3306
            
            connect_host = host
            connect_port = port
            
            if settings.use_ssh_tunnel:
                if self._ssh_tunnel is None or not self._ssh_tunnel.is_active:
                    try:
                        from sshtunnel import SSHTunnelForwarder
                        
                        logger.info(f"Creating SSH tunnel to {settings.ssh_host}:{settings.ssh_port}...")
                        self._ssh_tunnel = SSHTunnelForwarder(
                            (settings.ssh_host, settings.ssh_port),
                            ssh_username=settings.ssh_user,
                            ssh_pkey=settings.ssh_pkey,
                            ssh_private_key_password=settings.ssh_passphrase,
                            remote_bind_address=(host, port),
                            local_bind_address=('127.0.0.1', 0)
                        )
                        self._ssh_tunnel.start()
                        logger.info(f"SSH tunnel established, local port: {self._ssh_tunnel.local_bind_port}")
                    except Exception as e:
                        logger.error(f"Failed to create SSH tunnel: {e}")
                        return None
                
                connect_host = '127.0.0.1'
                connect_port = self._ssh_tunnel.local_bind_port
            
            conn = pymysql.connect(
                host=connect_host,
                port=connect_port,
                user=user,
                password=password,
                database=database,
                charset='utf8mb4',
                connect_timeout=10,
                read_timeout=30,
                write_timeout=30,
                autocommit=True
            )
            return conn
        except Exception as e:
            logger.warning(f"Failed to create direct DB connection: {e}")
            return None
    
    def _check_url_exists(self, url: str) -> bool:
        """检查 URL 是否已存在于数据库中"""
        import hashlib
        
        conn = None
        try:
            conn = self._get_db_connection()
            if conn is None:
                return False
            
            url_hash = hashlib.md5(url.encode('utf-8')).hexdigest()
            
            with conn.cursor() as cursor:
                cursor.execute(
                    "SELECT 1 FROM jobs WHERE url_hash = %s LIMIT 1",
                    (url_hash,)
                )
                result = cursor.fetchone()
                return result is not None
                
        except Exception as e:
            logger.warning(f"Error checking URL existence: {e}")
            return False
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass
    
    async def close(self):
        """关闭浏览器和 SSH 隧道"""
        if self.context:
            try:
                await self.context.close()
            except:
                pass
            self.context = None
        
        if self.browser:
            try:
                await self.browser.close()
            except:
                pass
            self.browser = None
        
        if self._ssh_tunnel:
            try:
                self._ssh_tunnel.stop()
            except:
                pass
            self._ssh_tunnel = None
    
    async def fetch_job_list(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3,
        fetch_detail: bool = True,
        check_duplicate: bool = True,
    ) -> List[JobItem]:
        """
        使用 Playwright 抓取 V2EX 招聘列表
        
        Args:
            keyword: 搜索关键词
            city: 城市筛选
            page: 页码
            max_retries: 最大重试次数
            fetch_detail: 是否进入详情页深度解析
            check_duplicate: 是否检查重复
        
        Returns:
            JobItem 列表
        """
        jobs = []
        url = f"{self.JOBS_URL}?p={page}"
        
        for attempt in range(max_retries):
            try:
                await self._init_browser()
                
                browser_page = await self.context.new_page()
                
                try:
                    logger.info(f"Fetching V2EX page {page}: {url} (attempt {attempt + 1}/{max_retries})")
                    
                    # 设置较长的超时时间
                    await browser_page.goto(url, timeout=60000, wait_until="domcontentloaded")
                    
                    # 等待内容加载
                    await browser_page.wait_for_selector("div.cell", timeout=30000)
                    
                    # 获取页面 HTML
                    html = await browser_page.content()
                    soup = BeautifulSoup(html, "lxml")
                    
                    # 解析帖子列表
                    items = soup.select("div.cell[class*='t_']")
                    
                    if not items:
                        alt_items = soup.select("div.cell.item")
                        all_cells = soup.select("div.cell")
                        logger.warning(f"Primary selector found 0 items. Alternatives: 'div.cell.item'={len(alt_items)}, 'div.cell'={len(all_cells)}")
                    else:
                        logger.info(f"Found {len(items)} items on V2EX page {page}")
                    
                    for item in items:
                        try:
                            job = self._parse_list_item(item)
                            if job:
                                # 检查重复
                                if check_duplicate and self._check_url_exists(job.url):
                                    logger.debug(f"Skipping duplicate: {job.title[:30]}...")
                                    continue
                                
                                # 应用过滤器
                                if keyword and keyword.lower() not in job.title.lower():
                                    continue
                                if city and job.city and city not in job.city:
                                    continue
                                
                                # 深度解析
                                if fetch_detail:
                                    detail_job = await self._fetch_detail_with_playwright(browser_page, job.url)
                                    if detail_job:
                                        job = detail_job
                                
                                jobs.append(job)
                        except Exception as e:
                            logger.warning(f"Failed to parse V2EX item: {e}")
                            continue
                    
                    logger.info(f"Found {len(jobs)} jobs on V2EX page {page}")
                    break  # 成功，跳出重试循环
                    
                finally:
                    await browser_page.close()
                    
            except Exception as e:
                logger.error(f"Error fetching V2EX page {page} (attempt {attempt + 1}/{max_retries}): {e}")
                if attempt < max_retries - 1:
                    wait_time = (attempt + 1) * 5
                    logger.info(f"Retrying in {wait_time} seconds...")
                    await asyncio.sleep(wait_time)
                else:
                    logger.error(f"Failed to fetch V2EX page {page} after {max_retries} attempts")
        
        return jobs
    
    async def _fetch_detail_with_playwright(self, browser_page: Page, job_url: str) -> Optional[JobItem]:
        """使用 Playwright 获取职位详情"""
        try:
            logger.debug(f"Fetching V2EX job detail: {job_url}")
            
            await browser_page.goto(job_url, timeout=30000, wait_until="domcontentloaded")
            await browser_page.wait_for_selector("div.topic_content", timeout=10000)
            
            html = await browser_page.content()
            soup = BeautifulSoup(html, "lxml")
            
            # 解码 Cloudflare 保护的邮箱
            decode_cloudflare_emails_in_soup(soup)
            
            # 获取标题
            title_tag = soup.select_one("h1")
            if not title_tag:
                return None
            raw_title = title_tag.get_text(strip=True)
            
            # 获取内容
            content_tag = soup.select_one("div.topic_content")
            description = ""
            if content_tag:
                description = content_tag.get_text(separator="\n", strip=True)
            
            # 获取作者
            author_tag = soup.select_one("div.header small a")
            author = author_tag.get_text(strip=True) if author_tag else None
            
            # 获取发布时间
            time_tag = soup.select_one("div.header small span")
            pub_date = None
            if time_tag:
                time_text = time_tag.get("title", "")
                try:
                    if time_text:
                        pub_date_aware = datetime.fromisoformat(time_text.replace(" +08:00", "+08:00"))
                        if pub_date_aware.tzinfo:
                            pub_date = pub_date_aware.astimezone().replace(tzinfo=None)
                        else:
                            pub_date = pub_date_aware
                except Exception:
                    pass
            
            # 解析标题
            parsed = self._parse_title(raw_title)
            
            # 提取技能
            skills = self.extract_skills(description)
            
            # 提取 source_id
            source_id = None
            id_match = re.search(r'/t/(\d+)', job_url)
            if id_match:
                source_id = id_match.group(1)
            
            # 提取联系方式
            contact_email = self._extract_email(description)
            contact_wechat = self._extract_wechat(description)
            
            # 判断远程
            is_remote = parsed["is_remote"] or "远程" in description or "remote" in description.lower()
            if any(kw in description for kw in ["不能远程", "不支持远程", "非远程", "no remote", "onsite only"]):
                is_remote = False
            
            await asyncio.sleep(2)  # 速率限制
            
            return JobItem(
                title=parsed["title"],
                raw_title=raw_title,
                company=parsed["company"] or self._extract_company_from_content(description) or "未知公司",
                url=job_url,
                source=self.SOURCE_NAME,
                city=parsed["city"] or self._extract_city_from_content(description),
                salary_min=parsed["salary_min"],
                salary_max=parsed["salary_max"],
                salary_raw=parsed["salary_raw"],
                description=description,
                is_remote=is_remote,
                remote_type=parsed.get("remote_type"),
                tags=parsed.get("tags", []),
                skills=skills,
                experience_required=parsed.get("experience"),
                source_id=source_id,
                publisher_name=author,
                pub_date=pub_date,
                contact_email=contact_email,
                contact_wechat=contact_wechat,
            )
            
        except Exception as e:
            logger.error(f"Error fetching V2EX detail {job_url}: {e}")
            return None
    
    def _parse_list_item(self, item) -> Optional[JobItem]:
        """解析列表页中的单个帖子"""
        title_tag = item.select_one("span.item_title a")
        if not title_tag:
            return None
        
        raw_title = title_tag.get_text(strip=True)
        
        # 过滤非招聘帖
        non_job_keywords = [
            "已读不回", "患者集中营", "吐槽", "讨论", "分享", "求助", "请问",
            "面经", "offer", "比较", "选择", "纠结", "建议", "咨询",
            "离职", "裁员", "被裁", "失业", "待业"
        ]
        title_lower = raw_title.lower()
        if any(kw in title_lower or kw in raw_title for kw in non_job_keywords):
            return None
        
        url = urljoin(self.SOURCE_URL, title_tag.get("href", ""))
        
        source_id = None
        id_match = re.search(r'/t/(\d+)', url)
        if id_match:
            source_id = id_match.group(1)
        
        author_tag = item.select_one("span.topic_info strong a")
        author = author_tag.get_text(strip=True) if author_tag else None
        
        pub_date = self._parse_time(item)
        parsed = self._parse_title(raw_title)
        skills_from_title = self.extract_skills(raw_title)
        
        return JobItem(
            title=parsed["title"],
            raw_title=raw_title,
            company=parsed["company"] or "未知公司",
            url=url,
            source=self.SOURCE_NAME,
            city=parsed["city"],
            salary_min=parsed["salary_min"],
            salary_max=parsed["salary_max"],
            salary_raw=parsed["salary_raw"],
            is_remote=parsed["is_remote"],
            remote_type=parsed.get("remote_type"),
            tags=parsed["tags"],
            skills=skills_from_title,
            experience_required=parsed.get("experience"),
            source_id=source_id,
            publisher_name=author,
            pub_date=pub_date,
        )
    
    def _parse_time(self, item) -> Optional[datetime]:
        """解析相对时间"""
        time_tag = item.select_one("span.topic_info span")
        if not time_tag:
            return None
        
        time_text = time_tag.get_text(strip=True)
        now = datetime.utcnow()
        
        if "分钟前" in time_text:
            match = re.search(r'(\d+)\s*分钟前', time_text)
            if match:
                return now - timedelta(minutes=int(match.group(1)))
        elif "小时前" in time_text:
            match = re.search(r'(\d+)\s*小时前', time_text)
            if match:
                return now - timedelta(hours=int(match.group(1)))
        elif "天前" in time_text:
            match = re.search(r'(\d+)\s*天前', time_text)
            if match:
                return now - timedelta(days=int(match.group(1)))
        elif "刚刚" in time_text:
            return now
        
        return None
    
    def _parse_title(self, title: str) -> dict:
        """解析标题提取结构化信息"""
        result = {
            "title": title,
            "company": None,
            "city": None,
            "salary_min": None,
            "salary_max": None,
            "salary_raw": None,
            "is_remote": False,
            "remote_type": None,
            "tags": [],
            "experience": None,
        }
        
        title_lower = title.lower()
        
        # 检查远程
        remote_keywords = ["远程", "remote", "居家", "在家", "全球", "不限地点", "wfh", "work from home"]
        not_remote_keywords = ["不能远程", "不支持远程", "非远程", "no remote", "onsite only"]
        
        is_not_remote = any(kw in title_lower for kw in not_remote_keywords)
        
        if not is_not_remote:
            for kw in remote_keywords:
                if kw in title_lower:
                    result["is_remote"] = True
                    result["remote_type"] = "远程"
                    break
        
        # 提取城市
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
                  "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海",
                  "香港", "台北", "新加坡", "东京"]
        for city in cities:
            if city in title:
                result["city"] = city
                break
        
        # 提取薪资
        salary_patterns = [
            r'(\d+)[kK]?\s*[-~至到]\s*(\d+)\s*[kK]',
            r'(\d+)\s*[kK]\s*[-~至到]\s*(\d+)\s*[kK]',
            r'薪[资酬]?\s*[:：]?\s*(\d+)\s*[-~至到]\s*(\d+)',
            r'(\d+)\s*[-~至到]\s*(\d+)\s*万',
        ]
        
        for pattern in salary_patterns:
            match = re.search(pattern, title)
            if match:
                num1, num2 = int(match.group(1)), int(match.group(2))
                if '万' in match.group(0) or 'w' in match.group(0).lower():
                    result["salary_min"] = num1 * 10000
                    result["salary_max"] = num2 * 10000
                elif num1 < 100 and num2 < 100:
                    result["salary_min"] = num1 * 1000
                    result["salary_max"] = num2 * 1000
                else:
                    result["salary_min"] = num1
                    result["salary_max"] = num2
                result["salary_raw"] = match.group(0)
                break
        
        # 提取技能作为标签
        skills = self.extract_skills(title)
        if skills:
            result["tags"] = skills[:5]
        
        # 提取公司名
        bracket_match = re.search(r'[\[【]([^\]】]{2,20})[\]】]', title)
        if bracket_match:
            potential_company = bracket_match.group(1).strip()
            if self._is_valid_company(potential_company):
                result["company"] = potential_company
        
        # 清理标题
        clean_title = self._clean_job_title(title, result["company"])
        if clean_title:
            result["title"] = clean_title
        
        return result
    
    def _is_valid_company(self, name: str) -> bool:
        """验证公司名是否有效"""
        if not name or len(name) < 2:
            return False
        
        skip_words = ["招聘", "工程师", "开发", "设计师", "远程", "兼职", "实习", "北京", "上海", "深圳", "广州", "杭州"]
        if any(word in name for word in skip_words):
            return False
        
        return True
    
    def _clean_job_title(self, title: str, company: Optional[str] = None) -> str:
        """清理职位标题"""
        cleaned = title
        
        # 移除括号内容
        cleaned = re.sub(r'^[\[【][^\]】]+[\]】]\s*', '', cleaned)
        
        # 移除公司名
        if company and company in cleaned:
            cleaned = cleaned.replace(company, '').strip()
        
        # 移除城市
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州"]
        for city in cities:
            if cleaned.startswith(city):
                cleaned = cleaned[len(city):].strip()
                cleaned = re.sub(r'^[-—]\s*', '', cleaned)
                break
        
        # 移除招聘关键词
        cleaned = re.sub(r'^(?:招聘|诚聘|急招|内推|招)\s*[：:,，]?\s*', '', cleaned)
        
        # 清理多余空格
        cleaned = re.sub(r'\s+', ' ', cleaned).strip()
        
        if len(cleaned) < 2:
            return title
        
        return cleaned
    
    def _extract_email(self, text: str) -> Optional[str]:
        """从文本中提取邮箱"""
        email_pattern = r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'
        match = re.search(email_pattern, text)
        return match.group(0) if match else None
    
    def _extract_wechat(self, text: str) -> Optional[str]:
        """从文本中提取微信号"""
        patterns = [
            r'微信[号：:\s]*([a-zA-Z0-9_-]{5,20})',
            r'wechat[：:\s]*([a-zA-Z0-9_-]{5,20})',
            r'wx[：:\s]*([a-zA-Z0-9_-]{5,20})',
        ]
        for pattern in patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                return match.group(1)
        return None
    
    def _extract_company_from_content(self, content: str) -> Optional[str]:
        """从内容中提取公司名"""
        patterns = [
            r'公司[名称]*[：:∶]\s*([^\n,，。 ]+)',
            r'我们是\s*[「『""]([^」』""]+)[」』""]',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, content[:1000])
            if match:
                company = match.group(1).strip()
                if 2 <= len(company) <= 30:
                    return company
        
        return None
    
    def _extract_city_from_content(self, content: str) -> Optional[str]:
        """从内容中提取城市"""
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州"]
        
        patterns = [
            r'工作地[点址][：:]\s*([^\n,，]+)',
            r'地[点址][：:]\s*([^\n,，]+)',
            r'坐标[：:]\s*([^\n,，]+)',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, content)
            if match:
                location = match.group(1)
                for city in cities:
                    if city in location:
                        return city
        
        for city in cities:
            if city in content[:500]:
                return city
        
        return None
    
    async def fetch_all_jobs_with_details(
        self,
        max_pages: int = 10,
        days_limit: int = 30,
        save_to_db: bool = False,
        batch_size: int = 10
    ) -> List[JobItem]:
        """
        完整爬取流程
        
        Args:
            max_pages: 最大爬取页数
            days_limit: 只抓取最近N天的职位
            save_to_db: 是否保存到数据库
            batch_size: 批量写入大小
        
        Returns:
            List of JobItem
        """
        all_jobs = []
        cutoff_date = datetime.utcnow() - timedelta(days=days_limit)
        
        logger.info(f"Starting V2EX Playwright scrape: max_pages={max_pages}, days_limit={days_limit}")
        
        for page in range(1, max_pages + 1):
            logger.info(f"Fetching V2EX page {page}/{max_pages}")
            
            try:
                jobs = await self.fetch_job_list(
                    page=page,
                    fetch_detail=True,
                    check_duplicate=True,
                )
                
                if not jobs:
                    logger.info(f"No more jobs on page {page}, stopping")
                    break
                
                # 过滤旧帖子
                new_jobs = []
                for job in jobs:
                    if job.pub_date:
                        pub_date_naive = job.pub_date
                        if pub_date_naive.tzinfo is not None:
                            pub_date_naive = pub_date_naive.replace(tzinfo=None)
                        
                        if pub_date_naive < cutoff_date:
                            continue
                    new_jobs.append(job)
                
                all_jobs.extend(new_jobs)
                logger.info(f"Page {page}: {len(new_jobs)} jobs added (total: {len(all_jobs)})")
                
                # 批量保存
                if save_to_db and len(all_jobs) >= batch_size:
                    saved = await self.save_jobs_to_db(all_jobs[-batch_size:])
                    logger.info(f"Batch saved: {saved} jobs")
                
            except Exception as e:
                logger.error(f"Error on page {page}: {e}")
                continue
            
            await asyncio.sleep(3)  # 页面间隔
        
        # 保存剩余
        if save_to_db and all_jobs:
            saved = await self.save_jobs_to_db(all_jobs)
            logger.info(f"Final save: {saved} jobs")
        
        logger.info(f"V2EX Playwright scrape completed: {len(all_jobs)} jobs")
        return all_jobs
    
    async def save_jobs_to_db(self, jobs: List[JobItem]) -> int:
        """保存职位到数据库"""
        import hashlib
        import json
        
        if not jobs:
            return 0
        
        saved = 0
        max_retries = 3
        
        for job in jobs:
            for attempt in range(max_retries):
                conn = None
                try:
                    conn = self._get_db_connection()
                    if conn is None:
                        logger.warning(f"Failed to get DB connection for job: {job.title[:30]}...")
                        break
                    
                    with conn.cursor() as cursor:
                        # 检查是否已存在
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        cursor.execute(
                            "SELECT 1 FROM jobs WHERE url_hash = %s LIMIT 1",
                            (url_hash,)
                        )
                        if cursor.fetchone():
                            logger.debug(f"Job already exists: {job.source_id}")
                            break
                        
                        # 准备数据
                        city_json = json.dumps([job.city], ensure_ascii=False) if job.city else None
                        tags_json = json.dumps(job.tags, ensure_ascii=False) if job.tags else None
                        skills_json = json.dumps(job.skills, ensure_ascii=False) if job.skills else None
                        
                        # 插入
                        insert_sql = """
                            INSERT INTO jobs (
                                title, company, url, url_hash, source, source_id,
                                city, salary_min, salary_max, salary_raw,
                                description, is_remote, job_type,
                                tags, skills, experience_required,
                                publisher_name, pub_date,
                                contact_email, contact_wechat
                            ) VALUES (
                                %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, %s,
                                %s, %s, %s,
                                %s, %s, %s,
                                %s, %s,
                                %s, %s
                            )
                        """
                        cursor.execute(insert_sql, (
                            job.title, job.company, job.url, url_hash, job.source, job.source_id,
                            city_json, job.salary_min, job.salary_max, job.salary_raw,
                            job.description, 1 if job.is_remote else 0, job.job_type or 'full-time',
                            tags_json, skills_json, job.experience_required,
                            job.publisher_name, job.pub_date,
                            job.contact_email, job.contact_wechat,
                        ))
                        conn.commit()
                        saved += 1
                        logger.info(f"Saved: {job.title[:40]}... (total: {saved})")
                        break
                        
                except Exception as e:
                    if conn:
                        try:
                            conn.rollback()
                        except:
                            pass
                    
                    if attempt < max_retries - 1:
                        logger.warning(f"Error saving job (attempt {attempt + 1}): {e}")
                        await asyncio.sleep(1)
                    else:
                        logger.error(f"Failed to save job after {max_retries} attempts: {e}")
                    
                finally:
                    if conn:
                        try:
                            conn.close()
                        except:
                            pass
        
        return saved










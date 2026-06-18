"""
V2EX Job Scraper - Scrapes job listings from V2EX /go/jobs node.

V2EX 酷工作节点特点:
- 反爬机制较弱，不需要代理也能爬
- 帖子格式不统一，需要智能解析
- 主要是程序员职位，质量较高
- URL: https://www.v2ex.com/go/jobs

注意: V2EX 使用 Cloudflare，邮箱会被 Cloudflare Email Protection 加密
需要解码 data-cfemail 属性来还原真实邮箱
"""
import re
import asyncio
from datetime import datetime, timedelta
from typing import List, Optional
from urllib.parse import urljoin

import httpx
from bs4 import BeautifulSoup
from loguru import logger

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper
from app.services.prompts import JOB_TITLE_PARSE_PROMPT


def decode_cloudflare_email(encoded: str) -> Optional[str]:
    """
    解码 Cloudflare Email Protection 加密的邮箱。
    
    Cloudflare 使用 XOR 加密邮箱，加密后的值存储在 data-cfemail 属性中。
    解码方法：第一个字节是 XOR key，后续字节与 key 异或得到原始字符。
    
    Args:
        encoded: data-cfemail 属性值，如 "4420366a373021283e2136042921202d27212a30262520212a6a272b29"
    
    Returns:
        解码后的邮箱地址，如 "example@gmail.com"
    """
    try:
        if not encoded or len(encoded) < 4:
            return None
        # 第一个字节是 XOR key
        key = int(encoded[:2], 16)
        # 后续字节与 key 异或
        email = ''.join(
            chr(int(encoded[i:i+2], 16) ^ key) 
            for i in range(2, len(encoded), 2)
        )
        # 验证结果看起来像邮箱
        if '@' in email and '.' in email:
            return email
        return None
    except (ValueError, IndexError) as e:
        logger.debug(f"Failed to decode Cloudflare email: {encoded}, error: {e}")
        return None


def decode_cloudflare_emails_in_soup(soup: BeautifulSoup) -> None:
    """
    在 BeautifulSoup 对象中解码所有 Cloudflare 保护的邮箱。
    
    Cloudflare 会将邮箱替换为以下两种形式：
    1. <a class="__cf_email__" data-cfemail="xxx">[email protected]</a>
    2. <a href="/cdn-cgi/l/email-protection#xxx"><span class="__cf_email__" data-cfemail="xxx">[email protected]</span></a>
    
    此函数会找到所有这样的元素，解码邮箱，并替换元素内容。
    
    Args:
        soup: BeautifulSoup 对象，会被原地修改
    """
    # 方法1: 查找所有带 data-cfemail 属性的元素（包括 a 和 span）
    cf_elements = soup.select('[data-cfemail]')
    
    for elem in cf_elements:
        encoded = elem.get('data-cfemail', '')
        decoded = decode_cloudflare_email(encoded)
        if decoded:
            logger.debug(f"Decoded Cloudflare email: [email protected] -> {decoded}")
            # 替换元素内容为解码后的邮箱
            elem.string = decoded
            # 移除 Cloudflare 相关属性
            if 'data-cfemail' in elem.attrs:
                del elem['data-cfemail']
            if 'class' in elem.attrs:
                elem['class'] = [c for c in elem.get('class', []) if c != '__cf_email__']
    
    # 方法2: 处理包含 /cdn-cgi/l/email-protection 的链接
    # 这些链接的 href 中包含加密的邮箱
    cf_links = soup.select('a[href*="/cdn-cgi/l/email-protection"]')
    
    for link in cf_links:
        href = link.get('href', '')
        # 从 href 中提取加密的邮箱
        # 格式: /cdn-cgi/l/email-protection#xxx
        if '#' in href:
            encoded = href.split('#')[-1]
            decoded = decode_cloudflare_email(encoded)
            if decoded:
                logger.debug(f"Decoded Cloudflare email from href: {encoded[:20]}... -> {decoded}")
                # 替换链接内容
                link.string = decoded
                link['href'] = f'mailto:{decoded}'


@register_scraper("v2ex")
class V2EXScraper(BaseScraper):
    """Scraper for V2EX /go/jobs node."""
    
    SOURCE_NAME = "v2ex"
    SOURCE_URL = "https://www.v2ex.com"
    RATE_LIMIT = 0.3  # Be nice to V2EX, 1 request per 3+ seconds (slower to avoid rate limiting)
    
    # V2EX specific URLs
    JOBS_URL = "https://www.v2ex.com/go/jobs"
    
    def __init__(self, proxy_url: Optional[str] = None):
        super().__init__(proxy_url)
        self.headers = {
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
            "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
            "Referer": "https://www.v2ex.com/",
        }
        self._ssh_tunnel = None  # SSH 隧道对象
    
    def _get_db_connection(self):
        """
        获取直接的 pymysql 连接（绕过 SQLAlchemy 连接池，避免长时间操作时连接断开）
        
        支持 SSH 隧道连接（本地开发时使用）
        
        Returns:
            pymysql connection 或 None
        """
        try:
            import pymysql
            from app.config import get_settings
            
            settings = get_settings()
            # Parse connection string: mysql+pymysql://user:pass@host:port/database
            url = settings.db_url.replace("mysql+pymysql://", "")
            user_pass, host_db = url.split("@")
            user, password = user_pass.split(":", 1)
            password = password.replace("%40", "@")  # URL-encoded @
            host_port, database = host_db.split("/", 1)
            if ":" in host_port:
                host, port = host_port.split(":")
                port = int(port)
            else:
                host = host_port
                port = 3306
            
            # 检查是否需要 SSH 隧道
            connect_host = host
            connect_port = port
            
            if settings.use_ssh_tunnel:
                # 使用 SSH 隧道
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
                            local_bind_address=('127.0.0.1', 0)  # 自动选择可用端口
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
    
    def _close_ssh_tunnel(self):
        """关闭 SSH 隧道"""
        if self._ssh_tunnel is not None:
            try:
                self._ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except Exception as e:
                logger.warning(f"Error closing SSH tunnel: {e}")
            self._ssh_tunnel = None
    
    async def close(self):
        """关闭资源和 SSH 隧道"""
        self._close_ssh_tunnel()
    
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3
    ) -> List[JobItem]:
        """
        Fetch job list from V2EX /go/jobs node.
        
        Note: V2EX doesn't support keyword/city filtering in URL,
        we fetch all and filter locally if needed.
        """
        url = f"{self.JOBS_URL}?p={page}"
        jobs = []
        
        for attempt in range(max_retries):
            try:
                async with httpx.AsyncClient(
                    headers=self.headers,
                    proxies=self.proxy_url,
                    timeout=30.0,
                    follow_redirects=True,
                    verify=False  # Disable SSL verification for LibreSSL compatibility
                ) as client:
                    logger.info(f"Fetching V2EX jobs page {page}: {url} (attempt {attempt + 1}/{max_retries})")
                    response = await client.get(url)
                    response.raise_for_status()
                    
                    # Log response status for debugging
                    logger.debug(f"V2EX response status: {response.status_code}, content length: {len(response.text)}")
                    
                    soup = BeautifulSoup(response.text, "lxml")
                    
                    # Find all job topic items
                    # V2EX structure: <div class="cell from_xxx t_xxx"> contains <span class="item_title">
                    items = soup.select("div.cell[class*='t_']")
                    
                    # Log selector results for debugging
                    if not items:
                        # Try alternative selectors
                        alt_items = soup.select("div.cell.item")
                        all_cells = soup.select("div.cell")
                        logger.warning(f"Primary selector 'div.cell[class*=\"t_\"]' found 0 items. "
                                       f"Alternatives: 'div.cell.item'={len(alt_items)}, 'div.cell'={len(all_cells)}")
                        # Check if page has expected structure
                        page_title = soup.select_one("title")
                        logger.warning(f"Page title: {page_title.get_text() if page_title else 'N/A'}")
                    else:
                        logger.debug(f"Found {len(items)} items with selector 'div.cell[class*=\"t_\"]'")
                    
                    for item in items:
                        try:
                            job = self._parse_list_item(item)
                            if job:
                                # Apply filters if specified
                                if keyword and keyword.lower() not in job.title.lower():
                                    continue
                                if city and job.city and city not in job.city:
                                    continue
                                jobs.append(job)
                        except Exception as e:
                            logger.warning(f"Failed to parse V2EX item: {e}")
                            continue
                    
                    logger.info(f"Found {len(jobs)} jobs on V2EX page {page}")
                    
                    # Rate limiting - increased to avoid connection errors
                    await asyncio.sleep(3.0)  # 3 seconds between requests
                    
                    # Success, break retry loop
                    break
                    
            except httpx.HTTPError as e:
                error_detail = f"{type(e).__name__}: {e}"
                if hasattr(e, 'response') and e.response is not None:
                    error_detail += f" (status={e.response.status_code})"
                logger.error(f"HTTP error fetching V2EX page {page} (attempt {attempt + 1}/{max_retries}): {error_detail}")
                if attempt < max_retries - 1:
                    wait_time = (attempt + 1) * 5  # 5s, 10s, 15s
                    logger.info(f"Retrying in {wait_time} seconds...")
                    await asyncio.sleep(wait_time)
                else:
                    logger.error(f"Failed to fetch V2EX page {page} after {max_retries} attempts")
            except Exception as e:
                logger.error(f"Error fetching V2EX page {page} (attempt {attempt + 1}/{max_retries}): {e}", exc_info=True)
                if attempt < max_retries - 1:
                    wait_time = (attempt + 1) * 5
                    logger.info(f"Retrying in {wait_time} seconds...")
                    await asyncio.sleep(wait_time)
                else:
                    logger.error(f"Failed to fetch V2EX page {page} after {max_retries} attempts")
        
        # Deduplicate by content fingerprint (title + company + city)
        jobs = self._deduplicate_jobs(jobs)
        
        return jobs
    
    def _parse_list_item(self, item) -> Optional[JobItem]:
        """Parse a single job item from the list page."""
        # Get title and URL
        title_tag = item.select_one("span.item_title a")
        if not title_tag:
            return None
        
        raw_title = title_tag.get_text(strip=True)
        
        # Filter out non-job posts
        non_job_keywords = [
            "已读不回", "患者集中营", "吐槽", "讨论", "分享", "求助", "请问",
            "面经", "offer", "比较", "选择", "纠结", "建议", "咨询",
            "离职", "裁员", "被裁", "失业", "待业"
        ]
        title_lower = raw_title.lower()
        if any(kw in title_lower or kw in raw_title for kw in non_job_keywords):
            return None
        url = urljoin(self.SOURCE_URL, title_tag.get("href", ""))
        
        # Extract topic ID from URL
        source_id = None
        id_match = re.search(r'/t/(\d+)', url)
        if id_match:
            source_id = id_match.group(1)
        
        # Get author info
        author_tag = item.select_one("span.topic_info strong a")
        author = author_tag.get_text(strip=True) if author_tag else None
        
        # Get post time
        pub_date = self._parse_time(item)
        
        # Parse title to extract job info
        parsed = self._parse_title(raw_title)
        
        # Extract skills from title for list page
        skills_from_title = self.extract_skills(raw_title)
        
        return JobItem(
            title=parsed["title"],
            raw_title=raw_title,  # Keep original title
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
            skills=skills_from_title,  # Also fill skills from title
            experience_required=parsed.get("experience"),
            source_id=source_id,
            publisher_name=author,
            pub_date=pub_date,
        )
    
    # LLM cache to avoid duplicate API calls
    _llm_cache: dict = {}
    
    def _get_llm_cache_key(self, title: str, description: Optional[str] = None) -> str:
        """Generate cache key for LLM parsing."""
        import hashlib
        content = title + (description[:500] if description else "")
        return hashlib.md5(content.encode()).hexdigest()
    
    def _parse_with_llm(self, title: str, description: Optional[str] = None) -> Optional[dict]:
        """
        Use LLM (Qwen) to parse job info from title and JD.
        Includes caching to avoid duplicate API calls.
        
        Args:
            title: Job title
            description: Full JD text (optional, for better parsing)
        
        Returns:
            Parsed job info dict or None
        """
        # Check cache first
        cache_key = self._get_llm_cache_key(title, description)
        if cache_key in self._llm_cache:
            logger.debug(f"LLM cache hit for: {title[:30]}...")
            return self._llm_cache[cache_key]
        
        try:
            from app.services.ai_service import AIService
            
            ai_service = AIService()
            
            # Build prompt with title and optional JD
            if description and len(description) > 100:
                user_prompt = f"""请解析以下招聘信息：

## 标题
{title}

## 职位描述（JD）
{description[:2000]}
"""
            else:
                user_prompt = f"请解析以下招聘标题：\n\n{title}"
            
            # 爬虫解析统一使用 scraper_model（当前为 qwen3.6-plus）
            response, usage = ai_service._call_model(
                system_prompt=JOB_TITLE_PARSE_PROMPT,
                user_prompt=user_prompt,
                temperature=0.1,
                model=ai_service.scraper_model
            )
            
            result = ai_service._parse_json_response(response)
            logger.debug(f"LLM parsed: {title[:30]}... -> company={result.get('company')}, job={result.get('job_title')}")
            
            # Convert to our format
            parsed = {
                "title": result.get("job_title") or title,
                "company": result.get("company"),
                "city": result.get("city"),
                "salary_min": None,
                "salary_max": None,
                "salary_raw": None,
                "is_remote": result.get("remote_type") == "远程",
                "remote_type": result.get("remote_type"),
            }
            
            # Handle salary
            if result.get("salary_min") and result.get("salary_max"):
                unit = result.get("salary_unit", "").lower()
                min_val = result["salary_min"]
                max_val = result["salary_max"]
                
                if "万" in unit or "年" in unit:
                    parsed["salary_min"] = min_val * 10000
                    parsed["salary_max"] = max_val * 10000
                elif "k" in unit:
                    parsed["salary_min"] = min_val * 1000
                    parsed["salary_max"] = max_val * 1000
                else:
                    parsed["salary_min"] = min_val
                    parsed["salary_max"] = max_val
                parsed["salary_raw"] = f"{min_val}-{max_val}{unit}"
            
            # Cache the result
            self._llm_cache[cache_key] = parsed
            return parsed
            
        except Exception as e:
            logger.warning(f"LLM parsing failed for '{title[:30]}...': {e}")
            # Cache failure to avoid retrying
            self._llm_cache[cache_key] = None
            return None
    
    def _parse_title(self, title: str) -> dict:
        """
        Parse V2EX job title to extract structured info.
        
        V2EX titles are often in formats like:
        - "[公司名] 招聘 Python 后端工程师 (北京/远程)"
        - "[北京] [公司名] 高薪诚聘前端开发 15-25k"
        - "公司名招聘: 全栈工程师 地点:上海"
        """
        result = {
            "title": title,
            "company": None,
            "city": None,
            "salary_min": None,
            "salary_max": None,
            "salary_raw": None,
            "is_remote": False,
            "remote_type": None,  # "full" or "partial/future"
            "tags": [],
            "experience": None,
        }
        
        # Remove leading brackets like [实习/社招] for parsing
        clean_title = re.sub(r'^\[[^\]]+\]\s*', '', title)
        title_lower = title.lower()
        clean_title_lower = clean_title.lower()
        
        # Check for remote
        remote_keywords = ["远程", "remote", "居家", "在家", "全球", "不限地点", "wfh", "work from home", "fully remote"]
        not_remote_keywords = ["不能远程", "不支持远程", "非远程", "no remote", "not remote", "onsite only"]
        future_remote_keywords = ["后期可远程", "后期远程"]  # Future remote
        partial_remote_keywords = ["部分可远程", "部分远程", "partial remote"]  # Partial/hybrid
        maybe_remote_keywords = ["可远程"]  # Ambiguous - could be partial
        
        # First check for explicit "not remote"
        is_not_remote = any(kw in title_lower for kw in not_remote_keywords)
        
        if not is_not_remote:
            # Check for future remote (后期)
            if any(kw in title_lower for kw in future_remote_keywords):
                result["remote_type"] = "后期远程"
                result["tags"].append("后期远程")
            # Check for partial remote (部分)
            elif any(kw in title_lower for kw in partial_remote_keywords):
                result["remote_type"] = "部分远程"
                result["tags"].append("部分远程")
            # Check for maybe remote (可远程)
            elif any(kw in title_lower for kw in maybe_remote_keywords):
                result["remote_type"] = "部分远程"
                result["tags"].append("部分远程")
            # Check for full remote
            else:
                for kw in remote_keywords:
                    if kw in title_lower:
                        result["is_remote"] = True
                        result["remote_type"] = "远程"
                        break
        
        # Extract company name from various patterns
        cities_set = {"北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
                      "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海",
                      "宁波", "无锡", "大连", "沈阳", "济南", "福州", "昆明", "贵阳", "海口", "三亚"}
        
        def is_city_list(text: str) -> bool:
            """Check if text is a list of cities like '北京/上海/深圳'"""
            parts = re.split(r'[/、,，]', text)
            if len(parts) >= 2:
                city_count = sum(1 for p in parts if p.strip() in cities_set)
                return city_count >= len(parts) * 0.5  # At least half are cities
            return text in cities_set
        
        def is_valid_company(name: str) -> bool:
            """Validate if a string looks like a company name"""
            if not name or len(name) < 2:
                return False
            if is_city_list(name):
                return False
            # Skip job-related words and recruitment types
            skip_words = ["招聘", "实习", "工程师", "开发", "岗位", "职位", "急招", "内推",
                         "社招", "校招", "应届", "全职", "兼职", "远程", "外企", "国企",
                         "继续", "急招缺人", "缺人", "大量招人",
                         # Common false positives
                         "招牌", "前端", "后端", "UI", "UX", "DevOps", "AI", "ML",
                         "组内直推", "真缺人", "AI Native",
                         # More false positives
                         "长期", "招人贴", "初创公司", "初创", "GitHub", "上海浦东", "浦东",
                         "内推专项", "东京游戏公司"]
            if name in skip_words:  # Exact match for these
                return False
            # Skip if name looks like salary: "20-25K", "25k-40k"
            if re.match(r'^\d+[-~到至]\d+[kKwW万]?$', name):
                return False
            # Skip if name looks like city list: "北京|深圳", "北京/上海"
            if re.match(r'^[\u4e00-\u9fa5]{2,4}[|/｜][\u4e00-\u9fa5]{2,4}$', name):
                return False
            if any(sw in name for sw in ["招聘", "工程师", "开发", "岗位", "急招"]):
                return False
            # Skip if name is too short (likely a tag, not company)
            if len(name) <= 2 and not re.match(r'^[\u4e00-\u9fa5]+$', name):
                return False
            # Skip common tech terms that are NOT company names
            tech_terms = ["web", "api", "ios", "android", "java", "python", "golang", "vue", 
                         "react", "node", "sql", "linux", "docker", "ai", "ml", "app", "saas"]
            if name.lower().strip() in tech_terms:
                return False
            # Skip district/region names: xx区、xx县、xx镇、xx街道、xx路
            if re.search(r'[区县镇乡村街道路]$', name):
                return False
            # Skip pure city + district: 深圳宝安、上海浦东
            if re.search(r'^(?:北京|上海|深圳|广州|杭州|成都|南京|武汉|西安|苏州).+[区县]$', name):
                return False
            # Skip "城市-外企" pattern - extract only "外企"
            if re.match(r'^[\u4e00-\u9fa5]{2,4}[-—]外企$', name):
                return False
            # Skip "省份+城市" pattern: 广西南宁、浙江杭州、江苏苏州
            provinces = ["广东", "广西", "浙江", "江苏", "福建", "四川", "湖北", "湖南", "河南", "河北", "山东", "山西", "陕西", "云南", "贵州", "安徽"]
            for province in provinces:
                if name.startswith(province) and len(name) <= 6:
                    return False
            return True
        
        company_patterns = [
            # Pattern 0: Known big companies (may have department suffix like "字节跳动-云安全-深圳")
            # Also match with full-width brackets: ［广州］渣打银行 -> 渣打银行
            # Also match inside brackets: [NVIDIA 核心团队直招] -> NVIDIA
            # Note: Match company name followed by optional suffix (团队/部门/直招 etc)
            (r'[\[［]?(阿里云|阿里巴巴|腾讯|腾讯云|字节跳动|抖音|快手|美团|京东|百度|华为|小米|网易|滴滴|拼多多|蚂蚁|蚂蚁金服|微软|谷歌|亚马逊|苹果|Meta|OpenAI|小红书|哔哩哔哩|B站|米哈游|沐瞳|vivo|OPPO|荣耀|渣打银行|渣打|平安|招商银行|招行|富途|NVIDIA|英伟达|AviaGames|RustDesk|三七互娱)(?:\s*(?:核心)?(?:团队|部门|组|直招|内推))*', 1),
            # Pattern 0b: [公司-部门-城市] format in brackets: "[字节跳动-云安全-深圳]" -> "字节跳动"
            (r'[\[［](阿里云|阿里巴巴|腾讯|字节跳动|抖音|快手|美团|京东|百度|华为|小米|网易|滴滴|拼多多|小红书|米哈游|渣打银行|渣打)[-—][^\]］]+[\]］]', 1),
            # Pattern 1: 公司名-岗位名 format: "小红书-AI 存储研发" -> "小红书"
            (r'^([\u4e00-\u9fa5]{2,10})[-—](?:AI|前端|后端|全栈|算法|测试|运维|产品|设计|开发|工程|研发|实习|校招|社招)', 1),
            # Pattern 1b: "xxx交易所/平台(xxx) 岗位" -> "xxx交易所/平台(xxx)"
            (r'^(.+(?:交易所|平台|银行)[（(][A-Za-z]+[)）]?)\s+(?:测试|前端|后端|算法|产品|设计|运维|开发)', 1),
            # Pattern 2: [xxx] but not city lists - extract what's AFTER it
            # e.g. "[北京/上海] Phinomenon 2026..." -> Phinomenon
            (r'\[[^\]]+\]\s*([A-Za-z][A-Za-z0-9\s]{1,25}?)(?:\s+\d{4}|\s+招聘|\s+内推|：|:|\s+-)', 1),
            # Pattern 3: English company + year at start: "Phinomenon 2026 intake：" -> Phinomenon
            (r'^([A-Z][a-zA-Z]+)\s+\d{4}\s*(?:intake|年)?[：:]', 1),
            # Pattern 4: [城市] 公司名招/招聘 - Chinese company after city bracket
            (r'\[[^\]]+\]\s*([\u4e00-\u9fa5]{2,15}(?:科技公司|公司|科技|网络|集团))(?:招|招聘|诚聘|急招|内推)', 1),
            # Pattern 4b: [地点]公司名诚招：岗位 - e.g. "[广州南沙]番高领航诚招：..."
            (r'\[[^\]]+\]([\u4e00-\u9fa5]{2,10})(?:诚招|招聘|急招)[：:]', 1),
            # Pattern 5: [公司名] where it's actually a company
            (r'\[([^\]/]{2,20})\]', 1),
            # Pattern 6: 【公司名】
            (r'【([^】/]{2,20})】', 1),
            # Pattern 7: 公司名 招聘 (at start) - exclude parentheses
            (r'^([^\s\[【（(]{2,15})\s*(?:招聘|诚聘|急招|内推)', 1),
            # Pattern 8: 城市+公司名+招 e.g. "杭州古茗招..." -> "古茗"
            (r'^(?:北京|上海|深圳|广州|杭州|成都|南京|武汉|西安|苏州|天津|重庆|厦门|青岛)([\u4e00-\u9fa5]{2,10})招', 1),
            # Pattern 9: xxx公司 (followed by common boundary words)
            (r'([\u4e00-\u9fa5]{2,15}公司)(?=使用|的|招聘|诚聘|急招|内推|：|:|\s|$|，|,)', 1),
            # Pattern 10: xxx科技/集团/外企/游戏厂 etc (followed by boundary)
            (r'([\u4e00-\u9fa5]{2,15}(?:科技|网络|集团|互联网|软件|信息|传媒|教育|医疗|外企|游戏厂|工厂|厂))(?=招聘|诚聘|急招|内推|：|:|\s|$|，|,|~)', 1),
            # Pattern 11: English company name at start after brackets
            (r'^\[[^\]]+\]\s*([A-Z][a-zA-Z0-9]+(?:\s+[A-Z][a-zA-Z0-9]+)?)', 1),
            # Pattern 12: Standalone English company name (capitalized, CamelCase)
            (r'\b([A-Z][a-z]+(?:[A-Z][a-z]+)+)\b', 1),
        ]
        
        for pattern, group in company_patterns:
            # Try clean_title first (without leading brackets), then original title
            for text_to_match in [clean_title, title]:
                match = re.search(pattern, text_to_match)
                if match:
                    potential_company = match.group(group).strip()
                    if is_valid_company(potential_company):
                        result["company"] = potential_company
                        break
            if result["company"]:
                break
        
        # Extract city - check landmarks first
        landmark_to_city = {
            "陆家嘴": "上海", "浦东": "上海", "张江": "上海", "徐汇": "上海", "静安": "上海",
            "中关村": "北京", "望京": "北京", "国贸": "北京", "西二旗": "北京", "五道口": "北京",
            "南山": "深圳", "福田": "深圳", "科技园": "深圳",
            "天河": "广州", "珠江新城": "广州",
            "西湖": "杭州", "滨江": "杭州", "余杭": "杭州",
            "高新区": None,  # 很多城市都有高新区
        }
        
        for landmark, city in landmark_to_city.items():
            if landmark in title and city:
                result["city"] = city
                break
        
        # Direct city match (Chinese)
        if not result["city"]:
            for city in cities_set:
                if city in title:
                    result["city"] = city
                    break
        
        # International cities (Chinese + English)
        # Priority: specific city > country
        if not result["city"]:
            # First try to match specific cities (higher priority)
            intl_cities_specific = {
                # 荷兰城市
                "amsterdam": "荷兰-阿姆斯特丹", "阿姆斯特丹": "荷兰-阿姆斯特丹",
                "rotterdam": "荷兰-鹿特丹", "鹿特丹": "荷兰-鹿特丹",
                "the hague": "荷兰-海牙", "海牙": "荷兰-海牙",
                "eindhoven": "荷兰-埃因霍温",
                # 日本城市
                "tokyo": "日本-东京", "东京": "日本-东京",
                "osaka": "日本-大阪", "大阪": "日本-大阪",
                "kyoto": "日本-京都", "京都": "日本-京都",
                "yokohama": "日本-横滨", "横滨": "日本-横滨",
                "fukuoka": "日本-福冈", "福冈": "日本-福冈",
                "nagoya": "日本-名古屋", "名古屋": "日本-名古屋",
                # 新加坡 (城市国家)
                "singapore": "新加坡", "新加坡": "新加坡",
                # 英国城市
                "london": "英国-伦敦", "伦敦": "英国-伦敦",
                "manchester": "英国-曼彻斯特", "曼彻斯特": "英国-曼彻斯特",
                "birmingham": "英国-伯明翰", "伯明翰": "英国-伯明翰",
                "edinburgh": "英国-爱丁堡", "爱丁堡": "英国-爱丁堡",
                "cambridge": "英国-剑桥", "剑桥": "英国-剑桥",
                "oxford": "英国-牛津", "牛津": "英国-牛津",
                # 德国城市
                "berlin": "德国-柏林", "柏林": "德国-柏林",
                "munich": "德国-慕尼黑", "慕尼黑": "德国-慕尼黑",
                "frankfurt": "德国-法兰克福", "法兰克福": "德国-法兰克福",
                "hamburg": "德国-汉堡", "汉堡": "德国-汉堡",
                "düsseldorf": "德国-杜塞尔多夫", "杜塞尔多夫": "德国-杜塞尔多夫",
                # 美国城市
                "new york": "美国-纽约", "纽约": "美国-纽约", "nyc": "美国-纽约",
                "san francisco": "美国-旧金山", "旧金山": "美国-旧金山", "sf": "美国-旧金山",
                "los angeles": "美国-洛杉矶", "洛杉矶": "美国-洛杉矶", "la": "美国-洛杉矶",
                "seattle": "美国-西雅图", "西雅图": "美国-西雅图",
                "boston": "美国-波士顿", "波士顿": "美国-波士顿",
                "chicago": "美国-芝加哥", "芝加哥": "美国-芝加哥",
                "austin": "美国-奥斯汀", "奥斯汀": "美国-奥斯汀",
                "denver": "美国-丹佛", "丹佛": "美国-丹佛",
                "san jose": "美国-圣何塞", "圣何塞": "美国-圣何塞",
                "silicon valley": "美国-硅谷", "硅谷": "美国-硅谷",
                "bay area": "美国-湾区", "湾区": "美国-湾区",
                "palo alto": "美国-帕罗奥图",
                "mountain view": "美国-山景城",
                # 加拿大城市
                "toronto": "加拿大-多伦多", "多伦多": "加拿大-多伦多",
                "vancouver": "加拿大-温哥华", "温哥华": "加拿大-温哥华",
                "montreal": "加拿大-蒙特利尔", "蒙特利尔": "加拿大-蒙特利尔",
                "ottawa": "加拿大-渥太华", "渥太华": "加拿大-渥太华",
                "calgary": "加拿大-卡尔加里",
                # 澳大利亚城市
                "sydney": "澳大利亚-悉尼", "悉尼": "澳大利亚-悉尼",
                "melbourne": "澳大利亚-墨尔本", "墨尔本": "澳大利亚-墨尔本",
                "brisbane": "澳大利亚-布里斯班", "布里斯班": "澳大利亚-布里斯班",
                "perth": "澳大利亚-珀斯", "珀斯": "澳大利亚-珀斯",
                # 韩国城市
                "seoul": "韩国-首尔", "首尔": "韩国-首尔",
                "busan": "韩国-釜山", "釜山": "韩国-釜山",
                "incheon": "韩国-仁川", "仁川": "韩国-仁川",
                # 法国城市
                "paris": "法国-巴黎", "巴黎": "法国-巴黎",
                "lyon": "法国-里昂", "里昂": "法国-里昂",
                "marseille": "法国-马赛", "马赛": "法国-马赛",
                # 瑞士城市
                "zurich": "瑞士-苏黎世", "苏黎世": "瑞士-苏黎世",
                "geneva": "瑞士-日内瓦", "日内瓦": "瑞士-日内瓦",
                "basel": "瑞士-巴塞尔", "巴塞尔": "瑞士-巴塞尔",
                # 爱尔兰城市
                "dublin": "爱尔兰-都柏林", "都柏林": "爱尔兰-都柏林",
                # 西班牙城市
                "madrid": "西班牙-马德里", "马德里": "西班牙-马德里",
                "barcelona": "西班牙-巴塞罗那", "巴塞罗那": "西班牙-巴塞罗那",
                # 意大利城市
                "milan": "意大利-米兰", "米兰": "意大利-米兰",
                "rome": "意大利-罗马", "罗马": "意大利-罗马",
                # 北欧城市
                "stockholm": "瑞典-斯德哥尔摩", "斯德哥尔摩": "瑞典-斯德哥尔摩",
                "helsinki": "芬兰-赫尔辛基", "赫尔辛基": "芬兰-赫尔辛基",
                "oslo": "挪威-奥斯陆", "奥斯陆": "挪威-奥斯陆",
                "copenhagen": "丹麦-哥本哈根", "哥本哈根": "丹麦-哥本哈根",
                # 东欧城市
                "warsaw": "波兰-华沙", "华沙": "波兰-华沙",
                "prague": "捷克-布拉格", "布拉格": "捷克-布拉格",
                "vienna": "奥地利-维也纳", "维也纳": "奥地利-维也纳",
                "budapest": "匈牙利-布达佩斯", "布达佩斯": "匈牙利-布达佩斯",
                # 港澳台
                "hong kong": "香港", "香港": "香港", "hk": "香港",
                "taipei": "台湾-台北", "台北": "台湾-台北",
                "taichung": "台湾-台中", "台中": "台湾-台中",
                "kaohsiung": "台湾-高雄", "高雄": "台湾-高雄",
                "macau": "澳门", "澳门": "澳门", "macao": "澳门",
                # 东南亚城市
                "bangkok": "泰国-曼谷", "曼谷": "泰国-曼谷",
                "kuala lumpur": "马来西亚-吉隆坡", "吉隆坡": "马来西亚-吉隆坡", "kl": "马来西亚-吉隆坡",
                "jakarta": "印尼-雅加达", "雅加达": "印尼-雅加达",
                "ho chi minh": "越南-胡志明市", "胡志明": "越南-胡志明市", "saigon": "越南-胡志明市",
                "hanoi": "越南-河内", "河内": "越南-河内",
                "manila": "菲律宾-马尼拉", "马尼拉": "菲律宾-马尼拉",
                # 印度城市
                "bangalore": "印度-班加罗尔", "班加罗尔": "印度-班加罗尔", "bengaluru": "印度-班加罗尔",
                "mumbai": "印度-孟买", "孟买": "印度-孟买",
                "delhi": "印度-德里", "德里": "印度-德里", "new delhi": "印度-新德里",
                "hyderabad": "印度-海得拉巴",
                "pune": "印度-浦那",
                # 中东城市
                "dubai": "阿联酋-迪拜", "迪拜": "阿联酋-迪拜",
                "abu dhabi": "阿联酋-阿布扎比", "阿布扎比": "阿联酋-阿布扎比",
                "tel aviv": "以色列-特拉维夫", "特拉维夫": "以色列-特拉维夫",
                # 新西兰城市
                "auckland": "新西兰-奥克兰", "奥克兰": "新西兰-奥克兰",
                "wellington": "新西兰-惠灵顿", "惠灵顿": "新西兰-惠灵顿",
            }
            
            # Then fallback to country names
            intl_countries = {
                "荷兰": "荷兰", "netherlands": "荷兰", "holland": "荷兰",
                "日本": "日本", "japan": "日本",
                "英国": "英国", "uk": "英国", "united kingdom": "英国",
                "德国": "德国", "germany": "德国",
                "美国": "美国", "usa": "美国", "us": "美国", "united states": "美国",
                "加拿大": "加拿大", "canada": "加拿大",
                "澳大利亚": "澳大利亚", "澳洲": "澳大利亚", "australia": "澳大利亚",
                "韩国": "韩国", "korea": "韩国", "south korea": "韩国",
                "法国": "法国", "france": "法国",
                "瑞士": "瑞士", "switzerland": "瑞士",
                "爱尔兰": "爱尔兰", "ireland": "爱尔兰",
                "西班牙": "西班牙", "spain": "西班牙",
                "意大利": "意大利", "italy": "意大利",
                "瑞典": "瑞典", "sweden": "瑞典",
                "芬兰": "芬兰", "finland": "芬兰",
                "挪威": "挪威", "norway": "挪威",
                "丹麦": "丹麦", "denmark": "丹麦",
                "波兰": "波兰", "poland": "波兰",
                "捷克": "捷克", "czech": "捷克",
                "奥地利": "奥地利", "austria": "奥地利",
                "比利时": "比利时", "belgium": "比利时",
                "葡萄牙": "葡萄牙", "portugal": "葡萄牙",
                "台湾": "台湾", "taiwan": "台湾",
                "泰国": "泰国", "thailand": "泰国",
                "马来西亚": "马来西亚", "malaysia": "马来西亚",
                "印尼": "印尼", "indonesia": "印尼", "印度尼西亚": "印尼",
                "越南": "越南", "vietnam": "越南",
                "菲律宾": "菲律宾", "philippines": "菲律宾",
                "印度": "印度", "india": "印度",
                "阿联酋": "阿联酋", "uae": "阿联酋", "emirates": "阿联酋",
                "以色列": "以色列", "israel": "以色列",
                "新西兰": "新西兰", "new zealand": "新西兰",
                "俄罗斯": "俄罗斯", "russia": "俄罗斯",
                "巴西": "巴西", "brazil": "巴西",
                "墨西哥": "墨西哥", "mexico": "墨西哥",
                "阿根廷": "阿根廷", "argentina": "阿根廷",
            }
            
            # First try specific cities
            for city_key, city_value in intl_cities_specific.items():
                if city_key in title or city_key in title_lower:
                    result["city"] = city_value
                    break
            
            # If no specific city found, try country
            if not result["city"]:
                for country_key, country_value in intl_countries.items():
                    if country_key in title or country_key in title_lower:
                        result["city"] = country_value
                        break
        
        # Extract salary - multiple patterns
        salary_patterns = [
            r'(\d+)[kK]?\s*[-~至到]\s*(\d+)\s*[kK](?:/月)?',  # 15-25k, 15k-25k, 15-25k/月
            r'(\d+)\s*[kK]\s*[-~至到]\s*(\d+)\s*[kK](?:/月)?',  # 15K-25K
            r'薪[资酬]?\s*[:：]?\s*(\d+)\s*[-~至到]\s*(\d+)\s*[kKwW万]?(?:年薪|月薪)?',  # 薪资: 15-25
            r'(\d+)\s*[-~至到]\s*(\d+)\s*万(?:\s*年薪|\s*年|\s*/年)?',  # 30-50万年薪, 30-50万/年
        ]
        
        for pattern in salary_patterns:
            match = re.search(pattern, title)
            if match:
                num1, num2 = int(match.group(1)), int(match.group(2))
                # Determine unit
                if '万' in match.group(0) or 'w' in match.group(0).lower():
                    result["salary_min"] = num1 * 10000
                    result["salary_max"] = num2 * 10000
                elif num1 < 100 and num2 < 100:  # Likely in K
                    result["salary_min"] = num1 * 1000
                    result["salary_max"] = num2 * 1000
                else:
                    result["salary_min"] = num1
                    result["salary_max"] = num2
                result["salary_raw"] = match.group(0)
                break
        
        # Extract tags/skills from title
        skills = self.extract_skills(title)
        if skills:
            result["tags"] = skills[:5]
        
        # Extract experience requirement
        result["experience"] = self._parse_experience(title)
        
        # Also extract job type tags - expanded and categorized
        job_tags = []
        
        # 职位类型
        role_keywords = {
            "全栈": "全栈", "full stack": "全栈", "fullstack": "全栈",
            "前端": "前端", "frontend": "前端", "front-end": "前端", "前后端": "全栈",
            "后端": "后端", "backend": "后端", "back-end": "后端", "服务端": "后端",
            "算法": "算法", "algorithm": "算法",
            "运维": "运维", "devops": "DevOps", "sre": "SRE", "infrastructure": "基础设施",
            "测试": "测试", "qa": "QA", "质量": "QA", "test": "测试",
            "产品": "产品", "product": "产品", "pm": "产品",
            "设计": "设计", "designer": "设计", "ui": "UI", "ux": "UX", "ui/ux": "UI/UX",
            "ios": "iOS", "macos": "macOS", "swift": "iOS/macOS",
            "android": "Android", "客户端": "客户端", "移动端": "移动端", "app": "App",
            "大数据": "大数据", "数据分析": "数据分析", "数据工程": "数据工程", "data": "数据",
            "机器学习": "机器学习", "深度学习": "深度学习", "nlp": "NLP", "cv": "CV",
            "ai": "AI", "人工智能": "AI", "llm": "LLM", "agent": "Agent",
            "安全": "安全", "security": "安全", "渗透": "安全",
            "dba": "DBA", "数据库": "数据库",
            "嵌入式": "嵌入式", "硬件": "硬件", "固件": "固件", "embedded": "嵌入式",
            "区块链": "区块链", "web3": "Web3", "crypto": "Crypto",
            "游戏": "游戏", "unity": "Unity", "unreal": "游戏", "game": "游戏",
            "工程师": "工程师", "engineer": "工程师", "developer": "开发",
            "多岗位": "多岗位",
        }
        
        # 职级/经验
        level_keywords = {
            "实习": "实习", "intern": "实习", "实习生": "实习",
            "应届": "应届", "校招": "校招", "毕业生": "应届",
            "社招": "社招",
            "junior": "初级", "初级": "初级",
            "senior": "高级", "高级": "高级", "资深": "资深", "sr.": "高级",
            "lead": "Tech Lead", "技术负责人": "Tech Lead", "team lead": "Tech Lead",
            "principal": "首席", "staff": "Staff", "架构师": "架构师",
            "manager": "经理", "总监": "总监", "director": "总监",
            "cto": "CTO", "vp": "VP",
        }
        
        # 工作性质
        work_type_keywords = {
            "远程": "远程", "remote": "远程", "wfh": "远程",
            "兼职": "兼职", "part-time": "兼职", "parttime": "兼职",
            "外包": "外包", "合同": "合同工", "contract": "合同工",
            "海外": "海外", "出海": "出海", "国际化": "国际化",
            "内推": "内推", "直招": "直招",
        }
        
        # 公司类型/行业
        company_type_keywords = {
            "创业": "创业公司", "startup": "创业公司", "初创": "创业公司",
            "独角兽": "独角兽", "上市": "上市公司",
            "外企": "外企", "外资": "外企",
            "国企": "国企", "央企": "央企",
            "互联网": "互联网", "金融": "金融", "fintech": "金融科技",
            "电商": "电商", "游戏": "游戏",
            "教育": "教育", "医疗": "医疗", "saas": "SaaS", "tob": "ToB", "toc": "ToC",
        }
        
        # 福利/亮点
        benefit_keywords = {
            "高薪": "高薪", "股票": "期权/股票", "期权": "期权/股票", "股权": "期权/股票",
            "弹性": "弹性工作", "不打卡": "弹性工作", "自由": "弹性工作",
            "扁平": "扁平管理", "技术氛围": "技术氛围好",
            "六险一金": "六险一金", "五险一金": "五险一金",
            "签证": "签证支持", "relocate": "Relocation",
        }
        
        # Collect tags from all categories
        for kw, tag in role_keywords.items():
            if kw.lower() in title_lower:
                job_tags.append(tag)
        for kw, tag in level_keywords.items():
            if kw.lower() in title_lower:
                job_tags.append(tag)
        for kw, tag in work_type_keywords.items():
            if kw.lower() in title_lower:
                job_tags.append(tag)
        for kw, tag in company_type_keywords.items():
            if kw.lower() in title_lower:
                job_tags.append(tag)
        for kw, tag in benefit_keywords.items():
            if kw.lower() in title_lower:
                job_tags.append(tag)
        
        # Merge tags, remove duplicates, keep order
        all_tags = list(dict.fromkeys(result["tags"] + job_tags))
        result["tags"] = all_tags[:10]  # Allow more tags
        
        # Clean up title to get actual job title
        clean_title = self._clean_job_title(title, result["company"])
        if clean_title:
            result["title"] = clean_title
        
        # Note: LLM fallback moved to detail parsing phase for efficiency
        # LLM will be called after JD is fetched, with full context (title + JD)
        
        return result
    
    def _deduplicate_jobs(self, jobs: List[JobItem]) -> List[JobItem]:
        """
        Remove duplicate jobs based on content similarity.
        Uses fingerprint of (cleaned_title + company + city).
        """
        seen_fingerprints = {}
        unique_jobs = []
        
        for job in jobs:
            # Generate fingerprint from key fields
            # Normalize: lowercase, remove spaces/punctuation
            title_normalized = re.sub(r'[\s,，、/／]+', '', job.title.lower())
            company_normalized = (job.company or '').lower().strip()
            city_normalized = (job.city or '').lower().strip()
            
            fingerprint = f"{title_normalized}|{company_normalized}|{city_normalized}"
            
            if fingerprint not in seen_fingerprints:
                seen_fingerprints[fingerprint] = job
                unique_jobs.append(job)
            else:
                # Keep the newer one (higher source_id usually means newer)
                existing = seen_fingerprints[fingerprint]
                existing_id = int(existing.source_id or 0)
                current_id = int(job.source_id or 0)
                if current_id > existing_id:
                    # Replace with newer job
                    idx = unique_jobs.index(existing)
                    unique_jobs[idx] = job
                    seen_fingerprints[fingerprint] = job
                logger.debug(f"Duplicate job removed: {job.title[:30]}...")
        
        if len(jobs) != len(unique_jobs):
            logger.info(f"Deduplicated: {len(jobs)} -> {len(unique_jobs)} jobs")
        
        return unique_jobs
    
    def _is_job_post(self, title: str, description: Optional[str] = None) -> bool:
        """
        判断是否是真正的招聘帖子，过滤非招聘内容。
        
        Args:
            title: 帖子标题
            description: 帖子内容（可选，用于更精确判断）
        
        Returns:
            True if this is a job posting, False otherwise
        """
        title_lower = title.lower()
        
        # 排除关键词 - 这些通常是讨论帖/吐槽帖
        exclude_keywords = [
            "已读不回", "患者集中营", "吐槽", "讨论", "面经", "经验分享",
            "offer比较", "选择纠结", "离职", "裁员", "被裁", "失业",
            "求职经历", "找工作难", "跳槽", "转行", "焦虑", "迷茫",
            "薪资爆料", "工资曝光", "年终奖", "绩效", "劝退",
            "问一下", "请问", "求助", "咨询", "怎么看", "如何评价",
            "分享一下", "记录一下", "说说", "聊聊"
        ]
        if any(kw in title_lower for kw in exclude_keywords):
            return False
        
        # 必须包含招聘相关词（至少一个）
        job_keywords = [
            "招", "聘", "岗", "工程师", "开发", "设计师", "产品经理", "运营",
            "实习", "校招", "社招", "内推", "hiring", "engineer", "developer",
            "designer", "position", "opening", "vacancy"
        ]
        if not any(kw in title_lower for kw in job_keywords):
            return False
        
        return True
    
    def _generate_content_fingerprint(self, job: JobItem) -> str:
        """
        生成内容指纹，用于去重。
        联合标题和 JD 内容进行更精确的去重。
        """
        # 标题指纹
        title_normalized = re.sub(r'[\s,，、/／\[\]【】()（）]+', '', job.title.lower())
        
        # JD 内容指纹（取前500字符）
        desc_normalized = ""
        if job.description:
            # 去除空白和标点，取前500字符
            desc_clean = re.sub(r'[\s\n\r\t,，。.、/／\[\]【】()（）]+', '', job.description)
            desc_normalized = desc_clean[:500].lower()
        
        # 公司和城市
        company_normalized = (job.company or '').lower().strip()
        city_normalized = (job.city or '').lower().strip()
        
        return f"{title_normalized}|{company_normalized}|{city_normalized}|{desc_normalized[:100]}"
    
    async def fetch_all_jobs_with_details(
        self, 
        max_pages: int = 10,
        days_limit: int = 30,
        save_to_db: bool = False,
        on_job_fetched: Optional[callable] = None,
        batch_size: int = 10
    ) -> List[JobItem]:
        """
        完整爬取流程：
        1. 获取列表 → 解析标题 → 过滤非招聘帖 → 标题去重
        2. 数据库查重（source + source_id）→ 跳过已存在
        3. 获取详情页（JD）
        4. 如果关键信息缺失（公司/岗位），调用 LLM（标题+JD，带缓存）
        5. 批量保存数据库（每 batch_size 条保存一次）
        
        Args:
            max_pages: 最大爬取页数
            days_limit: 只抓取最近N天的职位
            save_to_db: 是否保存到数据库
            on_job_fetched: 每获取一个职位后的回调函数
            batch_size: 批量写入数据库的大小（默认10条）
        
        Returns:
            List of JobItem with full details (including JD)
        """
        all_jobs = []
        pending_batch = []  # 待写入的批次
        seen_urls = set()
        seen_title_fingerprints = set()
        # Use UTC time to avoid timezone issues
        cutoff_date = datetime.utcnow() - timedelta(days=days_limit)
        
        # Stats
        stats = {
            "total_items": 0,
            "non_job_skipped": 0,
            "title_dup_skipped": 0,
            "db_dup_skipped": 0,
            "detail_failed": 0,
            "llm_called": 0,
            "llm_cache_hit": 0,
            "saved": 0,
        }
        
        # Get existing source_ids from database for quick lookup
        existing_source_ids = self._get_existing_source_ids() if save_to_db else set()
        logger.info(f"Found {len(existing_source_ids)} existing jobs in database")
        
        logger.info(f"Starting full scrape: max_pages={max_pages}, days_limit={days_limit}, save_to_db={save_to_db}")
        
        for page in range(1, max_pages + 1):
            logger.info(f"Fetching V2EX page {page}/{max_pages}")
            
            try:
                async with httpx.AsyncClient(
                    headers=self.headers,
                    proxies=self.proxy_url,
                    timeout=30.0,
                    follow_redirects=True,
                    verify=False  # Disable SSL verification for LibreSSL compatibility
                ) as client:
                    url = f"{self.SOURCE_URL}/go/jobs?p={page}"
                    response = await client.get(url)
                    response.raise_for_status()
                    
                    soup = BeautifulSoup(response.text, "lxml")
                    # Use the same selector as fetch_job_list for consistency
                    items = soup.select("div.cell[class*='t_']")
                    
                    logger.info(f"Found {len(items)} items with selector 'div.cell[class*=\"t_\"]'")
                    
                    if not items:
                        # Try alternative selectors for debugging
                        alt_items1 = soup.select("div.cell.item")
                        alt_items2 = soup.select("div.cell")
                        logger.warning(f"No items found. Alternatives: 'div.cell.item'={len(alt_items1)}, 'div.cell'={len(alt_items2)}")
                        logger.info(f"No more items on page {page}, stopping")
                        break
                    
                    page_job_count = 0
                    reached_cutoff = False
                    
                    for item in items:
                        stats["total_items"] += 1
                        
                        try:
                            # 提取链接和标题 - use same selector as _parse_list_item
                            link = item.select_one("span.item_title a")
                            if not link:
                                # Fallback to a.topic-link if span.item_title a doesn't exist
                                link = item.select_one("a.topic-link")
                                if not link:
                                    logger.debug(f"No link found in item, skipping")
                                    continue
                            
                            job_url = urljoin(self.SOURCE_URL, link.get("href", ""))
                            raw_title = link.get_text(strip=True)
                            
                            # 提取 source_id
                            source_id = None
                            id_match = re.search(r'/t/(\d+)', job_url)
                            if id_match:
                                source_id = id_match.group(1)
                            
                            # === 阶段1: 快速过滤 ===
                            
                            # 1.1 URL 去重
                            if job_url in seen_urls:
                                stats["title_dup_skipped"] += 1
                                continue
                            seen_urls.add(job_url)
                            
                            # 1.2 标题快速去重
                            title_fp = re.sub(r'[\s,，、/／]+', '', raw_title.lower())
                            if title_fp in seen_title_fingerprints:
                                stats["title_dup_skipped"] += 1
                                logger.debug(f"Duplicate title skipped: {raw_title[:30]}...")
                                continue
                            seen_title_fingerprints.add(title_fp)
                            
                            # 1.3 过滤非招聘帖
                            if not self._is_job_post(raw_title):
                                stats["non_job_skipped"] += 1
                                logger.debug(f"Non-job post skipped: {raw_title[:30]}...")
                                continue
                            
                            # === 阶段2: 数据库查重 ===
                            if source_id and source_id in existing_source_ids:
                                stats["db_dup_skipped"] += 1
                                logger.debug(f"Already in DB, skipped: {raw_title[:30]}...")
                                continue
                            
                            # === 阶段3: 获取详情页（包含完整 JD）===
                            logger.info(f"  Fetching: {raw_title[:50]}...")
                            detail = await self.fetch_job_detail(job_url)
                            
                            if not detail:
                                stats["detail_failed"] += 1
                                logger.warning(f"  Failed to get detail: {raw_title[:30]}...")
                                continue
                            
                            # 检查发布时间
                            # 注意：V2EX 列表按"最后回复时间"排序，不是"发布时间"
                            # 所以老帖子可能因为新回复而出现在前面，我们应该跳过而不是停止
                            if detail.pub_date:
                                # Ensure both datetimes are naive for comparison
                                pub_date_naive = detail.pub_date
                                if pub_date_naive.tzinfo is not None:
                                    # Convert aware datetime to naive UTC
                                    pub_date_naive = pub_date_naive.replace(tzinfo=None)
                                
                                if pub_date_naive < cutoff_date:
                                    # 跳过老帖子，但不停止爬取
                                    if "old_posts_skipped" not in stats:
                                        stats["old_posts_skipped"] = 0
                                    stats["old_posts_skipped"] += 1
                                    logger.debug(f"Skipping old post (>{days_limit} days): {raw_title[:30]}...")
                                    continue
                            
                            # === 阶段4: LLM 补全缺失信息 ===
                            needs_llm = self._needs_llm_parsing(detail)
                            if needs_llm:
                                cache_key = self._get_llm_cache_key(detail.raw_title or detail.title, detail.description)
                                if cache_key in self._llm_cache:
                                    stats["llm_cache_hit"] += 1
                                else:
                                    stats["llm_called"] += 1
                                
                                llm_result = self._parse_with_llm(
                                    detail.raw_title or detail.title,
                                    detail.description
                                )
                                if llm_result:
                                    detail = self._merge_llm_result(detail, llm_result)
                            
                            # === 阶段5: 提取官方投递链接（不再解析 JD）===
                            # V2EX 职位不需要拆分 JD，直接显示 description
                            if detail.description and len(detail.description) > 50:
                                try:
                                    from app.services.application_link_extractor import get_application_link_extractor
                                    link_extractor = get_application_link_extractor()
                                    
                                    application_url = link_extractor.extract_application_link(detail.description)
                                    if application_url:
                                        detail.application_url = application_url
                                        logger.debug(f"✅ Found application link: {application_url[:50]}...")
                                        
                                        if "application_link_found" not in stats:
                                            stats["application_link_found"] = 0
                                        stats["application_link_found"] += 1
                                except Exception as e:
                                    logger.warning(f"⚠️  Failed to extract application link for {detail.title[:30]}...: {e}")
                            
                            # === 阶段6: 不再拆分多岗位 ===
                            # V2EX 职位保持原样，一个帖子就是一个职位
                            jobs_to_add = [detail]
                            
                            # 添加所有职位（原职位或拆分后的职位）
                            for job in jobs_to_add:
                                all_jobs.append(job)
                                pending_batch.append(job)
                            
                            page_job_count += len(jobs_to_add)
                            
                            # 批量写入数据库（每 batch_size 条）
                            if save_to_db and len(pending_batch) >= batch_size:
                                logger.info(f"Batch size reached ({batch_size}), saving to database...")
                                saved_count = await self._save_jobs_to_db(pending_batch)
                                stats["saved"] += saved_count
                                # 更新已存在的 source_ids，避免重复检查
                                for job in pending_batch:
                                    if job.source_id:
                                        existing_source_ids.add(job.source_id)
                                pending_batch.clear()
                                logger.info(f"Batch saved: {saved_count} jobs (total saved: {stats['saved']})")
                            
                            # 回调通知
                            if on_job_fetched:
                                result = on_job_fetched(detail, len(all_jobs))
                                # 如果回调返回True，停止继续爬取
                                if result is True:
                                    logger.info("Callback requested to stop scraping")
                                    reached_cutoff = True
                                    break
                            
                            # 请求间隔 - increased to avoid rate limiting
                            await asyncio.sleep(2.0)  # 2 seconds between detail requests
                            
                        except Exception as e:
                            logger.error(f"Error processing item: {e}")
                            continue
                    
                    logger.info(f"  Page {page} completed: {page_job_count} jobs fetched")
                    
                    # 只有当页面完全没有任何帖子时才认为到达末尾
                    # 注意：不能因为"已在数据库"就停止，因为后面可能还有新职位
                    # 只有当页面返回 0 个 items 时才停止
                    
                    if reached_cutoff:
                        break
                    
            except httpx.HTTPError as e:
                error_msg = f"HTTP error on page {page}: {type(e).__name__}"
                if hasattr(e, 'response') and e.response is not None:
                    error_msg += f" (status={e.response.status_code})"
                if str(e):
                    error_msg += f" - {str(e)}"
                logger.error(error_msg, exc_info=True)
                
                # Retry once after a delay for connection errors
                if "ConnectError" in str(type(e).__name__) and page <= max_pages:
                    logger.info(f"Retrying page {page} after 5 seconds...")
                    await asyncio.sleep(5.0)
                    try:
                        async with httpx.AsyncClient(
                            headers=self.headers,
                            proxies=self.proxy_url,
                            timeout=30.0,
                            follow_redirects=True,
                            verify=False
                        ) as client:
                            url = f"{self.SOURCE_URL}/go/jobs?p={page}"
                            response = await client.get(url)
                            response.raise_for_status()
                            soup = BeautifulSoup(response.text, "lxml")
                            items = soup.select("div.cell[class*='t_']")
                            logger.info(f"✅ Retry successful! Found {len(items)} items on page {page}")
                            # Process items (same logic as above)
                            # Note: This is a simplified retry - full implementation would need to duplicate the processing logic
                    except Exception as retry_error:
                        logger.error(f"Retry failed for page {page}: {type(retry_error).__name__} - {str(retry_error)}", exc_info=True)
                continue
            except Exception as e:
                logger.error(f"Error fetching page {page}: {type(e).__name__} - {str(e)}", exc_info=True)
                continue
            
            # 页面间隔
            await asyncio.sleep(2.0)
        
        # === 阶段5: 内容去重 + 保存剩余批次 ===
        logger.info("Deduplicating by content fingerprint...")
        all_jobs = self._deduplicate_jobs_by_content(all_jobs)
        
        # 保存剩余的批次（不足 batch_size 的部分）
        if save_to_db and pending_batch:
            logger.info(f"Saving remaining batch ({len(pending_batch)} jobs)...")
            saved_count = await self._save_jobs_to_db(pending_batch)
            stats["saved"] += saved_count
            pending_batch.clear()
            logger.info(f"Remaining batch saved: {saved_count} jobs")
        
        # 统计输出
        old_skipped = stats.get('old_posts_skipped', 0)
        jd_parsed = stats.get('jd_parsed', 0)
        multi_detected = stats.get('multi_position_detected', 0)
        positions_created = stats.get('positions_created', 0)
        logger.info(f"""
Scrape completed:
  - Total items scanned: {stats['total_items']}
  - Non-job posts skipped: {stats['non_job_skipped']}
  - Title duplicates skipped: {stats['title_dup_skipped']}
  - DB duplicates skipped: {stats['db_dup_skipped']}
  - Old posts skipped (>{days_limit} days): {old_skipped}
  - Detail fetch failed: {stats['detail_failed']}
  - JD parsed: {jd_parsed}
  - Multi-position detected: {multi_detected}
  - Positions created from splits: {positions_created}
  - LLM calls: {stats['llm_called']} (cache hits: {stats['llm_cache_hit']})
  - Final unique jobs: {len(all_jobs)}
  - Total saved to DB: {stats['saved']}
""")
        
        return all_jobs
    
    def _needs_llm_parsing(self, job: JobItem) -> bool:
        """判断是否需要调用 LLM 补全信息"""
        # 公司名缺失或为默认值
        no_company = not job.company or job.company in ("未知公司", "未知")
        
        # 岗位名看起来不像正常岗位（太长或包含太多描述）
        title_too_long = len(job.title) > 30
        title_unchanged = job.title == (job.raw_title or job.title)
        
        return no_company or (title_too_long and title_unchanged)
    
    def _merge_llm_result(self, job: JobItem, llm_result: dict) -> JobItem:
        """将 LLM 解析结果合并到 JobItem"""
        # 使用 dataclass 的 replace 或直接修改属性
        if llm_result.get("company") and (not job.company or job.company == "未知公司"):
            job.company = llm_result["company"]
        
        if llm_result.get("title") and llm_result["title"] != (job.raw_title or job.title):
            job.title = llm_result["title"]
        
        if llm_result.get("city") and not job.city:
            job.city = llm_result["city"]
        
        if llm_result.get("salary_min") and not job.salary_min:
            job.salary_min = llm_result["salary_min"]
            job.salary_max = llm_result["salary_max"]
            job.salary_raw = llm_result["salary_raw"]
        
        if llm_result.get("remote_type") and not job.remote_type:
            job.remote_type = llm_result["remote_type"]
            job.is_remote = llm_result["is_remote"]
        
        return job
    
    def _get_existing_source_ids(self) -> set:
        """
        从数据库获取已存在的 source_id 集合，用于快速查重。
        如果连接失败，返回空集合，让爬虫继续运行（在保存时会再次检查重复）。
        
        支持 SSH 隧道连接（本地开发时使用）
        """
        # 只尝试一次，如果失败就返回空集合
        # 这样不会阻塞爬虫运行，重复检查会在保存时进行
        conn = None
        try:
            conn = self._get_db_connection()
            if conn is None:
                logger.warning("Could not get DB connection for source_ids check (will check duplicates on save)")
                return set()
            
            with conn.cursor() as cursor:
                cursor.execute(
                    "SELECT source_id FROM jobs WHERE source = %s AND source_id IS NOT NULL",
                    (self.SOURCE_NAME,)
                )
                results = cursor.fetchall()
                return {r[0] for r in results}
        except Exception as e:
            # 连接失败时，记录警告但返回空集合，让爬虫继续
            # 重复检查会在 _save_jobs_to_db 中进行
            logger.warning(f"Could not fetch existing source_ids (will check duplicates on save): {e}")
            return set()
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass
    
    def _deduplicate_jobs_by_content(self, jobs: List[JobItem]) -> List[JobItem]:
        """
        基于内容指纹去重（联合标题+JD）。
        比简单的标题去重更精确。
        """
        seen_fingerprints = {}
        unique_jobs = []
        
        for job in jobs:
            fingerprint = self._generate_content_fingerprint(job)
            
            if fingerprint not in seen_fingerprints:
                seen_fingerprints[fingerprint] = job
                unique_jobs.append(job)
            else:
                logger.debug(f"Content duplicate removed: {job.title[:30]}...")
        
        if len(jobs) != len(unique_jobs):
            logger.info(f"Content dedup: {len(jobs)} -> {len(unique_jobs)} jobs")
        
        return unique_jobs
    
    async def _save_jobs_to_db(self, jobs: List[JobItem]) -> int:
        """
        保存职位到数据库，自动去重。
        
        去重策略：
        1. source + source_id 唯一约束
        2. 内容指纹检查（标题+JD）
        
        支持 SSH 隧道连接（本地开发时使用）
        
        Returns:
            Number of new jobs saved
        """
        from app.database import SessionLocal, engine
        from app.models.job import Job
        from sqlalchemy import text
        import time
        
        if not jobs:
            return 0
        
        saved = 0
        
        # Use direct pymysql connection instead of SQLAlchemy session
        # This avoids connection pool issues and is more reliable for unstable networks
        import pymysql
        import hashlib
        import json
        from app.services.job_quality import is_complete_job_payload, job_payload_quality_reason
        
        max_retries = 3
        
        for job in jobs:
            job_payload = job.to_dict()
            if not is_complete_job_payload(job_payload):
                logger.debug(
                    "Skipping incomplete V2EX job: {} @ {} ({})",
                    job_payload.get("title"),
                    job_payload.get("company"),
                    job_payload_quality_reason(job_payload),
                )
                continue
            for attempt in range(max_retries):
                conn = None
                try:
                    # 使用 _get_db_connection 支持 SSH 隧道
                    conn = self._get_db_connection()
                    if conn is None:
                        logger.error("Failed to get database connection")
                        if attempt < max_retries - 1:
                            time.sleep(2.0)
                            continue
                        else:
                            break
                    
                    # 设置 autocommit=False 以便手动控制事务
                    conn.autocommit(False)
                    
                    with conn.cursor() as cursor:
                        # 检查是否已存在（通过 source_id）
                        cursor.execute(
                            "SELECT id FROM jobs WHERE source = %s AND source_id = %s LIMIT 1",
                            (job.source, job.source_id)
                        )
                        existing = cursor.fetchone()
                        
                        if existing:
                            logger.debug(f"Job already exists (source_id): {job.source_id}")
                            break  # Success, job already exists
                        
                        # 准备数据
                        job_data = job_payload
                        # Generate url_hash (required field)
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        job_data['url_hash'] = url_hash
                        
                        # Convert JSON fields (handle None and empty lists)
                        # City field: convert string to JSON array (database expects JSON)
                        if job_data.get('city'):
                            if isinstance(job_data['city'], str):
                                # Single city string -> JSON array with one element
                                job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                            elif isinstance(job_data['city'], list):
                                # Already a list -> JSON array
                                job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
                            else:
                                job_data['city'] = None
                        else:
                            job_data['city'] = None
                        
                        if job_data.get('tags'):
                            job_data['tags'] = json.dumps(job_data['tags'], ensure_ascii=False)
                        else:
                            job_data['tags'] = None
                        
                        if job_data.get('skills'):
                            job_data['skills'] = json.dumps(job_data['skills'], ensure_ascii=False)
                        else:
                            job_data['skills'] = None
                        
                        # Set defaults for required fields
                        if not job_data.get('job_type'):
                            job_data['job_type'] = 'full-time'
                        
                        # Ensure is_remote is boolean (0 or 1 for MySQL)
                        job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                        
                        # Build INSERT statement with all required fields
                        columns = [
                            'title', 'company', 'url', 'source', 'url_hash',
                            'city', 'salary_min', 'salary_max', 'salary_raw',
                            'description', 'benefits',
                            'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                            'company_size', 'company_industry',
                            'experience_required', 'education_required', 'job_type', 'is_remote',
                            'tags', 'skills', 'source_id',
                            'publisher_name', 'pub_date',
                            'contact_email', 'contact_phone', 'contact_wechat'
                        ]
                        
                        # Filter out columns with None values to avoid SQL syntax errors
                        # Build dynamic INSERT with only non-None values
                        insert_columns = []
                        insert_values = []
                        
                        for col in columns:
                            value = job_data.get(col)
                            # Always include required fields even if None
                            if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                insert_columns.append(col)
                                insert_values.append(value)
                            # For optional fields, only include if not None
                            elif value is not None:
                                insert_columns.append(col)
                                insert_values.append(value)
                        
                        placeholders = ', '.join(['%s'] * len(insert_columns))
                        column_names = ', '.join(insert_columns)
                        
                        insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                        cursor.execute(insert_sql, tuple(insert_values))
                        conn.commit()
                        saved += 1
                        logger.info(f"Saved: {job.title[:40]}... (total: {saved}/{len(jobs)})")
                        break  # Success
                    
                except pymysql.err.OperationalError as e:
                    if conn:
                        try:
                            conn.rollback()
                            conn.close()
                        except:
                            pass
                    
                    if attempt < max_retries - 1:
                        logger.warning(f"Connection error saving job {job.source_id} (attempt {attempt + 1}/{max_retries}): {e}, retrying...")
                        time.sleep(2.0)
                    else:
                        logger.error(f"Error saving job {job.source_id} after {max_retries} attempts: {e}")
                except Exception as e:
                    if conn:
                        try:
                            conn.rollback()
                            conn.close()
                        except:
                            pass
                    
                    # Log detailed error information for debugging
                    error_details = {
                        'source_id': job.source_id,
                        'title': job.title[:50] if job.title else 'N/A',
                        'error_type': type(e).__name__,
                        'error_message': str(e)
                    }
                    
                    # For SQL errors, try to log the problematic data
                    if 'ProgrammingError' in str(type(e)) or 'SQL' in str(e):
                        try:
                            job_data_sample = {
                                'title': job.title[:30] if job.title else None,
                                'company': job.company,
                                'tags': job.tags,
                                'skills': job.skills,
                                'is_remote': job.is_remote,
                            }
                            error_details['job_data_sample'] = job_data_sample
                        except:
                            pass
                    
                    logger.error(f"Error saving job {job.source_id}: {type(e).__name__}: {e}", extra=error_details)
                    break  # Other error, skip this job
                finally:
                    if conn:
                        try:
                            conn.close()
                        except:
                            pass
        
        return saved
    
    def _parse_experience(self, text: str) -> Optional[str]:
        """
        Parse experience requirement from text.
        
        Categories:
        - 实习: intern, 实习生
        - 应届: 应届, 校招, fresh graduate, entry level
        - 1-3年: 1-3年, junior, 初级
        - 3-5年: 3-5年, mid-level, 中级
        - 5-10年: 5-10年, senior, 高级, 资深
        - 10年+: 10年以上, principal, staff, 专家
        """
        text_lower = text.lower()
        
        # Check for combined patterns first: "实习/社招" or "[实习/社招]"
        combined_match = re.search(r'[\[【]?(实习|校招|社招)[/／](实习|校招|社招)[\]】]?', text)
        if combined_match:
            return f"{combined_match.group(1)}/{combined_match.group(2)}"
        
        # Check for intern/实习
        if any(kw in text_lower for kw in ["实习", "intern", "实习生", "internship"]):
            return "实习"
        
        # Check for 社招 (experienced hire)
        if "社招" in text_lower:
            return "社招"
        
        # Check for fresh graduate/应届
        if any(kw in text_lower for kw in ["应届", "校招", "fresh graduate", "entry level", "graduate", "毕业生"]):
            return "应届"
        
        # Check for experience years patterns
        exp_patterns = [
            (r'(\d+)\s*[-~到至]\s*(\d+)\s*年', lambda m: (int(m.group(1)), int(m.group(2)))),
            (r'(\d+)\s*年以上', lambda m: (int(m.group(1)), 99)),
            (r'(\d+)\+?\s*years?', lambda m: (int(m.group(1)), int(m.group(1)) + 2)),
        ]
        
        for pattern, extractor in exp_patterns:
            match = re.search(pattern, text_lower)
            if match:
                min_exp, max_exp = extractor(match)
                if min_exp == 0 or max_exp <= 1:
                    return "应届"
                elif max_exp <= 3:
                    return "1-3年"
                elif max_exp <= 5:
                    return "3-5年"
                elif max_exp <= 10:
                    return "5-10年"
                else:
                    return "10年+"
        
        # Check keywords for seniority level
        if any(kw in text_lower for kw in ["junior", "初级", "助理"]):
            return "1-3年"
        if any(kw in text_lower for kw in ["mid-level", "中级", "intermediate"]):
            return "3-5年"
        if any(kw in text_lower for kw in ["senior", "高级", "资深", "sr."]):
            return "5-10年"
        if any(kw in text_lower for kw in ["principal", "staff", "专家", "架构师", "技术总监", "director", "lead"]):
            return "10年+"
        
        return None
    
    def _parse_time(self, item) -> Optional[datetime]:
        """Parse relative time from V2EX item."""
        time_tag = item.select_one("span.topic_info span")
        if not time_tag:
            return None
        
        time_text = time_tag.get_text(strip=True)
        # Use UTC time to avoid timezone issues when comparing
        now = datetime.utcnow()
        
        # V2EX uses relative time like "3 小时前", "2 天前"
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
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        Fetch detailed job information from a V2EX topic page.
        
        This gets the full job description from the post content.
        """
        try:
            async with httpx.AsyncClient(
                headers=self.headers,
                proxies=self.proxy_url,
                timeout=30.0,
                follow_redirects=True,
                verify=False  # Disable SSL verification for LibreSSL compatibility
            ) as client:
                logger.debug(f"Fetching V2EX job detail: {job_url}")
                response = await client.get(job_url)
                response.raise_for_status()
                
                soup = BeautifulSoup(response.text, "lxml")
                
                # Get title
                title_tag = soup.select_one("h1")
                if not title_tag:
                    return None
                raw_title = title_tag.get_text(strip=True)
                
                # Get content
                content_tag = soup.select_one("div.topic_content")
                description = ""
                if content_tag:
                    # 先解码 Cloudflare 保护的邮箱
                    decode_cloudflare_emails_in_soup(content_tag)
                    # Convert to text, preserving line breaks
                    description = content_tag.get_text(separator="\n", strip=True)
                
                # Get author
                author_tag = soup.select_one("div.header small a")
                author = author_tag.get_text(strip=True) if author_tag else None
                
                # Get post time
                time_tag = soup.select_one("div.header small span")
                pub_date = None
                if time_tag:
                    # V2EX shows "at 2024-01-15 12:30:00 +08:00" format
                    time_text = time_tag.get("title", "")
                    try:
                        if time_text:
                            # Parse with timezone, then convert to naive UTC
                            pub_date_aware = datetime.fromisoformat(time_text.replace(" +08:00", "+08:00"))
                            # Convert to naive UTC datetime for consistency
                            if pub_date_aware.tzinfo:
                                # Convert to UTC and remove timezone info
                                pub_date = pub_date_aware.astimezone().replace(tzinfo=None)
                            else:
                                pub_date = pub_date_aware
                    except Exception as e:
                        logger.debug(f"Failed to parse pub_date: {e}")
                        pass
                
                # Parse title
                parsed = self._parse_title(raw_title)
                
                # Also parse description for additional info
                desc_parsed = self._parse_title(description) if description else {}
                
                # Try to extract actual job title from content if title looks like a description
                actual_title = parsed["title"]
                title_keywords = ["工程师", "开发", "设计师", "产品", "运营", "实习生", "经理", "总监", "架构师"]
                if not any(kw in actual_title for kw in title_keywords):
                    # Title doesn't look like a job title, try to extract from content
                    extracted_title = self._extract_job_title_from_content(description)
                    if extracted_title:
                        actual_title = extracted_title
                
                # Extract skills from full description
                skills = self.extract_skills(description)
                
                # Extract topic ID
                source_id = None
                id_match = re.search(r'/t/(\d+)', job_url)
                if id_match:
                    source_id = id_match.group(1)
                
                # Merge tags from title and description
                all_tags = list(dict.fromkeys(
                    parsed.get("tags", []) + desc_parsed.get("tags", []) + (skills[:3] if skills else [])
                ))[:10]
                
                # Determine city: title > description pattern > content extraction
                city = parsed["city"] or desc_parsed.get("city") or self._extract_city_from_content(description)
                
                # Determine remote status
                is_remote = parsed["is_remote"] or "远程" in description or "remote" in description.lower()
                # But exclude if explicitly not remote
                if any(kw in description for kw in ["不能远程", "不支持远程", "非远程", "no remote", "onsite only"]):
                    is_remote = False
                
                # Extract experience from description if not found in title
                experience = parsed.get("experience") or self._parse_experience(description)
                
                await asyncio.sleep(1 / self.RATE_LIMIT)
                
                return JobItem(
                    title=actual_title,
                    raw_title=raw_title,  # Keep original title
                    company=parsed["company"] or self._extract_company_from_content(description) or "未知公司",
                    url=job_url,
                    source=self.SOURCE_NAME,
                    city=city,
                    salary_min=parsed["salary_min"] or desc_parsed.get("salary_min"),
                    salary_max=parsed["salary_max"] or desc_parsed.get("salary_max"),
                    salary_raw=parsed["salary_raw"] or desc_parsed.get("salary_raw"),
                    description=description,
                    is_remote=is_remote,
                    tags=all_tags,
                    skills=skills,
                    experience_required=experience,
                    source_id=source_id,
                    publisher_name=author,
                    pub_date=pub_date,
                )
                
        except Exception as e:
            logger.error(f"Error fetching V2EX detail {job_url}: {e}")
            return None
    
    def _extract_job_title_smart(self, title: str) -> Optional[str]:
        """
        Smart extraction: for long titles with multiple parts, 
        try to find the actual job title from segments.
        
        Example: "国内头部 AI 搜索团队招聘！ DeepSeek 官方搜索技术伙伴， base 杭州，高并发开发岗"
        -> "高并发开发岗"
        """
        # Job title indicators (real job titles)
        job_indicators = [
            '岗', '工程师', '开发', '设计师', '产品经理', '运营', '测试', '架构师',
            '总监', '经理', '研发', '算法', 'engineer', 'developer'
        ]
        
        # Exclude patterns (these are not job titles)
        exclude_patterns = [
            '实习生和应届生', '应届生和实习生', '实习生或应届生',
            '实习生', '应届生'  # Standalone, not a real job title
        ]
        
        # Split by common delimiters
        parts = re.split(r'[，,、；;]', title)
        
        # If multiple parts, check for job title indicators
        if len(parts) >= 2:
            # First try from the end (often has the actual job title)
            for part in reversed(parts[-3:]):
                part = part.strip()
                # Skip excluded patterns
                if part in exclude_patterns:
                    continue
                if any(ind in part.lower() for ind in job_indicators):
                    if 3 <= len(part) <= 30:
                        return part
            
            # If not found, try from the beginning (for "UI，运营，测试，开发，实习生和应届生")
            # Extract the job list before "实习生和应届生"
            combined = '，'.join(parts)
            match = re.search(r'^(.+?)(?:，\s*(?:实习生和应届生|应届生和实习生|实习生|应届生))?$', combined)
            if match:
                jobs_part = match.group(1).strip()
                if jobs_part and jobs_part != title:
                    return jobs_part
        
        return None
    
    def _clean_job_title(self, title: str, company: Optional[str] = None) -> str:
        """
        Clean up job title by removing city, company, and recruitment keywords.
        
        Examples:
        - "荷兰招中高级 QA（内推）" -> "中高级 QA"
        - "Phinomenon 2026 intake：macOS app 工程师..." -> "macOS app 工程师..."
        - "杭州古茗招前端大佬一位" -> "前端大佬"
        - "上海外企招聘: Golang 和前端..." -> "Golang 和前端..."
        """
        # First try smart extraction for long titles with multiple parts
        smart_title = self._extract_job_title_smart(title)
        if smart_title:
            # Use the smart-extracted title as starting point
            cleaned = smart_title
        else:
            cleaned = title
        
        # Remove ALL brackets content at start: [xxx] 【xxx】 ［xxx］ (loop until none left)
        # Include both half-width and full-width brackets
        while True:
            new_cleaned = re.sub(r'^[\[【［][^\]】］]+[\]】］]\s*', '', cleaned)
            if new_cleaned == cleaned:
                break
            cleaned = new_cleaned
        
        # Remove parentheses at start: （深圳招聘） (xxx)
        while True:
            new_cleaned = re.sub(r'^[（(][^）)]+[）)]\s*', '', cleaned)
            if new_cleaned == cleaned:
                break
            cleaned = new_cleaned
        
        # Remove markdown headers: "## xxx" "### xxx"
        cleaned = re.sub(r'^#+\s*', '', cleaned)
        
        # Remove leading "寻" "找" "招" "求" "急聘" "我司急需" etc
        cleaned = re.sub(r'^(?:寻|找|求)\s*', '', cleaned)
        cleaned = re.sub(r'^(?:急聘|急招|急急急?招|诚聘|我司急需要?一个?)\s*[！!]?\s*', '', cleaned)
        
        # Remove leading "|" or "｜" (full-width) and pipe-separated metadata
        # Pattern: "|北京|20薪| Java" -> "Java"
        # First handle complete pattern, then single pipes
        cleaned = re.sub(r'^(?:[|｜][^|｜]+)+[|｜]\s*', '', cleaned)
        # Handle remaining single pipe at start
        cleaned = re.sub(r'^[|｜]\s*', '', cleaned)
        # Also remove "xxx|xxx|" pattern after city removal (e.g., "北京|20薪| xxx")
        cleaned = re.sub(r'^[^|｜]+(?:[|｜][^|｜]+)*[|｜]\s*(?=[A-Za-z\u4e00-\u9fa5])', '', cleaned)
        
        # Remove leading emoji (fire, star, etc.)
        cleaned = re.sub(r'^[\U0001F300-\U0001F9FF\U00002600-\U000027BF\U0001F600-\U0001F64F]+\s*', '', cleaned)
        
        # Remove parentheses with non-job content: "（明天港交所挂牌上市）" etc
        cleaned = re.sub(r'[（(][^）)]*(?:上市|挂牌|融资|估值|股|IPO)[^）)]*[）)]\s*', '', cleaned)
        
        # Remove "城市·招" pattern: "顺德·招" -> ""
        cleaned = re.sub(r'^[\u4e00-\u9fa5]{2,4}[·•]\s*(?:招|聘)\s*', '', cleaned)
        
        # Remove informal prefixes: "帮朋友发：" "帮转：" "代发：" etc
        cleaned = re.sub(r'^(?:帮朋友发|帮转|代发|转发|朋友公司|继续)[：:]\s*', '', cleaned)
        cleaned = re.sub(r'^继续(?:招聘|招)\s*', '', cleaned)  # "继续招聘xxx"
        # Remove "先入职xxx后入职xxx" pattern
        cleaned = re.sub(r'^[,，]?\s*先入职.{2,10}后入职.{2,10}[,，]\s*', '', cleaned)
        # Remove descriptive prefixes: "前红米总经理王腾的创业团队招" -> extract job title
        # Only match "的团队招" or "的创业团队招", not standalone "xxx团队招聘"
        cleaned = re.sub(r'^.{0,30}(?:的创业团队|的团队)(?:招|招聘)\s*', '', cleaned)
        
        # Remove company name if provided (including with dash separator)
        if company and company in cleaned:
            # Try to remove "公司名-" or "公司名—" pattern first
            cleaned = re.sub(rf'^{re.escape(company)}[-—]\s*', '', cleaned)
            # Try to remove "公司名 " (with space) pattern
            cleaned = re.sub(rf'^{re.escape(company)}\s+', '', cleaned)
            # Also remove standalone company name
            cleaned = cleaned.replace(company, '').strip()
        
        # Remove department prefix like "智能-" from "智能-AI 可观测..."
        # Must be AFTER company name removal
        cleaned = re.sub(r'^(?:智能|云|基础设施|平台|数据|技术|研发|产品)[-—]\s*', '', cleaned)
        
        # Remove year + intake pattern: "2026 intake：" or "2025："
        cleaned = re.sub(r'\d{4}\s*(?:intake|年)?[：:]\s*', '', cleaned)
        
        # Remove city names at start (including compound cities like 广深=广州+深圳)
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
                  "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海",
                  "香港", "台北", "新加坡", "东京", "荷兰", "美国", "英国", "德国", "日本", "加拿大",
                  "广深", "北上广深", "北上广", "北上"]
        for city in cities:
            if cleaned.startswith(city):
                cleaned = cleaned[len(city):].strip()
                # Also remove leading dash: "西安-数字芯片..." -> "数字芯片..."
                cleaned = re.sub(r'^[-—]\s*', '', cleaned)
                break
        
        # Remove leading recruitment keywords: 招/招聘/诚聘/急招/内推
        cleaned = re.sub(r'^(?:招聘|诚聘|急招|内推|招)\s*[：:,，]?\s*', '', cleaned)
        
        # Remove "市xxx区招聘" pattern at start
        cleaned = re.sub(r'^市?[\u4e00-\u9fa5]{1,4}[区县](?:招聘)?\s*', '', cleaned)
        
        # Remove "xxx项目招聘" pattern at start: "静态住宅 IP 项目招聘" -> ""
        # Note: Don't remove "团队" as it's often part of job title (e.g., "智算安全容器团队")
        cleaned = re.sub(r'^.{2,20}项目(?:招聘|诚聘|急招)\s*', '', cleaned)
        
        # Remove company suffixes at start: xxx公司/xxx科技 + 招聘
        cleaned = re.sub(r'^[\u4e00-\u9fa5]{2,15}(?:公司|科技|网络|集团|互联网|外企)\s*(?:招聘|诚聘|急招)?[：:,，]?\s*', '', cleaned)
        
        # Remove "公司名诚招：" pattern at start (e.g. "番高领航诚招：")
        # Also match standalone "诚招：" after company name is removed
        cleaned = re.sub(r'^(?:[\u4e00-\u9fa5]{2,10})?(?:诚招|招聘|急招)[：:]\s*', '', cleaned)
        
        # Remove filler words at start: 使用的/的/和/岗位上新/技术栈和 (loop until no change)
        while True:
            new_cleaned = re.sub(r'^(?:使用的|的|和|岗位上新|上新|技术栈和|技术栈)\s*[~～]?\s*', '', cleaned)
            if new_cleaned == cleaned:
                break
            cleaned = new_cleaned
        # Also remove trailing "岗位上新"
        cleaned = re.sub(r'岗位上新[~～]*$', '', cleaned).strip()
        
        # Remove salary prefix: "月 base 16-28k/ xxx" or "总包 40-50w / xxx"
        cleaned = re.sub(r'^(?:月\s*base|总包)\s*\d+[-~到至]\d+\s*[kKwW万]?\s*/\s*', '', cleaned).strip()
        
        # Remove district prefix: "浦东-xxx"
        districts = ["浦东", "徐汇", "静安", "长宁", "杨浦", "虹口", "闵行", "宝山", "嘉定", "松江",
                     "南山", "福田", "龙岗", "宝安", "罗湖", "龙华",
                     "天河", "海珠", "越秀", "白云", "番禺", "黄埔",
                     "滨江", "西湖", "余杭", "萧山", "拱墅"]
        for district in districts:
            cleaned = re.sub(rf'^{district}[-—]\s*', '', cleaned)
        
        # Remove "开源社区"、《xxx》、"远程" prefix patterns
        cleaned = re.sub(r'^开源社区\s*', '', cleaned)
        cleaned = re.sub(r'^《[^》]+》\s*', '', cleaned)
        cleaned = re.sub(r'^远程\s*', '', cleaned)
        
        # Remove trailing parentheses with location/extra info/benefits
        # （香港，公司可提供 EP）、（17 天春节假期/周末双休/弹性打卡/五险一金/育儿假）
        cleaned = re.sub(r'[（(][^）)]*(?:香港|台湾|新加坡|远程|remote|可提供|签证|visa|假期|双休|打卡|五险|六险|育儿|福利|待遇)[^）)]*[）)]$', '', cleaned, flags=re.IGNORECASE).strip()
        
        # Remove trailing （内推）(内推)
        cleaned = re.sub(r'[（(]内推[）)]$', '', cleaned).strip()
        
        # Remove trailing salary info: (25-40K) (15k-25k) (20-30W)
        cleaned = re.sub(r'[（(]\s*\d+\s*[-~到至]\s*\d+\s*[kKwW万]?\s*[）)]$', '', cleaned).strip()
        
        # Remove trailing salary with 年薪/月薪: "30-50 万年薪" "15-25k月薪"
        cleaned = re.sub(r'\s*\d+\s*[-~到至]\s*\d+\s*[kKwW万]?\s*(?:年薪|月薪|薪资)?$', '', cleaned).strip()
        
        # Remove trailing job type suffix: "- 全职岗位" "- 实习岗位" "（全职）"
        cleaned = re.sub(r'\s*[-—]\s*(?:全职|兼职|实习)?岗位$', '', cleaned).strip()
        cleaned = re.sub(r'[（(](?:全职|兼职|实习)[)）]$', '', cleaned).strip()
        
        # Remove trailing "实习生和应届生" or "，实习生和应届生"
        cleaned = re.sub(r'[,，]\s*(?:实习生和应届生|实习生|应届生)$', '', cleaned).strip()
        
        # Clean up informal descriptions: "大佬一位" "大牛一枚" "若干" "大量招人" etc
        cleaned = re.sub(r'(?:大佬|大牛|小伙伴|同学)(?:一位|一枚|一名|若干|多名|数名)?', '', cleaned).strip()
        cleaned = re.sub(r'(?:一位|一枚|一名|若干|多名|数名)$', '', cleaned).strip()
        cleaned = re.sub(r'^(?:招)?一枚\s*', '', cleaned).strip()  # "招一枚资深xxx"
        cleaned = re.sub(r'^(?:招)?(?:一名|一位|两名|两位|若干)\s*', '', cleaned).strip()  # "招一名/两位xxx"
        cleaned = re.sub(r'^(?:招)?募一位\s*', '', cleaned).strip()  # "招募一位xxx"
        cleaned = re.sub(r'^大量招\s*', '', cleaned).strip()  # "大量招 xxx"
        cleaned = re.sub(r'(?:大量|持续|长期)?招人$', '', cleaned).strip()
        cleaned = re.sub(r'的朋友[，,]?.*$', '', cleaned).strip()  # "Agent开发的朋友，快来投递"
        cleaned = re.sub(r'\s*大神[！!]?$', '', cleaned).strip()  # 移除末尾 "大神"
        
        # Remove "（N 名）" or "(1名)" count indicators
        cleaned = re.sub(r'[（(]\s*\d+\s*名?\s*[）)]', '', cleaned).strip()
        
        # Remove "base xxx" / "BASE xxx" at end
        cleaned = re.sub(r'[,，]?\s*[Bb][Aa][Ss][Ee]\s*[\u4e00-\u9fa5]{2,4}$', '', cleaned).strip()
        
        # Remove casual phrases: "感兴趣的可以聊一聊" "有兴趣可以聊聊" "欢迎投递" etc
        # IMPORTANT: Must be BEFORE "招聘" removal, so "xxx招聘，感兴趣的可以聊" removes the comma part first
        cleaned = re.sub(r'[,，]?\s*(?:感兴趣|有兴趣)?的?(?:可以|欢迎)?(?:聊一聊|聊聊|私聊|来聊|联系|投递|详聊|细聊).*$', '', cleaned).strip()
        cleaned = re.sub(r'[,，]?\s*(?:欢迎|期待)(?:投递|加入|咨询|了解).*$', '', cleaned).strip()
        
        # Remove trailing 招聘/招募/招聘啦/招募中 (AFTER casual phrase removal)
        cleaned = re.sub(r'(?:招聘|招募)[啦了中]?[!！]?$', '', cleaned).strip()
        # Remove "招聘（城市）" pattern at end
        cleaned = re.sub(r'\s*招聘[（(][^）)]+[）)]$', '', cleaned).strip()
        # Remove trailing exclamation marks
        cleaned = re.sub(r'[!！]+$', '', cleaned).strip()
        
        # Remove trailing descriptive phrases: "待遇丰厚" "薪资优厚" "福利好" etc
        cleaned = re.sub(r'[!！~～]?\s*(?:待遇|薪资|福利)(?:丰厚|优厚|优越|不错|很好|好).*$', '', cleaned).strip()
        
        # Remove "急招xxx" pattern in job title
        cleaned = re.sub(r'(?:急急急?招|急招)\s*', '', cleaned).strip()
        
        # Format job level: ", p6" -> " P6"
        cleaned = re.sub(r'[,，]\s*([pP])(\d+)', lambda m: f' {m.group(1).upper()}{m.group(2)}', cleaned)
        
        # Remove project description after comma: ",做面向xxx项目,WLB,后期可远程"
        cleaned = re.sub(r'[,，](?:做|负责|参与).+$', '', cleaned).strip()
        
        # Remove WLB, 后期可远程 etc
        cleaned = re.sub(r'[,，]\s*(?:WLB|后期可?远程|可远程|弹性|不打卡).+$', '', cleaned, flags=re.IGNORECASE).strip()
        
        # Remove trailing company indicators: ~~xxx厂, ~xxx公司 etc
        cleaned = re.sub(r'[~～]+[\u4e00-\u9fa5]{2,15}(?:厂|公司|科技|网络|集团)$', '', cleaned).strip()
        
        # Remove trailing city names: "-杭州" "-北京" "-深圳"
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
                  "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海"]
        for city in cities:
            cleaned = re.sub(rf'[-—]{city}$', '', cleaned).strip()
        
        # Remove "(兼职可聊)" "(可兼职)" etc
        cleaned = re.sub(r'[（(][^）)]*(?:兼职|可聊|可谈|面议)[^）)]*[）)]$', '', cleaned).strip()
        
        # Remove leading/trailing tildes and special chars
        cleaned = re.sub(r'^[~～\s]+|[~～\s]+$', '', cleaned)
        
        # Clean up multiple spaces
        cleaned = re.sub(r'\s+', ' ', cleaned).strip()
        
        # If cleaned is empty or too short, return original
        if len(cleaned) < 2:
            return title
        
        return cleaned
    
    def _extract_job_title_from_content(self, content: str) -> Optional[str]:
        """Try to extract actual job title from job description."""
        # Look for patterns like "招聘：xxx" or "岗位：xxx"
        patterns = [
            r'招聘[：:]\s*([^\n（(]+(?:[（(][^）)]+[）)])?)',  # 招聘：全栈开发实习生 (Next.js + Node.js 方向)
            r'岗位[名称]*[：:]\s*([^\n]+)',  # 岗位：xxx
            r'职位[名称]*[：:]\s*([^\n]+)',  # 职位：xxx
            r'(?:急招|诚聘|招募)[：:\s]*([^\n,，。]+(?:工程师|开发|设计师|产品|运营|实习生|经理|总监))',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, content[:2000])  # Check first 2000 chars
            if match:
                title = match.group(1).strip()
                # Clean up
                title = re.sub(r'\s+', ' ', title)
                if 3 <= len(title) <= 50:
                    return title
        
        return None
    
    def _extract_company_from_content(self, content: str) -> Optional[str]:
        """Try to extract company name from job description."""
        # Look for patterns like "公司名称：xxx" or "我们是「xxx」"
        # Note: Include various colon variants (：:∶)
        patterns = [
            # Explicit company mention
            r'公司[名称]*[：:∶]\s*([^\n,，。 ]+)',
            r'招聘公司[：:∶]\s*([^\n,，。 ]+)',
            r'公司简介[：:∶]\s*([^\n,，。 ]+)',
            # "我们是xxx" patterns
            r'我们是\s*[「『""]([^」』""]+)[」』""]',  # 我们是「xxx」
            r'我们是\s*([^\s,，。、]{2,15}公司)',  # 我们是xxx公司
            r'我们是\s*([^\s,，。、]{2,15}科技)',  # 我们是xxx科技
            r'我们是\s*([^\s,，。、]{2,15}网络)',  
            r'我们是\s*([^\s,，。、]{2,15}集团)',
            # "xxx公司/科技/..." at the start of content
            r'^([^\s,，。、]{2,20}(?:公司|科技|网络|集团|互联网|金融|教育|医疗))',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, content[:1000])  # Only check first 1000 chars
            if match:
                company = match.group(1).strip()
                # Clean up and validate
                company = re.sub(r'[「」『』""（）()]', '', company)
                # Remove prefixes like "公司：" "公司∶"
                company = re.sub(r'^公司[：∶:]\s*', '', company)
                if 2 <= len(company) <= 30:  # Reasonable company name length
                    # Skip if it looks like a description
                    skip_words = ["招聘", "实习", "工程师", "开发", "一家", "位于", "致力于"]
                    if not any(sw in company for sw in skip_words):
                        return company
        
        return None
    
    def _extract_city_from_content(self, content: str) -> Optional[str]:
        """Try to extract city from job description."""
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州",
                  "天津", "重庆", "厦门", "青岛", "长沙", "郑州", "合肥", "佛山", "东莞", "珠海"]
        
        # Look for city patterns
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
        
        # Direct city mention
        for city in cities:
            if city in content[:500]:  # Check first 500 chars
                return city
        
        return None

"""
Eleduck (电鸭社区) Job Scraper with Playwright - 使用浏览器自动化抓取动态内容

这个版本使用 Playwright 来处理客户端渲染的内容。
需要安装: pip install playwright && playwright install chromium
"""
import re
import asyncio
from datetime import datetime
from typing import List, Optional, Dict, Any, Tuple
from urllib.parse import urljoin

from loguru import logger
from playwright.async_api import async_playwright, Page

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper


@register_scraper("eleduck_playwright")
class EleduckPlaywrightScraper(BaseScraper):
    """Scraper for Eleduck using Playwright for dynamic content."""
    
    SOURCE_NAME = "eleduck"
    SOURCE_URL = "https://eleduck.com"
    RATE_LIMIT = 3.0  # 更保守的速率限制
    
    # 电鸭招聘频道
    JOBS_CHANNEL_URL = "https://eleduck.com/jobs-channel"
    
    def __init__(self, proxy_url: Optional[str] = None, headless: bool = True):
        super().__init__(proxy_url)
        self.headless = headless
        self.browser = None
        self.context = None
    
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
                
                # 优先使用系统 Chrome（更稳定）
                import os
                chrome_paths = [
                    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                    "/Applications/Chromium.app/Contents/MacOS/Chromium",
                ]
                
                browser_launched = False
                
                # 尝试系统 Chrome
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
                
                # 如果系统 Chrome 失败，尝试 Playwright Chromium
                if not browser_launched:
                    try:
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
    
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3,
        fetch_detail: bool = False  # 是否深度解析详情
    ) -> List[JobItem]:
        """
        使用 Playwright 抓取电鸭招聘列表（使用正确的招聘频道）
        
        Args:
            keyword: 搜索关键词
            city: 城市筛选
            page: 页码
            max_retries: 最大重试次数
            fetch_detail: 是否进入详情页深度解析（提取完整JD、联系方式等）
        
        Returns:
            JobItem 列表
        """
        jobs = []
        
        try:
            await self._init_browser()
            
            # 使用正确的招聘频道URL
            if page > 1:
                url = f"{self.JOBS_CHANNEL_URL}?page={page}"
            else:
                url = self.JOBS_CHANNEL_URL
            
            logger.info(f"Fetching Eleduck jobs from page {page}: {url}")
            
            # 创建新页面
            page_obj = await self.context.new_page()
            
            try:
                # 先访问首页建立session（避免403）
                await page_obj.goto(self.SOURCE_URL, wait_until='domcontentloaded', timeout=30000)
                await asyncio.sleep(1)
                
                # 再访问招聘页面
                await page_obj.goto(url, wait_until='domcontentloaded', timeout=30000)
                
                # 等待内容加载
                await asyncio.sleep(3)
                
                # 提取所有职位
                posts = await self._extract_posts(page_obj)
                
                logger.info(f"Found {len(posts)} posts on page {page}")
                
                # 解析每个职位
                for post_data in posts:
                    try:
                        # 如果需要深度解析，进入详情页
                        if fetch_detail:
                            job = await self.fetch_job_detail(post_data['url'])
                        else:
                            job = self._parse_post_data(post_data)
                        
                        if job:
                            # 应用筛选
                            if keyword and keyword.lower() not in job.title.lower():
                                continue
                            if city and job.city and city not in job.city:
                                continue
                            jobs.append(job)
                    except Exception as e:
                        logger.warning(f"Failed to parse post: {e}")
                        continue
                
                logger.info(f"Extracted {len(jobs)} jobs from Eleduck page {page}")
                
            finally:
                await page_obj.close()
            
            # 速率限制
            await asyncio.sleep(self.RATE_LIMIT)
            
        except Exception as e:
            logger.error(f"Error fetching Eleduck with Playwright: {e}", exc_info=True)
        
        return jobs
    
    async def _extract_posts(self, page: Page) -> List[Dict[str, Any]]:
        """从页面提取职位数据"""
        posts = []
        
        try:
            # 等待职位列表加载
            await page.wait_for_selector('.post-item', timeout=10000)
            
            # 提取所有职位元素
            post_elements = await page.query_selector_all('.post-item')
            
            logger.info(f"Found {len(post_elements)} post elements")
            
            for element in post_elements:
                try:
                    # 提取标题和链接（从 h2.post-title a 或直接从 a）
                    link_elem = await element.query_selector('a[href*="/posts/"], a[href*="/tposts/"]')
                    
                    if not link_elem:
                        continue
                    
                    title = await link_elem.inner_text()
                    href = await link_elem.get_attribute('href')
                    
                    if not title or not href:
                        continue
                    
                    # 检查是否有"招聘"标签或类别标识
                    category_elem = await element.query_selector('.category, .tag, [class*="category"], [class*="tag"]')
                    category_text = ""
                    if category_elem:
                        category_text = await category_elem.inner_text()
                    
                    # 提取内容（如果有）
                    content = ""
                    content_elem = await element.query_selector('.body, .content, [class*="content"]')
                    if content_elem:
                        content = await content_elem.inner_text()
                    
                    # 构建完整 URL
                    post_url = urljoin(self.SOURCE_URL, href)
                    post_id = href.split('/')[-1]
                    
                    posts.append({
                        'id': post_id,
                        'title': title.strip(),
                        'url': post_url,
                        'content': content.strip() if content else title.strip(),
                        'category': category_text.strip() if category_text else "",
                    })
                    
                    logger.debug(f"Extracted post: {title[:50]}...")
                
                except Exception as e:
                    logger.debug(f"Error extracting post element: {e}")
                    continue
        
        except Exception as e:
            logger.error(f"Error extracting posts from page: {e}")
        
        return posts
    
    def _parse_post_data(self, post_data: Dict[str, Any]) -> Optional[JobItem]:
        """解析职位数据"""
        try:
            title = post_data.get('title', '').strip()
            url = post_data.get('url', '')
            post_id = post_data.get('id', '')
            content = post_data.get('content', '')
            
            if not title or not url:
                return None
            
            # 过滤非招聘帖
            if not self._is_job_post(title):
                return None
            
            # 提取公司名
            company = self._extract_company_from_title(title)
            
            # 提取城市
            city = self._extract_city_from_text(title + " " + content)
            
            # 提取薪资
            salary_info = self._extract_salary(title + " " + content)
            
            # 判断是否远程
            is_remote = any(kw in title.lower() or kw in content.lower() 
                          for kw in ['远程', 'remote', '在家'])
            
            # 提取技能
            skills = self.extract_skills(title + " " + content)
            
            # 清理标题
            clean_title = self._clean_job_title(title, company)
            
            return JobItem(
                title=clean_title or title,
                raw_title=title,
                company=company or "未知公司",
                url=url,
                source=self.SOURCE_NAME,
                city=city,
                salary_min=salary_info.get('min'),
                salary_max=salary_info.get('max'),
                salary_raw=salary_info.get('raw'),
                description=content,
                is_remote=is_remote,
                remote_type="远程" if is_remote else None,
                skills=skills,
                source_id=post_id,
            )
            
        except Exception as e:
            logger.error(f"Error parsing post data: {e}", exc_info=True)
            return None
    
    def _is_job_post(self, title: str) -> bool:
        """
        判断是否是招聘帖子
        
        注意：由于使用的是 jobs-channel 招聘频道，大部分帖子都是招聘，
        所以采用宽松策略，只排除明显不是招聘的帖子
        """
        title_lower = title.lower()
        
        # 极少数需要排除的关键词（在招聘频道中出现的非招聘帖）
        exclude_keywords = [
            "咨询", "请教", "求助", "建议", "讨论", "分享",
            "有没有", "怎么办", "如何", "吐槽",
        ]
        
        # 如果标题很短且包含排除关键词，可能不是招聘
        if len(title) < 15 and any(kw in title_lower for kw in exclude_keywords):
            return False
        
        # 招聘频道的帖子默认都是招聘（宽松策略）
        # 只要不是明显的讨论帖，都认为是招聘
        return True
    
    def _extract_company_from_title(self, title: str) -> Optional[str]:
        """从标题提取公司名"""
        # Pattern 1: [公司名] or 【公司名】
        bracket_match = re.search(r'[\[【]([^\]】]+)[\]】]', title)
        if bracket_match:
            company = bracket_match.group(1).strip()
            if self._is_valid_company(company):
                return company
        
        # Pattern 2: 公司名 + 招聘
        company_match = re.search(r'^([^\s\[【（(]{2,15})\s*(?:招聘|诚聘|急招)', title)
        if company_match:
            company = company_match.group(1).strip()
            if self._is_valid_company(company):
                return company
        
        return None
    
    def _is_valid_company(self, name: str) -> bool:
        """验证公司名是否有效"""
        if not name or len(name) < 2:
            return False
        
        skip_words = ["招聘", "工程师", "开发", "设计师", "远程", "兼职", "实习"]
        if any(word in name for word in skip_words):
            return False
        
        return True
    
    def _extract_city_from_text(self, text: str) -> Optional[str]:
        """从文本提取城市"""
        cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州"]
        for city in cities:
            if city in text:
                return city
        return None
    
    def _extract_salary(self, text: str) -> Dict[str, Any]:
        """提取薪资信息"""
        # 匹配格式: 15k-25k, 15-25k, 15K-25K
        salary_pattern = r'(\d+)[kKwW万]?\s*[-~至到]\s*(\d+)[kKwW万]?'
        match = re.search(salary_pattern, text)
        
        if match:
            min_sal = int(match.group(1))
            max_sal = int(match.group(2))
            
            # 判断单位
            if 'w' in text.lower() or '万' in text:
                min_sal *= 1000
                max_sal *= 1000
            
            return {
                'min': min_sal,
                'max': max_sal,
                'raw': match.group(0),
            }
        
        return {'min': None, 'max': None, 'raw': None}
    
    def _clean_job_title(self, title: str, company: Optional[str]) -> Optional[str]:
        """清理职位标题"""
        # 移除公司名
        if company:
            title = title.replace(f"[{company}]", "")
            title = title.replace(f"【{company}】", "")
            title = title.replace(company, "")
        
        # 移除常见前缀
        title = re.sub(r'^[\[【]?(?:招聘|诚聘|急招|内推)[\]】]?\s*', '', title)
        
        # 移除地点信息
        title = re.sub(r'[\[【（(]?(?:北京|上海|深圳|广州|杭州|远程|Remote)[\]】）)]?\s*', '', title)
        
        # 移除薪资信息
        title = re.sub(r'\d+[kKwW万]?\s*[-~至到]\s*\d+[kKwW万]?', '', title)
        
        # 清理多余空格
        title = re.sub(r'\s+', ' ', title).strip()
        
        return title if title else None
    
    def _extract_job_title_and_company(self, title: str, description: str) -> Tuple[Optional[str], Optional[str]]:
        """
        从标题和描述中提取职位名称和公司名
        
        电鸭的标题格式通常是：
        - 精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队
        - 社区帖子招聘招直播切片剪辑
        - 【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件
        - 【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴
        
        格式分析：
        1. 可能有类别前缀：精选职位推荐、社区帖子招聘、简历智能匹配
        2. 可能有标签：【免费推荐/全职远程】、【急招/全职】
        3. 薪资/职位名称/公司名 或 职位名称 或 公司｜职位｜其他
        """
        job_title = None
        company_name = None
        
        # 移除类别前缀
        clean_title = title
        category_prefixes = ['精选职位推荐', '社区帖子招聘', '简历智能匹配', '社区帖子']
        for prefix in category_prefixes:
            if clean_title.startswith(prefix):
                clean_title = clean_title[len(prefix):]
                break
        
        # 移除标签（【xxx】）
        clean_title = re.sub(r'^【[^】]+】', '', clean_title).strip()
        
        # 处理特殊分隔符 ｜ (全角竖线)
        if '｜' in clean_title:
            parts = [p.strip() for p in clean_title.split('｜') if p.strip()]
            if len(parts) >= 2:
                # 格式: 公司｜职位｜其他
                # 第一个部分如果包含"公司"关键词，则是公司名
                if any(kw in parts[0] for kw in ['公司', '团队', '科技', 'Inc', 'Ltd', 'Co']):
                    company_name = parts[0]
                    job_title = parts[1] if len(parts) > 1 else None
                else:
                    # 否则第一个可能是职位
                    job_title = parts[0]
                    if len(parts) > 1 and any(kw in parts[1] for kw in ['公司', '团队', '科技']):
                        company_name = parts[1]
                
                return job_title, company_name
        
        # 处理 | (半角竖线) 分隔符
        if '|' in clean_title:
            # 先移除薪资部分（包括 /月、/年 等后缀）
            title_without_salary = re.sub(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?(?:/[月年])?', '', clean_title)
            parts = [p.strip() for p in title_without_salary.split('|') if p.strip()]
            if len(parts) >= 1:
                # 第一部分可能是空的（如果薪资在最前面）
                if not parts[0] and len(parts) > 1:
                    parts = parts[1:]
                
                # 现在处理剩余部分
                if len(parts) >= 1:
                    first_part = parts[0]
                    # 第一部分可能包含职位和公司，用 / 分割
                    if '/' in first_part:
                        sub_parts = [p.strip() for p in first_part.split('/') if p.strip()]
                        if len(sub_parts) >= 2:
                            job_title = sub_parts[0]
                            company_name = sub_parts[1]
                        else:
                            job_title = sub_parts[0] if sub_parts else None
                    else:
                        job_title = first_part
                    
                    # 如果有第二部分且还没有公司名
                    if len(parts) > 1 and not company_name:
                        company_name = parts[1]
                
                return job_title, company_name
        
        # 尝试按 / 分割（常见格式：薪资/职位/公司）
        # 但要注意职位名称中可能包含 / (如 "UI/UX设计师")
        # 策略：先识别薪资部分，然后处理剩余部分
        
        # 找到薪资部分的位置
        salary_match = re.search(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?', clean_title)
        
        if salary_match:
            # 移除薪资部分
            before_salary = clean_title[:salary_match.start()].strip()
            after_salary = clean_title[salary_match.end():].strip()
            
            # 薪资后面的部分按 / 分割
            if after_salary.startswith('/'):
                after_salary = after_salary[1:].strip()
            
            # 分割剩余部分
            remaining_parts = []
            # 使用更智能的分割：保留括号内的内容
            current_part = ""
            paren_depth = 0
            
            for char in after_salary:
                if char in '（([':
                    paren_depth += 1
                    current_part += char
                elif char in '）)]':
                    paren_depth -= 1
                    current_part += char
                elif char == '/' and paren_depth == 0:
                    if current_part.strip():
                        remaining_parts.append(current_part.strip())
                    current_part = ""
                else:
                    current_part += char
            
            if current_part.strip():
                remaining_parts.append(current_part.strip())
            
            # 识别职位和公司
            if len(remaining_parts) >= 2:
                # 第一个通常是职位，最后一个通常是公司
                job_title = remaining_parts[0]
                company_name = remaining_parts[-1]
            elif len(remaining_parts) == 1:
                # 只有一个部分，可能是职位
                job_title = remaining_parts[0]
        else:
            # 没有薪资，直接按 / 分割
            parts = [p.strip() for p in clean_title.split('/') if p.strip()]
            
            if len(parts) >= 2:
                # 识别哪个部分是职位、公司
                title_part = None
                company_part = None
                
                for part in parts:
                    # 检查是否是公司（包含"公司"、"团队"等词）
                    if any(kw in part for kw in ['公司', '团队', '初创', 'startup', 'Inc', 'Ltd', 'Co', '科技']) and not company_part:
                        company_part = part
                    # 否则可能是职位名称
                    elif not title_part:
                        title_part = part
                
                # 如果没有明确的公司标识，最后一个部分可能是公司
                if not company_part and len(parts) >= 2:
                    company_part = parts[-1]
                    if not title_part:
                        title_part = parts[0]
                
                job_title = title_part
                company_name = company_part
            
            elif len(parts) == 1:
                # 只有一个部分，可能是纯职位名称
                job_title = parts[0]
        
        # 如果还是没有提取到职位名称，使用整个清理后的标题
        if not job_title:
            job_title = clean_title
        
        # 清理职位名称
        if job_title:
            # 移除薪资信息
            job_title = re.sub(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?[/月年]?', '', job_title)
            # 移除标签
            job_title = re.sub(r'[\[【]([^】\]]+)[\]】]', '', job_title)
            # 移除"招聘"、"招募"等词
            job_title = re.sub(r'^(?:招聘|招募|诚聘|急招)\s*', '', job_title)
            # 移除多余空格
            job_title = re.sub(r'\s+', ' ', job_title).strip()
        
        # 清理公司名
        if company_name:
            # 移除标签
            company_name = re.sub(r'[\[【]([^】\]]+)[\]】]', '', company_name)
            # 移除多余空格
            company_name = re.sub(r'\s+', ' ', company_name).strip()
            # 如果公司名太短或包含明显的职位词汇，可能不是公司名
            if len(company_name) < 3 or any(kw in company_name for kw in ['工程师', '设计师', '开发', '经理', '主管', '专员']):
                company_name = None
        
        # 如果没有从标题提取到公司名，尝试从描述的开头提取
        if not company_name and description:
            # 查找"公司简介"、"关于我们"等章节
            company_patterns = [
                r'(?:公司简介|关于我们|公司介绍)[：:]\s*([^\n]{5,50})',
                r'^([^\n]{5,50}(?:公司|团队|科技|技术))',
            ]
            for pattern in company_patterns:
                match = re.search(pattern, description, re.MULTILINE)
                if match:
                    potential_company = match.group(1).strip()
                    # 验证是否是有效的公司名
                    if self._is_valid_company(potential_company):
                        company_name = potential_company
                        break
        
        return job_title, company_name
    
    async def close(self):
        """关闭浏览器"""
        if self.context:
            await self.context.close()
        if self.browser:
            await self.browser.close()
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        获取职位详情（深度解析）
        
        Args:
            job_url: 职位 URL
        
        Returns:
            JobItem 或 None
        """
        try:
            await self._init_browser()
            
            logger.info(f"Fetching job detail: {job_url}")
            
            # 创建新页面
            page_obj = await self.context.new_page()
            
            try:
                # 访问详情页
                await page_obj.goto(job_url, wait_until='domcontentloaded', timeout=30000)
                await asyncio.sleep(2)
                
                # 提取详情信息
                detail = await self._extract_job_detail(page_obj, job_url)
                
                if detail:
                    logger.info(f"Successfully extracted job detail: {detail.get('title', '')[:50]}")
                    return self._parse_detail_to_job(detail, job_url)
                
            finally:
                await page_obj.close()
            
            # 速率限制
            await asyncio.sleep(self.RATE_LIMIT)
            
        except Exception as e:
            logger.error(f"Error fetching job detail from {job_url}: {e}", exc_info=True)
        
        return None
    
    async def _extract_job_detail(self, page: Page, url: str) -> Optional[Dict[str, Any]]:
        """从详情页提取完整信息"""
        try:
            # 提取标题 - 从第一个h1元素
            title = ""
            h1_elements = await page.query_selector_all('h1')
            if h1_elements:
                # 第一个h1通常包含完整标题
                title_elem = h1_elements[0]
                title = await title_elem.inner_text()
            
            # 提取完整的JD内容 - 从包含body类的第一个元素
            description = ""
            body_elements = await page.query_selector_all('[class*="body"]')
            if body_elements:
                # 第一个body元素通常包含完整内容
                content_elem = body_elements[0]
                description = await content_elem.inner_text()
            
            # 从描述中提取更准确的职位名称和公司名
            # 电鸭的格式通常是：【标签】薪资/职位名称/公司名
            job_title, company_name = self._extract_job_title_and_company(title, description)
            
            # 提取联系方式（邮箱、微信、电话等）
            contact_info = await self._extract_contact_info(page, description)
            
            # 提取公司网站
            company_website = await self._extract_company_website(page, description)
            
            # 提取申请链接
            application_link = await self._extract_application_link(page, description)
            
            # 提取标签
            tags = []
            tag_elements = await page.query_selector_all('.tag, [class*="tag"]')
            for tag_elem in tag_elements:
                tag_text = await tag_elem.inner_text()
                if tag_text:
                    tags.append(tag_text.strip())
            
            # 提取发布时间
            pub_date = None
            time_elem = await page.query_selector('time, .time, [class*="time"]')
            if time_elem:
                time_text = await time_elem.inner_text()
                pub_date = self._parse_relative_time(time_text)
            
            # 提取发布者
            author = ""
            author_elem = await page.query_selector('.author, [class*="author"], .username, [class*="username"]')
            if author_elem:
                author = await author_elem.inner_text()
            
            return {
                'title': title.strip(),
                'job_title': job_title,  # 提取的职位名称
                'company_name': company_name,  # 提取的公司名
                'description': description.strip(),
                'contact_info': contact_info,
                'company_website': company_website,
                'application_link': application_link,
                'tags': tags,
                'pub_date': pub_date,
                'author': author.strip(),
            }
            
        except Exception as e:
            logger.error(f"Error extracting job detail: {e}")
            return None
    
    async def _extract_contact_info(self, page: Page, text: str) -> Dict[str, Any]:
        """提取联系方式"""
        contact = {
            'email': None,
            'wechat': None,
            'phone': None,
            'telegram': None,
        }
        
        # 提取邮箱
        email_pattern = r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'
        emails = re.findall(email_pattern, text)
        if emails:
            contact['email'] = emails[0]
        
        # 提取微信
        wechat_patterns = [
            r'微信[：:]\s*([A-Za-z0-9_-]+)',
            r'WeChat[：:]\s*([A-Za-z0-9_-]+)',
            r'wx[：:]\s*([A-Za-z0-9_-]+)',
        ]
        for pattern in wechat_patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                contact['wechat'] = match.group(1)
                break
        
        # 提取电话
        phone_pattern = r'1[3-9]\d{9}'
        phones = re.findall(phone_pattern, text)
        if phones:
            contact['phone'] = phones[0]
        
        # 提取Telegram
        telegram_patterns = [
            r'Telegram[：:]\s*@?([A-Za-z0-9_]+)',
            r'TG[：:]\s*@?([A-Za-z0-9_]+)',
        ]
        for pattern in telegram_patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                contact['telegram'] = match.group(1)
                break
        
        return contact
    
    async def _extract_company_website(self, page: Page, text: str) -> Optional[str]:
        """提取公司网站"""
        # 查找链接元素
        link_elements = await page.query_selector_all('a[href^="http"]')
        
        for link_elem in link_elements:
            href = await link_elem.get_attribute('href')
            link_text = await link_elem.inner_text()
            
            # 跳过电鸭自己的链接
            if 'eleduck.com' in href:
                continue
            
            # 查找可能是公司网站的链接
            if any(keyword in link_text.lower() for keyword in ['官网', '网站', 'website', 'site', '公司']):
                return href
        
        # 从文本中提取URL
        url_pattern = r'https?://(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b(?:[-a-zA-Z0-9()@:%_\+.~#?&/=]*)'
        urls = re.findall(url_pattern, text)
        
        for url in urls:
            # 跳过常见的非公司网站
            if any(domain in url for domain in ['eleduck.com', 'github.com', 'linkedin.com', 'twitter.com', 'facebook.com']):
                continue
            return url
        
        return None
    
    async def _extract_application_link(self, page: Page, text: str) -> Optional[str]:
        """提取申请链接"""
        # 查找"申请"、"投递"等按钮或链接
        keywords = ['申请', '投递', '应聘', 'apply', 'join']
        
        link_elements = await page.query_selector_all('a[href^="http"]')
        
        for link_elem in link_elements:
            link_text = await link_elem.inner_text()
            link_text_lower = link_text.lower()
            
            if any(keyword in link_text_lower or keyword in link_text for keyword in keywords):
                href = await link_elem.get_attribute('href')
                return href
        
        # 从文本中查找申请链接
        for keyword in keywords:
            pattern = f'{keyword}[：:：]?\\s*(https?://[^\\s]+)'
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                return match.group(1)
        
        return None
    
    def _parse_relative_time(self, time_str: str) -> Optional[datetime]:
        """解析相对时间（如"3天前"）"""
        if not time_str:
            return None
        
        try:
            from datetime import timedelta
            
            now = datetime.now()
            
            # 匹配"X天前"、"X小时前"等
            if '天前' in time_str or 'days ago' in time_str:
                days = int(re.search(r'(\d+)', time_str).group(1))
                return now - timedelta(days=days)
            elif '小时前' in time_str or 'hours ago' in time_str:
                hours = int(re.search(r'(\d+)', time_str).group(1))
                return now - timedelta(hours=hours)
            elif '分钟前' in time_str or 'minutes ago' in time_str:
                minutes = int(re.search(r'(\d+)', time_str).group(1))
                return now - timedelta(minutes=minutes)
            elif '刚刚' in time_str or 'just now' in time_str:
                return now
            
        except Exception as e:
            logger.debug(f"Failed to parse relative time: {time_str}, error: {e}")
        
        return None
    
    def _parse_detail_to_job(self, detail: Dict[str, Any], url: str) -> JobItem:
        """将详情数据转换为JobItem"""
        title = detail.get('title', '')
        description = detail.get('description', '')
        
        # 优先使用提取的职位名称和公司名
        job_title = detail.get('job_title')
        company = detail.get('company_name')
        
        # 如果没有提取到，尝试从标题中提取
        if not job_title or not company:
            extracted_title, extracted_company = self._extract_job_title_and_company(title, description)
            if not job_title:
                job_title = extracted_title
            if not company:
                company = extracted_company
        
        # 如果还是没有公司名，使用旧的提取方法
        if not company:
            company = self._extract_company_from_title(title)
        
        # 从标题和描述中提取其他信息
        city = self._extract_city_from_text(title + " " + description)
        salary_info = self._extract_salary(title + " " + description)
        is_remote = any(kw in title.lower() or kw in description.lower() 
                       for kw in ['远程', 'remote', '在家'])
        skills = self.extract_skills(title + " " + description)
        
        # 使用提取的职位名称，如果没有则使用清理后的标题
        if not job_title:
            job_title = self._clean_job_title(title, company)
        
        # 提取source_id
        source_id = url.split('/')[-1]
        
        # 构建联系信息字符串
        contact_info = detail.get('contact_info', {})
        contact_str_parts = []
        if contact_info.get('email'):
            contact_str_parts.append(f"邮箱: {contact_info['email']}")
        if contact_info.get('wechat'):
            contact_str_parts.append(f"微信: {contact_info['wechat']}")
        if contact_info.get('phone'):
            contact_str_parts.append(f"电话: {contact_info['phone']}")
        if contact_info.get('telegram'):
            contact_str_parts.append(f"Telegram: {contact_info['telegram']}")
        
        contact_str = " | ".join(contact_str_parts) if contact_str_parts else None
        
        return JobItem(
            title=job_title or title,
            raw_title=title,
            company=company or "未知公司",
            url=url,
            source=self.SOURCE_NAME,
            city=city,
            salary_min=salary_info.get('min'),
            salary_max=salary_info.get('max'),
            salary_raw=salary_info.get('raw'),
            description=description,  # 完整的JD
            is_remote=is_remote,
            remote_type="远程" if is_remote else None,
            skills=skills,
            source_id=source_id,
            publisher_name=detail.get('author'),
            pub_date=detail.get('pub_date'),
            tags=detail.get('tags', []),
            # 联系方式 - 使用独立字段
            contact_email=contact_info.get('email'),
            contact_wechat=contact_info.get('wechat'),
            contact_phone=contact_info.get('phone'),
            contact_telegram=contact_info.get('telegram'),
            contact_info=contact_str,  # 综合字符串
            # 其他链接
            company_website=detail.get('company_website'),
            application_link=detail.get('application_link'),
            application_url=detail.get('application_link'),  # 别名
        )

"""
Eleduck (电鸭社区) Job Scraper - Scrapes job listings from eleduck.com.

电鸭社区特点:
- 专注远程工作、自由职业、独立开发者招聘
- 使用 API 接口，数据结构化清晰
- 职位质量高，薪资透明
- 支持远程工作标签
- URL: https://eleduck.com
"""
import re
import asyncio
from datetime import datetime
from typing import List, Optional, Dict, Any
from urllib.parse import urljoin

import httpx
from loguru import logger

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper


@register_scraper("eleduck")
class EleduckScraper(BaseScraper):
    """Scraper for Eleduck (电鸭社区)."""
    
    SOURCE_NAME = "eleduck"
    SOURCE_URL = "https://eleduck.com"
    # 注意：电鸭的公开 API 已不可用，改用网页抓取
    RATE_LIMIT = 2.0  # 更保守的速率限制
    
    # 电鸭分类 ID
    CATEGORY_JOB = 1  # 招聘分类  # 招聘分类
    
    def __init__(self, proxy_url: Optional[str] = None):
        super().__init__(proxy_url)
        self.headers = {
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            "Accept": "application/json, text/plain, */*",
            "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
            "Referer": "https://eleduck.com/",
            "Origin": "https://eleduck.com",
        }
    
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3
    ) -> List[JobItem]:
        """
        Fetch job list from Eleduck Feed API.
        
        电鸭提供了 RSS Feed API，可以直接获取最新帖子。
        
        Args:
            keyword: Search keyword (optional)
            city: City filter (optional)
            page: Page number (仅支持第1页，Feed 返回最新25条)
            max_retries: Maximum retry attempts
        
        Returns:
            List of JobItem objects
        """
        if page > 1:
            logger.warning(f"Eleduck Feed API only supports page 1, requested page {page}")
            return []
        
        jobs = []
        feed_url = "https://eleduck.com/api/feed"
        
        for attempt in range(max_retries):
            try:
                async with httpx.AsyncClient(
                    headers=self.headers,
                    proxies=self.proxy_url,
                    timeout=30.0,
                    follow_redirects=True,
                ) as client:
                    logger.info(f"Fetching Eleduck Feed: {feed_url} (attempt {attempt + 1}/{max_retries})")
                    response = await client.get(feed_url)
                    response.raise_for_status()
                    
                    data = response.json()
                    items = data.get("items", [])
                    
                    if not items:
                        logger.info("No items found in feed")
                        break
                    
                    logger.debug(f"Found {len(items)} items in feed")
                    
                    for item in items:
                        try:
                            job = self._parse_feed_item(item)
                            if job:
                                # Apply filters
                                if keyword and keyword.lower() not in job.title.lower():
                                    continue
                                if city and job.city and city not in job.city:
                                    continue
                                jobs.append(job)
                        except Exception as e:
                            logger.warning(f"Failed to parse Eleduck feed item: {e}")
                            continue
                    
                    logger.info(f"Found {len(jobs)} jobs from Eleduck feed")
                    
                    # Rate limiting
                    await asyncio.sleep(2.0)
                    
                    # Success, break retry loop
                    break
                    
            except httpx.HTTPError as e:
                error_detail = f"{type(e).__name__}: {e}"
                if hasattr(e, 'response') and e.response is not None:
                    error_detail += f" (status={e.response.status_code})"
                logger.error(f"HTTP error fetching Eleduck feed (attempt {attempt + 1}/{max_retries}): {error_detail}")
                if attempt < max_retries - 1:
                    wait_time = (attempt + 1) * 3
                    logger.info(f"Retrying in {wait_time} seconds...")
                    await asyncio.sleep(wait_time)
                else:
                    logger.error(f"Failed to fetch Eleduck feed after {max_retries} attempts")
            except Exception as e:
                logger.error(f"Error fetching Eleduck feed (attempt {attempt + 1}/{max_retries}): {e}", exc_info=True)
                if attempt < max_retries - 1:
                    wait_time = (attempt + 1) * 3
                    logger.info(f"Retrying in {wait_time} seconds...")
                    await asyncio.sleep(wait_time)
                else:
                    logger.error(f"Failed to fetch Eleduck feed after {max_retries} attempts")
        
        return jobs
    
    def _parse_feed_item(self, item: Dict[str, Any]) -> Optional[JobItem]:
        """
        Parse a single item from Eleduck Feed API.
        
        Feed item 结构:
        {
            "id": "https://eleduck.com/posts/abc123",
            "title": "招聘 Python 后端工程师",
            "content_html": "<p>职位描述...</p>",
            "date_published": "2024-01-01T00:00:00+08:00",
            "url": "https://eleduck.com/posts/abc123"
        }
        """
        try:
            title = item.get("title", "").strip()
            url = item.get("url", "")
            
            if not title or not url:
                return None
            
            # 过滤非招聘帖
            if not self._is_job_post(title):
                return None
            
            # 提取 post_id
            post_id = url.split('/')[-1] if url else None
            
            # 提取公司名
            company = self._extract_company_from_title(title)
            
            # 提取内容（移除 HTML 标签）
            content_html = item.get("content_html", "")
            content = re.sub(r'<[^>]+>', '', content_html).strip()
            
            # 提取城市
            city = None
            cities = []
            text = title + " " + content
            for c in ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州"]:
                if c in text:
                    if not city:
                        city = c
                    cities.append(c)
            
            # 提取薪资
            salary_min = None
            salary_max = None
            salary_raw = None
            salary_match = re.search(r'(\d+)[kKwW万]?\s*[-~至到]\s*(\d+)[kKwW万]?', text)
            if salary_match:
                salary_min = int(salary_match.group(1))
                salary_max = int(salary_match.group(2))
                salary_raw = salary_match.group(0)
                # 判断单位
                if 'w' in text.lower() or '万' in text:
                    salary_min *= 1000
                    salary_max *= 1000
            
            # 判断是否远程
            is_remote = any(kw in text.lower() for kw in ['远程', 'remote', '在家'])
            
            # 提取技能
            skills = self.extract_skills(text)
            
            # 发布时间
            pub_date = None
            date_str = item.get("date_published")
            if date_str:
                try:
                    # 解析带时区的 ISO 格式日期 (如 2026-01-20T14:30:48.600+08:00)
                    pub_date = datetime.fromisoformat(date_str)
                    # 转换为 UTC 时间（去除时区信息，便于存储和比较）
                    if pub_date.tzinfo is not None:
                        from datetime import timezone
                        pub_date = pub_date.astimezone(timezone.utc).replace(tzinfo=None)
                except Exception as e:
                    logger.warning(f"Failed to parse date: {date_str}, error: {e}")
                    # 如果解析失败，使用当前时间作为 fallback
                    pub_date = datetime.utcnow()
            
            # 清理标题
            clean_title = self._clean_job_title(title, company)
            
            return JobItem(
                title=clean_title or title,
                raw_title=title,
                company=company or "未知公司",
                url=url,
                source=self.SOURCE_NAME,
                city=city,
                cities=cities[:5] if cities else [],
                salary_min=salary_min,
                salary_max=salary_max,
                salary_raw=salary_raw,
                description=content,
                is_remote=is_remote,
                remote_type="远程" if is_remote else None,
                skills=skills,
                source_id=post_id,
                pub_date=pub_date,
            )
            
        except Exception as e:
            logger.error(f"Error parsing Eleduck feed item: {e}", exc_info=True)
            return None
    
    def _parse_post(self, post: Dict[str, Any]) -> Optional[JobItem]:
        """
        Parse a single post from Eleduck API response.
        
        电鸭 API 返回的 post 结构:
        {
            "id": "abc123",
            "title": "招聘 Python 后端工程师（远程）",
            "content": "职位描述...",
            "author": {"username": "xxx", "nickname": "xxx"},
            "created_at": "2024-01-01T00:00:00Z",
            "tags": ["Python", "远程"],
            "salary_min": 15000,
            "salary_max": 25000,
            "city": "北京",
            "is_remote": true,
            "company": "某某科技",
            ...
        }
        """
        try:
            post_id = post.get("id")
            if not post_id:
                return None
            
            title = post.get("title", "").strip()
            if not title:
                return None
            
            # 过滤非招聘帖
            if not self._is_job_post(title):
                return None
            
            # 构建 URL
            url = f"{self.SOURCE_URL}/posts/{post_id}"
            
            # 提取公司名
            company = post.get("company") or self._extract_company_from_title(title)
            
            # 提取城市
            city = post.get("city")
            cities = post.get("cities", [])
            if not city and cities:
                city = cities[0] if len(cities) == 1 else None
            
            # 薪资
            salary_min = post.get("salary_min")
            salary_max = post.get("salary_max")
            salary_raw = None
            if salary_min and salary_max:
                salary_raw = f"{salary_min//1000}k-{salary_max//1000}k"
            
            # 远程类型
            is_remote = post.get("is_remote", False)
            remote_type = None
            if is_remote:
                remote_type = "远程"
            
            # 标签
            tags = post.get("tags", [])
            if isinstance(tags, list):
                tags = [str(tag) for tag in tags[:10]]
            else:
                tags = []
            
            # 技能
            content = post.get("content", "")
            skills = self.extract_skills(title + " " + content)
            
            # 发布时间
            pub_date = None
            created_at = post.get("created_at")
            if created_at:
                try:
                    # 处理 Z 结尾的 UTC 时间格式
                    date_str = created_at.replace("Z", "+00:00")
                    pub_date = datetime.fromisoformat(date_str)
                    # 转换为 UTC 时间（去除时区信息）
                    if pub_date.tzinfo is not None:
                        from datetime import timezone
                        pub_date = pub_date.astimezone(timezone.utc).replace(tzinfo=None)
                except Exception as e:
                    logger.warning(f"Failed to parse date: {created_at}, error: {e}")
                    pub_date = datetime.utcnow()
            
            # 作者信息
            author = post.get("author", {})
            publisher_name = author.get("nickname") or author.get("username")
            
            # 联系方式
            contact_email = post.get("contact_email")
            contact_wechat = post.get("contact_wechat")
            
            # 清理标题
            clean_title = self._clean_job_title(title, company)
            
            return JobItem(
                title=clean_title or title,
                raw_title=title,
                company=company or "未知公司",
                url=url,
                source=self.SOURCE_NAME,
                city=city,
                cities=cities[:5] if cities else [],
                salary_min=salary_min,
                salary_max=salary_max,
                salary_raw=salary_raw,
                description=content,
                is_remote=is_remote,
                remote_type=remote_type,
                tags=tags,
                skills=skills,
                source_id=post_id,
                publisher_name=publisher_name,
                pub_date=pub_date,
                contact_email=contact_email,
                contact_wechat=contact_wechat,
            )
            
        except Exception as e:
            logger.error(f"Error parsing Eleduck post: {e}", exc_info=True)
            return None
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        Fetch detailed information for a single job.
        
        Args:
            job_url: URL of the job posting (e.g., https://eleduck.com/posts/abc123)
        
        Returns:
            JobItem with full details, or None if failed
        """
        # 从 URL 提取 post_id
        post_id_match = re.search(r'/posts/([^/]+)', job_url)
        if not post_id_match:
            logger.error(f"Invalid Eleduck URL: {job_url}")
            return None
        
        post_id = post_id_match.group(1)
        api_url = f"{self.API_BASE}/posts/{post_id}"
        
        try:
            async with httpx.AsyncClient(
                headers=self.headers,
                proxies=self.proxy_url,
                timeout=30.0,
                follow_redirects=True,
            ) as client:
                logger.debug(f"Fetching Eleduck job detail: {api_url}")
                response = await client.get(api_url)
                response.raise_for_status()
                
                data = response.json()
                post = data.get("post")
                
                if not post:
                    logger.error(f"No post data in response for {post_id}")
                    return None
                
                job = self._parse_post(post)
                
                # 提取更多详细信息
                if job and post:
                    # 公司信息
                    job.company_size = post.get("company_size")
                    job.company_industry = post.get("company_industry")
                    
                    # 职位要求
                    job.experience_required = post.get("experience_required")
                    job.education_required = post.get("education_required")
                    
                    # 职位类型
                    job_type = post.get("job_type")
                    if job_type:
                        job.job_type = job_type
                    
                    # 福利
                    benefits = post.get("benefits")
                    if benefits:
                        if isinstance(benefits, list):
                            job.benefits = ", ".join(benefits)
                        else:
                            job.benefits = str(benefits)
                
                return job
                
        except httpx.HTTPError as e:
            logger.error(f"HTTP error fetching Eleduck job detail {post_id}: {e}")
            return None
        except Exception as e:
            logger.error(f"Error fetching Eleduck job detail {post_id}: {e}", exc_info=True)
            return None
    
    def _is_job_post(self, title: str) -> bool:
        """判断是否是招聘帖子"""
        title_lower = title.lower()
        
        # 排除关键词
        exclude_keywords = [
            "讨论", "吐槽", "分享", "求助", "请问", "咨询",
            "面经", "offer", "离职", "裁员", "跳槽",
        ]
        if any(kw in title_lower for kw in exclude_keywords):
            return False
        
        # 招聘关键词
        job_keywords = [
            "招", "聘", "岗", "工程师", "开发", "设计师", "产品",
            "实习", "校招", "社招", "内推", "hiring", "engineer",
            "developer", "designer", "remote", "远程",
        ]
        if any(kw in title_lower for kw in job_keywords):
            return True
        
        # 电鸭的招聘分类下的帖子默认都是招聘
        return True
    
    def _extract_company_from_title(self, title: str) -> Optional[str]:
        """从标题中提取公司名"""
        # 常见格式:
        # - [公司名] 招聘...
        # - 【公司名】招聘...
        # - 公司名 招聘...
        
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
        
        # 排除常见的非公司名词汇
        skip_words = ["招聘", "工程师", "开发", "设计师", "远程", "兼职", "实习"]
        if any(word in name for word in skip_words):
            return False
        
        return True
    
    def _clean_job_title(self, title: str, company: Optional[str]) -> Optional[str]:
        """清理职位标题，提取核心职位名称"""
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
    
    async def close(self):
        """Close any open connections."""
        pass

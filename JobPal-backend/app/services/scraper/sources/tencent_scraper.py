"""
腾讯招聘专用爬虫

腾讯使用 Vue SPA 应用，职位数据通过 API 加载。
策略：拦截 API 响应获取 postId，直接构造 URL，避免不稳定的点击方式。
"""

import asyncio
import re
from typing import List, Optional, Dict, Any
from loguru import logger

from app.services.scraper.base import JobItem
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


class TencentScraper(CompanyCareerScraper):
    """腾讯招聘专用爬虫（API 拦截模式）"""
    
    # 腾讯招聘 API 的关键字，用于识别职位列表的 API 响应
    _API_KEYWORDS = ['/api/post/', 'SearchByCondition', 'Query']
    _DETAIL_URL_TEMPLATE = "https://careers.tencent.com/jobdesc.html?postId={post_id}"
    
    async def _fetch_from_html(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """拦截 API 响应获取职位数据，直接构造 URL

        腾讯 SPA 不会从 URL 的 pageIndex 参数读取页码，
        API 请求始终发送 pageIndex=1。
        通过 Playwright route 拦截修改 API 请求中的 pageIndex 实现翻页。
        """
        jobs = []
        browser_page = await self._get_page()

        # 拦截 API 响应
        api_responses: List[Dict[str, Any]] = []

        async def _on_response(response):
            try:
                url = response.url
                # 识别腾讯招聘的职位列表 API
                if response.status == 200 and any(kw in url for kw in self._API_KEYWORDS):
                    ct = response.headers.get('content-type', '')
                    if 'json' in ct:
                        body = await response.json()
                        api_responses.append({'url': url, 'data': body})
            except Exception:
                pass

        browser_page.on('response', _on_response)

        # 翻页：拦截 API 请求，将 pageIndex 改为目标页码
        if page > 1:
            _target_page = page

            async def _rewrite_page_index(route):
                req_url = route.request.url
                if any(kw in req_url for kw in self._API_KEYWORDS):
                    if 'pageIndex=' in req_url:
                        new_url = re.sub(
                            r'pageIndex=\d+',
                            f'pageIndex={_target_page}',
                            req_url,
                        )
                    else:
                        new_url = req_url + f'&pageIndex={_target_page}'
                    await route.continue_(url=new_url)
                else:
                    await route.continue_()

            await browser_page.route('**/*', _rewrite_page_index)

        try:
            # 始终用基础 URL（不带 pageIndex），翻页由 route 拦截处理
            url = self.config.career_url
            if keyword or city:
                params = []
                if keyword:
                    params.append(f"keyword={keyword}")
                if city:
                    params.append(f"city={city}")
                if params:
                    url = f"{url}?{'&'.join(params)}"

            logger.info(f"[腾讯] 访问: {url} (page={page})")

            # 访问页面
            await browser_page.goto(url, timeout=30000, wait_until="networkidle")

            # 等待职位列表渲染
            try:
                await browser_page.wait_for_selector('.recruit-list', timeout=10000)
            except Exception:
                logger.warning("[腾讯] 等待 .recruit-list 超时")

            await asyncio.sleep(2)

            # 优先从 API 响应中提取职位数据
            jobs = self._parse_tencent_api(api_responses)

            if jobs:
                logger.info(f"[腾讯] 从 API 响应提取到 {len(jobs)} 个职位（所有都有 URL）")
            else:
                # API 拦截失败，回退到页面解析 + 点击方式
                logger.warning("[腾讯] API 拦截未获取数据，回退到页面解析")
                jobs = await self._fallback_page_parse(browser_page)

        except Exception as e:
            logger.error(f"[腾讯] 抓取失败: {e}")
        finally:
            await browser_page.close()

        return jobs
    
    def _parse_tencent_api(self, api_responses: List[Dict[str, Any]]) -> List[JobItem]:
        """从拦截的 API 响应中解析职位数据"""
        jobs = []
        
        for resp in api_responses:
            data = resp.get('data', {})
            
            # 腾讯 API 响应格式通常为: {Code: 200, Data: {Posts: [...], Count: N}}
            posts = None
            
            # 尝试常见的数据路径
            for path in [
                lambda d: d.get('Data', {}).get('Posts', []),
                lambda d: d.get('data', {}).get('posts', []),
                lambda d: d.get('Data', {}).get('data', []),
                lambda d: d.get('posts', []),
                lambda d: d.get('data', []),
            ]:
                try:
                    result = path(data)
                    if isinstance(result, list) and len(result) > 0:
                        posts = result
                        break
                except Exception:
                    continue
            
            if not posts:
                continue
            
            logger.info(f"[腾讯] API 响应找到 {len(posts)} 个职位数据")
            
            for post in posts:
                try:
                    # 提取 postId
                    post_id = (
                        post.get('PostId') or post.get('postId') or
                        post.get('RecruitPostId') or post.get('recruitPostId') or
                        post.get('Id') or post.get('id') or ''
                    )
                    
                    title = (
                        post.get('RecruitPostName') or post.get('recruitPostName') or
                        post.get('PostName') or post.get('postName') or
                        post.get('Title') or post.get('title') or ''
                    )
                    
                    if not title:
                        continue
                    
                    # 构造 URL
                    job_url = ""
                    if post_id:
                        job_url = self._DETAIL_URL_TEMPLATE.format(post_id=post_id)
                    
                    # 城市
                    city_text = (
                        post.get('LocationName') or post.get('locationName') or
                        post.get('CityName') or post.get('cityName') or
                        post.get('WorkLocationName') or ''
                    )
                    
                    # 描述
                    description = (
                        post.get('Responsibility') or post.get('responsibility') or
                        post.get('Description') or post.get('description') or ''
                    )
                    
                    # 要求
                    requirements = (
                        post.get('Requirement') or post.get('requirement') or ''
                    )
                    if requirements and description:
                        description = f"{description}\n\n任职要求：\n{requirements}"
                    elif requirements:
                        description = requirements
                    
                    # 类别
                    category = (
                        post.get('CategoryName') or post.get('categoryName') or
                        post.get('BGName') or post.get('bgName') or ''
                    )
                    
                    job = JobItem(
                        title=title,
                        company="腾讯",
                        url=job_url,
                        source="官网",
                        source_id=str(post_id) if post_id else None,
                        city=city_text if city_text else None,
                        description=description if description else None,
                        job_type="full-time",
                        company_industry="互联网",
                        company_size="10000人以上",
                        company_stage="上市公司",
                    )
                    
                    if category:
                        job.tags.append(category)
                    
                    if description:
                        job.skills = self.extract_skills(description)
                    
                    jobs.append(job)
                    
                    logger.info(
                        f"[腾讯] 职位: {title} | "
                        f"URL: ✓ {job_url[:60]} | "
                        f"城市: {city_text or '未知'}"
                    )
                    
                except Exception as e:
                    logger.debug(f"[腾讯] 解析单个职位失败: {e}")
                    continue
            
            # 找到有效数据就不再继续遍历其他响应
            if jobs:
                break
        
        return jobs
    
    async def _fallback_page_parse(self, browser_page) -> List[JobItem]:
        """回退方案：从页面 DOM 提取基本信息（不用点击获取 URL）"""
        jobs = []
        
        try:
            items = await browser_page.query_selector_all('.recruit-list')
            logger.info(f"[腾讯] 回退解析: 找到 {len(items)} 个职位项")
            
            for idx, item in enumerate(items, 1):
                try:
                    title_elem = await item.query_selector('.job-recruit-title')
                    title = (await title_elem.inner_text()).strip() if title_elem else None
                    if not title:
                        continue
                    
                    city_elem = await item.query_selector('.job-recruit-location')
                    city_text = (await city_elem.inner_text()).strip() if city_elem else None
                    
                    desc_elem = await item.query_selector('.recruit-text')
                    description = (await desc_elem.inner_text()).strip() if desc_elem else None
                    
                    category_elem = await item.query_selector('.recruit-tips span:first-child')
                    category = (await category_elem.inner_text()).strip() if category_elem else None
                    
                    job = JobItem(
                        title=title,
                        company="腾讯",
                        url="",
                        source="官网",
                        city=city_text,
                        description=description,
                        job_type="full-time",
                        company_industry="互联网",
                        company_size="10000人以上",
                        company_stage="上市公司",
                    )
                    
                    if category:
                        job.tags.append(category)
                    if description:
                        job.skills = self.extract_skills(description)
                    
                    jobs.append(job)
                    
                except Exception as e:
                    logger.debug(f"[腾讯] 回退解析职位 #{idx} 失败: {e}")
            
        except Exception as e:
            logger.error(f"[腾讯] 回退解析失败: {e}")
        
        return jobs

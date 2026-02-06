"""
腾讯招聘专用爬虫

腾讯使用Vue Router的SPA应用，<a>标签没有href属性
需要通过Playwright模拟点击来获取真实URL
"""

import asyncio
from typing import List, Optional
from loguru import logger
from playwright.async_api import Page

from app.services.scraper.base import JobItem
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


class TencentScraper(CompanyCareerScraper):
    """腾讯招聘专用爬虫"""
    
    async def _fetch_from_html(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """重写父类方法，使用专门的腾讯抓取逻辑"""
        jobs = []
        browser_page = await self._get_page()
        
        try:
            # 构建URL
            url = self.config.career_url
            if keyword or city:
                params = []
                if keyword:
                    params.append(f"keyword={keyword}")
                if city:
                    params.append(f"city={city}")
                if params:
                    url = f"{url}?{'&'.join(params)}"
            
            if page > 1:
                separator = "&" if "?" in url else "?"
                url = f"{url}{separator}pageIndex={page}"
            
            logger.info(f"[腾讯] 访问: {url}")
            
            # 访问页面
            await browser_page.goto(url, timeout=30000, wait_until="networkidle")
            await browser_page.wait_for_selector('.recruit-list', timeout=10000)
            await asyncio.sleep(3)
            
            # 滚动加载
            await self._scroll_to_bottom(browser_page)
            await asyncio.sleep(2)
            
            # 获取所有职位项
            items = await browser_page.query_selector_all('.recruit-list')
            logger.info(f"[腾讯] 找到 {len(items)} 个职位，开始提取URL...")
            
            for idx, item in enumerate(items, 1):
                try:
                    # 提取基本信息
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
                    
                    # 获取URL - 通过点击链接
                    link = await item.query_selector('a.recruit-list-link')
                    job_url = None
                    
                    if link:
                        try:
                            # 方法1: 尝试在新标签页打开
                            try:
                                async with browser_page.context.expect_page(timeout=3000) as new_page_info:
                                    # Mac用Meta，Windows/Linux用Control
                                    await link.click(modifiers=["Meta"], timeout=2000)
                                
                                new_page = await new_page_info.value
                                await new_page.wait_for_load_state("networkidle", timeout=5000)
                                job_url = new_page.url
                                await new_page.close()
                                
                            except Exception:
                                # 方法2: 直接点击并返回
                                current_url = browser_page.url
                                await link.click(timeout=2000)
                                await asyncio.sleep(1.5)
                                
                                # 等待URL变化
                                for _ in range(10):
                                    if browser_page.url != current_url:
                                        job_url = browser_page.url
                                        break
                                    await asyncio.sleep(0.2)
                                
                                if job_url:
                                    # 返回列表页
                                    await browser_page.go_back(timeout=5000)
                                    await asyncio.sleep(1)
                                    # 重新定位元素（页面已刷新）
                                    await browser_page.wait_for_selector('.recruit-list', timeout=5000)
                            
                        except Exception as e:
                            logger.debug(f"[腾讯] 职位 #{idx} 获取URL失败: {e}")
                    
                    # 创建JobItem
                    job = JobItem(
                        title=title,
                        company="腾讯",
                        url=job_url or "",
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
                    
                    # 提取技能
                    if description:
                        job.skills = self.extract_skills(description)
                    
                    jobs.append(job)
                    
                    url_status = "✓" if job_url else "✗"
                    desc_len = len(description) if description else 0
                    logger.info(
                        f"[腾讯] 职位 #{idx}: {title} | "
                        f"URL: {url_status} {job_url[:60] if job_url else '无'} | "
                        f"城市: {city_text or '未知'} | "
                        f"描述: {desc_len}字"
                    )
                    
                except Exception as e:
                    logger.warning(f"[腾讯] 解析职位 #{idx} 失败: {e}")
                    continue
            
            logger.info(f"[腾讯] 成功抓取 {len(jobs)} 个职位")
            
        except Exception as e:
            logger.error(f"[腾讯] 抓取失败: {e}")
        finally:
            await browser_page.close()
        
        return jobs

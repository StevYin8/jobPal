"""
国聘网 (GuoPin) Job Scraper - 央视旗下的招聘平台

国聘网特点:
- 央视旗下招聘平台，职位质量高
- 主要是国企、央企、大型企业职位
- 需要处理动态加载内容
- URL: https://www.iguopin.com

页面结构:
- 职位列表页: https://www.iguopin.com/job/list?keyword=xxx
- 职位详情页: https://www.iguopin.com/job/detail/{id}

技术方案:
- 使用 Playwright 处理动态内容
- 支持关键词和城市筛选
- 解析结构化职位信息
"""

import asyncio
import os
import re
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional
from urllib.parse import quote

from loguru import logger

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper


@register_scraper("guopin")
class GuoPinScraper(BaseScraper):
    """国聘网爬虫 - 央视旗下的招聘平台"""

    SOURCE_NAME = "guopin"
    SOURCE_URL = "https://www.iguopin.com"
    RATE_LIMIT = 1.0

    JOB_LIST_URL = "https://www.iguopin.com/job/list"
    JOB_DETAIL_URL = "https://www.iguopin.com/job/detail"

    def __init__(self, proxy_url: Optional[str] = None):
        super().__init__(proxy_url)
        self.headers = {
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            "Accept": "application/json, text/plain, */*",
            "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
            "Referer": "https://www.iguopin.com/",
            "Origin": "https://www.iguopin.com",
        }
        self._browser = None
        self._context = None

    async def _init_browser(self):
        if self._browser is not None:
            return

        try:
            from playwright.async_api import async_playwright

            self._playwright = await async_playwright().start()

            headless = True
            launch_args = [
                "--disable-blink-features=AutomationControlled",
                "--disable-dev-shm-usage",
                "--no-sandbox",
                "--disable-setuid-sandbox",
                "--disable-gpu",
            ]

            chrome_paths = [
                "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                "/Applications/Chromium.app/Contents/MacOS/Chromium",
            ]

            browser_launched = False
            for chrome_path in chrome_paths:
                if os.path.exists(chrome_path):
                    try:
                        self._browser = await self._playwright.chromium.launch(
                            headless=headless,
                            executable_path=chrome_path,
                            args=launch_args,
                        )
                        logger.info(
                            f"Successfully launched system Chrome for GuoPin from {chrome_path}"
                        )
                        browser_launched = True
                        break
                    except Exception as e:
                        logger.warning(f"Failed to launch system Chrome from {chrome_path}: {e}")

            if not browser_launched:
                self._browser = await self._playwright.chromium.launch(
                    headless=headless, args=launch_args
                )

            self._context = await self._browser.new_context(
                user_agent=self.headers["User-Agent"], viewport={"width": 1920, "height": 1080}
            )
            logger.info("Playwright browser initialized for GuoPin scraper")

        except Exception as e:
            logger.error(f"Failed to initialize Playwright: {e}")
            self._browser = None
            self._context = None

    async def close(self):
        if self._context:
            await self._context.close()
        if self._browser:
            await self._browser.close()
        if hasattr(self, "_playwright"):
            await self._playwright.stop()
        logger.info("GuoPin scraper browser closed")

    def _build_search_url(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        page_size: int = 20,
    ) -> str:
        params = []
        if keyword:
            params.append(f"keyword={quote(keyword)}")
        if city:
            params.append(f"city={quote(city)}")
        if page > 1:
            params.append(f"page={page}")
        return f"{self.JOB_LIST_URL}?{'&'.join(params)}" if params else self.JOB_LIST_URL

    @staticmethod
    def _clean_title_and_city(title: str) -> (str, Optional[str]):
        if not title:
            return title, None
        city = None
        m = re.search(r"[「【]([^」】]{1,30})[」】]", title)
        if m:
            city = m.group(1).strip()
        cleaned = title.replace("\n", " ")
        cleaned = re.sub(r"\s*[「【][^」】]{1,30}[」】]\s*", " ", cleaned).strip()
        cleaned = re.sub(r"\s+", " ", cleaned).strip()
        return cleaned, city

    def _job_detail_url(self, job_id: str) -> str:
        return f"{self.SOURCE_URL}/job/detail?id={job_id}"

    def _extract_jobs_from_payloads(self, payloads: List[Any]) -> List[JobItem]:
        """根据诊断输出，职位列表来自 /api/jobs/v1/recom-job 的 data.list。

        list item keys:
        - job_id
        - job_name
        - company_name
        - district_list (城市/地区)
        - min_wage/max_wage/wage_unit/months/is_negotiable
        - education_cn/experience_cn
        - job_tags_cn
        """

        jobs: List[JobItem] = []

        def walk(obj: Any):
            if obj is None:
                return
            if isinstance(obj, dict) and set(obj.keys()) >= {"code", "msg", "data"}:
                walk(obj.get("data"))
                return

            if isinstance(obj, dict):
                # 识别 recom-job 结构：{total,page,page_size,list:[...]}
                lst = obj.get("list")
                if isinstance(lst, list) and lst and isinstance(lst[0], dict) and "job_id" in lst[0]:
                    for it in lst:
                        job_id = it.get("job_id")
                        job_name = it.get("job_name")
                        company_name = it.get("company_name")
                        if not (job_id and job_name and company_name):
                            continue

                        title, city_from_title = self._clean_title_and_city(str(job_name))

                        # 城市：优先 district_list（通常包含 省/市/区），其次 title 中的括号
                        city = None
                        dlist = it.get("district_list")
                        parts = []
                        if isinstance(dlist, list):
                            for x in dlist:
                                v = None
                                if isinstance(x, str):
                                    v = x.strip()
                                elif isinstance(x, dict):
                                    v = (x.get("name") or x.get("label") or "").strip()
                                if not v:
                                    continue
                                # 过滤明显非地理标签
                                if any(k in v for k in ["校招", "社招", "应届", "在校", "经验", "不限", "博士", "硕士", "本科", "大专", "中专", "技校"]):
                                    continue
                                parts.append(v)
                        if parts:
                            city = "-".join(parts)
                        if not city:
                            city = city_from_title

                        # 薪资
                        salary_raw = None
                        salary_min = None
                        salary_max = None
                        try:
                            min_wage = it.get("min_wage")
                            max_wage = it.get("max_wage")
                            unit = it.get("wage_unit_cn") or it.get("wage_unit")
                            is_neg = it.get("is_negotiable")
                            if is_neg:
                                salary_raw = "面议"
                            elif min_wage and max_wage:
                                salary_raw = f"{min_wage}~{max_wage}{unit or ''}".strip()
                                salary_min, salary_max, _ = self.parse_salary(salary_raw)
                        except Exception:
                            pass

                        # 学历/经验
                        education = it.get("education_cn")
                        experience = it.get("experience_cn")

                        job = JobItem(
                            title=title,
                            company=str(company_name).strip(),
                            url=self._job_detail_url(str(job_id).strip()),
                            source=self.SOURCE_NAME,
                            source_id=str(job_id).strip(),
                            city=city,
                            salary_min=salary_min,
                            salary_max=salary_max,
                            salary_raw=salary_raw,
                            education_required=education,
                            experience_required=experience,
                        )
                        jobs.append(job)

                for v in obj.values():
                    walk(v)

            elif isinstance(obj, list):
                for it in obj:
                    walk(it)

        for p in payloads:
            walk(p)

        # 去重：按 job_id
        uniq = {}
        for j in jobs:
            if j.source_id and j.source_id not in uniq:
                uniq[j.source_id] = j
        return list(uniq.values())

    async def fetch_job_list(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        page_size: int = 20,
    ) -> List[JobItem]:
        logger.info("Fetching GuoPin jobs via Playwright...")

        await self._init_browser()
        if not self._context:
            return []

        page_obj = await self._context.new_page()

        json_payloads: list = []

        async def _on_response(resp):
            try:
                ct = (resp.headers.get("content-type") or "").lower()
                if "application/json" not in ct:
                    return
                data = await resp.json()
                if isinstance(data, dict) and set(data.keys()) >= {"code", "msg", "data"}:
                    json_payloads.append(data)
            except Exception:
                return

        page_obj.on("response", _on_response)

        search_url = self._build_search_url(keyword, city, page, page_size)
        logger.info(f"Fetching GuoPin jobs: {search_url}")

        try:
            await page_obj.goto(search_url, wait_until="networkidle", timeout=30000)
            await page_obj.wait_for_timeout(8000)
        finally:
            await page_obj.close()

        jobs = self._extract_jobs_from_payloads(json_payloads)
        logger.info(f"Extracted {len(jobs)} jobs from XHR payloads")
        return jobs

    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        解析国聘网职位详情页
        
        根据截图，页面结构如下：
        - 标题: h1 或大字体
        - 薪资: 10-13K 格式，在标题下方
        - 城市: 北京-海淀区, 成都市-天府新区 格式
        - 招聘人数: 4人
        - 最低学历: 硕士
        - 工作经验: 应届生
        - 专业要求: 计算机科学与技术, 计算机科学, 计算机技术, 电子科学与技术, 计算机, 电子技术
        """
        # 只解析真正的职位详情页
        if (not job_url) or ("/job/detail" not in job_url):
            logger.warning(f"Skip non-detail URL for GuoPin detail parsing: {job_url}")
            return None

        await self._init_browser()
        if not self._context:
            return None

        try:
            page = await self._context.new_page()

            # 减少资源加载，避免详情页因持续请求/重资源导致超时
            try:
                await page.route(
                    "**/*",
                    lambda route: route.abort()
                    if route.request.resource_type in {"image", "media"}
                    else route.continue_(),
                )
            except Exception:
                pass

            await page.goto(job_url, wait_until="domcontentloaded", timeout=30000)

            try:
                await page.wait_for_selector("h1", timeout=20000)
            except Exception:
                try:
                    t = await page.title()
                except Exception:
                    t = ""
                logger.warning(f"GuoPin detail h1 not found. title={t} url={page.url}")

            # 获取完整的页面文本用于解析
            body_text = await page.inner_text("body")
            
            # 提取标题 - 优先从document.title获取完整标题
            title = ""
            try:
                dt = await page.title()
                # 格式: "职位名称-公司名称-国聘"
                if dt and '-' in dt:
                    parts = [p.strip() for p in dt.split('-')]
                    if parts:
                        title = parts[0]  # 第一部分是职位名称
            except Exception:
                pass
            
            # 如果title提取失败，尝试从h1获取
            if not title:
                title = await page.inner_text("h1") if await page.query_selector("h1") else ""
            
            # 提取公司名称
            company = ""
            try:
                # 方法1: 从document.title提取（最可靠）
                if not company:
                    try:
                        dt = await page.title()
                        # 格式: "职位名称-公司名称-国聘"
                        if dt and '-' in dt:
                            parts = [p.strip() for p in dt.split('-')]
                            if len(parts) >= 2:
                                company = parts[1]  # 第二部分是公司名称
                    except Exception:
                        pass
                
                # 方法2: 从特定的公司名称元素提取
                if not company:
                    company_elem = await page.query_selector(".company-name")
                    if company_elem:
                        company = await company_elem.inner_text()
                
                # 方法3: 从body_text中提取
                # 公司名称通常在"单位信息"和"个在招职位"之间
                if not company:
                    # 匹配格式: "单位信息关注{公司名称}XX 个在招职位"
                    company_match = re.search(r'单位信息关注([^\d]+?)\d+\s*个在招职位', body_text)
                    if company_match:
                        company = company_match.group(1).strip()
                
            except Exception as e:
                logger.debug(f"Failed to parse company: {e}")

            # 提取薪资 - 从页面顶部的薪资区域
            salary_raw = None
            salary_min = None
            salary_max = None
            try:
                # 薪资通常在标题下方，格式如 "10-13K" 或 "面议"
                # 从body_text中查找，通常在标题后面
                lines = body_text.split('\n')
                for i, line in enumerate(lines):
                    line = line.strip()
                    # 匹配薪资格式
                    if re.match(r'^\d+[-~]\d+K$', line) or line == '面议':
                        salary_raw = line
                        if salary_raw != "面议":
                            salary_min, salary_max, _ = self.parse_salary(salary_raw)
                        break
            except Exception as e:
                logger.debug(f"Failed to parse salary: {e}")

            # 提取城市 - 从地址图标附近
            city = None
            try:
                # 城市通常格式如 "北京-海淀区" 或 "成都市-天府新区"
                # 需要精确匹配：城市名(2-4字) + 分隔符 + 区县名(以区/县/市结尾)
                # 排除后面跟着的公司名称
                city_pattern = r'([\u4e00-\u9fa5]{2,4})[-·]([\u4e00-\u9fa5]{2,6}(?:区|县|市))(?![\u4e00-\u9fa5])'
                city_matches = re.findall(city_pattern, body_text)
                if city_matches:
                    # 去重并取前两个
                    seen = set()
                    cleaned_parts = []
                    for c, d in city_matches:
                        key = f"{c}-{d}"
                        if key not in seen:
                            seen.add(key)
                            cleaned_parts.append(key)
                        if len(cleaned_parts) >= 2:
                            break
                    if cleaned_parts:
                        city = ', '.join(cleaned_parts)
                    
                    # 过滤明显非地理标签
                    if city and any(k in city for k in ["校招", "社招", "应届", "在校", "经验", "不限", "博士", "硕士", "本科", "大专", "中专", "技校"]):
                        city = None
            except Exception as e:
                logger.debug(f"Failed to parse city: {e}")

            # 提取招聘人数
            headcount = None
            try:
                headcount_match = re.search(r'招聘人数[:：]\s*(\d+)\s*人', body_text)
                if headcount_match:
                    headcount = int(headcount_match.group(1))
            except Exception:
                pass

            # 提取学历要求
            education = None
            try:
                edu_match = re.search(r'最低学历[:：]\s*(博士|硕士|本科|大专|中专|高中|初中|不限)', body_text)
                if edu_match:
                    education = edu_match.group(1)
            except Exception:
                pass

            # 提取工作经验
            experience = None
            try:
                exp_match = re.search(r'工作经验[:：]\s*([\u4e00-\u9fa5\d]+年?|不限|应届生?)', body_text)
                if exp_match:
                    experience = exp_match.group(1).strip()
                    # 如果只是数字，添加"年"后缀
                    if experience and experience.isdigit():
                        experience = f"{experience}年"
            except Exception:
                pass

            # 提取专业要求/技能
            skills = []
            try:
                # 专业要求通常在"专业要求:"后面，可能有多个，用逗号或顿号分隔
                major_match = re.search(r'专业要求[:：]\s*([^\n]+)', body_text)
                if major_match:
                    major_text = major_match.group(1).strip()
                    # 分割专业名称
                    majors = re.split(r'[,，、;；]', major_text)
                    skills.extend([m.strip() for m in majors if m.strip() and len(m.strip()) > 1])
            except Exception:
                pass

            # 提取职位描述
            description = None
            try:
                # 职位介绍通常在"职位介绍"或"岗位职责"标题下
                desc_match = re.search(r'(?:职位介绍|岗位职责|职责描述|岗位介绍)[:：]?\s*\n([\s\S]+?)(?:\n\n|岗位配置|任职要求|福利待遇|$)', body_text)
                if desc_match:
                    description = desc_match.group(1).strip()
                    # 限制描述长度
                    if len(description) > 2000:
                        description = description[:2000] + "..."
            except Exception:
                pass

            await page.close()
            
            # 从 URL 提取 source_id
            source_id = None
            try:
                id_match = re.search(r'[?&]id=([\d]+)', job_url)
                if id_match:
                    source_id = id_match.group(1)
            except Exception:
                pass
            
            # 清理和验证数据
            title = (title or "").strip()
            company = (company or "").strip()
            
            # 清理公司名称：移除可能的额外信息
            if company:
                # 移除"单位信息"、"关注"等前缀
                company = re.sub(r'^(单位信息|关注|单位入口)\s*', '', company)
                # 移除"XX个在招职位"等后缀
                company = re.sub(r'\s*\d+\s*个在招职位.*$', '', company)
                # 移除行业信息（如"国企|建筑业|5000-10000人"）- 注意使用分组而非字符类
                company = re.sub(r'\s*(国企|民企|外企)\|.*$', '', company)
                company = company.strip()
            
            # 打印解析结果用于调试
            logger.info(f"======================================================================")
            logger.info(f"【{title}】")
            logger.info(f"======================================================================")
            logger.info(f"[基本信息]")
            logger.info(f"岗位名称: {title}")
            logger.info(f"公司名称: {company}")
            logger.info(f"来源: {self.SOURCE_NAME}")
            logger.info(f"来源ID: {source_id}")
            logger.info(f"链接: {job_url}")
            logger.info(f"[地点]")
            logger.info(f"城市: {city}")
            logger.info(f"[薪资]")
            logger.info(f"薪资原文: {salary_raw}")
            logger.info(f"[要求]")
            logger.info(f"学历要求: {education}")
            logger.info(f"经验要求: {experience}")
            logger.info(f"[标签/技能]")
            logger.info(f"技能(前10): {skills[:10] if skills else []}")
            logger.info(f"[职位描述]")
            logger.info(f"描述(前200字): {(description[:200] + '...') if description and len(description) > 200 else description}")
            logger.info(f"")
            
            return JobItem(
                title=title or "未知职位",
                company=company or "未知公司",
                url=job_url,
                source=self.SOURCE_NAME,
                source_id=source_id,
                city=city,
                salary_min=salary_min,
                salary_max=salary_max,
                salary_raw=salary_raw,
                education_required=education,
                experience_required=experience,
                skills=skills if skills else None,
                description=description,
            )
        except Exception as e:
            logger.error(f"Error parsing GuoPin detail: {e}")
            import traceback
            traceback.print_exc()
            return None

    def _parse_time(self, time_str: str) -> Optional[datetime]:
        if not time_str:
            return None

        time_str = time_str.strip()
        now = datetime.now()

        try:
            if "今天" in time_str or "今日" in time_str:
                return now
            if "昨天" in time_str or "昨日" in time_str:
                return now - timedelta(days=1)

            m = re.search(r"(\d+)\s*天前", time_str)
            if m:
                return now - timedelta(days=int(m.group(1)))

            m = re.search(r"(\d+)\s*小时前", time_str)
            if m:
                return now - timedelta(hours=int(m.group(1)))

            m = re.search(r"(\d+)\s*分钟前", time_str)
            if m:
                return now - timedelta(minutes=int(m.group(1)))

            m = re.search(r"(\d{4})[-/](\d{1,2})[-/](\d{1,2})", time_str)
            if m:
                return datetime(int(m.group(1)), int(m.group(2)), int(m.group(3)))

            m = re.search(r"(\d{1,2})[-/](\d{1,2})", time_str)
            if m:
                return datetime(now.year, int(m.group(1)), int(m.group(2)))

        except Exception:
            pass

        return None

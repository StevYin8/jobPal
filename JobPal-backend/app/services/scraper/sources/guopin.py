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
        self._ssh_tunnel = None  # SSH 隧道对象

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
        # 关闭 SSH 隧道
        if self._ssh_tunnel is not None:
            try:
                self._ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except Exception as e:
                logger.warning(f"Error closing SSH tunnel: {e}")
            self._ssh_tunnel = None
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
                        
                        # 发布时间 - 尝试多个可能的字段
                        pub_date = None
                        time_fields = [
                            'pub_date', 'publish_date', 'published_at', 'created_at',
                            'update_time', 'updated_at', 'post_time', 'release_time',
                            'pub_time', 'publish_time', 'refresh_time', 'last_update_time'
                        ]
                        for field in time_fields:
                            if field in it:
                                time_value = it.get(field)
                                if time_value:
                                    pub_date = self._parse_time(str(time_value))
                                    if pub_date:
                                        break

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
                            pub_date=pub_date,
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
        解析国聘网职位详情页 - 通过拦截API响应获取结构化数据
        
        国聘网详情页会调用 /api/jobs/v1/info?id=xxx API，返回完整的职位信息，
        包括 job_name, company_name, district_list[].address, contents 等字段。
        直接使用API数据比解析DOM更可靠。
        """
        # 只解析真正的职位详情页
        if (not job_url) or ("/job/detail" not in job_url):
            logger.warning(f"Skip non-detail URL for GuoPin detail parsing: {job_url}")
            return None

        await self._init_browser()
        if not self._context:
            return None

        job_api_data = None  # 存储拦截到的API数据
        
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

            # 拦截 API 响应
            async def _on_response(resp):
                nonlocal job_api_data
                try:
                    # 只关心职位详情API
                    if "/api/jobs/v1/info" in resp.url:
                        ct = (resp.headers.get("content-type") or "").lower()
                        if "application/json" in ct:
                            data = await resp.json()
                            if isinstance(data, dict) and data.get("code") == 200 and data.get("data"):
                                job_api_data = data.get("data")
                                logger.debug(f"Captured job API data for {resp.url}")
                except Exception as e:
                    logger.debug(f"Error parsing API response: {e}")

            page.on("response", _on_response)

            await page.goto(job_url, wait_until="domcontentloaded", timeout=30000)
            
            # 等待API响应
            await page.wait_for_timeout(5000)

            await page.close()
            
            # 如果成功拦截到API数据，使用结构化数据
            if job_api_data:
                return self._parse_job_api_data(job_api_data, job_url)
            else:
                logger.warning(f"Failed to capture API data for {job_url}")
                return None
                
        except Exception as e:
            logger.error(f"Error fetching GuoPin detail: {e}")
            import traceback
            traceback.print_exc()
            return None
    
    def _extract_skills_from_description(self, description: str, title: str = "") -> List[str]:
        """
        从职位描述中提取技能关键词
        
        包括：
        1. 技术技能：Python, Java, MySQL 等
        2. 金融技能：理财规划、证券从业、基金等
        3. 办公技能：Office、Excel、PPT 等
        4. 语言技能：英语、日语等
        5. 证书资质：CPA、CFA、一建等
        6. 行业技能：合同管理、项目管理等
        """
        if not description:
            return []
        
        text = (title + " " + description).lower()
        found_skills = []
        
        # 1. 技术技能 - 使用基类方法
        tech_skills = self.extract_skills(description)
        found_skills.extend(tech_skills)
        
        # 2. 金融证券技能
        finance_skills = {
            # 证券从业资格
            "证券从业资格": ["证券从业资格", "证券从业"],
            "基金从业资格": ["基金从业资格", "基金从业"],
            "保险从业资格": ["保险从业资格", "保险从业"],
            "期货从业资格": ["期货从业资格", "期货从业"],
            # 金融证书
            "CFA": ["cfa", "chartered financial analyst"],
            "CPA": ["cpa", "注册会计师"],
            "FRM": ["frm", "金融风险管理师"],
            "AFP": ["afp", "金融理财师"],
            "CFP": ["cfp", "国际金融理财师"],
            # 金融业务
            "理财规划": ["理财规划", "财富管理"],
            "资产配置": ["资产配置"],
            "风险管理": ["风险管理", "风控"],
            "投资分析": ["投资分析"],
            "量化交易": ["量化交易", "算法交易"],
        }
        
        for skill_name, patterns in finance_skills.items():
            if any(p in text for p in patterns):
                if skill_name not in found_skills:
                    found_skills.append(skill_name)
        
        # 3. 办公软件技能
        office_skills = {
            "Office": ["office", "ms office", "microsoft office"],
            "Excel": ["excel", "xlsx"],
            "Word": ["word", "doc", "docx"],
            "PowerPoint": ["powerpoint", "ppt", "pptx"],
            "Outlook": ["outlook"],
            "WPS": ["wps"],
            "Photoshop": ["photoshop", "ps"],
            "CAD": ["cad", "autocad"],
        }
        
        for skill_name, patterns in office_skills.items():
            if any(p in text for p in patterns):
                if skill_name not in found_skills:
                    found_skills.append(skill_name)
        
        # 4. 语言技能
        language_skills = {
            "英语": ["英语", "english", "雅思", "ielts", "托福", "toefl"],
            "日语": ["日语", "japanese", "n1", "n2", "n3"],
            "法语": ["法语", "french"],
            "德语": ["德语", "german"],
            "韩语": ["韩语", "korean", "topik"],
            "西班牙语": ["西班牙语", "spanish"],
        }
        
        for skill_name, patterns in language_skills.items():
            if any(p in text for p in patterns):
                if skill_name not in found_skills:
                    found_skills.append(skill_name)
        
        # 5. 工程类资质证书
        engineering_certs = {
            "一级建造师": ["一级建造师", "一建"],
            "二级建造师": ["二级建造师", "二建"],
            "注册电气工程师": ["注册电气工程师", "注电"],
            "注册结构工程师": ["注册结构工程师", "注结"],
            "监理工程师": ["监理工程师", "监理证"],
            "造价工程师": ["造价工程师", "造价师"],
            "咨询工程师": ["咨询工程师"],
            "PMP": ["pmp", "项目管理"],
        }
        
        for skill_name, patterns in engineering_certs.items():
            if any(p in text for p in patterns):
                if skill_name not in found_skills:
                    found_skills.append(skill_name)
        
        # 6. 行业通用技能
        general_skills = {
            "合同管理": ["合同管理"],
            "招标管理": ["招标管理", "招标"],
            "采购管理": ["采购管理", "采购"],
            "项目管理": ["项目管理"],
            "供应链管理": ["供应链管理", "供应链"],
            "数据分析": ["数据分析"],
            "市场营销": ["市场营销", "营销策划"],
            "品牌管理": ["品牌管理"],
            "公共关系": ["公共关系", "pr"],
            "人力资源": ["人力资源", "hr"],
        }
        
        for skill_name, patterns in general_skills.items():
            if any(p in text for p in patterns):
                if skill_name not in found_skills:
                    found_skills.append(skill_name)
        
        # 7. 专业知识领域（从职位标题中提取）
        if title:
            domain_keywords = [
                "暗通", "电气", "土建", "结构", "机械", "化工", 
                "环保", "安全", "消防", "通信", "网络", "物流",
                "财务", "审计", "法务", "行政", "翻译", "设计",
            ]
            for kw in domain_keywords:
                if kw in title and kw not in found_skills:
                    found_skills.append(kw)
        
        # 去重并保持顺序
        seen = set()
        result = []
        for skill in found_skills:
            skill_clean = skill.strip()
            if skill_clean and skill_clean.lower() not in seen:
                seen.add(skill_clean.lower())
                result.append(skill_clean)
        
        return result
    
    def _parse_job_api_data(self, data: Dict[str, Any], job_url: str) -> Optional[JobItem]:
        """
        解析国聘网 /api/jobs/v1/info API 返回的结构化数据
        
        API数据字段说明:
        - job_id: 职位ID
        - job_name: 职位名称
        - company_name: 公司名称
        - company_info.name: 公司名称（备用）
        - district_list[].area_cn: 城市名称（如"保亭"）
        - district_list[].address: 详细地址（如"海南省保亭热带作物研究所"）
        - min_wage/max_wage: 薪资范围
        - is_negotiable: 是否面议
        - education_cn: 学历要求
        - experience_cn: 经验要求
        - major_cn: 专业要求列表
        - contents: 职位描述
        - company_info.industry_cn: 行业
        - company_info.scale_cn: 公司规模
        - company_info.nature_cn: 公司性质（国企/民企等）
        """
        try:
            # 基本信息
            job_id = data.get("job_id", "")
            title = data.get("job_name", "").strip()
            company = data.get("company_name", "").strip()
            
            # 备用：从 company_info 获取公司名
            if not company:
                company_info = data.get("company_info", {})
                company = (company_info.get("name") or company_info.get("show_name") or "").strip()
            
            # 城市和地址 - 从 district_list 获取
            city = None
            address = None
            district_list = data.get("district_list", [])
            if district_list and isinstance(district_list, list):
                first_district = district_list[0]
                if isinstance(first_district, dict):
                    city = first_district.get("area_cn", "").strip() or None
                    address = first_district.get("address", "").strip() or None
            
            # 薪资
            salary_raw = None
            salary_min = None
            salary_max = None
            is_negotiable = data.get("is_negotiable", False)
            if is_negotiable:
                salary_raw = "面议"
            else:
                min_wage = data.get("min_wage", 0)
                max_wage = data.get("max_wage", 0)
                wage_unit = data.get("wage_unit_cn", "")
                if min_wage and max_wage:
                    salary_raw = f"{min_wage}-{max_wage}{wage_unit}".strip()
                    salary_min, salary_max, _ = self.parse_salary(salary_raw)
            
            # 学历/经验
            education = data.get("education_cn", "").strip() or None
            experience = data.get("experience_cn", "").strip() or None
            
            # 职位描述
            description = data.get("contents", "").strip() or None
            if description and len(description) > 3000:
                description = description[:3000] + "..."
            
            # 技能提取 - 组合专业要求和描述中的技能
            skills = []
            
            # 1. 从 major_cn 获取专业要求
            major_cn = data.get("major_cn", [])
            if isinstance(major_cn, list):
                skills.extend(major_cn)
            
            # 2. 从描述中提取技能关键词
            if description:
                extracted_skills = self._extract_skills_from_description(description, title)
                for skill in extracted_skills:
                    if skill not in skills:  # 避免重复
                        skills.append(skill)
            
            # 公司信息
            company_info = data.get("company_info", {})
            company_industry = company_info.get("industry_cn", "").strip() or None
            company_size = company_info.get("scale_cn", "").strip() or None
            company_nature = company_info.get("nature_cn", "").strip()  # 国企/民企等
            
            # 标签
            tags = data.get("job_custom_tags_cn", [])
            if not isinstance(tags, list):
                tags = []
            # 添加公司性质到标签
            if company_nature and company_nature not in tags:
                tags.insert(0, company_nature)
            
            # 招聘类型
            recruitment_type = data.get("recruitment_type_cn", "")  # 社会招聘/校园招聘等
            if recruitment_type and recruitment_type not in tags:
                tags.append(recruitment_type)
            
            # 发布时间 - 尝试多个可能的字段
            pub_date = None
            time_fields = [
                'pub_date', 'publish_date', 'published_at', 'created_at',
                'update_time', 'updated_at', 'post_time', 'release_time',
                'pub_time', 'publish_time', 'refresh_time', 'last_update_time',
                'online_time', 'release_date'
            ]
            for field in time_fields:
                if field in data:
                    time_value = data.get(field)
                    if time_value:
                        pub_date = self._parse_time(str(time_value))
                        if pub_date:
                            logger.info(f"找到发布时间字段: {field} = {time_value} -> {pub_date}")
                            break
            
            # 如果没有找到发布时间，记录所有可能的时间字段
            if not pub_date:
                logger.warning(f"未找到发布时间，检查所有可能的时间字段:")
                for key, value in data.items():
                    if any(t in key.lower() for t in ['time', 'date', 'at', 'refresh', 'update', 'online', 'release']):
                        logger.warning(f"  {key}: {value}")
            
            # 打印解析结果用于调试
            logger.info(f"======================================================================")
            logger.info(f"【{title}】")
            logger.info(f"======================================================================")
            logger.info(f"[基本信息]")
            logger.info(f"岗位名称: {title}")
            logger.info(f"公司名称: {company}")
            logger.info(f"来源: {self.SOURCE_NAME}")
            logger.info(f"来源ID: {job_id}")
            logger.info(f"链接: {job_url}")
            logger.info(f"[地点]")
            logger.info(f"城市: {city}")
            logger.info(f"地址: {address}")
            logger.info(f"[薪资]")
            logger.info(f"薪资原文: {salary_raw}")
            logger.info(f"[要求]")
            logger.info(f"学历要求: {education}")
            logger.info(f"经验要求: {experience}")
            logger.info(f"[标签/技能]")
            logger.info(f"标签: {tags}")
            logger.info(f"技能(前10): {skills[:10] if skills else []}")
            logger.info(f"[职位描述]")
            logger.info(f"描述(前200字): {(description[:200] + '...') if description and len(description) > 200 else description}")
            logger.info(f"[发布时间]")
            logger.info(f"发布时间: {pub_date}")
            logger.info(f"")
            
            return JobItem(
                title=title or "未知职位",
                company=company or "未知公司",
                url=job_url,
                source=self.SOURCE_NAME,
                source_id=str(job_id).strip(),
                city=city,
                district=address,  # 使用address字段作为district
                company_address=address,  # 同时保存到company_address
                salary_min=salary_min,
                salary_max=salary_max,
                salary_raw=salary_raw,
                education_required=education,
                experience_required=experience,
                skills=skills if skills else None,
                tags=tags if tags else None,
                description=description,
                company_industry=company_industry,
                company_size=company_size,
                pub_date=pub_date,
            )
        except Exception as e:
            logger.error(f"Error parsing GuoPin API data: {e}")
            import traceback
            traceback.print_exc()
            return None

    def _parse_time(self, time_str: str) -> Optional[datetime]:
        """
        解析时间字符串，支持多种格式：
        - 相对时间：今天、昨天、X天前、X小时前、X分钟前
        - 绝对时间：2024-01-01、2024/01/01、01-01
        - 时间戳：毫秒级或秒级
        """
        if not time_str:
            return None

        time_str = time_str.strip()
        now = datetime.now()

        try:
            # 1. 尝试解析时间戳（毫秒或秒）
            if time_str.isdigit():
                timestamp = int(time_str)
                # 毫秒级时间戳（13位）
                if timestamp > 10000000000:
                    return datetime.fromtimestamp(timestamp / 1000)
                # 秒级时间戳（10位）
                elif timestamp > 1000000000:
                    return datetime.fromtimestamp(timestamp)
            
            # 2. 相对时间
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

            # 3. 绝对时间 - YYYY-MM-DD 或 YYYY/MM/DD
            m = re.search(r"(\d{4})[-/](\d{1,2})[-/](\d{1,2})", time_str)
            if m:
                return datetime(int(m.group(1)), int(m.group(2)), int(m.group(3)))

            # 4. 绝对时间 - MM-DD 或 MM/DD（使用当前年份）
            m = re.search(r"(\d{1,2})[-/](\d{1,2})", time_str)
            if m:
                return datetime(now.year, int(m.group(1)), int(m.group(2)))
            
            # 5. ISO 8601 格式：2024-01-01T12:00:00Z 或 2024-01-01T12:00:00+08:00
            try:
                from dateutil import parser
                return parser.parse(time_str)
            except:
                pass

        except Exception as e:
            logger.debug(f"解析时间失败: {time_str} - {e}")

        return None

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
            logger.debug(f"DB connection settings: use_ssh_tunnel={settings.use_ssh_tunnel}")
            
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
            
            logger.debug(f"Parsed DB config: host={host}, port={port}, user={user}, database={database}")
            
            # 检查是否需要 SSH 隧道
            connect_host = host
            connect_port = port
            
            if settings.use_ssh_tunnel:
                # 使用 SSH 隧道
                # 检查隧道是否存在且活跃
                tunnel_needs_restart = (
                    self._ssh_tunnel is None or 
                    not hasattr(self._ssh_tunnel, 'is_active') or 
                    not self._ssh_tunnel.is_active
                )
                
                logger.debug(f"SSH tunnel status: exists={self._ssh_tunnel is not None}, needs_restart={tunnel_needs_restart}")
                
                if tunnel_needs_restart:
                    # 先关闭旧隧道（如果存在）
                    if self._ssh_tunnel is not None:
                        try:
                            logger.info("Stopping old SSH tunnel...")
                            self._ssh_tunnel.stop()
                        except Exception as e:
                            logger.warning(f"Error stopping old tunnel: {e}")
                    
                    try:
                        from sshtunnel import SSHTunnelForwarder
                        
                        logger.info(f"Creating SSH tunnel to {settings.ssh_host}:{settings.ssh_port}...")
                        logger.debug(f"SSH config: user={settings.ssh_user}, key={settings.ssh_pkey}")
                        
                        self._ssh_tunnel = SSHTunnelForwarder(
                            (settings.ssh_host, settings.ssh_port),
                            ssh_username=settings.ssh_user,
                            ssh_pkey=settings.ssh_pkey,
                            ssh_private_key_password=settings.ssh_passphrase,
                            remote_bind_address=(host, port),
                            local_bind_address=('127.0.0.1', 0)  # 自动选择可用端口
                        )
                        self._ssh_tunnel.start()
                        logger.info(f"✅ SSH tunnel established! Local port: {self._ssh_tunnel.local_bind_port}")
                    except Exception as e:
                        logger.error(f"❌ Failed to create SSH tunnel: {e}", exc_info=True)
                        return None
                else:
                    logger.debug(f"♻️ Reusing existing SSH tunnel on port {self._ssh_tunnel.local_bind_port}")
                
                connect_host = '127.0.0.1'
                connect_port = self._ssh_tunnel.local_bind_port
            
            logger.debug(f"Connecting to MySQL: {connect_host}:{connect_port}")
            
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
            logger.debug(f"✅ MySQL connection established successfully")
            
            return conn
        except Exception as e:
            logger.warning(f"❌ Failed to create direct DB connection: {e}", exc_info=True)
            return None

    async def check_existing_jobs(self, job_urls: List[str]) -> set:
        """
        检查哪些职位URL已经存在于数据库中
        
        Args:
            job_urls: 职位URL列表
        
        Returns:
            已存在的URL集合
        """
        if not job_urls:
            return set()
        
        import hashlib
        
        # 计算URL的hash值
        url_hashes = {hashlib.md5(url.encode('utf-8')).hexdigest(): url for url in job_urls}
        
        conn = None
        try:
            conn = self._get_db_connection()
            if conn is None:
                logger.warning("无法连接数据库，跳过重复检查")
                return set()
            
            with conn.cursor() as cursor:
                # 批量查询已存在的URL hash
                placeholders = ', '.join(['%s'] * len(url_hashes))
                query = f"SELECT url_hash FROM jobs WHERE url_hash IN ({placeholders})"
                cursor.execute(query, tuple(url_hashes.keys()))
                
                existing_hashes = {row[0] for row in cursor.fetchall()}
                existing_urls = {url_hashes[h] for h in existing_hashes if h in url_hashes}
                
                logger.info(f"数据库检查: {len(job_urls)} 个职位中有 {len(existing_urls)} 个已存在")
                return existing_urls
                
        except Exception as e:
            logger.error(f"检查已存在职位失败: {e}")
            return set()
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass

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
            logger.debug(f"DB connection settings: use_ssh_tunnel={settings.use_ssh_tunnel}")
            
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
            
            logger.debug(f"Parsed DB config: host={host}, port={port}, user={user}, database={database}")
            
            # 检查是否需要 SSH 隧道
            connect_host = host
            connect_port = port
            
            if settings.use_ssh_tunnel:
                # 使用 SSH 隧道
                # 检查隧道是否存在且活跃
                tunnel_needs_restart = (
                    self._ssh_tunnel is None or 
                    not hasattr(self._ssh_tunnel, 'is_active') or 
                    not self._ssh_tunnel.is_active
                )
                
                logger.debug(f"SSH tunnel status: exists={self._ssh_tunnel is not None}, needs_restart={tunnel_needs_restart}")
                
                if tunnel_needs_restart:
                    # 先关闭旧隧道（如果存在）
                    if self._ssh_tunnel is not None:
                        try:
                            logger.info("Stopping old SSH tunnel...")
                            self._ssh_tunnel.stop()
                        except Exception as e:
                            logger.warning(f"Error stopping old tunnel: {e}")
                    
                    try:
                        from sshtunnel import SSHTunnelForwarder
                        
                        logger.info(f"Creating SSH tunnel to {settings.ssh_host}:{settings.ssh_port}...")
                        logger.debug(f"SSH config: user={settings.ssh_user}, key={settings.ssh_pkey}")
                        
                        self._ssh_tunnel = SSHTunnelForwarder(
                            (settings.ssh_host, settings.ssh_port),
                            ssh_username=settings.ssh_user,
                            ssh_pkey=settings.ssh_pkey,
                            ssh_private_key_password=settings.ssh_passphrase,
                            remote_bind_address=(host, port),
                            local_bind_address=('127.0.0.1', 0)  # 自动选择可用端口
                        )
                        self._ssh_tunnel.start()
                        logger.info(f"✅ SSH tunnel established! Local port: {self._ssh_tunnel.local_bind_port}")
                    except Exception as e:
                        logger.error(f"❌ Failed to create SSH tunnel: {e}", exc_info=True)
                        return None
                else:
                    logger.debug(f"♻️ Reusing existing SSH tunnel on port {self._ssh_tunnel.local_bind_port}")
                
                connect_host = '127.0.0.1'
                connect_port = self._ssh_tunnel.local_bind_port
            
            logger.debug(f"Connecting to MySQL: {connect_host}:{connect_port}")
            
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
            logger.debug(f"✅ MySQL connection established successfully")
            return conn
        except Exception as e:
            logger.warning(f"❌ Failed to create direct DB connection: {e}", exc_info=True)
            return None

    async def save_jobs_to_db(self, jobs: List[JobItem]) -> int:
        """
        保存职位到数据库，使用直接的 pymysql 连接
        
        Args:
            jobs: JobItem 列表
        
        Returns:
            成功保存的数量
        """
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
                        logger.warning(f"Failed to get DB connection for job: {job.title[:30]}... (attempt {attempt + 1}/{max_retries})")
                        if attempt < max_retries - 1:
                            # 等待后重试（可能是 SSH 隧道需要重建）
                            await asyncio.sleep(2)
                            continue
                        else:
                            # 最后一次尝试也失败了，跳过这个 job
                            break
                    
                    with conn.cursor() as cursor:
                        # 检查是否已存在（通过 url_hash）
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        cursor.execute(
                            "SELECT id FROM jobs WHERE url_hash = %s LIMIT 1",
                            (url_hash,)
                        )
                        existing = cursor.fetchone()
                        
                        if existing:
                            logger.debug(f"Job already exists: {job.source_id}")
                            break  # 已存在，跳过
                        
                        # 准备数据
                        job_data = job.to_dict()
                        job_data['url_hash'] = url_hash
                        
                        # 转换 JSON 字段
                        if job_data.get('city'):
                            if isinstance(job_data['city'], str):
                                job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                            elif isinstance(job_data['city'], list):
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
                        
                        # 设置默认值
                        if not job_data.get('job_type'):
                            job_data['job_type'] = 'full-time'
                        
                        job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                        
                        # 构建 INSERT 语句
                        columns = [
                            'title', 'company', 'url', 'source', 'url_hash',
                            'city', 'district', 'salary_min', 'salary_max', 'salary_months', 'salary_raw',
                            'salary_currency', 'description', 'benefits',
                            'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                            'company_size', 'company_industry', 'company_stage',
                            'experience_required', 'education_required', 'job_type', 'is_remote',
                            'tags', 'skills', 'source_id',
                            'publisher_name', 'publisher_title', 'pub_date',
                            'contact_email', 'contact_phone', 'contact_wechat'
                        ]
                        
                        insert_columns = []
                        insert_values = []
                        
                        for col in columns:
                            value = job_data.get(col)
                            if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                insert_columns.append(col)
                                insert_values.append(value)
                            elif value is not None:
                                insert_columns.append(col)
                                insert_values.append(value)
                        
                        placeholders = ', '.join(['%s'] * len(insert_columns))
                        column_names = ', '.join(insert_columns)
                        
                        insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                        cursor.execute(insert_sql, tuple(insert_values))
                        conn.commit()
                        saved += 1
                        logger.info(f"Saved job: {job.title[:40]}...")
                        break  # 成功，跳出重试循环
                        
                except Exception as e:
                    logger.warning(f"Failed to save job (attempt {attempt + 1}/{max_retries}): {e}")
                    if attempt < max_retries - 1:
                        await asyncio.sleep(2)  # 重试前等待
                finally:
                    if conn:
                        try:
                            conn.close()
                        except:
                            pass
        
        logger.info(f"Saved {saved}/{len(jobs)} jobs to database")
        return saved

    async def fetch_and_save_jobs_batch(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        max_pages: int = 10,
        batch_size: int = 20,
    ) -> Dict[str, int]:
        """
        批量抓取并保存职位，优化性能
        
        流程:
        1. 获取职位列表
        2. 检查数据库，过滤已存在的职位
        3. 分批抓取详情（每批 batch_size 个）
        4. 每批抓取完立即保存到数据库
        
        Args:
            keyword: 搜索关键词
            city: 城市
            max_pages: 最大页数
            batch_size: 每批处理的职位数量
        
        Returns:
            统计信息字典
        """
        stats = {
            "total_found": 0,      # 找到的职位总数
            "already_exists": 0,   # 已存在的职位数
            "to_fetch": 0,         # 需要抓取详情的职位数
            "fetched": 0,          # 成功抓取详情的职位数
            "saved": 0,            # 成功保存的职位数
            "failed": 0,           # 失败的职位数
        }
        
        logger.info(f"开始批量抓取: keyword={keyword}, city={city}, max_pages={max_pages}, batch_size={batch_size}")
        
        try:
            for page in range(1, max_pages + 1):
                logger.info(f"\n{'='*60}")
                logger.info(f"第 {page}/{max_pages} 页")
                logger.info(f"{'='*60}")
                
                # 1. 获取职位列表
                jobs = await self.fetch_job_list(keyword=keyword, city=city, page=page, page_size=20)
                
                if not jobs:
                    logger.info("没有更多职位，停止抓取")
                    break
                
                stats["total_found"] += len(jobs)
                logger.info(f"找到 {len(jobs)} 个职位")
                
                # 2. 检查数据库，过滤已存在的职位
                job_urls = [job.url for job in jobs]
                existing_urls = await self.check_existing_jobs(job_urls)
                
                # 过滤出需要抓取详情的职位
                new_jobs = [job for job in jobs if job.url not in existing_urls]
                stats["already_exists"] += len(existing_urls)
                stats["to_fetch"] += len(new_jobs)
                
                logger.info(f"过滤后: {len(new_jobs)} 个新职位需要抓取详情")
                
                if not new_jobs:
                    logger.info("本页没有新职位，继续下一页")
                    await asyncio.sleep(2)
                    continue
                
                # 3. 分批抓取详情并保存
                for i in range(0, len(new_jobs), batch_size):
                    batch = new_jobs[i:i + batch_size]
                    batch_num = i // batch_size + 1
                    total_batches = (len(new_jobs) + batch_size - 1) // batch_size
                    
                    logger.info(f"\n批次 {batch_num}/{total_batches}: 处理 {len(batch)} 个职位")
                    
                    # 抓取详情
                    detailed_jobs = []
                    for j, job in enumerate(batch, 1):
                        try:
                            logger.info(f"  [{j}/{len(batch)}] {job.title[:40]}...")
                            detail = await self.fetch_job_detail(job.url)
                            
                            if detail:
                                detailed_jobs.append(detail)
                                stats["fetched"] += 1
                            else:
                                stats["failed"] += 1
                                logger.warning(f"    ✗ 获取详情失败")
                            
                            await asyncio.sleep(1)  # 避免请求过快
                            
                        except Exception as e:
                            stats["failed"] += 1
                            logger.error(f"    ✗ 错误: {e}")
                    
                    # 保存到数据库
                    if detailed_jobs:
                        logger.info(f"\n  💾 保存 {len(detailed_jobs)} 个职位到数据库...")
                        saved_count = await self.save_jobs_to_db(detailed_jobs)
                        stats["saved"] += saved_count
                        logger.info(f"  ✅ 成功保存 {saved_count} 个职位")
                
                # 页面间延迟
                if page < max_pages:
                    await asyncio.sleep(2)
            
            # 打印最终统计
            logger.info(f"\n{'='*60}")
            logger.info(f"批量抓取完成")
            logger.info(f"{'='*60}")
            logger.info(f"找到职位: {stats['total_found']}")
            logger.info(f"已存在: {stats['already_exists']}")
            logger.info(f"需要抓取: {stats['to_fetch']}")
            logger.info(f"成功抓取: {stats['fetched']}")
            logger.info(f"成功保存: {stats['saved']}")
            logger.info(f"失败: {stats['failed']}")
            logger.info(f"{'='*60}")
            
            return stats
            
        except Exception as e:
            logger.error(f"批量抓取出错: {e}")
            import traceback
            traceback.print_exc()
            return stats

        """
        保存职位到数据库，使用直接的 pymysql 连接
        
        Args:
            jobs: JobItem 列表
        
        Returns:
            成功保存的数量
        """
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
                        logger.warning(f"Failed to get DB connection for job: {job.title[:30]}... (attempt {attempt + 1}/{max_retries})")
                        if attempt < max_retries - 1:
                            # 等待后重试（可能是 SSH 隧道需要重建）
                            await asyncio.sleep(2)
                            continue
                        else:
                            # 最后一次尝试也失败了，跳过这个 job
                            break
                    
                    with conn.cursor() as cursor:
                        # 检查是否已存在（通过 url_hash）
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        cursor.execute(
                            "SELECT id FROM jobs WHERE url_hash = %s LIMIT 1",
                            (url_hash,)
                        )
                        existing = cursor.fetchone()
                        
                        if existing:
                            logger.debug(f"Job already exists: {job.source_id}")
                            break  # 已存在，跳过
                        
                        # 准备数据
                        job_data = job.to_dict()
                        job_data['url_hash'] = url_hash
                        
                        # 转换 JSON 字段
                        if job_data.get('city'):
                            if isinstance(job_data['city'], str):
                                job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                            elif isinstance(job_data['city'], list):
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
                        
                        # 设置默认值
                        if not job_data.get('job_type'):
                            job_data['job_type'] = 'full-time'
                        
                        job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                        
                        # 构建 INSERT 语句
                        columns = [
                            'title', 'company', 'url', 'source', 'url_hash',
                            'city', 'district', 'salary_min', 'salary_max', 'salary_months', 'salary_raw',
                            'salary_currency', 'description', 'benefits',
                            'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                            'company_size', 'company_industry', 'company_stage',
                            'experience_required', 'education_required', 'job_type', 'is_remote',
                            'tags', 'skills', 'source_id',
                            'publisher_name', 'publisher_title', 'pub_date',
                            'contact_email', 'contact_phone', 'contact_wechat'
                        ]
                        
                        insert_columns = []
                        insert_values = []
                        
                        for col in columns:
                            value = job_data.get(col)
                            if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                insert_columns.append(col)
                                insert_values.append(value)
                            elif value is not None:
                                insert_columns.append(col)
                                insert_values.append(value)
                        
                        placeholders = ', '.join(['%s'] * len(insert_columns))
                        column_names = ', '.join(insert_columns)
                        
                        insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                        cursor.execute(insert_sql, tuple(insert_values))
                        conn.commit()
                        saved += 1
                        logger.info(f"Saved job: {job.title[:40]}...")
                        break  # 成功，跳出重试循环
                        
                except Exception as e:
                    logger.warning(f"Failed to save job (attempt {attempt + 1}/{max_retries}): {e}")
                    if attempt < max_retries - 1:
                        await asyncio.sleep(2)  # 重试前等待
                finally:
                    if conn:
                        try:
                            conn.close()
                        except:
                            pass
        
        logger.info(f"Saved {saved}/{len(jobs)} jobs to database")
        return saved

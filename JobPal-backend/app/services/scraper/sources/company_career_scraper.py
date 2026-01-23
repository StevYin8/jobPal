"""
通用公司官网招聘爬虫框架

设计原则:
1. 配置驱动 - 通过配置文件定义各公司官网的爬取规则
2. 支持多种页面结构 - 分页列表、无限滚动、Ajax 加载等
3. 多种选择器 - CSS、XPath、正则、JSON Path
4. 自动适配 - 智能识别常见招聘页面模式
5. 容错处理 - 单个页面失败不影响整体爬取

使用方式:
    from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper
    from app.services.scraper.sources.company_configs import COMPANY_CONFIGS
    
    scraper = CompanyCareerScraper(config=COMPANY_CONFIGS["alibaba"])
    jobs = await scraper.fetch_job_list(keyword="Python")
"""

import re
import json
import asyncio
from datetime import datetime
from typing import List, Optional, Dict, Any, Union
from urllib.parse import urljoin, urlencode, urlparse, parse_qs
from dataclasses import dataclass, field
from enum import Enum

from loguru import logger
from playwright.async_api import async_playwright, Page, Browser, BrowserContext
from bs4 import BeautifulSoup

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper


class PageType(str, Enum):
    """页面类型"""
    STATIC_LIST = "static_list"          # 静态分页列表
    INFINITE_SCROLL = "infinite_scroll"  # 无限滚动
    AJAX_LIST = "ajax_list"              # Ajax 加载列表
    API_JSON = "api_json"                # 直接 API 返回 JSON
    SPA = "spa"                          # 单页应用 (React/Vue)


class SelectorType(str, Enum):
    """选择器类型"""
    CSS = "css"
    XPATH = "xpath"
    REGEX = "regex"
    JSON_PATH = "json_path"


@dataclass
class FieldSelector:
    """字段选择器配置"""
    selector: str                          # 选择器表达式
    type: SelectorType = SelectorType.CSS  # 选择器类型
    attribute: Optional[str] = None        # 提取的属性 (如 href, src)，None 表示提取文本
    regex: Optional[str] = None            # 后处理正则表达式
    default: Optional[str] = None          # 默认值
    multiple: bool = False                 # 是否提取多个值
    join_separator: str = ", "             # 多值连接符
    transform: Optional[str] = None        # 转换函数名 (如 "strip", "lower")


@dataclass
class CompanyConfig:
    """公司招聘官网配置"""
    # 基本信息
    company_id: str                        # 唯一标识 (如 "alibaba")
    company_name: str                      # 公司名称 (如 "阿里巴巴")
    company_name_en: Optional[str] = None  # 英文名称
    career_url: str = ""                   # 招聘页面 URL
    
    # 页面类型
    page_type: PageType = PageType.STATIC_LIST
    
    # 列表页配置
    list_container: Optional[str] = None   # 列表容器选择器
    job_item_selector: str = ""            # 职位项选择器
    
    # 分页配置
    pagination: Optional[Dict[str, Any]] = None  # 分页配置
    # {
    #     "type": "query_param" | "path" | "click" | "scroll",
    #     "param_name": "page",           # 分页参数名
    #     "start_page": 1,                # 起始页码
    #     "max_pages": 10,                # 最大页数
    #     "next_button": ".next-btn",     # 下一页按钮选择器
    # }
    
    # 搜索配置
    search: Optional[Dict[str, Any]] = None  # 搜索配置
    # {
    #     "url": "https://xxx/search",    # 搜索 URL
    #     "method": "GET" | "POST",
    #     "keyword_param": "q",           # 关键词参数名
    #     "city_param": "city",           # 城市参数名
    # }
    
    # 字段映射 - 列表页
    list_fields: Dict[str, Union[FieldSelector, str]] = field(default_factory=dict)
    # {
    #     "title": FieldSelector(selector=".job-title", type=SelectorType.CSS),
    #     "url": FieldSelector(selector="a", attribute="href"),
    #     ...
    # }
    
    # 详情页配置
    detail_enabled: bool = True            # 是否获取详情页
    detail_fields: Dict[str, Union[FieldSelector, str]] = field(default_factory=dict)
    
    # API 配置 (当 page_type 为 API_JSON 时)
    api: Optional[Dict[str, Any]] = None
    # {
    #     "url": "https://xxx/api/jobs",
    #     "method": "GET",
    #     "headers": {},
    #     "params": {},
    #     "data_path": "data.jobs",       # JSON 数据路径
    #     "field_mapping": {              # 字段映射
    #         "title": "jobTitle",
    #         "city": "location.city",
    #     }
    # }
    
    # 请求配置
    headers: Dict[str, str] = field(default_factory=dict)
    cookies: Dict[str, str] = field(default_factory=dict)
    rate_limit: float = 1.0                # 请求间隔 (秒)
    timeout: int = 30000                   # 超时时间 (毫秒)
    
    # 浏览器配置
    wait_for: Optional[str] = None         # 等待元素出现
    wait_time: int = 2000                  # 额外等待时间 (毫秒)
    scroll_to_bottom: bool = False         # 是否滚动到底部
    scroll_delay: int = 1000               # 每次滚动后的等待时间 (毫秒)
    custom_js: Optional[str] = None        # 可选：页面加载后执行的自定义 JS（用于点 Tab/关闭弹窗/触发渲染）
    custom_js_timeout: int = 10000         # custom_js 执行超时 (毫秒)
    
    # 反爬配置
    use_stealth: bool = True               # 使用 stealth 模式
    random_delay: bool = True              # 随机延迟
    
    # 数据处理
    post_processors: List[str] = field(default_factory=list)  # 后处理函数
    
    # 公司元信息
    company_industry: Optional[str] = None
    company_size: Optional[str] = None
    company_stage: Optional[str] = None

    # 聚合招聘配置（可选）
    aggregator_config: Optional[Dict[str, Any]] = None
    # {
    #     "source_url": "https://.../data.json",  # 聚合数据源
    #     "sub_company_path": "mainCompanies.businessList",  # 子公司列表在JSON中的路径
    #     "sub_company_link_key": "link"  # 子公司链接在每个对象中的key
    # }

    # 聚合招聘配置（可选）
    aggregator_config: Optional[Dict[str, Any]] = None
    # {
    #     "source_url": "https://.../data.json",  # 聚合数据源
    #     "sub_company_path": "mainCompanies.businessList",  # 子公司列表在JSON中的路径
    #     "sub_company_link_key": "link"  # 子公司链接在每个对象中的key
    # }
    
    def __post_init__(self):
        """初始化后处理 - 将字符串选择器转为 FieldSelector"""
        # 转换 list_fields
        if isinstance(self.list_fields, dict):
            for key, value in self.list_fields.items():
                if isinstance(value, str):
                    self.list_fields[key] = FieldSelector(selector=value)
        
        # 转换 detail_fields
        if isinstance(self.detail_fields, dict):
            for key, value in self.detail_fields.items():
                if isinstance(value, str):
                    self.detail_fields[key] = FieldSelector(selector=value)


class CompanyCareerScraper(BaseScraper):
    """
    通用公司招聘官网爬虫
    
    支持通过配置文件适配不同公司的招聘页面结构
    """
    
    SOURCE_NAME = "company_career"

    def _resolve_list_entry_urls(self, current_url: str) -> List[tuple[str, List[str]]]:
        """智能把“入口页”解析成更可能的“职位列表页”。

        例：careers.aliyun.com/campus/home -> /campus/position-list

        Returns:
            List[(url, default_tags)]，按优先级排序。
        """
        try:
            u = urlparse(current_url)
            host = (u.netloc or "").lower()
            path = u.path or ""

            candidates: List[tuple[str, List[str]]] = []

            # 阿里系招聘站点：通用模式 - campus/home 是入口，position-list 才是职位列表
            if "alibaba" in host or "aliyun" in host or "ele.me" in host or "amap.com" in host or \
               "alihealth" in host or "dingtalk" in host or "fliggy" in host or "freshippo" in host or \
               "cainiao" in host or "alisports" in host:
                
                base = f"{u.scheme or 'https'}://{u.netloc}"
                
                # 模式1：/campus/home -> /campus/position-list
                if "/campus" in path and ("home" in path or path.endswith("/campus")):
                    candidates.append((f"{base}/campus/position-list?campusType=freshman&lang=zh", ["校招"]))
                    candidates.append((f"{base}/campus/position-list?campusType=social&lang=zh", ["社招"]))
                    candidates.append((f"{base}/campus/position-list?campusType=internship&lang=zh", ["实习"]))
                
                # 模式2：直接是首页 -> 尝试常见路径
                elif path in ("", "/", "/home", "/#/home"):
                    # 尝试常见的职位列表路径
                    candidates.append((f"{base}/position-list?lang=zh", ["全部"]))
                    candidates.append((f"{base}/social?lang=zh", ["社招"]))
                    candidates.append((f"{base}/campus?lang=zh", ["校招"]))
                    candidates.append((f"{base}/jobs?lang=zh", ["全部"]))

            # 去重保持顺序
            seen: set[str] = set()
            deduped: List[tuple[str, List[str]]] = []
            for url, tags in candidates:
                if url in seen:
                    continue
                seen.add(url)
                deduped.append((url, tags))

            return deduped

        except Exception:
            return []
    
    def __init__(
        self, 
        config: CompanyConfig,
        proxy_url: Optional[str] = None,
        headless: bool = True
    ):
        super().__init__(proxy_url)
        self.config = config
        self.headless = headless
        self.browser: Optional[Browser] = None
        self.context: Optional[BrowserContext] = None
        
        # 设置源信息
        self.SOURCE_NAME = "官网"  # 所有官网来源统一标记为"官网"
        self.SOURCE_URL = config.career_url
        self.RATE_LIMIT = config.rate_limit
    
    async def _init_browser(self):
        """初始化浏览器"""
        if self.browser is not None:
            return
        
        playwright = await async_playwright().start()
        
        launch_options = {
            "headless": self.headless,
            "args": [
                "--disable-blink-features=AutomationControlled",
                "--disable-dev-shm-usage",
                "--no-sandbox",
                "--disable-setuid-sandbox",
            ]
        }
        
        # 尝试使用系统 Chrome
        import os
        chrome_paths = [
            "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
            "/Applications/Chromium.app/Contents/MacOS/Chromium",
            "/usr/bin/google-chrome",
            "/usr/bin/chromium-browser",
        ]
        
        for chrome_path in chrome_paths:
            if os.path.exists(chrome_path):
                launch_options["executable_path"] = chrome_path
                break
        
        self.browser = await playwright.chromium.launch(**launch_options)
        
        # 创建上下文
        context_options = {
            "viewport": {"width": 1920, "height": 1080},
            "user_agent": (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/120.0.0.0 Safari/537.36"
            ),
        }
        
        if self.config.headers:
            context_options["extra_http_headers"] = self.config.headers
        
        self.context = await self.browser.new_context(**context_options)
        
        # 设置 cookies
        if self.config.cookies:
            cookies = []
            domain = urlparse(self.config.career_url).netloc
            for name, value in self.config.cookies.items():
                cookies.append({
                    "name": name,
                    "value": value,
                    "domain": domain,
                    "path": "/"
                })
            await self.context.add_cookies(cookies)
        
        logger.info(f"Browser initialized for {self.config.company_name}")
    
    async def _get_page(self) -> Page:
        """获取新页面"""
        await self._init_browser()
        page = await self.context.new_page()
        
        # 如果使用 stealth 模式，注入反检测脚本
        if self.config.use_stealth:
            await page.add_init_script("""
                // 隐藏 webdriver 特征
                Object.defineProperty(navigator, 'webdriver', {
                    get: () => undefined
                });
                
                // 隐藏 Chrome 自动化特征
                window.chrome = {
                    runtime: {}
                };
                
                // 修改 permissions
                const originalQuery = window.navigator.permissions.query;
                window.navigator.permissions.query = (parameters) => (
                    parameters.name === 'notifications' ?
                    Promise.resolve({ state: Notification.permission }) :
                    originalQuery(parameters)
                );
            """)
        
        return page
    
    async def close(self):
        """关闭浏览器"""
        if self.context:
            await self.context.close()
            self.context = None
        if self.browser:
            await self.browser.close()
            self.browser = None
    
    def _extract_field(
        self, 
        element: Any, 
        selector_config: FieldSelector,
        soup: Optional[BeautifulSoup] = None
    ) -> Optional[str]:
        """
        从元素中提取字段值
        
        Args:
            element: BeautifulSoup 元素或字典 (API JSON)
            selector_config: 字段选择器配置
            soup: 完整的 BeautifulSoup 对象 (用于 XPATH)
        
        Returns:
            提取的值或 None
        """
        try:
            value = None
            
            if selector_config.type == SelectorType.CSS:
                if selector_config.multiple:
                    elements = element.select(selector_config.selector)
                    values = []
                    for el in elements:
                        if selector_config.attribute:
                            v = el.get(selector_config.attribute)
                        else:
                            v = el.get_text(strip=True)
                        if v:
                            values.append(v)
                    value = selector_config.join_separator.join(values) if values else None
                else:
                    found = element.select_one(selector_config.selector)
                    if found:
                        if selector_config.attribute:
                            value = found.get(selector_config.attribute)
                        else:
                            value = found.get_text(strip=True)
            
            elif selector_config.type == SelectorType.REGEX:
                text = element.get_text() if hasattr(element, 'get_text') else str(element)
                match = re.search(selector_config.selector, text)
                if match:
                    value = match.group(1) if match.groups() else match.group(0)
            
            elif selector_config.type == SelectorType.JSON_PATH:
                # 简单的 JSON path 实现
                value = self._get_json_path(element, selector_config.selector)
            
            # 后处理正则
            if value and selector_config.regex:
                match = re.search(selector_config.regex, value)
                if match:
                    value = match.group(1) if match.groups() else match.group(0)
            
            # 转换函数
            if value and selector_config.transform:
                if selector_config.transform == "strip":
                    value = value.strip()
                elif selector_config.transform == "lower":
                    value = value.lower()
                elif selector_config.transform == "upper":
                    value = value.upper()
            
            return value if value else selector_config.default
            
        except Exception as e:
            logger.debug(f"Failed to extract field: {e}")
            return selector_config.default
    
    def _get_json_path(self, data: dict, path: str) -> Optional[Any]:
        """简单的 JSON path 实现"""
        try:
            keys = path.split(".")
            result = data
            for key in keys:
                if isinstance(result, dict):
                    result = result.get(key)
                elif isinstance(result, list) and key.isdigit():
                    result = result[int(key)]
                else:
                    return None
            return result
        except:
            return None
    
    async def fetch_job_list(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """
        获取职位列表
        """
        jobs = []
        
        try:
            if self.config.page_type == PageType.API_JSON:
                jobs = await self._fetch_from_api(keyword, city, page)
            else:
                jobs = await self._fetch_from_html(keyword, city, page)
            
            logger.info(
                f"[{self.config.company_name}] Fetched {len(jobs)} jobs "
                f"(keyword={keyword}, city={city}, page={page})"
            )
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch job list: {e}")
        
        return jobs
    
    async def _fetch_from_api(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """从 API 获取数据"""
        jobs = []
        
        if not self.config.api:
            logger.warning(f"[{self.config.company_name}] No API config")
            return jobs
        
        api_config = self.config.api
        url = api_config.get("url", "")
        method = api_config.get("method", "GET").upper()
        
        # 构建请求参数
        params = dict(api_config.get("params", {}))
        
        # 添加搜索参数
        if self.config.search:
            if keyword and self.config.search.get("keyword_param"):
                params[self.config.search["keyword_param"]] = keyword
            if city and self.config.search.get("city_param"):
                params[self.config.search["city_param"]] = city
        
        # 添加分页参数
        if self.config.pagination:
            page_param = self.config.pagination.get("param_name", "page")
            params[page_param] = page
        
        # 使用 Playwright 获取 API 数据
        browser_page = await self._get_page()
        
        try:
            if method == "GET":
                full_url = f"{url}?{urlencode(params)}" if params else url
                await browser_page.goto(full_url, timeout=self.config.timeout)
            else:
                # POST 请求通过 evaluate 实现
                response = await browser_page.evaluate(f"""
                    async () => {{
                        const response = await fetch("{url}", {{
                            method: "POST",
                            headers: {json.dumps(api_config.get("headers", {}))},
                            body: JSON.stringify({json.dumps(params)})
                        }});
                        return await response.json();
                    }}
                """)
                return self._parse_api_response(response)
            
            # 等待页面加载
            await asyncio.sleep(1)
            
            # 获取 JSON 响应
            content = await browser_page.content()
            
            # 尝试解析 JSON
            try:
                # 页面可能包含 <pre> 标签
                soup = BeautifulSoup(content, 'html.parser')
                pre = soup.find('pre')
                json_text = pre.get_text() if pre else content
                data = json.loads(json_text)
                jobs = self._parse_api_response(data)
            except json.JSONDecodeError:
                logger.warning(f"[{self.config.company_name}] Failed to parse API response as JSON")
            
        finally:
            await browser_page.close()
        
        return jobs
    
    def _parse_api_response(self, data: dict) -> List[JobItem]:
        """解析 API 响应"""
        jobs = []
        
        if not self.config.api:
            return jobs
        
        # 获取数据列表
        data_path = self.config.api.get("data_path", "")
        items = self._get_json_path(data, data_path) if data_path else data
        
        if not isinstance(items, list):
            items = [items] if items else []
        
        field_mapping = self.config.api.get("field_mapping", {})
        
        for item in items:
            try:
                job = JobItem(
                    title=self._get_json_path(item, field_mapping.get("title", "title")) or "Unknown",
                    company=self.config.company_name,
                    url=self._get_json_path(item, field_mapping.get("url", "url")) or "",
                    source=self.SOURCE_NAME,
                    city=self._get_json_path(item, field_mapping.get("city", "city")),
                    salary_raw=self._get_json_path(item, field_mapping.get("salary", "salary")),
                    description=self._get_json_path(item, field_mapping.get("description", "description")),
                    experience_required=self._get_json_path(item, field_mapping.get("experience", "experience")),
                    education_required=self._get_json_path(item, field_mapping.get("education", "education")),
                    company_industry=self.config.company_industry,
                    company_size=self.config.company_size,
                )
                
                # 解析薪资
                if job.salary_raw:
                    job.salary_min, job.salary_max, job.salary_months = self.parse_salary(job.salary_raw)
                
                jobs.append(job)
                
            except Exception as e:
                logger.debug(f"Failed to parse job item: {e}")
        
        return jobs
    
    async def _fetch_from_html(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """从 HTML 页面获取数据"""
        jobs = []
        browser_page = await self._get_page()
        
        try:
            # 构建 URL
            url = self.config.career_url
            
            # 添加搜索参数
            if self.config.search and (keyword or city):
                search_url = self.config.search.get("url", url)
                params = {}
                
                if keyword and self.config.search.get("keyword_param"):
                    params[self.config.search["keyword_param"]] = keyword
                if city and self.config.search.get("city_param"):
                    params[self.config.search["city_param"]] = city
                
                url = f"{search_url}?{urlencode(params)}" if params else search_url
            
            # 添加分页参数
            if self.config.pagination and page > 1:
                pag_type = self.config.pagination.get("type", "query_param")
                
                if pag_type == "query_param":
                    param_name = self.config.pagination.get("param_name", "page")
                    separator = "&" if "?" in url else "?"
                    url = f"{url}{separator}{param_name}={page}"
                elif pag_type == "path":
                    url = f"{url}/{page}"
            
            logger.debug(f"[{self.config.company_name}] Fetching: {url}")
            
            # 访问页面 - 对于SPA应用，等待网络空闲
            if self.config.page_type == PageType.SPA:
                await browser_page.goto(url, timeout=self.config.timeout, wait_until="networkidle")
            else:
                await browser_page.goto(url, timeout=self.config.timeout)
            
            # 等待指定元素
            if self.config.wait_for:
                try:
                    await browser_page.wait_for_selector(
                        self.config.wait_for,
                        timeout=self.config.timeout
                    )
                except:
                    logger.warning(f"[{self.config.company_name}] Wait for element timeout")
            
            # 额外等待时间
            if self.config.wait_time:
                await asyncio.sleep(self.config.wait_time / 1000)
            
            # 执行自定义 JS（如果有）
            if self.config.custom_js:
                try:
                    logger.debug(f"[{self.config.company_name}] Executing custom JS")
                    
                    # 监听浏览器控制台输出
                    def handle_console(msg):
                        logger.info(f"[Browser Console] {msg.text}")
                    
                    browser_page.on('console', handle_console)
                    
                    # Playwright Python 的 page.evaluate 不支持 timeout 参数（会抛 unexpected keyword argument）
                    # 用 asyncio.wait_for 做超时控制
                    await asyncio.wait_for(
                        browser_page.evaluate(self.config.custom_js),
                        timeout=self.config.custom_js_timeout / 1000
                    )
                    # 给页面一点时间把 JS 触发的 DOM 变化渲染出来
                    await asyncio.sleep(1)
                except Exception as e:
                    logger.warning(f"[{self.config.company_name}] Error executing custom JS: {e}")
            
            # 滚动到底部 (无限滚动)
            if self.config.scroll_to_bottom or self.config.page_type == PageType.INFINITE_SCROLL:
                await self._scroll_to_bottom(browser_page)
            
            # 对于SPA应用，再等待一下确保内容渲染完成
            if self.config.page_type == PageType.SPA:
                await asyncio.sleep(2)
            
            # 获取页面内容
            content = await browser_page.content()
            soup = BeautifulSoup(content, 'html.parser')

            # 智能入口解析：部分站点的 career_url 是“入口/首页”，真正职位列表在子链接（如 careers.aliyun.com/campus/home -> /campus/position-list）
            resolved = self._resolve_list_entry_urls(url)
            default_tags: List[str] = []

            # 对于入口页：尝试按优先级跳转到更像“职位列表页”的 URL
            if resolved:
                for candidate_url, candidate_tags in resolved:
                    if candidate_url == url:
                        continue

                    try:
                        logger.info(f"[{self.config.company_name}] Resolved entry -> list page: {candidate_url}")
                        await browser_page.goto(candidate_url, timeout=self.config.timeout, wait_until="networkidle")

                        if self.config.wait_time:
                            await asyncio.sleep(self.config.wait_time / 1000)
                        if self.config.scroll_to_bottom or self.config.page_type == PageType.INFINITE_SCROLL:
                            await self._scroll_to_bottom(browser_page)
                        if self.config.page_type == PageType.SPA:
                            await asyncio.sleep(2)

                        content = await browser_page.content()
                        soup = BeautifulSoup(content, 'html.parser')

                        # 简单验证：如果能解析出一定数量的条目，就认为命中
                        tmp_jobs = self._parse_job_list(soup)
                        if tmp_jobs:
                            jobs = tmp_jobs
                            default_tags = candidate_tags
                            break

                    except Exception as e:
                        logger.debug(f"[{self.config.company_name}] Candidate list url failed: {candidate_url} ({e})")

                # 如果 candidates 都失败，则继续使用原页面 soup 解析

            # 解析职位列表
            jobs = self._parse_job_list(soup)

            # 给职位打默认标签（如 校招/社招/实习）
            if resolved:
                _, default_tags = resolved[0]
                if default_tags:
                    for j in jobs:
                        for t in default_tags:
                            if t and t not in j.tags:
                                j.tags.append(t)
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch HTML: {e}")
        finally:
            await browser_page.close()
        
        return jobs
    
    async def _scroll_to_bottom(self, page: Page, max_scrolls: int = 10):
        """滚动到底部加载所有内容"""
        previous_height = 0
        scroll_count = 0
        
        while scroll_count < max_scrolls:
            current_height = await page.evaluate("document.body.scrollHeight")
            
            if current_height == previous_height:
                break
            
            await page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
            await asyncio.sleep(self.config.scroll_delay / 1000)
            
            previous_height = current_height
            scroll_count += 1
        
        logger.debug(f"Scrolled {scroll_count} times")
    
    def _parse_job_list(self, soup: BeautifulSoup) -> List[JobItem]:
        """解析职位列表"""
        jobs = []
        
        # 获取列表容器
        container = soup
        if self.config.list_container:
            container = soup.select_one(self.config.list_container)
            if not container:
                logger.warning(f"[{self.config.company_name}] List container not found")
                return jobs
        
        # 获取职位项
        if not self.config.job_item_selector:
            logger.warning(f"[{self.config.company_name}] No job item selector configured")
            return jobs
        
        # 尝试多个选择器（用逗号分隔）
        selectors = [s.strip() for s in self.config.job_item_selector.split(',')]
        items = []
        
        for selector in selectors:
            found_items = container.select(selector)
            if found_items:
                items = found_items
                logger.debug(f"[{self.config.company_name}] Selector '{selector}' found {len(found_items)} items")
                break
        
        if not items:
            logger.warning(
                f"[{self.config.company_name}] No job items found with selectors: {self.config.job_item_selector}"
            )
            # 🔍 调试：打印页面上所有div的class，帮助找到正确的选择器
            try:
                all_divs = container.find_all('div', class_=True, limit=50)
                logger.info(f"[{self.config.company_name}] 页面上前50个div的class:")
                for i, div in enumerate(all_divs[:20], 1):
                    classes = ' '.join(div.get('class', []))
                    text_preview = div.get_text(strip=True)[:50]
                    logger.info(f"  [{i}] class='{classes}' | text='{text_preview}'")
            except Exception as e:
                logger.debug(f"Failed to print div classes: {e}")
            
            # 保存HTML用于调试
            try:
                debug_file = f"debug_{self.config.company_id}_no_items.html"
                with open(debug_file, 'w', encoding='utf-8') as f:
                    f.write(str(soup))
                logger.info(f"[{self.config.company_name}] HTML saved to {debug_file} for debugging")
            except:
                pass
            return jobs
        
        logger.debug(f"[{self.config.company_name}] Found {len(items)} job items")
        
        for idx, item in enumerate(items, 1):
            try:
                job = self._parse_job_item(item)
                if not job or not job.title:
                    continue

                # 🔍 实时打印抓到的职位（方便调试）
                logger.info(f"[{self.config.company_name}] 抓到职位 #{idx}: {job.title} | URL: {job.url or '无'} | City: {job.city or '未知'}")

                # 注意：这里不要强制要求 job.url。
                # 很多站点列表项没有真实 <a href>，但仍然是有效职位（需要站点定制/点击才能拿到详情链接）。

                jobs.append(job)
            except Exception as e:
                logger.debug(f"Failed to parse job item: {e}")
        
        return jobs
    
    def _parse_job_item(self, item: BeautifulSoup) -> Optional[JobItem]:
        """解析单个职位项"""
        fields = {}
        
        for field_name, selector_config in self.config.list_fields.items():
            if isinstance(selector_config, str):
                selector_config = FieldSelector(selector=selector_config)
            
            value = self._extract_field(item, selector_config)
            if value:
                fields[field_name] = value
        
        # 必须有标题
        if not fields.get("title"):
            # 尝试从item中直接提取文本作为标题
            text = item.get_text(strip=True)
            if text and len(text) < 200:  # 合理的标题长度
                fields["title"] = text
            else:
                return None
        
        title = fields.get("title", "").strip()
        
        # 🔍 过滤导航元素：这些不是真正的职位
        invalid_titles = [
            "首页", "意向单", "社会招聘", "校园招聘", "实习生招聘", "返回", "登录", "注册",
            "A Star 人才计划", "管培生人才计划", "A Star", "管培生", "人才计划",
            "全部职位", "热门职位", "推荐职位", "最新职位", "查看更多", "更多",
            "了解我们", "个人中心", "我的申请", "我的收藏", "账号设置", "退出登录",
            "Home", "Login", "Register", "Back", "All Jobs", "Hot Jobs", "My Profile"
        ]
        
        # 完全匹配或包含关键词
        if title in invalid_titles:
            logger.debug(f"[{self.config.company_name}] 过滤导航元素: {title}")
            return None
        
        # 标题太短（少于3个字符）很可能是导航
        if len(title) < 3:
            logger.debug(f"[{self.config.company_name}] 过滤标题太短: {title}")
            return None
        
        # 处理 URL
        url = fields.get("url", "")

        def _is_valid_url(u: str) -> bool:
            if not u:
                return False
            u = u.strip()
            if not u:
                return False
            if u in ("#", "/#"):
                return False
            if u.lower().startswith("javascript:"):
                return False
            return True

        if not _is_valid_url(url):
            url = ""

        if not url:
            # 1) 优先找 a[href]
            link = item.find('a', href=True)
            if link:
                href = link.get('href')
                if isinstance(href, str) and _is_valid_url(href):
                    url = href

        if not url:
            # 2) 常见 SPA 会把跳转链接放在 data-* 属性里
            for attr in ("data-href", "data-url", "data-link", "data-target"):
                v = item.get(attr)
                if isinstance(v, str) and _is_valid_url(v):
                    url = v
                    break

        if url and not url.startswith("http"):
            url = urljoin(self.config.career_url, url)
        
        job = JobItem(
            title=title,
            company=self.config.company_name,
            url=url,
            source=self.SOURCE_NAME,
            city=fields.get("city"),
            salary_raw=fields.get("salary"),
            description=fields.get("description"),
            experience_required=fields.get("experience"),
            education_required=fields.get("education"),
            job_type=fields.get("job_type", "full-time"),
            company_industry=self.config.company_industry,
            company_size=self.config.company_size,
            company_stage=self.config.company_stage,
        )
        
        # 解析薪资
        if job.salary_raw:
            job.salary_min, job.salary_max, job.salary_months = self.parse_salary(job.salary_raw)
        
        # 提取技能
        if job.description:
            job.skills = self.extract_skills(job.description)
        
        return job
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """获取职位详情"""
        if not self.config.detail_enabled:
            return None
        
        browser_page = await self._get_page()
        
        try:
            await browser_page.goto(job_url, timeout=self.config.timeout)
            
            # 等待页面加载
            if self.config.wait_for:
                try:
                    await browser_page.wait_for_selector(
                        self.config.wait_for,
                        timeout=self.config.timeout
                    )
                except:
                    pass
            
            await asyncio.sleep(self.config.wait_time / 1000 if self.config.wait_time else 1)
            
            content = await browser_page.content()
            soup = BeautifulSoup(content, 'html.parser')
            
            # 提取详情字段
            fields = {}
            for field_name, selector_config in self.config.detail_fields.items():
                if isinstance(selector_config, str):
                    selector_config = FieldSelector(selector=selector_config)
                
                value = self._extract_field(soup, selector_config)
                if value:
                    fields[field_name] = value
            
            job = JobItem(
                title=fields.get("title", ""),
                company=self.config.company_name,
                url=job_url,
                source=self.SOURCE_NAME,
                city=fields.get("city"),
                salary_raw=fields.get("salary"),
                description=fields.get("description"),
                job_requirements=fields.get("requirements"),
                job_responsibilities=fields.get("responsibilities"),
                company_intro=fields.get("company_intro"),
                company_address=fields.get("address"),
                experience_required=fields.get("experience"),
                education_required=fields.get("education"),
                benefits=fields.get("benefits"),
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
            )
            
            # 解析薪资
            if job.salary_raw:
                job.salary_min, job.salary_max, job.salary_months = self.parse_salary(job.salary_raw)
            
            # 提取技能
            full_text = " ".join([
                job.description or "",
                job.job_requirements or "",
                job.job_responsibilities or ""
            ])
            if full_text:
                job.skills = self.extract_skills(full_text)
            
            return job
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch detail: {e}")
            return None
        finally:
            await browser_page.close()
    
    def _get_db_connection(self):
        """获取直接的数据库连接（用于保存数据，避免 SQLAlchemy session 超时）"""
        try:
            import pymysql
            from app.config import get_settings
            
            settings = get_settings()
            db_url = settings.DATABASE_URL
            
            # 解析数据库 URL
            # 格式: mysql+pymysql://user:pass@host:port/dbname
            import re
            match = re.match(r'mysql\+pymysql://([^:]+):([^@]+)@([^:]+):(\d+)/(.+)', db_url)
            if not match:
                logger.error(f"Invalid DB URL format: {db_url}")
                return None
            
            user, password, host, port, database = match.groups()
            
            # URL decode password
            from urllib.parse import unquote
            password = unquote(password)
            
            conn = pymysql.connect(
                host=host,
                port=int(port),
                user=user,
                password=password,
                database=database,
                charset='utf8mb4',
                cursorclass=pymysql.cursors.DictCursor
            )
            return conn
        except Exception as e:
            logger.error(f"Failed to connect to database: {e}")
            return None
    
    async def save_jobs_to_db(self, jobs: List[JobItem]) -> int:
        """
        保存职位到数据库，使用直接的 pymysql 连接（避免 SQLAlchemy session 超时问题）
        
        Args:
            jobs: 职位列表
        
        Returns:
            成功保存的数量
        """
        if not jobs:
            return 0
        
        saved_count = 0
        conn = self._get_db_connection()
        
        if not conn:
            logger.error("Failed to get database connection")
            return 0
        
        try:
            with conn.cursor() as cursor:
                for job in jobs:
                    try:
                        # 检查是否已存在（通过 source + source_id）
                        cursor.execute(
                            "SELECT id FROM jobs WHERE source = %s AND source_id = %s",
                            (job.source, job.source_id)
                        )
                        existing = cursor.fetchone()
                        
                        if existing:
                            logger.debug(f"Job already exists: {job.source_id}")
                            continue
                        
                        # 插入新职位
                        sql = """
                            INSERT INTO jobs (
                                title, company, city, district, salary_min, salary_max,
                                salary_raw, salary_currency, salary_months, experience_required,
                                education_required, job_type, is_remote, remote_type,
                                description, url, source, source_id, pub_date,
                                company_size, company_industry, company_stage,
                                tags, skills, publisher_name, publisher_title,
                                contact_email, contact_phone, contact_info,
                                company_intro, job_requirements, job_responsibilities,
                                raw_title, created_at, updated_at
                            ) VALUES (
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, NOW(), NOW()
                            )
                        """
                        
                        # 处理 tags 和 skills（转为 JSON 字符串）
                        import json
                        tags_json = json.dumps(job.tags, ensure_ascii=False) if job.tags else None
                        skills_json = json.dumps(job.skills, ensure_ascii=False) if job.skills else None
                        
                        cursor.execute(sql, (
                            job.title, job.company, job.city, job.district,
                            job.salary_min, job.salary_max, job.salary_raw,
                            job.salary_currency, job.salary_months,
                            job.experience_required, job.education_required,
                            job.job_type, job.is_remote, job.remote_type,
                            job.description, job.url, job.source, job.source_id,
                            job.pub_date, job.company_size, job.company_industry,
                            job.company_stage, tags_json, skills_json,
                            job.publisher_name, job.publisher_title,
                            job.contact_email, job.contact_phone, job.contact_info,
                            job.company_intro, job.job_requirements,
                            job.job_responsibilities, job.raw_title
                        ))
                        
                        saved_count += 1
                        
                    except Exception as e:
                        logger.error(f"Failed to save job {job.source_id}: {e}")
                        continue
                
                # 提交事务
                conn.commit()
                logger.info(f"Saved {saved_count}/{len(jobs)} jobs to database")
        
        except Exception as e:
            logger.error(f"Database error: {e}")
            conn.rollback()
        
        finally:
            conn.close()
        
        return saved_count
    
    async def fetch_all_jobs(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        max_pages: int = 10,
        fetch_details: bool = True
    ) -> List[JobItem]:
        """
        获取所有职位 (多页)
        
        Args:
            keyword: 搜索关键词
            city: 城市筛选
            max_pages: 最大页数
            fetch_details: 是否获取详情
        
        Returns:
            所有职位列表
        """
        # 聚合模式：从聚合数据源发现子招聘站点，并汇总抓取
        if self.config.aggregator_config:
            return await self._fetch_from_aggregator(
                keyword=keyword,
                city=city,
                max_pages=max_pages,
                fetch_details=fetch_details,
            )

        all_jobs = []
        
        # 使用配置的最大页数
        if self.config.pagination:
            max_pages = min(max_pages, self.config.pagination.get("max_pages", 10))
        
        start_page = 1
        if self.config.pagination:
            start_page = self.config.pagination.get("start_page", 1)
        
        try:
            for page in range(start_page, start_page + max_pages):
                jobs = await self.fetch_job_list(keyword=keyword, city=city, page=page)
                
                if not jobs:
                    logger.info(f"[{self.config.company_name}] No more jobs at page {page}")
                    break
                
                all_jobs.extend(jobs)
                
                # 随机延迟
                if self.config.random_delay:
                    delay = self.RATE_LIMIT + (asyncio.get_event_loop().time() % 1)
                else:
                    delay = self.RATE_LIMIT
                
                await asyncio.sleep(delay)
            
            # 获取详情
            if fetch_details and self.config.detail_enabled:
                for i, job in enumerate(all_jobs):
                    if job.url:
                        detail = await self.fetch_job_detail(job.url)
                        if detail:
                            # 合并详情
                            job.description = detail.description or job.description
                            job.job_requirements = detail.job_requirements
                            job.job_responsibilities = detail.job_responsibilities
                            job.company_intro = detail.company_intro
                            job.skills = detail.skills or job.skills
                        
                        # 控制速率
                        await asyncio.sleep(self.RATE_LIMIT)
                        
                        # 进度日志
                        if (i + 1) % 10 == 0:
                            logger.info(
                                f"[{self.config.company_name}] "
                                f"Fetched details: {i + 1}/{len(all_jobs)}"
                            )
        
        finally:
            await self.close()
        
        return all_jobs


# 创建一个便捷函数来爬取多个公司
    async def _fetch_from_aggregator(
        self,
        keyword: Optional[str],
        city: Optional[str],
        max_pages: int,
        fetch_details: bool,
    ) -> List[JobItem]:
        """聚合模式：从配置的 JSON 数据源发现子招聘站点并抓取。

        当前用于 Alibaba 这类集团聚合页：聚合页本身不展示职位，只提供子公司招聘站入口。
        """
        agg = self.config.aggregator_config or {}
        source_url = agg.get("source_url")
        if not source_url:
            logger.warning(f"[{self.config.company_name}] aggregator_config missing source_url")
            return []

        browser_page = await self._get_page()
        try:
            logger.debug(f"[{self.config.company_name}] Aggregator fetching: {source_url}")
            await browser_page.goto(source_url, timeout=self.config.timeout)
            await asyncio.sleep(0.5)
            content = await browser_page.content()

            # JSON 通常在 <pre> 中
            soup = BeautifulSoup(content, 'html.parser')
            pre = soup.find('pre')
            json_text = pre.get_text(strip=True) if pre else soup.get_text(strip=True)
            data = json.loads(json_text)
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch aggregator JSON: {e}")
            return []
        finally:
            await browser_page.close()

        # 提取所有链接（尽量少分支：递归遍历 JSON 找 link/enLink）
        def iter_links(obj):
            if isinstance(obj, dict):
                for k, v in obj.items():
                    if k in ("link", "enLink") and isinstance(v, str) and v.startswith("http"):
                        yield v
                    else:
                        yield from iter_links(v)
            elif isinstance(obj, list):
                for it in obj:
                    yield from iter_links(it)

        raw_links = list(dict.fromkeys(iter_links(data)))

        # 1) 先按 host 去重，避免同一站点不同参数/路径导致探测过久
        def normalize_host(u: str) -> str:
            try:
                return urlparse(u).netloc.lower().lstrip('www.')
            except Exception:
                return ""

        links_by_host: Dict[str, str] = {}
        for u in raw_links:
            h = normalize_host(u)
            if not h:
                continue
            # 简单优先级：优先 https，优先不带 hash
            prev = links_by_host.get(h)
            if not prev:
                links_by_host[h] = u
            else:
                score = (u.startswith('https'), '#' not in u)
                prev_score = (prev.startswith('https'), '#' not in prev)
                if score > prev_score:
                    links_by_host[h] = u

        links = list(links_by_host.values())

        # 2) 限制最多探测多少个子站，避免 55 个全跑完
        max_subsites = agg.get("max_subsites", 12)
        try:
            max_subsites = int(max_subsites)
        except Exception:
            max_subsites = 12
        max_subsites = max(1, min(max_subsites, 55))
        links = links[:max_subsites]

        logger.info(
            f"[{self.config.company_name}] Aggregator found {len(raw_links)} links, "
            f"{len(links_by_host)} unique hosts, probing {len(links)} sites"
        )

        all_jobs: List[JobItem] = []

        # 探测并抓取子链接；抓到职位后，立即抽样详情验证
        sub_timeout_ms = agg.get("sub_timeout", 15000)
        try:
            sub_timeout_ms = int(sub_timeout_ms)
        except Exception:
            sub_timeout_ms = 15000

        sample_details = agg.get("sample_details", 1)
        try:
            sample_details = int(sample_details)
        except Exception:
            sample_details = 1
        sample_details = max(0, min(sample_details, 3))

        for link in links:
            host = normalize_host(link)
            sub_company_name = host or link

            # 为子站创建“探测配置”：短超时、不抓详情（详情单独抽样）
            cfg = CompanyConfig(
                company_id=f"agg_probe_{host or 'unknown'}",
                company_name=sub_company_name.split('.')[0].capitalize() if host else sub_company_name,
                career_url=link,
                page_type=PageType.SPA,
                # ✅ 继承父配置的选择器，如果没有则使用通用选择器
                job_item_selector=self.config.job_item_selector or "li[class*='item'], div[class*='job-card'], div[class*='position-item']",
                list_fields=self.config.list_fields or {
                    "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4"),
                    "url": FieldSelector(selector="a", attribute="href"),
                    "city": FieldSelector(selector="[class*='city'], [class*='location']"),
                },
                detail_fields=self.config.detail_fields,
                wait_for=self.config.wait_for or "li[class*='item'], div[class*='job']",
                wait_time=self.config.wait_time or 3000,
                scroll_to_bottom=True,
                timeout=sub_timeout_ms,
                random_delay=False,
                rate_limit=0.5,
                custom_js=self.config.custom_js,  # ✅ 继承父配置的自定义JS
                custom_js_timeout=self.config.custom_js_timeout,
            )

            logger.info(f"[{self.config.company_name}] Aggregator probing: {cfg.company_name} ({link})")
            sub_scraper = CompanyCareerScraper(config=cfg, proxy_url=self.proxy_url, headless=self.headless)
            try:
                jobs = await sub_scraper.fetch_all_jobs(
                    keyword=keyword, city=city, max_pages=1, fetch_details=False
                )

                if not jobs:
                    logger.warning(f"  -> ⚠️ [{cfg.company_name}] Found 0 jobs.")
                    continue

                logger.success(f"  -> ✅ [{cfg.company_name}] Found {len(jobs)} jobs.")
                all_jobs.extend(jobs)

                # 3) 立即抽样详情验证
                if sample_details > 0:
                    sample = [j for j in jobs if j.url][:sample_details]
                    ok = 0
                    for j in sample:
                        detail = await sub_scraper.fetch_job_detail(j.url)
                        if detail and (detail.description or detail.job_requirements or detail.job_responsibilities):
                            ok += 1
                            preview = (detail.description or detail.job_requirements or detail.job_responsibilities or "")
                            preview = preview.replace('\n', ' ').strip()
                            logger.info(f"    [detail_ok] {cfg.company_name} {j.title} -> {preview[:200]}")
                        else:
                            logger.warning(f"    [detail_fail] {cfg.company_name} {j.title} -> no detail")

                    logger.info(f"    [detail_summary] {cfg.company_name}: {ok}/{len(sample)}")

            except Exception as e:
                logger.error(f"  -> ❌ [{cfg.company_name}] Failed: {e}")
            finally:
                await sub_scraper.close()

        return all_jobs


# 创建一个便捷函数来爬取多个公司
async def scrape_multiple_companies(
    configs: List[CompanyConfig],
    keyword: Optional[str] = None,
    city: Optional[str] = None,
    max_pages: int = 5,
    fetch_details: bool = False
) -> Dict[str, List[JobItem]]:
    """
    批量爬取多个公司的职位
    
    Args:
        configs: 公司配置列表
        keyword: 搜索关键词
        city: 城市筛选
        max_pages: 每个公司最大页数
        fetch_details: 是否获取详情
    
    Returns:
        {company_id: [jobs]}
    """
    results = {}
    
    for config in configs:
        try:
            scraper = CompanyCareerScraper(config=config)
            jobs = await scraper.fetch_all_jobs(
                keyword=keyword,
                city=city,
                max_pages=max_pages,
                fetch_details=fetch_details
            )
            results[config.company_id] = jobs
            logger.info(f"[{config.company_name}] Total: {len(jobs)} jobs")
        except Exception as e:
            logger.error(f"[{config.company_name}] Failed: {e}")
            results[config.company_id] = []
    
    return results






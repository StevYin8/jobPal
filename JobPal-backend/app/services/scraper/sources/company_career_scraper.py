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
               "cainiao" in host or "alisports" in host or "taotian" in host or \
               "lingxigames" in host or "hujing-dme" in host:
                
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

        # 聚合模式子链接爬取结果（供外部测试工具读取）
        # 每项: {"name": str, "link": str, "status": "success"|"zero"|"failed"|"skipped", "job_count": int, "error": str|None}
        self.aggregator_results: List[Dict[str, Any]] = []
    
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
            
            # 捕获API响应，用于SPA URL解析（在goto之前设置，才能捕获页面加载时的请求）
            self._captured_api_responses = []
            if self.config.page_type == PageType.SPA:
                async def _on_api_response(response):
                    try:
                        ct = response.headers.get('content-type', '')
                        if 'json' in ct and response.status == 200:
                            resp_url = response.url
                            if not any(resp_url.endswith(ext) for ext in ('.js', '.css', '.map')):
                                body = await response.json()
                                if isinstance(body, (dict, list)):
                                    self._captured_api_responses.append({'url': resp_url, 'data': body})
                    except:
                        pass
                browser_page.on('response', _on_api_response)
            
            # 访问页面 - 对于SPA应用，先尝试 networkidle，超时则降级为 domcontentloaded
            if self.config.page_type == PageType.SPA:
                # 当 wait_for 为 None 时（如聚合器探测），API 拦截是主要数据源，
                # networkidle 只是尽力而为，用更短的超时避免浪费时间
                ni_timeout = min(self.config.timeout, 8000) if not self.config.wait_for else self.config.timeout
                try:
                    await browser_page.goto(url, timeout=ni_timeout, wait_until="networkidle")
                except Exception as _ni_err:
                    logger.warning(
                        f"[{self.config.company_name}] networkidle timeout, "
                        f"falling back to domcontentloaded: {_ni_err}"
                    )
                    try:
                        await browser_page.goto(url, timeout=self.config.timeout, wait_until="domcontentloaded")
                    except Exception:
                        # 页面可能已经部分加载，继续尝试解析
                        logger.warning(f"[{self.config.company_name}] domcontentloaded also timed out, attempting to parse anyway")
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
                    logger.debug(f"[{self.config.company_name}] Wait for element timeout (API fallback will be used)")
            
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
                        try:
                            await browser_page.goto(candidate_url, timeout=self.config.timeout, wait_until="networkidle")
                        except Exception:
                            logger.warning(f"[{self.config.company_name}] networkidle timeout on resolved URL, retrying with domcontentloaded")
                            await browser_page.goto(candidate_url, timeout=self.config.timeout, wait_until="domcontentloaded")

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
                        if not tmp_jobs and self.config.page_type == PageType.SPA:
                            # CSS选择器匹配失败，尝试从API响应中提取
                            tmp_jobs = self._jobs_from_api_responses()
                        if tmp_jobs:
                            jobs = tmp_jobs
                            default_tags = candidate_tags
                            break

                    except Exception as e:
                        logger.debug(f"[{self.config.company_name}] Candidate list url failed: {candidate_url} ({e})")

                # 如果 candidates 都失败，则继续使用原页面 soup 解析

            # 解析职位列表
            if not jobs:
                jobs = self._parse_job_list(soup)
            
            # SPA 应用: CSS选择器可能无法匹配哈希类名，从截获的API响应中提取职位
            if not jobs and self.config.page_type == PageType.SPA:
                logger.debug(f"[{self.config.company_name}] CSS选择器未匹配，API响应回退")
                jobs = self._jobs_from_api_responses()

            # 🔍 如果仍然为空，尝试点击方式获取URL
            if not jobs and self.config.page_type == PageType.SPA:
                logger.info(f"[{self.config.company_name}] API回退也未找到，尝试使用点击方式获取")
                jobs = await self._fetch_jobs_by_clicking(browser_page)

            # 给职位打默认标签（如 校招/社招/实习）并推断经验要求
            if resolved:
                _, default_tags = resolved[0]
                if default_tags:
                    for j in jobs:
                        for t in default_tags:
                            if t and t not in j.tags:
                                j.tags.append(t)
                        # 如果经验要求为空，从 tags 推断
                        if not j.experience_required:
                            inferred = self._infer_experience_from_context(
                                url=url, tags=j.tags,
                            )
                            if inferred:
                                j.experience_required = inferred
            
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
            logger.debug(
                f"[{self.config.company_name}] No job items found with CSS selectors, "
                f"will rely on API fallback"
            )
            # 仅在非聚合探测模式下保存 debug HTML（聚合探测时子站太多，不存）
            if not self.config.company_id.startswith("agg_probe_"):
                try:
                    debug_file = f"debug_{self.config.company_id}_no_items.html"
                    with open(debug_file, 'w', encoding='utf-8') as f:
                        f.write(str(soup))
                    logger.debug(f"[{self.config.company_name}] HTML saved to {debug_file}")
                except:
                    pass
            return jobs
        
        logger.debug(f"[{self.config.company_name}] Found {len(items)} job items")
        
        # 🔍 检测是否需要使用点击方式获取URL（SPA应用特征）
        needs_click_for_url = False
        if items:
            # 检查前3个职位项的链接
            sample_items = items[:min(3, len(items))]
            links_without_href = 0
            
            for item in sample_items:
                link = item.find('a')
                if link:
                    href = link.get('href')
                    if not href or href in ('#', '/#', 'javascript:void(0)', 'javascript:;'):
                        links_without_href += 1
            
            # 如果大部分链接都没有有效的href，判定为需要点击获取
            if links_without_href >= len(sample_items) * 0.7:
                needs_click_for_url = True
                logger.info(f"[{self.config.company_name}] 检测到SPA应用：链接缺少href属性，将使用点击方式获取URL")
        
        # 如果需要点击获取URL，标记这些职位，稍后在Playwright中处理
        if needs_click_for_url:
            # 返回空列表，让调用方知道需要使用特殊处理
            return []
        
        # 调试：如果找到职位但没有URL，保存HTML用于分析
        debug_no_urls = True
        
        for idx, item in enumerate(items, 1):
            try:
                job = self._parse_job_item(item)
                if not job or not job.title:
                    continue

                # 🔍 实时打印抓到的职位（方便调试）- 显示更多信息
                url_status = "✓" if job.url else "✗"
                desc_len = len(job.description) if job.description else 0
                logger.info(
                    f"[{self.config.company_name}] 抓到职位 #{idx}: {job.title} | "
                    f"URL: {url_status} {job.url[:50] if job.url else '无'} | "
                    f"City: {job.city or '未知'} | "
                    f"Desc: {desc_len}字"
                )

                # 注意：这里不要强制要求 job.url。
                # 很多站点列表项没有真实 <a href>，但仍然是有效职位（需要站点定制/点击才能拿到详情链接）。

                jobs.append(job)
                
                # 调试：检查是否有URL
                if job.url:
                    debug_no_urls = False
                    
            except Exception as e:
                logger.debug(f"Failed to parse job item: {e}")
        
        # 如果所有职位都没有URL，保存HTML用于调试
        if jobs and debug_no_urls:
            try:
                debug_file = f"debug_{self.config.company_id}_no_urls.html"
                with open(debug_file, 'w', encoding='utf-8') as f:
                    f.write(str(soup))
                logger.warning(f"[{self.config.company_name}] All jobs missing URLs! HTML saved to {debug_file}")
                
                # 打印第一个职位项的HTML结构用于分析
                if items:
                    logger.info(f"[{self.config.company_name}] First job item HTML structure:")
                    logger.info(str(items[0])[:500])
            except:
                pass
        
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
            if u in ("#", "/#", "javascript:void(0)", "javascript:;"):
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
            for attr in ("data-href", "data-url", "data-link", "data-target", "data-job-id"):
                v = item.get(attr)
                if isinstance(v, str) and _is_valid_url(v):
                    url = v
                    break
        
        if not url:
            # 3) 尝试从父元素或子元素中查找链接
            parent = item.parent
            if parent:
                parent_link = parent.find('a', href=True)
                if parent_link:
                    href = parent_link.get('href')
                    if isinstance(href, str) and _is_valid_url(href):
                        url = href

        # 转换为绝对URL
        if url and not url.startswith("http"):
            url = urljoin(self.config.career_url, url)
        
        # 记录URL提取情况（用于调试）
        if not url:
            logger.debug(f"[{self.config.company_name}] No URL found for job: {title}")
        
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
        """Aggregator mode: discover sub-sites and scrape them.

        Strategy:
        1. Discover domains from aggregator JSON
        2. Apply url_pattern to build actual job list URLs
        3. Add fallback_urls for undiscovered sites
        4. If JSON fetch fails, use all fallback_urls
        """
        agg = self.config.aggregator_config or {}
        source_url = agg.get("source_url")
        url_pattern = agg.get("url_pattern")
        fallback_urls = agg.get("fallback_urls", [])

        def normalize_host(u: str) -> str:
            try:
                return urlparse(u).netloc.lower().lstrip('www.')
            except Exception:
                return ""

        _SKIP_DOMAIN_SUFFIXES = ('.alibaba.net',)

        # Step 1: Try discover from JSON
        discovered_pairs: List[tuple] = []
        discovery_succeeded = False

        if source_url:
            browser_page = await self._get_page()
            try:
                logger.info(f"[{self.config.company_name}] Aggregator fetching: {source_url}")
                await browser_page.goto(source_url, timeout=self.config.timeout)
                await asyncio.sleep(0.5)
                content = await browser_page.content()

                soup = BeautifulSoup(content, 'html.parser')
                pre = soup.find('pre')
                json_text = pre.get_text(strip=True) if pre else soup.get_text(strip=True)
                data = json.loads(json_text)
                discovery_succeeded = True

                def iter_links_with_names(obj, parent_title: str = ""):
                    if isinstance(obj, dict):
                        title = obj.get("title") or obj.get("name") or parent_title
                        link_val = obj.get("link") or ""
                        if isinstance(link_val, str) and link_val.startswith("http"):
                            yield (link_val, title)
                        en_link = obj.get("enLink") or ""
                        if isinstance(en_link, str) and en_link.startswith("http"):
                            yield (en_link, title)
                        for k, v in obj.items():
                            if k not in ("link", "enLink"):
                                yield from iter_links_with_names(v, title)
                    elif isinstance(obj, list):
                        for it in obj:
                            yield from iter_links_with_names(it, parent_title)

                raw_pairs = list(iter_links_with_names(data))

                links_by_host: Dict[str, tuple] = {}
                for u, name in raw_pairs:
                    h = normalize_host(u)
                    if not h or any(h.endswith(suffix) for suffix in _SKIP_DOMAIN_SUFFIXES):
                        continue
                    prev = links_by_host.get(h)
                    if not prev:
                        links_by_host[h] = (u, name)
                    else:
                        score = (u.startswith('https'), '#' not in u)
                        prev_score = (prev[0].startswith('https'), '#' not in prev[0])
                        if score > prev_score:
                            links_by_host[h] = (u, name)

                # Step 2: Apply url_pattern
                for host, (original_url, name) in links_by_host.items():
                    if url_pattern:
                        resolved_url = url_pattern.replace("{host}", host)
                    else:
                        resolved_url = original_url
                    discovered_pairs.append((resolved_url, name))

                logger.info(
                    f"[{self.config.company_name}] Discovered {len(raw_pairs)} raw links, "
                    f"{len(links_by_host)} hosts -> {len(discovered_pairs)} URLs"
                )

            except Exception as e:
                logger.warning(f"[{self.config.company_name}] JSON fetch failed: {e}. Using fallback_urls.")
            finally:
                await browser_page.close()
        else:
            logger.info(f"[{self.config.company_name}] No source_url, using fallback_urls only.")

        # Step 3: Merge fallback_urls for hosts not yet discovered
        discovered_hosts = {normalize_host(url) for url, _ in discovered_pairs}
        fallback_added = 0
        for item in fallback_urls:
            if isinstance(item, (list, tuple)) and len(item) >= 2:
                fb_url, fb_name = item[0], item[1]
            else:
                continue
            fb_host = normalize_host(fb_url)
            if fb_host and fb_host not in discovered_hosts:
                discovered_pairs.append((fb_url, fb_name))
                discovered_hosts.add(fb_host)
                fallback_added += 1

        if fallback_added > 0:
            logger.info(f"[{self.config.company_name}] Added {fallback_added} fallback URLs")

        if not discovery_succeeded and not discovered_pairs:
            # JSON failed and no fallback either
            logger.error(f"[{self.config.company_name}] No discovered or fallback URLs available")
            return []

        # Step 4: Limit and log
        max_subsites = agg.get("max_subsites", 12)
        try:
            max_subsites = int(max_subsites)
        except Exception:
            max_subsites = 12
        max_subsites = max(1, min(max_subsites, 55))
        links_with_names = discovered_pairs[:max_subsites]

        logger.info(
            f"[{self.config.company_name}] Final list: {len(links_with_names)} sites to probe "
            f"(discovered={len(discovered_pairs) - fallback_added}, fallback={fallback_added})"
        )

        # Step 5: Probe each site
        all_jobs: List[JobItem] = []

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

        parent_company = self.config.company_name

        self.aggregator_results = []

        for link, sub_name in links_with_names:
            host = normalize_host(link)

            if any(host.endswith(suffix) for suffix in _SKIP_DOMAIN_SUFFIXES):
                logger.info(f"[{self.config.company_name}] Skipping internal domain: {host}")
                self.aggregator_results.append({"name": sub_name or host, "link": link, "status": "skipped", "job_count": 0, "error": "internal domain"})
                continue

            display_name = sub_name or (host.split('.')[0].capitalize() if host else link)

            # 阿里系 SPA 站点使用 CSS Modules 哈希类名，CSS 选择器永远匹配不到
            # 职位数据通过 API JSON 加载，Playwright 拦截响应即可获取
            # 因此：不设置 wait_for（避免 30s 无用超时），只等 5s 让 API 请求完成
            cfg = CompanyConfig(
                company_id=f"agg_probe_{host or 'unknown'}",
                company_name=display_name,
                career_url=link,
                page_type=PageType.SPA,
                job_item_selector=self.config.job_item_selector or "",
                list_fields=self.config.list_fields or {
                    "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4"),
                    "url": FieldSelector(selector="a", attribute="href"),
                    "city": FieldSelector(selector="[class*='city'], [class*='location']"),
                },
                detail_fields=self.config.detail_fields,
                wait_for=None,   # 不等待 CSS 元素，阿里系用哈希类名，永远匹配不到
                wait_time=3000,  # 只等 3s 让 API 请求完成（API 响应通常在 1-2s 内返回）
                scroll_to_bottom=False,  # 不需要滚动，API 返回全量数据
                timeout=sub_timeout_ms,
                random_delay=False,
                rate_limit=0.5,
                custom_js=None,  # 不需要自定义 JS
                custom_js_timeout=5000,
            )

            logger.info(f"[{self.config.company_name}] Probing: {display_name} ({link})")
            sub_scraper = CompanyCareerScraper(config=cfg, proxy_url=self.proxy_url, headless=self.headless)
            try:
                jobs = await sub_scraper.fetch_all_jobs(
                    keyword=keyword, city=city, max_pages=1, fetch_details=False
                )

                if not jobs:
                    logger.warning(f"  -> [{display_name}] 0 jobs")
                    self.aggregator_results.append({"name": display_name, "link": link, "status": "zero", "job_count": 0, "error": None})
                    continue

                # 质量门控：如果所有职位都缺少 URL、城市和描述，认为是分类/首页摘要，丢弃
                has_url = any(j.url for j in jobs)
                has_city = any(j.city for j in jobs)
                has_desc = any(j.description for j in jobs)
                if not has_url and not has_city and not has_desc:
                    logger.warning(
                        f"  -> [{display_name}] {len(jobs)} items discarded: "
                        f"all missing URL/city/description (likely categories or homepage fragments)"
                    )
                    self.aggregator_results.append({
                        "name": display_name, "link": link, "status": "low_quality",
                        "job_count": 0, "error": "all items missing URL/city/desc"
                    })
                    continue

                logger.success(f"  -> [{display_name}] {len(jobs)} jobs")
                for j in jobs:
                    if display_name and display_name != parent_company:
                        if display_name not in j.tags:
                            j.tags.insert(0, display_name)
                    j.company = parent_company
                    if not j.experience_required:
                        inferred = self._infer_experience_from_context(
                            url=link, tags=j.tags,
                        )
                        if inferred:
                            j.experience_required = inferred
                all_jobs.extend(jobs)
                self.aggregator_results.append({"name": display_name, "link": link, "status": "success", "job_count": len(jobs), "error": None})

                if sample_details > 0:
                    sample = [j for j in jobs if j.url][:sample_details]
                    ok = 0
                    for j in sample:
                        detail = await sub_scraper.fetch_job_detail(j.url)
                        if detail and (detail.description or detail.job_requirements or detail.job_responsibilities):
                            ok += 1
                            preview = (detail.description or detail.job_requirements or detail.job_responsibilities or "")
                            preview = preview.replace('\n', ' ').strip()
                            logger.info(f"    [detail_ok] {display_name} {j.title} -> {preview[:200]}")
                        else:
                            logger.warning(f"    [detail_fail] {display_name} {j.title} -> no detail")
                    logger.info(f"    [detail_summary] {display_name}: {ok}/{len(sample)}")

            except Exception as e:
                logger.error(f"  -> [{display_name}] Failed: {e}")
                self.aggregator_results.append({"name": display_name, "link": link, "status": "failed", "job_count": 0, "error": str(e)})
            finally:
                await sub_scraper.close()

        return all_jobs

    async def _fetch_jobs_by_clicking(self, page: Page) -> List[JobItem]:
        """
        通用方法：通过点击获取职位URL（适用于SPA应用）
        
        适用场景：Vue Router、React Router等SPA应用，<a>标签没有href属性
        """
        jobs = []
        
        try:
            # 获取所有职位项
            selector = self.config.job_item_selector.split(',')[0].strip()
            items = await page.query_selector_all(selector)
            logger.info(f"[{self.config.company_name}] 找到 {len(items)} 个职位项，使用点击方式提取URL...")
            
            # 特殊处理：尝试从页面的Vue实例中提取职位数据
            job_ids_map = {}
            try:
                # 尝试从Vue实例中获取职位列表数据
                vue_data = await page.evaluate("""
                    () => {
                        // 方法1: 从Vue根实例获取
                        const app = document.querySelector('#app');
                        if (app && app.__vue__) {
                            const vueInstance = app.__vue__;
                            // 尝试找到职位列表数据
                            if (vueInstance.$data && vueInstance.$data.jobList) {
                                return vueInstance.$data.jobList;
                            }
                            if (vueInstance.jobList) {
                                return vueInstance.jobList;
                            }
                        }
                        
                        // 方法2: 从所有Vue实例中查找
                        const allElements = document.querySelectorAll('[data-v-3d4a5d52]');
                        for (let el of allElements) {
                            if (el.__vue__ && el.__vue__.jobList) {
                                return el.__vue__.jobList;
                            }
                            if (el.__vue__ && el.__vue__.$parent && el.__vue__.$parent.jobList) {
                                return el.__vue__.$parent.jobList;
                            }
                        }
                        
                        // 方法3: 从window对象中查找
                        if (window.__INITIAL_STATE__ && window.__INITIAL_STATE__.jobList) {
                            return window.__INITIAL_STATE__.jobList;
                        }
                        
                        return null;
                    }
                """)
                
                if vue_data and isinstance(vue_data, list):
                    logger.info(f"[{self.config.company_name}] 从Vue实例中提取到 {len(vue_data)} 个职位数据")
                    # 构建索引到职位ID的映射
                    for idx, job_data in enumerate(vue_data):
                        if isinstance(job_data, dict):
                            # 尝试多个可能的ID字段名
                            job_id = (job_data.get('PostId') or 
                                     job_data.get('postId') or 
                                     job_data.get('id') or 
                                     job_data.get('jobId') or
                                     job_data.get('RecruitPostId'))
                            if job_id:
                                job_ids_map[idx] = str(job_id)
                                logger.debug(f"[{self.config.company_name}] 职位 #{idx+1} ID: {job_id}")
                    
                    if job_ids_map:
                        logger.info(f"[{self.config.company_name}] 成功提取 {len(job_ids_map)} 个职位ID")
                else:
                    logger.debug(f"[{self.config.company_name}] Vue数据格式: {type(vue_data)}")
                    
            except Exception as e:
                logger.debug(f"[{self.config.company_name}] 从Vue实例提取失败: {e}")
            
            for idx, item in enumerate(items, 1):
                try:
                    # 提取基本信息
                    fields = {}
                    for field_name, selector_config in self.config.list_fields.items():
                        if isinstance(selector_config, str):
                            selector_config = FieldSelector(selector=selector_config)
                        
                        try:
                            elem = await item.query_selector(selector_config.selector)
                            if elem:
                                if selector_config.attribute:
                                    value = await elem.get_attribute(selector_config.attribute)
                                else:
                                    value = await elem.inner_text()
                                
                                if value:
                                    fields[field_name] = value.strip()
                        except:
                            pass
                    
                    title = fields.get('title')
                    if not title:
                        continue
                    
                    # 获取URL
                    job_url = None
                    
                    # 如果从Vue实例中提取到了职位ID，记录但不构造URL（URL模式未知，后续通过点击导航发现）
                    if (idx - 1) in job_ids_map:
                        job_id = job_ids_map[idx - 1]
                        logger.debug(f"[{self.config.company_name}] 职位 #{idx} Vue数据ID: {job_id}")
                    
                    # 如果没有从Vue获取到，尝试其他方法
                    if not job_url:
                        link = await item.query_selector('a')
                        if link:
                            # 检查href
                            href = await link.get_attribute('href')
                            if href and href not in ('#', '/#', 'javascript:void(0)', 'javascript:;'):
                                job_url = href
                                if not job_url.startswith('http'):
                                    job_url = urljoin(self.config.career_url, job_url)
                                logger.debug(f"[{self.config.company_name}] 职位 #{idx} 从href获取URL: {job_url}")
                    
                    # 创建JobItem
                    job = JobItem(
                        title=title,
                        company=self.config.company_name,
                        url=job_url or "",
                        source=self.SOURCE_NAME,
                        city=fields.get('city'),
                        salary_raw=fields.get('salary'),
                        description=fields.get('description'),
                        experience_required=fields.get('experience'),
                        education_required=fields.get('education'),
                        job_type=fields.get('job_type', 'full-time'),
                        company_industry=self.config.company_industry,
                        company_size=self.config.company_size,
                        company_stage=self.config.company_stage,
                    )
                    
                    # 添加类别标签
                    if fields.get('category'):
                        job.tags.append(fields['category'])
                    
                    # 提取技能
                    if job.description:
                        job.skills = self.extract_skills(job.description)
                    
                    # 解析薪资
                    if job.salary_raw:
                        job.salary_min, job.salary_max, job.salary_months = self.parse_salary(job.salary_raw)
                    
                    jobs.append(job)
                    
                    url_status = "✓" if job_url else "✗"
                    desc_len = len(job.description) if job.description else 0
                    logger.info(
                        f"[{self.config.company_name}] 职位 #{idx}: {title} | "
                        f"URL: {url_status} {job_url[:60] if job_url else '无'} | "
                        f"城市: {job.city or '未知'} | "
                        f"描述: {desc_len}字"
                    )
                    
                except Exception as e:
                    logger.warning(f"[{self.config.company_name}] 解析职位 #{idx} 失败: {e}")
                    continue
            
            # Phase 3: 通用SPA URL解析 —— 为缺少URL的职位自动获取链接
            jobs_missing_urls = [i for i, j in enumerate(jobs) if not j.url]
            if jobs_missing_urls:
                logger.info(
                    f"[{self.config.company_name}] {len(jobs_missing_urls)}个职位缺少URL，"
                    f"使用通用SPA URL解析..."
                )
                await self._resolve_urls_by_click_navigation(
                    page, selector, jobs, jobs_missing_urls
                )
            
            logger.info(f"[{self.config.company_name}] 通过点击方式成功抓取 {len(jobs)} 个职位")
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] 点击方式抓取失败: {e}")
        
        return jobs

    # =====================================================================
    # 通用SPA URL解析方法组
    # =====================================================================

    async def _resolve_urls_by_click_navigation(
        self,
        page: Page,
        selector: str,
        jobs: List[JobItem],
        missing_indices: List[int],
    ) -> None:
        """
        通用SPA URL解析：结合API数据分析 + 框架属性提取 + 点击导航获取职位URL

        策略（按效率递减）：
        1. 尝试从框架组件属性（Vue/React router-link）批量提取URL
        2. 从截获的API JSON响应中找到职位列表数据
        3. 点击第1个职位 → 发现URL模式 → 与API数据匹配 → 批量构造剩余URL
        4. 对仍缺少URL的职位，逐个点击获取
        """
        if not missing_indices:
            return

        original_url = page.url

        # ---------- Step 1: 框架组件属性提取（Vue/React router-link） ----------
        try:
            framework_urls = await page.evaluate("""(selector) => {
                const items = document.querySelectorAll(selector);
                return Array.from(items).map(item => {
                    const link = item.querySelector('a');
                    if (!link) return null;

                    // Vue 2: router-link 的 to prop
                    if (link.__vue__) {
                        const vm = link.__vue__;
                        const to = (vm.$props && vm.$props.to) || (vm.$parent && vm.$parent.$props && vm.$parent.$props.to);
                        if (to) return typeof to === 'string' ? to : (to.path || to.href || null);
                    }

                    // Vue 3
                    if (link.__vueParentComponent) {
                        const c = link.__vueParentComponent;
                        const props = c.props || c.propsOptions?.[0] || {};
                        if (props.to) return typeof props.to === 'string' ? props.to : (props.to.path || null);
                    }

                    // React
                    const rKey = Object.keys(link).find(k =>
                        k.startsWith('__reactInternalInstance') ||
                        k.startsWith('__reactFiber') ||
                        k.startsWith('__reactProps')
                    );
                    if (rKey) {
                        const fiber = link[rKey];
                        const p = fiber.memoizedProps || fiber;
                        if (p.href && p.href !== '#') return p.href;
                        if (p.to) return typeof p.to === 'string' ? p.to : (p.to.pathname || null);
                    }

                    // data-* 属性
                    for (const attr of ['data-href', 'data-url', 'data-link']) {
                        const v = link.getAttribute(attr) || item.getAttribute(attr);
                        if (v && v !== '#') return v;
                    }

                    return null;
                });
            }""", selector)

            if framework_urls:
                resolved_count = 0
                for idx in missing_indices:
                    if idx < len(framework_urls) and framework_urls[idx]:
                        raw = framework_urls[idx]
                        if not raw.startswith('http'):
                            raw = urljoin(self.config.career_url, raw)
                        jobs[idx].url = raw
                        resolved_count += 1
                if resolved_count:
                    logger.info(
                        f"[{self.config.company_name}] 框架属性提取到 {resolved_count} 个URL"
                    )
        except Exception as e:
            logger.debug(f"[{self.config.company_name}] 框架属性提取失败: {e}")

        still_missing = [i for i in missing_indices if not jobs[i].url]
        if not still_missing:
            return

        # ---------- Step 2 & 3: API数据 + 点击发现模式 ----------
        api_data, _ = self._find_job_list_in_api_responses()
        if api_data:
            logger.info(
                f"[{self.config.company_name}] 从API响应中找到 {len(api_data)} 条职位数据"
            )

        url_pattern = None
        id_field = None

        # 点击第一个缺URL的职位，发现URL模式
        first_idx = still_missing[0]
        first_url = await self._click_and_capture_url(
            page, selector, first_idx, original_url
        )
        if first_url:
            jobs[first_idx].url = first_url
            logger.info(
                f"[{self.config.company_name}] 职位 #{first_idx + 1} "
                f"点击获取URL: {first_url[:80]}"
            )

            # 尝试从API数据发现URL模式
            if api_data and first_idx < len(api_data):
                url_pattern, id_field = self._discover_url_pattern(
                    first_url, api_data[first_idx]
                )
                if url_pattern:
                    logger.info(
                        f"[{self.config.company_name}] 发现URL模式: "
                        f"{url_pattern}  (ID字段: {id_field})"
                    )

        # ---------- Step 4: 批量构造或逐个点击 ----------
        for idx in still_missing:
            if jobs[idx].url:
                continue

            # 4a: 尝试用已发现的模式 + API数据构造URL
            if url_pattern and id_field and api_data and idx < len(api_data):
                job_id = str(api_data[idx].get(id_field, ''))
                if job_id:
                    jobs[idx].url = url_pattern.replace('{__ID__}', job_id)
                    logger.debug(
                        f"[{self.config.company_name}] 职位 #{idx + 1} "
                        f"模式构造URL: {jobs[idx].url[:80]}"
                    )
                    continue

            # 4b: 逐个点击获取
            captured = await self._click_and_capture_url(
                page, selector, idx, original_url
            )
            if captured:
                jobs[idx].url = captured
                logger.info(
                    f"[{self.config.company_name}] 职位 #{idx + 1} "
                    f"点击获取URL: {captured[:80]}"
                )
                # 如果尚未发现模式，继续尝试
                if not url_pattern and api_data and idx < len(api_data):
                    url_pattern, id_field = self._discover_url_pattern(
                        captured, api_data[idx]
                    )

        resolved = sum(1 for i in missing_indices if jobs[i].url)
        logger.info(
            f"[{self.config.company_name}] URL解析完成: "
            f"{resolved}/{len(missing_indices)} 个职位获取到URL"
        )

    async def _click_and_capture_url(
        self,
        page: Page,
        selector: str,
        idx: int,
        original_url: str,
    ) -> Optional[str]:
        """点击单个职位项并捕获导航产生的URL变化。

        支持:
        - 同页面SPA路由跳转 (pushState / replaceState / hashChange)
        - 新标签页弹出

        Returns:
            捕获到的URL，或 None
        """
        try:
            # 每次重新查询（前一次导航可能导致句柄失效）
            items = await page.query_selector_all(selector)
            if idx >= len(items):
                return None

            item = items[idx]
            clickable = await item.query_selector('a') or item
            before_url = page.url

            await clickable.click()

            # 等待URL变化（最多3秒）
            new_url = None
            for _ in range(6):
                await asyncio.sleep(0.5)
                if page.url != before_url:
                    new_url = page.url
                    break

            # 检查是否弹出了新标签页
            if not new_url:
                pages = page.context.pages
                for p in pages:
                    if p != page and p.url != 'about:blank':
                        new_url = p.url
                        await p.close()
                        break

            # 返回列表页
            if page.url != original_url:
                try:
                    await page.go_back(wait_until="networkidle", timeout=8000)
                except Exception:
                    await page.goto(
                        original_url, wait_until="networkidle", timeout=10000
                    )
                # 等待列表项重新渲染
                try:
                    await page.wait_for_selector(selector, timeout=5000)
                except Exception:
                    pass
                await asyncio.sleep(1)

            return new_url

        except Exception as e:
            logger.debug(
                f"[{self.config.company_name}] 点击捕获URL失败 #{idx + 1}: {e}"
            )
            # 确保回到列表页
            try:
                if page.url != original_url:
                    await page.goto(
                        original_url, wait_until="networkidle", timeout=10000
                    )
                    await asyncio.sleep(2)
            except Exception:
                pass
            return None

    # ---- API响应分析 ----

    def _jobs_from_api_responses(self) -> List[JobItem]:
        """当 CSS 选择器解析失败时，尝试从截获的 API JSON 响应中直接构建 JobItem。

        适用场景：React/Vue SPA 使用 CSS Modules（哈希类名），选择器无法匹配，
        但职位数据通过 API 加载且已被 _captured_api_responses 截获。
        """
        job_list, api_url = self._find_job_list_in_api_responses()
        if not job_list:
            return []

        logger.info(
            f"[{self.config.company_name}] API fallback: found {len(job_list)} items "
            f"from {api_url}"
        )

        # 构建字段名映射（第一个对象的 key -> 语义类别）
        sample = job_list[0]
        keys = list(sample.keys())
        keys_lower = {k: k.lower() for k in keys}

        def _find_key(*hints: str) -> Optional[str]:
            """在 keys 中找到第一个匹配 hint 的字段名（不区分大小写）。"""
            for k, kl in keys_lower.items():
                for h in hints:
                    if h == kl or kl.endswith(h) or h in kl:
                        return k
            return None

        title_key = _find_key(
            'name', 'title', 'postname', 'positionname', 'jobtitle',
            'recruitpostname', 'post_name', 'jobname',
        )
        if not title_key:
            logger.debug(
                f"[{self.config.company_name}] API fallback: no title field found "
                f"in keys {keys[:15]}"
            )
            return []

        id_key = _find_key(
            'postid', 'jobid', 'positionid', 'recruitpostid',
            'post_id', 'job_id', 'id',
        )
        city_key = _find_key(
            'city', 'location', 'locationname', 'area',
            'workplace', 'workplacename', 'workcity',
        )
        dept_key = _find_key(
            'department', 'dept', 'deptname', 'departmentname',
            'businessgroup', 'bu', 'businessunit', 'teamname',
        )
        desc_key = _find_key(
            'description', 'desc', 'jobdescription', 'responsibility',
            'duties', 'content',
        )
        req_key = _find_key(
            'requirement', 'requirements', 'qualification',
            'qualifications', 'jobrequirement',
        )
        category_key = _find_key(
            'category', 'categoryname', 'jobcategory', 'type',
            'jobtype', 'subcategory',
        )
        exp_key = _find_key(
            'experience', 'workyear', 'workyears', 'exp',
            'workexperience', 'experiencerequirement',
        )
        edu_key = _find_key(
            'education', 'degree', 'edu',
            'degreerequirement', 'educationrequirement', 'qualification',
        )
        # 阿里系API特有: recruitType/campusType 标识校招/社招
        recruit_type_key = _find_key(
            'recruittype', 'campustype', 'jobchannel', 'channel',
        )

        # 尝试推断详情页 URL 模板
        base_url = self.config.career_url
        parsed = urlparse(base_url)
        base_origin = f"{parsed.scheme}://{parsed.netloc}"

        jobs: List[JobItem] = []
        for item in job_list:
            title = item.get(title_key)
            if not title or not isinstance(title, str):
                continue
            title = title.strip()
            if len(title) < 2:
                continue

            # 构造详情 URL
            detail_url = ""
            job_id = str(item.get(id_key, '')) if id_key else ''
            if job_id:
                # 常见阿里系模式: /position-detail?positionId=xxx
                detail_url = f"{base_origin}/position-detail?positionId={job_id}"

            city_val = item.get(city_key, '') if city_key else ''
            if isinstance(city_val, list):
                city_val = ', '.join(str(c) for c in city_val)
            elif isinstance(city_val, dict):
                city_val = city_val.get('name', '') or str(city_val)
            city_val = str(city_val).strip() if city_val else None

            desc_val = str(item.get(desc_key, '')).strip() if desc_key else ''
            req_val = str(item.get(req_key, '')).strip() if req_key else ''
            dept_val = str(item.get(dept_key, '')).strip() if dept_key else ''
            cat_val = str(item.get(category_key, '')).strip() if category_key else ''
            exp_val = str(item.get(exp_key, '')).strip() if exp_key else ''
            edu_val = str(item.get(edu_key, '')).strip() if edu_key else ''
            recruit_type_val = str(item.get(recruit_type_key, '')).strip() if recruit_type_key else ''

            # 推断经验要求：优先用 API 字段，其次从 recruitType / URL 上下文推断
            if not exp_val:
                exp_val = self._infer_experience_from_context(
                    recruit_type_val, self.config.career_url
                )

            job = JobItem(
                title=title,
                company=self.config.company_name,
                url=detail_url,
                source=self.SOURCE_NAME,
                city=city_val or None,
                description=desc_val or None,
                job_requirements=req_val or None,
                experience_required=exp_val or None,
                education_required=edu_val or None,
                job_type='full-time',
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
                company_stage=self.config.company_stage,
            )

            # 标签
            if dept_val:
                job.tags.append(dept_val)
            if cat_val:
                job.tags.append(cat_val)

            # 提取技能
            full_text = ' '.join(filter(None, [desc_val, req_val]))
            if full_text:
                job.skills = self.extract_skills(full_text)

            # 薪资
            if job.salary_raw:
                job.salary_min, job.salary_max, job.salary_months = self.parse_salary(job.salary_raw)

            jobs.append(job)

        if jobs:
            logger.success(
                f"[{self.config.company_name}] API fallback: built {len(jobs)} jobs "
                f"(title_key={title_key}, id_key={id_key}, city_key={city_key})"
            )
        return jobs

    def _find_job_list_in_api_responses(self) -> tuple:
        """从截获的API JSON响应中启发式地找到职位列表数据。

        Returns:
            (job_list: List[dict], api_url: str) 或 (None, None)
        """
        # URL中包含这些关键词的API更可能是职位列表
        _URL_BOOST_HINTS = ('position', 'job', 'search', 'recruit', 'vacancy', 'career')
        # URL中包含这些关键词的API几乎不可能是职位列表
        _URL_REJECT_HINTS = (
            'issue', 'feedback', 'config', 'main-page', 'subsidiary-main',
            'getissue', 'monitor', 'aplus', 'tracker', 'log', 'analytics',
            'comment', 'captcha', 'login', 'auth', 'token',
            'category', 'category/list',  # 职位分类列表，不是职位列表
            '/api/index',  # 首页概览 API，通常返回分类摘要而非职位列表
        )

        best = None
        best_score = 0
        best_url = None

        for resp in getattr(self, '_captured_api_responses', []):
            resp_url = resp['url'].lower()

            # 快速跳过明显不是职位列表的API
            if any(h in resp_url for h in _URL_REJECT_HINTS):
                continue

            for arr in self._iter_arrays_in_json(resp['data']):
                if len(arr) < 2 or not isinstance(arr[0], dict):
                    continue
                score = self._score_as_job_list(arr)

                # URL加分：如果URL包含职位相关关键词
                if any(h in resp_url for h in _URL_BOOST_HINTS):
                    score += 2

                if score > best_score:
                    best_score = score
                    best = arr
                    best_url = resp['url']

        # 至少需要3分（有title+id等）才认为是职位列表
        return (best, best_url) if best_score >= 3 else (None, None)

    def _iter_arrays_in_json(self, data, depth: int = 0, max_depth: int = 6):
        """递归遍历JSON结构，yield所有 List[dict] 类型的数组。"""
        if depth > max_depth:
            return
        if isinstance(data, list):
            if data and isinstance(data[0], dict):
                yield data
            for item in data:
                yield from self._iter_arrays_in_json(item, depth + 1, max_depth)
        elif isinstance(data, dict):
            for v in data.values():
                yield from self._iter_arrays_in_json(v, depth + 1, max_depth)

    @staticmethod
    def _score_as_job_list(arr: list) -> int:
        """评估一个对象数组是职位列表的可能性。分数越高越可能。"""
        if not arr or not isinstance(arr[0], dict):
            return 0

        keys_lower = {k.lower() for k in arr[0].keys()}
        num_keys = len(arr[0].keys())
        score = 0

        # 字段数量惩罚：分类列表通常只有 2-4 个字段，真实职位列表有 5+ 个字段
        if num_keys <= 3:
            score -= 4
        elif num_keys <= 4:
            score -= 3

        # 职位名称相关字段 (+3)
        title_hints = (
            'title', 'name', 'postname', 'positionname',
            'jobtitle', 'recruitpostname', 'post_name',
        )
        if any(h in k for k in keys_lower for h in title_hints):
            score += 3

        # ID相关字段 (+2)
        id_hints = ('id', 'postid', 'jobid', 'positionid', 'recruitpostid', 'post_id')
        if any(h in k for k in keys_lower for h in id_hints):
            score += 2

        # 地点相关字段 (+1)
        loc_hints = ('city', 'location', 'area', 'place', 'workplace', 'locationname')
        if any(h in k for k in keys_lower for h in loc_hints):
            score += 1

        # 描述/要求相关字段 (+1)
        desc_hints = ('description', 'desc', 'requirement', 'responsibility', 'duties', 'content')
        if any(h in k for k in keys_lower for h in desc_hints):
            score += 1

        # 部门/类别相关字段 (+1)
        dept_hints = ('department', 'dept', 'category', 'team', 'businessgroup')
        if any(h in k for k in keys_lower for h in dept_hints):
            score += 1

        return score

    @staticmethod
    def _infer_experience_from_context(
        recruit_type: str = '',
        url: str = '',
        tags: list = None,
    ) -> str:
        """从 recruitType 字段、URL、tags 上下文推断经验要求。

        Returns:
            推断出的经验要求字符串，如果无法推断则返回空字符串。
        """
        rt = recruit_type.lower() if recruit_type else ''
        url_lower = url.lower() if url else ''
        tag_set = {t.lower() for t in (tags or []) if t}

        # 1. 从 recruitType 字段推断
        if rt:
            if any(kw in rt for kw in ('campus', 'freshman', 'graduate', 'school', '校招')):
                return '校招'
            if any(kw in rt for kw in ('social', 'experienced', '社招')):
                return '社招'
            if any(kw in rt for kw in ('intern', 'internship', '实习')):
                return '实习'

        # 2. 从 URL 推断
        if url_lower:
            if 'campustype=freshman' in url_lower or '/campus' in url_lower:
                return '校招'
            if 'campustype=social' in url_lower or '/social' in url_lower:
                return '社招'
            if 'campustype=internship' in url_lower or '/intern' in url_lower:
                return '实习'

        # 3. 从 tags 推断
        if '校招' in tag_set:
            return '校招'
        if '社招' in tag_set:
            return '社招'
        if '实习' in tag_set:
            return '实习'

        return ''

    @staticmethod
    def _discover_url_pattern(
        url: str, api_item: dict
    ) -> tuple:
        """将一个已知URL与对应的API数据项比对，找出ID字段和URL模板。

        例如：
            url = 'https://careers.tencent.com/jobdesc.html?postId=12345'
            api_item = {'PostId': 12345, ...}
            → ('{base}?postId={__ID__}', 'PostId')

        Returns:
            (url_pattern, id_field_name) 或 (None, None)
        """
        parsed = urlparse(url)

        # 检查 query 参数
        for param_name, param_values in parse_qs(parsed.query).items():
            param_value = param_values[0]
            if len(param_value) < 2:
                continue
            for key, value in api_item.items():
                if str(value) == param_value:
                    pattern = url.replace(param_value, '{__ID__}', 1)
                    return pattern, key

        # 检查路径段
        path_parts = parsed.path.strip('/').split('/')
        for part in reversed(path_parts):
            if not part or '.' in part:
                continue
            if len(part) < 2:
                continue
            for key, value in api_item.items():
                if str(value) == part:
                    pattern = url.replace(part, '{__ID__}', 1)
                    return pattern, key

        return None, None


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

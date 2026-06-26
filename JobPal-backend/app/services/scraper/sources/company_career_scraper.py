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
import html
import hashlib
import ast
import xml.etree.ElementTree as ET
from datetime import datetime
from typing import List, Optional, Dict, Any, Union
from urllib.parse import unquote, urljoin, urlencode, urlparse, parse_qs
from dataclasses import dataclass, field
from enum import Enum

import httpx
import requests
from loguru import logger
from playwright.async_api import async_playwright, Page, Browser, BrowserContext
from bs4 import BeautifulSoup

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper
from app.services.scraper.adaptive_selectors import (
    extract_adaptive_field,
    find_job_like_cards,
)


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
    LITERAL = "literal"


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
    detail_wait_for: Optional[str] = None  # 详情页等待元素；未配置时不复用列表页 wait_for
    detail_wait_time: Optional[int] = None # 详情页额外等待时间 (毫秒)
    detail_prefer_http: bool = False       # 详情页优先用 HTTP 拉取 HTML 并解析结构化数据
    scroll_to_bottom: bool = False         # 是否滚动到底部
    scroll_delay: int = 1000               # 每次滚动后的等待时间 (毫秒)
    custom_js: Optional[str] = None        # 可选：页面加载后执行的自定义 JS（用于点 Tab/关闭弹窗/触发渲染）
    custom_js_timeout: int = 10000         # custom_js 执行超时 (毫秒)
    init_js: Optional[str] = None          # 可选：页面脚本执行前注入的 JS（通过 add_init_script，用于拦截 SSR 数据等）
    prefer_html_parse: bool = False        # SPA 场景下优先走 DOM 解析，再按需回退 API
    prefer_http_list: bool = False         # 静态列表页优先用 HTTP 获取 HTML，避免浏览器加载超时
    adaptive_selectors_enabled: bool = False  # CSS 失效时启用语义/相似结构兜底（默认关闭）
    detail_enrich_on_list: bool = False   # 列表阶段是否对缺失字段做详情补全
    detail_enrich_limit: int = 10         # 列表阶段详情补全的职位上限
    detail_enrich_concurrency: int = 4    # 列表阶段详情补全并发数
    drop_incomplete_jobs_on_list: bool = False  # 详情补全后仍不完整的职位不输出
    observed_job_limit: Optional[int] = None  # 列表阶段最多保留的观测职位数
    validate_detail_url_on_list: bool = False  # 列表阶段校验 URL 可打开且对应当前职位
    detail_url_validation_limit: int = 10      # URL 校验上限
    detail_url_validation_concurrency: int = 4 # URL 校验并发数
    detail_url_validation_headers: Dict[str, str] = field(default_factory=dict) # URL 校验请求头覆盖
    trust_list_jd_for_url_validation: bool = False  # 官方列表/API 已含完整 JD 时，URL 非 4xx 即可通过
    
    # 反爬配置
    use_stealth: bool = True               # 使用 stealth 模式
    random_delay: bool = True              # 随机延迟
    
    # 数据处理
    post_processors: List[str] = field(default_factory=list)  # 后处理函数
    exclude_title_patterns: List[str] = field(default_factory=list)  # 可选：按标题正则排除已确认不完整/非职位项
    
    # 公司元信息
    company_industry: Optional[str] = None
    company_size: Optional[str] = None
    default_location: Optional[str] = None

    # 聚合招聘配置（可选）
    aggregator_config: Optional[Dict[str, Any]] = None
    # {
    #     "source_url": "https://.../data.json",  # 聚合数据源
    #     "sub_company_path": "mainCompanies.businessList",  # 子公司列表在JSON中的路径
    #     "sub_company_link_key": "link"  # 子公司链接在每个对象中的key
    # }

    # 详情页 URL 模板（可选）—— API fallback 时用于构造详情页链接
    # 使用 API 返回的字段名作为占位符，如 "https://example.com/job-detail/{jobId}"
    detail_url_template: Optional[str] = None
    # 静态页字段值需拼接成 URL 时使用，value 为提取到的字段值
    url_prefix_template: Optional[str] = None

    # SSR 数据提取配置（可选）—— 从 SSR HTML 中的 window.__INITIAL_DATA__ 等内联数据提取职位
    # 适用于 React/Next.js 等 SSR 应用，hydration 后 DOM 被清空但原始 HTML 中包含数据
    ssr_data_config: Optional[Dict[str, Any]] = None
    # {
    #     "var_name": "__INITIAL_DATA__",        # window 上的变量名
    #     "data_path": "listData.listDetailData", # 到职位列表的 JSON 路径
    #     "total_path": "listData.total",          # 到总数的 JSON 路径（可选）
    #     "field_mapping": {                       # 字段映射: JobItem字段 -> SSR数据字段
    #         "title": "name",
    #         "city": "workPlace",
    #         "description": ["workContent", "serviceCondition"],  # 多字段用 \n 拼接
    #     },
    #     "url_template": "https://xxx/jobs/{postId}",  # 详情页 URL 模板
    # }

    # 专用爬虫类（可选）—— 当通用 CompanyCareerScraper 不适用时，指定子类模块路径
    # 格式: "app.services.scraper.sources.tencent_scraper:TencentScraper"
    scraper_class: Optional[str] = None
    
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

    def create_scraper(self, **kwargs) -> 'CompanyCareerScraper':
        """根据 config.scraper_class 创建对应的爬虫实例。

        如果未指定 scraper_class，返回通用 CompanyCareerScraper。
        """
        if self.scraper_class:
            try:
                module_path, cls_name = self.scraper_class.rsplit(':', 1)
                import importlib
                mod = importlib.import_module(module_path)
                cls = getattr(mod, cls_name)
                return cls(config=self, **kwargs)
            except Exception as e:
                logger.warning(f"[{self.company_name}] 加载专用爬虫 {self.scraper_class} 失败: {e}，回退通用")
        return CompanyCareerScraper(config=self, **kwargs)


class CompanyCareerScraper(BaseScraper):
    """
    通用公司招聘官网爬虫
    
    支持通过配置文件适配不同公司的招聘页面结构
    """
    
    SOURCE_NAME = "company_career"

    # SPA 翻页：常见的 API 页码参数名正则
    _SPA_PAGE_PARAM_RE = re.compile(
        r'(pageIndex|pageNo|pageNum|page_index|page_no|pageNumber|page)=(\d+)',
        re.IGNORECASE,
    )
    # URL中包含这些关键词的API更可能是职位列表
    _JOB_API_URL_BOOST_HINTS = ('position', 'job', 'search', 'recruit', 'vacancy', 'career')
    # URL中包含这些关键词的API几乎不可能是职位列表
    _JOB_API_URL_REJECT_HINTS = (
        'issue', 'feedback', 'config', 'main-page', 'subsidiary-main',
        'getissue', 'monitor', 'aplus', 'tracker', 'log', 'analytics',
        'comment', 'captcha', 'login', 'auth', 'token',
        'category', 'category/list',  # 职位分类列表，不是职位列表
        '/api/index',  # 首页概览 API，通常返回分类摘要而非职位列表
        'dictionary', 'getmultidictionary', 'getdict',  # 字典/元数据API（如腾讯BG列表）
        'enum', 'metadata', 'constant',
        '/label',  # 标签/分类 API（如快手 /positions/label 返回工作地点列表）
        'positions/label',  # 快手职位标签接口（返回北京、上海等地点分类，不是职位）
        'getemployeestory',  # 携程员工故事 API，不是职位列表
        'entityitem',  # vivo 城市树/字典数据 API
        'getjobcount',  # 携程职位分类计数，不是职位列表
        'getlocation', 'getcategory',  # 携程地点/分类元数据
        'location/', '/location', 'citylist', 'chncitylist', 'city/list',
        'region', 'region/list', 'area/list', 'office/location',
        'searchcondition', 'searchconditions', 'condition', 'conditions',
        'project/list', 'projectlist',
        'footer/', '/footer', 'geinfolist', 'getfooter', 'recruit-common',
        'global-recruitment-recruit-common', 'webcnf/event',
        'privacy-policy', 'callingcodes',  # Moka 平台隐私协议/电话区号
        'apollo-proxy', 'findenumlist', 'aggenumlist',  # 小红书/通用枚举/配置API
        'jobcategory', 'jobyoe',  # vivo 职位分类/经验要求元数据
        '/env',  # Moka 环境配置
        'informationmaterial', 'getcarmodel', 'select.do',
    )
    # API 响应捕获限流：避免在复杂 SPA 上解析大量无关 JSON 导致 CPU 飙升
    _MAX_CAPTURED_API_RESPONSES = 30
    _UNKNOWN_API_CAPTURE_BUDGET = 6
    _MAX_CAPTURED_API_BYTES = 2_000_000
    _MAX_JOB_TEXT_CHARS = {
        "description": 12_000,
        "job_requirements": 8_000,
        "job_responsibilities": 8_000,
        "benefits": 4_000,
        "company_intro": 4_000,
    }
    _FIFTYONEJOB_COAPI_KEY = "tuD&#mheJQBlgy&Sm300l8xK^X4NzFYBcrN8@YLCret$fv1AZbtujg*KN^$YnUkh"

    def _build_51job_coapi_params(self, params: Dict[str, Any], key_index: int = 7) -> Dict[str, Any]:
        payload = json.dumps(params or {}, ensure_ascii=False, separators=(",", ":"))
        sign_source = f"coapi{payload}{self._FIFTYONEJOB_COAPI_KEY[key_index:key_index + 15]}"
        return {
            "key": key_index,
            "sign": hashlib.md5(sign_source.encode("utf-8")).hexdigest(),
            "params": payload,
            "jsoncallback": "callback",
        }

    def _resolve_list_entry_urls(self, current_url: str) -> list:
        """智能把"入口页"解析成更可能的"职位列表页"。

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
        self._playwright = None
        self._ssh_tunnel = None
        
        # 设置源信息
        self.SOURCE_NAME = "官网"  # 所有官网来源统一标记为"官网"
        self.SOURCE_URL = config.career_url
        self.RATE_LIMIT = config.rate_limit

        # 聚合模式子链接爬取结果（供外部测试工具读取）
        # 每项: {"name": str, "link": str, "status": "success"|"zero"|"failed"|"skipped", "job_count": int, "error": str|None}
        self.aggregator_results: List[Dict[str, Any]] = []
        # 运行态缓存：每次抓列表页前会重置
        self._captured_api_responses: List[Dict[str, Any]] = []
        self._captured_ssr_html: Optional[str] = None
        self._spa_job_api_url: Optional[str] = None
        self._discovered_url_pattern: Optional[tuple[str, str]] = None

    def _should_capture_api_response(
        self,
        response_url: str,
        content_type: str,
        captured_count: int,
        content_length: Optional[str],
    ) -> bool:
        """判断一个 API 响应是否值得解析并缓存。"""
        if captured_count >= self._MAX_CAPTURED_API_RESPONSES:
            return False

        ct = (content_type or "").lower()
        if "json" not in ct:
            return False

        resp_url = (response_url or "").lower()
        if any(resp_url.endswith(ext) for ext in (".js", ".css", ".map")):
            return False

        if any(h in resp_url for h in self._JOB_API_URL_REJECT_HINTS):
            return False

        # 未命中职位相关关键词的URL只允许少量采样，避免在复杂站点上解析过多配置接口
        if (
            not any(h in resp_url for h in self._JOB_API_URL_BOOST_HINTS)
            and captured_count >= self._UNKNOWN_API_CAPTURE_BUDGET
        ):
            return False

        if content_length:
            try:
                if int(content_length) > self._MAX_CAPTURED_API_BYTES:
                    return False
            except (TypeError, ValueError):
                pass

        return True
    
    async def _init_browser(self):
        """初始化浏览器"""
        if self.browser is not None and self.context is not None:
            return

        try:
            if self._playwright is None:
                self._playwright = await async_playwright().start()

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

            self.browser = await self._playwright.chromium.launch(**launch_options)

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

        except Exception:
            if self.context:
                try:
                    await self.context.close()
                except Exception:
                    pass
                self.context = None

            if self.browser:
                try:
                    await self.browser.close()
                except Exception:
                    pass
                self.browser = None

            if self._playwright:
                try:
                    await self._playwright.stop()
                except Exception:
                    pass
                self._playwright = None

            raise
    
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
        
        # 注入页面脚本执行前的初始化 JS（用于拦截 SSR 数据等）
        if self.config.init_js:
            await page.add_init_script(self.config.init_js)
        
        return page
    
    async def close(self):
        """关闭浏览器"""
        if self.context:
            try:
                await self.context.close()
            except Exception as e:
                logger.warning(f"[{self.config.company_name}] Error closing context: {e}")
            self.context = None
        if self.browser:
            try:
                await self.browser.close()
            except Exception as e:
                logger.warning(f"[{self.config.company_name}] Error closing browser: {e}")
            self.browser = None
        if self._playwright:
            try:
                await self._playwright.stop()
            except Exception as e:
                logger.warning(f"[{self.config.company_name}] Error stopping playwright: {e}")
            self._playwright = None
        if self._ssh_tunnel is not None:
            try:
                self._ssh_tunnel.stop()
            except Exception as e:
                logger.warning(f"[{self.config.company_name}] Error closing SSH tunnel: {e}")
            self._ssh_tunnel = None
    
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
                if selector_config.selector == "self":
                    found = element
                    if selector_config.attribute:
                        value = found.get(selector_config.attribute) if hasattr(found, "get") else None
                    else:
                        value = found.get_text(strip=True) if hasattr(found, "get_text") else str(found)
                elif selector_config.multiple:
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
                # 某些职位卡片存在无换行 / 重复标签文本，标准 regex 没命中时，
                # 对城市字段再做一次宽松匹配兜底
                if not match and selector_config.selector and '市' in selector_config.selector:
                    match = re.search(r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)', text)
                if match:
                    # 支持多组 alternation：取第一个非 None 的捕获组
                    if match.groups():
                        value = next((g for g in match.groups() if g is not None), match.group(0))
                    else:
                        value = match.group(0)
            
            elif selector_config.type == SelectorType.JSON_PATH:
                # 简单的 JSON path 实现
                value = self._get_json_path(element, selector_config.selector)

            elif selector_config.type == SelectorType.LITERAL:
                value = selector_config.selector
            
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
                elif selector_config.transform == "career_url_fragment":
                    value = f"{self.config.career_url.rstrip('/')}#{value.lstrip('#')}"
            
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

    def _get_mapped_json_value(self, data: dict, mapping: Any, default_path: str) -> Optional[Any]:
        """Resolve an API field mapping.

        A mapping can be a JSON path string or a list of JSON path strings. Lists are
        joined with newlines, which is useful for JD fields split into duty/requirement.
        """
        def _apply_string_transforms(value: str, config: dict) -> str:
            replacements = config.get("regex_sub") or []
            if isinstance(replacements, dict):
                replacements = [replacements]
            for replacement in replacements:
                if not isinstance(replacement, dict):
                    continue
                pattern = replacement.get("pattern")
                repl = replacement.get("repl", "")
                if pattern:
                    value = re.sub(pattern, str(repl), value)
            return value.strip()

        if isinstance(mapping, list):
            values = []
            for path in mapping:
                prefix = ""
                if isinstance(path, dict):
                    prefix = str(path.get("prefix") or "")
                    path = path.get("path")
                value = self._get_json_path(data, path)
                if isinstance(value, list):
                    value = "，".join(str(item).strip() for item in value if str(item).strip())
                if value is not None and str(value).strip():
                    values.append(f"{prefix}{str(value).strip()}")
            return self._strip_html_tags("\n".join(values)) if values else None
        if isinstance(mapping, dict):
            value = self._get_json_path(data, mapping.get("path") or default_path)
            if isinstance(value, list):
                value = "，".join(str(item).strip() for item in value if str(item).strip())
            if value is not None and str(value).strip():
                value = _apply_string_transforms(str(value).strip(), mapping)
                return self._strip_html_tags(f"{mapping.get('prefix') or ''}{value}")
            return None
        value = self._get_json_path(data, mapping or default_path)
        return self._strip_html_tags(value) if isinstance(value, str) else value

    def _is_invalid_detail_page_text(self, text: str) -> bool:
        normalized = re.sub(r"\s+", " ", str(text or "")).strip().lower()
        if not normalized:
            return True
        invalid_tokens = (
            "http error 404",
            "404 not found",
            "找不到",
            "页面不存在",
            "网页不存在",
            "职位已失效",
            "该职位已失效",
            "职位不存在",
            "职位已关闭",
            "用户登录",
            "请先登录",
            "login required",
            "please login",
            "position closed",
            "job not found",
            "this job is no longer available",
        )
        return any(token in normalized for token in invalid_tokens)

    def _detail_page_matches_job(self, title: str, text: str) -> bool:
        title = re.sub(r"\s+", " ", str(title or "")).strip()
        text = re.sub(r"\s+", " ", str(text or "")).strip()
        if not title or not text:
            return False
        if title in text:
            return True
        normalized_title = re.sub(
            r"\s*[（(]\s*(?:J|JR|R|REQ|JOB)?\d[\w-]*\s*[)）]\s*$",
            "",
            title,
            flags=re.IGNORECASE,
        ).strip()
        if normalized_title and normalized_title != title and normalized_title in text:
            return True
        title_tokens = [
            token.lower()
            for token in re.split(r"[\s,，/／|｜()（）【】\[\]\-_:：]+", normalized_title or title)
            if len(token.strip()) >= 3
            and not re.match(r"^(?:j|jr|r|req|job)?\d[\w-]*$", token.strip(), re.IGNORECASE)
        ]
        if not title_tokens:
            return False
        text_lower = text.lower()
        hits = sum(1 for token in title_tokens if token in text_lower)
        return hits >= max(1, min(3, len(title_tokens)))

    @staticmethod
    def _job_detail_text(job: JobItem) -> str:
        return "\n".join(
            str(part).strip()
            for part in (
                getattr(job, "description", None),
                getattr(job, "job_requirements", None),
                getattr(job, "job_responsibilities", None),
            )
            if part and str(part).strip()
        )

    def _detail_item_confirms_job(self, expected: JobItem, detail: Optional[JobItem]) -> bool:
        if not detail:
            return False
        detail_text = self._job_detail_text(detail)
        if len(detail_text) <= 20:
            return False
        expected_title = str(getattr(expected, "title", "") or "").strip()
        observed = "\n".join(
            part for part in (
                str(getattr(detail, "title", "") or "").strip(),
                detail_text,
            )
            if part
        )
        return self._detail_page_matches_job(expected_title, observed)

    async def _validate_detail_url_for_job(
        self,
        client: httpx.AsyncClient,
        job: JobItem,
    ) -> bool:
        url = str(getattr(job, "url", "") or "").strip()
        if not url.startswith(("http://", "https://")):
            return False

        list_jd_text = self._job_detail_text(job)
        trust_list_jd = len(list_jd_text) > 20 and getattr(self.config, "trust_list_jd_for_url_validation", False)
        rendered_confirms = False

        if trust_list_jd and (self.config.api or {}).get("static_items") and self._has_required_job_fields(job):
            try:
                detail_host = urlparse(url).netloc.lower()
                career_host = urlparse(self.config.career_url).netloc.lower()
                if detail_host and career_host and detail_host == career_host:
                    logger.debug(
                        f"[{self.config.company_name}] trusting same-host static detail URL "
                        f"after list-backed JD validation: {url[:100]}"
                    )
                    return True
            except Exception:
                pass

        response = None
        last_exc: Optional[Exception] = None
        request_headers = {
            "User-Agent": (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
            ),
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        }
        request_headers.update(getattr(self.config, "detail_url_validation_headers", {}) or {})
        if trust_list_jd and (self.config.api or {}).get("source_type") == "requests_json":
            try:
                fallback_response = requests.get(
                    url,
                    headers=request_headers,
                    timeout=min(max(self.config.timeout / 1000, 10), 25),
                    allow_redirects=True,
                )
                return fallback_response.status_code < 400
            except Exception as exc:
                logger.debug(f"[{self.config.company_name}] requests-first detail URL validation failed: {url[:100]} | {exc}")

        attempts = 3 if "jobs.feishu.cn/index/position/" in url else 1
        for attempt in range(attempts):
            try:
                response = await client.get(url, headers=request_headers)
                break
            except Exception as exc:
                last_exc = exc
                if attempt + 1 < attempts:
                    await asyncio.sleep(0.4 * (attempt + 1))
                    continue
        if response is None:
            logger.debug(f"[{self.config.company_name}] detail URL validation request failed: {url[:100]} | {last_exc}")
            if trust_list_jd and self._has_required_job_fields(job):
                try:
                    fallback_response = requests.get(
                        url,
                        headers=request_headers,
                        timeout=min(max(self.config.timeout / 1000, 10), 25),
                        allow_redirects=True,
                        verify=False,
                    )
                    if fallback_response.status_code < 400:
                        return True
                except Exception as exc:
                    logger.debug(
                        f"[{self.config.company_name}] requests fallback detail URL validation failed: "
                        f"{url[:100]} | {exc}"
                    )
                try:
                    detail_host = urlparse(url).netloc.lower()
                    career_host = urlparse(self.config.career_url).netloc.lower()
                    if detail_host and career_host and detail_host == career_host:
                        logger.debug(
                            f"[{self.config.company_name}] trusting same-host detail URL "
                            f"after list-backed JD validation: {url[:100]}"
                        )
                        return True
                except Exception:
                    pass
            if (
                trust_list_jd
                and (self.config.api or {}).get("source_type") == "successfactors_jobs"
                and self._has_required_job_fields(job)
            ):
                logger.debug(
                    f"[{self.config.company_name}] trusting SuccessFactors detail URL "
                    f"after API-backed list/detail enrichment: {url[:100]}"
                )
                return True
            return False

        if response.status_code >= 400 and "mokahr.com/" in url and "#/job/" in url:
            try:
                head_response = await client.head(url, headers=request_headers)
                if head_response.status_code < 400 and trust_list_jd:
                    return True
            except Exception as exc:
                logger.debug(f"[{self.config.company_name}] Moka detail HEAD validation failed: {url[:100]} | {exc}")

        if response.status_code >= 400 and trust_list_jd and getattr(self.config, "detail_url_validation_headers", None):
            try:
                fallback_response = requests.get(
                    url,
                    headers=request_headers,
                    timeout=min(max(self.config.timeout / 1000, 10), 25),
                    allow_redirects=True,
                )
                if fallback_response.status_code < 400:
                    return True
            except Exception as exc:
                logger.debug(f"[{self.config.company_name}] requests detail URL validation failed: {url[:100]} | {exc}")

        if response.status_code >= 400:
            logger.debug(f"[{self.config.company_name}] detail URL status invalid: {response.status_code} {url[:100]}")
            return False

        fragment_title = self._job_title_fragment(url)
        if fragment_title and self.config.job_item_selector:
            try:
                fragment_soup = BeautifulSoup(response.text, "html.parser")
                fragment_fields = self._extract_detail_from_fragment_job_item(fragment_soup, url)
                if fragment_fields and self._detail_page_matches_job(
                    str(getattr(job, "title", "") or "").strip(),
                    "\n".join(
                        str(fragment_fields.get(key) or "").strip()
                        for key in ("title", "description", "responsibilities", "requirements")
                        if fragment_fields.get(key)
                    ),
                ):
                    logger.debug(
                        f"[{self.config.company_name}] validated same-page fragment detail "
                        f"against exact list card: {url[:100]}"
                    )
                    return True
                logger.debug(
                    f"[{self.config.company_name}] same-page fragment did not resolve to "
                    f"the expected job card: {url[:100]}"
                )
                return False
            except Exception as exc:
                logger.debug(
                    f"[{self.config.company_name}] same-page fragment validation failed: "
                    f"{url[:100]} | {exc}"
                )
                return False

        if trust_list_jd:
            return True

        content_type = response.headers.get("content-type", "")
        if "text/html" not in content_type and "application/xhtml" not in content_type:
            return True

        rendered_detail: Optional[JobItem] = None
        # SPA/hash detail pages often return a generic HTML shell over HTTP.
        # Render/intercept APIs only after the raw URL is proven reachable.
        try:
            rendered_detail = await self.fetch_job_detail(url)
            rendered_confirms = self._detail_item_confirms_job(job, rendered_detail)
        except Exception as exc:
            logger.debug(f"[{self.config.company_name}] rendered detail validation failed: {url[:100]} | {exc}")

        soup = BeautifulSoup(response.text, "html.parser")
        for tag in soup(["script", "style", "noscript"]):
            tag.decompose()
        page_text = soup.get_text(" ", strip=True)
        if self._is_invalid_detail_page_text(page_text):
            logger.debug(f"[{self.config.company_name}] detail URL invalid page text: {url[:100]}")
            return False
        if rendered_confirms:
            return True
        if not self._detail_page_matches_job(getattr(job, "title", ""), page_text):
            logger.debug(
                f"[{self.config.company_name}] detail URL title mismatch: "
                f"{getattr(job, 'title', '')[:60]} | {str(response.url)[:100]}"
            )
            return False
        return True

    async def _filter_jobs_by_valid_detail_urls(self, jobs: List[JobItem]) -> List[JobItem]:
        if not jobs or not getattr(self.config, "validate_detail_url_on_list", False):
            return jobs

        limit = max(0, int(getattr(self.config, "detail_url_validation_limit", 10) or 10))
        if limit <= 0:
            return jobs

        timeout_s = min(max(self.config.timeout / 1000, 10), 25)
        concurrency = max(1, min(6, int(getattr(self.config, "detail_url_validation_concurrency", 4) or 4)))
        semaphore = asyncio.Semaphore(concurrency)

        async with httpx.AsyncClient(verify=False, timeout=timeout_s, follow_redirects=True) as client:
            async def _bounded(job: JobItem) -> tuple[JobItem, bool]:
                async with semaphore:
                    return job, await self._validate_detail_url_for_job(client, job)

            checked = await asyncio.gather(
                *[_bounded(job) for job in jobs[:limit]],
                return_exceptions=True,
            )

        valid_by_id: dict[int, bool] = {}
        for item in checked:
            if isinstance(item, Exception):
                continue
            job, valid = item
            valid_by_id[id(job)] = valid

        filtered = [
            job for job in jobs
            if id(job) not in valid_by_id or valid_by_id[id(job)]
        ]
        dropped = len(jobs) - len(filtered)
        if dropped:
            logger.warning(
                f"[{self.config.company_name}] dropped {dropped}/{len(jobs)} jobs with invalid or mismatched detail URLs"
            )
        return filtered
    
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
            
            observed_limit = getattr(self.config, "observed_job_limit", None)
            if observed_limit:
                try:
                    limit_n = max(1, int(observed_limit))
                    if len(jobs) > limit_n:
                        jobs = jobs[:limit_n]
                except (TypeError, ValueError):
                    pass

            if jobs and self.config.detail_enrich_on_list:
                jobs = await self._enrich_jobs_with_details(jobs)

            if jobs and self.config.drop_incomplete_jobs_on_list:
                before_count = len(jobs)
                jobs = [job for job in jobs if self._has_required_job_fields(job)]
                if len(jobs) != before_count:
                    logger.info(
                        f"[{self.config.company_name}] 过滤不完整职位: "
                        f"{before_count - len(jobs)}/{before_count}"
                    )

            if jobs and self.config.validate_detail_url_on_list:
                jobs = await self._filter_jobs_by_valid_detail_urls(jobs)

            logger.info(
                f"[{self.config.company_name}] Fetched {len(jobs)} jobs "
                f"(keyword={keyword}, city={city}, page={page})"
            )
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch job list: {e}")
        
        return jobs

    def _has_required_job_fields(self, job: JobItem) -> bool:
        jd_text = "\n".join(
            str(part).strip()
            for part in (
                getattr(job, "description", None),
                getattr(job, "job_requirements", None),
                getattr(job, "job_responsibilities", None),
            )
            if part and str(part).strip()
        )
        city_value = (
            getattr(job, "cities", None)
            or getattr(job, "city", None)
            or getattr(job, "company_address", None)
        )
        return bool(
            getattr(job, "title", None)
            and getattr(job, "company", None)
            and getattr(job, "url", None)
            and city_value
            and len(jd_text) > 20
        )
    
    async def _enrich_jobs_with_details(self, jobs: List[JobItem]) -> List[JobItem]:
        """对列表阶段缺字段的职位做详情补全。"""
        limit = max(0, int(getattr(self.config, 'detail_enrich_limit', 10) or 10))
        if limit <= 0:
            return jobs

        async def _enrich_one(job: JobItem) -> bool:
            jd_parts = [
                getattr(job, "description", None),
                getattr(job, "job_requirements", None),
                getattr(job, "job_responsibilities", None),
            ]
            jd_text = "\n".join(str(part).strip() for part in jd_parts if part and str(part).strip())
            needs_desc = len(jd_text.strip()) <= 20
            needs_city = not (
                (job.city and str(job.city).strip())
                or (getattr(job, "cities", None) and any(str(c).strip() for c in job.cities))
                or (getattr(job, "company_address", None) and str(job.company_address).strip())
            )
            needs_req = not (job.job_requirements and str(job.job_requirements).strip())
            if not (needs_desc or needs_city or needs_req):
                return False
            if not job.url:
                return False
            try:
                detail = await self.fetch_job_detail(job.url)
                if not detail:
                    return False
                self._merge_detail_into_job(job, detail)
                return True
            except Exception as e:
                logger.debug(f"[{self.config.company_name}] detail enrich failed for {job.url[:80]}: {e}")
                return False

        concurrency = max(1, min(5, int(getattr(self.config, "detail_enrich_concurrency", 4) or 4)))
        semaphore = asyncio.Semaphore(concurrency)

        async def _bounded(job: JobItem) -> bool:
            async with semaphore:
                return await _enrich_one(job)

        results = await asyncio.gather(*[_bounded(job) for job in jobs[:limit]], return_exceptions=True)
        enriched = sum(1 for item in results if item is True)
        if enriched:
            logger.info(f"[{self.config.company_name}] 列表阶段详情补全完成: {enriched} 个职位")
        return jobs

    def _get_pagination_param_value(self, page: int) -> int:
        """计算分页参数值。

        默认直接使用 page；当 pagination 配置了 start_value/step 时，
        支持 offset 型分页（如 0,10,20,...）。
        """
        if not self.config.pagination:
            return page

        start_page = int(self.config.pagination.get("start_page", 1) or 1)
        if "start_value" not in self.config.pagination and "step" not in self.config.pagination:
            return page

        start_value = int(self.config.pagination.get("start_value", start_page) or start_page)
        step = int(self.config.pagination.get("step", 1) or 1)
        return start_value + (page - start_page) * step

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
        
        # 无分页配置时，page > 1 返回空（所有数据已在 page=1 获取）
        if page > 1 and not self.config.pagination:
            return jobs
        
        api_config = self.config.api
        if api_config.get("static_items"):
            return self._parse_api_response({"items": api_config.get("static_items") or []})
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
            params[page_param] = self._get_pagination_param_value(page)
        
        # 优先使用 httpx 直接请求（无需浏览器，速度更快）
        try:
            return await self._fetch_api_via_httpx(url, params, api_config)
        except Exception as e:
            logger.warning(
                f"[{self.config.company_name}] httpx API request failed: {type(e).__name__}: {e!r}, "
                f"falling back to Playwright"
            )
        
        # 回退: 使用 Playwright 获取 API 数据
        browser_page = await self._get_page()
        
        try:
            request_headers = dict(api_config.get("headers", {}))
            request_headers.setdefault("Accept", "application/json")

            referer = request_headers.get("Referer") or self.config.career_url
            if referer:
                try:
                    await browser_page.goto(
                        referer,
                        wait_until="domcontentloaded",
                        timeout=self.config.timeout,
                    )
                except Exception as nav_error:
                    logger.debug(
                        f"[{self.config.company_name}] API fallback referer navigation failed: "
                        f"{type(nav_error).__name__}: {nav_error!r}"
                    )

            if method == "GET":
                api_response = await browser_page.request.get(
                    url,
                    params=params or None,
                    headers=request_headers,
                    timeout=self.config.timeout,
                    ignore_https_errors=True,
                )
            else:
                request_kwargs = {
                    "headers": request_headers,
                    "timeout": self.config.timeout,
                    "ignore_https_errors": True,
                }
                if api_config.get("body_format") == "form":
                    request_kwargs["form"] = params
                else:
                    request_kwargs["data"] = params
                api_response = await browser_page.request.post(url, **request_kwargs)

            if not api_response.ok:
                raise RuntimeError(
                    f"Playwright API fallback returned HTTP {api_response.status}"
                )

            try:
                data = await api_response.json()
            except json.JSONDecodeError:
                text = await api_response.text()
                cleaned = re.sub(r'[\x00-\x08\x0b\x0c\x0e-\x1f]', '', text)
                data = json.loads(cleaned, strict=False)

            jobs = self._parse_api_response(data)
            
        finally:
            await browser_page.close()
        
        return jobs
    
    async def _fetch_api_via_httpx(
        self,
        url: str,
        params: Dict[str, Any],
        api_config: Dict[str, Any],
    ) -> List[JobItem]:
        """使用 httpx 直接请求 JSON API（无需浏览器，速度快）。"""
        headers = dict(api_config.get("headers", {}))
        headers.setdefault("User-Agent", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")
        headers.setdefault("Accept", "application/json")
        
        timeout_s = self.config.timeout / 1000  # ms -> s
        request_params = params or {}
        if api_config.get("source_type") == "51job_coapi":
            request_params = self._build_51job_coapi_params(
                request_params,
                int(api_config.get("key_index", 7) or 7),
            )
        if api_config.get("source_type") == "requests_json_multi":
            collected_items = []
            item_data_path = api_config.get("item_data_path") or api_config.get("data_path", "")
            request_urls = api_config.get("urls") or []
            if not request_urls and url:
                request_urls = [url]
            for request_entry in request_urls:
                current_params = params or {}
                if isinstance(request_entry, dict):
                    request_url = request_entry.get("url") or url
                    current_params = request_entry.get("params", current_params)
                else:
                    request_url = str(request_entry)
                try:
                    method = api_config.get("method", "GET").upper()
                    if method == "POST":
                        if api_config.get("body_format") == "form":
                            resp = requests.post(
                                request_url,
                                data=current_params or None,
                                headers=headers,
                                timeout=timeout_s,
                            )
                        elif api_config.get("body_format") == "multipart_form":
                            resp = requests.post(
                                request_url,
                                files={
                                    key: (None, value)
                                    for key, value in (current_params or {}).items()
                                },
                                headers=headers,
                                timeout=timeout_s,
                            )
                        else:
                            resp = requests.post(
                                request_url,
                                json=current_params or None,
                                headers=headers,
                                timeout=timeout_s,
                            )
                    else:
                        resp = requests.get(
                            request_url,
                            params=current_params or None,
                            headers=headers,
                            timeout=timeout_s,
                        )
                    resp.raise_for_status()
                    response_data = resp.json()
                except Exception as exc:
                    logger.debug(
                        f"[{self.config.company_name}] requests multi API item failed: "
                        f"{request_url[:100]} | {exc!r}"
                    )
                    continue
                items = self._get_json_path(response_data, item_data_path) if item_data_path else response_data
                if isinstance(items, list):
                    collected_items.extend(items)
                elif items:
                    collected_items.append(items)
            jobs = self._parse_api_response({"items": collected_items})
            logger.debug(
                f"[{self.config.company_name}] requests multi API: {len(jobs)} jobs from {len(request_urls)} urls"
            )
            return jobs
        if api_config.get("source_type") == "requests_json":
            method = api_config.get("method", "GET").upper()
            if method == "POST":
                if api_config.get("body_format") == "form":
                    resp = requests.post(
                        url,
                        data=request_params or None,
                        headers=headers,
                        timeout=timeout_s,
                    )
                elif api_config.get("body_format") == "multipart_form":
                    resp = requests.post(
                        url,
                        files={
                            key: (None, value)
                            for key, value in (request_params or {}).items()
                        },
                        headers=headers,
                        timeout=timeout_s,
                    )
                else:
                    resp = requests.post(
                        url,
                        json=request_params or None,
                        headers=headers,
                        timeout=timeout_s,
                    )
            else:
                resp = requests.get(
                    url,
                    params=request_params or None,
                    headers=headers,
                    timeout=timeout_s,
                )
            resp.raise_for_status()
            data = resp.json()
            jobs = self._parse_api_response(data)
            if jobs and api_config.get("detail_api"):
                jobs = await self._enrich_api_jobs_with_detail_api(jobs, data, api_config)
            logger.debug(
                f"[{self.config.company_name}] requests API: {len(jobs)} jobs from {url}"
            )
            return jobs
        if api_config.get("source_type") == "successfactors_jobs":
            jobs = await self._fetch_successfactors_jobs(url, request_params, api_config)
            logger.debug(
                f"[{self.config.company_name}] SuccessFactors API: {len(jobs)} jobs from {url}"
            )
            return jobs
        async with httpx.AsyncClient(
            verify=False, timeout=timeout_s, follow_redirects=True
        ) as client:
            method = api_config.get("method", "GET").upper()
            if method == "POST":
                if api_config.get("body_format") == "form":
                    resp = await client.post(url, data=request_params, headers=headers)
                else:
                    resp = await client.post(url, json=request_params, headers=headers)
            else:
                resp = await client.get(url, params=request_params or None, headers=headers)
            resp.raise_for_status()
            if api_config.get("encoding"):
                resp.encoding = str(api_config.get("encoding"))

            if api_config.get("source_type") == "html_js_var":
                data = self._extract_js_var_json(resp.text, str(api_config.get("var_name", "")))
                if api_config.get("flatten_grouped_items"):
                    data_path = api_config.get("data_path", "")
                    groups = self._get_json_path(data, data_path) if data_path else data
                    flattened = []
                    if isinstance(groups, list):
                        for group in groups:
                            if isinstance(group, list) and len(group) >= 2 and isinstance(group[1], list):
                                for item in group[1]:
                                    if isinstance(item, dict):
                                        item.setdefault("_group", group[0])
                                        flattened.append(item)
                    data = {"department": flattened}
            elif api_config.get("source_type") == "html_input_value":
                input_id = str(api_config.get("input_id", ""))
                soup = BeautifulSoup(resp.text, "html.parser")
                input_tag = soup.find("input", {"id": input_id}) if input_id else None
                raw_value = input_tag.get("value") if input_tag else ""
                data = json.loads(html.unescape(raw_value or "[]"))
            elif api_config.get("source_type") == "html_entity_json":
                data = self._extract_html_entity_json(resp.text, str(api_config.get("json_key", "")))
            elif api_config.get("source_type") == "html_js_object":
                data = self._extract_html_js_object(resp.text, api_config)
            elif api_config.get("source_type") == "html_astro_props":
                data = self._extract_astro_props(resp.text, api_config)
            elif api_config.get("source_type") == "html_json_ld":
                data = {"items": self._extract_json_ld_job_postings(resp.text)}
            elif api_config.get("source_type") in {"jsonp", "51job_coapi"}:
                text = resp.text.strip()
                start = text.find("(")
                end = text.rfind(")")
                if start < 0 or end <= start:
                    raise json.JSONDecodeError("Invalid JSONP response", text, 0)
                data = json.loads(text[start + 1:end])
            elif api_config.get("source_type") == "rss_xml":
                data = self._parse_rss_xml(resp.content)
            else:
                data = resp.json()
        
            jobs = self._parse_api_response(data)
            if jobs and api_config.get("detail_api"):
                jobs = await self._enrich_api_jobs_with_detail_api(jobs, data, api_config, client=client)
        logger.debug(
            f"[{self.config.company_name}] httpx API: {len(jobs)} jobs from {url}"
        )
        return jobs

    async def _fetch_successfactors_jobs(
        self,
        url: str,
        params: Dict[str, Any],
        api_config: Dict[str, Any],
    ) -> List[JobItem]:
        """Fetch jobs from the SuccessFactors RMK React widget API."""
        timeout_s = self.config.timeout / 1000
        headers = {
            "User-Agent": (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
            ),
            "Accept": "application/json,text/plain,*/*",
            "Accept-Language": "en-US,en;q=0.9",
        }
        headers.update(api_config.get("headers", {}) or {})
        page_headers = dict(headers)
        page_headers["Accept"] = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
        career_url = str(api_config.get("career_url") or self.config.career_url)

        async with httpx.AsyncClient(
            verify=False,
            timeout=timeout_s,
            follow_redirects=True,
            headers=headers,
        ) as client:
            page_response = await client.get(career_url, headers=page_headers)
            page_response.raise_for_status()
            token_match = re.search(r'CSRFToken\s*=\s*"([^"]+)"', page_response.text)
            token = token_match.group(1) if token_match else str(api_config.get("csrf_token") or "")
            post_headers = dict(headers)
            post_headers["Content-Type"] = "application/json"
            if token:
                post_headers["X-CSRF-Token"] = token

            body = {
                "locale": str(api_config.get("locale") or "en_US"),
                "pageNumber": int(api_config.get("page_number", 0) or 0),
                "sortBy": "",
                "keywords": "",
                "location": api_config.get("location", ""),
                "facetFilters": {},
                "brand": "",
                "skills": [],
                "categoryId": 0,
                "alertId": "",
                "rcmCandidateId": "",
            }
            body.update(params or {})
            response = await client.post(url, json=body, headers=post_headers)
            response.raise_for_status()
            data = response.json()

        raw_items = data.get("jobSearchResult") if isinstance(data, dict) else []
        normalized_items = []
        if isinstance(raw_items, list):
            for item in raw_items:
                if not isinstance(item, dict):
                    continue
                response_item = item.get("response")
                if isinstance(response_item, dict):
                    normalized = dict(response_item)
                    if "brandUrl" not in normalized and item.get("brandUrl"):
                        normalized["brandUrl"] = item.get("brandUrl")
                    normalized_items.append(normalized)
                else:
                    normalized_items.append(item)
        return self._parse_api_response({"jobs": normalized_items})

    def _extract_html_entity_json(self, text: str, json_key: str) -> Dict[str, Any]:
        """Extract a JSON object/array embedded in HTML with entities like &#34;."""
        decoded = html.unescape(text or "")
        key = f'"{json_key}"'
        key_index = decoded.find(key)
        if not json_key or key_index < 0:
            return {}
        colon_index = decoded.find(":", key_index + len(key))
        if colon_index < 0:
            return {}
        value_start = colon_index + 1
        while value_start < len(decoded) and decoded[value_start].isspace():
            value_start += 1
        if value_start >= len(decoded) or decoded[value_start] not in "[{":
            return {}
        decoder = json.JSONDecoder()
        value, _ = decoder.raw_decode(decoded[value_start:])
        return {json_key: value}

    def _extract_json_ld_job_postings(self, text: str) -> List[Dict[str, Any]]:
        soup = BeautifulSoup(text or "", "html.parser")
        jobs: List[Dict[str, Any]] = []

        def _iter_items(value: Any):
            if isinstance(value, list):
                for item in value:
                    yield from _iter_items(item)
            elif isinstance(value, dict):
                graph = value.get("@graph")
                if isinstance(graph, list):
                    yield from _iter_items(graph)
                yield value

        for script in soup.find_all("script", {"type": "application/ld+json"}):
            raw = script.string or script.get_text() or ""
            if not raw.strip():
                continue
            try:
                parsed = json.loads(raw, strict=False)
            except json.JSONDecodeError:
                continue
            for item in _iter_items(parsed):
                if not isinstance(item, dict):
                    continue
                item_type = item.get("@type")
                if item_type == "JobPosting" or (
                    isinstance(item_type, list) and "JobPosting" in item_type
                ):
                    jobs.append(item)
        return jobs

    def _extract_json_ld_job_posting(self, text: str) -> Dict[str, Any]:
        jobs = self._extract_json_ld_job_postings(text)
        return jobs[0] if jobs else {}

    def _extract_html_js_object(self, text: str, api_config: Dict[str, Any]) -> Dict[str, Any]:
        """Extract a simple JS object/array from SSR HTML by a marker like currentPage:."""
        marker = str(api_config.get("marker") or "")
        json_key = str(api_config.get("json_key") or "data")
        if not marker:
            return {}
        raw_value = self._extract_balanced_js_value(text or "", marker)
        if not raw_value:
            return {}
        return {json_key: self._parse_simple_js_value(raw_value)}

    def _extract_balanced_js_value(self, text: str, marker: str) -> str:
        marker_index = text.find(marker)
        if marker_index < 0:
            return ""
        value_start = marker_index + len(marker)
        while value_start < len(text) and text[value_start].isspace():
            value_start += 1
        if value_start >= len(text) or text[value_start] not in "[{":
            return ""

        opener = text[value_start]
        closer = "]" if opener == "[" else "}"
        depth = 0
        in_string = False
        quote_char = ""
        escaped = False

        for index in range(value_start, len(text)):
            char = text[index]
            if in_string:
                if escaped:
                    escaped = False
                elif char == "\\":
                    escaped = True
                elif char == quote_char:
                    in_string = False
                continue

            if char in ("'", '"'):
                in_string = True
                quote_char = char
            elif char == opener:
                depth += 1
            elif char == closer:
                depth -= 1
                if depth == 0:
                    return text[value_start:index + 1]
        return ""

    def _parse_simple_js_value(self, raw_value: str) -> Any:
        json_like = re.sub(
            r"([{\[,]\s*)([A-Za-z_$][\w$]*)\s*:",
            lambda match: f'{match.group(1)}"{match.group(2)}":',
            raw_value,
        )
        json_like = re.sub(r"\bundefined\b", "null", json_like)
        json_like = re.sub(r",\s*([}\]])", r"\1", json_like)
        return json.loads(json_like)

    def _parse_rss_xml(self, content: bytes) -> Dict[str, Any]:
        """Convert RSS items into the same dict/list shape as JSON APIs."""
        root = ET.fromstring(content)
        items = []
        for item in root.findall(".//item"):
            parsed: Dict[str, Any] = {}
            for child in item:
                tag = child.tag.split("}", 1)[-1] if "}" in child.tag else child.tag
                key = "content_encoded" if tag == "encoded" else tag
                parsed[key] = child.text or ""
            if parsed:
                items.append(parsed)
        return {"items": items}

    def _extract_astro_props(self, html_text: str, api_config: Dict[str, Any]) -> Any:
        soup = BeautifulSoup(html_text or "", "html.parser")
        selector = str(api_config.get("astro_selector") or "astro-island")
        component = str(api_config.get("component_url_contains") or "")
        island = None
        if component:
            for candidate in soup.find_all("astro-island"):
                if component in str(candidate.get("component-url", "")):
                    island = candidate
                    break
        if not island:
            island = soup.select_one(selector)
        if not island:
            for candidate in soup.find_all("astro-island"):
                if component and component not in str(candidate.get("component-url", "")):
                    continue
                island = candidate
                break
        if not island:
            return {}
        raw_props = island.get("props") or "{}"
        props = json.loads(html.unescape(raw_props))

        def normalize(value: Any) -> Any:
            if isinstance(value, list) and len(value) == 2 and isinstance(value[0], int):
                tag, payload = value
                if tag == 0:
                    return normalize(payload)
                if tag == 1 and isinstance(payload, list):
                    return [normalize(item) for item in payload]
                return normalize(payload)
            if isinstance(value, dict):
                return {key: normalize(item) for key, item in value.items()}
            if isinstance(value, list):
                return [normalize(item) for item in value]
            return value

        return normalize(props)

    def _extract_js_var_json(self, html_text: str, var_name: str) -> Any:
        if not html_text or not var_name:
            return {}

        markers = []
        if "window." in var_name:
            markers.append(var_name)
            markers.append(var_name.replace("window.", ""))
        else:
            markers.append(f"window.{var_name}")
            markers.append(var_name)

        idx = -1
        for marker in markers:
            idx = html_text.find(marker)
            if idx >= 0:
                break
        if idx < 0:
            return {}

        object_start = html_text.find("{", idx)
        array_start = html_text.find("[", idx)
        starts = [pos for pos in (object_start, array_start) if pos >= 0]
        if not starts:
            return {}
        json_start = min(starts)
        stack = []
        i = json_start
        while i < len(html_text):
            char = html_text[i]
            if char in ('"', "'"):
                quote = char
                i += 1
                while i < len(html_text) and html_text[i] != quote:
                    if html_text[i] == "\\":
                        i += 1
                    i += 1
            elif char in "{[":
                stack.append("}" if char == "{" else "]")
            elif char in "}]":
                if not stack or stack[-1] != char:
                    return {}
                stack.pop()
                if not stack:
                    break
            i += 1

        raw_json = html_text[json_start:i + 1]
        fixed = re.sub(r":undefined([,}\]])", r":null\1", raw_json)
        try:
            return json.loads(fixed)
        except json.JSONDecodeError:
            pythonish = re.sub(r"([{,]\s*)([A-Za-z_]\w*)\s*:", r"\1'\2':", fixed)
            pythonish = re.sub(r":\s*null([,}\]])", r": None\1", pythonish)
            return ast.literal_eval(pythonish)

    async def _enrich_api_jobs_with_detail_api(
        self,
        jobs: List[JobItem],
        response_data: dict,
        api_config: Dict[str, Any],
        client: Optional[httpx.AsyncClient] = None,
    ) -> List[JobItem]:
        """Use an API_JSON detail endpoint to fill missing JD/location fields."""
        detail_api = api_config.get("detail_api") or {}
        data_path = api_config.get("data_path", "")
        items = self._get_json_path(response_data, data_path) if data_path else response_data
        if not isinstance(items, list):
            return jobs

        limit = max(0, int(detail_api.get("limit", getattr(self.config, "detail_enrich_limit", 10)) or 10))
        if limit <= 0:
            return jobs

        headers = dict(detail_api.get("headers") or api_config.get("headers", {}))
        headers.setdefault("User-Agent", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")
        headers.setdefault("Accept", "application/json")
        timeout_s = self.config.timeout / 1000
        method = detail_api.get("method", "GET").upper()
        params_template = detail_api.get("params", {})
        field_mapping = detail_api.get("field_mapping", {})

        owns_client = client is None
        if client is None:
            client = httpx.AsyncClient(verify=False, timeout=timeout_s, follow_redirects=True)
        try:
            for job, item in zip(jobs[:limit], items[:limit]):
                needs_detail = not (
                    (job.description and str(job.description).strip())
                    and (job.job_requirements and str(job.job_requirements).strip())
                    and (job.city and str(job.city).strip())
                )
                if not needs_detail:
                    continue

                params = {}
                for key, mapping in params_template.items():
                    if isinstance(mapping, str) and mapping.startswith("{") and mapping.endswith("}"):
                        params[key] = self._get_mapped_json_value(item, mapping[1:-1], "") or ""
                    else:
                        params[key] = mapping
                request_params = params
                if detail_api.get("source_type") == "51job_coapi":
                    request_params = self._build_51job_coapi_params(
                        request_params,
                        int(detail_api.get("key_index", 7) or 7),
                    )

                try:
                    detail_url = detail_api.get("url", "")
                    if isinstance(detail_url, str) and "{" in detail_url:
                        try:
                            detail_url = detail_url.format(**item)
                        except (KeyError, ValueError):
                            detail_url = detail_api.get("url", "")
                    if method == "POST":
                        if detail_api.get("body_format") == "form":
                            resp = await client.post(detail_url, data=request_params or None, headers=headers)
                        elif detail_api.get("body_format") == "multipart_form":
                            resp = await client.post(detail_url, files={
                                key: (None, value)
                                for key, value in (request_params or {}).items()
                            }, headers=headers)
                        else:
                            resp = await client.post(detail_url, json=request_params or None, headers=headers)
                    else:
                        resp = await client.get(detail_url, params=request_params or None, headers=headers)
                    resp.raise_for_status()
                    try:
                        if detail_api.get("source_type") == "51job_coapi":
                            text = resp.text.strip()
                            start = text.find("(")
                            end = text.rfind(")")
                            if start < 0 or end <= start:
                                raise json.JSONDecodeError("Invalid JSONP response", text, 0)
                            detail_data = json.loads(text[start + 1:end])
                        elif detail_api.get("source_type") == "html_json_ld":
                            detail_data = self._extract_json_ld_job_posting(resp.text)
                        elif detail_api.get("source_type") == "html_js_object":
                            detail_data = self._extract_html_js_object(resp.text, detail_api)
                        else:
                            detail_data = resp.json()
                    except json.JSONDecodeError:
                        # Some legacy endpoints return JSON-like text with raw control
                        # characters inside string values.
                        cleaned = re.sub(r'[\x00-\x08\x0b\x0c\x0e-\x1f]', '', resp.text)
                        detail_data = json.loads(cleaned, strict=False)
                    detail_item = self._get_json_path(detail_data, detail_api.get("data_path", "")) if detail_api.get("data_path") else detail_data
                    if not isinstance(detail_item, dict):
                        continue
                    detail_job = JobItem(
                        title=self._get_mapped_json_value(detail_item, field_mapping.get("title"), "title") or job.title,
                        company=self.config.company_name,
                        url=job.url,
                        source=self.SOURCE_NAME,
                        city=self._get_mapped_json_value(detail_item, field_mapping.get("city"), "city"),
                        company_address=self._get_mapped_json_value(detail_item, field_mapping.get("address"), "address"),
                        description=self._get_mapped_json_value(detail_item, field_mapping.get("description"), "description"),
                        job_requirements=self._get_mapped_json_value(detail_item, field_mapping.get("requirements"), "_skip_"),
                        job_responsibilities=self._get_mapped_json_value(detail_item, field_mapping.get("responsibilities"), "_skip_"),
                        experience_required=self._get_mapped_json_value(detail_item, field_mapping.get("experience"), "experience"),
                        education_required=self._get_mapped_json_value(detail_item, field_mapping.get("education"), "education"),
                    )
                    self._merge_detail_into_job(job, detail_job)
                except Exception as e:
                    logger.debug(f"[{self.config.company_name}] detail_api enrich failed for {job.url[:80]}: {e}")
        finally:
            if owns_client:
                await client.aclose()

        return jobs
    
    def _parse_api_response(self, data: dict) -> List[JobItem]:
        """解析 API 响应"""
        jobs = []
        
        if not self.config.api:
            return jobs
        
        # 获取数据列表
        data_path = self.config.api.get("data_path", "")
        items = self._get_json_path(data, data_path) if data_path else data

        if self.config.api.get("flatten_grouped_items") and isinstance(items, dict):
            flattened_items = []
            nested_path = str(self.config.api.get("group_items_path") or "jobs")
            group_field = str(self.config.api.get("group_field") or "_group")
            for group_name, group_value in items.items():
                group_items = (
                    self._get_json_path(group_value, nested_path)
                    if nested_path and isinstance(group_value, dict)
                    else group_value
                )
                if not isinstance(group_items, list):
                    continue
                for group_item in group_items:
                    if isinstance(group_item, dict):
                        group_item.setdefault(group_field, group_name)
                        flattened_items.append(group_item)
            items = flattened_items
        
        if not isinstance(items, list):
            items = [items] if items else []
        
        field_mapping = self.config.api.get("field_mapping", {})
        url_template = self.config.api.get("url_template", "")
        exclude_status_values = {
            str(value).lower()
            for value in self.config.api.get("exclude_status_values", [])
        }
        status_field = self.config.api.get("status_field", "status")
        required_source_fields = self.config.api.get("required_source_fields", [])
        required_any_source_fields = self.config.api.get("required_any_source_fields", [])
        min_combined_jd_length = int(self.config.api.get("min_combined_jd_length", 0) or 0)
        combined_jd_fields = self.config.api.get("combined_jd_fields", ["description", "requirements", "responsibilities"])
        include_field_values = self.config.api.get("include_field_values", {})
        
        for item in items:
            try:
                if exclude_status_values and isinstance(item, dict):
                    status_value = self._get_json_path(item, status_field) if status_field else None
                    if str(status_value or "").lower() in exclude_status_values:
                        continue
                if required_source_fields and isinstance(item, dict):
                    if any(not self._get_mapped_json_value(item, path, "") for path in required_source_fields):
                        continue
                if required_any_source_fields and isinstance(item, dict):
                    if not any(self._get_mapped_json_value(item, path, "") for path in required_any_source_fields):
                        continue
                if min_combined_jd_length and isinstance(item, dict):
                    combined_jd = "\n".join(
                        str(self._get_mapped_json_value(item, path, "") or "").strip()
                        for path in combined_jd_fields
                    ).strip()
                    if len(combined_jd) < min_combined_jd_length:
                        continue
                if include_field_values and isinstance(item, dict):
                    include_item = True
                    for path, allowed_values in include_field_values.items():
                        value = str(self._get_mapped_json_value(item, path, "") or "")
                        allowed = {str(v) for v in allowed_values}
                        if value not in allowed:
                            include_item = False
                            break
                    if not include_item:
                        continue
                # 构建 URL：优先从 field_mapping 取，否则用 url_template
                job_url = ""
                if "url" in field_mapping:
                    job_url = self._get_json_path(item, field_mapping["url"]) or ""
                if not job_url and url_template:
                    try:
                        job_url = url_template.format(**item)
                    except (KeyError, ValueError):
                        job_url = ""
                if isinstance(job_url, str) and job_url and not job_url.startswith("http"):
                    url_prefix = str(self.config.api.get("url_prefix") or self.config.career_url)
                    job_url = urljoin(url_prefix, job_url)
                
                job = JobItem(
                    title=self._get_mapped_json_value(item, field_mapping.get("title"), "title") or "Unknown",
                    company=self.config.company_name,
                    url=job_url,
                    source=self.SOURCE_NAME,
                    city=self._get_mapped_json_value(item, field_mapping.get("city"), "city"),
                    company_address=self._get_mapped_json_value(item, field_mapping.get("address"), "address"),
                    salary_raw=self._get_mapped_json_value(item, field_mapping.get("salary"), "salary"),
                    description=self._get_mapped_json_value(item, field_mapping.get("description"), "description"),
                    job_requirements=self._get_mapped_json_value(item, field_mapping.get("requirements"), "_skip_"),
                    job_responsibilities=self._get_mapped_json_value(item, field_mapping.get("responsibilities"), "_skip_"),
                    experience_required=self._get_mapped_json_value(item, field_mapping.get("experience"), "experience"),
                    education_required=self._get_mapped_json_value(item, field_mapping.get("education"), "education"),
                    company_industry=self.config.company_industry,
                    company_size=self.config.company_size,
                )

                if not (job.city and str(job.city).strip()) and isinstance(item, dict):
                    city_regex = self.config.api.get("city_regex")
                    city_regex_source = self.config.api.get("city_regex_source")
                    if city_regex and city_regex_source:
                        source_text = str(self._get_mapped_json_value(item, city_regex_source, "") or "")
                        city_match = re.search(city_regex, source_text)
                        if city_match:
                            job.city = next((g for g in city_match.groups() if g), city_match.group(0))

                if self.config.default_location and not (job.city or job.cities or job.company_address):
                    job.city = self.config.default_location
                    job.company_address = self.config.default_location

                if self.config.exclude_title_patterns and any(
                    re.search(pattern, job.title) for pattern in self.config.exclude_title_patterns
                ):
                    logger.debug(f"[{self.config.company_name}] 按配置过滤 API 职位标题: {job.title}")
                    continue
                self._clean_job_text_fields(job)
                
                # 解析薪资
                if job.salary_raw:
                    job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)
                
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
        browser_page = None
        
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
                    page_value = self._get_pagination_param_value(page)
                    separator = "&" if "?" in url else "?"
                    url = f"{url}{separator}{param_name}={page_value}"
                elif pag_type == "path":
                    url = f"{url}/{page}"
            
            logger.debug(f"[{self.config.company_name}] Fetching: {url}")

            if self.config.prefer_http_list:
                request_headers = {
                    "User-Agent": (
                        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
                    ),
                    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                }
                html_text = ""
                try:
                    async with httpx.AsyncClient(verify=False, timeout=self.config.timeout / 1000, follow_redirects=True) as client:
                        response = await client.get(url, headers=request_headers)
                        response.raise_for_status()
                    html_text = response.text
                except Exception as exc:
                    logger.debug(
                        f"[{self.config.company_name}] HTTP list fetch via httpx failed, trying requests: "
                        f"{url[:100]} | {exc}"
                    )
                    try:
                        fallback_response = requests.get(
                            url,
                            headers=request_headers,
                            timeout=min(max(self.config.timeout / 1000, 10), 25),
                            allow_redirects=True,
                            verify=False,
                        )
                        fallback_response.raise_for_status()
                        html_text = fallback_response.text
                    except Exception as fallback_exc:
                        logger.debug(
                            f"[{self.config.company_name}] HTTP list fetch via requests failed, "
                            f"falling back to browser: {url[:100]} | {fallback_exc}"
                        )
                if html_text:
                    soup = BeautifulSoup(html_text, "html.parser")
                    return self._parse_job_list(soup)

            browser_page = await self._get_page()
            
            # 捕获API响应，用于SPA URL解析（在goto之前设置，才能捕获页面加载时的请求）
            self._captured_api_responses = []
            self._captured_ssr_html = None  # 捕获主页面 HTML 响应（用于 SSR 数据提取）
            if self.config.page_type == PageType.SPA:
                async def _on_api_response(response):
                    try:
                        ct = response.headers.get('content-type', '')
                        resp_url = response.url
                        if response.status == 200:
                            # 捕获主页面 HTML（用于 SSR 数据提取）
                            if 'html' in ct and self.config.ssr_data_config and self._captured_ssr_html is None:
                                try:
                                    self._captured_ssr_html = await response.text()
                                    logger.debug(f"[{self.config.company_name}] 捕获 SSR HTML: {len(self._captured_ssr_html)} bytes")
                                except:
                                    pass
                            # 捕获 JSON API 响应
                            captured_count = len(self._captured_api_responses)
                            if self._should_capture_api_response(
                                response_url=resp_url,
                                content_type=ct,
                                captured_count=captured_count,
                                content_length=response.headers.get('content-length'),
                            ):
                                body = await response.json()
                                if isinstance(body, (dict, list)):
                                    self._captured_api_responses.append({'url': resp_url, 'data': body})
                    except:
                        pass
                browser_page.on('response', _on_api_response)

            # ---- SPA 翻页优化：route 拦截修改 API 页码参数 ----
            # 许多 SPA 不会从浏览器 URL 的 pageIndex 参数读取页码，
            # API 请求始终发 pageIndex=1。通过拦截修改 API 请求实现翻页。
            if self.config.page_type == PageType.SPA and page > 1:
                _spa_api_url = getattr(self, '_spa_job_api_url', None)
                if _spa_api_url:
                    _spa_api_path = urlparse(_spa_api_url).path
                    _target_page = page
                    _page_re = self._SPA_PAGE_PARAM_RE

                    async def _rewrite_spa_page_param(route):
                        req_url = route.request.url
                        # 只修改与已识别的职位 API 同路径的请求
                        if urlparse(req_url).path == _spa_api_path:
                            m = _page_re.search(req_url)
                            if m:
                                new_url = req_url[:m.start(2)] + str(_target_page) + req_url[m.end(2):]
                                await route.continue_(url=new_url)
                                return
                        await route.continue_()

                    await browser_page.route('**/*', _rewrite_spa_page_param)
                    logger.debug(
                        f"[{self.config.company_name}] SPA 翻页: route 拦截已启用 (page={page})"
                    )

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
                    # 支持 {__PAGE__} 占位符，用于动态注入当前页码
                    # 典型用例：快手 custom_js 中的 pageNum: {__PAGE__}
                    js_code = self.config.custom_js
                    if '{__PAGE__}' in js_code:
                        js_code = js_code.replace('{__PAGE__}', str(page))
                    
                    logger.debug(f"[{self.config.company_name}] Executing custom JS (page={page})")
                    
                    # 监听浏览器控制台输出
                    def handle_console(msg):
                        logger.info(f"[Browser Console] {msg.text}")
                    
                    browser_page.on('console', handle_console)
                    
                    # Playwright Python 的 page.evaluate 不支持 timeout 参数（会抛 unexpected keyword argument）
                    # 用 asyncio.wait_for 做超时控制
                    await asyncio.wait_for(
                        browser_page.evaluate(js_code),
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
            
            # SPA 提前检查：如果 API 拦截已经拿到数据，直接返回，跳过 page.content() 和所有 HTML 解析
            # 这是最常见的成功路径（阿里系 SPA 站点的数据都通过 API JSON 加载）
            if self.config.page_type == PageType.SPA and getattr(self, '_captured_api_responses', None):
                early_jobs = self._jobs_from_api_responses()
                if early_jobs and not self.config.prefer_html_parse:
                    logger.info(
                        f"[{self.config.company_name}] API 拦截提前命中 {len(early_jobs)} 个职位，跳过 HTML 解析"
                    )
                    jobs = early_jobs
                    # 仍然需要打标签和推断经验，跳到 finally 前的标签处理
                    # 先处理 resolved URL 的 tags
                    resolved = self._resolve_list_entry_urls(url)
                    if resolved:
                        _, default_tags = resolved[0]
                        if default_tags:
                            for j in jobs:
                                for t in default_tags:
                                    if t and t not in j.tags:
                                        j.tags.append(t)
                                if not j.experience_required:
                                    inferred = self._infer_experience_from_context(
                                        url=url, tags=j.tags,
                                    )
                                    if inferred:
                                        j.experience_required = inferred
                    for j in jobs:
                        if not j.experience_required and j.description:
                            extracted = self._extract_experience_from_text(j.description)
                            if extracted:
                                j.experience_required = extracted
                    return jobs
                if early_jobs and self.config.prefer_html_parse:
                    logger.info(
                        f"[{self.config.company_name}] API 已命中 {len(early_jobs)} 个职位，但按配置继续走 HTML 解析补字段"
                    )

            # 获取页面内容（带超时保护，防止页面导航时无限阻塞）
            content = None
            soup = None
            try:
                content = await asyncio.wait_for(
                    browser_page.content(),
                    timeout=30,
                )
                soup = BeautifulSoup(content, 'html.parser')
            except (asyncio.TimeoutError, Exception) as _content_err:
                logger.warning(
                    f"[{self.config.company_name}] page.content() 超时或失败: {_content_err}"
                )
                # content 获取失败，尝试 API fallback
                if self.config.page_type == PageType.SPA and getattr(self, '_captured_api_responses', None):
                    api_jobs = self._jobs_from_api_responses()
                    if api_jobs:
                        logger.info(
                            f"[{self.config.company_name}] content() 失败但 API 拦截有 {len(api_jobs)} 个职位"
                        )
                        jobs = api_jobs
                        return jobs
                # 没有 API 数据也没有 content，直接返回空
                if content is None:
                    return jobs

            # 智能入口解析：部分站点的 career_url 是"入口/首页"，真正职位列表在子链接（如 careers.aliyun.com/campus/home -> /campus/position-list）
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

                        # 提前检查 API 拦截数据
                        if self.config.page_type == PageType.SPA and getattr(self, '_captured_api_responses', None):
                            _api_jobs = self._jobs_from_api_responses()
                            if _api_jobs:
                                jobs = _api_jobs
                                default_tags = candidate_tags
                                break

                        content = await asyncio.wait_for(
                            browser_page.content(), timeout=30,
                        )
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
            
            # SPA 应用: CSS选择器可能无法匹配哈希类名，先尝试 SSR HTML 数据提取，再尝试 API 响应
            if not jobs and self.config.page_type == PageType.SPA and self.config.ssr_data_config:
                logger.debug(f"[{self.config.company_name}] CSS选择器未匹配，尝试 SSR HTML 数据提取")
                jobs = self._jobs_from_ssr_html()

            if not jobs and self.config.page_type == PageType.SPA:
                logger.debug(f"[{self.config.company_name}] CSS选择器未匹配，API响应回退")
                jobs = self._jobs_from_api_responses()

            # 🔍 如果仍然为空，尝试点击方式获取URL
            if not jobs and self.config.page_type == PageType.SPA:
                logger.info(f"[{self.config.company_name}] API回退也未找到，尝试使用点击方式获取")
                jobs = await self._fetch_jobs_by_clicking(browser_page)

            # SPA应用：如果CSS解析出了职位但大量缺少URL，尝试用API数据补充或点击导航获取
            # 注意：_parse_job_list 中的「所有URL相同」检测会主动清除URL，
            # 使此处的 70% 阈值命中，从而触发 Playwright 点击补充流程。
            if jobs and self.config.page_type == PageType.SPA:
                jobs_missing_url_indices = [i for i, j in enumerate(jobs) if not j.url]
                if len(jobs_missing_url_indices) >= len(jobs) * 0.7:
                    logger.info(
                        f"[{self.config.company_name}] {len(jobs_missing_url_indices)}/{len(jobs)}个职位缺少URL，"
                        f"尝试从API响应和点击导航补充..."
                    )

                    # 🔧 快速路径：Playwright 直接提取 href + hash-routing 构造
                    # 对于 Moka 等 hash-routing SPA，通过 Playwright 直接读取活 DOM
                    # 中的 href 属性，避免 BS4 解析与浏览器 DOM 不一致的问题。
                    _pw_resolved = False
                    if '#/' in self.config.career_url:
                        try:
                            _sel = self.config.job_item_selector.split(',')[0].strip()
                            _pw_hrefs = await browser_page.evaluate("""
                                (selector) => {
                                    const items = document.querySelectorAll(selector);
                                    return Array.from(items).map(el => {
                                        // 获取原始 href 属性值（非解析后的绝对 URL）
                                        const rawHref = el.getAttribute('href') || '';
                                        // 也检查 data 属性中的 job ID
                                        const dataId = el.dataset.jobId || el.dataset.id || '';
                                        const text = (el.innerText || el.textContent || '').trim();
                                        return { href: rawHref, dataId: dataId, text: text };
                                    });
                                }
                            """, _sel)

                            if _pw_hrefs:
                                _base = self.config.career_url.split('#')[0]
                                _resolved_count = 0
                                # 调试：打印前3个 href 样本
                                for _si, _h in enumerate(_pw_hrefs[:3]):
                                    logger.info(
                                        f"[{self.config.company_name}] Playwright href 样本 #{_si+1}: "
                                        f"href={_h['href']!r} dataId={_h['dataId']!r}"
                                    )

                                for _pi, _ph in enumerate(_pw_hrefs):
                                    if _pi >= len(jobs):
                                        break
                                    if jobs[_pi].url:
                                        continue
                                    # 尝试从 href 中提取 job ID
                                    _raw = _ph['href']
                                    _jid = None
                                    _jid_m = re.search(r'/job/([a-zA-Z0-9_-]{4,})', _raw)
                                    if _jid_m:
                                        _jid = _jid_m.group(1)
                                    elif _ph['dataId']:
                                        _jid = _ph['dataId']
                                    if _jid:
                                        jobs[_pi].url = f"{_base}#/job/{_jid}"
                                        _resolved_count += 1

                                    if not jobs[_pi].city and _ph.get('text'):
                                        _city_m = re.search(r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)', _ph['text'])
                                        if _city_m:
                                            jobs[_pi].city = _city_m.group(1)

                                if _resolved_count:
                                    logger.info(
                                        f"[{self.config.company_name}] Playwright + hash-routing "
                                        f"构造了 {_resolved_count} 个唯一URL"
                                    )
                                    # 重新计算缺少 URL 的索引
                                    jobs_missing_url_indices = [
                                        i for i, j in enumerate(jobs) if not j.url
                                    ]
                                    if len(jobs_missing_url_indices) < len(jobs) * 0.7:
                                        _pw_resolved = True
                        except Exception as _pw_err:
                            logger.debug(
                                f"[{self.config.company_name}] Playwright href 提取失败: {_pw_err}"
                            )

                    # 如果 Playwright 快速路径已解决大部分 URL，跳过后续慢速回退
                    if not _pw_resolved:
                        api_jobs = self._jobs_from_api_responses()
                        if api_jobs and len(api_jobs) >= len(jobs) * 0.5:
                            api_url_count = sum(1 for j in api_jobs if j.url)
                            if api_url_count >= len(api_jobs) * 0.3:
                                # API数据含有效URL（如阿里系）→ 直接使用
                                logger.info(
                                    f"[{self.config.company_name}] API响应包含 {len(api_jobs)} 个职位"
                                    f"（{api_url_count}个含URL），使用API数据"
                                )
                                jobs = self._merge_jobs_by_title(api_jobs, jobs)
                            else:
                                # API有数据但缺URL → 用API数据（更完整）+ 点击发现URL
                                logger.info(
                                    f"[{self.config.company_name}] API响应包含 {len(api_jobs)} 个职位"
                                    f"（缺URL），使用API数据 + 点击发现URL"
                                )
                                jobs = self._merge_jobs_by_title(api_jobs, jobs)
                                selector = self.config.job_item_selector.split(',')[0].strip()
                                api_missing = [i for i, j in enumerate(jobs) if not j.url]
                                await self._resolve_urls_by_click_navigation(
                                    browser_page, selector, jobs, api_missing
                                )
                        else:
                            # API数据不可用，使用点击导航逐个获取URL
                            selector = self.config.job_item_selector.split(',')[0].strip()
                            await self._resolve_urls_by_click_navigation(
                                browser_page, selector, jobs, jobs_missing_url_indices
                            )

                # 无论 URL 是否已补齐，只要还有城市缺失，就尝试从 Playwright 活 DOM 按标题补 city
                jobs_missing_city_indices = [i for i, j in enumerate(jobs) if not j.city]
                if jobs_missing_city_indices and '#/' in self.config.career_url:
                    try:
                        _sel = self.config.job_item_selector.split(',')[0].strip()
                        _pw_cards = await browser_page.evaluate("""
                            (selector) => {
                                const items = document.querySelectorAll(selector);
                                return Array.from(items).map(el => ({
                                    text: (el.innerText || el.textContent || '').trim()
                                }));
                            }
                        """, _sel)
                        if _pw_cards:
                            _city_by_title = {}
                            for _card in _pw_cards:
                                _text = _card.get('text') or ''
                                _lines = [s.strip() for s in _text.split('\n') if s and s.strip()]
                                if not _lines:
                                    continue
                                _title = next((ln for ln in _lines if len(ln) >= 3 and '发布于' not in ln and ln != '急'), None)
                                _city_m = re.search(r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)', _text)
                                if _title and _city_m:
                                    _city_by_title[self._normalize_job_title_for_merge(_title)] = _city_m.group(1)
                            _city_filled = 0
                            for _job in jobs:
                                if _job.city:
                                    continue
                                _city = _city_by_title.get(self._normalize_job_title_for_merge(_job.title))
                                if _city:
                                    _job.city = _city
                                    _city_filled += 1
                            if _city_filled:
                                logger.info(
                                    f"[{self.config.company_name}] Playwright 活DOM按标题补齐了 {_city_filled} 个城市字段"
                                )
                    except Exception as _pw_city_err:
                        logger.debug(
                            f"[{self.config.company_name}] Playwright 城市补全失败: {_pw_city_err}"
                        )

            # 给职位打默认标签（如 校招/社招/实习）并推断经验要求
            for j in jobs:
                # 从 JD 文本中提取具体经验年份
                if not j.experience_required and j.description:
                    extracted = self._extract_experience_from_text(j.description)
                    if extracted:
                        j.experience_required = extracted

            if resolved:
                _, default_tags = resolved[0]
                if default_tags:
                    for j in jobs:
                        for t in default_tags:
                            if t and t not in j.tags:
                                j.tags.append(t)
                        # 如果经验要求仍为空，从 URL/tags 推断社招/校招
                        if not j.experience_required:
                            inferred = self._infer_experience_from_context(
                                url=url, tags=j.tags,
                            )
                            if inferred:
                                j.experience_required = inferred
            
        except Exception as e:
            logger.error(f"[{self.config.company_name}] Failed to fetch HTML: {e}")
        finally:
            if browser_page is not None:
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

        if not items and self.config.adaptive_selectors_enabled:
            items = find_job_like_cards(container)
            if items:
                logger.info(
                    f"[{self.config.company_name}] Adaptive selectors found {len(items)} likely job items"
                )
        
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
            items_without_valid_url = 0
            
            for item in sample_items:
                has_url = False
                own_href = item.get("href") if hasattr(item, "get") else None
                if own_href and own_href not in ('#', '/#', 'javascript:void(0)', 'javascript:;') \
                        and not str(own_href).lower().startswith('javascript:'):
                    has_url = True
                link = item.find('a')
                if link:
                    href = link.get('href')
                    if href and href not in ('#', '/#', 'javascript:void(0)', 'javascript:;') \
                            and not href.lower().startswith('javascript:'):
                        has_url = True
                # 没有 <a> 标签时，检查 data-* URL 属性
                if not has_url:
                    for attr in ("data-href", "data-url", "data-link", "data-target"):
                        v = item.get(attr)
                        if v and isinstance(v, str) and v.strip():
                            has_url = True
                            break
                if not has_url:
                    items_without_valid_url += 1
            
            # 如果大部分职位项都没有有效的URL来源，判定为需要点击获取
            if items_without_valid_url >= len(sample_items) * 0.7:
                needs_click_for_url = True
                logger.info(f"[{self.config.company_name}] 检测到SPA应用：职位项缺少URL，将使用点击方式获取URL")
        
        # 如果需要点击获取URL，不再直接返回空列表。
        # 继续解析基础字段（title/city/experience 等），后续在 _fetch_from_html 中会根据缺失URL比例
        # 自动调用 API 回退或点击导航补充 URL。
        if needs_click_for_url:
            logger.info(f"[{self.config.company_name}] 职位项缺少 href，改为先提取基础字段，稍后补充 URL")
        
        # 调试：如果找到职位但没有URL，保存HTML用于分析
        debug_no_urls = True
        
        for idx, item in enumerate(items, 1):
            try:
                required_company_patterns = getattr(self.config, "list_item_required_company_patterns", None) or []
                if required_company_patterns:
                    company_el = item.select_one(
                        ".base-search-card__subtitle, .base-main-card__subtitle, "
                        ".main-job-card__company-name, [class*='company']"
                    )
                    company_text = re.sub(
                        r"\s+",
                        " ",
                        company_el.get_text(" ", strip=True) if company_el else "",
                    ).strip()
                    if not any(re.search(pattern, company_text, re.I) for pattern in required_company_patterns):
                        logger.debug(
                            f"[{self.config.company_name}] 按配置过滤职位公司: {company_text[:80]}"
                        )
                        continue

                required_text_patterns = getattr(self.config, "list_item_required_text_patterns", None) or []
                if required_text_patterns:
                    item_text = re.sub(r"\s+", " ", item.get_text(" ", strip=True) or "").strip()
                    if not any(re.search(pattern, item_text, re.I) for pattern in required_text_patterns):
                        logger.debug(
                            f"[{self.config.company_name}] 按配置过滤职位卡片文本: {item_text[:80]}"
                        )
                        continue

                job = self._parse_job_item(item)
                if not job or not job.title:
                    continue
                if self.config.exclude_title_patterns and any(
                    re.search(pattern, job.title) for pattern in self.config.exclude_title_patterns
                ):
                    logger.debug(f"[{self.config.company_name}] 按配置过滤职位标题: {job.title}")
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
        
        # 🔧 检测所有 URL 完全相同的异常情况（Moka 等 SPA 平台的 <a> 标签
        # 可能共享同一 href，导致所有职位 URL 一样）。
        # 遇到此情况时清除 URL，让后续的 _fetch_from_html 走点击导航/Playwright 提取。
        if jobs:
            _urls_with_value = [j.url for j in jobs if j.url]
            _titles_for_duplicated_url = {
                re.sub(r"\s+", " ", str(j.title or "")).strip()
                for j in jobs
                if j.url
            }
            if (
                len(_urls_with_value) > 3
                and len(set(_urls_with_value)) <= 1
                and len(_titles_for_duplicated_url) > 1
            ):
                _dup_url = _urls_with_value[0]
                logger.warning(
                    f"[{self.config.company_name}] 检测到所有 {len(_urls_with_value)} 个职位"
                    f"共享同一 URL: {_dup_url[:80]}... (清除URL，交由后续流程补充)"
                )
                for j in jobs:
                    j.url = ""

        # URL 去重：Moka 等平台会同时渲染普通版和"急"（急招）版职位卡片，
        # 两者共享同一 URL，导致重复。按 URL + title 保留首次出现的职位。
        if jobs:
            seen: set = set()
            unique_jobs: list = []
            for j in jobs:
                # 仅当 URL 和标题都相同时才视为重复（避免误删同URL不同职位）
                dedup_key = (j.url, j.title) if j.url else None
                if dedup_key and dedup_key in seen:
                    logger.debug(f"[{self.config.company_name}] 去重: {j.title} (URL+Title已存在)")
                    continue
                if dedup_key:
                    seen.add(dedup_key)
                unique_jobs.append(j)
            if len(unique_jobs) < len(jobs):
                logger.info(
                    f"[{self.config.company_name}] URL去重: {len(jobs)} -> {len(unique_jobs)}"
                )
                jobs = unique_jobs

        return jobs

    def _normalize_job_title_for_merge(self, title: Optional[str]) -> str:
        return re.sub(r"\s+", "", title or "").strip().lower()

    def _job_title_fragment(self, job_url: str) -> Optional[str]:
        """Return a URL fragment only when it looks like a job title anchor."""
        fragment = unquote(urlparse(job_url).fragment or "").strip()
        if not fragment:
            return None
        if fragment.startswith(("/", "!", "?")):
            return None
        if re.match(r"^(?:job|jobs|position|detail|details|post|opening)[/-]", fragment, re.I):
            return None
        if re.fullmatch(r"[a-zA-Z0-9_-]{8,}", fragment):
            return None
        return fragment

    def _extract_detail_from_fragment_job_item(
        self,
        soup: BeautifulSoup,
        job_url: str,
    ) -> dict:
        """Extract detail from the exact list card addressed by a #title URL.

        Some company sites (for example inline modal/list pages) do not expose a
        separate detail page. Their detail URL is a same-page fragment such as
        /careers/jobs/#AIGC产品经理. In that shape, page-level detail extraction
        would read every job on the list. Prefer the single matching card.
        """
        title_fragment = self._job_title_fragment(job_url)
        if not title_fragment or not self.config.job_item_selector:
            return {}

        expected = self._normalize_job_title_for_merge(title_fragment)
        selectors = [s.strip() for s in self.config.job_item_selector.split(",") if s.strip()]
        for selector in selectors:
            for item in soup.select(selector):
                title_value = ""
                title_selector = self.config.list_fields.get("title")
                if title_selector:
                    if isinstance(title_selector, str):
                        title_selector = FieldSelector(selector=title_selector)
                    title_value = self._extract_field(item, title_selector) or ""
                if not title_value:
                    lines = [
                        line.strip()
                        for line in item.get_text("\n", strip=True).splitlines()
                        if line.strip()
                    ]
                    title_value = lines[0] if lines else ""
                if self._normalize_job_title_for_merge(title_value) != expected:
                    continue

                fields: dict[str, str] = {}
                for field_name, selector_config in self.config.list_fields.items():
                    if field_name == "url":
                        continue
                    if isinstance(selector_config, str):
                        selector_config = FieldSelector(selector=selector_config)
                    value = self._extract_field(item, selector_config)
                    if value:
                        fields[field_name] = value
                if "address" not in fields and fields.get("city"):
                    fields["address"] = fields["city"]
                return fields
        return {}

    def _merge_jobs_by_title(
        self,
        primary_jobs: List[JobItem],
        reference_jobs: List[JobItem],
        fields: tuple[str, ...] = ("city", "experience_required", "education_required", "job_type"),
    ) -> List[JobItem]:
        reference_map = {
            self._normalize_job_title_for_merge(job.title): job
            for job in reference_jobs
            if getattr(job, "title", None)
        }
        for job in primary_jobs:
            ref = reference_map.get(self._normalize_job_title_for_merge(job.title))
            if not ref:
                continue
            for field in fields:
                if not getattr(job, field, None) and getattr(ref, field, None):
                    setattr(job, field, getattr(ref, field))
        return primary_jobs
    
    def _parse_job_item(self, item: BeautifulSoup) -> Optional[JobItem]:
        """解析单个职位项"""
        fields = {}
        
        for field_name, selector_config in self.config.list_fields.items():
            if isinstance(selector_config, str):
                selector_config = FieldSelector(selector=selector_config)
            
            value = self._extract_field(item, selector_config)
            if value:
                fields[field_name] = value

        if self.config.adaptive_selectors_enabled:
            for field_name in ("title", "url", "city", "salary", "experience", "education"):
                if fields.get(field_name):
                    continue
                value = extract_adaptive_field(item, field_name)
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

        raw_text_for_fallback = item.get_text(" ", strip=True) if hasattr(item, 'get_text') else str(item)

        city_value = fields.get("city")
        if isinstance(city_value, str) and city_value:
            _dup_m = re.fullmatch(r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)\1', city_value)
            if _dup_m:
                city_value = _dup_m.group(1)
            fields["city"] = city_value
        if not fields.get("city"):
            _city_matches = re.findall(r'(?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市', raw_text_for_fallback)
            if _city_matches:
                # 取最后一个城市片段，避开前面公司/标签等噪音；重复值自动去重
                fields["city"] = _city_matches[-1]
        if not fields.get("city"):
            _plain_city_match = re.search(
                r'(北京|上海|天津|重庆|深圳|广州|杭州|成都|南京|苏州|武汉|西安|长沙|厦门|郑州|青岛|合肥|无锡|宁波|佛山|东莞|珠海|香港|澳门|台北)'
                r'(?:\s|$|发布于|全职|兼职|实习|正式员工)',
                raw_text_for_fallback,
            )
            if _plain_city_match:
                fields["city"] = _plain_city_match.group(1)
        if not fields.get("city"):
            # 中国英才网等静态专题页常把地点揉进岗位标题里，例如“中山区支行-U培生”。
            _branch_city_match = re.search(
                r'([\u4e00-\u9fa5]{2,}(?:市|区|县|新区|开发区|高新区|自治州|自治县))(?:支行|分行|中心支行|营业部)',
                title,
            )
            if _branch_city_match:
                fields["city"] = _branch_city_match.group(1)
        
        # 🔍 过滤导航元素：这些不是真正的职位
        invalid_titles = [
            "首页", "意向单", "社会招聘", "校园招聘", "实习生招聘", "返回", "登录", "注册",
            "A Star 人才计划", "管培生人才计划", "A Star", "管培生", "人才计划",
            "全部职位", "热门职位", "推荐职位", "最新职位", "查看更多", "更多",
            "工作机会", "走进中兴", "招聘类别", "职位列表", "招贤纳士", "简历投递",
            "了解我们", "个人中心", "我的申请", "我的收藏", "账号设置", "退出登录",
            "招聘动态", "为什么选择中兴", "员工福利", "数字经济筑路者",
            "社会公众登录", "内部员工登录", "Loaded",
            "服务与支持", "解决方案", "了解详情", "产品中心", "新闻中心",
            "热门产品", "开发者社区", "企业文化", "请选择", "企业名录",
            "关于我们", "联系我们", "公司介绍", "隐私政策",
            "您访问的站点出错", "页面已经被移走", "您请求的页面不存在", "您访问的页面不存在",
            "找不到与以下网址对应的网页", "HTTP ERROR 404", "404", "Not Found",
            "net::ERR_CERT_DATE_INVALID", "net::ERR_NAME_NOT_RESOLVED",
            "Home", "Login", "Register", "Back", "All Jobs", "Hot Jobs", "My Profile",
            "SEARCH CAREERS", "Search Careers", "See All Open Roles", "Saved jobs",
            "Clear all", "Options", "Menu", "菜单", "Search Results", "Job Alerts"
        ]
        
        # 完全匹配或包含关键词
        if title in invalid_titles:
            logger.debug(f"[{self.config.company_name}] 过滤导航元素: {title}")
            return None
        if re.search(r"(公司名称|姓名|电话|邮箱|验证码|留言内容)\s*[:：]\s*\*?$", title):
            logger.debug(f"[{self.config.company_name}] 过滤表单字段标题: {title}")
            return None
        page_chrome_pattern = (
            r"(企业名录|招聘动态|为什么选择|员工福利|服务与支持|解决方案|了解详情|"
            r"产品中心|新闻中心|热门产品|开发者社区|企业文化|联系我们|隐私政策|"
            r"版权所有|ICP备案|公众号|扫码|关注我们|公司介绍|关于我们|查看详情|"
            r"SEARCH CAREERS|See All Open Roles|Saved jobs|Clear all|Job Alerts)"
        )
        job_semantic_pattern = (
            r"(工程师|经理|专家|专员|主管|负责人|研究员|开发|运营|销售|产品|"
            r"算法|设计|测试|架构|顾问|实习|校招|社招|岗位职责|任职要求|职位描述|"
            r"Engineer|Manager|Developer|Intern|Analyst|Architect|Scientist|Designer|"
            r"Consultant|Specialist|Associate|Director|Researcher|Product|Software|"
            r"Hardware|Sales|Marketing|Operations|Customer|Executive|Program|Project|"
            r"Finance|Tax|Audit|Advisory|Assurance|Consulting|Risk|AI)"
        )
        combined_text = f"{title} {raw_text_for_fallback}"
        if re.search(page_chrome_pattern, combined_text) and not re.search(job_semantic_pattern, combined_text):
            logger.debug(f"[{self.config.company_name}] 过滤页面导航/介绍元素: {title}")
            return None
        if re.search(r"(汽车|金融|零售|政务|能源|制造|互联网).{0,30}查看详情", title) and not re.search(job_semantic_pattern, title):
            logger.debug(f"[{self.config.company_name}] 过滤行业解决方案卡片: {title}")
            return None
        if re.search(r"(招聘官网|社招$|校招$|校招.*招聘$|校园招聘$|共\d+个职位$|^\d{4}-\d{2}$)", title):
            logger.debug(f"[{self.config.company_name}] 过滤入口/分类标题: {title}")
            return None
        if re.search(r"(菜单|电话|邮箱|地址|在线客服|了解更多|职位搜索|搜索职位)\s*[:：]?$", title, re.I):
            logger.debug(f"[{self.config.company_name}] 过滤站点控件标题: {title}")
            return None
        if re.search(r"[\w.+-]+@[\w.-]+\.\w+|(?:\+?\d[\d -]{7,})", title):
            logger.debug(f"[{self.config.company_name}] 过滤联系方式标题: {title}")
            return None
        if len(title) > 40 and not re.search(job_semantic_pattern, title, re.I):
            logger.debug(f"[{self.config.company_name}] 过滤长段落标题: {title[:60]}")
            return None
        if len(title) > 80:
            logger.debug(f"[{self.config.company_name}] 过滤超长标题: {title[:60]}")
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
            # 0) 检查 item 元素自身的 href 属性（当 job_item_selector 匹配到 <a> 标签时）
            own_href = item.get('href')
            if isinstance(own_href, str) and _is_valid_url(own_href):
                url = own_href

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
            if self.config.url_prefix_template:
                try:
                    url = self.config.url_prefix_template.format(value=url)
                except (KeyError, ValueError):
                    pass
            if url.startswith("#/") and '#/' in self.config.career_url:
                _base = self.config.career_url.split('#')[0]
                url = f"{_base}{url}"
            else:
                url = urljoin(self.config.career_url, url)

        # 🔧 Hash-routing SPA 修正 (Moka 等平台)
        # 当 career_url 使用 hash 路由 (如 ...#/jobs) 且 href 是 path 形式 (如 /path/job/{id})
        # 时，urljoin 会丢掉 hash 部分生成错误的 path-based URL。
        # 此处提取 /job/{id} 中的 ID，重新构造正确的 hash-based detail URL。
        if url and '#/' in self.config.career_url:
            # 从 URL 路径中提取 job ID (UUID / 数字 / 混合)
            _job_id_m = re.search(r'/job/([a-zA-Z0-9_-]{4,})', url)
            if _job_id_m:
                _job_id = _job_id_m.group(1)
                _base = self.config.career_url.split('#')[0]
                _hash_url = f"{_base}#/job/{_job_id}"
                if _hash_url != url:
                    logger.debug(
                        f"[{self.config.company_name}] Hash-route URL 修正: "
                        f"{url[:60]} -> {_hash_url[:60]}"
                    )
                    url = _hash_url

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
            company_address=fields.get("address"),
            experience_required=fields.get("experience"),
            education_required=fields.get("education"),
            job_type=fields.get("job_type", "full-time"),
            company_industry=self.config.company_industry,
            company_size=self.config.company_size,
        )
        
        # 解析薪资
        if job.salary_raw:
            job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)
        
        # 提取技能
        if job.description:
            job.skills = self.extract_skills(job.description)
        
        return job
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """获取职位详情

        增强逻辑（按优先级）:
        1. 使用 detail_fields CSS 选择器提取
        2. 拦截 SPA 详情页 API 响应，从 JSON 中提取
        3. 从渲染后的页面文本中按 "岗位职责/任职要求" 等标题分段提取
        """
        if not self.config.detail_enabled:
            return None

        if getattr(self.config, "detail_prefer_http", False):
            http_detail = await self._fetch_job_detail_via_http(job_url)
            if http_detail:
                return http_detail
        
        browser_page = await self._get_page()
        
        try:
            # ---- SPA 详情页：拦截 API 响应 ----
            _detail_api_responses: list = []
            if self.config.page_type == PageType.SPA:
                async def _on_detail_api_response(response):
                    try:
                        ct = response.headers.get('content-type', '')
                        if response.status == 200 and 'json' in ct:
                            if not any(response.url.endswith(ext) for ext in ('.js', '.css', '.map')):
                                body = await response.json()
                                if isinstance(body, (dict, list)):
                                    _detail_api_responses.append({'url': response.url, 'data': body})
                    except:
                        pass
                browser_page.on('response', _on_detail_api_response)

            # ---- 导航 ----
            if self.config.page_type == PageType.SPA:
                try:
                    await browser_page.goto(job_url, timeout=self.config.timeout, wait_until="networkidle")
                except Exception:
                    try:
                        await browser_page.goto(job_url, timeout=self.config.timeout, wait_until="domcontentloaded")
                    except Exception:
                        pass
            else:
                await browser_page.goto(job_url, timeout=self.config.timeout)
            
            # 等待页面加载
            detail_wait_for = getattr(self.config, "detail_wait_for", None)
            if detail_wait_for:
                try:
                    await browser_page.wait_for_selector(
                        detail_wait_for,
                        timeout=min(self.config.timeout, 5000)  # 详情页等待上限 5s
                    )
                except:
                    pass
            
            detail_wait_time = self.config.detail_wait_time
            if detail_wait_time is None:
                detail_wait_time = min(self.config.wait_time or 1000, 1500)
            await asyncio.sleep(detail_wait_time / 1000 if detail_wait_time else 0.8)
            
            content = await browser_page.content()
            soup = BeautifulSoup(content, 'html.parser')
            
            # ---- 策略 1: detail_fields CSS 选择器 ----
            fields = self._extract_detail_from_fragment_job_item(soup, job_url)
            if fields:
                logger.debug(
                    f"[{self.config.company_name}] fragment 标题命中列表卡片详情: "
                    f"{self._job_title_fragment(job_url)}"
                )
            for field_name, selector_config in self.config.detail_fields.items():
                if isinstance(selector_config, str):
                    selector_config = FieldSelector(selector=selector_config)
                
                value = self._extract_field(soup, selector_config)
                if value and not fields.get(field_name):
                    fields[field_name] = value

            # ---- 策略 1.5: 标准 JSON-LD JobPosting ----
            json_ld_fields = self._extract_detail_from_json_ld(soup)
            if json_ld_fields:
                for k, v in json_ld_fields.items():
                    if k not in fields or not fields[k]:
                        fields[k] = v
            
            # ---- 策略 2: 从拦截的 API JSON 中提取描述 ----
            if not fields.get('description') and _detail_api_responses:
                logger.debug(
                    f"[{self.config.company_name}] 详情页 CSS 未命中，尝试 API 拦截 "
                    f"({len(_detail_api_responses)} 个响应)"
                )
                api_fields = self._extract_detail_from_api_responses(_detail_api_responses)
                if api_fields:
                    logger.debug(
                        f"[{self.config.company_name}] API 拦截命中: {list(api_fields.keys())}"
                    )
                    # API 数据补充到 fields（不覆盖已有值）
                    for k, v in api_fields.items():
                        if k not in fields or not fields[k]:
                            fields[k] = v

            # ---- 策略 3: 从渲染后的页面文本中通用提取 ----
            if not fields.get('description'):
                logger.debug(
                    f"[{self.config.company_name}] API 拦截也未命中，尝试页面文本提取"
                )
                text_fields = self._extract_detail_from_page_text(soup)
                if text_fields:
                    logger.debug(
                        f"[{self.config.company_name}] 页面文本提取命中: {list(text_fields.keys())}"
                    )
                    for k, v in text_fields.items():
                        if k not in fields or not fields[k]:
                            fields[k] = v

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

            if not job.city:
                city_source = "\n".join(
                    part for part in (
                        job.title,
                        job.description,
                        job.job_requirements,
                        job.job_responsibilities,
                    )
                    if part
                )
                city_match = re.search(
                    r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]{2,}(?:市|区|县|新区|开发区|高新区|自治州|自治县))'
                    r'|(北京|上海|天津|重庆|深圳|广州|杭州|成都|南京|苏州|武汉|西安|长沙|厦门|郑州|青岛|合肥|无锡|宁波|佛山|东莞|珠海|香港|澳门|台北)',
                    city_source,
                )
                if city_match:
                    job.city = next((g for g in city_match.groups() if g), None)
            
            # 解析薪资
            if job.salary_raw:
                job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)
            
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

    async def _fetch_job_detail_via_http(self, job_url: str) -> Optional[JobItem]:
        """Fetch detail HTML directly when structured JobPosting data is in source."""
        try:
            async with httpx.AsyncClient(
                timeout=min(max(self.config.timeout / 1000, 10), 30),
                follow_redirects=True,
                headers={
                    "User-Agent": (
                        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                        "AppleWebKit/537.36 (KHTML, like Gecko) "
                        "Chrome/124.0 Safari/537.36"
                    ),
                    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                },
            ) as client:
                response = await client.get(job_url)
                response.raise_for_status()
            soup = BeautifulSoup(response.text, "html.parser")
            fields = {}
            for field_name, selector_config in self.config.detail_fields.items():
                if isinstance(selector_config, str):
                    selector_config = FieldSelector(selector=selector_config)
                value = self._extract_field(soup, selector_config)
                if value:
                    fields[field_name] = value

            json_ld_fields = self._extract_detail_from_json_ld(soup)
            for key, value in json_ld_fields.items():
                if key not in fields or not fields[key]:
                    fields[key] = value
            if not fields.get("description"):
                meta_desc = soup.find("meta", attrs={"name": "description"})
                if meta_desc and meta_desc.get("content"):
                    fields["description"] = meta_desc.get("content")
                    fields["requirements"] = meta_desc.get("content")
            if not fields.get("description"):
                return None
            return JobItem(
                title=fields.get("title", ""),
                company=self.config.company_name,
                url=job_url,
                source=self.SOURCE_NAME,
                city=fields.get("city"),
                description=fields.get("description"),
                job_requirements=fields.get("requirements"),
                job_responsibilities=fields.get("responsibilities"),
                company_address=fields.get("address"),
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
            )
        except Exception as e:
            logger.debug(f"[{self.config.company_name}] HTTP detail fetch failed for {job_url[:80]}: {e}")
            return None

    def _extract_detail_from_json_ld(self, soup: BeautifulSoup) -> dict:
        """Extract fields from schema.org JobPosting JSON-LD."""
        fields: dict = {}

        def _iter_items(value):
            if isinstance(value, list):
                for item in value:
                    yield from _iter_items(item)
            elif isinstance(value, dict):
                graph = value.get("@graph")
                if isinstance(graph, list):
                    yield from _iter_items(graph)
                yield value

        def _clean_html(value: Any) -> str:
            if value is None:
                return ""
            text = BeautifulSoup(str(value), "html.parser").get_text("\n", strip=True)
            return re.sub(r"\n{3,}", "\n\n", text).strip()

        def _location_to_text(location: Any) -> str:
            candidates = []
            for loc in _iter_items(location):
                address = loc.get("address") if isinstance(loc, dict) else None
                if isinstance(address, dict):
                    candidates.extend([
                        address.get("addressLocality"),
                        address.get("addressRegion"),
                        address.get("addressCountry", {}).get("name")
                        if isinstance(address.get("addressCountry"), dict)
                        else address.get("addressCountry"),
                    ])
                elif isinstance(address, str):
                    candidates.append(address)
            return ", ".join(str(v).strip() for v in candidates if str(v or "").strip())

        for script in soup.find_all("script", attrs={"type": "application/ld+json"}):
            raw = script.string or script.get_text()
            if not raw or "JobPosting" not in raw:
                continue
            try:
                data = json.loads(raw)
            except Exception:
                try:
                    data = json.loads(raw, strict=False)
                except Exception:
                    continue
            for item in _iter_items(data):
                item_type = item.get("@type")
                types = item_type if isinstance(item_type, list) else [item_type]
                if "JobPosting" not in types:
                    continue
                title = _clean_html(item.get("title"))
                desc = _clean_html(item.get("description"))
                city = _location_to_text(item.get("jobLocation"))
                if title:
                    fields["title"] = title
                if desc:
                    fields["description"] = desc
                    fields["requirements"] = desc
                if city:
                    fields["city"] = city
                    fields["address"] = city
                return fields
        return fields

    def _extract_detail_from_api_responses(self, api_responses: list) -> dict:
        """从详情页拦截的 API JSON 响应中提取职位描述/要求/城市/经验/学历。

        启发式规则：遍历所有 API 响应，找到包含 description/duty/qualification
        等关键字段的 JSON 对象。支持最多3层嵌套（如飞书招聘 {data: {job_post: {...}}}）。
        """
        # 长文本字段关键词
        _desc_hints = ('description', 'desc', 'duty', 'jobduty', 'jobcontent',
                        'responsibility', 'mainbusiness', 'mostlyduty', 'content',
                        'postdescribe', 'postdescription', 'jobdescription',
                        'positiondescription', 'responsibilities')
        _req_hints = ('requirement', 'qualification', 'jobrequirement',
                       'jobrequire', 'jobqualification', 'demand',
                       'postrequire', 'postrequirement', 'positionrequirement',
                       'qualifications')
        # 短文本字段关键词
        _title_hints = ('jobname', 'jobtitle', 'positionname', 'title', 'name')
        _city_hints = ('city', 'location', 'workcity', 'workplace',
                        'cityname', 'locationname', 'workplacename')
        _exp_hints = ('experience', 'workyear', 'workyears', 'exp',
                       'workexperience', 'experiencerequirement')
        _edu_hints = ('education', 'degree', 'edu',
                       'degreerequirement', 'educationrequirement')

        def _to_str(val) -> str:
            """将 str/dict/list 统一提取为字符串（用于城市等结构化短字段）。"""
            if isinstance(val, str):
                return val.strip()
            if isinstance(val, dict):
                return (val.get('name') or val.get('city') or
                        val.get('label') or val.get('value') or '').strip()
            if isinstance(val, list):
                parts = [_to_str(item) for item in val]
                return ', '.join(p for p in parts if p)
            if val is not None:
                s = str(val).strip()
                return s if s.lower() not in ('none', 'null', 'undefined') else ''
            return ''

        def _search_obj(obj: dict) -> dict:
            """在单个 dict 中寻找描述/要求/城市/经验/学历字段。"""
            result = {}
            keys_lower = {k: k.lower() for k in obj.keys()}
            # 长文本字段：description, requirements
            for k, kl in keys_lower.items():
                val = obj.get(k)
                if not val:
                    continue
                text_val = ''
                if isinstance(val, str):
                    text_val = val.strip()
                elif isinstance(val, list):
                    parts = [_to_str(item) for item in val]
                    text_val = '\n'.join(p for p in parts if p)
                elif isinstance(val, dict):
                    text_val = _to_str(val)
                if len(text_val) < 10:
                    continue
                if any(h in kl for h in _desc_hints) and 'description' not in result:
                    result['description'] = text_val
                elif any(h in kl for h in _req_hints) and 'requirements' not in result:
                    result['requirements'] = text_val
            # 短文本字段：title, city, experience, education
            for k, kl in keys_lower.items():
                val = obj.get(k)
                if val is None:
                    continue
                if any(h in kl for h in _title_hints) and 'title' not in result:
                    s = _to_str(val)
                    if s:
                        result['title'] = s
                elif any(h in kl for h in _city_hints) and 'city' not in result:
                    s = _to_str(val)
                    if s:
                        result['city'] = s
                elif any(h in kl for h in _exp_hints) and 'experience' not in result:
                    s = _to_str(val)
                    if s:
                        result['experience'] = s
                elif any(h in kl for h in _edu_hints) and 'education' not in result:
                    s = _to_str(val)
                    if s:
                        result['education'] = s
            return result

        best = {}
        best_score = 0
        for resp in api_responses:
            data = resp['data']
            # 收集候选 dict（最多3层嵌套，覆盖飞书招聘等深层结构）
            candidates = []
            if isinstance(data, dict):
                candidates.append(data)
                for v in data.values():
                    if isinstance(v, dict):
                        candidates.append(v)
                        # 第3层：如 {data: {job_post_detail: {description: ...}}}
                        for v2 in v.values():
                            if isinstance(v2, dict):
                                candidates.append(v2)
                                for v3 in v2.values():
                                    if isinstance(v3, dict):
                                        candidates.append(v3)
            for obj in candidates:
                r = _search_obj(obj)
                score = (1 if 'description' in r else 0) + (1 if 'requirements' in r else 0)
                if score > best_score:
                    best = r
                    best_score = score
        # 清理 HTML 标签并过滤导航文本
        for field in ('description', 'requirements'):
            if field in best and best[field]:
                best[field] = self._strip_html_tags(best[field])
                if self._is_nav_text(best[field]):
                    best.pop(field)
        return best

    def _extract_detail_from_page_text(self, soup: BeautifulSoup) -> dict:
        """从渲染后的 HTML 页面中按常见标题分段提取岗位职责和任职要求。

        适用于 detail_fields 为空 且 API 拦截也未命中的场景。
        通过识别页面中的 "岗位职责" / "任职要求" 等中文标题来分段。
        """
        # 移除 script/style/nav/header/footer 噪音
        for tag in soup.find_all(['script', 'style', 'nav', 'header', 'footer', 'noscript']):
            tag.decompose()

        body = soup.find('body')
        if not body:
            return {}

        # 收集所有文本块（保留结构）
        text_blocks = []
        for el in body.find_all(['div', 'section', 'article', 'p', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'span']):
            txt = el.get_text(separator='\n', strip=True)
            if txt and len(txt) > 5:
                text_blocks.append(txt)

        full_text = '\n'.join(text_blocks)
        if len(full_text) < 30:
            return {}

        # 使用正则按常见标题分段
        _section_re = re.compile(
            r'(岗位职责|工作职责|职位职责|岗位描述|职位描述|工作内容|Job\s*Responsibilities?|Job\s*Description'
            r'|任职要求|岗位要求|任职资格|职位要求|Job\s*Requirements?'
            r'|工作要求|Qualifications?)'
            r'[：:：]?\s*',
            re.IGNORECASE,
        )

        # 噪音截断模式：详情页中常见的非正文内容（申请按钮、导航、其他职位起始标记）
        # 当这些文本独占一行时，说明正文已结束，后续内容应被截断
        _noise_cutoff_re = re.compile(
            r'^[ \t]*(?:'
            r'投递|立即投递|立即申请|申请职位|申请该职位|Apply(?:\s+Now)?'
            r'|职位\s*ID\s*[：:]'
            r'|相关职位|推荐职位|更多职位|猜你喜欢|Similar\s*Jobs?'
            r')[ \t]*$',
            re.IGNORECASE | re.MULTILINE,
        )

        desc_parts = []
        req_parts = []

        parts = _section_re.split(full_text)
        # parts 形如: [前文, 标题1, 内容1, 标题2, 内容2, ...]
        i = 0
        while i < len(parts):
            part = parts[i].strip()
            if _section_re.fullmatch(part):
                header_lower = part.lower()
                content = parts[i + 1].strip() if i + 1 < len(parts) else ''
                # 截断噪音内容（申请按钮、导航、其他职位等）
                _nm = _noise_cutoff_re.search(content)
                if _nm:
                    content = content[:_nm.start()].strip()
                if content and len(content) > 10:
                    if any(kw in header_lower for kw in ('职责', '描述', '内容', 'responsibilit', 'description')):
                        desc_parts.append(content)
                    elif any(kw in header_lower for kw in ('要求', '资格', 'requirement', 'qualification')):
                        req_parts.append(content)
                i += 2
            else:
                i += 1

        result = {}
        if desc_parts:
            result['description'] = '\n'.join(desc_parts)
            result['responsibilities'] = result['description']
        if req_parts:
            result['requirements'] = '\n'.join(req_parts)
        # 如果没有分段但全文足够长，把全文作为 description
        if not result and len(full_text) > 100:
            # 尝试提取主要内容区域（跳过导航等）
            main = soup.find(['main', '[role="main"]']) or soup.find(class_=re.compile(r'detail|content|desc', re.I))
            if main:
                main_text = main.get_text(separator='\n', strip=True)
                if main_text and len(main_text) > 50:
                    _nm = _noise_cutoff_re.search(main_text)
                    if _nm:
                        main_text = main_text[:_nm.start()].strip()
                    if main_text:
                        result['description'] = main_text

        # 过滤导航菜单文本被误提取为描述的情况
        if result.get('description') and self._is_nav_text(result['description']):
            logger.debug(
                f"[{self.config.company_name}] 过滤详情页导航文本: {result['description'][:60]}..."
            )
            result.pop('description', None)
            result.pop('responsibilities', None)

        # 过滤泛营销文案：如果提取到的描述是通用招聘口号而非真实JD，丢弃
        if result.get('description'):
            desc = result['description']
            _generic_phrases = (
                '把握机会就现在', '快来探索你擅长或感兴趣',
                '让我们发现优秀的你', '都能在此大放异彩',
                '加入我们', 'Join Us', 'join us',
                '期待你的加入', '等你来战',
            )
            # 描述过短且包含泛营销用语，视为无效
            if len(desc) < 120 and any(p in desc for p in _generic_phrases):
                logger.debug(
                    f"[{self.config.company_name}] 过滤泛营销描述 ({len(desc)}字): {desc[:60]}..."
                )
                result.pop('description', None)
                result.pop('responsibilities', None)

        return result
    
    def _get_db_connection(self):
        """获取直接的数据库连接（用于保存数据，避免 SQLAlchemy session 超时）
        
        支持 SSH 隧道：当 settings.use_ssh_tunnel=True 时，自动通过跳板机连接 RDS
        """
        try:
            import pymysql
            import re
            import os
            from urllib.parse import unquote
            from app.config import get_settings
            
            settings = get_settings()
            db_url = settings.db_url
            
            # 解析数据库 URL
            # 格式: mysql+pymysql://user:pass@host:port/dbname
            match = re.match(r'mysql\+pymysql://([^:]+):([^@]+)@([^:]+):(\d+)/(.+)', db_url)
            if not match:
                logger.error(f"Invalid DB URL format: {db_url}")
                return None
            
            user, password, host, port, database = match.groups()
            password = unquote(password)
            port = int(port)
            
            connect_host = host
            connect_port = port
            
            # The local dashboard rewrites DB_URL to its managed tunnel before
            # importing app.database. In that mode, connect directly to the
            # forwarded local port instead of opening per-scraper SSH sessions.
            db_url_is_local_tunnel = host in {"127.0.0.1", "localhost"}

            # SSH 隧道支持
            if settings.use_ssh_tunnel and not db_url_is_local_tunnel:
                try:
                    from sshtunnel import SSHTunnelForwarder
                    
                    # 复用已有的隧道（避免每次都创建新隧道）
                    if (
                        not hasattr(self, '_ssh_tunnel')
                        or self._ssh_tunnel is None
                        or not self._ssh_tunnel.is_active
                        or not self._ssh_tunnel.is_alive
                    ):
                        if getattr(self, "_ssh_tunnel", None) is not None:
                            try:
                                self._ssh_tunnel.stop()
                            except Exception:
                                pass
                            self._ssh_tunnel = None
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
                    if not self._ssh_tunnel.is_active or not self._ssh_tunnel.is_alive:
                        raise RuntimeError("SSH tunnel is not active after start")
                    
                    connect_host = '127.0.0.1'
                    connect_port = self._ssh_tunnel.local_bind_port
                    
                except ImportError:
                    logger.warning("sshtunnel not installed; DB connection is unavailable")
                    return None
                except Exception as e:
                    logger.warning(f"SSH tunnel failed ({e}); DB connection is unavailable")
                    return None
            
            conn = pymysql.connect(
                host=connect_host,
                port=connect_port,
                user=user,
                password=password,
                database=database,
                charset='utf8mb4',
                connect_timeout=int(os.environ.get("JOBPAL_DB_CONNECT_TIMEOUT", "30")),
                read_timeout=int(os.environ.get("JOBPAL_DB_READ_TIMEOUT", "300")),
                write_timeout=int(os.environ.get("JOBPAL_DB_WRITE_TIMEOUT", "300")),
                cursorclass=pymysql.cursors.DictCursor
            )
            return conn
        except Exception as e:
            logger.error(f"Failed to connect to database: {e}")
            return None
    
    async def save_jobs_to_db(self, jobs: List[JobItem], batch_size: int = 50) -> int:
        """
        智能批量保存职位到数据库（优化版 - 2024-02-13）
        
        使用通用的批量插入辅助函数
        
        Args:
            jobs: 职位列表
            batch_size: 批量大小，默认 50
        
        Returns:
            成功保存的数量
        """
        from app.services.scraper.batch_insert_helper import smart_batch_insert
        return await smart_batch_insert(jobs, self._get_db_connection, batch_size)

    def _should_fetch_incremental_detail(self, job: JobItem) -> bool:
        """判断增量落库前是否需要补抓详情。

        目标：只对真正缺关键信息的职位补 detail，避免把所有公司都拉慢。
        当前优先补：description / city / JD结构化字段。
        """
        if not job or not job.url:
            return False

        desc = (job.description or "").strip()
        return (
            len(desc) < 50
            or not (job.city or job.cities)
            or not job.job_requirements
            or not job.job_responsibilities
        )

    def _merge_detail_into_job(self, job: JobItem, detail: Optional[JobItem]) -> JobItem:
        """将 detail 信息合并回列表页 job。"""
        if not detail:
            return job

        if detail.title and not job.title:
            job.title = detail.title
        if detail.raw_title and not job.raw_title:
            job.raw_title = detail.raw_title

        detail_desc = (detail.description or "").strip()
        job_desc = (job.description or "").strip()
        if detail_desc and len(detail_desc) > len(job_desc):
            job.description = detail.description

        if detail.job_requirements and not job.job_requirements:
            job.job_requirements = detail.job_requirements
        if detail.job_responsibilities and not job.job_responsibilities:
            job.job_responsibilities = detail.job_responsibilities
        if detail.company_intro and not job.company_intro:
            job.company_intro = detail.company_intro
        if detail.company_address and not job.company_address:
            job.company_address = detail.company_address
        if detail.company_address and not job.city:
            job.city = detail.company_address
        if self.config.default_location and not (job.city or job.cities or job.company_address):
            job.company_address = self.config.default_location
        if detail.experience_required and not job.experience_required:
            job.experience_required = detail.experience_required
        if detail.education_required and not job.education_required:
            job.education_required = detail.education_required
        if detail.salary_raw and not job.salary_raw:
            job.salary_raw = detail.salary_raw
            job.salary_min = detail.salary_min or job.salary_min
            job.salary_max = detail.salary_max or job.salary_max
        if detail.city and not job.city:
            job.city = detail.city
        if detail.cities and not job.cities:
            job.cities = detail.cities[:5]
        if detail.url and not job.url:
            job.url = detail.url
        if detail.skills and not job.skills:
            job.skills = detail.skills
        if detail.tags and not job.tags:
            job.tags = detail.tags

        return self._clean_job_text_fields(job)
    
    async def _save_jobs_incremental(
        self,
        jobs: List[JobItem],
        conn,
        fetch_details: bool = False,
    ) -> tuple:
        """增量保存：检查去重 + 保存新职位（使用外部数据库连接，避免反复创建/关闭）
        
        Args:
            jobs: 待检查的职位列表
            conn: 外部传入的 pymysql 连接
            fetch_details: 对缺关键信息的新职位，入库前补抓详情
        
        Returns:
            (saved_count, duplicate_count, new_jobs)
        """
        if not jobs:
            return 0, 0, []
        
        saved_count = 0
        duplicate_count = 0
        new_jobs = []
        
        try:
            conn.ping(reconnect=True)
            with conn.cursor() as cursor:
                for job in jobs:
                    try:
                        # 检查是否已存在
                        existing = None
                        if job.source_id:
                            cursor.execute(
                                "SELECT id FROM jobs WHERE source = %s AND company = %s AND source_id = %s LIMIT 1",
                                (job.source, job.company, job.source_id)
                            )
                            existing = cursor.fetchone()
                        
                        if not existing and job.url:
                            cursor.execute(
                                "SELECT id FROM jobs WHERE url = %s LIMIT 1",
                                (job.url,)
                            )
                            existing = cursor.fetchone()
                        
                        if existing:
                            duplicate_count += 1
                            continue

                        # 对缺关键信息的新职位，入库前补抓详情
                        if (
                            fetch_details
                            and self.config.detail_enabled
                            and self._should_fetch_incremental_detail(job)
                        ):
                            try:
                                detail = await self.fetch_job_detail(job.url)
                                job = self._merge_detail_into_job(job, detail)
                            except Exception as detail_exc:
                                logger.warning(
                                    f"[{self.config.company_name}] 增量详情补抓失败: "
                                    f"{job.url} | {detail_exc}"
                                )

                        self._clean_job_text_fields(job)
                        from app.services.job_quality import is_complete_job_payload, job_payload_quality_reason
                        job_payload = job.to_dict()
                        if not is_complete_job_payload(job_payload):
                            logger.debug(
                                "[{}] 跳过不完整职位: {} @ {} ({})",
                                self.config.company_name,
                                job_payload.get("title"),
                                job_payload.get("company"),
                                job_payload_quality_reason(job_payload),
                            )
                            continue
                        
                        # 插入新职位
                        sql = """
                            INSERT INTO jobs (
                                title, company, city, salary_min, salary_max,
                                salary_raw, experience_required,
                                education_required, job_type, is_remote, remote_type,
                                description, url, source, source_id, pub_date,
                                company_size, company_industry,
                                tags, skills, publisher_name,
                                contact_email, contact_phone, contact_wechat, contact_info,
                                company_intro, job_requirements, job_responsibilities,
                                company_address, application_url, url_hash,
                                created_at, updated_at
                            ) VALUES (
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                                %s, NOW(), NOW()
                            )
                        """
                        
                        import hashlib
                        # city:
                        if job.cities:
                            city_json = json.dumps(job.cities[:5], ensure_ascii=False)
                        elif job.city:
                            city_json = json.dumps([job.city], ensure_ascii=False)
                        else:
                            city_json = None
                        tags_json = json.dumps(job.tags, ensure_ascii=False) if job.tags else None
                        skills_json = json.dumps(job.skills, ensure_ascii=False) if job.skills else None
                        
                        # 防御性截断：确保 VARCHAR 字段不超长
                        edu_val = job.education_required
                        if edu_val and len(edu_val) > 50:
                            edu_val = edu_val[:50]
                        exp_val = job.experience_required
                        if exp_val and len(exp_val) > 50:
                            exp_val = exp_val[:50]
                        
                        cursor.execute(sql, (
                            job.title, job.company, city_json,
                            job.salary_min, job.salary_max, job.salary_raw,
                            exp_val, edu_val,
                            job.job_type, job.is_remote, job.remote_type,
                            job.description, job.url, job.source, job.source_id,
                            job.pub_date, job.company_size, job.company_industry,
                            tags_json, skills_json,
                            job.publisher_name,
                            job.contact_email, job.contact_phone,
                            job.contact_wechat, job.contact_info,
                            job.company_intro, job.job_requirements,
                            job.job_responsibilities,
                            job.company_address, job.application_url,
                            hashlib.md5(job.url.encode()).hexdigest()
                        ))
                        
                        saved_count += 1
                        new_jobs.append(job)
                        
                    except Exception as e:
                        long_text_lengths = {
                            field: {
                                "chars": len(value or ""),
                                "bytes": len((value or "").encode("utf-8")),
                            }
                            for field, value in {
                                "description": job.description,
                                "company_intro": job.company_intro,
                                "job_requirements": job.job_requirements,
                                "job_responsibilities": job.job_responsibilities,
                                "search_text": getattr(job, "search_text", None),
                            }.items()
                        }
                        logger.error(
                            f"Failed to save job source_id={job.source_id} "
                            f"title={job.title!r} company={job.company!r}: {e}; "
                            f"long_text_lengths={long_text_lengths}"
                        )
                        continue
                
                conn.commit()
        
        except Exception as e:
            logger.error(f"Incremental save error: {e}")
            try:
                conn.rollback()
            except Exception:
                pass
        
        return saved_count, duplicate_count, new_jobs
    
    async def fetch_all_jobs(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        max_pages: int = 10,
        fetch_details: bool = True,
        incremental: bool = False,
    ) -> List[JobItem]:
        """
        获取所有职位 (多页)
        
        Args:
            keyword: 搜索关键词
            city: 城市筛选
            max_pages: 最大页数
            fetch_details: 是否获取详情
            incremental: 增量模式 - 逐页去重+保存，遇到全部重复则停止
        
        Returns:
            所有职位列表（incremental=True 时仅返回新保存的职位）
        """
        # 初始化增量统计
        self.incremental_stats = {
            "total_found": 0,
            "new_saved": 0,
            "duplicates": 0,
        }
        
        # 聚合模式：从聚合数据源发现子招聘站点，并汇总抓取
        if self.config.aggregator_config:
            try:
                return await self._fetch_from_aggregator(
                    keyword=keyword,
                    city=city,
                    max_pages=max_pages,
                    fetch_details=fetch_details,
                    incremental=incremental,
                )
            finally:
                await self.close()

        all_jobs = []
        _db_conn = None
        
        # 增量模式：打开持久 DB 连接
        if incremental:
            _db_conn = self._get_db_connection()
            if not _db_conn:
                logger.warning(
                    f"[{self.config.company_name}] DB 连接失败，回退到普通模式"
                )
                incremental = False
        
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
                
                self.incremental_stats["total_found"] += len(jobs)
                
                if incremental and _db_conn:
                    saved, dupes, new_jobs = await self._save_jobs_incremental(
                        jobs, _db_conn, fetch_details=fetch_details
                    )
                    self.incremental_stats["new_saved"] += saved
                    self.incremental_stats["duplicates"] += dupes
                    all_jobs.extend(new_jobs)
                    
                    logger.info(
                        f"[{self.config.company_name}] Page {page}: "
                        f"💾 {saved} new, ⏭ {dupes} duplicates"
                    )
                    
                    if saved == 0:
                        logger.info(
                            f"[{self.config.company_name}] "
                            f"Page {page} 全部重复，停止翻页"
                        )
                        break
                else:
                    all_jobs.extend(jobs)
                
                # 随机延迟
                if self.config.random_delay:
                    delay = self.RATE_LIMIT + (asyncio.get_event_loop().time() % 1)
                else:
                    delay = self.RATE_LIMIT
                
                await asyncio.sleep(delay)
            
            # 获取详情（仅非增量模式）
            if fetch_details and self.config.detail_enabled and not incremental:
                concurrency = max(1, min(5, int(getattr(self.config, "detail_enrich_concurrency", 4) or 4)))
                semaphore = asyncio.Semaphore(concurrency)

                async def _fetch_and_merge_detail(job: JobItem) -> bool:
                    async with semaphore:
                        if not job.url:
                            return False
                        detail = await self.fetch_job_detail(job.url)
                        if not detail:
                            return False
                        self._merge_detail_into_job(job, detail)
                        await asyncio.sleep(self.RATE_LIMIT)
                        return bool(job.description)

                results = await asyncio.gather(
                    *[_fetch_and_merge_detail(job) for job in all_jobs],
                    return_exceptions=True,
                )
                _detail_ok = sum(1 for item in results if item is True)
                for i in range(0, len(all_jobs), 10):
                    logger.info(
                        f"[{self.config.company_name}] "
                        f"Fetched details: {min(i + 10, len(all_jobs))}/{len(all_jobs)} "
                        f"(有描述: {_detail_ok})"
                    )
                if all_jobs:
                    logger.info(
                        f"[{self.config.company_name}] 详情页完成: "
                        f"{_detail_ok}/{len(all_jobs)} 个职位获取到描述"
                    )
            
            if incremental:
                logger.success(
                    f"[{self.config.company_name}] 增量完成: "
                    f"发现 {self.incremental_stats['total_found']} 个, "
                    f"新增 {self.incremental_stats['new_saved']} 个, "
                    f"重复 {self.incremental_stats['duplicates']} 个"
                )
        
        finally:
            await self.close()
            if _db_conn:
                try:
                    _db_conn.close()
                except Exception:
                    pass
        
        return all_jobs


    async def _try_direct_api(
        self,
        link: str,
        display_name: str,
        parent_company: str,
        max_pages: int,
        incremental: bool,
        _db_conn,
    ) -> Optional[tuple]:
        """尝试用 httpx 直接调用阿里系通用 API，跳过 Playwright。

        阿里系子站共用同一套 API 模式:
        1. GET 首页拿 CSRF cookie
        2. POST /position/search?_csrf={csrf} 获取 JSON

        Returns:
            (all_jobs, total_found, total_saved, total_dupes) on success,
            None if direct API is not available or failed.
        """
        agg = self.config.aggregator_config or {}
        api_pattern = agg.get("direct_api_pattern")
        if not api_pattern:
            return None

        search_path = api_pattern.get("search_path", "/position/search")
        page_size = api_pattern.get("page_size", 20)
        csrf_cookie = api_pattern.get("csrf_cookie", "_csrf")

        parsed = urlparse(link)
        origin = f"{parsed.scheme}://{parsed.netloc}"
        api_url = f"{origin}{search_path}"

        all_jobs: List[JobItem] = []
        total_found = 0
        total_saved = 0
        total_dupes = 0

        try:
            async with httpx.AsyncClient(
                timeout=httpx.Timeout(20.0, connect=10.0),
                follow_redirects=True,
                headers={
                    "User-Agent": (
                        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                        "AppleWebKit/537.36 (KHTML, like Gecko) "
                        "Chrome/120.0.0.0 Safari/537.36"
                    ),
                },
            ) as client:
                # Step 1: GET 首页拿 CSRF cookie
                resp = await client.get(link)
                csrf_val = resp.cookies.get(csrf_cookie, "")
                # 有些站点 CSRF 在 set-cookie 里是 _csrf，值带引号
                csrf_val = csrf_val.strip('"')

                if not csrf_val:
                    logger.debug(f"[{display_name}] Direct API: no CSRF cookie found")
                    return None

                # 继承所有 cookies
                cookies = dict(resp.cookies)

                # Step 2: 逐页获取
                for page_idx in range(1, max_pages + 1):
                    search_resp = await client.post(
                        f"{api_url}?_csrf={csrf_val}",
                        json={
                            "pageIndex": page_idx,
                            "pageSize": page_size,
                        },
                        cookies=cookies,
                        headers={
                            "Content-Type": "application/json",
                            "Referer": link,
                        },
                    )

                    if search_resp.status_code != 200:
                        if page_idx == 1:
                            logger.debug(
                                f"[{display_name}] Direct API: HTTP {search_resp.status_code}"
                            )
                            return None
                        break

                    data = search_resp.json()

                    # 用现有 API 分析逻辑找到职位列表
                    # 临时构造一个 _captured_api_responses 给 _jobs_from_api_responses 使用
                    tmp_scraper = CompanyCareerScraper(
                        config=CompanyConfig(
                            company_id=f"direct_api_{parsed.netloc}",
                            company_name=display_name,
                            career_url=link,
                            page_type=PageType.SPA,
                            company_industry=self.config.company_industry,
                            company_size=self.config.company_size,
                        ),
                        proxy_url=self.proxy_url,
                    )
                    tmp_scraper._captured_api_responses = [
                        {"url": api_url, "data": data}
                    ]
                    jobs = tmp_scraper._jobs_from_api_responses()

                    if not jobs:
                        if page_idx == 1:
                            logger.debug(
                                f"[{display_name}] Direct API: no jobs parsed from response"
                            )
                            return None
                        break

                    total_found += len(jobs)

                    # 标记公司名
                    for j in jobs:
                        j.company = display_name or parent_company
                        if not j.experience_required and j.description:
                            extracted = self._extract_experience_from_text(j.description)
                            if extracted:
                                j.experience_required = extracted
                        if not j.experience_required:
                            inferred = self._infer_experience_from_context(
                                url=link, tags=j.tags,
                            )
                            if inferred:
                                j.experience_required = inferred

                    # 增量保存
                    if incremental and _db_conn:
                        saved, dupes, new_jobs = await self._save_jobs_incremental(
                            jobs, _db_conn, fetch_details=fetch_details
                        )
                        total_saved += saved
                        total_dupes += dupes
                        all_jobs.extend(new_jobs)
                        self.incremental_stats["total_found"] += len(jobs)
                        self.incremental_stats["new_saved"] += saved
                        self.incremental_stats["duplicates"] += dupes

                        logger.info(
                            f"  -> [{display_name}] API Page {page_idx}: "
                            f"💾 {saved} new, ⏭ {dupes} duplicates"
                        )

                        if saved == 0:
                            logger.info(
                                f"  -> [{display_name}] Page {page_idx} 全部重复，停止翻页"
                            )
                            break
                    else:
                        all_jobs.extend(jobs)

                    await asyncio.sleep(0.5)

            logger.success(
                f"  -> [{display_name}] Direct API 完成: "
                f"发现 {total_found}, 新增 {total_saved}, 重复 {total_dupes}"
            )
            return all_jobs, total_found, total_saved, total_dupes

        except Exception as e:
            logger.debug(
                f"[{display_name}] Direct API failed: {e}, will fallback to Playwright"
            )
            return None

    async def _fetch_from_aggregator(
        self,
        keyword: Optional[str],
        city: Optional[str],
        max_pages: int,
        fetch_details: bool,
        incremental: bool = False,
    ) -> List[JobItem]:
        """Aggregator mode: discover sub-sites and scrape them.

        Strategy:
        1. Discover domains from aggregator JSON
        2. Apply url_pattern to build actual job list URLs
        3. Add fallback_urls for undiscovered sites
        4. If JSON fetch fails, use all fallback_urls
        5. For each sub-site, paginate and (optionally) do incremental dedup+save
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

        # 阿里系子站 host 关键词 -> 中文名映射
        # 用于 discovered 站点在 JSON 中没有中文名时的兜底翻译
        _ALI_HOST_CN_MAP = {
            'aliyun': '阿里云', 'alibaba': '阿里巴巴', 'taotian': '淘天集团',
            'ele': '饿了么', 'eleme': '饿了么', 'amap': '高德地图',
            'cainiao': '菜鸟集团', 'antgroup': '蚂蚁集团', 'dingtalk': '钉钉',
            'alibabacloud': '阿里云', 'lazada': 'Lazada', 'damai': '大麦',
            'youku': '优酷', 'freshippo': '盒马', 'hema': '盒马',
            'fliggy': '飞猪', 'quark': '夸克', 'lingxi': '灵犀互娱',
            'alihealth': '阿里健康', 'koubei': '口碑',
            'aidc-jobs': '阿里国际数字商业',
        }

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

        # Step 5: Probe each site (multi-page + incremental dedup)
        all_jobs: List[JobItem] = []

        sub_timeout_ms = agg.get("sub_timeout", 15000)
        try:
            sub_timeout_ms = int(sub_timeout_ms)
        except Exception:
            sub_timeout_ms = 15000

        # 每个子站的整体超时（秒），防止单个子站拖垮整个流程
        per_site_timeout = agg.get("per_site_timeout", 180)
        try:
            per_site_timeout = int(per_site_timeout)
        except Exception:
            per_site_timeout = 180

        # 连续失败快速终止
        max_consecutive_failures = agg.get("max_consecutive_failures", 5)
        try:
            max_consecutive_failures = int(max_consecutive_failures)
        except Exception:
            max_consecutive_failures = 5

        sample_details = agg.get("sample_details", 1)
        try:
            sample_details = int(sample_details)
        except Exception:
            sample_details = 1
        sample_details = max(0, min(sample_details, 3))

        parent_company = self.config.company_name
        self.aggregator_results = []
        consecutive_failures = 0

        # 增量模式：打开持久 DB 连接
        _db_conn = None
        if incremental:
            _db_conn = self._get_db_connection()
            if not _db_conn:
                logger.warning(f"[{self.config.company_name}] DB 连接失败，回退到普通模式")
                incremental = False

        try:
            for link, sub_name in links_with_names:
                host = normalize_host(link)

                if any(host.endswith(suffix) for suffix in _SKIP_DOMAIN_SUFFIXES):
                    logger.info(f"[{self.config.company_name}] Skipping internal domain: {host}")
                    self.aggregator_results.append({"name": sub_name or host, "link": link, "status": "skipped", "job_count": 0, "error": "internal domain"})
                    continue

                # 连续失败快速终止
                if consecutive_failures >= max_consecutive_failures:
                    logger.warning(
                        f"[{self.config.company_name}] 连续 {consecutive_failures} 个子站失败，"
                        f"跳过剩余 {len(links_with_names) - links_with_names.index((link, sub_name))} 个子站"
                    )
                    break

                # 聚合器发现的 sub_name 通常来自 JSON 中的 title/name 字段
                # 如果 sub_name 为空，从 host 推导（避免用 'Careers'/'Talent' 等无意义值）
                if sub_name:
                    display_name = sub_name
                else:
                    _host_prefix = host.split('.')[0] if host else ''
                    if _host_prefix.lower() in ('careers', 'career', 'talent', 'recruit',
                                                 'hiring', 'join', 'jobs', 'job', 'hr'):
                        # 用第二级域名，如 careers.aliyun.com -> 'aliyun'
                        parts = host.split('.') if host else []
                        _key = parts[1].lower() if len(parts) >= 2 else ''
                        display_name = _ALI_HOST_CN_MAP.get(_key, parts[1].capitalize() if len(parts) >= 2 else host)
                    else:
                        _key = _host_prefix.lower()
                        display_name = _ALI_HOST_CN_MAP.get(_key, _host_prefix.capitalize() if _host_prefix else link)

                # 最终兜底：如果 display_name 还是英文且在映射表中有，优先用中文
                # 比如 JSON 返回了英文名 "Aliyun"，映射为 "阿里云"
                if display_name and display_name.isascii():
                    _dn_lower = display_name.lower().replace(' ', '')
                    if _dn_lower in _ALI_HOST_CN_MAP:
                        display_name = _ALI_HOST_CN_MAP[_dn_lower]

                logger.info(f"[{self.config.company_name}] Probing: {display_name} ({link})")

                # ========== 策略 1: 尝试 API 直连（无需 Playwright，最快） ==========
                direct_result = await self._try_direct_api(
                    link=link,
                    display_name=display_name,
                    parent_company=parent_company,
                    max_pages=max_pages,
                    incremental=incremental,
                    _db_conn=_db_conn,
                )

                if direct_result is not None:
                    api_jobs, api_found, api_saved, api_dupes = direct_result
                    all_jobs.extend(api_jobs)
                    self.aggregator_results.append({
                        "name": display_name, "link": link,
                        "status": "success" if api_found > 0 else "zero",
                        "job_count": api_saved if incremental else api_found,
                        "error": None,
                    })
                    if api_found > 0:
                        consecutive_failures = 0
                    else:
                        consecutive_failures += 1
                    continue

                # ========== 策略 2: Playwright 探测（带整体超时保护） ==========
                # 阿里系 SPA 站点使用 CSS Modules 哈希类名，CSS 选择器永远匹配不到
                # 职位数据通过 API JSON 加载，Playwright 拦截响应即可获取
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
                    pagination={
                        "type": "query_param",
                        "param_name": "page",
                        "start_page": 1,
                        "max_pages": max_pages,
                    },
                    wait_for=None,
                    wait_time=3000,
                    scroll_to_bottom=False,
                    timeout=sub_timeout_ms,
                    random_delay=False,
                    rate_limit=0.5,
                    custom_js=None,
                    custom_js_timeout=5000,
                )

                sub_scraper = CompanyCareerScraper(config=cfg, proxy_url=self.proxy_url, headless=self.headless)

                sub_total_found = 0
                sub_total_saved = 0
                sub_total_dupes = 0
                quality_checked = False
                site_succeeded = False
                # 单页超时保护：避免单页卡住时拖到整个子站超时
                per_page_timeout_s = max(
                    15,
                    min(per_site_timeout, int(sub_timeout_ms / 1000) + 10),
                )

                async def _probe_site_with_playwright():
                    """Playwright 探测逻辑，被 asyncio.wait_for 包裹以限制整体耗时。"""
                    nonlocal sub_total_found, sub_total_saved, sub_total_dupes, quality_checked, site_succeeded

                    for page in range(1, max_pages + 1):
                        try:
                            jobs = await asyncio.wait_for(
                                sub_scraper.fetch_job_list(
                                    keyword=keyword, city=city, page=page
                                ),
                                timeout=per_page_timeout_s,
                            )
                        except asyncio.TimeoutError:
                            logger.error(
                                f"  -> [{display_name}] Page {page} 超时 "
                                f"({per_page_timeout_s}s)，停止该子站翻页"
                            )
                            if page == 1 and sub_total_found == 0:
                                self.aggregator_results.append({
                                    "name": display_name, "link": link, "status": "timeout",
                                    "job_count": 0, "error": f"page timeout ({per_page_timeout_s}s)",
                                })
                            break

                        if not jobs:
                            if page == 1:
                                logger.warning(f"  -> [{display_name}] 0 jobs")
                                self.aggregator_results.append({"name": display_name, "link": link, "status": "zero", "job_count": 0, "error": None})
                            else:
                                logger.info(f"  -> [{display_name}] No more jobs at page {page}")
                            break

                        sub_total_found += len(jobs)

                        # 质量门控（仅第一页检查）
                        if not quality_checked:
                            quality_checked = True
                            has_url = any(j.url for j in jobs)
                            has_city = any(j.city for j in jobs)
                            has_desc = any(j.description for j in jobs)
                            if not has_url and not has_city and not has_desc:
                                logger.warning(
                                    f"  -> [{display_name}] {len(jobs)} items discarded: "
                                    f"all missing URL/city/description"
                                )
                                self.aggregator_results.append({
                                    "name": display_name, "link": link, "status": "low_quality",
                                    "job_count": 0, "error": "all items missing URL/city/desc"
                                })
                                break

                        # 标记职位（公司名用子公司名称，非父公司）
                        for j in jobs:
                            j.company = display_name or parent_company
                            # 从 JD 文本中提取具体经验年份
                            if not j.experience_required and j.description:
                                extracted = self._extract_experience_from_text(j.description)
                                if extracted:
                                    j.experience_required = extracted
                            # 仍为空时从 URL/tags 推断社招/校招
                            if not j.experience_required:
                                inferred = self._infer_experience_from_context(
                                    url=link, tags=j.tags,
                                )
                                if inferred:
                                    j.experience_required = inferred

                        # 增量模式：去重 + 保存
                        if incremental and _db_conn:
                            saved, dupes, new_jobs = await self._save_jobs_incremental(
                                jobs, _db_conn, fetch_details=fetch_details
                            )
                            sub_total_saved += saved
                            sub_total_dupes += dupes
                            all_jobs.extend(new_jobs)
                            self.incremental_stats["total_found"] += len(jobs)
                            self.incremental_stats["new_saved"] += saved
                            self.incremental_stats["duplicates"] += dupes

                            logger.info(
                                f"  -> [{display_name}] Page {page}: "
                                f"💾 {saved} new, ⏭ {dupes} duplicates"
                            )

                            if saved == 0:
                                logger.info(
                                    f"  -> [{display_name}] Page {page} 全部重复，停止翻页"
                                )
                                break
                        else:
                            all_jobs.extend(jobs)

                        # 速率控制
                        await asyncio.sleep(0.5)

                    # 子站汇总日志
                    if sub_total_found > 0 and quality_checked:
                        site_succeeded = True
                        if incremental:
                            logger.success(
                                f"  -> [{display_name}] 合计: "
                                f"发现 {sub_total_found}, 新增 {sub_total_saved}, 重复 {sub_total_dupes}"
                            )
                        else:
                            logger.success(f"  -> [{display_name}] {sub_total_found} jobs")
                        self.aggregator_results.append({
                            "name": display_name, "link": link, "status": "success",
                            "job_count": sub_total_saved if incremental else sub_total_found,
                            "error": None,
                        })

                    # 采样详情页测试（仅非增量 or sample_details > 0）
                    if sample_details > 0 and sub_total_found > 0:
                        sample = [j for j in all_jobs[-sub_total_found:] if j.url][:sample_details]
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

                try:
                    await asyncio.wait_for(
                        _probe_site_with_playwright(),
                        timeout=per_site_timeout,
                    )
                except asyncio.TimeoutError:
                    if sub_total_found > 0:
                        site_succeeded = True
                        logger.warning(
                            f"  -> [{display_name}] 已获取 {sub_total_found} 个职位后触发整体超时 "
                            f"({per_site_timeout}s)，保留已获取结果并继续下一个子站"
                        )
                        if not any(
                            item.get("link") == link and item.get("status") == "success"
                            for item in self.aggregator_results
                        ):
                            self.aggregator_results.append({
                                "name": display_name,
                                "link": link,
                                "status": "partial_timeout",
                                "job_count": sub_total_saved if incremental else sub_total_found,
                                "error": f"per_site_timeout_after_results ({per_site_timeout}s)",
                            })
                    else:
                        logger.error(
                            f"  -> [{display_name}] 整体超时 ({per_site_timeout}s)，强制跳过"
                        )
                        self.aggregator_results.append({
                            "name": display_name, "link": link, "status": "timeout",
                            "job_count": 0,
                            "error": f"per_site_timeout ({per_site_timeout}s)",
                        })
                except Exception as e:
                    logger.error(f"  -> [{display_name}] Failed: {e}")
                    self.aggregator_results.append({"name": display_name, "link": link, "status": "failed", "job_count": 0, "error": str(e)})
                finally:
                    await sub_scraper.close()

                # 更新连续失败计数
                if site_succeeded:
                    consecutive_failures = 0
                else:
                    consecutive_failures += 1

        finally:
            if _db_conn:
                try:
                    _db_conn.close()
                except Exception:
                    pass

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
                    )
                    
                    # 添加类别标签
                    if fields.get('category'):
                        job.tags.append(fields['category'])
                    
                    # 提取技能
                    if job.description:
                        job.skills = self.extract_skills(job.description)
                    
                    # 解析薪资
                    if job.salary_raw:
                        job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)
                    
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

        # ---------- Step 1: 框架组件属性提取（Vue/React router-link + React fiber 深度搜索） ----------
        try:
            framework_urls = await page.evaluate("""(selector) => {
                const items = document.querySelectorAll(selector);

                // 工具：从 DOM 元素找 React fiber key
                function findFiberKey(el) {
                    return Object.keys(el).find(k =>
                        k.startsWith('__reactFiber') ||
                        k.startsWith('__reactInternalInstance') ||
                        k.startsWith('__reactProps')
                    );
                }

                // 工具：在 props 对象中搜索 URL型值
                function findUrlInProps(props) {
                    if (!props || typeof props !== 'object') return null;

                    // 直接属性：href / to / url / link / beeUrl 等
                    const urlHints = ['href', 'to', 'url', 'link', 'beeUrl', 'detailUrl', 'jobUrl', 'positionUrl'];
                    for (const hint of urlHints) {
                        const v = props[hint];
                        if (typeof v === 'string' && v.length > 1 && v !== '#' && !v.startsWith('javascript:')) {
                            return v;
                        }
                        if (v && typeof v === 'object' && (v.pathname || v.path || v.href)) {
                            return v.pathname || v.path || v.href;
                        }
                    }

                    // 搜索嵌套的数据对象（如 props.data / props.record / props.item）
                    for (const nestKey of ['data', 'record', 'item', 'job', 'position']) {
                        const nested = props[nestKey];
                        if (nested && typeof nested === 'object') {
                            for (const hint of urlHints) {
                                const v = nested[hint];
                                if (typeof v === 'string' && v.length > 1 && v !== '#' && !v.startsWith('javascript:')) {
                                    return v;
                                }
                            }
                        }
                    }
                    return null;
                }

                return Array.from(items).map(item => {
                    // --- Strategy A: 检查 <a> 标签的框架属性 ---
                    const link = item.querySelector('a');
                    if (link) {
                        // Vue 2
                        if (link.__vue__) {
                            const vm = link.__vue__;
                            const to = (vm.$props && vm.$props.to) || (vm.$parent && vm.$parent.$props && vm.$parent.$props.to);
                            if (to) {
                                const r = typeof to === 'string' ? to : (to.path || to.href || null);
                                if (r && r !== '#') return r;
                            }
                        }
                        // Vue 3
                        if (link.__vueParentComponent) {
                            const c = link.__vueParentComponent;
                            const props = c.props || c.propsOptions?.[0] || {};
                            if (props.to) {
                                const r = typeof props.to === 'string' ? props.to : (props.to.path || null);
                                if (r && r !== '#') return r;
                            }
                        }
                        // React <a>
                        const linkFiberKey = findFiberKey(link);
                        if (linkFiberKey) {
                            const fiber = link[linkFiberKey];
                            const p = fiber.memoizedProps || fiber;
                            if (p.href && p.href !== '#') return p.href;
                            if (p.to) {
                                const r = typeof p.to === 'string' ? p.to : (p.to.pathname || null);
                                if (r) return r;
                            }
                        }

                        // data-* 属性
                        for (const attr of ['data-href', 'data-url', 'data-link']) {
                            const v = link.getAttribute(attr) || item.getAttribute(attr);
                            if (v && v !== '#') return v;
                        }
                    }

                    // --- Strategy B: 深度搜索卡片元素的 React fiber 树 ---
                    const cardFiberKey = findFiberKey(item);
                    if (cardFiberKey) {
                        let fiber = item[cardFiberKey];
                        // 向上遍历 fiber 树（最多 15 层）
                        let depth = 0;
                        while (fiber && depth < 15) {
                            const props = fiber.memoizedProps || fiber.pendingProps;
                            if (props) {
                                const found = findUrlInProps(props);
                                if (found) return found;
                            }
                            fiber = fiber.return;
                            depth++;
                        }
                    }

                    return null;
                });
            }""", selector)

            if framework_urls:
                resolved_count = 0
                # 调试：输出第一个发现的 URL
                first_found = next((u for u in framework_urls if u), None)
                if first_found:
                    logger.info(
                        f"[{self.config.company_name}] React fiber 搜索发现URL样本: "
                        f"{first_found[:100]}"
                    )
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

        # ---------- Step 1.5: 从 React fiber record 提取 ID 字段 + detail_url_template 构造 URL ----------
        # 适用于 Ant Design Table / React 列表等：行元素的 fiber props 含 record 数据（如 positionId）
        if still_missing and self.config.detail_url_template:
            # 从 detail_url_template 提取占位符字段名，如 "{positionId}" -> ["positionId"]
            import re as _re
            _placeholders = _re.findall(r'\{(\w+)\}', self.config.detail_url_template)
            if _placeholders:
                try:
                    record_ids = await page.evaluate("""
                        ({ selector, idFields }) => {
                            function findFiberKey(el) {
                                return Object.keys(el).find(k =>
                                    k.startsWith('__reactFiber') ||
                                    k.startsWith('__reactInternalInstance') ||
                                    k.startsWith('__reactProps')
                                );
                            }
                            // 在 fiber 树中搜索包含目标 ID 字段的 record 对象
                            function findRecordId(el, idFields) {
                                const fiberKey = findFiberKey(el);
                                if (!fiberKey) return null;
                                let fiber = el[fiberKey];
                                let depth = 0;
                                while (fiber && depth < 20) {
                                    const props = fiber.memoizedProps || fiber.pendingProps;
                                    if (props && typeof props === 'object') {
                                        // 搜索 props 及其嵌套的 record/data/item 对象
                                        const searchTargets = [props];
                                        for (const nestKey of ['record', 'data', 'item', 'job', 'position', 'rowData', 'row']) {
                                            if (props[nestKey] && typeof props[nestKey] === 'object') {
                                                searchTargets.push(props[nestKey]);
                                            }
                                        }
                                        // 也搜索 children 中的函数参数（Ant Design Table 的 render 函数）
                                        for (const target of searchTargets) {
                                            const result = {};
                                            let found = false;
                                            for (const field of idFields) {
                                                const val = target[field];
                                                if (val !== undefined && val !== null && String(val).trim()) {
                                                    result[field] = String(val);
                                                    found = true;
                                                }
                                            }
                                            if (found) return result;
                                        }
                                    }
                                    fiber = fiber.return;
                                    depth++;
                                }
                                return null;
                            }
                            const items = document.querySelectorAll(selector);
                            return Array.from(items).map(item => findRecordId(item, idFields));
                        }
                    """, {"selector": selector, "idFields": _placeholders})

                    if record_ids:
                        resolved_count = 0
                        for idx in list(still_missing):
                            if idx < len(record_ids) and record_ids[idx]:
                                url = self.config.detail_url_template
                                for field, value in record_ids[idx].items():
                                    url = url.replace('{' + field + '}', value)
                                if '{' not in url:  # 所有占位符已替换
                                    jobs[idx].url = url
                                    resolved_count += 1
                        if resolved_count:
                            logger.info(
                                f"[{self.config.company_name}] React fiber record + detail_url_template "
                                f"批量构造 {resolved_count} 个URL"
                            )
                            still_missing = [i for i in still_missing if not jobs[i].url]
                except Exception as e:
                    logger.debug(f"[{self.config.company_name}] React fiber record ID 提取失败: {e}")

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
                    # 持久化已发现的 URL 模板，供 page 2+ 的 _jobs_from_api_responses 直接复用
                    self._discovered_url_pattern = (url_pattern, id_field)
                    logger.info(
                        f"[{self.config.company_name}] 发现URL模式: "
                        f"{url_pattern}  (ID字段: {id_field})"
                    )

        # ---------- Step 4: 批量构造或逐个点击 ----------
        # 如果第一次点击完全无果（无导航、无弹窗、无modal链接），跳过剩余点击以节省时间
        skip_remaining_clicks = (not first_url)
        if skip_remaining_clicks and not url_pattern:
            logger.info(
                f"[{self.config.company_name}] 第一次点击未发现URL，"
                f"跳过剩余 {len(still_missing) - 1} 个职位的点击尝试"
            )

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

            # 4b: 逐个点击获取（如果第一次已失败则跳过）
            if skip_remaining_clicks:
                continue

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
                    if url_pattern:
                        self._discovered_url_pattern = (url_pattern, id_field)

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
        - 新标签页弹出 (window.open / target="_blank")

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

            # 使用 popup 事件监听器捕获 window.open / target="_blank"
            popup_pages: list = []

            def _on_popup(popup_page):
                popup_pages.append(popup_page)

            page.on('popup', _on_popup)

            try:
                await clickable.click()

                # 等待URL变化（最多3秒）
                new_url = None
                for _ in range(6):
                    await asyncio.sleep(0.5)
                    if page.url != before_url:
                        new_url = page.url
                        break
                    # 同步检查是否已经收到 popup
                    if popup_pages:
                        break

                # 处理弹出的新标签页（通过 popup 事件捕获）
                if not new_url and popup_pages:
                    popup = popup_pages[0]
                    try:
                        # 等待新标签页加载完成
                        await popup.wait_for_load_state(
                            'domcontentloaded', timeout=8000
                        )
                        if popup.url and popup.url != 'about:blank':
                            new_url = popup.url
                            logger.debug(
                                f"[{self.config.company_name}] 职位 #{idx + 1} "
                                f"popup捕获URL: {new_url[:80]}"
                            )
                    except Exception as pe:
                        # 即使 load 超时，也尝试读取 URL
                        if popup.url and popup.url != 'about:blank':
                            new_url = popup.url
                        logger.debug(
                            f"[{self.config.company_name}] popup等待超时: {pe}"
                        )
                    finally:
                        try:
                            await popup.close()
                        except Exception:
                            pass

                # 兖底：再检查一次 context 里所有页面（覆盖极端情况）
                if not new_url:
                    for p in page.context.pages:
                        if p != page and p.url and p.url != 'about:blank':
                            new_url = p.url
                            try:
                                await p.close()
                            except Exception:
                                pass
                            break

                # 点击未导航：可能弹出了 modal/drawer，从弹窗内容中提取链接
                if not new_url:
                    try:
                        modal_url = await page.evaluate("""() => {
                            // 检查常见 modal/drawer 容器
                            const containers = document.querySelectorAll(
                                '.ant-modal-wrap, .ant-drawer, ' +
                                '[class*="modal"], [class*="drawer"], [class*="dialog"], ' +
                                '[class*="detail-panel"], [class*="job-detail"], [class*="posi-detail"]'
                            );
                            for (const c of containers) {
                                // 必须可见
                                if (c.offsetHeight === 0 || c.style.display === 'none') continue;

                                // 搜索包含 detail/job/position 的链接
                                const links = c.querySelectorAll('a[href]');
                                for (const a of links) {
                                    const href = a.href || '';
                                    if (href && href !== '#' && !href.startsWith('javascript:') &&
                                        (href.includes('detail') || href.includes('job') ||
                                         href.includes('position') || href.includes('apply'))) {
                                        return href;
                                    }
                                }

                                // 没有直接链接，查找 "Apply/投递" 按钮的父级 <a>
                                const btns = c.querySelectorAll('button, [class*="btn"], [class*="apply"]');
                                for (const btn of btns) {
                                    const parent = btn.closest('a[href]');
                                    if (parent && parent.href && parent.href !== '#') {
                                        return parent.href;
                                    }
                                }

                                // 从 React fiber 中搜索弹窗内容的 URL
                                const fiberKey = Object.keys(c).find(k =>
                                    k.startsWith('__reactFiber') || k.startsWith('__reactInternalInstance'));
                                if (fiberKey) {
                                    let fiber = c[fiberKey];
                                    let depth = 0;
                                    while (fiber && depth < 20) {
                                        const props = fiber.memoizedProps || fiber.pendingProps;
                                        if (props) {
                                            for (const key of ['href', 'to', 'url', 'link', 'detailUrl', 'beeUrl']) {
                                                const v = props[key];
                                                if (typeof v === 'string' && v.length > 1 && v !== '#' &&
                                                    !v.startsWith('javascript:')) {
                                                    return v;
                                                }
                                            }
                                            // 搜索嵌套数据
                                            for (const dk of ['data', 'record', 'item']) {
                                                const d = props[dk];
                                                if (d && typeof d === 'object') {
                                                    for (const key of ['url', 'href', 'link', 'beeUrl', 'detailUrl']) {
                                                        const v = d[key];
                                                        if (typeof v === 'string' && v.length > 1 && v !== '#') {
                                                            return v;
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        fiber = fiber.return;
                                        depth++;
                                    }
                                }
                            }
                            return null;
                        }""")
                        if modal_url:
                            if not modal_url.startswith('http'):
                                modal_url = urljoin(self.config.career_url, modal_url)
                            new_url = modal_url
                            logger.info(
                                f"[{self.config.company_name}] 职位 #{idx + 1} "
                                f"从bmodal/drawer提取URL: {new_url[:80]}"
                            )
                    except Exception as me:
                        logger.debug(
                            f"[{self.config.company_name}] modal URL提取失败: {me}"
                        )

                # 关闭弹窗（如果有），确保回到列表状态
                if not new_url or page.url == original_url:
                    try:
                        await page.evaluate("""
                            // 关闭 Ant Design modal
                            const closeBtn = document.querySelector(
                                '.ant-modal-close, .ant-drawer-close, ' +
                                '[class*="modal"] [class*="close"], [class*="drawer"] [class*="close"]'
                            );
                            if (closeBtn) closeBtn.click();
                        """)
                        await asyncio.sleep(0.5)
                    except Exception:
                        pass

            finally:
                page.remove_listener('popup', _on_popup)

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

            if not new_url:
                logger.debug(
                    f"[{self.config.company_name}] 职位 #{idx + 1} "
                    f"点击后无URL变化（当前URL: {page.url[:60]}）"
                )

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

    # ---- SSR HTML 数据提取 ----

    def _jobs_from_ssr_html(self) -> List[JobItem]:
        """从捕获的 SSR HTML 中提取 window.__INITIAL_DATA__ 等内联数据构建 JobItem。

        适用场景：React/Next.js SSR 应用，hydration 后 DOM 被清空，但原始 HTML 中包含职位数据。
        需要配置 config.ssr_data_config。
        """
        if not self._captured_ssr_html or not self.config.ssr_data_config:
            return []

        cfg = self.config.ssr_data_config
        var_name = cfg.get('var_name', '__INITIAL_DATA__')
        data_path = cfg.get('data_path', '')
        field_mapping = cfg.get('field_mapping', {})
        url_template = cfg.get('url_template', '') or self.config.detail_url_template or ''

        try:
            # 从 HTML 中提取 JS 变量
            marker = f'window.{var_name}' if 'window.' not in var_name else var_name
            idx = self._captured_ssr_html.find(marker)
            if idx < 0:
                # 也尝试不带 window. 前缀
                marker2 = var_name.replace('window.', '')
                idx = self._captured_ssr_html.find(marker2)
            if idx < 0:
                logger.debug(f"[{self.config.company_name}] SSR HTML 中未找到 {var_name}")
                return []

            # 找到 JSON 对象的起始位置
            json_start = self._captured_ssr_html.find('{', idx)
            if json_start < 0:
                return []

            # 通过匹配花括号找到 JSON 结束位置
            depth = 0
            i = json_start
            html_len = len(self._captured_ssr_html)
            while i < html_len:
                c = self._captured_ssr_html[i]
                if c == '{':
                    depth += 1
                elif c == '}':
                    depth -= 1
                    if depth == 0:
                        break
                elif c == '"':
                    # 跳过字符串内容（避免字符串内的花括号干扰）
                    i += 1
                    while i < html_len and self._captured_ssr_html[i] != '"':
                        if self._captured_ssr_html[i] == '\\':
                            i += 1  # 跳过转义字符
                        i += 1
                i += 1

            raw_json = self._captured_ssr_html[json_start:i + 1]

            # JS 对象可能包含 undefined，替换为 null 以便 JSON 解析
            fixed = re.sub(r':undefined([,}\]])', r':null\1', raw_json)
            data = json.loads(fixed)

            # 沿 data_path 导航到职位列表
            job_list = data
            for key in data_path.split('.'):
                if key and isinstance(job_list, dict):
                    job_list = job_list.get(key)
                if job_list is None:
                    break

            if not isinstance(job_list, list) or not job_list:
                logger.debug(f"[{self.config.company_name}] SSR data_path '{data_path}' 未找到职位列表")
                return []

            # 提取总数（可选）
            total_path = cfg.get('total_path')
            if total_path:
                total_val = data
                for key in total_path.split('.'):
                    if key and isinstance(total_val, dict):
                        total_val = total_val.get(key)
                if isinstance(total_val, (int, float)):
                    logger.info(f"[{self.config.company_name}] SSR 数据总数: {int(total_val)}")

            logger.info(
                f"[{self.config.company_name}] SSR HTML fallback: 从 {var_name} 提取到 {len(job_list)} 个职位"
            )

            # 构建 JobItem
            jobs = []
            include_field_values = cfg.get('include_field_values', {})
            for item_data in job_list:
                if not isinstance(item_data, dict):
                    continue
                if include_field_values:
                    include_item = True
                    for path, allowed_values in include_field_values.items():
                        value = str(self._get_mapped_json_value(item_data, path, "") or "")
                        allowed = {str(v) for v in allowed_values}
                        if value not in allowed:
                            include_item = False
                            break
                    if not include_item:
                        continue

                fields = {}
                for job_field, src_field in field_mapping.items():
                    if isinstance(src_field, list):
                        # 多字段拼接
                        parts = [
                            str(self._get_mapped_json_value(item_data, f, '') or '')
                            for f in src_field
                            if self._get_mapped_json_value(item_data, f, '')
                        ]
                        if parts:
                            fields[job_field] = '\n'.join(parts)
                    elif isinstance(src_field, str):
                        val = self._get_mapped_json_value(item_data, src_field, '')
                        if val is not None:
                            fields[job_field] = str(val)

                title = fields.get('title', '').strip()
                if not title:
                    continue

                # 构造详情页 URL
                job_url = ''
                if url_template:
                    try:
                        job_url = url_template.format(**item_data)
                    except (KeyError, IndexError):
                        pass

                # 经验要求：优先用结构化字段，其次从 JD 文本提取，最后从 URL 推断
                exp_val = fields.get('experience', '')
                if not exp_val and fields.get('description'):
                    exp_val = self._extract_experience_from_text(fields['description'])
                if not exp_val:
                    exp_val = self._infer_experience_from_context(
                        url=self.config.career_url,
                    )

                job = JobItem(
                    title=title,
                    company=self.config.company_name,
                    url=job_url,
                    source=self.SOURCE_NAME,
                    city=fields.get('city'),
                    salary_raw=fields.get('salary'),
                    description=fields.get('description'),
                    experience_required=exp_val or None,
                    education_required=fields.get('education'),
                    job_type=fields.get('job_type', 'full-time'),
                    company_industry=self.config.company_industry,
                    company_size=self.config.company_size,
                )

                if fields.get('category') and not self._is_useless_tag(fields['category']):
                    job.tags.append(fields['category'])
                if fields.get('department') and not self._is_useless_tag(fields['department']):
                    job.tags.append(fields['department'])
                if job.description:
                    job.skills = self.extract_skills(job.description)
                if job.salary_raw:
                    job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)

                jobs.append(job)

                url_mark = "\u2713" if job_url else "\u2717"
                logger.info(
                    f"[{self.config.company_name}] SSR 职位: {title} | "
                    f"URL: {url_mark} | "
                    f"City: {job.city or '未知'}"
                )

            return jobs

        except json.JSONDecodeError as e:
            logger.warning(f"[{self.config.company_name}] SSR JSON 解析失败: {e}")
            return []
        except Exception as e:
            logger.warning(f"[{self.config.company_name}] SSR 数据提取失败: {e}")
            return []

    # ---- API响应分析 ----

    def _jobs_from_api_responses(self) -> List[JobItem]:
        """当 CSS 选择器解析失败时，尝试从截获的 API JSON 响应中直接构建 JobItem。

        适用场景：React/Vue SPA 使用 CSS Modules（哈希类名），选择器无法匹配，
        但职位数据通过 API 加载且已被 _captured_api_responses 截获。
        """
        job_list, api_url = self._find_job_list_in_api_responses()
        if not job_list:
            return []

        # 存储已识别的职位 API URL，供 SPA 翻页 route 拦截使用
        if api_url and not getattr(self, '_spa_job_api_url', None):
            self._spa_job_api_url = api_url

        logger.info(
            f"[{self.config.company_name}] API fallback: found {len(job_list)} items "
            f"from {api_url}"
        )

        # 构建字段名映射（第一个对象的 key -> 语义类别）
        sample = job_list[0]
        keys = list(sample.keys())
        keys_lower = {k: k.lower() for k in keys}

        def _find_key(*hints: str) -> Optional[str]:
            """在 keys 中找到第一个匹配 hint 的字段名（不区分大小写）。

            按 hint 优先级遍历：先尝试所有 key 匹配第一个 hint，
            再尝试下一个 hint，确保更具体的 hint 优先匹配。
            """
            for h in hints:
                for k, kl in keys_lower.items():
                    if h == kl or kl.endswith(h) or h in kl:
                        return k
            return None

        title_key = _find_key(
            'positionname', 'positionshowname', 'jobname', 'jobtitle',
            'recruitpostname', 'postname', 'post_name', 'title', 'name',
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

        # 阿里系 API 通常有两个 ID 字段：
        # - 数字型 positionId / recruitPostId (真正的职位ID，用于详情页URL)
        # - SSP开头的跟踪ID (如 SSP1770609489483jWmWpvzWGR7212，用于 track_id 参数)
        # _find_key 可能匹配到 SSP tracking ID，需要找到真正的数字 ID
        def _find_all_id_keys() -> list:
            """找到所有可能是 ID 的字段名。"""
            id_hints = ('postid', 'jobid', 'positionid', 'recruitpostid',
                        'post_id', 'job_id', 'id')
            found = []
            for k, kl in keys_lower.items():
                for h in id_hints:
                    if h == kl or kl.endswith(h) or h in kl:
                        found.append(k)
                        break
            return found

        all_id_keys = _find_all_id_keys()
        city_key = _find_key(
            'city', 'location', 'locationname', 'area',
            'workplace', 'workplacename', 'workcity',
            'addressname', 'address',
        )
        # 优先使用含真实城市名的字段，而非 ID/编码字段
        # 例如小红书 API 同时返回 workplaceIds (编码 "3100") 和 workplace (城市名)
        _id_suffixes = ('ids', 'id', 'codes', 'code', 'list')
        if city_key:
            ck_lower = city_key.lower()
            is_id_key = any(ck_lower.endswith(s) for s in _id_suffixes)
            if is_id_key or 'name' not in ck_lower:
                # 去掉 ID 后缀得到基础词根，如 workplaceids -> workplace
                ck_base = ck_lower
                for s in _id_suffixes:
                    if ck_base.endswith(s):
                        ck_base = ck_base[:-len(s)]
                        break
                for k, kl in keys_lower.items():
                    if k == city_key:
                        continue
                    # 同根且不是 ID 类型的字段
                    if ck_base and ck_base in kl and not any(kl.endswith(s) for s in _id_suffixes):
                        city_key = k
                        break
        dept_key = _find_key(
            'department', 'dept', 'deptname', 'departmentname',
            'businessgroup', 'bu', 'businessunit', 'teamname',
        )
        desc_key = _find_key(
            'description', 'desc', 'jobdescription', 'responsibility',
            'duties', 'duty', 'content', 'mainbusiness', 'mostlyduty',
        )
        req_key = _find_key(
            'requirement', 'requirements', 'qualification',
            'qualifications', 'jobrequirement', 'jobrequire', 'demand',
        )
        category_key = _find_key(
            'category', 'categoryname', 'jobcategory', 'type',
            'jobtype', 'subcategory',
        )
        # category_key 优先使用含可读名称的字段，而非编码/ID字段
        # 例如 vivo API 同时返回 position_type_code ("M1718...") 和 position_type_name ("算法")
        if category_key:
            _cat_lower = category_key.lower()
            _cat_code_suffixes = ('code', 'codes', 'id', 'ids')
            _is_cat_code = any(_cat_lower.endswith(s) for s in _cat_code_suffixes)
            if _is_cat_code:
                _cat_base = _cat_lower
                for s in _cat_code_suffixes:
                    if _cat_base.endswith(s):
                        _cat_base = _cat_base[:-len(s)]
                        break
                for k, kl in keys_lower.items():
                    if k == category_key:
                        continue
                    if _cat_base and _cat_base in kl and not any(kl.endswith(s) for s in _cat_code_suffixes):
                        category_key = k
                        break
        # dept_key 优先使用含可读名称的字段，而非编码/ID字段
        if dept_key:
            _dept_lower = dept_key.lower()
            _dept_code_suffixes = ('code', 'codes', 'id', 'ids')
            _is_dept_code = any(_dept_lower.endswith(s) for s in _dept_code_suffixes)
            if _is_dept_code:
                _dept_base = _dept_lower
                for s in _dept_code_suffixes:
                    if _dept_base.endswith(s):
                        _dept_base = _dept_base[:-len(s)]
                        break
                for k, kl in keys_lower.items():
                    if k == dept_key:
                        continue
                    if _dept_base and _dept_base in kl and not any(kl.endswith(s) for s in _dept_code_suffixes):
                        dept_key = k
                        break
        exp_key = _find_key(
            'experience', 'workyear', 'workyears', 'exp',
            'workexperience', 'experiencerequirement',
        )
        edu_key = _find_key(
            'education', 'degree', 'edu',
            'degreerequirement', 'educationrequirement',
        )
        # edu_key 优先使用含可读名称的字段，而非编码字段
        # 例如 vivo API 同时返回 degree_range_code ("MASTER_ABOVE") 和 degree_range_name ("硕士及以上")
        if edu_key:
            ek_lower = edu_key.lower()
            _code_suffixes = ('code', 'codes', 'id', 'ids')
            is_code_key = any(ek_lower.endswith(s) for s in _code_suffixes)
            if is_code_key:
                ek_base = ek_lower
                for s in _code_suffixes:
                    if ek_base.endswith(s):
                        ek_base = ek_base[:-len(s)]
                        break
                for k, kl in keys_lower.items():
                    if k == edu_key:
                        continue
                    if ek_base and ek_base in kl and not any(kl.endswith(s) for s in _code_suffixes):
                        edu_key = k
                        break
        # 避免 edu_key 与 req_key 冲突：如小红书 API 的 'qualification' 字段实际是任职要求，不是学历
        if edu_key and req_key and edu_key == req_key:
            edu_key = None
        # 阿里系API特有: recruitType/campusType 标识校招/社招
        recruit_type_key = _find_key(
            'recruittype', 'campustype', 'jobchannel', 'channel',
        )
        # 检测 API 中是否有直接的详情页 URL 字段
        link_key = _find_key(
            'detailurl', 'detaillink', 'positionurl', 'joburl',
            'link', 'url', 'applyurl',
        )
        external_path_key = _find_key('externalpath')
        # 避免 link_key 命中 title/name 等误匹配
        if link_key and link_key.lower() in ('title', 'name', 'postname', 'positionname'):
            link_key = None

        # 尝试推断详情页 URL 模板
        base_url = self.config.career_url
        parsed = urlparse(base_url)
        base_origin = f"{parsed.scheme}://{parsed.netloc}"

        # 阿里系站点 detail URL 需要 lang=zh 参数
        _ali_hosts = (
            'alibaba.com', 'aliyun.com', 'ele.me', 'amap.com',
            'alihealth.cn', 'dingtalk.com', 'fliggy.com', 'freshippo.com',
            'cainiao.com', 'alisports.com', 'taotian.com', 'antgroup.com',
            'lingxigames.com', 'hujing-dme.com', 'agtech.com', 'quark.cn',
            't-head.cn',
        )
        is_ali_host = any(h in parsed.netloc.lower() for h in _ali_hosts)

        # 华为招聘站点：详情页 URL 需要 jobId + dataSource
        _is_huawei = 'career.huawei.com' in parsed.netloc.lower()

        # 阿里系站点：从 career_url 推导详情页路径前缀
        # 如 /off-campus/position-list -> /off-campus/position-detail
        _ali_detail_path = '/position-detail'
        if is_ali_host:
            _path = parsed.path or ''
            if '/off-campus/' in _path:
                _ali_detail_path = '/off-campus/position-detail'
            elif '/campus/' in _path:
                _ali_detail_path = '/campus/position-detail'

        # 日志：输出 API keys 帮助调试字段映射
        logger.debug(
            f"[{self.config.company_name}] API keys: {keys[:80]}, "
            f"id_key={id_key}, all_id_keys={all_id_keys}"
        )

        # 调试：输出第一条数据的关键字段值，帮助诊断 URL 来源
        _url_related = {k: repr(sample.get(k))[:80] for k in keys
                        if any(h in k.lower() for h in ('url', 'link', 'href', 'bee', 'detail'))}
        if _url_related or link_key:
            logger.info(
                f"[{self.config.company_name}] API第一条数据 URL相关字段: {_url_related}, "
                f"link_key={link_key}, id={repr(sample.get(id_key, ''))[:50]}"
            )
        jobs: List[JobItem] = []
        for item in job_list:
            title = item.get(title_key)
            if not title:
                title = item.get("positionShowName") or item.get("positionName") or item.get("psPositionName")
            if not title or not isinstance(title, str):
                continue
            title = title.strip()
            if len(title) < 2:
                continue

            # 构造详情 URL
            detail_url = ""

            # 阿里系 ID 处理：区分真正的 positionId（数字）和 tracking ID（SSP开头）
            numeric_id = ''
            track_id = ''
            for k in all_id_keys:
                raw_val = item.get(k)
                if raw_val is None:
                    continue
                val = str(raw_val).strip()
                if not val:
                    continue
                if val.startswith('SSP') or (len(val) > 20 and not val.isdigit()):
                    track_id = track_id or val  # SSP tracking ID
                else:
                    numeric_id = numeric_id or val  # 真正的 positionId

            # 如果只有一个 ID 字段，根据格式判断
            _raw_id_val = item.get(id_key) if id_key else None
            job_id_raw = str(_raw_id_val).strip() if _raw_id_val is not None else ''
            if not numeric_id and not track_id:
                if job_id_raw.startswith('SSP') or (len(job_id_raw) > 20 and not job_id_raw.isdigit()):
                    track_id = job_id_raw
                else:
                    numeric_id = job_id_raw

            # 用于 source_id 存储：优先稳定的业务ID（numeric_id），再退化到其他ID
            source_id_val = numeric_id or job_id_raw or track_id
            # 用于 URL 构造（优先用 numeric_id）
            url_position_id = numeric_id or job_id_raw

            # ---- URL 构造优先级 ----
            # 1. 阿里系/华为系 专用格式
            # 2. detail_url_template（开发者显式配置，最可靠）
            # 3. link_key（API 返回的 URL 字段，可能是列表页 URL，需验证）
            # 4. discovered URL pattern（由点击导航发现）
            if is_ali_host and url_position_id:
                detail_url = f"{base_origin}{_ali_detail_path}?lang=zh&positionId={url_position_id}"
                if track_id and track_id != url_position_id:
                    detail_url += f"&track_id={track_id}"
            elif _is_huawei and url_position_id:
                ds = str(item.get('dataSource', '1')).strip() or '1'
                detail_url = (
                    f"{base_origin}/reccampportal/portal5/"
                    f"social-recruitment-detail.html?jobId={url_position_id}&dataSource={ds}"
                )
            elif self.config.detail_url_template:
                # 使用配置中定义的详情页 URL 模板
                url_tmpl = self.config.detail_url_template
                for k, v in item.items():
                    placeholder = '{' + str(k) + '}'
                    if placeholder in url_tmpl and v is not None:
                        url_tmpl = url_tmpl.replace(placeholder, str(v))
                if '{' not in url_tmpl:  # 所有占位符都已替换
                    detail_url = url_tmpl
                elif url_position_id:
                    # 兜底：API 字段名与模板占位符不匹配时，
                    # 用已识别的 ID 值替换剩余的占位符
                    # 例如模板 {jobId} 但 API 字段名是 id
                    url_tmpl = re.sub(r'\{[^}]+\}', url_position_id, url_tmpl, count=1)
                    if '{' not in url_tmpl:
                        detail_url = url_tmpl
                        logger.debug(
                            f"[{self.config.company_name}] URL 模板占位符兜底: "
                            f"用 url_position_id={url_position_id} 填充"
                        )

            # Workday externalPath: /job/... -> 详情页 URL
            if not detail_url and external_path_key:
                external_path = item.get(external_path_key)
                if isinstance(external_path, str) and external_path.strip().startswith('/'):
                    m = re.search(r'/wday/cxs/[^/]+/([^/]+)/jobs', api_url)
                    site_segment = m.group(1) if m else None
                    api_parsed = urlparse(api_url)
                    if site_segment:
                        detail_url = f"{api_parsed.scheme}://{api_parsed.netloc}/en-US/{site_segment}{external_path.strip()}"

            # link_key: API 返回的直接 URL（优先级低于 detail_url_template）
            if not detail_url and link_key:
                raw_link = item.get(link_key, '')
                if isinstance(raw_link, str) and raw_link.strip() and raw_link.strip().lower() not in ('none', 'null', 'undefined'):
                    raw_link = raw_link.strip()
                    if raw_link.startswith('http'):
                        _link_url = raw_link
                    elif raw_link.startswith('/'):
                        _link_url = f"{base_origin}{raw_link}"
                    else:
                        _link_url = urljoin(base_url, raw_link)
                    # 验证：跳过与列表页相同的 URL（可能是误匹配的 career_url）
                    _base_no_hash = base_url.split('#')[0].rstrip('/')
                    _link_no_hash = _link_url.split('#')[0].rstrip('/')
                    if _link_no_hash != _base_no_hash:
                        detail_url = _link_url
                    else:
                        logger.debug(
                            f"[{self.config.company_name}] 跳过 link_key URL（与列表页相同）: {_link_url[:80]}"
                        )

            # Some Ali-family APIs expose the exact detail path as positionUrl.
            # Use it even when the generic Ali host template guessed a different
            # route (for example Cainiao social jobs require /off-campus/...).
            if link_key:
                raw_link = item.get(link_key, '')
                if isinstance(raw_link, str) and raw_link.strip() and raw_link.strip().lower() not in ('none', 'null', 'undefined'):
                    raw_link = raw_link.strip()
                    if raw_link.startswith('http'):
                        _link_url = raw_link
                    elif raw_link.startswith('/'):
                        _link_url = f"{base_origin}{raw_link}"
                    else:
                        _link_url = urljoin(base_url, raw_link)
                    if _link_url and '/position-detail' in _link_url and _link_url != detail_url:
                        detail_url = _link_url

            # discovered URL pattern 兜底
            if not detail_url:
                discovered = getattr(self, '_discovered_url_pattern', None)
                if discovered:
                    pattern, field = discovered
                    val = str(item.get(field, '')).strip()
                    if val:
                        detail_url = pattern.replace('{__ID__}', val)
                # 如果还没有发现模板，留空——由 _resolve_urls_by_click_navigation 处理

            city_val = item.get(city_key) if city_key else ''
            # 优先使用带 Name 的城市字段，避免抓到 workPlaceList 这类编码 ID
            if city_key and str(city_key).lower() == 'workplacelist' and isinstance(item.get('workPlaceNameList'), list) and item.get('workPlaceNameList'):
                city_val = item.get('workPlaceNameList')
            elif not city_val and isinstance(item.get('workPlaceNameList'), list) and item.get('workPlaceNameList'):
                city_val = item.get('workPlaceNameList')
            if not city_val:
                for alt_key in (
                    'LocNames', 'locNames', 'locationNames', 'workPlaceNames', 'workPlaceNameList',
                    'addressName', 'addressDetail', 'addressDetailList', 'addressList', 'cityList'
                ):
                    if alt_key in item and item.get(alt_key):
                        city_val = item.get(alt_key)
                        break
            if isinstance(city_val, list):
                # 处理列表型城市（如美团 cityList: [{'name': '北京市', ...}]）
                names = []
                for c in city_val:
                    if isinstance(c, dict):
                        name = (c.get('name') or c.get('city') or c.get('cityName')
                                or c.get('addressDetail') or c.get('label') or '')
                        if isinstance(name, str) and name.strip():
                            names.append(name.strip())
                    elif c and str(c).strip():
                        names.append(str(c).strip())
                city_val = ', '.join(names)
            elif isinstance(city_val, dict):
                city_val = (city_val.get('name') or city_val.get('city')
                            or city_val.get('cityName') or city_val.get('addressDetail')
                            or city_val.get('label') or str(city_val))
            city_val = str(city_val).strip() if city_val else None

            # 注意：item.get(key) 当 key 存在但值为 None 时返回 None，
            # 需要用 `or ''` 避免 str(None) 产生字符串 "None"
            desc_val = str(item.get(desc_key) or '').strip() if desc_key else ''
            req_val = str(item.get(req_key) or '').strip() if req_key else ''
            # 清理 HTML 标签（如 <p><strong> 等）
            if desc_val:
                desc_val = self._strip_html_tags(desc_val)
            if req_val:
                req_val = self._strip_html_tags(req_val)
            # 过滤导航菜单文本被误抓为描述的情况
            if desc_val and self._is_nav_text(desc_val):
                logger.debug(
                    f"[{self.config.company_name}] 过滤导航文本描述: {desc_val[:60]}..."
                )
                desc_val = ''
            dept_val = str(item.get(dept_key) or '').strip() if dept_key else ''
            cat_val = str(item.get(category_key) or '').strip() if category_key else ''
            recruit_type_val = str(item.get(recruit_type_key) or '').strip() if recruit_type_key else ''

            # desc 为空时，尝试从 jobDuty / duty 等字段补充
            if not desc_val:
                duty_key = _find_key('duty', 'jobduty', 'jobcontent')
                if duty_key and duty_key != desc_key:
                    duty_raw = item.get(duty_key)
                    if duty_raw and isinstance(duty_raw, str) and duty_raw.strip():
                        desc_val = duty_raw.strip()
            if not desc_val:
                bullet_fields = item.get('bulletFields')
                if isinstance(bullet_fields, list):
                    useful_bullets = [str(x).strip() for x in bullet_fields if x and 'JR' not in str(x)]
                    if useful_bullets:
                        desc_val = '；'.join(useful_bullets)

            # 标准化经验要求：先解析 dict/数字，再映射为中文
            exp_raw = item.get(exp_key) if exp_key else None
            exp_val = self._normalize_experience_value(exp_raw)
            # 兜底：从 JD 文本中正则提取经验年份（优先于社招/校招推断）
            if not exp_val:
                jd_text = ' '.join(filter(None, [desc_val, req_val]))
                exp_val = self._extract_experience_from_text(jd_text)
            if not exp_val:
                exp_val = self._infer_experience_from_context(
                    recruit_type_val, self.config.career_url
                )

            # 标准化学历要求
            edu_raw = item.get(edu_key) if edu_key else None
            edu_val = self._normalize_education_value(edu_raw)

            job = JobItem(
                title=title,
                company=self.config.company_name,
                url=detail_url,
                source=self.SOURCE_NAME,
                source_id=source_id_val if source_id_val else None,
                city=city_val or None,
                description=desc_val or None,
                job_requirements=req_val or None,
                experience_required=exp_val or None,
                education_required=edu_val or None,
                job_type='full-time',
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
            )

            # 标签 - 过滤掉无意义的默认值
            if dept_val and not self._is_useless_tag(dept_val):
                job.tags.append(dept_val)
            if cat_val and not self._is_useless_tag(cat_val):
                job.tags.append(cat_val)

            # 提取技能
            full_text = ' '.join(filter(None, [desc_val, req_val]))
            if full_text:
                job.skills = self.extract_skills(full_text)

            # 薪资
            if job.salary_raw:
                job.salary_min, job.salary_max, _ = self.parse_salary(job.salary_raw)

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
        best = None
        best_score = 0
        best_url = None

        for resp in getattr(self, '_captured_api_responses', []):
            resp_url = resp['url'].lower()

            # 快速跳过明显不是职位列表的API
            if any(h in resp_url for h in self._JOB_API_URL_REJECT_HINTS):
                continue

            for arr in self._iter_arrays_in_json(resp['data']):
                if len(arr) < 2 or not isinstance(arr[0], dict):
                    continue
                score = self._score_as_job_list(arr)

                # URL加分：如果URL包含职位相关关键词
                if 'api.mokahr.com/v1/jobs' in resp_url or '/position/search' in resp_url:
                    score += 6
                elif any(h in resp_url for h in self._JOB_API_URL_BOOST_HINTS):
                    score += 2
                elif score < 5:
                    # 对未知 API 保守处理：字段分数不高且 URL 不像招聘接口时，
                    # 容易把新闻、车型、视频等列表误识别成职位。
                    continue

                if score > best_score:
                    best_score = score
                    best = arr
                    best_url = resp['url']

        # 至少需要3分（有title+id等）才认为是职位列表
        return (best, best_url) if best_score >= 5 else (None, None)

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

        keys_lower = {k: k.lower() for k in arr[0].keys()}
        key_names = set(keys_lower.values())
        num_keys = len(arr[0].keys())
        score = 0
        sample_items = [item for item in arr[:5] if isinstance(item, dict)]
        sample_values = [
            str(v).strip()
            for item in sample_items
            for v in item.values()
            if isinstance(v, str) and str(v).strip()
        ]

        # 字段数量惩罚：分类列表通常只有 2-6 个字段，真实职位列表有 7+ 个字段
        # 快手 /positions/label 返回的地点分类只有 10 个字段但不是职位
        if num_keys <= 3:
            score -= 5
        elif num_keys <= 4:
            score -= 4
        elif num_keys <= 6:
            score -= 2

        # 元数据/字典特征字段 (-5)：Code, CustomCode, OrderNumber, ParentId 等
        # 典型于配置/枚举数据（如腾讯 GetMultiDictionary 返回的 BG 列表，快手 /positions/label）
        meta_hints = ('code', 'customcode', 'ordernumber', 'parentid', 'sortorder', 'keyid',
                      'parentcode', 'typecode', 'ifactive', 'hasmore', 'sort', 'ids')  # 快手 label API 特征
        meta_count = sum(1 for k in key_names if any(h == k for h in meta_hints))
        if meta_count >= 2:
            score -= 6  # 多个元数据字段，几乎不可能是职位列表

        # 树形层级结构检测 (-8)：children, parentCode, parentTypeCode 等
        # 表明数据是层级分类/标签（如地点、职位类别树），而非扁平职位列表
        # 典型案例：快手 /positions/label 返回 {id, name, children, parentCode, ...}
        tree_hints = ('children', 'parentcode', 'parenttypecode', 'parentid',
                      'childcount', 'treelevel', 'treepath', 'childnodes')
        tree_count = sum(1 for k in key_names if any(h == k for h in tree_hints))
        if tree_count >= 1:
            score -= 8  # 有任何树形字段都几乎不可能是职位列表

        # 如果数据实际包含 children 子数组，进一步验证
        sample = arr[0]
        if isinstance(sample.get('children'), list) or isinstance(sample.get('Children'), list):
            score -= 10  # 铁证：包含子节点列表的一定是树形分类数据

        # 职位名称相关字段 (+3)
        title_hints = (
            'title', 'postname', 'positionname',
            'jobtitle', 'recruitpostname', 'post_name',
        )
        if any(h in k for k in key_names for h in title_hints):
            score += 3
        elif 'name' in key_names and num_keys >= 8:
            score += 1

        # ID相关字段 (+2)
        id_hints = ('id', 'postid', 'jobid', 'positionid', 'recruitpostid', 'post_id')
        if any(h in k for k in key_names for h in id_hints):
            score += 2

        # 地点相关字段 (+1)
        loc_hints = ('city', 'location', 'area', 'place', 'workplace', 'locationname')
        if any(h in k for k in key_names for h in loc_hints):
            score += 1

        # 描述/要求相关字段 (+1)
        desc_hints = ('description', 'desc', 'requirement', 'responsibility', 'duties', 'content',
                      'mainbusiness', 'mostlyduty', 'jobrequire', 'demand')
        if any(h in k for k in key_names for h in desc_hints):
            score += 1

        # 部门/类别相关字段 (+1)
        dept_hints = ('department', 'dept', 'category', 'team', 'businessgroup')
        if any(h in k for k in key_names for h in dept_hints):
            score += 1

        # 真实岗位值通常包含工程师/经理/专员/实习等职位词。
        # 只有 China/北京/上海 这类地区名的字典，即使有 name+id，也不能当岗位。
        job_title_terms = (
            '工程师', '开发', '算法', '产品', '运营', '设计', '测试', '数据',
            '经理', '专家', '顾问', '专员', '实习', '校招', '社招',
            'engineer', 'developer', 'manager', 'specialist', 'intern',
            'analyst', 'designer', 'consultant', 'researcher',
        )
        if any(term in value.lower() for value in sample_values for term in job_title_terms):
            score += 3

        location_only_terms = {
            'china', 'mainland china', 'global', 'beijing', 'shanghai', 'shenzhen',
            'guangzhou', 'hangzhou', 'chengdu', 'wuhan', 'nanjing', 'xian',
            '北京', '上海', '深圳', '广州', '杭州', '成都', '武汉', '南京', '西安',
            '中国', '全国', '海外',
        }
        name_like_keys = [
            k for k in keys_lower
            if keys_lower[k] in ('name', 'cityname', 'locationname', 'areaname', 'countryname')
            or keys_lower[k].endswith(('cityname', 'locationname', 'areaname', 'countryname'))
        ]
        if name_like_keys and sample_values:
            name_values = []
            for item in sample_items:
                for k in name_like_keys:
                    v = item.get(k)
                    if isinstance(v, str) and v.strip():
                        name_values.append(v.strip().lower())
            if name_values and all(v in location_only_terms for v in name_values[:5]):
                score -= 8

        # 明显非招聘列表的字段组合：车型、资讯、视频、媒体素材等。
        non_job_hints = (
            'car_type', 'carmodel', 'cartype', 'vehicle', 'coverimg', 'coverimgurl',
            'releaseTime'.lower(), 'publishdate', 'pubdate', 'bvid', 'aid', 'videos',
            'pic', 'duration', 'owner', 'stat', 'material', 'information',
            'longitude', 'latitude', 'province', 'country',
            'hasmore', 'ids',
        )
        if any(h in k for k in key_names for h in non_job_hints):
            score -= 6

        return score

    # ---- 数据标准化 ----

    _EDUCATION_MAP = {
        'bachelor': '本科', 'undergraduate': '本科', 'bsc': '本科',
        'bachelor_above': '本科及以上', 'bachelor_or_above': '本科及以上',
        'master': '硕士', 'msc': '硕士', 'graduate': '硕士',
        'master_above': '硕士及以上', 'master_or_above': '硕士及以上',
        'phd': '博士', 'doctor': '博士', 'doctorate': '博士', 'postdoc': '博士后',
        'phd_above': '博士及以上', 'phd_or_above': '博士及以上',
        'mba': 'MBA',
        'college': '大专', 'associate': '大专', 'junior_college': '大专',
        'college_above': '大专及以上', 'college_or_above': '大专及以上',
        'high_school': '高中', 'highschool': '高中',
        'vocational': '中专/中技',
        'unlimited': '不限', 'none': '不限', 'null': '不限', 'no_limit': '不限',
    }

    # 聚合器 display_name 使用的 useless 值（从 host 解析出的无意义名称）
    _USELESS_TAG_VALUES = {
        'careers', 'career', 'talent', 'recruit', 'hiring', 'join', 'jobs', 'job',
        'default', 'none', 'null', 'undefined', '', 'n/a', 'na',
    }

    @staticmethod
    def _normalize_experience_value(raw) -> str:
        """将 API 返回的经验要求值标准化为中文可读格式。

        支持格式:
            {'from': 3, 'to': None}  -> '3年以上'
            {'from': 1, 'to': 3}     -> '1-3年'
            {'from': 0, 'to': None}  -> '不限'
            5                        -> '5年以上'
            '3-5年'                  -> '3-5年' (已经是中文，原样返回)
        """
        if not raw:
            return ''

        # 已经是可读的中文字符串
        if isinstance(raw, str):
            s = raw.strip()
            # 过滤掉 str(dict) 的形式，如 "{'from': 3, 'to': None}"
            if s.startswith('{') and 'from' in s:
                try:
                    import ast
                    raw = ast.literal_eval(s)
                except Exception:
                    return s
            elif any(c in s for c in '年以上经验'):
                return s  # 已经是中文格式
            else:
                # 纯数字字符串
                try:
                    num = int(float(s))
                    return f'{num}年以上' if num > 0 else '不限'
                except ValueError:
                    return s

        if isinstance(raw, dict):
            fr = raw.get('from') or raw.get('min') or 0
            to = raw.get('to') or raw.get('max')
            try:
                fr = int(fr) if fr else 0
            except (ValueError, TypeError):
                fr = 0
            try:
                to = int(to) if to else None
            except (ValueError, TypeError):
                to = None

            if fr == 0 and not to:
                return '不限'
            if to:
                return f'{fr}-{to}年'
            return f'{fr}年以上'

        if isinstance(raw, (int, float)):
            v = int(raw)
            return f'{v}年以上' if v > 0 else '不限'

        return str(raw)

    # 学历关键词：用于从长文本中提取学历要求
    _EDUCATION_KEYWORDS_RE = re.compile(
        r'(博士后|博士|硕士|MBA|本科|大专|高中|中专|中技'
        r'|bachelor|master|phd|doctor|mba|college|associate'
        r'|undergraduate|graduate|postdoc)',
        re.IGNORECASE,
    )

    @classmethod
    def _normalize_education_value(cls, raw) -> str:
        """将 API 返回的学历要求映射为中文。

        'bachelor' -> '本科',  'master' -> '硕士' 等。
        如果原始值过长（>20字符），说明可能是误匹配的长文本（如任职要求），
        此时尝试从中提取学历关键词，提取不到则返回空。
        """
        if not raw:
            return ''
        s = str(raw).strip()
        s_lower = s.lower().replace(' ', '_')

        # 精确匹配已知映射
        mapped = cls._EDUCATION_MAP.get(s_lower)
        if mapped:
            return mapped

        # 如果原始值较短（<=20字符），可能是未知的学历枚举，原样返回
        if len(s) <= 20:
            return s

        # 原始值过长（>20字符）：很可能是误匹配的任职要求文本
        # 尝试从中提取学历关键词
        m = cls._EDUCATION_KEYWORDS_RE.search(s)
        if m:
            kw = m.group(1).strip().lower().replace(' ', '_')
            return cls._EDUCATION_MAP.get(kw, m.group(1).strip())

        # 无法识别为学历，返回空
        return ''

    @staticmethod
    def _strip_html_tags(text: str) -> str:
        """去除文本中的 HTML 标签，保留纯文本内容。

        处理 API 返回的 HTML 格式描述（如 <p><strong>岗位职责</strong></p>...）。
        使用 BeautifulSoup 解析以正确处理嵌套标签和实体字符。
        """
        if text is None:
            return text
        text = html.unescape(str(text)).replace("\xa0", " ")
        if not text:
            return text
        has_tag = bool(re.search(r"</?[A-Za-z][^>]*>", text))
        if not has_tag:
            return re.sub(r"[ \t]{2,}", " ", text).strip()
        try:
            soup = BeautifulSoup(text, 'html.parser')
            # get_text 会将 <br> <p> 等块级标签转换为换行
            cleaned = soup.get_text(separator='\n', strip=True)
            # 合并连续空行
            cleaned = re.sub(r'\n{3,}', '\n\n', cleaned)
            cleaned = re.sub(r"[ \t]{2,}", " ", cleaned)
            return cleaned.strip()
        except Exception:
            # 回退：用正则去除标签
            return re.sub(r"[ \t]{2,}", " ", re.sub(r'<[^>]+>', '', text)).strip()

    def _clean_job_text_fields(self, job: JobItem) -> JobItem:
        """Normalize HTML-rich text fields before validation or persistence."""
        for field_name in (
            "title",
            "company",
            "url",
            "city",
            "salary_raw",
            "company_size",
            "company_industry",
            "experience_required",
            "education_required",
            "job_type",
            "remote_type",
            "source_id",
            "publisher_name",
            "contact_email",
            "contact_phone",
            "contact_wechat",
            "contact_info",
            "company_address",
            "application_url",
        ):
            value = getattr(job, field_name, None)
            if value is not None and not isinstance(value, str):
                setattr(job, field_name, str(value))

        for field_name in (
            "description",
            "job_requirements",
            "job_responsibilities",
            "benefits",
            "company_intro",
        ):
            value = getattr(job, field_name, None)
            if isinstance(value, str) and value:
                cleaned = self._strip_html_tags(value)
                max_chars = self._MAX_JOB_TEXT_CHARS.get(field_name)
                if max_chars and len(cleaned) > max_chars:
                    logger.warning(
                        f"[{self.config.company_name}] {field_name} too long; "
                        f"truncating from chars={len(cleaned)} "
                        f"bytes={len(cleaned.encode('utf-8'))} to chars={max_chars}; "
                        f"title={getattr(job, 'title', None)!r} source_id={getattr(job, 'source_id', None)!r}"
                    )
                    cleaned = cleaned[:max_chars].rstrip()
                setattr(job, field_name, cleaned)
        return job

    # 导航菜单关键词：当描述文本中包含多个这些词时，判定为误抓的导航文本
    _NAV_KEYWORDS = (
        '首页', '社会招聘', '校园招聘', '客服招聘', '工作地点',
        '登录', '登 录', '注册', 'Global Recruitment', 'Blog',
        '个人中心', '我的申请', '投递记录',
    )

    @classmethod
    def _is_nav_text(cls, text: str) -> bool:
        """判断文本是否为误抓的页面导航菜单内容。

        当文本中包含 3 个及以上导航关键词时，判定为导航文本。
        """
        if not text:
            return False
        count = sum(1 for kw in cls._NAV_KEYWORDS if kw in text)
        return count >= 3

    @classmethod
    def _is_useless_tag(cls, tag: str) -> bool:
        """判断 tag 是否是无意义的默认值（包括纯数字、ID 格式）。"""
        if not tag:
            return True
        stripped = tag.strip()
        if not stripped:
            return True
        # 纯数字（如美团API中的 jobUnionId / 分类ID 被误当作 tag）
        if stripped.isdigit():
            return True
        # 字母+纯数字的 ID 格式（如 vivo 的 "M1718986166464483330"）
        if len(stripped) > 10 and stripped[0].isalpha() and stripped[1:].isdigit():
            return True
        return stripped.lower() in cls._USELESS_TAG_VALUES

    # ---- 从 JD 文本中提取经验年份 ----

    _EXP_PATTERNS = [
        # "3-5年" / "3~5年" / "3至5年" / "3到5年"
        re.compile(r'(\d{1,2})\s*[-~～至到]\s*(\d{1,2})\s*年(?:以上|及以上|\+)?(?:\s*(?:工作|相关|从业|行业|项目)?(?:经验|经历))?'),
        # "3年以上" / "3年及以上" / "3年+"
        re.compile(r'(\d{1,2})\s*年\s*(?:以上|及以上|\+)'),
        # "至少3年" / "最少3年"
        re.compile(r'(?:至少|最少|不少于|不低于)\s*(\d{1,2})\s*年'),
        # 英文: "3+ years" / "3 years"
        re.compile(r'(\d{1,2})\+?\s*years?\s*(?:of\s+)?(?:experience|exp)?', re.IGNORECASE),
    ]

    @classmethod
    def _extract_experience_from_text(cls, text: str) -> str:
        """从 JD 描述/要求文本中正则提取经验年份要求。

        Returns:
            匹配到的经验字符串（如 '3-5年'、'5年以上'），未匹配到返回空字符串。
        """
        if not text:
            return ''

        for pattern in cls._EXP_PATTERNS:
            m = pattern.search(text)
            if m:
                groups = m.groups()
                if len(groups) == 2 and groups[1]:
                    # 范围: 3-5年
                    lo, hi = int(groups[0]), int(groups[1])
                    if 0 < lo <= 20 and 0 < hi <= 30 and lo <= hi:
                        return f'{lo}-{hi}年'
                elif len(groups) >= 1 and groups[0]:
                    num = int(groups[0])
                    if 0 < num <= 20:
                        return f'{num}年以上'
        return ''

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
            if 'campustype=social' in url_lower or '/social' in url_lower or '/experienced' in url_lower:
                return '社招'
            if 'campustype=internship' in url_lower or '/intern' in url_lower:
                return '实习'

        # 3. 从 URL 中的招聘类型关键词推断（如 highlightType=social）
        if url_lower:
            if 'highlighttype=social' in url_lower or 'type=social' in url_lower:
                return '社招'
            # 百度: /jobs/detail/SOCIAL/ 路径
            if '/social/' in url_lower:
                return '社招'

        # 4. 从 tags 推断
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

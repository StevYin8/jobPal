#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Local-only scraper dashboard.

This intentionally does not import or start app.main. It is a small local
operations surface for the Mac mini scraper worker.
"""
from __future__ import annotations

import json
import os
import re
import sys
import asyncio
import base64
import html
import hmac
import hashlib
import shutil
import subprocess
import threading
import signal
import time
import uuid
import secrets
from decimal import Decimal
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, Iterable, Optional
from urllib.parse import quote, unquote, urljoin, urlparse

APP_DIR = Path(__file__).resolve().parents[2]
if str(APP_DIR) not in sys.path:
    sys.path.insert(0, str(APP_DIR))

import httpx
from bs4 import BeautifulSoup
from dotenv import load_dotenv
from fastapi import FastAPI, File, HTTPException, Request, Response, UploadFile
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import String, cast, desc, func, inspect, or_, text
from sqlalchemy.exc import SQLAlchemyError
from loguru import logger

from app.config import get_settings
from app.services.scraper.sources.company_configs import (
    COMPANY_BATCHES,
    COMPANY_BATCH_DISPLAY,
    COMPANY_BATCH_SIZE,
    COMPANY_CATEGORIES,
    CANDIDATE_COMPANY_CONFIGS,
    get_all_company_ids,
    get_config_by_id,
)
from app.services.scraper.sources.company_candidate_urls import get_company_career_candidates


load_dotenv(APP_DIR / ".env", override=False)

# Keep direct `python scripts/local/scraper_dashboard.py` launches on the same
# local runtime files as scripts/local/run_scraper_dashboard.sh.
os.environ.setdefault("SCRAPER_LOCK_FILE", str(APP_DIR / ".local" / "jobpal_scraper_worker.lock"))
os.environ.setdefault("SCRAPER_STATE_FILE", str(APP_DIR / ".local" / "jobpal_scraper_state.json"))
os.environ.setdefault("SCRAPER_CONTROL_FILE", str(APP_DIR / ".local" / "scraper_controls.env"))
os.environ.setdefault("SCRAPER_RUNTIME_STATUS_FILE", str(APP_DIR / ".local" / "scraper_runtime_status.json"))
os.environ.setdefault("LOG_DIR", str(APP_DIR / "logs"))

settings = get_settings()
_ssh_tunnel = None
_original_db_url = settings.db_url
CONTROL_FILE = APP_DIR / ".local" / "scraper_controls.env"
COMPANY_VALIDATION_DIR = APP_DIR / ".local" / "company_validation"
COMPANY_CONFIGS_FILE = APP_DIR / "app" / "services" / "scraper" / "sources" / "company_configs.py"
COMPANY_IMAGE_UPLOAD_DIR = APP_DIR / "app" / "web" / "assets" / "company-uploads"
COMPANY_IMAGE_UPLOAD_URL_PREFIX = "/web-assets/company-uploads"
COMPANY_JOB_ONLY_PREFIX = "job-company-"
JD_MIN_LENGTH = 20
COMPANY_PROFILE_CACHE_TTL_SECONDS = 7 * 24 * 3600
COMPANY_PROFILE_FETCH_TIMEOUT_SECONDS = 12
LOGO_DEV_TOKEN = (os.environ.get("LOGO_DEV_TOKEN") or "").strip()
BRANDFETCH_CLIENT_ID = (os.environ.get("BRANDFETCH_CLIENT_ID") or "").strip()
LOGO_SOURCE_BLOCKED_DOMAINS = (
    "feishu.cn",
    "jobs.feishu.cn",
    "mokahr.com",
    "moka.cn",
    "zhaopin.com",
    "zhaopin.cn",
    "51job.com",
    "liepin.com",
    "bosszhipin.com",
    "lagou.com",
    "kanzhun.com",
    "hotjob.cn",
    "italent.cn",
    "beisen.com",
    "hirede.com",
    "zhiye.com",
    "zhaopin.com.cn",
    "campusphere.net",
    "ctguqmx.com",
    "ncss.cn",
    "newjobs.com.cn",
    "careerintlinc.com",
    "edu.cn",
    "edu",
    "ac.cn",
)
EXTERNAL_LOGO_SOURCES = {"logo_dev_domain", "brandfetch_domain"}
TEXT_ONLY_PROFILE_SOURCE_DOMAINS = (
    "baike.baidu.com",
    "zh.wikipedia.org",
    "wikipedia.org",
    "baike.sogou.com",
    "baike.so.com",
)
COMPANY_PROFILE_ENTITY_KEYWORDS = (
    "公司",
    "企业",
    "集团",
    "股份",
    "有限公司",
    "Corporation",
    "Inc.",
    "Limited",
    "Ltd",
    "Group",
    "Technology",
    "Technologies",
    "互联网",
    "科技",
    "平台",
    "App",
    "APP",
    "应用",
    "品牌",
    "业务",
    "产品",
    "服务",
    "成立",
    "总部",
    "上市",
    "知识服务",
    "互联网教育",
)
NON_COMPANY_PROFILE_ENTITY_KEYWORDS = (
    "电视剧",
    "电视连续剧",
    "电影",
    "综艺",
    "动画",
    "漫画",
    "小说",
    "歌曲",
    "专辑",
    "音乐",
    "剧集",
    "月九剧",
    "主演",
    "导演",
    "播出",
    "上映",
    "角色",
    "节目",
)
PLATFORM_PROFILE_MARKERS = (
    "moka",
    "北森",
    "beisen",
    "飞书招聘",
    "feishu",
    "智联招聘",
    "zhaopin",
    "前程无忧",
    "51job",
    "猎聘",
    "liepin",
    "boss直聘",
    "bosszhipin",
    "登录",
    "登陆",
    "login",
    "sign in",
    "职位搜索",
    "招聘",
    "careers",
    "jobs",
    "404",
    "not found",
    "页面不存在",
    "访问验证",
    "安全验证",
)
PROFILE_RECRUITING_PLACEHOLDER_PATTERNS = (
    r"^(?:加入|到).{2,80}(?:开启|开始)你的新工作$",
    r"^加入.{2,80}$",
    r"^开启你的新工作$",
)
_manual_run_processes: Dict[str, subprocess.Popen] = {}
_dashboard_logging_configured = False
_database_status_lock = threading.Lock()
_company_validation_lock = asyncio.Lock()
_company_profile_prefetch_lock = threading.Lock()
_company_profile_prefetch_thread: Optional[threading.Thread] = None
_company_profile_prefetch_state: Dict[str, Any] = {
    "running": False,
    "processed": 0,
    "total": 0,
    "succeeded": 0,
    "failed": 0,
    "skipped": 0,
    "current_company_id": None,
    "current_company_name": None,
    "started_at": None,
    "updated_at": None,
    "finished_at": None,
    "mode": None,
    "refresh": False,
    "error": None,
    "recent_results": [],
}
COMPANY_CANDIDATE_META = {
    candidate["id"]: candidate
    for candidate in get_company_career_candidates()
}

CRAWLER_DISPLAY = {
    **{
        source: {
            "label": display.get("label", source),
            "description": display.get("description", ""),
        }
        for source, display in COMPANY_BATCH_DISPLAY.items()
    },
    "guopin": {"label": "国聘", "description": "平台型爬虫，不使用公司白名单"},
    "eleduck": {"label": "Eleduck", "description": "平台型爬虫，不使用公司白名单"},
}

COUNTRY_CITY_KEYWORDS: Dict[str, list[str]] = {
    "中国": ["中国", "北京", "上海", "广州", "深圳", "杭州", "成都", "武汉", "西安", "南京", "苏州", "重庆", "天津", "长沙", "厦门", "青岛", "合肥", "郑州", "宁波", "无锡", "佛山", "东莞", "珠海", "大连", "沈阳", "济南", "福州", "昆明", "南昌", "南宁", "贵阳", "哈尔滨", "长春", "石家庄", "太原", "呼和浩特", "兰州", "乌鲁木齐", "海口", "拉萨", "银川", "西宁", "香港", "澳门", "台湾"],
    "美国": ["美国", "United States", "USA", "US", "New York", "San Francisco", "San Jose", "Seattle", "Los Angeles", "Boston", "Austin", "Chicago", "Washington", "Mountain View", "Palo Alto", "Cupertino", "Sunnyvale"],
    "加拿大": ["加拿大", "Canada", "Toronto", "Vancouver", "Montreal", "Ottawa"],
    "英国": ["英国", "United Kingdom", "UK", "London", "Cambridge", "Manchester"],
    "澳大利亚": ["澳大利亚", "Australia", "Sydney", "Melbourne", "Brisbane"],
    "新加坡": ["新加坡", "Singapore"],
    "日本": ["日本", "Japan", "Tokyo", "Osaka", "京都"],
    "韩国": ["韩国", "Korea", "Seoul"],
    "德国": ["德国", "Germany", "Berlin", "Munich", "Frankfurt", "Hamburg"],
    "法国": ["法国", "France", "Paris"],
    "印度": ["印度", "India", "Bangalore", "Bengaluru", "Hyderabad", "Mumbai", "Delhi"],
    "巴西": ["巴西", "Brazil", "Sao Paulo", "São Paulo", "Rio de Janeiro"],
}

CHINA_PROVINCE_CITY_MAP: Dict[str, list[str]] = {
    "北京": ["北京"],
    "天津": ["天津"],
    "上海": ["上海"],
    "重庆": ["重庆"],
    "河北": ["石家庄", "唐山", "秦皇岛", "邯郸", "邢台", "保定", "张家口", "承德", "沧州", "廊坊", "衡水"],
    "山西": ["太原", "大同", "阳泉", "长治", "晋城", "朔州", "晋中", "运城", "忻州", "临汾", "吕梁"],
    "内蒙古": ["呼和浩特", "包头", "乌海", "赤峰", "通辽", "鄂尔多斯", "呼伦贝尔", "巴彦淖尔", "乌兰察布", "兴安盟", "锡林郭勒盟", "阿拉善盟"],
    "辽宁": ["沈阳", "大连", "鞍山", "抚顺", "本溪", "丹东", "锦州", "营口", "阜新", "辽阳", "盘锦", "铁岭", "朝阳", "葫芦岛"],
    "吉林": ["长春", "吉林", "四平", "辽源", "通化", "白山", "松原", "白城", "延边"],
    "黑龙江": ["哈尔滨", "齐齐哈尔", "鸡西", "鹤岗", "双鸭山", "大庆", "伊春", "佳木斯", "七台河", "牡丹江", "黑河", "绥化", "大兴安岭"],
    "江苏": ["南京", "无锡", "徐州", "常州", "苏州", "南通", "连云港", "淮安", "盐城", "扬州", "镇江", "泰州", "宿迁"],
    "浙江": ["杭州", "宁波", "温州", "嘉兴", "湖州", "绍兴", "金华", "衢州", "舟山", "台州", "丽水"],
    "安徽": ["合肥", "芜湖", "蚌埠", "淮南", "马鞍山", "淮北", "铜陵", "安庆", "黄山", "滁州", "阜阳", "宿州", "六安", "亳州", "池州", "宣城"],
    "福建": ["福州", "厦门", "莆田", "三明", "泉州", "漳州", "南平", "龙岩", "宁德"],
    "江西": ["南昌", "景德镇", "萍乡", "九江", "新余", "鹰潭", "赣州", "吉安", "宜春", "抚州", "上饶"],
    "山东": ["济南", "青岛", "淄博", "枣庄", "东营", "烟台", "潍坊", "济宁", "泰安", "威海", "日照", "临沂", "德州", "聊城", "滨州", "菏泽"],
    "河南": ["郑州", "开封", "洛阳", "平顶山", "安阳", "鹤壁", "新乡", "焦作", "濮阳", "许昌", "漯河", "三门峡", "南阳", "商丘", "信阳", "周口", "驻马店", "济源"],
    "湖北": ["武汉", "黄石", "十堰", "宜昌", "襄阳", "鄂州", "荆门", "孝感", "荆州", "黄冈", "咸宁", "随州", "恩施", "仙桃", "潜江", "天门", "神农架"],
    "湖南": ["长沙", "株洲", "湘潭", "衡阳", "邵阳", "岳阳", "常德", "张家界", "益阳", "郴州", "永州", "怀化", "娄底", "湘西"],
    "广东": ["广州", "韶关", "深圳", "珠海", "汕头", "佛山", "江门", "湛江", "茂名", "肇庆", "惠州", "梅州", "汕尾", "河源", "阳江", "清远", "东莞", "中山", "潮州", "揭阳", "云浮"],
    "广西": ["南宁", "柳州", "桂林", "梧州", "北海", "防城港", "钦州", "贵港", "玉林", "百色", "贺州", "河池", "来宾", "崇左"],
    "海南": ["海口", "三亚", "三沙", "儋州"],
    "四川": ["成都", "自贡", "攀枝花", "泸州", "德阳", "绵阳", "广元", "遂宁", "内江", "乐山", "南充", "眉山", "宜宾", "广安", "达州", "雅安", "巴中", "资阳", "阿坝", "甘孜", "凉山"],
    "贵州": ["贵阳", "六盘水", "遵义", "安顺", "毕节", "铜仁", "黔西南", "黔东南", "黔南"],
    "云南": ["昆明", "曲靖", "玉溪", "保山", "昭通", "丽江", "普洱", "临沧", "楚雄", "红河", "文山", "西双版纳", "大理", "德宏", "怒江", "迪庆"],
    "西藏": ["拉萨", "日喀则", "昌都", "林芝", "山南", "那曲", "阿里"],
    "陕西": ["西安", "铜川", "宝鸡", "咸阳", "渭南", "延安", "汉中", "榆林", "安康", "商洛"],
    "甘肃": ["兰州", "嘉峪关", "金昌", "白银", "天水", "武威", "张掖", "平凉", "酒泉", "庆阳", "定西", "陇南", "临夏", "甘南"],
    "青海": ["西宁", "海东", "海北", "黄南", "海南", "果洛", "玉树", "海西"],
    "宁夏": ["银川", "石嘴山", "吴忠", "固原", "中卫"],
    "新疆": ["乌鲁木齐", "克拉玛依", "吐鲁番", "哈密", "昌吉", "博尔塔拉", "巴音郭楞", "阿克苏", "克孜勒苏", "喀什", "和田", "伊犁", "塔城", "阿勒泰", "石河子", "阿拉尔", "图木舒克", "五家渠", "北屯", "铁门关", "双河", "可克达拉", "昆玉", "胡杨河"],
    "香港": ["香港"],
    "澳门": ["澳门"],
    "台湾": ["台北", "新北", "桃园", "台中", "台南", "高雄", "基隆", "新竹", "嘉义"],
}
CHINA_STANDARD_CITIES: list[str] = []
for _province, _cities in CHINA_PROVINCE_CITY_MAP.items():
    CHINA_STANDARD_CITIES.extend(_cities)
CHINA_STANDARD_CITY_SET = set(CHINA_STANDARD_CITIES)

COMPANY_CATEGORY_LABELS = {
    "tech_giant": "互联网大厂",
    "second_tier_tech": "独角兽/新经济",
    "game": "游戏文娱",
    "ai_chip": "AI/芯片",
    "hardware": "硬件设备",
    "ev_auto": "新能源汽车",
    "central_soe": "央国企",
    "state_bank": "国有银行",
    "foreign": "外企科技",
}

def _infer_country_from_city_text(city_text: str) -> Optional[str]:
    text_value = str(city_text or "").strip()
    if not text_value:
        return None
    lower_text = text_value.lower()
    for country, keywords in COUNTRY_CITY_KEYWORDS.items():
        if any(str(keyword).lower() in lower_text for keyword in keywords):
            return country
    if re.search(r"[\u4e00-\u9fff]", text_value):
        return "中国"
    return None

def _extract_standard_china_cities(city_text: str) -> list[str]:
    text_value = str(city_text or "").strip()
    if not text_value:
        return []
    matches: list[str] = []
    for city in CHINA_STANDARD_CITIES:
        if city in text_value or f"{city}市" in text_value:
            matches.append(city)
    for province, cities in CHINA_PROVINCE_CITY_MAP.items():
        if province in text_value and len(cities) == 1 and cities[0] not in matches:
            matches.append(cities[0])
    return list(dict.fromkeys(matches))

def _bool_env(name: str, default: bool) -> bool:
    value = os.environ.get(name)
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "on"}


def _db_url_for_display(url: str) -> str:
    return re.sub(r"://([^:/@]+):([^@]+)@", r"://\1:***@", url)


def _start_dashboard_ssh_tunnel(local_bind_port: Optional[int] = None) -> Dict[str, Any]:
    """Start an SSH tunnel before app.database creates its SQLAlchemy engine."""
    global settings, _ssh_tunnel

    tunnel_info: Dict[str, Any] = {
        "enabled": bool(settings.use_ssh_tunnel),
        "active": False,
        "local_bind_host": None,
        "local_bind_port": None,
        "remote_bind_host": None,
        "remote_bind_port": None,
        "error": None,
    }
    if not settings.use_ssh_tunnel:
        return tunnel_info

    source_db_url = _original_db_url
    match = re.match(r"mysql\+pymysql://([^:]+):([^@]+)@([^:/]+):(\d+)/([^?]+)(.*)", source_db_url)
    if not match:
        tunnel_info["error"] = "DB_URL format is not supported for SSH tunneling"
        return tunnel_info

    user, password, remote_host, remote_port, database_name, query = match.groups()
    remote_port_int = int(remote_port)

    try:
        from sshtunnel import SSHTunnelForwarder

        ssh_pkey = settings.ssh_pkey if settings.ssh_pkey and Path(settings.ssh_pkey).exists() else None
        bind_address = ("127.0.0.1", int(local_bind_port or 0))
        _ssh_tunnel = SSHTunnelForwarder(
            (settings.ssh_host, settings.ssh_port),
            ssh_username=settings.ssh_user,
            ssh_pkey=ssh_pkey,
            ssh_password=None if ssh_pkey else settings.ssh_passphrase or None,
            ssh_private_key_password=settings.ssh_passphrase or None,
            remote_bind_address=(remote_host, remote_port_int),
            local_bind_address=bind_address,
            set_keepalive=30.0,
        )
        _ssh_tunnel.start()
        local_port = int(_ssh_tunnel.local_bind_port)
        local_db_url = (
            f"mysql+pymysql://{user}:{quote(unquote(password), safe='')}"
            f"@127.0.0.1:{local_port}/{database_name}{query}"
        )
        os.environ["DB_URL"] = local_db_url
        get_settings.cache_clear()
        settings = get_settings()
        tunnel_info.update(
            {
                "active": True,
                "local_bind_host": "127.0.0.1",
                "local_bind_port": local_port,
                "remote_bind_host": remote_host,
                "remote_bind_port": remote_port_int,
            }
        )
    except Exception as exc:
        tunnel_info["error"] = str(exc)
    return tunnel_info


TUNNEL_INFO = _start_dashboard_ssh_tunnel()

from app.database import SessionLocal, engine  # noqa: E402
from app.models.ai_usage import AILog, AIUsageMonthly  # noqa: E402
from app.models.job import CompanyProfile, Job, JobScrapeLog, SearchQueryLog  # noqa: E402
from app.models.membership_entitlement import MembershipEntitlement  # noqa: E402
from app.models.payment_order import PaymentOrder  # noqa: E402
from app.models.redeem_code import RedeemCode  # noqa: E402
from app.models.saved_job import SavedJob  # noqa: E402
from app.models.user import User  # noqa: E402
from app.models.user_sync import UserChatSession, UserInterview, UserJob, UserResume  # noqa: E402
from app.services.agent.knowledge_base_service import KnowledgeBaseService, extract_uploaded_knowledge_text  # noqa: E402
from app.services.sms_service import SmsService  # noqa: E402
from app.services.job_service import ScrapeLogService  # noqa: E402
from app.services.scheduler import ALL_SUPPORTED_SOURCES, JobScrapeScheduler  # noqa: E402
from app.api.routes.agent import router as agent_router  # noqa: E402
from app.api.routes.agent_memory import router as agent_memory_router  # noqa: E402
from app.api.routes.auth import (  # noqa: E402
    hash_password as account_hash_password,
    router as auth_router,
    verify_password as verify_account_password,
)
from app.api.routes.career_profile import router as career_profile_router  # noqa: E402
from app.api.routes.chat import router as chat_router  # noqa: E402
from app.api.routes.jojo_tools import router as jojo_tools_router  # noqa: E402
from app.api.routes.payment import PRODUCTS, _safe_json_dumps, recompute_user_membership, router as payment_router, update_user_pro_status  # noqa: E402
from app.api.routes.redeem_code import create_custom_redeem_bonus_entitlement, is_lifetime_user, normalize_code_text, sync_expired_status_if_needed, write_redemption_log  # noqa: E402
from app.api.routes.public_job import router as public_job_router  # noqa: E402
from app.api.routes.resume_library import router as resume_library_router  # noqa: E402
from app.api.routes.saved_jobs import router as saved_jobs_router  # noqa: E402
from app.api.routes.sync import router as sync_router  # noqa: E402

app = FastAPI(
    title="JobPal Local Scraper Dashboard",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)
app.mount(
    "/web-assets",
    StaticFiles(directory=APP_DIR / "app" / "web" / "assets"),
    name="web-assets",
)
app.include_router(public_job_router, prefix="/api")
app.include_router(chat_router, prefix="/api")
app.include_router(payment_router, prefix="/api")
app.include_router(auth_router, prefix="/api")
app.include_router(career_profile_router, prefix="/api")
app.include_router(resume_library_router, prefix="/api")
app.include_router(saved_jobs_router, prefix="/api")
app.include_router(sync_router, prefix="/api")
app.include_router(agent_memory_router, prefix="/api")
app.include_router(agent_router, prefix="/api")
app.include_router(jojo_tools_router, prefix="/api")

DASHBOARD_ADMIN_USER_ID = 21
DASHBOARD_ADMIN_PHONE = "19821191299"
DASHBOARD_PROTECTED_PREFIX = "/api/admin/scraper/dashboard"
DASHBOARD_AUTH_PREFIX = f"{DASHBOARD_PROTECTED_PREFIX}/auth"
DASHBOARD_LOGIN_PATH = f"{DASHBOARD_PROTECTED_PREFIX}/login"
DASHBOARD_PAGE_PATHS = frozenset(
    {
        DASHBOARD_PROTECTED_PREFIX,
        f"{DASHBOARD_PROTECTED_PREFIX}/jobs",
        f"{DASHBOARD_PROTECTED_PREFIX}/companies",
        f"{DASHBOARD_PROTECTED_PREFIX}/home",
        f"{DASHBOARD_PROTECTED_PREFIX}/production",
        f"{DASHBOARD_PROTECTED_PREFIX}/rag-knowledge",
        f"{DASHBOARD_PROTECTED_PREFIX}/subscriptions",
    }
)


@app.exception_handler(HTTPException)
async def dashboard_http_exception_handler(request: Request, exc: HTTPException):
    if request.url.path.startswith("/api/admin/scraper/dashboard/subscriptions"):
        _configure_dashboard_file_logging()
        logger.warning(
            "[dashboard] subscription request rejected | method={} | path={} | status={} | detail={}",
            request.method,
            request.url.path,
            exc.status_code,
            exc.detail,
        )
    return JSONResponse(status_code=exc.status_code, content={"ok": False, "detail": exc.detail})


@app.exception_handler(Exception)
async def dashboard_unhandled_exception_handler(request: Request, exc: Exception):
    _configure_dashboard_file_logging()
    logger.exception(
        "[dashboard] unhandled request error | method={} | path={} | error={}",
        request.method,
        request.url.path,
        exc,
    )
    return JSONResponse(status_code=500, content={"ok": False, "detail": "服务暂不可用，请查看 dashboard 日志"})

SCHEDULE_PRESETS = {
    "hourly": {"label": "每小时一次", "cron": "0 * * * *"},
    "every_2_hours": {"label": "每 2 小时一次", "cron": "0 */2 * * *"},
    "every_6_hours": {"label": "每 6 小时一次", "cron": "0 */6 * * *"},
    "daily": {"label": "每天一次", "cron": "0 1 * * *"},
    "weekly": {"label": "每周一次", "cron": "0 1 * * 1"},
}


def _dashboard_tunnel_is_active() -> bool:
    return (
        not settings.use_ssh_tunnel
        or (
            _ssh_tunnel is not None
            and bool(getattr(_ssh_tunnel, "is_active", False))
            and bool(getattr(_ssh_tunnel, "is_alive", False))
        )
    )


def _ensure_dashboard_database_connection() -> None:
    """Restart the local SSH tunnel and clear pooled DB sockets if the tunnel died."""
    global TUNNEL_INFO, _ssh_tunnel
    if _dashboard_tunnel_is_active():
        return

    previous_port = TUNNEL_INFO.get("local_bind_port") if isinstance(TUNNEL_INFO, dict) else None
    if _ssh_tunnel is not None:
        try:
            _ssh_tunnel.stop()
        except Exception:
            pass
        _ssh_tunnel = None

    logger.warning("[dashboard] SSH tunnel is inactive; restarting local DB tunnel")
    TUNNEL_INFO = _start_dashboard_ssh_tunnel(local_bind_port=previous_port)
    engine.dispose()
    if not _dashboard_tunnel_is_active():
        raise RuntimeError(f"SSH tunnel is inactive: {TUNNEL_INFO.get('error')}")


def _dashboard_safe_error_text(exc: Exception, max_length: int = 360) -> str:
    text_value = " ".join(str(exc).split())
    text_value = re.sub(r"://([^:/@]+):([^@]+)@", r"://\1:***@", text_value)
    return text_value[:max_length]


def _dashboard_database_failure_detail(operation: str, exc: Exception) -> Dict[str, Any]:
    raw = str(exc)
    lower = raw.lower()
    if "can't connect" in lower or "connection refused" in lower or "lost connection" in lower:
        reason = "数据库连接失败或 SSH tunnel 已断开"
        suggestion = "请重试一次；如果仍失败，请重启本地 scraper dashboard，确认 MySQL/SSH tunnel 正常。"
    elif "unknown column" in lower or "doesn't exist" in lower or "data truncated" in lower:
        reason = "数据库表结构与当前代码不一致"
        suggestion = "请执行会员/支付相关迁移，重点检查 payment_orders 与 membership_entitlements。"
    else:
        reason = "数据库写入失败"
        suggestion = "订单和权益写入已回滚，请查看 dashboard 日志里的完整异常。"
    return {
        "message": "0 元开通会员失败",
        "operation": operation,
        "reason": reason,
        "suggestion": suggestion,
        "tables": "payment_orders, membership_entitlements, users",
        "log_hint": "JobPal-backend/logs/jobpal-scraper-dashboard.log",
        "technical_detail": _dashboard_safe_error_text(exc),
    }


def _dashboard_open_subscription_db(operation: str):
    try:
        _ensure_dashboard_database_connection()
        return SessionLocal()
    except Exception as exc:
        logger.exception(
            "[dashboard] subscription database unavailable | operation={} | error={}",
            operation,
            exc,
        )
        raise HTTPException(
            status_code=503,
            detail=_dashboard_database_failure_detail(operation, exc),
        )


def _now() -> datetime:
    return datetime.now()


def _iso(value: Optional[datetime]) -> Optional[str]:
    if not value:
        return None
    return value.isoformat()


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(data: str) -> bytes:
    padding = "=" * (-len(data) % 4)
    return base64.urlsafe_b64decode((data + padding).encode("ascii"))


def _dashboard_hash_password(password: str) -> str:
    return account_hash_password(password)


def _dashboard_verify_password(password: str, password_hash: str) -> bool:
    return verify_account_password(password, password_hash)


def _dashboard_create_access_token(user_id: int, provider_user_id: str) -> str:
    header = {"alg": "HS256", "typ": "JWT"}
    now = int(time.time())
    payload = {
        "user_id": int(user_id),
        "provider_user_id": provider_user_id,
        "exp": now + 30 * 24 * 3600,
        "iat": now,
    }
    signing_input = ".".join(
        [
            _b64url_encode(json.dumps(header, separators=(",", ":")).encode("utf-8")),
            _b64url_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8")),
        ]
    )
    signature = hmac.new(str(settings.secret_key or "your-secret-key-change-in-production").encode("utf-8"), signing_input.encode("ascii"), hashlib.sha256).digest()
    return f"{signing_input}.{_b64url_encode(signature)}"


def _dashboard_verify_token(token: str) -> Dict[str, Any]:
    try:
        header_b64, payload_b64, signature_b64 = token.split(".", 2)
        signing_input = f"{header_b64}.{payload_b64}"
        expected = hmac.new(str(settings.secret_key or "your-secret-key-change-in-production").encode("utf-8"), signing_input.encode("ascii"), hashlib.sha256).digest()
        if not hmac.compare_digest(_b64url_encode(expected), signature_b64):
            raise ValueError("bad signature")
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
        if int(payload.get("exp") or 0) < int(time.time()):
            raise ValueError("expired")
        return payload
    except Exception:
        raise HTTPException(status_code=401, detail="无效的Token")


def _mask_phone(phone: Optional[str]) -> str:
    if not phone:
        return ""
    return f"{phone[:3]}****{phone[-4:]}" if len(phone) >= 7 else phone


def _auth_header_from_request(request: Request) -> str:
    authorization = request.headers.get("Authorization", "")
    if authorization:
        return authorization
    token = request.cookies.get("jobpal_dashboard_token")
    return f"Bearer {token}" if token else ""


def _current_dashboard_user(request: Request, db, required: bool = True) -> Optional[User]:
    authorization = _auth_header_from_request(request)
    if not authorization:
        if required:
            raise HTTPException(status_code=401, detail="未登录")
        return None
    if not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="未登录")
    payload = _dashboard_verify_token(authorization.replace("Bearer ", "", 1).strip())
    user = db.query(User).filter(User.id == payload.get("user_id")).first()
    if not user:
        raise HTTPException(status_code=401, detail="用户不存在")
    return user


def _optional_dashboard_user(request: Request, db) -> Optional[User]:
    try:
        return _current_dashboard_user(request, db, required=False)
    except HTTPException:
        return None


def _dashboard_user_phone(user: Optional[User]) -> str:
    if not user:
        return ""
    return str(user.phone or user.provider_user_id or "").strip()


def _is_dashboard_admin_user(user: Optional[User]) -> bool:
    if not user:
        return False
    try:
        user_id = int(user.id)
    except (TypeError, ValueError):
        return False
    return user_id == DASHBOARD_ADMIN_USER_ID and _dashboard_user_phone(user) == DASHBOARD_ADMIN_PHONE


def _dashboard_user_public_payload(user: User) -> Dict[str, Any]:
    return {
        "user_id": int(user.id),
        "phone": user.phone,
        "phone_masked": _mask_phone(user.phone),
        "nickname": user.nickname,
        "email": user.email,
        "job_intention": user.job_intention,
        "is_pro": bool(user.is_pro),
        "pro_type": user.pro_type,
        "is_dashboard_admin": _is_dashboard_admin_user(user),
    }


def _load_dashboard_gate_user(request: Request) -> User:
    if not _auth_header_from_request(request):
        raise HTTPException(status_code=401, detail="未登录")
    _ensure_dashboard_database_connection()
    db = SessionLocal()
    try:
        return _current_dashboard_user(request, db, required=True)
    finally:
        db.close()


def _dashboard_page_request(request: Request) -> bool:
    normalized_path = request.url.path.rstrip("/") or "/"
    dashboard_pages = frozenset(path.rstrip("/") or "/" for path in DASHBOARD_PAGE_PATHS)
    return request.method in {"GET", "HEAD"} and normalized_path in dashboard_pages


def _dashboard_login_page_html(
    message: str = "请先登录 JobPal 看板。",
    next_path: str = f"{DASHBOARD_PROTECTED_PREFIX}/home",
) -> str:
    safe_message = html.escape(message or "请先登录 JobPal 看板。")
    safe_admin = html.escape(_mask_phone(DASHBOARD_ADMIN_PHONE))
    next_json = json.dumps(next_path or f"{DASHBOARD_PROTECTED_PREFIX}/home", ensure_ascii=False)
    return f"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 看板登录</title>
  <style>
    :root {{ color-scheme: dark; --bg:#080e18; --panel:#101928; --soft:#0d1524; --text:#eef5ff; --muted:#9eabc0; --border:#26354c; --blue:#80b4ff; --red:#fb7185; }}
    * {{ box-sizing:border-box; }}
    body {{ min-height:100vh; margin:0; display:grid; place-items:center; background:var(--bg); color:var(--text); font:14px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; padding:24px; }}
    main {{ width:min(420px,100%); border:1px solid var(--border); border-radius:8px; background:var(--panel); padding:24px; box-shadow:0 24px 80px rgba(0,0,0,.28); }}
    .brand {{ color:var(--blue); font-size:28px; font-weight:850; margin-bottom:20px; }}
    h1 {{ margin:0 0 8px; font-size:24px; line-height:1.2; letter-spacing:0; }}
    p {{ margin:0 0 20px; color:var(--muted); }}
    [hidden] {{ display:none !important; }}
    .mode-tabs {{ display:grid; grid-template-columns:1fr 1fr; gap:8px; margin:18px 0 4px; padding:4px; border:1px solid var(--border); border-radius:8px; background:var(--soft); }}
    .mode-tab {{ min-height:34px; border:0; border-radius:6px; background:transparent; color:var(--muted); }}
    .mode-tab.active {{ background:var(--panel); color:var(--blue); box-shadow:0 0 0 1px var(--border); }}
    label {{ display:grid; gap:6px; margin-top:12px; color:var(--muted); font-size:12px; font-weight:760; }}
    input {{ width:100%; min-height:42px; border:1px solid var(--border); border-radius:8px; background:var(--soft); color:var(--text); padding:0 12px; font:inherit; }}
    .actions {{ display:grid; grid-template-columns:1fr 1fr; gap:10px; margin-top:16px; }}
    .actions.password-mode {{ grid-template-columns:1fr; }}
    button {{ min-height:42px; border:1px solid var(--border); border-radius:8px; background:var(--soft); color:var(--text); font:inherit; font-weight:800; cursor:pointer; }}
    button.primary {{ border-color:var(--blue); background:var(--blue); color:#071120; }}
    .status {{ min-height:20px; margin-top:12px; color:var(--muted); }}
    .status.error {{ color:var(--red); }}
  </style>
</head>
<body>
  <main>
    <div class="brand">JobPal</div>
    <h1>看板登录</h1>
    <p>{safe_message} 仅管理员账号 {safe_admin} 可访问。</p>
    <label>手机号<input id="phone" inputmode="tel" maxlength="11" autocomplete="tel" placeholder="管理员手机号" /></label>
    <div class="mode-tabs" role="tablist" aria-label="登录方式">
      <button id="passwordModeButton" class="mode-tab active" type="button" role="tab" aria-selected="true" onclick="setLoginMode('password')">密码登录</button>
      <button id="codeModeButton" class="mode-tab" type="button" role="tab" aria-selected="false" onclick="setLoginMode('code')">验证码登录</button>
    </div>
    <label id="passwordField">密码<input id="password" type="password" autocomplete="current-password" placeholder="管理员密码" /></label>
    <label id="codeField" hidden>验证码<input id="code" inputmode="numeric" maxlength="6" autocomplete="one-time-code" placeholder="6 位验证码" /></label>
    <div id="actions" class="actions password-mode">
      <button id="sendCodeButton" type="button" onclick="sendCode()" hidden>发送验证码</button>
      <button class="primary" type="button" onclick="login()">登录</button>
    </div>
    <div id="status" class="status"></div>
  </main>
  <script>
    const nextPath = {next_json};
    let loginMode = "password";
    function setStatus(text, isError=false) {{
      const el = document.getElementById("status");
      el.textContent = text || "";
      el.className = `status${{isError ? " error" : ""}}`;
    }}
    function setLoginMode(mode) {{
      loginMode = mode === "code" ? "code" : "password";
      document.getElementById("passwordField").hidden = loginMode !== "password";
      document.getElementById("codeField").hidden = loginMode !== "code";
      document.getElementById("sendCodeButton").hidden = loginMode !== "code";
      document.getElementById("actions").classList.toggle("password-mode", loginMode === "password");
      document.getElementById("passwordModeButton").classList.toggle("active", loginMode === "password");
      document.getElementById("codeModeButton").classList.toggle("active", loginMode === "code");
      document.getElementById("passwordModeButton").setAttribute("aria-selected", String(loginMode === "password"));
      document.getElementById("codeModeButton").setAttribute("aria-selected", String(loginMode === "code"));
      setStatus("");
      window.setTimeout(() => {{
        document.getElementById(loginMode === "password" ? "password" : "code")?.focus();
      }}, 0);
    }}
    async function readJson(res) {{
      try {{ return await res.json(); }} catch {{ return {{ detail: `HTTP ${{res.status}}` }}; }}
    }}
    async function sendCode() {{
      const phone = document.getElementById("phone").value.trim();
      setStatus("正在发送验证码...");
      const res = await fetch("{DASHBOARD_AUTH_PREFIX}/send-code", {{
        method: "POST",
        headers: {{"Content-Type": "application/json"}},
        body: JSON.stringify({{ phone }})
      }});
      const data = await readJson(res);
      setStatus(data.message || data.detail || data.error || (res.ok ? "验证码已发送" : "发送失败"), !res.ok);
    }}
    async function login() {{
      const phone = document.getElementById("phone").value.trim();
      const code = document.getElementById("code").value.trim();
      const password = document.getElementById("password").value;
      const payload = loginMode === "password"
        ? {{ mode: "password", phone, password }}
        : {{ mode: "code", phone, code }};
      setStatus("正在登录...");
      const res = await fetch("{DASHBOARD_AUTH_PREFIX}/login", {{
        method: "POST",
        headers: {{"Content-Type": "application/json"}},
        body: JSON.stringify(payload)
      }});
      const data = await readJson(res);
      if (!res.ok || !data.success) {{
        setStatus(data.detail || data.error || "登录失败", true);
        return;
      }}
      const target = String(nextPath || "{DASHBOARD_PROTECTED_PREFIX}/home");
      location.href = target.startsWith("{DASHBOARD_PROTECTED_PREFIX}") ? target : "{DASHBOARD_PROTECTED_PREFIX}/home";
    }}
    document.getElementById("code").addEventListener("keydown", event => {{ if (event.key === "Enter") login(); }});
    document.getElementById("password").addEventListener("keydown", event => {{ if (event.key === "Enter") login(); }});
    document.getElementById("phone").addEventListener("keydown", event => {{ if (event.key === "Enter") document.getElementById(loginMode === "password" ? "password" : "code").focus(); }});
    setLoginMode("password");
  </script>
</body>
</html>"""


def _dashboard_auth_block_response(request: Request, message: str, status_code: int) -> Response:
    if _dashboard_page_request(request):
        next_path = request.url.path
        if request.url.query:
            next_path = f"{next_path}?{request.url.query}"
        response = HTMLResponse(_dashboard_login_page_html(message, next_path), status_code=status_code)
    else:
        response = JSONResponse({"ok": False, "error": message, "detail": message}, status_code=status_code)
    response.delete_cookie("jobpal_dashboard_token")
    return response


@app.middleware("http")
async def dashboard_admin_gate_middleware(request: Request, call_next):
    path = request.url.path
    if (
        not path.startswith(DASHBOARD_PROTECTED_PREFIX)
        or path == DASHBOARD_LOGIN_PATH
        or path == DASHBOARD_AUTH_PREFIX
        or path.startswith(f"{DASHBOARD_AUTH_PREFIX}/")
        or request.method == "OPTIONS"
    ):
        return await call_next(request)

    try:
        user = _load_dashboard_gate_user(request)
    except HTTPException as exc:
        return _dashboard_auth_block_response(request, str(exc.detail or "请先登录 JobPal 看板。"), exc.status_code)
    except Exception as exc:
        logger.exception("[dashboard] admin gate failed | path={} | error={}", path, exc)
        return _dashboard_auth_block_response(request, "管理员校验失败，请稍后重试。", 503)

    if not _is_dashboard_admin_user(user):
        return _dashboard_auth_block_response(
            request,
            f"当前账号没有 JobPal 看板管理员权限，仅允许 {DASHBOARD_ADMIN_PHONE}（用户 ID {DASHBOARD_ADMIN_USER_ID}）访问。",
            403,
        )

    request.state.dashboard_user_id = int(user.id)
    return await call_next(request)


def _login_payload(user: User, message: str = "登录成功") -> Dict[str, Any]:
    return {
        "success": True,
        "message": message,
        "user_id": int(user.id),
        "anonymous_id": user.provider_user_id,
        "phone": user.phone,
        "phone_masked": _mask_phone(user.phone),
        "nickname": user.nickname,
        "email": user.email,
        "job_intention": user.job_intention,
        "job_intention_detail": json.loads(user.job_intention_detail) if user.job_intention_detail else None,
        "ai_consent": bool(user.ai_consent),
        "is_pro": bool(user.is_pro),
        "pro_type": user.pro_type,
        "pro_expire_at": _iso(user.pro_expire_at),
        "is_dashboard_admin": _is_dashboard_admin_user(user),
        "token": _dashboard_create_access_token(user.id, user.provider_user_id),
    }


def _city_to_list(city: Any) -> list[str]:
    if isinstance(city, list):
        return [str(item) for item in city if item]
    if city:
        return [str(city)]
    return []


def _job_to_dashboard_item(job: Job, saved_ids: Optional[set[int]] = None, include_description_limit: int = 500) -> Dict[str, Any]:
    city_list = _city_to_list(job.city)
    return {
        "id": int(job.id),
        "title": job.title,
        "company": job.company,
        "city": ", ".join(city_list) if city_list else None,
        "city_list": city_list,
        "source": job.source,
        "salary_min": job.salary_min,
        "salary_max": job.salary_max,
        "salary_raw": job.salary_raw,
        "is_remote": bool(job.is_remote),
        "job_type": job.job_type,
        "experience_required": job.experience_required,
        "education_required": job.education_required,
        "company_size": job.company_size,
        "company_industry": job.company_industry,
        "tags": job.tags or [],
        "skills": job.skills or [],
        "description": (job.description or "")[:include_description_limit],
        "url": job.url,
        "pub_date": _iso(job.pub_date),
        "created_at": _iso(job.created_at),
        "updated_at": _iso(job.updated_at),
        "is_saved": bool(saved_ids and int(job.id) in saved_ids),
    }


def _nullable_text(value: Any) -> Optional[str]:
    if value is None:
        return None
    text_value = str(value).strip()
    return text_value or None


def _optional_int(value: Any) -> Optional[int]:
    if value is None or str(value).strip() == "":
        return None
    return int(float(str(value).strip()))


def _payload_bool(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    return str(value or "").strip().lower() in {"1", "true", "yes", "y", "on", "是", "启用", "有效"}


def _payload_list(value: Any) -> list[str]:
    if value is None:
        return []
    if isinstance(value, list):
        return [str(item).strip() for item in value if str(item or "").strip()]
    raw = str(value).strip()
    if not raw:
        return []
    if raw.startswith("["):
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, list):
                return [str(item).strip() for item in parsed if str(item or "").strip()]
        except Exception:
            pass
    return [item.strip() for item in re.split(r"[,，、/\n]+", raw) if item.strip()]


def _job_search_text(job: Job) -> str:
    parts: list[str] = []
    for value in (
        job.title,
        job.company,
        job.source,
        job.salary_raw,
        job.company_size,
        job.company_industry,
        job.experience_required,
        job.education_required,
        job.job_type,
        job.description,
        job.benefits,
        job.company_intro,
        job.job_requirements,
        job.job_responsibilities,
        job.company_address,
        job.publisher_name,
    ):
        if value:
            parts.append(str(value))
    parts.extend(_city_to_list(job.city))
    parts.extend(str(item) for item in (job.tags or []) if item)
    parts.extend(str(item) for item in (job.skills or []) if item)
    return "\n".join(parts)[:50000]


def _refresh_job_search_fields(job: Job) -> None:
    job.title_normalized = (job.title or "").strip().lower() or None
    job.company_normalized = (job.company or "").strip().lower() or None
    job.search_text = _job_search_text(job)
    job.updated_at = _now()


def _job_to_admin_item(job: Job) -> Dict[str, Any]:
    item = _job_to_dashboard_item(job, include_description_limit=200000)
    item.update(
        {
            "benefits": job.benefits,
            "company_intro": job.company_intro,
            "job_requirements": job.job_requirements,
            "job_responsibilities": job.job_responsibilities,
            "source_id": job.source_id,
            "publisher_name": job.publisher_name,
            "contact_email": job.contact_email,
            "contact_phone": job.contact_phone,
            "contact_wechat": job.contact_wechat,
            "company_address": job.company_address,
            "application_url": job.application_url,
            "is_active": bool(job.is_active),
            "inactive_reason": job.inactive_reason,
            "link_check_status": job.link_check_status,
            "link_check_reason": job.link_check_reason,
            "link_checked_at": _iso(job.link_checked_at),
            "view_count": int(job.view_count or 0),
            "apply_count": int(job.apply_count or 0),
            "last_scraped_at": _iso(job.last_scraped_at),
        }
    )
    return item


def _company_job_key(company_name: str) -> str:
    return COMPANY_JOB_ONLY_PREFIX + _b64url_encode(str(company_name).encode("utf-8"))


def _company_name_from_job_key(company_id: str) -> Optional[str]:
    if not company_id.startswith(COMPANY_JOB_ONLY_PREFIX):
        return None
    try:
        return _b64url_decode(company_id.removeprefix(COMPANY_JOB_ONLY_PREFIX)).decode("utf-8")
    except Exception:
        return None


def _company_profile_storage_id(company_id: str) -> str:
    if len(company_id) <= 100:
        return company_id
    job_company_name = _company_name_from_job_key(company_id)
    digest = hashlib.sha1(str(job_company_name or company_id).encode("utf-8")).hexdigest()[:32]
    return f"{COMPANY_JOB_ONLY_PREFIX}{digest}"


def _company_admin_entry(company_id: str) -> Dict[str, Any]:
    job_company_name = _company_name_from_job_key(company_id)
    if job_company_name:
        return {
            "id": company_id,
            "name": job_company_name,
            "name_en": None,
            "url": None,
            "career_url": None,
            "category": "数据库公司",
            "group": "数据库公司",
            "integrated": False,
            "in_whitelist": False,
            "job_only": True,
        }
    if company_id in COMPANY_CANDIDATE_META or get_config_by_id(company_id):
        entry = _company_entry(company_id)
    else:
        entry = {"id": company_id, "name": company_id, "name_en": None, "category": None, "group": None}
    entry["integrated"] = bool(get_config_by_id(company_id))
    entry["in_whitelist"] = company_id in _whitelist_ids()
    entry["job_only"] = False
    return entry


def _company_profile_admin_dict(profile: Optional[CompanyProfile], company: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    company = company or {}
    if not profile:
        return {
            "company_id": company.get("id"),
            "company_name": company.get("name"),
            "company_name_en": company.get("name_en"),
            "category": company.get("category") or company.get("group"),
            "title": company.get("name"),
            "description": None,
            "image_url": None,
            "image_source": None,
            "source_url": company.get("url") or company.get("career_url"),
            "source_label": None,
            "confidence": "low",
            "status": "pending",
            "review_status": "auto",
            "error_message": None,
            "fetched_at": None,
            "expires_at": None,
            "updated_at": None,
            "from_database": False,
        }
    return {
        "company_id": profile.company_id,
        "company_name": profile.company_name,
        "company_name_en": profile.company_name_en,
        "category": profile.category,
        "title": profile.title,
        "description": profile.description,
        "image_url": profile.image_url,
        "image_source": profile.image_source,
        "source_url": profile.source_url,
        "source_label": profile.source_label,
        "confidence": profile.confidence,
        "status": profile.status,
        "review_status": profile.review_status,
        "error_message": profile.error_message,
        "fetched_at": _iso(profile.fetched_at),
        "expires_at": _iso(profile.expires_at),
        "created_at": _iso(profile.created_at),
        "updated_at": _iso(profile.updated_at),
        "from_database": True,
        "raw_payload": profile.raw_payload if isinstance(profile.raw_payload, dict) else {},
    }


def _company_profile_for_admin(db, company_id: str, company: Dict[str, Any]) -> Optional[CompanyProfile]:
    profile_id = _company_profile_storage_id(company_id)
    profile = db.query(CompanyProfile).filter(CompanyProfile.company_id == profile_id).first()
    if profile:
        return profile
    company_name = str(company.get("name") or "").strip()
    if company_name:
        return db.query(CompanyProfile).filter(CompanyProfile.company_name == company_name).first()
    return None


def _company_job_stats(db, names: Iterable[str]) -> Dict[str, Any]:
    clean_names = sorted({str(name).strip() for name in names if str(name or "").strip()})
    if not clean_names:
        return {
            "total_jobs": 0,
            "active_jobs": 0,
            "latest_created_at": None,
            "latest_updated_at": None,
            "company_size": None,
            "company_industry": None,
            "sample_jobs": [],
        }
    base = db.query(Job).filter(Job.company.in_(clean_names))
    total = int(base.count())
    active = int(base.filter(Job.is_active == True).count())
    latest_created = base.with_entities(func.max(Job.created_at)).scalar()
    latest_updated = base.with_entities(func.max(Job.updated_at)).scalar()
    size = (
        db.query(Job.company_size)
        .filter(Job.company.in_(clean_names), Job.company_size.isnot(None))
        .group_by(Job.company_size)
        .order_by(desc(func.count(Job.id)))
        .limit(1)
        .scalar()
    )
    industry = (
        db.query(Job.company_industry)
        .filter(Job.company.in_(clean_names), Job.company_industry.isnot(None))
        .group_by(Job.company_industry)
        .order_by(desc(func.count(Job.id)))
        .limit(1)
        .scalar()
    )
    sample_jobs = base.order_by(desc(Job.created_at)).limit(12).all()
    return {
        "total_jobs": total,
        "active_jobs": active,
        "latest_created_at": _iso(latest_created),
        "latest_updated_at": _iso(latest_updated),
        "company_size": size,
        "company_industry": industry,
        "sample_jobs": [_job_to_dashboard_item(job, include_description_limit=120) for job in sample_jobs],
    }


def _duration_seconds(started_at: Optional[datetime], finished_at: Optional[datetime] = None) -> Optional[int]:
    if not started_at:
        return None
    end = finished_at or _now()
    return max(0, int((end - started_at).total_seconds()))


def _human_duration(seconds: Optional[int]) -> str:
    if seconds is None:
        return "-"
    seconds = max(0, int(seconds))
    hours, rem = divmod(seconds, 3600)
    minutes, secs = divmod(rem, 60)
    if hours:
        return f"{hours}h {minutes}m {secs}s"
    if minutes:
        return f"{minutes}m {secs}s"
    return f"{secs}s"


def _pid_running(pid: Optional[int]) -> bool:
    if not pid:
        return False
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def _read_json_file(path: str) -> Dict[str, Any]:
    if not str(path or "").strip():
        return {}
    file_path = Path(path)
    if not file_path.exists():
        return {}
    if not file_path.is_file():
        return {}
    try:
        return json.loads(file_path.read_text(encoding="utf-8"))
    except Exception as exc:
        return {"error": str(exc)}


def _read_worker_lock() -> Dict[str, Any]:
    lock_path = Path(settings.scraper_lock_file)
    return _read_lock_file(lock_path)


def _source_lock_path(source: str) -> Path:
    base_path = Path(settings.scraper_lock_file)
    lock_source = source.replace("/", "_").replace(":", "_")
    return base_path.with_name(f"{base_path.stem}.{lock_source}{base_path.suffix}")


def _read_source_lock(source: str) -> Dict[str, Any]:
    return _read_lock_file(_source_lock_path(source))


def _read_lock_file(lock_path: Path) -> Dict[str, Any]:
    result: Dict[str, Any] = {
        "path": str(lock_path),
        "exists": lock_path.exists(),
        "pid": None,
        "pid_running": False,
        "created_at": None,
        "runtime_seconds": None,
        "runtime_human": "-",
        "error": None,
    }
    if not lock_path.exists():
        return result

    try:
        raw = lock_path.read_text(encoding="utf-8").strip()
        payload = json.loads(raw) if raw else {}
        pid = int(payload.get("pid")) if payload.get("pid") else None
        created_at_raw = payload.get("created_at")
        created_at = datetime.fromisoformat(created_at_raw) if created_at_raw else None
        runtime = _duration_seconds(created_at)
        result.update(
            {
                "pid": pid,
                "pid_running": _pid_running(pid),
                "created_at": created_at_raw,
                "runtime_seconds": runtime,
                "runtime_human": _human_duration(runtime),
            }
        )
    except Exception as exc:
        result["error"] = str(exc)
    return result


def _read_tail_lines(path: Path, max_lines: int = 120) -> Dict[str, Any]:
    result: Dict[str, Any] = {
        "path": str(path),
        "exists": path.exists(),
        "size_bytes": 0,
        "lines": [],
        "error": None,
    }
    if not path.exists():
        return result
    try:
        result["size_bytes"] = path.stat().st_size
        with path.open("rb") as file:
            file.seek(0, os.SEEK_END)
            end = file.tell()
            block_size = 8192
            data = b""
            while end > 0 and data.count(b"\n") <= max_lines:
                read_size = min(block_size, end)
                end -= read_size
                file.seek(end)
                data = file.read(read_size) + data
        text = data.decode("utf-8", errors="replace")
        result["lines"] = text.splitlines()[-max_lines:]
    except Exception as exc:
        result["error"] = str(exc)
    return result


def _read_local_logs() -> Dict[str, Any]:
    log_dir = Path(os.environ.get("LOG_DIR") or "logs")
    if not log_dir.is_absolute():
        log_dir = APP_DIR / log_dir
    files = {"worker": log_dir / "jobpal-scraper-worker.log"}
    return {name: _read_tail_lines(path) for name, path in files.items()}


def _read_cpu_times() -> Optional[tuple[int, int]]:
    try:
        with Path("/proc/stat").open("r", encoding="utf-8") as file:
            parts = file.readline().split()[1:]
        values = [int(value) for value in parts[:8]]
        idle = values[3] + (values[4] if len(values) > 4 else 0)
        return sum(values), idle
    except Exception:
        pass
    try:
        output = os.popen("top -l 1 -n 0 2>/dev/null | grep 'CPU usage'").read()
        match = re.search(r"([\d.]+)% user,\s*([\d.]+)% sys", output)
        if not match:
            return None
        used = int((float(match.group(1)) + float(match.group(2))) * 100)
        total = 10000
        return total, total - used
    except Exception:
        return None


def _local_cpu_percent() -> Optional[float]:
    try:
        import psutil  # type: ignore

        return round(float(psutil.cpu_percent(interval=0.1)), 1)
    except Exception:
        pass
    if sys.platform == "darwin":
        try:
            output = os.popen("ps -A -o %cpu= 2>/dev/null").read()
            total = sum(float(line.strip() or 0) for line in output.splitlines() if line.strip())
            cpu_count = os.cpu_count() or 1
            if total > 0:
                return round(max(0.0, min(100.0, total / cpu_count)), 1)
        except Exception:
            pass
        try:
            load1, _, _ = os.getloadavg()
            cpu_count = os.cpu_count() or 1
            return round(max(0.0, min(100.0, (load1 / cpu_count) * 100)), 1)
        except Exception:
            return None
    first = _read_cpu_times()
    if not first:
        return None
    import time

    time.sleep(0.1)
    second = _read_cpu_times()
    if not second:
        return None
    total_delta = second[0] - first[0]
    idle_delta = second[1] - first[1]
    if total_delta <= 0:
        return None
    return round(max(0.0, min(100.0, (1 - idle_delta / total_delta) * 100)), 1)


def _local_memory_status() -> Dict[str, Any]:
    if sys.platform == "darwin":
        try:
            output = os.popen("vm_stat").read()
            page_size = 4096
            first_line = output.splitlines()[0] if output else ""
            if "page size of" in first_line:
                page_size = int(first_line.split("page size of", 1)[1].split("bytes", 1)[0].strip())
            try:
                total_bytes = int(subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True).strip())
            except Exception:
                total_bytes = 0
                try:
                    import psutil  # type: ignore

                    total_bytes = int(psutil.virtual_memory().total)
                except Exception:
                    pass
            values: Dict[str, int] = {}
            for line in output.splitlines():
                match = re.match(r"(.+?):\s+(\d+)\.", line.strip())
                if match:
                    values[match.group(1)] = int(match.group(2))
            active_pages = values.get("Pages active", 0)
            wired_pages = values.get("Pages wired down", 0)
            compressed_pages = values.get("Pages occupied by compressor", 0)
            free_like_pages = (
                values.get("Pages free", 0)
                + values.get("Pages inactive", 0)
                + values.get("Pages speculative", 0)
            )
            used_pages = active_pages + wired_pages + compressed_pages
            used_bytes = used_pages * page_size
            available_bytes = max(0, free_like_pages * page_size)
            if total_bytes <= 0:
                total_bytes = used_bytes + available_bytes
            return {
                "total_bytes": total_bytes,
                "used_bytes": used_bytes,
                "available_bytes": available_bytes,
                "percent": round((used_bytes / total_bytes) * 100, 1) if total_bytes else None,
                "source": "darwin_vm_stat_non_reclaimable",
            }
        except Exception:
            pass
    try:
        import psutil  # type: ignore

        memory = psutil.virtual_memory()
        return {
            "total_bytes": int(memory.total),
            "used_bytes": int(memory.used),
            "available_bytes": int(memory.available),
            "percent": round(float(memory.percent), 1),
            "source": "psutil_virtual_memory",
        }
    except Exception:
        pass
    return {"total_bytes": None, "used_bytes": None, "available_bytes": None, "percent": None, "source": None}


def _local_machine_status() -> Dict[str, Any]:
    disk = shutil.disk_usage(str(APP_DIR))
    return {
        "cpu_percent": _local_cpu_percent(),
        "memory": _local_memory_status(),
        "disk": {
            "total_bytes": int(disk.total),
            "used_bytes": int(disk.used),
            "free_bytes": int(disk.free),
            "percent": round((disk.used / disk.total) * 100, 1) if disk.total else None,
        },
    }


def _configure_dashboard_file_logging() -> None:
    global _dashboard_logging_configured
    if _dashboard_logging_configured:
        return
    log_dir = Path(os.environ.get("LOG_DIR") or "logs")
    if not log_dir.is_absolute():
        log_dir = APP_DIR / log_dir
    log_dir.mkdir(parents=True, exist_ok=True)
    logger.add(
        str(log_dir / "jobpal-scraper-worker.log"),
        level=settings.log_level.upper(),
        format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | {name}:{function}:{line} - {message}",
        rotation="10 MB",
        retention="7 days",
        compression="gz",
        enqueue=True,
    )
    _dashboard_logging_configured = True


def _log_to_dict(log: JobScrapeLog) -> Dict[str, Any]:
    duration = log.duration_seconds
    if log.status == "running":
        duration = _duration_seconds(log.started_at)
    crawler_id = _source_to_crawler_type(str(log.source or ""), _batch_source_ids())
    crawler_display = _crawler_display(crawler_id) if crawler_id else {"label": str(log.source or ""), "description": ""}
    return {
        "id": log.id,
        "source": log.source,
        "crawler_type": crawler_id,
        "crawler_label": crawler_display["label"],
        "keyword": log.keyword,
        "city": log.city,
        "total_found": int(log.total_found or 0),
        "new_added": int(log.new_added or 0),
        "updated": int(log.updated or 0),
        "failed": int(log.failed or 0),
        "status": log.status,
        "error_message": log.error_message,
        "started_at": _iso(log.started_at),
        "finished_at": _iso(log.finished_at),
        "duration_seconds": duration,
        "duration_human": _human_duration(duration),
    }


def _crawler_display(crawler_id: str) -> Dict[str, str]:
    display = CRAWLER_DISPLAY.get(crawler_id) or {}
    return {
        "label": str(display.get("label") or crawler_id),
        "description": str(display.get("description") or ""),
    }


def _company_display_name(company_id: str) -> str:
    config = get_config_by_id(company_id)
    if config:
        return config.company_name
    meta = COMPANY_CANDIDATE_META.get(company_id) or {}
    return str(meta.get("company_name") or meta.get("name") or company_id)


def _sum_logs(db, since: Optional[datetime] = None) -> Dict[str, int]:
    query = db.query(
        func.count(JobScrapeLog.id),
        func.coalesce(func.sum(JobScrapeLog.total_found), 0),
        func.coalesce(func.sum(JobScrapeLog.new_added), 0),
        func.coalesce(func.sum(JobScrapeLog.updated), 0),
        func.coalesce(func.sum(JobScrapeLog.failed), 0),
    )
    if since:
        query = query.filter(JobScrapeLog.started_at >= since)
    runs, total_found, new_added, updated, failed = query.one()
    return {
        "runs": int(runs or 0),
        "total_found": int(total_found or 0),
        "new_added": int(new_added or 0),
        "updated": int(updated or 0),
        "failed": int(failed or 0),
    }


def _with_db_retry(operation, attempts: int = 2):
    last_error = None
    for _ in range(max(1, attempts)):
        _ensure_dashboard_database_connection()
        db = SessionLocal()
        try:
            db.execute(text("SELECT 1"))
            return operation(db)
        except Exception as exc:
            last_error = exc
        finally:
            db.close()
    raise last_error


def _run_db_stat(db, errors: list[str], name: str, fallback, operation):
    try:
        return operation(db)
    except Exception as exc:
        db.rollback()
        errors.append(f"{name}: {exc}")
        return fallback


def _to_int(value: Any) -> Optional[int]:
    if value is None:
        return None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def _ratio(numerator: Optional[int], denominator: Optional[int]) -> Optional[float]:
    if numerator is None or denominator in (None, 0):
        return None
    return round(float(numerator) / float(denominator), 4)


def _load_database_diagnostics(db) -> Dict[str, Any]:
    server_row = db.execute(
        text(
            "SELECT DATABASE() AS database_name, VERSION() AS version, "
            "@@hostname AS hostname, @@port AS port, @@version_comment AS version_comment"
        )
    ).mappings().one()
    database_name = server_row.get("database_name")

    size_row = db.execute(
        text(
            "SELECT COALESCE(SUM(data_length), 0) AS data_bytes, "
            "COALESCE(SUM(index_length), 0) AS index_bytes, "
            "COALESCE(SUM(data_length + index_length), 0) AS total_bytes, "
            "COUNT(*) AS table_count "
            "FROM information_schema.tables WHERE table_schema = DATABASE()"
        )
    ).mappings().one()

    wanted_status = {
        "Connections",
        "Innodb_buffer_pool_pages_data",
        "Innodb_buffer_pool_pages_dirty",
        "Innodb_buffer_pool_pages_free",
        "Innodb_buffer_pool_pages_total",
        "Innodb_buffer_pool_read_requests",
        "Innodb_buffer_pool_reads",
        "Max_used_connections",
        "Questions",
        "Slow_queries",
        "Threads_connected",
        "Threads_running",
        "Uptime",
    }
    status_rows = db.execute(text("SHOW GLOBAL STATUS")).all()
    status_values = {name: _to_int(value) for name, value in status_rows if name in wanted_status}

    wanted_variables = {
        "innodb_buffer_pool_size",
        "innodb_page_size",
        "max_connections",
    }
    variable_rows = db.execute(text("SHOW VARIABLES")).all()
    variables = {name: _to_int(value) for name, value in variable_rows if name in wanted_variables}

    memory_allocated_bytes = None
    try:
        memory_allocated_bytes = _to_int(
            db.execute(
                text(
                    "SELECT COALESCE(SUM(current_alloc), 0) "
                    "FROM performance_schema.memory_summary_global_by_event_name"
                )
            ).scalar()
        )
    except Exception:
        memory_allocated_bytes = None

    page_size = variables.get("innodb_page_size") or 16384
    buffer_pages_total = status_values.get("Innodb_buffer_pool_pages_total")
    buffer_pages_free = status_values.get("Innodb_buffer_pool_pages_free")
    buffer_pages_data = status_values.get("Innodb_buffer_pool_pages_data")
    buffer_pool_used_bytes = None
    if buffer_pages_total is not None and buffer_pages_free is not None:
        buffer_pool_used_bytes = max(0, (buffer_pages_total - buffer_pages_free) * page_size)
    elif buffer_pages_data is not None:
        buffer_pool_used_bytes = max(0, buffer_pages_data * page_size)

    read_requests = status_values.get("Innodb_buffer_pool_read_requests")
    disk_reads = status_values.get("Innodb_buffer_pool_reads")
    buffer_hit_rate = None
    if read_requests not in (None, 0) and disk_reads is not None:
        buffer_hit_rate = round(max(0.0, 1.0 - (disk_reads / read_requests)), 4)

    max_connections = variables.get("max_connections")
    threads_connected = status_values.get("Threads_connected")
    threads_running = status_values.get("Threads_running")
    uptime = status_values.get("Uptime")
    questions = status_values.get("Questions")
    qps = None
    if uptime not in (None, 0) and questions is not None:
        qps = round(questions / uptime, 2)

    connection_pressure = _ratio(threads_connected, max_connections)
    running_pressure = _ratio(threads_running, max_connections)
    buffer_pool_size = variables.get("innodb_buffer_pool_size")
    buffer_pool_usage = _ratio(buffer_pool_used_bytes, buffer_pool_size)

    pressure_level = "low"
    pressure_reasons = []
    if connection_pressure is not None and connection_pressure >= 0.8:
        pressure_level = "high"
        pressure_reasons.append("连接数接近 max_connections")
    elif connection_pressure is not None and connection_pressure >= 0.5:
        pressure_level = "medium"
        pressure_reasons.append("连接数偏高")
    if threads_running is not None and threads_running >= 8:
        pressure_level = "high"
        pressure_reasons.append("正在执行的线程较多")
    elif threads_running is not None and threads_running >= 3 and pressure_level == "low":
        pressure_level = "medium"
        pressure_reasons.append("有多个查询正在执行")
    if buffer_hit_rate is not None and buffer_hit_rate < 0.95:
        pressure_level = "medium" if pressure_level == "low" else pressure_level
        pressure_reasons.append("InnoDB buffer 命中率偏低")

    return {
        "server": {
            "database_name": database_name,
            "version": server_row.get("version"),
            "version_comment": server_row.get("version_comment"),
            "hostname": server_row.get("hostname"),
            "port": int(server_row.get("port") or 0),
        },
        "schema": {
            "table_count": int(size_row.get("table_count") or 0),
            "data_bytes": int(size_row.get("data_bytes") or 0),
            "index_bytes": int(size_row.get("index_bytes") or 0),
            "total_bytes": int(size_row.get("total_bytes") or 0),
        },
        "memory": {
            "server_total_bytes": None,
            "server_total_note": "MySQL 普通连接通常拿不到服务器整机内存；这里展示 MySQL 可见内存指标。",
            "mysql_allocated_bytes": memory_allocated_bytes,
            "innodb_buffer_pool_size_bytes": buffer_pool_size,
            "innodb_buffer_pool_used_bytes": buffer_pool_used_bytes,
            "innodb_buffer_pool_usage": buffer_pool_usage,
            "innodb_buffer_pool_hit_rate": buffer_hit_rate,
        },
        "pressure": {
            "level": pressure_level,
            "reasons": pressure_reasons or ["当前连接和执行线程压力较低"],
            "threads_connected": threads_connected,
            "threads_running": threads_running,
            "max_connections": max_connections,
            "connection_pressure": connection_pressure,
            "running_pressure": running_pressure,
            "qps_since_start": qps,
            "slow_queries_since_start": status_values.get("Slow_queries"),
            "uptime_seconds": uptime,
            "max_used_connections": status_values.get("Max_used_connections"),
        },
    }


def _company_entry(company_id: str) -> Dict[str, Any]:
    config = get_config_by_id(company_id)
    candidate = COMPANY_CANDIDATE_META.get(company_id)
    return {
        "id": company_id,
        "name": (candidate or {}).get("name") or (config.company_name if config else company_id),
        "name_en": config.company_name_en if config else None,
        "url": (candidate or {}).get("career_url") or (config.career_url if config else None),
        "category": (candidate or {}).get("group") or (getattr(config, "company_industry", None) if config else None),
        "group": (candidate or {}).get("group") or _company_group_label(company_id),
        "source_note": (candidate or {}).get("source_note"),
    }


def _company_list(ids: Iterable[str]) -> list[Dict[str, Any]]:
    return [_company_entry(company_id) for company_id in ids]


def _split_csv(value: Optional[str]) -> list[str]:
    if not value:
        return []
    return [item.strip() for item in value.split(",") if item.strip()]


def _company_batch_sources() -> tuple[str, ...]:
    return tuple(COMPANY_BATCHES.keys())


def _company_batch_ids_setting_key(source: str) -> str:
    return f"scraper_company_{source.removeprefix('companies_')}_ids"


def _runtime_company_batch_ids(source: str) -> list[str]:
    default = ",".join(COMPANY_BATCHES.get(source, ()))
    return _split_csv(str(getattr(settings, _company_batch_ids_setting_key(source), default) or default))


def _dashboard_control_sources() -> set[str]:
    return {*_company_batch_sources(), "guopin", "eleduck", "job_link_health_check"}


def _platform_sources() -> set[str]:
    return {"guopin", "eleduck"}


def _runtime_whitelist() -> Dict[str, Any]:
    batches = {
        source: _runtime_company_batch_ids(source)
        for source in _company_batch_sources()
    }
    unique_ids = []
    seen = set()
    for ids in batches.values():
        for company_id in ids:
            if company_id not in seen:
                seen.add(company_id)
                unique_ids.append(company_id)
    return {
        "source": "runtime_settings",
        "note": "当前本地 worker 实际会按这些分类跑，不是全量公司配置库。",
        "total_unique": len(unique_ids),
        "batches": {
            CRAWLER_DISPLAY.get(name, {}).get("label", name): _company_list(ids)
            for name, ids in batches.items()
        },
    }


def _whitelist_ids() -> set[str]:
    data = _runtime_whitelist()
    ids: set[str] = set()
    for companies in data["batches"].values():
        ids.update(company["id"] for company in companies)
    return ids


def _all_company_list() -> list[Dict[str, Any]]:
    whitelist = _whitelist_ids()
    profile_status = _company_profile_status_map()
    seen = set()
    companies = []
    for company_id in get_all_company_ids():
        validation = _load_company_validation(company_id)
        entry = _company_entry(company_id)
        entry["in_whitelist"] = company_id in whitelist
        entry["integrated"] = True
        entry["candidate_only"] = company_id in CANDIDATE_COMPANY_CONFIGS and company_id not in whitelist
        entry["generic_candidate_config"] = company_id in CANDIDATE_COMPANY_CONFIGS
        entry["group"] = entry.get("group") or _company_group_label(company_id)
        entry["has_validation_cache"] = validation is not None
        entry["validation_status"] = validation.get("status") if validation else None
        entry["condition_count"] = _validation_condition_count(validation)
        entry["whitelist_incomplete"] = _is_whitelist_incomplete(entry)
        entry["profile"] = profile_status.get(company_id) or {"status": "pending", "confidence": "low", "stale": True}
        companies.append(entry)
        seen.add(company_id)
    for candidate in get_company_career_candidates():
        company_id = candidate["id"]
        if company_id in seen:
            continue
        validation = _load_company_validation(company_id)
        companies.append(
            {
                "id": company_id,
                "name": candidate["name"],
                "name_en": None,
                "url": candidate["career_url"],
                "category": candidate["group"],
                "group": candidate["group"],
                "in_whitelist": False,
                "integrated": False,
                "candidate_only": True,
                "source_note": candidate["source_note"],
                "has_validation_cache": validation is not None,
                "validation_status": validation.get("status") if validation else None,
                "condition_count": _validation_condition_count(validation),
                "whitelist_incomplete": False,
                "profile": profile_status.get(company_id) or {"status": "pending", "confidence": "low", "stale": True},
            }
        )
        seen.add(company_id)
    return sorted(
        companies,
        key=lambda item: (
            not item.get("whitelist_incomplete", False),
            not item["in_whitelist"],
            item.get("candidate_only", False),
            item.get("group") or "",
            item["id"],
        ),
    )


def _company_validation_path(company_id: str) -> Path:
    safe_id = re.sub(r"[^a-zA-Z0-9_.-]+", "_", company_id)
    return COMPANY_VALIDATION_DIR / f"{safe_id}.json"


def _ensure_company_profiles_table() -> None:
    """Create the local dashboard cache table when migrations have not run yet."""
    try:
        inspector = inspect(engine)
        if inspector.has_table(CompanyProfile.__tablename__):
            return
        CompanyProfile.__table__.create(bind=engine, checkfirst=True)
    except Exception as exc:
        logger.warning(f"[dashboard] company_profiles table check/create failed: {exc}")


def _company_profile_model_to_dict(profile: Optional[CompanyProfile], company: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    if not profile:
        company = company or {}
        return {
            "status": "pending",
            "company_id": company.get("id"),
            "company_name": company.get("name"),
            "company_name_en": company.get("name_en"),
            "title": company.get("name"),
            "description": None,
            "image_url": None,
            "image_source": None,
            "source_url": company.get("url") or company.get("career_url"),
            "source_label": "尚未预抓取",
            "confidence": "low",
            "review_status": "auto",
            "fetched_at": None,
            "expires_at": None,
            "from_database": False,
            "stale": True,
            "error": None,
        }
    expires_at = profile.expires_at
    stale = bool(expires_at and expires_at < _now())
    manual_approved = profile.review_status == "approved" or str(profile.image_source or "").startswith("dashboard_")
    rejected_logo = False if manual_approved else _profile_logo_is_rejected(profile)
    rejected_title = False if manual_approved else _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url or "")
    rejected_description = False if manual_approved else _profile_description_is_rejected(profile.description, profile.company_name, profile.source_url or "")
    return {
        "status": profile.status,
        "company_id": profile.company_id,
        "company_name": profile.company_name,
        "company_name_en": profile.company_name_en,
        "title": profile.company_name if rejected_title else profile.title,
        "description": None if rejected_description else profile.description,
        "image_url": None if rejected_logo else profile.image_url,
        "image_source": None if rejected_logo else profile.image_source,
        "source_url": profile.source_url,
        "source_label": profile.source_label,
        "confidence": profile.confidence,
        "review_status": profile.review_status,
        "fetched_at": _iso(profile.fetched_at),
        "expires_at": _iso(profile.expires_at),
        "created_at": _iso(profile.created_at),
        "updated_at": _iso(profile.updated_at),
        "from_database": True,
        "stale": stale or rejected_logo or rejected_title or rejected_description,
        "error": "已屏蔽疑似来自共享招聘/校园平台域名的平台画像缓存" if (rejected_logo or rejected_title or rejected_description) else profile.error_message,
    }


def _load_company_profile_from_db(db, company: Dict[str, Any]) -> Dict[str, Any]:
    _ensure_company_profiles_table()
    profile = db.query(CompanyProfile).filter(CompanyProfile.company_id == company.get("id")).first()
    return _company_profile_model_to_dict(profile, company)


def _upsert_company_profile_in_db(db, company: Dict[str, Any], payload: Dict[str, Any]) -> Dict[str, Any]:
    _ensure_company_profiles_table()
    company_id = str(company.get("id") or payload.get("company_id") or "")
    now = _now()
    profile = db.query(CompanyProfile).filter(CompanyProfile.company_id == company_id).first()
    if not profile:
        profile = CompanyProfile(company_id=company_id, company_name=str(company.get("name") or payload.get("company_name") or company_id))
        db.add(profile)
    errors = payload.get("errors")
    error_message = payload.get("error") or ("\n".join(errors) if isinstance(errors, list) and errors else None)
    profile.company_name = str(company.get("name") or payload.get("company_name") or profile.company_name or company_id)
    profile.company_name_en = company.get("name_en") or payload.get("company_name_en")
    profile.title = payload.get("title") or profile.company_name
    profile.description = payload.get("description")
    profile.image_url = payload.get("image_url")
    profile.image_source = payload.get("image_source")
    profile.source_url = payload.get("source_url") or company.get("url") or company.get("career_url")
    profile.source_label = payload.get("source_label")
    profile.confidence = str(payload.get("confidence") or "low")
    profile.status = str(payload.get("status") or ("ok" if (payload.get("description") or payload.get("image_url")) else "unavailable"))
    profile.review_status = str(payload.get("review_status") or profile.review_status or "auto")
    profile.error_message = error_message
    profile.raw_payload = payload
    profile.fetched_at = now
    profile.expires_at = now + timedelta(seconds=COMPANY_PROFILE_CACHE_TTL_SECONDS)
    db.commit()
    db.refresh(profile)
    return _company_profile_model_to_dict(profile, company)


def _company_profile_seed_urls(company: Dict[str, Any]) -> list[str]:
    seeds: list[str] = []
    for value in (company.get("url"), company.get("career_url")):
        if value and str(value).startswith(("http://", "https://")):
            seeds.append(str(value))
    for value in list(seeds):
        parsed = urlparse(value)
        if parsed.scheme and parsed.netloc:
            root_url = f"{parsed.scheme}://{parsed.netloc}/"
            seeds.append(root_url)
    seen: set[str] = set()
    result: list[str] = []
    for url in seeds:
        if url not in seen:
            seen.add(url)
            result.append(url)
    return result[:3]


def _registrable_domain(hostname: str) -> Optional[str]:
    host = hostname.lower().strip(".")
    if not host or host == "localhost":
        return None
    labels = [label for label in host.split(".") if label]
    if len(labels) < 2:
        return host
    if len(labels) >= 3 and ".".join(labels[-2:]) in {"com.cn", "net.cn", "org.cn", "co.jp", "com.hk"}:
        return ".".join(labels[-3:])
    return ".".join(labels[-2:])


def _is_blocked_logo_domain(hostname: str) -> bool:
    host = hostname.lower().strip(".")
    domain = _registrable_domain(host) or host
    return any(
        host == blocked
        or host.endswith(f".{blocked}")
        or domain == blocked
        or domain.endswith(f".{blocked}")
        for blocked in LOGO_SOURCE_BLOCKED_DOMAINS
    )


def _is_text_only_profile_source(hostname: str) -> bool:
    host = hostname.lower().strip(".")
    domain = _registrable_domain(host) or host
    return any(
        host == source_domain
        or host.endswith(f".{source_domain}")
        or domain == source_domain
        or domain.endswith(f".{source_domain}")
        for source_domain in TEXT_ONLY_PROFILE_SOURCE_DOMAINS
    )


def _profile_logo_is_rejected(profile: CompanyProfile) -> bool:
    if not profile.image_url:
        return False
    if profile.review_status == "approved" or str(profile.image_source or "").startswith("dashboard_"):
        return False
    urls = [profile.source_url]
    raw_payload = profile.raw_payload if isinstance(profile.raw_payload, dict) else {}
    errors = raw_payload.get("errors")
    if isinstance(errors, list):
        urls.extend(errors)
    for key in ("source_url", "career_url", "url"):
        if raw_payload.get(key):
            urls.append(raw_payload.get(key))
    for url in urls:
        parsed = urlparse(str(url or ""))
        if parsed.hostname and _is_blocked_logo_domain(parsed.hostname):
            return True
        if (
            parsed.hostname
            and _is_text_only_profile_source(parsed.hostname)
            and (profile.image_source or "") not in EXTERNAL_LOGO_SOURCES
        ):
            return True
    if (profile.image_source or "") not in EXTERNAL_LOGO_SOURCES:
        return False
    image_url = urlparse(str(profile.image_url or "").lower())
    image_haystack = f"{image_url.path}?{image_url.query}"
    return any(
        blocked not in {"edu"}
        and (
            f"/{blocked}" in image_haystack
            or f"domain/{blocked}" in image_haystack
            or f"%2f{blocked}" in image_haystack
        )
        for blocked in LOGO_SOURCE_BLOCKED_DOMAINS
    )


def _compact_profile_text(value: Optional[str]) -> str:
    return re.sub(r"\s+", "", str(value or "")).lower()


def _profile_text_mentions_company(value: Optional[str], company_name: str) -> bool:
    text_value = _compact_profile_text(value)
    company_hint = _compact_profile_text(re.sub(r"[（(].*?[）)]", "", company_name or ""))
    if not text_value or not company_hint:
        return False
    aliases = {company_hint}
    aliases.add(company_hint.replace("集团", ""))
    aliases.add(company_hint.replace("股份", ""))
    aliases.add(company_hint.replace("有限公司", ""))
    return any(len(alias) >= 2 and alias in text_value for alias in aliases)


def _company_profile_aliases(company: Dict[str, Any]) -> list[str]:
    aliases: list[str] = []
    for value in (company.get("name"), company.get("name_en"), company.get("id")):
        text_value = re.sub(r"[（(].*?[）)]", "", str(value or "")).strip()
        if text_value:
            aliases.append(text_value)
            shortened = re.sub(r"[A-Za-z0-9]+$", "", text_value).strip()
            if shortened and shortened != text_value:
                aliases.append(shortened)
    return list(dict.fromkeys(aliases))


def _profile_text_mentions_company_alias(value: Optional[str], company: Dict[str, Any]) -> bool:
    text_value = _compact_profile_text(value)
    if not text_value:
        return False
    for alias in _company_profile_aliases(company):
        alias_value = _compact_profile_text(alias)
        if len(alias_value) >= 2 and alias_value in text_value:
            return True
    return False


def _profile_text_mentions_seed_domain(value: Optional[str], company: Dict[str, Any]) -> bool:
    text_value = _compact_profile_text(value)
    if not text_value:
        return False
    for url in _company_profile_seed_urls(company):
        parsed = urlparse(str(url or ""))
        domain = _registrable_domain(parsed.hostname or "")
        if not domain:
            continue
        domain_tokens = [domain]
        first_label = domain.split(".", 1)[0]
        if len(first_label) >= 3:
            domain_tokens.append(first_label)
        if any(_compact_profile_text(token) in text_value for token in domain_tokens):
            return True
    return False


def _text_has_any_keyword(value: Optional[str], keywords: Iterable[str]) -> bool:
    text_value = _compact_profile_text(value)
    return bool(text_value and any(_compact_profile_text(keyword) in text_value for keyword in keywords))


def _profile_text_mentions_company_industry(value: Optional[str], company: Dict[str, Any]) -> bool:
    industry = str(company.get("company_industry") or company.get("industry") or company.get("category") or "").strip()
    if not industry:
        return False
    terms = [term for term in re.split(r"[/,，、\s]+", industry) if len(term.strip()) >= 2]
    return _text_has_any_keyword(value, terms)


def _is_company_profile_candidate(company: Dict[str, Any], title: Optional[str], description: Optional[str], source_url: str = "") -> bool:
    """Reject same-name encyclopedia entries that are not about the target company."""
    combined = " ".join(str(value or "") for value in (title, description, source_url))
    if not description:
        return False
    if _text_has_any_keyword(combined, NON_COMPANY_PROFILE_ENTITY_KEYWORDS):
        return False
    if _profile_text_mentions_company_alias(combined, company) and _text_has_any_keyword(combined, COMPANY_PROFILE_ENTITY_KEYWORDS):
        return True
    if _profile_text_mentions_seed_domain(combined, company):
        return True
    if _profile_text_mentions_company_industry(combined, company):
        return True
    return False


def _source_url_uses_blocked_logo_domain(source_url: str = "") -> bool:
    parsed = urlparse(str(source_url or ""))
    return bool(parsed.hostname and _is_blocked_logo_domain(parsed.hostname))


def _profile_text_is_recruiting_placeholder(value: Optional[str]) -> bool:
    text_value = _compact_profile_text(value)
    if not text_value:
        return False
    return any(re.search(pattern, text_value, re.IGNORECASE) for pattern in PROFILE_RECRUITING_PLACEHOLDER_PATTERNS)


def _profile_title_is_rejected(title: Optional[str], company_name: str, source_url: str = "") -> bool:
    text_value = _compact_profile_text(title)
    if not text_value:
        return False
    if _profile_text_is_recruiting_placeholder(title):
        return True
    blocked_source = _source_url_uses_blocked_logo_domain(source_url)
    if _profile_text_mentions_company(title, company_name):
        return False
    return blocked_source and any(marker in text_value for marker in PLATFORM_PROFILE_MARKERS)


def _profile_description_is_rejected(description: Optional[str], company_name: str, source_url: str = "") -> bool:
    text_value = _compact_profile_text(description)
    if not text_value:
        return False
    if _profile_text_is_recruiting_placeholder(description):
        return True
    if _profile_text_mentions_company(description, company_name):
        return False
    if not _source_url_uses_blocked_logo_domain(source_url):
        return False
    return any(marker in text_value for marker in PLATFORM_PROFILE_MARKERS)


def _profile_logo_domains(company: Dict[str, Any], extra_urls: Optional[list[str]] = None) -> list[str]:
    urls = [*(extra_urls or []), *_company_profile_seed_urls(company)]
    domains: list[str] = []
    for url in urls:
        parsed = urlparse(str(url or ""))
        host = parsed.hostname or ""
        domain = _registrable_domain(host)
        if not domain:
            continue
        if _is_blocked_logo_domain(host):
            continue
        if domain not in domains:
            domains.append(domain)
    return domains[:3]


async def _external_logo_candidates(
    _client: httpx.AsyncClient,
    company: Dict[str, Any],
    extra_urls: Optional[list[str]] = None,
) -> list[Dict[str, Any]]:
    logos: list[Dict[str, Any]] = []
    for domain in _profile_logo_domains(company, extra_urls):
        if LOGO_DEV_TOKEN:
            logo_url = f"https://img.logo.dev/{domain}?token={quote(LOGO_DEV_TOKEN, safe='')}&size=512&format=png&retina=true&fallback=404"
            logos.append({"url": logo_url, "source": "logo_dev_domain", "score": 170})
        if BRANDFETCH_CLIENT_ID:
            brandfetch_url = f"https://cdn.brandfetch.io/domain/{domain}/w/512/h/512/fallback/404/type/icon?c={quote(BRANDFETCH_CLIENT_ID, safe='')}"
            logos.append({"url": brandfetch_url, "source": "brandfetch_domain", "score": 160})
    return logos


def _meta_content(soup: BeautifulSoup, *selectors: str) -> Optional[str]:
    for selector in selectors:
        tag = soup.select_one(selector)
        if tag and tag.get("content"):
            text_value = str(tag.get("content") or "").strip()
            if text_value:
                return text_value
    return None


def _clean_profile_text(value: Optional[str], company_name: str = "") -> Optional[str]:
    text_value = re.sub(r"\s+", " ", str(value or "")).strip(" \t\r\n-_|")
    if not text_value:
        return None
    if len(text_value) < 20 and not re.search(r"[\u4e00-\u9fff]", text_value):
        return None
    blocked = {"职位搜索", "招聘", "社会招聘", "校园招聘", "加入我们", "careers", "jobs"}
    if text_value.lower() in blocked:
        return None
    if len(text_value) > 260:
        text_value = text_value[:260].rsplit(" ", 1)[0].rstrip("，。；,.;") + "..."
    return text_value


def _json_ld_organization_fields(soup: BeautifulSoup) -> Dict[str, Optional[str]]:
    result: Dict[str, Optional[str]] = {"description": None, "image_url": None}
    for tag in soup.select('script[type="application/ld+json"]'):
        raw = tag.string or tag.get_text("", strip=True)
        if not raw:
            continue
        try:
            payload = json.loads(raw)
        except Exception:
            continue
        items = payload if isinstance(payload, list) else [payload]
        for item in items:
            if not isinstance(item, dict):
                continue
            nested = item.get("@graph") if isinstance(item.get("@graph"), list) else [item]
            for obj in nested:
                if not isinstance(obj, dict):
                    continue
                item_type = obj.get("@type")
                types = item_type if isinstance(item_type, list) else [item_type]
                if not any(str(value).lower() in {"organization", "corporation", "localbusiness"} for value in types if value):
                    continue
                if not result["description"] and obj.get("description"):
                    result["description"] = str(obj.get("description"))
                image_value = obj.get("image") or obj.get("logo")
                if not result["image_url"] and image_value:
                    if isinstance(image_value, dict):
                        image_value = image_value.get("url")
                    elif isinstance(image_value, list):
                        image_value = image_value[0] if image_value else None
                    result["image_url"] = str(image_value) if image_value else None
    return result


def _image_score(url: str, attrs: Dict[str, Any]) -> int:
    lower = url.lower()
    score = 0
    if any(key in lower for key in ("hero", "banner", "cover", "campus", "about", "brand")):
        score += 40
    if any(key in lower for key in ("logo", "icon", "favicon", "qrcode", "qr-code", "wechat")):
        score -= 80
    width = _to_int(attrs.get("width"))
    height = _to_int(attrs.get("height"))
    if width and height:
        if width >= 1000 or height >= 500:
            score += 50
        elif width >= 600 or height >= 320:
            score += 25
        if width <= 240 and height <= 240:
            score -= 50
    if lower.endswith((".jpg", ".jpeg", ".png", ".webp")):
        score += 8
    return score


def _logo_score(url: str, attrs: Dict[str, Any], company_name: str = "") -> int:
    lower = url.lower()
    score = 0
    if any(key in lower for key in ("logo", "brand", "favicon", "apple-touch-icon", "icon")):
        score += 70
    if company_name and company_name.lower() in lower:
        score += 20
    if any(key in lower for key in ("qrcode", "qr-code", "wechat", "banner", "hero", "cover", "people", "avatar")):
        score -= 80
    width = _to_int(attrs.get("width"))
    height = _to_int(attrs.get("height"))
    if width and height:
        if 24 <= width <= 600 and 24 <= height <= 600:
            score += 30
        if width >= 800 or height >= 500:
            score -= 30
    if lower.endswith((".svg", ".png", ".webp", ".ico")):
        score += 12
    elif lower.endswith((".jpg", ".jpeg")):
        score -= 8
    return score


def _candidate_profile_logos(soup: BeautifulSoup, base_url: str, company_name: str = "") -> list[Dict[str, Any]]:
    logos: list[Dict[str, Any]] = []
    json_ld = _json_ld_organization_fields(soup)
    if json_ld.get("image_url"):
        logo_url = urljoin(base_url, str(json_ld["image_url"]))
        logos.append({"url": logo_url, "source": "organization_schema_logo", "score": 86})

    for link in soup.select('link[rel][href]'):
        rel_values = " ".join(link.get("rel") or []).lower()
        href = str(link.get("href") or "").strip()
        if not href:
            continue
        if any(key in rel_values for key in ("apple-touch-icon", "icon", "shortcut icon", "mask-icon")):
            logo_url = urljoin(base_url, href)
            source = "official_apple_touch_icon" if "apple-touch-icon" in rel_values else "official_favicon"
            base_score = 92 if "apple-touch-icon" in rel_values else 78
            logos.append({"url": logo_url, "source": source, "score": base_score})

    meta_image = _meta_content(
        soup,
        'meta[property="og:image"]',
        'meta[property="og:image:url"]',
        'meta[name="twitter:image"]',
        'meta[name="twitter:image:src"]',
    )
    if meta_image:
        image_url = urljoin(base_url, meta_image)
        score = _logo_score(image_url, {}, company_name)
        if score >= 30:
            logos.append({"url": image_url, "source": "official_meta_logo", "score": score})

    company_hint = company_name.lower()
    for img in soup.select("img[src], img[data-src], img[data-original], img[data-lazy-src]")[:100]:
        src = img.get("src") or img.get("data-src") or img.get("data-original") or img.get("data-lazy-src")
        if not src or str(src).startswith("data:"):
            continue
        attrs = {
            "width": img.get("width"),
            "height": img.get("height"),
        }
        text_hint = " ".join(
            str(value or "")
            for value in (
                img.get("alt"),
                img.get("title"),
                img.get("class"),
                img.get("id"),
                src,
            )
        ).lower()
        if not any(key in text_hint for key in ("logo", "brand", "icon", company_hint) if key):
            continue
        logo_url = urljoin(base_url, str(src))
        score = _logo_score(logo_url, attrs, company_name)
        if score >= 20:
            logos.append({"url": logo_url, "source": "official_page_logo", "score": score})

    deduped: Dict[str, Dict[str, Any]] = {}
    for logo in logos:
        url = str(logo.get("url") or "")
        if not url.startswith(("http://", "https://")):
            continue
        current = deduped.get(url)
        if not current or int(logo.get("score") or 0) > int(current.get("score") or 0):
            deduped[url] = logo
    return sorted(deduped.values(), key=lambda item: int(item.get("score") or 0), reverse=True)


def _candidate_profile_images(soup: BeautifulSoup, base_url: str) -> list[Dict[str, Any]]:
    images: list[Dict[str, Any]] = []
    meta_image = _meta_content(
        soup,
        'meta[property="og:image"]',
        'meta[property="og:image:url"]',
        'meta[name="twitter:image"]',
        'meta[name="twitter:image:src"]',
    )
    if meta_image:
        images.append({"url": urljoin(base_url, meta_image), "source": "official_meta", "score": 90})
    json_ld = _json_ld_organization_fields(soup)
    if json_ld.get("image_url"):
        images.append({"url": urljoin(base_url, str(json_ld["image_url"])), "source": "organization_schema", "score": 70})
    for img in soup.select("img[src], img[data-src], img[data-original], img[data-lazy-src]")[:80]:
        src = img.get("src") or img.get("data-src") or img.get("data-original") or img.get("data-lazy-src")
        if not src or str(src).startswith("data:"):
            continue
        image_url = urljoin(base_url, str(src))
        attrs = {"width": img.get("width"), "height": img.get("height")}
        score = _image_score(image_url, attrs)
        if score >= 0:
            images.append({"url": image_url, "source": "official_page_image", "score": score})
    deduped: Dict[str, Dict[str, Any]] = {}
    for image in images:
        url = str(image.get("url") or "")
        if not url.startswith(("http://", "https://")):
            continue
        current = deduped.get(url)
        if not current or int(image.get("score") or 0) > int(current.get("score") or 0):
            deduped[url] = image
    return sorted(deduped.values(), key=lambda item: int(item.get("score") or 0), reverse=True)


def _extract_about_text(soup: BeautifulSoup, company_name: str) -> Optional[str]:
    for noisy in soup.select("script, style, noscript, svg, nav, footer, header"):
        noisy.decompose()
    candidates: list[str] = []
    for selector in (
        '[class*="about"]',
        '[id*="about"]',
        '[class*="intro"]',
        '[id*="intro"]',
        '[class*="company"]',
        '[id*="company"]',
        "p",
    ):
        for node in soup.select(selector)[:80]:
            text_value = _clean_profile_text(node.get_text(" ", strip=True), company_name)
            if not text_value:
                continue
            if any(keyword in text_value for keyword in ("关于", "公司", "集团", "业务", "全球", "成立", "专注", company_name)):
                candidates.append(text_value)
    return max(candidates, key=len, default=None)


async def _fetch_company_profile_from_url(client: httpx.AsyncClient, company: Dict[str, Any], url: str) -> Dict[str, Any]:
    response = await client.get(url)
    response.raise_for_status()
    content_type = response.headers.get("content-type", "")
    if "text/html" not in content_type and "application/xhtml" not in content_type and response.text.lstrip()[:1] != "<":
        raise ValueError(f"unsupported content-type: {content_type}")
    soup = BeautifulSoup(response.text, "lxml")
    company_name = str(company.get("name") or company.get("id") or "")
    blocked_source_page = bool(urlparse(str(response.url)).hostname and _is_blocked_logo_domain(urlparse(str(response.url)).hostname or ""))
    json_ld = _json_ld_organization_fields(soup)
    description = (
        _clean_profile_text(json_ld.get("description"), company_name)
        or _clean_profile_text(
            _meta_content(
                soup,
                'meta[property="og:description"]',
                'meta[name="description"]',
                'meta[name="twitter:description"]',
            ),
            company_name,
        )
        or _extract_about_text(soup, company_name)
    )
    title = _clean_profile_text(
        _meta_content(soup, 'meta[property="og:title"]', 'meta[name="twitter:title"]')
        or (soup.title.get_text(" ", strip=True) if soup.title else None),
        company_name,
    )
    if _profile_title_is_rejected(title, company_name, str(response.url)):
        title = company_name
    if _profile_description_is_rejected(description, company_name, str(response.url)):
        description = None
    external_logos = await _external_logo_candidates(client, company, [str(response.url), url])
    page_logos = [] if blocked_source_page else _candidate_profile_logos(soup, str(response.url), company_name)
    logos = [*external_logos, *page_logos]
    logo = logos[0] if logos else None
    return {
        "status": "ok" if (description or logo) else "partial",
        "company_id": company.get("id"),
        "company_name": company.get("name"),
        "title": title,
        "description": description,
        "image_url": logo.get("url") if logo else None,
        "image_source": logo.get("source") if logo else None,
        "source_url": str(response.url),
        "source_label": "公司官网/招聘官网公开页面",
    }


def _wikipedia_query_terms(company: Dict[str, Any]) -> list[str]:
    terms = []
    for value in (company.get("name"), company.get("name_en")):
        text_value = re.sub(r"[（(].*?[）)]", "", str(value or "")).strip()
        if text_value:
            terms.append(text_value)
            shortened = re.sub(r"[A-Za-z0-9]+$", "", text_value).strip()
            if shortened and shortened != text_value:
                terms.append(shortened)
    return list(dict.fromkeys(terms))


async def _fetch_wikipedia_company_profile(client: httpx.AsyncClient, company: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    for term in _wikipedia_query_terms(company):
        search_response = await client.get(
            "https://zh.wikipedia.org/w/api.php",
            params={
                "action": "opensearch",
                "search": term,
                "limit": 5,
                "namespace": 0,
                "format": "json",
            },
        )
        search_response.raise_for_status()
        search_payload = search_response.json()
        titles = search_payload[1] if isinstance(search_payload, list) and len(search_payload) > 1 else []
        for title in titles:
            title_text = str(title or "").strip()
            if not title_text:
                continue
            normalized_title = title_text.replace(" ", "").lower()
            normalized_term = term.replace(" ", "").lower()
            if normalized_term not in normalized_title and normalized_title not in normalized_term:
                continue
            summary_response = await client.get(
                f"https://zh.wikipedia.org/api/rest_v1/page/summary/{quote(title_text, safe='')}"
            )
            if summary_response.status_code == 404:
                continue
            summary_response.raise_for_status()
            summary = summary_response.json()
            description = _clean_profile_text(summary.get("extract"), str(company.get("name") or ""))
            page_url = ((summary.get("content_urls") or {}).get("desktop") or {}).get("page")
            title = summary.get("title") or title_text
            source_url = page_url or f"https://zh.wikipedia.org/wiki/{quote(title_text)}"
            if description and _is_company_profile_candidate(company, str(title), description, source_url):
                return {
                    "status": "ok",
                    "company_id": company.get("id"),
                    "company_name": company.get("name"),
                    "title": title,
                    "description": description,
                    "image_url": None,
                    "image_source": None,
                    "source_url": source_url,
                    "source_label": "维基百科公开摘要",
                }
    return None


async def _fetch_baidu_baike_company_profile(client: httpx.AsyncClient, company: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    for term in _wikipedia_query_terms(company):
        baike_url = f"https://baike.baidu.com/item/{quote(term, safe='')}"
        response = await client.get(baike_url)
        if response.status_code >= 400:
            continue
        soup = BeautifulSoup(response.text, "lxml")
        description = _clean_profile_text(
            _meta_content(soup, 'meta[name="description"]', 'meta[property="og:description"]'),
            str(company.get("name") or ""),
        )
        title = _clean_profile_text(
            _meta_content(soup, 'meta[property="og:title"]') or (soup.title.get_text(" ", strip=True) if soup.title else term),
            str(company.get("name") or ""),
        )
        if description and _is_company_profile_candidate(company, title or term, description, str(response.url)):
            return {
                "status": "ok",
                "company_id": company.get("id"),
                "company_name": company.get("name"),
                "title": title or term,
                "description": description,
                "image_url": None,
                "image_source": None,
                "source_url": str(response.url),
                "source_label": "百度百科公开摘要",
            }
    return None


async def _company_profile_payload(company: Dict[str, Any]) -> Dict[str, Any]:
    company_id = str(company.get("id") or "")
    headers = {
        "User-Agent": "JobPal local scraper dashboard (+https://jobpal.ai)",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.7",
    }
    errors: list[str] = []
    timeout = httpx.Timeout(COMPANY_PROFILE_FETCH_TIMEOUT_SECONDS, connect=5.0)
    async with httpx.AsyncClient(timeout=timeout, follow_redirects=True, verify=False, headers=headers) as client:
        external_logos = await _external_logo_candidates(client, company)
        external_logo = external_logos[0] if external_logos else None
        for url in _company_profile_seed_urls(company):
            try:
                profile = await _fetch_company_profile_from_url(client, company, url)
                if profile.get("description") or profile.get("image_url"):
                    if external_logo:
                        profile["image_url"] = external_logo.get("url")
                        profile["image_source"] = external_logo.get("source")
                    has_profile_text = bool(profile.get("description"))
                    has_page_logo = bool(profile.get("image_url") and profile.get("image_source") not in EXTERNAL_LOGO_SOURCES)
                    if not has_profile_text and not has_page_logo:
                        continue
                    profile.update(
                        {
                            "generated_at": _now().isoformat(),
                            "from_database": False,
                            "confidence": "high" if profile.get("description") and profile.get("image_url") else "medium",
                        }
                    )
                    return profile
            except Exception as exc:
                errors.append(f"{url}: {str(exc)[:160] or exc.__class__.__name__}")
        try:
            profile = await _fetch_baidu_baike_company_profile(client, company)
            if profile:
                if external_logo:
                    profile["image_url"] = external_logo.get("url")
                    profile["image_source"] = external_logo.get("source")
                profile.update(
                    {
                        "generated_at": _now().isoformat(),
                        "from_database": False,
                        "confidence": "medium",
                    }
                )
                return profile
        except Exception as exc:
            errors.append(f"baidu_baike: {str(exc)[:160] or exc.__class__.__name__}")
        try:
            profile = await _fetch_wikipedia_company_profile(client, company)
            if profile:
                if external_logo:
                    profile["image_url"] = external_logo.get("url")
                    profile["image_source"] = external_logo.get("source")
                profile.update(
                    {
                        "generated_at": _now().isoformat(),
                        "from_database": False,
                        "confidence": "high" if profile.get("description") else "medium",
                    }
                )
                return profile
        except Exception as exc:
            errors.append(f"wikipedia: {str(exc)[:160] or exc.__class__.__name__}")
    raw_source_note = str(company.get("source_note") or "")
    fallback_description = None if raw_source_note.lower().startswith("jobpal existing") else _clean_profile_text(raw_source_note, str(company.get("name") or ""))
    profile = {
        "status": "unavailable",
        "company_id": company_id,
        "company_name": company.get("name"),
        "title": company.get("name"),
        "description": fallback_description,
        "image_url": external_logo.get("url") if external_logo else None,
        "image_source": external_logo.get("source") if external_logo else None,
        "source_url": company.get("url") or company.get("career_url"),
        "source_label": "候选名单来源",
        "generated_at": _now().isoformat(),
        "from_database": False,
        "confidence": "medium" if external_logo else "low",
        "errors": errors[-3:],
    }
    return profile


async def _fetch_and_store_company_profile(company_id: str) -> Dict[str, Any]:
    companies = {company["id"]: company for company in _all_company_list()}
    company = companies.get(company_id) or _company_entry(company_id)
    payload = await _company_profile_payload(company)

    def _store(db):
        return _upsert_company_profile_in_db(db, company, payload)

    return _with_db_retry(_store)


def _company_profile_existing_ids() -> set[str]:
    def _existing(db):
        _ensure_company_profiles_table()
        rows = db.query(CompanyProfile.company_id).all()
        return {row[0] for row in rows}

    return _with_db_retry(_existing)


def _company_profile_prefetch_status() -> Dict[str, Any]:
    with _company_profile_prefetch_lock:
        state = dict(_company_profile_prefetch_state)
        state["recent_results"] = list(_company_profile_prefetch_state.get("recent_results") or [])
    total = int(state.get("total") or 0)
    processed = int(state.get("processed") or 0)
    state["progress_text"] = f"{processed}/{total}" if total else "0/0"
    state["percent"] = round(processed / total, 4) if total else None
    return state


def _set_company_profile_prefetch_state(**patch: Any) -> None:
    with _company_profile_prefetch_lock:
        _company_profile_prefetch_state.update(patch)
        _company_profile_prefetch_state["updated_at"] = _now().isoformat()


def _append_company_profile_prefetch_result(result: Dict[str, Any]) -> None:
    with _company_profile_prefetch_lock:
        recent = list(_company_profile_prefetch_state.get("recent_results") or [])
        recent.append(result)
        _company_profile_prefetch_state["recent_results"] = recent[-20:]
        _company_profile_prefetch_state["updated_at"] = _now().isoformat()


async def _run_company_profile_prefetch_targets(targets: list[Dict[str, Any]], mode: str, refresh: bool) -> None:
    try:
        _set_company_profile_prefetch_state(
            running=True,
        )
        if not targets:
            _set_company_profile_prefetch_state(running=False, finished_at=_now().isoformat())
            return

        for index, company in enumerate(targets, start=1):
            company_id = str(company.get("id") or "")
            _set_company_profile_prefetch_state(
                current_company_id=company_id,
                current_company_name=company.get("name"),
            )
            result: Dict[str, Any] = {
                "company_id": company_id,
                "company_name": company.get("name"),
                "index": index,
                "status": "pending",
            }
            try:
                profile = await _fetch_and_store_company_profile(company_id)
                result.update(
                    {
                        "status": profile.get("status"),
                        "confidence": profile.get("confidence"),
                    }
                )
                with _company_profile_prefetch_lock:
                    _company_profile_prefetch_state["succeeded"] = int(_company_profile_prefetch_state.get("succeeded") or 0) + 1
            except Exception as exc:
                result.update({"status": "failed", "error": str(exc)[:300]})
                with _company_profile_prefetch_lock:
                    _company_profile_prefetch_state["failed"] = int(_company_profile_prefetch_state.get("failed") or 0) + 1
            finally:
                with _company_profile_prefetch_lock:
                    _company_profile_prefetch_state["processed"] = index
                _append_company_profile_prefetch_result(result)
        _set_company_profile_prefetch_state(
            running=False,
            current_company_id=None,
            current_company_name=None,
            finished_at=_now().isoformat(),
        )
    except Exception as exc:
        _set_company_profile_prefetch_state(
            running=False,
            error=str(exc),
            finished_at=_now().isoformat(),
        )


def _start_company_profile_prefetch(limit: Optional[int] = None, refresh: bool = False, mode: str = "missing") -> Dict[str, Any]:
    global _company_profile_prefetch_thread
    with _company_profile_prefetch_lock:
        if _company_profile_prefetch_state.get("running"):
            state = dict(_company_profile_prefetch_state)
            state["recent_results"] = list(_company_profile_prefetch_state.get("recent_results") or [])
            total = int(state.get("total") or 0)
            processed = int(state.get("processed") or 0)
            state["progress_text"] = f"{processed}/{total}" if total else "0/0"
            state["percent"] = round(processed / total, 4) if total else None
            return {"started": False, "status": state}

    companies = _all_company_list()
    if mode == "whitelist":
        targets = [company for company in companies if company.get("in_whitelist")]
    else:
        existing_ids = set() if refresh else _company_profile_existing_ids()
        targets = [
            company
            for company in companies
            if refresh or company["id"] not in existing_ids or company.get("profile", {}).get("stale")
        ]
        if limit is not None:
            targets = targets[: max(1, int(limit))]

    with _company_profile_prefetch_lock:
        _company_profile_prefetch_state.update(
            {
                "running": True,
                "processed": 0,
                "total": len(targets),
                "succeeded": 0,
                "failed": 0,
                "skipped": 0,
                "current_company_id": None,
                "current_company_name": None,
                "started_at": _now().isoformat(),
                "updated_at": _now().isoformat(),
                "finished_at": None,
                "mode": mode,
                "refresh": bool(refresh),
                "error": None,
                "recent_results": [],
            }
        )

    _company_profile_prefetch_thread = threading.Thread(
        target=lambda: asyncio.run(_run_company_profile_prefetch_targets(targets, mode=mode, refresh=refresh)),
        name="company-profile-prefetch",
        daemon=True,
    )
    _company_profile_prefetch_thread.start()
    return {"started": True, "status": _company_profile_prefetch_status()}


def _load_company_validation(company_id: str) -> Optional[Dict[str, Any]]:
    path = _company_validation_path(company_id)
    if not path.exists():
        return None
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
        payload["cache_path"] = str(path)
        payload["from_cache"] = True
        return payload
    except Exception as exc:
        return {
            "company_id": company_id,
            "status": "cache_error",
            "error": str(exc),
            "cache_path": str(path),
            "from_cache": True,
        }


def _validation_condition_count(validation: Optional[Dict[str, Any]]) -> Optional[Dict[str, int]]:
    if not validation:
        return {"passed": 0, "total": 6}
    criteria = validation.get("criteria") or []
    if not criteria:
        return {"passed": 0, "total": 6}
    total = len(criteria)
    passed = sum(1 for item in criteria if item.get("passed"))
    return {"passed": passed, "total": total}


def _is_whitelist_incomplete(entry: Dict[str, Any]) -> bool:
    if not entry.get("in_whitelist"):
        return False
    count = entry.get("condition_count") or {}
    return count.get("passed") != count.get("total")


def _company_profile_status_map() -> Dict[str, Dict[str, Any]]:
    try:
        def _load(db):
            _ensure_company_profiles_table()
            rows = db.query(
                CompanyProfile.company_id,
                CompanyProfile.status,
                CompanyProfile.confidence,
                CompanyProfile.expires_at,
            ).all()
            now = _now()
            return {
                row.company_id: {
                    "status": row.status,
                    "confidence": row.confidence,
                    "stale": bool(row.expires_at and row.expires_at < now),
                }
                for row in rows
            }

        return _with_db_retry(_load)
    except Exception:
        return {}


def _remove_company_ids_from_tuple_source(source: str, tuple_name: str, remove_ids: set[str]) -> tuple[str, list[str]]:
    pattern = re.compile(rf"({tuple_name}\s*=\s*\()(?P<body>.*?)(\n\))", re.DOTALL)
    match = pattern.search(source)
    if not match:
        return source, []

    removed: list[str] = []
    kept_lines: list[str] = []
    for line in match.group("body").splitlines():
        id_match = re.match(r'^(\s*)"([^"]+)"\s*,', line)
        if id_match and id_match.group(2) in remove_ids:
            removed.append(id_match.group(2))
            continue
        kept_lines.append(line)

    if not removed:
        return source, []

    replacement = match.group(1) + "\n".join(kept_lines) + match.group(3)
    return source[: match.start()] + replacement + source[match.end():], removed


def _remove_company_ids_from_batch_source(source: str, batch_name: str, remove_ids: set[str]) -> tuple[str, list[str]]:
    pattern = re.compile(rf'("{batch_name}"\s*:\s*\()(?P<body>.*?)(\n\s*\),)', re.DOTALL)
    match = pattern.search(source)
    if not match:
        return source, []

    removed: list[str] = []
    kept_lines: list[str] = []
    for line in match.group("body").splitlines():
        ids_on_line = re.findall(r'"([^"]+)"', line)
        if not ids_on_line:
            kept_lines.append(line)
            continue
        kept_ids = [company_id for company_id in ids_on_line if company_id not in remove_ids]
        removed.extend(company_id for company_id in ids_on_line if company_id in remove_ids)
        if kept_ids:
            indent = re.match(r"^(\s*)", line).group(1)
            kept_lines.append(indent + ", ".join(f'"{company_id}"' for company_id in kept_ids) + ",")

    if not removed:
        return source, []

    replacement = match.group(1) + "\n".join(kept_lines) + match.group(3)
    return source[: match.start()] + replacement + source[match.end():], removed


def _append_company_ids_to_tuple_source(source: str, tuple_name: str, company_ids: Iterable[str]) -> tuple[str, list[str]]:
    ids = [company_id for company_id in company_ids if company_id]
    if not ids:
        return source, []
    pattern = re.compile(rf"({tuple_name}\s*=\s*\()(?P<body>.*?)(\n\))", re.DOTALL)
    match = pattern.search(source)
    if not match:
        return source, []

    existing = set(re.findall(r'"([^"]+)"\s*,', match.group("body")))
    to_add = [company_id for company_id in ids if company_id not in existing]
    if not to_add:
        return source, []

    addition = "".join(
        f'    "{company_id}",      # 自动加入（白名单验证：所有抓取职位满足岗位名+公司+URL+地址+JD>{JD_MIN_LENGTH}字）\n'
        for company_id in to_add
    )
    body = match.group("body")
    replacement = match.group(1) + body + ("\n" if body and not body.endswith("\n") else "") + addition.rstrip("\n") + match.group(3)
    return source[: match.start()] + replacement + source[match.end():], to_add


def _append_company_ids_to_batch_source(source: str, batch_name: str, company_ids: Iterable[str]) -> tuple[str, list[str]]:
    ids = [company_id for company_id in company_ids if company_id]
    if not ids:
        return source, []
    pattern = re.compile(rf'("{batch_name}"\s*:\s*\()(?P<body>.*?)(\n\s*\),)', re.DOTALL)
    match = pattern.search(source)
    if not match:
        return source, []

    existing = set(re.findall(r'"([^"]+)"', match.group("body")))
    to_add = [company_id for company_id in ids if company_id not in existing]
    if not to_add:
        return source, []

    body = match.group("body")
    addition = "".join(f'        "{company_id}",\n' for company_id in to_add)
    replacement = match.group(1) + body + ("\n" if body and not body.endswith("\n") else "") + addition.rstrip("\n") + match.group(3)
    return source[: match.start()] + replacement + source[match.end():], to_add


def _batch_name_for_company(company_id: str) -> str:
    group = _company_group_label(company_id)
    if group in {"互联网大厂", "游戏文娱"} or any(
        keyword in group
        for keyword in ("互联网", "电商", "本地生活", "全球科技")
    ):
        return "companies_batch_a"
    if group in {"央国企", "国有银行", "硬件设备", "新能源汽车"} or any(
        keyword in group
        for keyword in ("金融", "制造", "汽车", "消费零售", "产业集团")
    ):
        return "companies_batch_c"
    return "companies_batch_b"


def _batch_sources_for_base(base_source: str) -> list[str]:
    return [
        source
        for source, display in COMPANY_BATCH_DISPLAY.items()
        if display.get("base_source", source) == base_source
    ] or [base_source]


def _runtime_target_batch_for_company(company_id: str) -> str:
    base_source = _batch_name_for_company(company_id)
    candidates = _batch_sources_for_base(base_source)
    for source in candidates:
        if len(_runtime_company_batch_ids(source)) < COMPANY_BATCH_SIZE:
            return source
    return candidates[-1]


def _remove_from_runtime_batch_settings(remove_ids: set[str]) -> None:
    for source in _company_batch_sources():
        attr = _company_batch_ids_setting_key(source)
        current = _runtime_company_batch_ids(source)
        updated = [company_id for company_id in current if company_id not in remove_ids]
        setattr(settings, attr, ",".join(updated))
    current = _split_csv(getattr(settings, "scraper_company_ids", ""))
    updated = [company_id for company_id in current if company_id not in remove_ids]
    setattr(settings, "scraper_company_ids", ",".join(updated))


def _add_to_runtime_batch_settings(add_ids: Iterable[str]) -> None:
    ids = [company_id for company_id in add_ids if company_id]
    if not ids:
        return
    ids_by_batch: Dict[str, list[str]] = {}
    for company_id in ids:
        ids_by_batch.setdefault(_runtime_target_batch_for_company(company_id), []).append(company_id)

    for batch_name, batch_ids in ids_by_batch.items():
        attr = _company_batch_ids_setting_key(batch_name)
        current = _runtime_company_batch_ids(batch_name)
        current_set = set(current)
        for company_id in batch_ids:
            if company_id not in current_set:
                current.append(company_id)
                current_set.add(company_id)
        setattr(settings, attr, ",".join(current))
    active = _split_csv(getattr(settings, "scraper_company_ids", ""))
    active_set = set(active)
    for company_id in ids:
        if company_id not in active_set:
            active.append(company_id)
            active_set.add(company_id)
    setattr(settings, "scraper_company_ids", ",".join(active))


def _remove_from_whitelist_config(remove_ids: Iterable[str]) -> Dict[str, Any]:
    ids = set(remove_ids)
    if not ids:
        return {"removed": [], "path": str(COMPANY_CONFIGS_FILE)}

    source = COMPANY_CONFIGS_FILE.read_text(encoding="utf-8")
    updated = source
    removed: list[str] = []
    for tuple_name in ("COMPANY_P0_IDS", "COMPANY_P1_IDS"):
        updated, tuple_removed = _remove_company_ids_from_tuple_source(updated, tuple_name, ids)
        removed.extend(tuple_removed)
    for batch_name in ("companies_batch_a", "companies_batch_b", "companies_batch_c"):
        updated, batch_removed = _remove_company_ids_from_batch_source(updated, batch_name, ids)
        removed.extend(batch_removed)

    if removed:
        COMPANY_CONFIGS_FILE.write_text(updated, encoding="utf-8")
        _remove_from_runtime_batch_settings(set(removed))

    return {"removed": sorted(set(removed)), "path": str(COMPANY_CONFIGS_FILE)}


def _add_to_whitelist_config(company_ids: Iterable[str]) -> Dict[str, Any]:
    ids = [company_id for company_id in company_ids if company_id]
    if not ids:
        return {"added": [], "path": str(COMPANY_CONFIGS_FILE)}

    source = COMPANY_CONFIGS_FILE.read_text(encoding="utf-8")
    updated = source
    added: list[str] = []
    updated, tuple_added = _append_company_ids_to_tuple_source(updated, "COMPANY_P1_IDS", ids)
    added.extend(tuple_added)
    for batch_name in ("companies_batch_a", "companies_batch_b", "companies_batch_c"):
        batch_ids = [company_id for company_id in ids if _batch_name_for_company(company_id) == batch_name]
        updated, batch_added = _append_company_ids_to_batch_source(updated, batch_name, batch_ids)
        added.extend(batch_added)

    if added:
        COMPANY_CONFIGS_FILE.write_text(updated, encoding="utf-8")
        _add_to_runtime_batch_settings(set(added))

    return {"added": sorted(set(added)), "path": str(COMPANY_CONFIGS_FILE)}


def _has_text(value: Any) -> bool:
    if isinstance(value, list):
        return any(_has_text(item) for item in value)
    return bool(str(value or "").strip())


def _job_jd_text(job: Any) -> str:
    parts = [
        getattr(job, "description", None),
        getattr(job, "job_requirements", None),
        getattr(job, "job_responsibilities", None),
    ]
    return "\n".join(str(part).strip() for part in parts if _has_text(part))


def _job_city_value(job: Any) -> Any:
    cities = getattr(job, "cities", None)
    city = getattr(job, "city", None)
    address = getattr(job, "company_address", None)
    if _has_text(cities):
        return cities
    if _has_text(city):
        return city
    return address


def _job_condition_flags(job: Any) -> Dict[str, bool]:
    jd_text = _job_jd_text(job)
    return {
        "title": _has_text(getattr(job, "title", None)),
        "company": _has_text(getattr(job, "company", None)),
        "url": _has_text(getattr(job, "url", None)),
        "city": _has_text(_job_city_value(job)),
        "jd": len(jd_text.strip()) > JD_MIN_LENGTH,
    }


def _validation_summary(jobs: list[Any]) -> Dict[str, Any]:
    total = len(jobs)
    flags = [_job_condition_flags(job) for job in jobs]
    complete = sum(1 for item in flags if all(item.values()))
    return {
        "observed_jobs": total,
        "title": sum(1 for item in flags if item["title"]),
        "company": sum(1 for item in flags if item["company"]),
        "url": sum(1 for item in flags if item["url"]),
        "city": sum(1 for item in flags if item["city"]),
        "jd": sum(1 for item in flags if item["jd"]),
        "fully_complete_jobs": complete,
        "fully_complete_rate": round(complete / total, 4) if total else None,
    }


def _build_validation_criteria(stats: Dict[str, Any]) -> list[Dict[str, Any]]:
    observed_jobs = int(stats.get("observed_jobs") or 0)
    return [
        {"key": "observed_jobs", "label": "至少抓到 1 个岗位", "passed": observed_jobs > 0},
        {"key": "title", "label": "每个岗位有岗位名", "passed": stats["title"] == observed_jobs and observed_jobs > 0},
        {"key": "company", "label": "每个岗位有公司名", "passed": stats["company"] == observed_jobs and observed_jobs > 0},
        {"key": "url", "label": "每个岗位有真实 URL", "passed": stats["url"] == observed_jobs and observed_jobs > 0},
        {"key": "city", "label": "每个岗位有城市/地址", "passed": stats["city"] == observed_jobs and observed_jobs > 0},
        {"key": "jd", "label": f"每个岗位有 JD 正文且长度 > {JD_MIN_LENGTH}", "passed": stats["jd"] == observed_jobs and observed_jobs > 0},
    ]


def _job_sample(job: Any) -> Dict[str, Any]:
    jd_text = _job_jd_text(job)
    city = _job_city_value(job)
    return {
        "title": getattr(job, "title", None),
        "company": getattr(job, "company", None),
        "url": getattr(job, "url", None),
        "city": ", ".join(city) if isinstance(city, list) else city,
        "department": getattr(job, "department", None),
        "jd_length": len(jd_text.strip()),
        "jd_preview": jd_text.strip()[:300],
        "conditions": _job_condition_flags(job),
    }


async def _validate_company_for_dashboard(company_id: str, max_pages: int = 1, timeout: int = 120) -> Dict[str, Any]:
    config = get_config_by_id(company_id)
    if not config:
        return {
            "company_id": company_id,
            "status": "not_integrated",
            "message": "此候选公司尚未接入公司官网爬虫配置，详情数据为空。",
            "results": None,
        }

    started = time.time()
    scraper = config.create_scraper(headless=True)
    try:
        jobs = await asyncio.wait_for(
            scraper.fetch_all_jobs(
                max_pages=max_pages,
                fetch_details=not bool(getattr(config, "detail_enrich_on_list", False)),
            ),
            timeout=timeout,
        )
        stats = _validation_summary(jobs)
        status = (
            "eligible"
            if stats["observed_jobs"] > 0
            and stats["fully_complete_jobs"] == stats["observed_jobs"]
            else "ineligible"
        )
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "company_name_en": config.company_name_en,
            "career_url": config.career_url,
            "status": status,
            "generated_at": _now().isoformat(),
            "elapsed_seconds": round(time.time() - started, 2),
            "max_pages": max_pages,
            "timeout": timeout,
            "criteria": _build_validation_criteria(stats),
            "stats": stats,
            "jobs": [_job_sample(job) for job in jobs[:20]],
        }
    except asyncio.TimeoutError:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "timeout",
            "generated_at": _now().isoformat(),
            "elapsed_seconds": round(time.time() - started, 2),
            "error": f"validation timed out after {timeout}s",
        }
    except Exception as exc:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "failed",
            "generated_at": _now().isoformat(),
            "elapsed_seconds": round(time.time() - started, 2),
            "error": str(exc)[:500],
        }
    finally:
        await scraper.close()


async def _company_detail_payload(
    company_id: str,
    force_refresh: bool = False,
    prune_if_ineligible: bool = False,
    add_if_eligible: bool = False,
) -> Dict[str, Any]:
    companies = {company["id"]: company for company in _all_company_list()}
    company = companies.get(company_id) or _company_entry(company_id)
    company["in_whitelist"] = company_id in _whitelist_ids()
    company["integrated"] = bool(get_config_by_id(company_id))
    was_in_whitelist = bool(company["in_whitelist"])
    cached = None if force_refresh else _load_company_validation(company_id)
    company["has_validation_cache"] = bool(cached)
    profile = _with_db_retry(lambda db: _load_company_profile_from_db(db, company))

    should_validate_candidate = force_refresh and company["integrated"]
    if not company["in_whitelist"] and not cached and not should_validate_candidate:
        return {
            "company": company,
            "profile": profile,
            "validation": None,
            "empty": True,
            "message": "此公司暂无准入验证缓存；可点击重新验证，若满足 6 项条件会自动加入白名单。",
        }

    if cached:
        return {"company": company, "profile": profile, "validation": cached, "empty": False}

    async with _company_validation_lock:
        cached = None if force_refresh else _load_company_validation(company_id)
        if cached:
            return {"company": company, "profile": profile, "validation": cached, "empty": False}
        validation = await _validate_company_for_dashboard(
            company_id,
            max_pages=1,
            timeout=min(180, max(60, int(settings.scraper_budget_company_timeout_seconds or 120))),
        )
        COMPANY_VALIDATION_DIR.mkdir(parents=True, exist_ok=True)
        path = _company_validation_path(company_id)
        path.write_text(json.dumps(validation, ensure_ascii=False, indent=2), encoding="utf-8")
        validation["cache_path"] = str(path)
        validation["from_cache"] = False
        if prune_if_ineligible and was_in_whitelist and validation.get("status") != "eligible":
            removed = _remove_from_whitelist_config([company_id])
            validation["removed_from_whitelist"] = bool(removed["removed"])
            validation["whitelist_config_path"] = removed["path"]
            company["in_whitelist"] = False
        if add_if_eligible and not was_in_whitelist and validation.get("status") == "eligible":
            added = _add_to_whitelist_config([company_id])
            validation["added_to_whitelist"] = bool(added["added"])
            validation["whitelist_config_path"] = added["path"]
            company["in_whitelist"] = True
        return {"company": company, "profile": profile, "validation": validation, "empty": False}


async def _check_companies_payload(company_ids: list[str], add_if_eligible: bool = False) -> Dict[str, Any]:
    results = []
    removed_ids: list[str] = []
    added_ids: list[str] = []
    for company_id in company_ids:
        payload = await _company_detail_payload(
            company_id,
            force_refresh=True,
            prune_if_ineligible=True,
            add_if_eligible=add_if_eligible,
        )
        validation = payload.get("validation") or {}
        if validation.get("removed_from_whitelist"):
            removed_ids.append(company_id)
        if validation.get("added_to_whitelist"):
            added_ids.append(company_id)
        results.append(
            {
                "company_id": company_id,
                "company_name": (payload.get("company") or {}).get("name") or validation.get("company_name"),
                "status": validation.get("status"),
                "removed_from_whitelist": bool(validation.get("removed_from_whitelist")),
                "added_to_whitelist": bool(validation.get("added_to_whitelist")),
                "generated_at": validation.get("generated_at"),
                "elapsed_seconds": validation.get("elapsed_seconds"),
                "stats": validation.get("stats"),
                "error": validation.get("error"),
            }
        )
    return {
        "ok": True,
        "checked": len(company_ids),
        "eligible": sum(1 for item in results if item["status"] == "eligible"),
        "removed": len(removed_ids),
        "added": len(added_ids),
        "removed_company_ids": removed_ids,
        "added_company_ids": added_ids,
        "config_path": str(COMPANY_CONFIGS_FILE),
        "results": results,
        "generated_at": _now().isoformat(),
    }


async def _check_all_whitelist_companies_payload() -> Dict[str, Any]:
    return await _check_companies_payload(sorted(_whitelist_ids()), add_if_eligible=False)


async def _check_all_integrated_companies_payload() -> Dict[str, Any]:
    return await _check_companies_payload(sorted(get_all_company_ids()), add_if_eligible=True)


def _company_group_label(company_id: str) -> str:
    for category, configs in COMPANY_CATEGORIES.items():
        if company_id in configs:
            return COMPANY_CATEGORY_LABELS.get(category, category)
    return "其他"


def _read_enabled_sources() -> set[str]:
    if CONTROL_FILE.exists():
        try:
            for line in CONTROL_FILE.read_text(encoding="utf-8").splitlines():
                if line.startswith("SCRAPER_ENABLED_SOURCES="):
                    raw = line.split("=", 1)[1].strip().strip('"').strip("'")
                    return set(_split_csv(raw))
        except Exception:
            pass
    return set(_split_csv(settings.scraper_enabled_sources))


def _read_control_lines() -> Dict[str, str]:
    if not CONTROL_FILE.exists():
        return {}
    values: Dict[str, str] = {}
    try:
        for line in CONTROL_FILE.read_text(encoding="utf-8").splitlines():
            if "=" not in line or line.lstrip().startswith("#"):
                continue
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip().strip('"').strip("'")
    except Exception:
        return {}
    return values


def _write_control_lines(values: Dict[str, str]) -> None:
    CONTROL_FILE.parent.mkdir(parents=True, exist_ok=True)
    lines = [f'{key}="{value}"' for key, value in sorted(values.items()) if value is not None]
    CONTROL_FILE.write_text("\n".join(lines) + "\n", encoding="utf-8")


def _read_auto_enabled_sources() -> set[str]:
    values = _read_control_lines()
    raw = values.get("SCRAPER_AUTO_ENABLED_SOURCES")
    if raw is not None:
        return set(_split_csv(raw))
    return set(_split_csv(settings.scraper_auto_enabled_sources))


def _read_job_link_health_auto_enabled() -> bool:
    values = _read_control_lines()
    raw = values.get("JOB_LINK_HEALTH_AUTO_ENABLED")
    if raw is None:
        return bool(getattr(settings, "job_link_health_auto_enabled", True))
    return str(raw).strip().lower() in {"1", "true", "yes", "on"}


def _read_job_link_health_schedule() -> str:
    values = _read_control_lines()
    value = values.get("JOB_LINK_HEALTH_SCHEDULE")
    if value:
        return value
    return str(getattr(settings, "job_link_health_schedule", "0 */6 * * *"))


def _schedule_preset_key(source: str) -> str:
    return f"SCRAPER_SCHEDULE_PRESET_{source.upper()}"


def _read_schedule_preset(source: str) -> str:
    values = _read_control_lines()
    setting_key = f"scraper_schedule_preset_{source}"
    preset = values.get(_schedule_preset_key(source)) or str(getattr(settings, setting_key, "daily") or "daily")
    return preset if preset in SCHEDULE_PRESETS else "daily"


def _set_source_auto_schedule(source: str, enabled: bool, frequency: Optional[str] = None) -> Dict[str, Any]:
    values = _read_control_lines()
    enabled_sources = set(_split_csv(values.get("SCRAPER_ENABLED_SOURCES", settings.scraper_enabled_sources)))
    auto_enabled_sources = set(_split_csv(values.get("SCRAPER_AUTO_ENABLED_SOURCES", settings.scraper_auto_enabled_sources)))
    if enabled:
        enabled_sources.add(source)
        auto_enabled_sources.add(source)
    else:
        auto_enabled_sources.discard(source)
    if frequency is not None:
        if frequency not in SCHEDULE_PRESETS:
            raise ValueError("frequency is not supported")
        values[_schedule_preset_key(source)] = frequency
    values["SCRAPER_ENABLED_SOURCES"] = ",".join(sorted(enabled_sources))
    values["SCRAPER_AUTO_ENABLED_SOURCES"] = ",".join(sorted(auto_enabled_sources))
    _write_control_lines(values)
    preset = _read_schedule_preset(source)
    return {
        "source": source,
        "auto_enabled": source in _read_auto_enabled_sources(),
        "frequency": preset,
        "frequency_label": SCHEDULE_PRESETS[preset]["label"],
    }


def _schedule_to_preset(cron_expr: str) -> str:
    for preset, meta in SCHEDULE_PRESETS.items():
        if meta.get("cron") == cron_expr:
            return preset
    return "every_6_hours"


def _set_job_link_health_schedule(enabled: bool, frequency: Optional[str] = None) -> Dict[str, Any]:
    values = _read_control_lines()
    values["JOB_LINK_HEALTH_AUTO_ENABLED"] = "true" if enabled else "false"
    current_schedule = values.get("JOB_LINK_HEALTH_SCHEDULE") or str(getattr(settings, "job_link_health_schedule", "0 */6 * * *"))
    if frequency is not None:
        if frequency not in SCHEDULE_PRESETS:
            raise ValueError("frequency is not supported")
        current_schedule = SCHEDULE_PRESETS[frequency]["cron"]
        values["JOB_LINK_HEALTH_SCHEDULE"] = current_schedule
    else:
        values["JOB_LINK_HEALTH_SCHEDULE"] = current_schedule
    _write_control_lines(values)
    preset = _schedule_to_preset(current_schedule)
    return {
        "source": "job_link_health_check",
        "auto_enabled": _read_job_link_health_auto_enabled(),
        "frequency": preset,
        "frequency_label": SCHEDULE_PRESETS[preset]["label"],
        "schedule": current_schedule,
    }


def _write_enabled_sources(enabled_sources: Iterable[str]) -> None:
    allowed = _dashboard_control_sources() - {"job_link_health_check"}
    selected = [source for source in enabled_sources if source in allowed]
    values = _read_control_lines()
    values["SCRAPER_ENABLED_SOURCES"] = ",".join(selected)
    _write_control_lines(values)


def _set_source_enabled(source: str, enabled: bool) -> set[str]:
    enabled_sources = _read_enabled_sources()
    if enabled:
        enabled_sources.add(source)
    else:
        enabled_sources.discard(source)
    _write_enabled_sources(sorted(enabled_sources))
    return _read_enabled_sources()


def _read_runtime_status() -> Dict[str, Any]:
    configured_path = str(settings.scraper_runtime_status_file or "").strip()
    if not configured_path:
        return {"path": "", "exists": False, "phase": "idle", "source": None, "tasks": {}}
    path = Path(configured_path)
    if not path.exists():
        return {"path": str(path), "exists": False, "phase": "idle", "source": None, "tasks": {}}
    if not path.is_file():
        return {"path": str(path), "exists": False, "phase": "idle", "source": None, "tasks": {}}
    payload = _read_json_file(str(path))
    payload["path"] = str(path)
    payload["exists"] = True
    tasks = payload.get("tasks") if isinstance(payload.get("tasks"), dict) else {}
    if not tasks and payload.get("phase") == "running" and payload.get("source"):
        tasks = {
            payload["source"]: {
                "pid": payload.get("pid"),
                "source": payload.get("source"),
                "phase": "running",
                "started_at": payload.get("started_at"),
                "updated_at": payload.get("updated_at"),
            }
        }
    normalized_tasks = {}
    removed_stale_task = False
    for source, task in tasks.items():
        if not isinstance(task, dict):
            removed_stale_task = True
            continue
        started_at_raw = task.get("started_at")
        updated_at_raw = task.get("updated_at") or payload.get("updated_at")
        runtime_seconds = None
        runtime_human = "-"
        if started_at_raw:
            try:
                runtime_seconds = _duration_seconds(datetime.fromisoformat(started_at_raw))
                runtime_human = _human_duration(runtime_seconds)
            except Exception:
                pass
        pid = task.get("pid")
        pid_running = _pid_running(pid)
        if pid and not pid_running:
            removed_stale_task = True
            continue
        stale_after_seconds = _dashboard_running_stale_after_seconds()
        updated_age_seconds = None
        if updated_at_raw:
            try:
                updated_age_seconds = _duration_seconds(datetime.fromisoformat(updated_at_raw))
            except Exception:
                pass
        if (
            updated_age_seconds is not None
            and updated_age_seconds > stale_after_seconds
            and (not pid_running or payload.get("tasks") is None)
        ):
            removed_stale_task = True
            continue
        if started_at_raw and runtime_seconds is not None and runtime_seconds > stale_after_seconds and not pid_running:
            removed_stale_task = True
            continue
        normalized_tasks[source] = {
            **task,
            "source": task.get("source") or source,
            "runtime_seconds": runtime_seconds,
            "runtime_human": runtime_human,
            "pid_running": pid_running,
        }
    payload["tasks"] = normalized_tasks
    payload["phase"] = "running" if normalized_tasks else "idle"
    if len(normalized_tasks) == 1:
        only_task = next(iter(normalized_tasks.values()))
        payload["source"] = only_task.get("source")
        payload["started_at"] = only_task.get("started_at")
        payload["runtime_seconds"] = only_task.get("runtime_seconds")
        payload["runtime_human"] = only_task.get("runtime_human")
    else:
        payload["source"] = None
        payload["runtime_seconds"] = max((task.get("runtime_seconds") or 0 for task in normalized_tasks.values()), default=None)
        payload["runtime_human"] = _human_duration(payload["runtime_seconds"]) if payload["runtime_seconds"] is not None else "-"
    if removed_stale_task:
        try:
            persisted = dict(payload)
            persisted.pop("path", None)
            persisted.pop("exists", None)
            persisted["updated_at"] = _now().isoformat()
            path.write_text(json.dumps(persisted, ensure_ascii=False, indent=2), encoding="utf-8")
        except Exception:
            pass
    return payload


def _scraper_progress_path() -> Path:
    configured = str(getattr(settings, "scraper_progress_file", "") or "").strip()
    if configured:
        return Path(configured)
    runtime = str(getattr(settings, "scraper_runtime_status_file", "") or "").strip()
    if runtime:
        path = Path(runtime)
        return path.with_name(f"{path.stem}_progress.json")
    state_path = Path(settings.scraper_state_file)
    return state_path.with_name(f"{state_path.stem}_progress.json")


def _read_scraper_progress() -> Dict[str, Any]:
    path = _scraper_progress_path()
    if not path.exists():
        return {"path": str(path), "exists": False, "sources": {}}
    payload = _read_json_file(str(path))
    payload["path"] = str(path)
    payload["exists"] = True
    if not isinstance(payload.get("sources"), dict):
        payload["sources"] = {}
    return payload


def _write_scraper_progress(payload: Dict[str, Any]) -> None:
    path = _scraper_progress_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    persisted = dict(payload)
    persisted.pop("path", None)
    persisted.pop("exists", None)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    tmp_path.write_text(json.dumps(persisted, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp_path.replace(path)


def _request_company_crawler_pause(source: str) -> Dict[str, Any]:
    if source not in _company_batch_sources() and source != "companies":
        raise ValueError("only company crawlers support resumable pause")
    progress = _read_scraper_progress()
    sources = progress.setdefault("sources", {})
    source_progress = sources.get(source) if isinstance(sources.get(source), dict) else {}
    now = _now().isoformat()
    source_progress.update(
        {
            "source": source,
            "status": "pause_requested",
            "pause_requested": True,
            "pause_requested_at": now,
            "updated_at": now,
        }
    )
    sources[source] = source_progress
    progress["sources"] = sources
    progress["updated_at"] = now
    _write_scraper_progress(progress)

    runtime = _read_runtime_status()
    tasks = runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}
    if isinstance(tasks.get(source), dict):
        tasks[source]["pause_requested"] = True
        tasks[source]["phase"] = "pause_requested"
        tasks[source]["updated_at"] = now
        runtime["tasks"] = tasks
        runtime["updated_at"] = now
        runtime_file = str(getattr(settings, "scraper_runtime_status_file", "") or "").strip()
        if runtime_file:
            runtime_path = Path(runtime_file)
            persisted = dict(runtime)
            persisted.pop("path", None)
            persisted.pop("exists", None)
            runtime_path.write_text(json.dumps(persisted, ensure_ascii=False, indent=2), encoding="utf-8")
    return source_progress


def _progress_resume_available(progress: Dict[str, Any]) -> bool:
    if not isinstance(progress, dict):
        return False
    status = str(progress.get("status") or "")
    if status not in {"running", "pause_requested", "paused", "interrupted"}:
        return False
    try:
        next_index = int(progress.get("next_index") or 0)
        target_count = int(progress.get("target_count") or 0)
    except Exception:
        return False
    return 0 <= next_index < target_count


def _progress_summary_for_row(source: str, running: bool, progress: Dict[str, Any]) -> Dict[str, Any]:
    progress = progress if isinstance(progress, dict) else {}
    status = str(progress.get("status") or "")
    if status in {"running", "pause_requested"} and not running and _progress_resume_available(progress):
        status = "interrupted"
    next_company_id = progress.get("next_company_id")
    if not next_company_id:
        target_companies = progress.get("target_companies")
        try:
            next_index = int(progress.get("next_index") or 0)
            if isinstance(target_companies, list) and 0 <= next_index < len(target_companies):
                next_company_id = target_companies[next_index]
        except Exception:
            next_company_id = None
    next_company_name = _company_display_name(str(next_company_id)) if next_company_id else None
    try:
        next_index = int(progress.get("next_index") or 0)
    except Exception:
        next_index = 0
    try:
        target_count = int(progress.get("target_count") or 0)
    except Exception:
        target_count = 0
    return {
        "status": status,
        "pause_requested": bool(progress.get("pause_requested")),
        "resume_available": _progress_resume_available(progress),
        "next_index": next_index,
        "next_display_index": next_index + 1 if target_count and next_index < target_count else None,
        "target_count": target_count,
        "next_company_id": next_company_id,
        "next_company_name": next_company_name,
        "last_completed_company_id": progress.get("last_completed_company_id"),
        "updated_at": progress.get("updated_at"),
        "paused_at": progress.get("paused_at"),
        "interrupted_at": progress.get("interrupted_at"),
        "result_snapshot": progress.get("result_snapshot") if isinstance(progress.get("result_snapshot"), dict) else {},
    }


def _dashboard_running_stale_after_seconds() -> int:
    return min(max(60, int(settings.scraper_lock_stale_after_seconds)), 300)


def _empty_stats() -> Dict[str, Any]:
    return {
        "all_time": {"runs": 0, "total_found": 0, "new_added": 0, "updated": 0, "failed": 0},
        "last_24h": {"runs": 0, "total_found": 0, "new_added": 0, "updated": 0, "failed": 0},
        "jobs": {"total": 0, "active": 0, "created_last_24h": 0},
        "by_source": [],
        "crawler_types": _default_crawler_types(),
    }


def _crawler_type_definitions() -> list[Dict[str, Any]]:
    enabled_sources = _read_enabled_sources()
    auto_enabled_sources = _read_auto_enabled_sources()
    company_batch_definitions = []
    for source in _company_batch_sources():
        batch_ids = _runtime_company_batch_ids(source)
        preset = _read_schedule_preset(source)
        company_batch_definitions.append(
            {
                "id": source,
                "label": CRAWLER_DISPLAY[source]["label"],
                "kind": "company_batch",
                "enabled": bool(settings.scraper_scheduler_enabled) and source in enabled_sources,
                "auto_enabled": bool(settings.scraper_scheduler_enabled) and source in auto_enabled_sources,
                "frequency": preset,
                "frequency_label": SCHEDULE_PRESETS[preset]["label"],
                "targets": batch_ids,
                "companies": _company_list(batch_ids),
                "description": CRAWLER_DISPLAY[source]["description"],
            }
        )

    return [
        *company_batch_definitions,
        {
            "id": "guopin",
            "label": "国聘",
            "kind": "platform",
            "enabled": bool(settings.scraper_scheduler_enabled) and "guopin" in enabled_sources,
            "auto_enabled": bool(settings.scraper_scheduler_enabled) and "guopin" in auto_enabled_sources,
            "frequency": _read_schedule_preset("guopin"),
            "frequency_label": SCHEDULE_PRESETS[_read_schedule_preset("guopin")]["label"],
            "targets": ["guopin"],
            "companies": [],
            "description": "平台型爬虫，不使用公司白名单",
        },
        {
            "id": "eleduck",
            "label": "Eleduck",
            "kind": "platform",
            "enabled": bool(settings.scraper_scheduler_enabled) and "eleduck" in enabled_sources and not bool(settings.scraper_mock_eleduck),
            "auto_enabled": bool(settings.scraper_scheduler_enabled) and "eleduck" in auto_enabled_sources and not bool(settings.scraper_mock_eleduck),
            "frequency": _read_schedule_preset("eleduck"),
            "frequency_label": SCHEDULE_PRESETS[_read_schedule_preset("eleduck")]["label"],
            "mocked": bool(settings.scraper_mock_eleduck),
            "targets": ["eleduck"],
            "companies": [],
            "description": "平台型爬虫，不使用公司白名单",
        },
    ]


def _default_crawler_types() -> list[Dict[str, Any]]:
    runtime = _read_runtime_status()
    running_tasks = runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}
    last_runs = runtime.get("last_runs") if isinstance(runtime.get("last_runs"), dict) else {}
    progress_sources = (_read_scraper_progress().get("sources") or {})
    rows = []
    for definition in _crawler_type_definitions():
        source = definition["id"]
        running = source in running_tasks
        progress = progress_sources.get(source) if isinstance(progress_sources.get(source), dict) else {}
        progress_summary = _progress_summary_for_row(source, running, progress)
        last_status = "running" if running else (last_runs.get(source, {}) or {}).get("status")
        if not running and progress_summary["status"] in {"paused", "interrupted"} and progress_summary["resume_available"]:
            last_status = progress_summary["status"]
        if running and progress_summary["pause_requested"]:
            last_status = "pause_requested"
        rows.append(
            {
                **definition,
                "running": running,
                "running_task": running_tasks.get(source),
                "last_status": last_status,
                "last_started_at": running_tasks.get(source, {}).get("started_at"),
                "last_run_at": (
                    running_tasks.get(source, {}).get("started_at")
                    or (last_runs.get(source, {}) or {}).get("finished_at")
                    or (last_runs.get(source, {}) or {}).get("updated_at")
                    or progress_summary.get("updated_at")
                ),
                "last_finished_at": (last_runs.get(source, {}) or {}).get("finished_at") or (last_runs.get(source, {}) or {}).get("updated_at"),
                "last_duration_human": running_tasks.get(source, {}).get("runtime_human") or "-",
                "last_run_result": _crawler_last_run_summary(last_runs.get(source, {}) or {}),
                "progress": progress_summary,
                "progress_status": progress_summary["status"],
                "pause_requested": progress_summary["pause_requested"],
                "resume_available": progress_summary["resume_available"],
                "runs": 0,
                "total_found": 0,
                "new_added": 0,
                "updated": 0,
                "failed": 0,
            }
        )
    return rows


def _crawler_last_run_summary(last_run: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    if not isinstance(last_run, dict) or not last_run:
        return None
    raw_result = last_run.get("result") if isinstance(last_run.get("result"), dict) else {}
    metrics = last_run.get("metrics") if isinstance(last_run.get("metrics"), dict) else {}
    if not metrics and isinstance(raw_result.get("metrics"), dict):
        metrics = raw_result.get("metrics") or {}
    status = str(last_run.get("status") or raw_result.get("status") or "unknown")
    reason = last_run.get("reason") or raw_result.get("reason") or raw_result.get("anomaly_reason") or last_run.get("error") or raw_result.get("error")

    results = raw_result.get("results") if isinstance(raw_result.get("results"), dict) else {}
    total_found = raw_result.get("total_found")
    saved_total = raw_result.get("saved_total")
    failure_count = raw_result.get("failure_count")
    processed_company_count = len(results) if results else None
    if results:
        total_found = total_found if total_found is not None else sum(
            int(item.get("total_found") or item.get("observed_jobs") or 0)
            for item in results.values()
            if isinstance(item, dict)
        )
        saved_total = saved_total if saved_total is not None else sum(
            int(item.get("saved") or item.get("new_added") or 0)
            for item in results.values()
            if isinstance(item, dict)
        )
        failure_count = failure_count if failure_count is not None else sum(
            1
            for item in results.values()
            if isinstance(item, dict) and item.get("error")
        )

    duration_seconds = metrics.get("duration_seconds") if isinstance(metrics, dict) else None
    return {
        "status": status,
        "status_label": _crawler_result_status_label(status),
        "reason": _crawler_result_reason_label(reason),
        "finished_at": last_run.get("finished_at") or last_run.get("updated_at"),
        "manual": bool(last_run.get("manual")),
        "duration_human": _human_duration(int(duration_seconds)) if duration_seconds is not None else None,
        "total_found": int(total_found or 0),
        "saved_total": int(saved_total or 0),
        "failure_count": int(failure_count or 0),
        "processed_company_count": int(processed_company_count or 0),
    }


def _crawler_result_status_label(status: str) -> str:
    labels = {
        "completed": "完成",
        "completed_low_load": "完成（低负载）",
        "disabled": "未运行：已暂停",
        "mocked": "未运行：mock",
        "skipped_circuit_open": "未运行：断路器打开",
        "skipped_due_to_mutex": "未运行：已有同源任务",
        "queued_due_to_mutex": "已排队：已有同源任务",
        "delayed_due_to_system_pressure": "延后：系统压力高",
        "skipped_due_to_system_pressure": "未运行：系统压力高",
        "queued_due_to_system_pressure": "已排队：系统压力高",
        "budget_exceeded": "失败：超时",
        "failed": "失败",
        "running": "运行中",
        "pause_requested": "暂停中",
        "paused": "已暂停",
        "interrupted": "异常中断",
    }
    return labels.get(status, status or "-")


def _crawler_result_reason_label(reason: Any) -> Optional[str]:
    if not reason:
        return None
    text_value = str(reason)
    labels = {
        "disabled_by_scraper_control": "该爬虫在控制文件里被暂停。",
        "disabled_by_scraper_enabled_sources": "该爬虫不在启用列表里。",
        "temporarily_disabled_for_company_expansion": "当前配置为 mock，暂时不执行真实抓取。",
        "the same scraper source is already running": "同一个爬虫已经在运行，本次已进入等待队列。",
        "queued_due_to_system_pressure": "系统压力高，本次不会取消，会等待下一次自动重试。",
        "budget_exceeded": "本轮超过预算时间后停止。",
        "timeout_failed": "部分公司抓取超时。",
    }
    return labels.get(text_value, text_value)


def _job_link_health_task_summary() -> Dict[str, Any]:
    runtime = _read_runtime_status()
    last_runs = runtime.get("last_runs") if isinstance(runtime.get("last_runs"), dict) else {}
    runtime_task = (runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}).get("job_link_health_check") or {}
    last_run = last_runs.get("job_link_health_check") if isinstance(last_runs.get("job_link_health_check"), dict) else {}
    schedule = _read_job_link_health_schedule()
    preset = _schedule_to_preset(schedule)
    latest_result = {}
    if isinstance(last_run.get("result"), dict):
        latest_result = last_run.get("result") or {}
    elif isinstance(last_run.get("results"), dict):
        latest_result = last_run.get("results") or {}
    elif isinstance(last_run.get("payload"), dict):
        latest_result = last_run.get("payload") or {}

    checked = latest_result.get("checked") or latest_result.get("result", {}).get("checked") or 0
    invalid = latest_result.get("invalid") or latest_result.get("result", {}).get("invalid") or 0
    ok = latest_result.get("ok") or latest_result.get("result", {}).get("ok") or 0
    error = latest_result.get("error") or latest_result.get("result", {}).get("error") or 0
    return {
        "id": "job_link_health_check",
        "label": "职位健康检查",
        "description": "检查岗位名、公司名、真实 URL、城市/地址、JD 正文长度，以及链接 404、失效页或详情不匹配。",
        "auto_enabled": _read_job_link_health_auto_enabled(),
        "frequency": preset,
        "frequency_label": SCHEDULE_PRESETS[preset]["label"],
        "schedule": schedule,
        "running": bool(runtime_task),
        "runtime_human": runtime_task.get("runtime_human") or "-",
        "started_at": runtime_task.get("started_at"),
        "updated_at": runtime_task.get("updated_at"),
        "last_run_at": runtime_task.get("started_at") or last_run.get("finished_at") or last_run.get("updated_at"),
        "last_finished_at": last_run.get("finished_at") or last_run.get("updated_at"),
        "last_status": last_run.get("status") or ("running" if runtime_task else "idle"),
        "checked": int(checked or 0),
        "ok": int(ok or 0),
        "invalid": int(invalid or 0),
        "error": int(error or 0),
    }


def _merge_crawler_stats(crawler_types: list[Dict[str, Any]], source_stats: list[Dict[str, Any]]) -> list[Dict[str, Any]]:
    batch_ids = _batch_source_ids()
    merged = [dict(item) for item in crawler_types]
    by_id = {item["id"]: item for item in merged}
    for row in source_stats:
        crawler_id = _source_to_crawler_type(row["source"], batch_ids)
        if not crawler_id or crawler_id not in by_id:
            continue
        target = by_id[crawler_id]
        target["runs"] = int(target.get("runs") or 0) + int(row.get("runs") or 0)
        target["total_found"] = int(target.get("total_found") or 0) + int(row.get("total_found") or 0)
        target["new_added"] = int(target.get("new_added") or 0) + int(row.get("new_added") or 0)
        target["updated"] = int(target.get("updated") or 0) + int(row.get("updated") or 0)
        if row.get("last_started_at") and (
            not target.get("last_run_at") or row["last_started_at"] > target["last_run_at"]
        ):
            target["last_run_at"] = row["last_started_at"]
    return merged


def _merge_running_crawler_stats(crawler_types: list[Dict[str, Any]], running_logs: list[Dict[str, Any]]) -> list[Dict[str, Any]]:
    batch_ids = _batch_source_ids()
    merged = [dict(item) for item in crawler_types]
    by_id = {item["id"]: item for item in merged}
    grouped: Dict[str, Dict[str, Any]] = {}
    for log in running_logs:
        crawler_id = _source_to_crawler_type(str(log.get("source") or ""), batch_ids)
        if not crawler_id:
            continue
        bucket = grouped.setdefault(
            crawler_id,
            {
                "logs": [],
                "total_found": 0,
                "new_added": 0,
                "updated": 0,
                "failed": 0,
                "started_at": None,
                "duration_seconds": 0,
            },
        )
        bucket["logs"].append(log)
        bucket["total_found"] += int(log.get("total_found") or 0)
        bucket["new_added"] += int(log.get("new_added") or 0)
        bucket["updated"] += int(log.get("updated") or 0)
        bucket["failed"] += int(log.get("failed") or 0)
        started_at = log.get("started_at")
        if started_at and (bucket["started_at"] is None or started_at < bucket["started_at"]):
            bucket["started_at"] = started_at
        bucket["duration_seconds"] = max(bucket["duration_seconds"], int(log.get("duration_seconds") or 0))
    for crawler_id, data in grouped.items():
        if crawler_id not in by_id:
            continue
        target = by_id[crawler_id]
        target["running_logs"] = data["logs"]
        target["running_total_found"] = data["total_found"]
        target["running_new_added"] = data["new_added"]
        target["running_updated"] = data["updated"]
        target["running_failed"] = data["failed"]
    return merged


def _merge_runtime_crawler_stats(crawler_types: list[Dict[str, Any]], runtime_tasks: Dict[str, Any]) -> list[Dict[str, Any]]:
    merged = [dict(item) for item in crawler_types]
    by_id = {item["id"]: item for item in merged}
    for source, task in (runtime_tasks or {}).items():
        if not isinstance(task, dict) or source not in by_id:
            continue
        target = by_id[source]
        target["running_total_found"] = int(task.get("round_total_found") or target.get("running_total_found") or 0)
        target["running_new_added"] = int(task.get("round_new_added") or target.get("running_new_added") or 0)
        target["running_updated"] = int(task.get("round_updated") or target.get("running_updated") or 0)
        target["running_failed"] = int(task.get("round_failed") or target.get("running_failed") or 0)
        target["current_company_id"] = task.get("current_company_id")
        target["current_company_name"] = task.get("current_company_name")
        target["current_company_index"] = task.get("current_company_index")
        target["target_company_count"] = task.get("target_company_count")
    return merged


def _aggregate_recent_logs_by_crawler(logs: list[Dict[str, Any]]) -> list[Dict[str, Any]]:
    batch_ids = _batch_source_ids()
    grouped_sources = {*_company_batch_sources(), *_platform_sources()}
    grouped: Dict[str, Dict[str, Any]] = {}

    for log in logs:
        source = str(log.get("source") or "")
        crawler_id = _source_to_crawler_type(source, batch_ids)
        if crawler_id not in grouped_sources:
            continue
        bucket = grouped.setdefault(
            crawler_id,
            {
                "id": f"recent_{crawler_id}",
                "source": crawler_id,
                "display_source": _crawler_display(crawler_id)["label"],
                "status": "completed",
                "total_found": 0,
                "new_added": 0,
                "updated": 0,
                "failed": 0,
                "started_at": log.get("started_at"),
                "finished_at": log.get("finished_at"),
                "duration_seconds": 0,
                "duration_human": "-",
                "error_message": "",
                "companies": [],
            },
        )
        bucket["total_found"] += int(log.get("total_found") or 0)
        bucket["new_added"] += int(log.get("new_added") or 0)
        bucket["updated"] += int(log.get("updated") or 0)
        bucket["failed"] += int(log.get("failed") or 0)
        if log.get("status") == "running":
            bucket["status"] = "running"
        elif log.get("status") == "failed" and bucket["status"] != "running":
            bucket["status"] = "failed"
        if log.get("started_at") and (not bucket.get("started_at") or log["started_at"] < bucket["started_at"]):
            bucket["started_at"] = log["started_at"]
        if log.get("finished_at") and (not bucket.get("finished_at") or log["finished_at"] > bucket["finished_at"]):
            bucket["finished_at"] = log["finished_at"]
        bucket["duration_seconds"] += int(log.get("duration_seconds") or 0)
        if log.get("error_message"):
            bucket["error_message"] = "; ".join(filter(None, [bucket.get("error_message"), f"{source}: {log['error_message']}"]))
        bucket["companies"].append(_company_display_name(source))

    rows = []
    for bucket in grouped.values():
        companies = list(dict.fromkeys(bucket.get("companies") or []))
        bucket["company_hint"] = "、".join(companies[:3]) + (f" 等 {len(companies)} 家" if len(companies) > 3 else "")
        bucket["duration_human"] = _human_duration(bucket.get("duration_seconds"))
        rows.append(bucket)
    return sorted(rows, key=lambda row: row.get("started_at") or "", reverse=True)


def _batch_source_ids() -> Dict[str, set[str]]:
    return {
        source: set(_runtime_company_batch_ids(source))
        for source in _company_batch_sources()
    }


def _source_to_crawler_type(source: str, batch_ids: Dict[str, set[str]]) -> Optional[str]:
    if source in {"guopin", "eleduck"}:
        return source
    for batch_name, ids in batch_ids.items():
        if source == batch_name or source in ids:
            return batch_name
    return None


def _is_fresh_running_log(log: Dict[str, Any]) -> bool:
    stale_after_seconds = _dashboard_running_stale_after_seconds()
    return int(log.get("duration_seconds") or 0) <= stale_after_seconds


def _load_database_stats() -> Dict[str, Any]:
    cutoff_30d = _now() - timedelta(days=30)
    errors: list[str] = []
    _ensure_dashboard_database_connection()
    db = SessionLocal()
    try:
        db.execute(text("SELECT 1"))
        recent_logs = _run_db_stat(
            db,
            errors,
            "recent_logs",
            [],
            lambda db: (
                db.query(JobScrapeLog)
                .filter(JobScrapeLog.started_at >= cutoff_30d)
                .order_by(desc(JobScrapeLog.started_at))
                .limit(50)
                .all()
            ),
        )
        recent_log_dicts = [_log_to_dict(log) for log in recent_logs]
        running_logs = _run_db_stat(
            db,
            errors,
            "running_logs",
            [],
            lambda db: (
                db.query(JobScrapeLog)
                .filter(JobScrapeLog.status == "running")
                .filter(JobScrapeLog.started_at >= _now() - timedelta(seconds=_dashboard_running_stale_after_seconds()))
                .order_by(desc(JobScrapeLog.started_at))
                .limit(80)
                .all()
            ),
        )
        running_log_dicts = [_log_to_dict(log) for log in running_logs]
        source_rows = _run_db_stat(
            db,
            errors,
            "source_stats",
            [],
            lambda db: (
                db.query(
                    JobScrapeLog.source,
                    func.count(JobScrapeLog.id),
                    func.coalesce(func.sum(JobScrapeLog.total_found), 0),
                    func.coalesce(func.sum(JobScrapeLog.new_added), 0),
                    func.coalesce(func.sum(JobScrapeLog.updated), 0),
                    func.max(JobScrapeLog.started_at),
                )
                .filter(JobScrapeLog.started_at >= cutoff_30d)
                .group_by(JobScrapeLog.source)
                .order_by(desc(func.max(JobScrapeLog.started_at)))
                .limit(80)
                .all()
            ),
        )
        active_jobs = _run_db_stat(
            db,
            errors,
            "active_jobs",
            0,
            lambda db: db.query(func.count(Job.id)).filter(Job.is_active == True).scalar() or 0,
        )
        total_jobs = _run_db_stat(
            db,
            errors,
            "total_jobs",
            0,
            lambda db: db.query(func.count(Job.id)).scalar() or 0,
        )
        jobs_last_24h = _run_db_stat(
            db,
            errors,
            "jobs_last_24h",
            0,
            lambda db: (
                db.query(func.count(Job.id))
                .filter(Job.created_at >= _now() - timedelta(hours=24))
                .scalar()
                or 0
            ),
        )
        all_time_stats = _run_db_stat(
            db,
            errors,
            "all_time_stats",
            _empty_stats()["all_time"],
            lambda db: _sum_logs(db, cutoff_30d),
        )
        last_24h_stats = _run_db_stat(
            db,
            errors,
            "last_24h_stats",
            _empty_stats()["last_24h"],
            lambda db: _sum_logs(db, _now() - timedelta(hours=24)),
        )
        diagnostics = _run_db_stat(
            db,
            errors,
            "diagnostics",
            {},
            _load_database_diagnostics,
        )
    finally:
        db.close()

    source_stats = [
        {
            "source": source,
            "runs": int(runs or 0),
            "total_found": int(total_found or 0),
            "new_added": int(new_added or 0),
            "updated": int(updated or 0),
            "last_started_at": _iso(last_started_at),
        }
        for source, runs, total_found, new_added, updated, last_started_at in source_rows
    ]
    return {
        "partial_errors": errors,
        "diagnostics": diagnostics,
        "running_logs": running_log_dicts,
        "recent_logs": recent_log_dicts,
        "stats": {
            "all_time": all_time_stats,
            "last_24h": last_24h_stats,
            "jobs": {
                "total": int(total_jobs),
                "active": int(active_jobs),
                "created_last_24h": int(jobs_last_24h),
            },
            "by_source": source_stats,
        },
    }


def _reconcile_stale_running_logs() -> Optional[str]:
    try:
        def _mark(db):
            cutoff = _now() - timedelta(minutes=max(1, _dashboard_running_stale_after_seconds() // 60))
            logs = db.query(JobScrapeLog).filter(
                JobScrapeLog.status == "running",
                JobScrapeLog.started_at < cutoff,
            ).all()
            now = _now()
            for log in logs:
                crawler_id = _source_to_crawler_type(str(log.source or ""), _batch_source_ids())
                crawler_label = _crawler_display(crawler_id)["label"] if crawler_id else str(log.source or "")
                log.status = "failed"
                log.error_message = (
                    f"dashboard_reconciled_stale_running_log "
                    f"[crawler={crawler_id or log.source}; label={crawler_label}; source={log.source}]"
                )
                log.finished_at = now
                if log.started_at:
                    log.duration_seconds = int((log.finished_at - log.started_at).total_seconds())
            if logs:
                db.commit()
            return len(logs)

        count = _with_db_retry(_mark)
        if count:
            return f"已将 {count} 条陈旧 running 记录标记为 failed"
    except Exception as exc:
        return f"陈旧 running 记录 reconcile 失败：{exc}"
    return None


def build_dashboard_status() -> Dict[str, Any]:
    _cleanup_manual_processes()
    lock = _read_worker_lock()
    state = _read_json_file(settings.scraper_state_file)
    runtime = _read_runtime_status()
    runtime_tasks = runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}
    running_from_runtime = bool(runtime_tasks or _manual_run_processes)
    status: Dict[str, Any] = {
        "generated_at": _now().isoformat(),
        "service": {
            "mode": "local_dashboard_only",
            "host": "127.0.0.1",
            "worker_running": running_from_runtime,
            "running_from_runtime": running_from_runtime,
        },
        "database": {
            "ok": False,
            "error": None,
            "db_url": _db_url_for_display(settings.db_url),
            "ssh_tunnel": TUNNEL_INFO,
            "diagnostics": {},
        },
        "settings": {
            "lock_file": settings.scraper_lock_file,
            "state_file": settings.scraper_state_file,
            "progress_file": str(_scraper_progress_path()),
            "timezone": settings.scraper_timezone,
            "run_on_start": settings.scraper_run_on_start,
            "company_max_pages": settings.scraper_company_max_pages,
            "round_budget_minutes": settings.scraper_budget_round_minutes,
            "cpu_threshold_percent": settings.scraper_health_cpu_5m_threshold_percent,
            "cpu_resume_threshold_percent": getattr(settings, "scraper_health_cpu_resume_threshold_percent", 80.0),
            "memory_available_threshold_percent": settings.scraper_health_memory_available_threshold_percent,
        },
        "worker_lock": lock,
        "runtime": runtime,
        "progress": _read_scraper_progress(),
        "job_link_health_task": _job_link_health_task_summary(),
        "local_machine": _local_machine_status(),
        "state": state,
        "running_logs": [],
        "stale_running_logs": [],
        "recent_logs": [],
        "recent_crawler_runs": [],
        "stats": _empty_stats(),
        "whitelist": _runtime_whitelist(),
        "company_profile_prefetch": _company_profile_prefetch_status(),
        "all_companies": _all_company_list(),
    }

    last_error: Optional[Exception] = None
    with _database_status_lock:
        reconcile_message = _reconcile_stale_running_logs()
        for _attempt in range(2):
            try:
                database_payload = _load_database_stats()
                recent_logs = database_payload["recent_logs"]
                status["stats"] = database_payload["stats"]
                status["stats"]["crawler_types"] = _merge_crawler_stats(
                    _default_crawler_types(),
                    status["stats"].get("by_source") or [],
                )
                running_logs = [
                    log for log in (database_payload.get("running_logs") or [])
                    if _is_fresh_running_log(log)
                ]
                status["running_logs"] = running_logs
                status["stats"]["crawler_types"] = _merge_running_crawler_stats(
                    status["stats"]["crawler_types"],
                    running_logs,
                )
                status["stats"]["crawler_types"] = _merge_runtime_crawler_stats(
                    status["stats"]["crawler_types"],
                    runtime_tasks,
                )
                recent_counts = _recent_job_counts_by_crawler(minutes=10)
                for row in status["stats"]["crawler_types"]:
                    recent_count = recent_counts.get(row["id"], {})
                    row["created_last_window"] = int(recent_count.get("created_last_window") or 0)
                status["recent_logs"] = recent_logs
                status["recent_crawler_runs"] = _aggregate_recent_logs_by_crawler(recent_logs)
                status["database"] = {
                    "ok": True,
                    "error": "; ".join(
                        [item for item in [reconcile_message, *(database_payload.get("partial_errors") or [])] if item]
                    ) or None,
                    "window": "last_30_days_for_scrape_logs",
                    "db_url": _db_url_for_display(settings.db_url),
                    "ssh_tunnel": TUNNEL_INFO,
                    "diagnostics": database_payload.get("diagnostics") or {},
                }
                break
            except Exception as exc:
                last_error = exc
                continue

    if last_error is not None and not status["database"]["ok"]:
        status["database"] = {
            "ok": False,
            "error": str(last_error),
            "db_url": _db_url_for_display(settings.db_url),
            "ssh_tunnel": TUNNEL_INFO,
            "diagnostics": {},
        }
    return status


def render_public_web_page(initial_route: str = "jobs") -> str:
    html = (APP_DIR / "app" / "web" / "jobs.html").read_text(encoding="utf-8")
    if initial_route == "home":
        return (
            html
            .replace("<title>JobPal 搜索</title>", "<title>JobPal 首页</title>")
            .replace('<a data-nav="home" href="/">首页</a>', '<a data-nav="home" class="active" href="/">首页</a>')
            .replace('<a data-nav="jobs" class="active" href="/jobs">搜索</a>', '<a data-nav="jobs" href="/jobs">搜索</a>')
            .replace('<section class="page" id="homePage" hidden>', '<section class="page" id="homePage">')
            .replace('<section class="page" id="jobsPage">', '<section class="page" id="jobsPage" hidden>')
        )
    return html


@app.get("/", include_in_schema=False)
def root():
    return HTMLResponse(render_public_web_page("home"))


@app.head("/", include_in_schema=False)
def root_head():
    return Response(status_code=200)


@app.get("/jobs", response_class=HTMLResponse, include_in_schema=False)
def public_jobs_page():
    return HTMLResponse(render_public_web_page("jobs"))


@app.get("/favicon.ico", include_in_schema=False)
def favicon():
    return FileResponse(APP_DIR / "app" / "web" / "assets" / "jobpal-logo.png", media_type="image/png")


@app.get("/api/admin/scraper/dashboard/status", include_in_schema=False)
def dashboard_status():
    return JSONResponse(build_dashboard_status())


@app.get("/api/admin/scraper/dashboard/logs", include_in_schema=False)
def dashboard_logs():
    return JSONResponse({"logs": _read_local_logs(), "generated_at": _now().isoformat()})


@app.post("/api/admin/scraper/dashboard/rag/knowledge/seed", include_in_schema=False)
def dashboard_rag_knowledge_seed():
    def _seed(db):
        result = KnowledgeBaseService(db).seed_default_knowledge()
        if not result.get("ok"):
            return {"error": result.get("message") or result.get("error") or "知识库初始化失败", **result}
        return result

    try:
        payload = _with_db_retry(_seed)
        status_code = 200 if not payload.get("error") else 500
        return JSONResponse(payload, status_code=status_code)
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/rag/knowledge/summary", include_in_schema=False)
def dashboard_rag_knowledge_summary():
    def _load(db):
        return KnowledgeBaseService(db).summary()

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/rag/knowledge/chunks", include_in_schema=False)
def dashboard_rag_knowledge_chunks(
    knowledge_type: Optional[str] = None,
    q: Optional[str] = None,
    limit: int = 80,
):
    def _load(db):
        return KnowledgeBaseService(db).list_chunks(knowledge_type=knowledge_type, query_text=q, limit=limit)

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/rag/knowledge/documents", include_in_schema=False)
def dashboard_rag_knowledge_documents(
    knowledge_type: Optional[str] = None,
    source_id: Optional[str] = None,
    q: Optional[str] = None,
    limit: int = 120,
):
    def _load(db):
        return KnowledgeBaseService(db).list_documents(
            knowledge_type=knowledge_type,
            source_id=source_id,
            query_text=q,
            limit=limit,
        )

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/rag/knowledge/documents/{document_id}", include_in_schema=False)
def dashboard_rag_knowledge_document(document_id: str):
    def _load(db):
        return KnowledgeBaseService(db).get_document(document_id)

    try:
        payload = _with_db_retry(_load)
        status_code = 200 if payload.get("ok") else (404 if payload.get("error") == "document_not_found" else 500)
        return JSONResponse(payload, status_code=status_code)
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/rag/knowledge/documents", include_in_schema=False)
async def dashboard_rag_knowledge_create_document(request: Request):
    payload = await request.json()

    def _save(db):
        return KnowledgeBaseService(db).upsert_document(payload)

    try:
        result = _with_db_retry(_save)
        return JSONResponse(result, status_code=200 if result.get("ok") else 400)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.put("/api/admin/scraper/dashboard/rag/knowledge/documents/{document_id}", include_in_schema=False)
async def dashboard_rag_knowledge_update_document(document_id: str, request: Request):
    payload = await request.json()

    def _save(db):
        return KnowledgeBaseService(db).upsert_document(payload, document_id=document_id)

    try:
        result = _with_db_retry(_save)
        status_code = 200 if result.get("ok") else (404 if result.get("error") == "document_not_found" else 400)
        return JSONResponse(result, status_code=status_code)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.delete("/api/admin/scraper/dashboard/rag/knowledge/documents/{document_id}", include_in_schema=False)
def dashboard_rag_knowledge_delete_document(document_id: str):
    def _delete(db):
        return KnowledgeBaseService(db).delete_document(document_id)

    try:
        result = _with_db_retry(_delete)
        status_code = 200 if result.get("ok") else (404 if result.get("error") == "document_not_found" else 400)
        return JSONResponse(result, status_code=status_code)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/rag/knowledge/upload", include_in_schema=False)
async def dashboard_rag_knowledge_upload(
    file: UploadFile = File(...),
    title: Optional[str] = None,
    knowledge_type: str = "career_knowledge",
    document_type: str = "uploaded",
    source_id: Optional[str] = None,
    source_name: Optional[str] = None,
    source_category: Optional[str] = None,
    source_url: Optional[str] = None,
    source_label: Optional[str] = None,
):
    raw = await file.read()
    content = extract_uploaded_knowledge_text(file.filename or "", raw)
    if not content:
        return JSONResponse({"ok": False, "error": "上传文件无法解析出文本内容"}, status_code=400)
    inferred_title = title or (file.filename or "RAG 上传文档").rsplit(".", 1)[0]

    def _save(db):
        return KnowledgeBaseService(db).upsert_document(
            {
                "title": inferred_title,
                "content": content,
                "knowledge_type": knowledge_type,
                "document_type": document_type,
                "source_id": source_id,
                "source_name": source_name,
                "source_category": source_category,
                "source_url": source_url,
                "source_label": source_label,
                "metadata": {"uploaded_filename": file.filename, "upload_content_type": file.content_type},
            }
        )

    try:
        result = _with_db_retry(_save)
        return JSONResponse(result, status_code=200 if result.get("ok") else 400)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/companies/{company_id}/detail", include_in_schema=False)
async def dashboard_company_detail(company_id: str, refresh: bool = False):
    try:
        return JSONResponse(
            await _company_detail_payload(
                company_id,
                force_refresh=bool(refresh),
                prune_if_ineligible=bool(refresh),
            )
        )
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/companies/{company_id}/profile/refresh", include_in_schema=False)
async def dashboard_refresh_company_profile(company_id: str):
    try:
        profile = await _fetch_and_store_company_profile(company_id)
        return JSONResponse({"ok": True, "company_id": company_id, "profile": profile})
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/company-profiles/prefetch", include_in_schema=False)
async def dashboard_prefetch_company_profiles(limit: Optional[int] = None, refresh: bool = False, full: bool = False):
    try:
        mode = "whitelist" if full else "missing"
        prefetch_limit = None if limit is None else max(1, min(int(limit), 200))
        result = _start_company_profile_prefetch(limit=prefetch_limit, refresh=bool(refresh or full), mode=mode)
        return JSONResponse({"ok": True, **result, "generated_at": _now().isoformat()})
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/company-profiles/prefetch/status", include_in_schema=False)
def dashboard_company_profiles_prefetch_status():
    return JSONResponse({"ok": True, "status": _company_profile_prefetch_status(), "generated_at": _now().isoformat()})


@app.post("/api/admin/scraper/dashboard/companies/check-whitelist", include_in_schema=False)
async def dashboard_check_whitelist_companies():
    try:
        if bool(settings.scraper_mock_whitelist_rebuild):
            return JSONResponse(_mocked_whitelist_rebuild_payload())
        return JSONResponse(await _check_all_whitelist_companies_payload())
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/companies/rebuild-whitelist", include_in_schema=False)
async def dashboard_rebuild_whitelist_companies():
    try:
        if bool(settings.scraper_mock_whitelist_rebuild):
            return JSONResponse(_mocked_whitelist_rebuild_payload())
        return JSONResponse(await _check_all_integrated_companies_payload())
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/login", response_class=HTMLResponse, include_in_schema=False)
def dashboard_login_page(request: Request):
    next_path = str(request.query_params.get("next") or f"{DASHBOARD_PROTECTED_PREFIX}/home")
    if not next_path.startswith(DASHBOARD_PROTECTED_PREFIX):
        next_path = f"{DASHBOARD_PROTECTED_PREFIX}/home"
    return HTMLResponse(_dashboard_login_page_html("请先登录 JobPal 看板。", next_path))


@app.get("/api/admin/scraper/dashboard/auth/me", include_in_schema=False)
def dashboard_auth_me(request: Request):
    if not _auth_header_from_request(request):
        return JSONResponse({"logged_in": False, "user": None})

    def _load(db):
        user = _current_dashboard_user(request, db, required=False)
        if not user:
            return {"logged_in": False, "user": None}
        return {
            "logged_in": True,
            "is_dashboard_admin": _is_dashboard_admin_user(user),
            "user": _dashboard_user_public_payload(user),
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except HTTPException as exc:
        return JSONResponse({"logged_in": False, "error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"logged_in": False, "error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/auth/send-code", include_in_schema=False)
async def dashboard_auth_send_code(request: Request):
    try:
        body = await request.json()
    except Exception:
        body = {}
    phone = str(body.get("phone") or "").strip()
    if not re.match(r"^1[3-9]\d{9}$", phone):
        return JSONResponse({"success": False, "detail": "手机号格式不正确"}, status_code=400)
    if phone != DASHBOARD_ADMIN_PHONE:
        return JSONResponse(
            {"success": False, "detail": "该手机号没有 JobPal 看板管理员权限"},
            status_code=403,
        )

    async def _send(db):
        user = db.query(User).filter(or_(User.phone == phone, User.provider_user_id == phone)).first()
        if not _is_dashboard_admin_user(user):
            raise HTTPException(status_code=403, detail="该账号没有 JobPal 看板管理员权限")
        service = SmsService(db)
        success, message, _code = await service.send_code(phone, request.client.host if request.client else "local")
        if not success:
            raise HTTPException(status_code=500, detail=message or "验证码发送失败")
        return {"success": True, "message": "验证码已发送", "expires_in": SmsService.CODE_EXPIRE_MINUTES * 60}

    db = SessionLocal()
    try:
        return JSONResponse(await _send(db))
    except HTTPException as exc:
        return JSONResponse({"success": False, "detail": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"success": False, "detail": str(exc)}, status_code=500)
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/auth/login", include_in_schema=False)
async def dashboard_auth_login(request: Request):
    try:
        body = await request.json()
    except Exception:
        body = {}
    mode = str(body.get("mode") or "code")
    phone = str(body.get("phone") or "").strip()
    code = str(body.get("code") or "").strip()
    password = str(body.get("password") or "")
    if not re.match(r"^(1[3-9]\d{9}|12312341234)$", phone):
        return JSONResponse({"success": False, "detail": "手机号格式不正确"}, status_code=400)
    if phone != DASHBOARD_ADMIN_PHONE:
        return JSONResponse(
            {"success": False, "detail": "该手机号没有 JobPal 看板管理员权限"},
            status_code=403,
        )

    db = SessionLocal()
    try:
        user = db.query(User).filter(or_(User.phone == phone, User.provider_user_id == phone)).first()
        if not _is_dashboard_admin_user(user):
            raise HTTPException(status_code=403, detail="该账号没有 JobPal 看板管理员权限")
        if mode == "password":
            if not user.password_hash:
                raise HTTPException(status_code=400, detail="该账号未设置密码，请使用验证码登录")
            if not _dashboard_verify_password(password, user.password_hash):
                raise HTTPException(status_code=400, detail="密码错误")
            legacy_hash = hashlib.sha256(password.encode()).hexdigest()
            if user.password_hash == legacy_hash:
                user.password_hash = _dashboard_hash_password(password)
            user.last_seen_at = datetime.utcnow()
            user.last_ip = request.client.host if request.client else "local"
            user.device_platform = "web_local_dashboard"
            user.app_version = "local-dashboard"
            db.commit()
            db.refresh(user)
            payload = _login_payload(user)
        else:
            if len(code) != 6:
                raise HTTPException(status_code=400, detail="验证码格式不正确")
            sms_service = SmsService(db)
            is_valid, message = sms_service.verify_code(phone, code)
            if not is_valid:
                raise HTTPException(status_code=400, detail=message)
            user.last_seen_at = datetime.utcnow()
            user.last_ip = request.client.host if request.client else "local"
            user.device_platform = "web_local_dashboard"
            user.app_version = "local-dashboard"
            db.commit()
            db.refresh(user)
            payload = _login_payload(user)
        response = JSONResponse(payload)
        response.set_cookie(
            "jobpal_dashboard_token",
            payload["token"],
            httponly=False,
            samesite="lax",
            max_age=30 * 24 * 3600,
        )
        return response
    except HTTPException as exc:
        db.rollback()
        return JSONResponse({"success": False, "detail": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        db.rollback()
        return JSONResponse({"success": False, "detail": str(exc)}, status_code=500)
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/auth/logout", include_in_schema=False)
def dashboard_auth_logout():
    response = JSONResponse({"success": True, "message": "已退出登录"})
    response.delete_cookie("jobpal_dashboard_token")
    return response


@app.get("/api/admin/scraper/dashboard/saved-jobs/ids", include_in_schema=False)
def dashboard_saved_job_ids(request: Request):
    def _load(db):
        user = _current_dashboard_user(request, db)
        rows = db.query(SavedJob.job_id).filter(SavedJob.user_id == user.id).all()
        return {"job_ids": [int(row[0]) for row in rows]}

    try:
        return JSONResponse(_with_db_retry(_load))
    except HTTPException as exc:
        return JSONResponse({"error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/saved-jobs/toggle", include_in_schema=False)
async def dashboard_toggle_saved_job(request: Request):
    try:
        body = await request.json()
        job_id = int(body.get("job_id"))
    except Exception:
        return JSONResponse({"error": "job_id 无效"}, status_code=400)

    def _toggle(db):
        user = _current_dashboard_user(request, db)
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            raise HTTPException(status_code=404, detail="职位不存在")
        existing = db.query(SavedJob).filter(SavedJob.user_id == user.id, SavedJob.job_id == job_id).first()
        if existing:
            db.delete(existing)
            db.commit()
            return {"success": True, "job_id": job_id, "is_saved": False, "message": "已取消收藏"}
        db.add(SavedJob(user_id=user.id, job_id=job_id))
        db.commit()
        return {"success": True, "job_id": job_id, "is_saved": True, "message": "收藏成功"}

    try:
        return JSONResponse(_with_db_retry(_toggle))
    except HTTPException as exc:
        return JSONResponse({"error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/saved-jobs/list", include_in_schema=False)
def dashboard_saved_jobs_list(request: Request, limit: int = 100, offset: int = 0):
    limit = max(1, min(int(limit or 100), 200))
    offset = max(0, int(offset or 0))

    def _load(db):
        user = _current_dashboard_user(request, db)
        base = db.query(SavedJob, Job).join(Job, SavedJob.job_id == Job.id).filter(SavedJob.user_id == user.id)
        total = base.count()
        rows = base.order_by(desc(SavedJob.created_at)).offset(offset).limit(limit).all()
        items = []
        for saved_job, job in rows:
            item = _job_to_dashboard_item(job, {int(job.id)})
            item["saved_at"] = _iso(saved_job.created_at)
            items.append(item)
        return {"total": int(total), "limit": limit, "offset": offset, "items": items}

    try:
        return JSONResponse(_with_db_retry(_load))
    except HTTPException as exc:
        return JSONResponse({"error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/home/data", include_in_schema=False)
def dashboard_home_data(request: Request):
    def _load(db):
        user = _current_dashboard_user(request, db, required=False)
        saved_ids: set[int] = set()
        if user:
            saved_ids = {int(row[0]) for row in db.query(SavedJob.job_id).filter(SavedJob.user_id == user.id).all()}
        active_jobs = db.query(Job).filter(Job.is_active == True)
        recent_jobs = active_jobs.order_by(desc(Job.created_at)).limit(8).all()
        remote_count = active_jobs.filter(Job.is_remote == True).count()
        saved_rows = []
        if user:
            saved_rows = (
                db.query(SavedJob, Job)
                .join(Job, SavedJob.job_id == Job.id)
                .filter(SavedJob.user_id == user.id)
                .order_by(desc(SavedJob.created_at))
                .limit(6)
                .all()
            )
        return {
            "logged_in": bool(user),
            "user": {
                "user_id": int(user.id),
                "phone_masked": _mask_phone(user.phone),
                "nickname": user.nickname,
                "job_intention": user.job_intention,
            } if user else None,
            "stats": {
                "active_jobs": int(active_jobs.count()),
                "created_last_24h": int(active_jobs.filter(Job.created_at >= _now() - timedelta(hours=24)).count()),
                "remote_jobs": int(remote_count),
                "saved_jobs": len(saved_ids),
            },
            "recent_jobs": [_job_to_dashboard_item(job, saved_ids, include_description_limit=220) for job in recent_jobs],
            "saved_jobs": [
                {**_job_to_dashboard_item(job, saved_ids, include_description_limit=180), "saved_at": _iso(saved_job.created_at)}
                for saved_job, job in saved_rows
            ],
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


def _dashboard_table_exists(db, table_name: str) -> bool:
    try:
        return bool(inspect(db.get_bind()).has_table(table_name))
    except Exception:
        return False


def _dashboard_table_columns(db, table_name: str) -> set[str]:
    try:
        return {str(column.get("name")) for column in inspect(db.get_bind()).get_columns(table_name)}
    except Exception:
        return set()


def _float_value(value: Any) -> float:
    if value is None:
        return 0.0
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def _dashboard_estimate_ai_cost(model_name: Optional[str], input_tokens: int, output_tokens: int) -> float:
    pricing_cfg = settings.ai_model_pricing.get(model_name or "") or settings.ai_model_pricing.get(settings.ai_model_name)
    input_price = float((pricing_cfg or {}).get("input", 1.0))
    output_price = float((pricing_cfg or {}).get("output", 3.0))
    return (int(input_tokens or 0) / 1_000_000) * input_price + (int(output_tokens or 0) / 1_000_000) * output_price


def _active_pro_user_query(db, now: datetime):
    return (
        db.query(User)
        .filter(User.is_pro == True)
        .filter(or_(User.pro_expire_at == None, User.pro_expire_at > now))
    )


def _load_production_dashboard_data(db) -> Dict[str, Any]:
    now = _now()
    cutoff_24h = now - timedelta(hours=24)
    cutoff_7d = now - timedelta(days=7)
    cutoff_30d = now - timedelta(days=30)
    current_month = now.strftime("%Y-%m")
    errors: list[str] = []
    table_names = [
        "users",
        "jobs",
        "company_profiles",
        "search_query_logs",
        "saved_jobs",
        "payment_orders",
        "membership_entitlements",
        "ai_logs",
        "ai_usage_monthly",
        "user_jobs",
        "user_interviews",
        "user_resumes",
        "user_chat_sessions",
    ]
    table_status = {name: _dashboard_table_exists(db, name) for name in table_names}
    table_columns = {
        name: _dashboard_table_columns(db, name) if table_status.get(name) else set()
        for name in table_names
    }

    def section(name: str, fallback: Dict[str, Any], loader):
        try:
            return loader()
        except Exception as exc:
            db.rollback()
            errors.append(f"{name}: {exc}")
            payload = dict(fallback)
            payload["available"] = False
            return payload

    def count_or_zero(query) -> int:
        return int(query.scalar() or 0)

    def count_model(model) -> int:
        return int(db.query(func.count(model.id)).scalar() or 0)

    def load_users() -> Dict[str, Any]:
        total_accounts = count_model(User)
        registered_users = count_or_zero(
            db.query(func.count(User.id)).filter(
                or_(User.provider != "anonymous", User.phone.isnot(None), User.email.isnot(None))
            )
        )
        active_24h = count_or_zero(db.query(func.count(User.id)).filter(User.last_seen_at >= cutoff_24h))
        active_7d = count_or_zero(db.query(func.count(User.id)).filter(User.last_seen_at >= cutoff_7d))
        active_30d = count_or_zero(db.query(func.count(User.id)).filter(User.last_seen_at >= cutoff_30d))
        provider_rows = (
            db.query(User.provider, func.count(User.id), func.max(User.created_at), func.max(User.last_seen_at))
            .group_by(User.provider)
            .order_by(desc(func.count(User.id)))
            .all()
        )
        platform_rows = (
            db.query(User.device_platform, func.count(User.id), func.max(User.last_seen_at))
            .filter(User.device_platform.isnot(None))
            .group_by(User.device_platform)
            .order_by(desc(func.count(User.id)))
            .limit(12)
            .all()
        )
        latest_rows = db.query(User).order_by(desc(User.created_at)).limit(12).all()
        return {
            "available": True,
            "total_accounts": total_accounts,
            "registered_users": int(registered_users),
            "anonymous_users": max(0, total_accounts - int(registered_users)),
            "phone_bound_users": count_or_zero(db.query(func.count(User.id)).filter(User.phone.isnot(None))),
            "email_bound_users": count_or_zero(db.query(func.count(User.id)).filter(User.email.isnot(None))),
            "ai_consent_users": count_or_zero(db.query(func.count(User.id)).filter(User.ai_consent == True)),
            "new_users_24h": count_or_zero(db.query(func.count(User.id)).filter(User.created_at >= cutoff_24h)),
            "new_users_7d": count_or_zero(db.query(func.count(User.id)).filter(User.created_at >= cutoff_7d)),
            "new_users_30d": count_or_zero(db.query(func.count(User.id)).filter(User.created_at >= cutoff_30d)),
            "active_users_24h": active_24h,
            "active_users_7d": active_7d,
            "active_users_30d": active_30d,
            "active_rate_30d": _ratio(active_30d, total_accounts),
            "by_provider": [
                {
                    "provider": provider or "unknown",
                    "users": int(count or 0),
                    "latest_signup_at": _iso(latest_signup_at),
                    "latest_seen_at": _iso(latest_seen_at),
                }
                for provider, count, latest_signup_at, latest_seen_at in provider_rows
            ],
            "by_platform": [
                {
                    "platform": platform or "unknown",
                    "users": int(count or 0),
                    "latest_seen_at": _iso(latest_seen_at),
                }
                for platform, count, latest_seen_at in platform_rows
            ],
            "latest_users": [
                {
                    "id": int(user.id),
                    "provider": user.provider,
                    "phone_masked": _mask_phone(user.phone),
                    "email_masked": _mask_email(user.email),
                    "device_platform": user.device_platform,
                    "is_pro": bool(user.is_pro),
                    "pro_type": user.pro_type,
                    "created_at": _iso(user.created_at),
                    "last_seen_at": _iso(user.last_seen_at),
                }
                for user in latest_rows
            ],
        }

    def load_membership() -> Dict[str, Any]:
        active_query = _active_pro_user_query(db, now)
        active_pro = int(active_query.count())
        pro_flag_users = count_or_zero(db.query(func.count(User.id)).filter(User.is_pro == True))
        expired_pro = count_or_zero(
            db.query(func.count(User.id))
            .filter(User.is_pro == True)
            .filter(User.pro_expire_at.isnot(None))
            .filter(User.pro_expire_at <= now)
        )
        expiring_7d = count_or_zero(
            db.query(func.count(User.id))
            .filter(User.is_pro == True)
            .filter(User.pro_expire_at.isnot(None))
            .filter(User.pro_expire_at > now)
            .filter(User.pro_expire_at <= now + timedelta(days=7))
            .filter(or_(User.pro_type == None, User.pro_type != "lifetime"))
        )
        type_rows = (
            db.query(User.pro_type, func.count(User.id), func.max(User.pro_expire_at))
            .filter(User.is_pro == True)
            .group_by(User.pro_type)
            .order_by(desc(func.count(User.id)))
            .all()
        )
        payload: Dict[str, Any] = {
            "available": True,
            "active_pro_users": active_pro,
            "pro_flag_users": pro_flag_users,
            "expired_pro_users": expired_pro,
            "pro_expiring_7d": expiring_7d,
            "lifetime_users": count_or_zero(
                db.query(func.count(User.id)).filter(User.is_pro == True).filter(User.pro_type == "lifetime")
            ),
            "pro_conversion_rate": _ratio(active_pro, count_model(User)),
            "by_type": [
                {
                    "pro_type": pro_type or "未标记",
                    "users": int(count or 0),
                    "latest_expire_at": _iso(latest_expire_at),
                }
                for pro_type, count, latest_expire_at in type_rows
            ],
            "paid_orders": {"available": False, "total_paid_orders": 0, "paid_users": 0, "by_currency": [], "recent_orders": []},
            "entitlements": {"available": False, "active_entitlements": 0, "by_source": [], "by_kind": []},
        }

        if table_status.get("payment_orders"):
            paid_condition = or_(PaymentOrder.status.in_(["paid", "success", "completed"]), PaymentOrder.paid_at.isnot(None))
            payment_columns = table_columns.get("payment_orders") or set()
            recent_selects = [
                "po.order_no AS order_no",
                "po.user_id AS user_id",
                "po.product_name AS product_name",
                "po.product_id AS product_id",
                "po.amount AS amount",
                "po.currency AS currency",
                "po.payment_method AS payment_method",
                "po.status AS status",
                "po.paid_at AS paid_at",
                "u.phone AS phone",
            ]
            recent_selects.append("po.platform AS platform" if "platform" in payment_columns else "NULL AS platform")
            currency_rows = (
                db.query(
                    PaymentOrder.currency,
                    func.count(PaymentOrder.id),
                    func.coalesce(func.sum(PaymentOrder.amount), 0),
                )
                .filter(paid_condition)
                .group_by(PaymentOrder.currency)
                .order_by(desc(func.coalesce(func.sum(PaymentOrder.amount), 0)))
                .all()
            )
            recent_rows = db.execute(
                text(
                    "SELECT "
                    + ", ".join(recent_selects)
                    + " FROM payment_orders po "
                    + "LEFT JOIN users u ON po.user_id = u.id "
                    + "WHERE (po.status IN ('paid', 'success', 'completed') OR po.paid_at IS NOT NULL) "
                    + "ORDER BY po.paid_at DESC, po.created_at DESC LIMIT 12"
                )
            ).mappings().all()
            payload["paid_orders"] = {
                "available": True,
                "total_orders": count_model(PaymentOrder),
                "total_paid_orders": count_or_zero(db.query(func.count(PaymentOrder.id)).filter(paid_condition)),
                "paid_orders_30d": count_or_zero(
                    db.query(func.count(PaymentOrder.id)).filter(paid_condition).filter(PaymentOrder.paid_at >= cutoff_30d)
                ),
                "paid_users": count_or_zero(
                    db.query(func.count(func.distinct(PaymentOrder.user_id))).filter(paid_condition)
                ),
                "cny_paid_amount": _float_value(
                    db.query(func.coalesce(func.sum(PaymentOrder.amount), 0))
                    .filter(paid_condition)
                    .filter(PaymentOrder.currency == "CNY")
                    .scalar()
                ),
                "cny_paid_amount_30d": _float_value(
                    db.query(func.coalesce(func.sum(PaymentOrder.amount), 0))
                    .filter(paid_condition)
                    .filter(PaymentOrder.currency == "CNY")
                    .filter(PaymentOrder.paid_at >= cutoff_30d)
                    .scalar()
                ),
                "by_currency": [
                    {"currency": currency or "未知", "orders": int(count or 0), "amount": _float_value(amount)}
                    for currency, count, amount in currency_rows
                ],
                "recent_orders": [
                    {
                        "order_no": row.get("order_no"),
                        "user_id": int(row.get("user_id") or 0),
                        "phone_masked": _mask_phone(row.get("phone")),
                        "product_name": row.get("product_name"),
                        "product_id": row.get("product_id"),
                        "amount": _float_value(row.get("amount")),
                        "currency": row.get("currency"),
                        "platform": row.get("platform"),
                        "payment_method": row.get("payment_method"),
                        "paid_at": _iso(row.get("paid_at")),
                        "status": row.get("status"),
                    }
                    for row in recent_rows
                ],
            }

        if table_status.get("membership_entitlements"):
            active_entitlement_condition = (
                (MembershipEntitlement.status == "active")
                & or_(MembershipEntitlement.end_at == None, MembershipEntitlement.end_at > now)
            )
            source_rows = (
                db.query(MembershipEntitlement.source, func.count(MembershipEntitlement.id))
                .filter(active_entitlement_condition)
                .group_by(MembershipEntitlement.source)
                .order_by(desc(func.count(MembershipEntitlement.id)))
                .all()
            )
            kind_rows = (
                db.query(MembershipEntitlement.kind, func.count(MembershipEntitlement.id))
                .filter(active_entitlement_condition)
                .group_by(MembershipEntitlement.kind)
                .order_by(desc(func.count(MembershipEntitlement.id)))
                .all()
            )
            payload["entitlements"] = {
                "available": True,
                "total_entitlements": count_model(MembershipEntitlement),
                "active_entitlements": count_or_zero(
                    db.query(func.count(MembershipEntitlement.id)).filter(active_entitlement_condition)
                ),
                "by_source": [{"source": source or "unknown", "entitlements": int(count or 0)} for source, count in source_rows],
                "by_kind": [{"kind": kind or "unknown", "entitlements": int(count or 0)} for kind, count in kind_rows],
            }
        return payload

    def load_jobs() -> Dict[str, Any]:
        total_jobs = count_model(Job)
        active_jobs = count_or_zero(db.query(func.count(Job.id)).filter(Job.is_active == True))
        total_views = int(db.query(func.coalesce(func.sum(Job.view_count), 0)).scalar() or 0)
        total_applies = int(db.query(func.coalesce(func.sum(Job.apply_count), 0)).scalar() or 0)
        source_rows = (
            db.query(
                Job.source,
                func.count(Job.id),
                func.coalesce(func.sum(Job.view_count), 0),
                func.coalesce(func.sum(Job.apply_count), 0),
                func.max(Job.created_at),
            )
            .filter(Job.is_active == True)
            .group_by(Job.source)
            .order_by(desc(func.count(Job.id)))
            .limit(24)
            .all()
        )
        company_rows = (
            db.query(
                Job.company,
                func.count(Job.id),
                func.coalesce(func.sum(Job.view_count), 0),
                func.coalesce(func.sum(Job.apply_count), 0),
                func.avg(func.coalesce(Job.salary_max, Job.salary_min)),
                func.max(Job.created_at),
            )
            .filter(Job.is_active == True)
            .group_by(Job.company)
            .order_by(desc(func.count(Job.id)))
            .limit(20)
            .all()
        )
        link_rows = (
            db.query(Job.link_check_status, func.count(Job.id))
            .filter(Job.link_check_status.isnot(None))
            .group_by(Job.link_check_status)
            .order_by(desc(func.count(Job.id)))
            .all()
        )
        profile_status_rows = []
        if table_status.get("company_profiles"):
            profile_status_rows = (
                db.query(CompanyProfile.status, func.count(CompanyProfile.id))
                .group_by(CompanyProfile.status)
                .order_by(desc(func.count(CompanyProfile.id)))
                .all()
            )
        return {
            "available": True,
            "total_jobs": total_jobs,
            "active_jobs": active_jobs,
            "inactive_jobs": max(0, total_jobs - active_jobs),
            "created_24h": count_or_zero(db.query(func.count(Job.id)).filter(Job.created_at >= cutoff_24h)),
            "created_7d": count_or_zero(db.query(func.count(Job.id)).filter(Job.created_at >= cutoff_7d)),
            "created_30d": count_or_zero(db.query(func.count(Job.id)).filter(Job.created_at >= cutoff_30d)),
            "remote_active_jobs": count_or_zero(
                db.query(func.count(Job.id)).filter(Job.is_active == True).filter(Job.is_remote == True)
            ),
            "unique_companies": count_or_zero(
                db.query(func.count(func.distinct(Job.company))).filter(Job.company.isnot(None))
            ),
            "total_views": total_views,
            "total_apply_clicks": total_applies,
            "view_to_apply_rate": _ratio(total_applies, total_views),
            "missing_salary_jobs": count_or_zero(
                db.query(func.count(Job.id))
                .filter(Job.is_active == True)
                .filter(Job.salary_min == None)
                .filter(Job.salary_max == None)
                .filter(or_(Job.salary_raw == None, Job.salary_raw == ""))
            ),
            "short_jd_jobs": count_or_zero(
                db.query(func.count(Job.id))
                .filter(Job.is_active == True)
                .filter(or_(Job.description == None, func.length(Job.description) < JD_MIN_LENGTH))
            ),
            "invalid_link_jobs": count_or_zero(
                db.query(func.count(Job.id)).filter(Job.link_check_status == "invalid")
            ),
            "by_source": [
                {
                    "source": source or "unknown",
                    "active_jobs": int(count or 0),
                    "views": int(views or 0),
                    "apply_clicks": int(applies or 0),
                    "latest_created_at": _iso(latest_created_at),
                }
                for source, count, views, applies, latest_created_at in source_rows
            ],
            "top_companies": [
                {
                    "company": company or "unknown",
                    "active_jobs": int(count or 0),
                    "views": int(views or 0),
                    "apply_clicks": int(applies or 0),
                    "avg_salary": int(avg_salary or 0) if avg_salary is not None else None,
                    "latest_created_at": _iso(latest_created_at),
                }
                for company, count, views, applies, avg_salary, latest_created_at in company_rows
            ],
            "link_status": [
                {"status": status or "unknown", "jobs": int(count or 0)}
                for status, count in link_rows
            ],
            "company_profiles": {
                "available": bool(table_status.get("company_profiles")),
                "total": count_model(CompanyProfile) if table_status.get("company_profiles") else 0,
                "status": [
                    {"status": status or "unknown", "profiles": int(count or 0)}
                    for status, count in profile_status_rows
                ],
            },
        }

    def load_web_activity() -> Dict[str, Any]:
        saved_jobs_total = count_model(SavedJob) if table_status.get("saved_jobs") else 0
        saved_jobs_7d = (
            count_or_zero(db.query(func.count(SavedJob.id)).filter(SavedJob.created_at >= cutoff_7d))
            if table_status.get("saved_jobs")
            else 0
        )
        payload: Dict[str, Any] = {
            "available": bool(table_status.get("search_query_logs")),
            "searches_total": 0,
            "searches_24h": 0,
            "searches_7d": 0,
            "searches_30d": 0,
            "zero_result_7d": 0,
            "avg_latency_ms_7d": None,
            "saved_jobs_total": saved_jobs_total,
            "saved_jobs_7d": saved_jobs_7d,
            "top_searches": [],
            "zero_result_queries": [],
        }
        if not table_status.get("search_query_logs"):
            return payload
        top_search_rows = (
            db.query(
                SearchQueryLog.query,
                func.count(SearchQueryLog.id),
                func.avg(SearchQueryLog.result_count),
                func.max(SearchQueryLog.created_at),
            )
            .filter(SearchQueryLog.created_at >= cutoff_30d)
            .filter(SearchQueryLog.query != "")
            .group_by(SearchQueryLog.query)
            .order_by(desc(func.count(SearchQueryLog.id)))
            .limit(20)
            .all()
        )
        zero_rows = (
            db.query(SearchQueryLog.query, func.count(SearchQueryLog.id), func.max(SearchQueryLog.created_at))
            .filter(SearchQueryLog.created_at >= cutoff_30d)
            .filter(SearchQueryLog.zero_result == True)
            .filter(SearchQueryLog.query != "")
            .group_by(SearchQueryLog.query)
            .order_by(desc(func.count(SearchQueryLog.id)))
            .limit(12)
            .all()
        )
        payload.update(
            {
                "available": True,
                "searches_total": count_model(SearchQueryLog),
                "searches_24h": count_or_zero(
                    db.query(func.count(SearchQueryLog.id)).filter(SearchQueryLog.created_at >= cutoff_24h)
                ),
                "searches_7d": count_or_zero(
                    db.query(func.count(SearchQueryLog.id)).filter(SearchQueryLog.created_at >= cutoff_7d)
                ),
                "searches_30d": count_or_zero(
                    db.query(func.count(SearchQueryLog.id)).filter(SearchQueryLog.created_at >= cutoff_30d)
                ),
                "zero_result_7d": count_or_zero(
                    db.query(func.count(SearchQueryLog.id))
                    .filter(SearchQueryLog.created_at >= cutoff_7d)
                    .filter(SearchQueryLog.zero_result == True)
                ),
                "avg_latency_ms_7d": _float_value(
                    db.query(func.avg(SearchQueryLog.latency_ms))
                    .filter(SearchQueryLog.created_at >= cutoff_7d)
                    .scalar()
                ),
                "top_searches": [
                    {
                        "query": query,
                        "searches": int(count or 0),
                        "avg_results": round(float(avg_results or 0), 1),
                        "latest_at": _iso(latest_at),
                    }
                    for query, count, avg_results, latest_at in top_search_rows
                ],
                "zero_result_queries": [
                    {"query": query, "searches": int(count or 0), "latest_at": _iso(latest_at)}
                    for query, count, latest_at in zero_rows
                ],
            }
        )
        payload["web_activity_7d"] = int(payload["searches_7d"] or 0) + saved_jobs_7d
        return payload

    def load_ai_usage() -> Dict[str, Any]:
        month_start = datetime(now.year, now.month, 1)

        def log_window_summary(cutoff: datetime) -> Dict[str, Any]:
            totals = (
                db.query(
                    func.count(AILog.id),
                    func.coalesce(func.sum(AILog.prompt_tokens), 0),
                    func.coalesce(func.sum(AILog.completion_tokens), 0),
                    func.coalesce(func.sum(AILog.total_tokens), 0),
                )
                .filter(AILog.created_at >= cutoff)
                .one()
            )
            successful_model_rows = (
                db.query(
                    AILog.model_name,
                    func.count(AILog.id),
                    func.coalesce(func.sum(AILog.prompt_tokens), 0),
                    func.coalesce(func.sum(AILog.completion_tokens), 0),
                    func.coalesce(func.sum(AILog.total_tokens), 0),
                )
                .filter(AILog.created_at >= cutoff)
                .filter(AILog.status == "success")
                .group_by(AILog.model_name)
                .all()
            )
            estimated_cost = sum(
                _dashboard_estimate_ai_cost(model_name, int(input_tokens or 0), int(output_tokens or 0))
                for model_name, _count, input_tokens, output_tokens, _total_tokens in successful_model_rows
            )
            calls, input_tokens, output_tokens, total_tokens = totals
            return {
                "calls": int(calls or 0),
                "input_tokens": int(input_tokens or 0),
                "output_tokens": int(output_tokens or 0),
                "tokens": int(total_tokens or 0),
                "estimated_cost": round(float(estimated_cost), 6),
            }

        payload: Dict[str, Any] = {
            "available": bool(table_status.get("ai_logs") or table_status.get("ai_usage_monthly")),
            "calls_24h": 0,
            "calls_7d": 0,
            "calls_30d": 0,
            "active_ai_users_30d": 0,
            "input_tokens_24h": 0,
            "output_tokens_24h": 0,
            "tokens_24h": 0,
            "estimated_cost_24h": 0.0,
            "input_tokens_7d": 0,
            "output_tokens_7d": 0,
            "tokens_7d": 0,
            "estimated_cost_7d": 0.0,
            "input_tokens_30d": 0,
            "output_tokens_30d": 0,
            "tokens_30d": 0,
            "estimated_cost_30d": 0.0,
            "current_month": {
                "year_month": current_month,
                "calls": 0,
                "input_tokens": 0,
                "output_tokens": 0,
                "tokens": 0,
                "cost": 0.0,
                "estimated_cost": 0.0,
            },
            "by_task": [],
            "by_model": [],
            "recent_errors": [],
        }
        if table_status.get("ai_logs"):
            task_rows = (
                db.query(
                    AILog.task_type,
                    func.count(AILog.id),
                    func.coalesce(func.sum(AILog.prompt_tokens), 0),
                    func.coalesce(func.sum(AILog.completion_tokens), 0),
                    func.coalesce(func.sum(AILog.total_tokens), 0),
                )
                .filter(AILog.created_at >= cutoff_30d)
                .group_by(AILog.task_type)
                .order_by(desc(func.count(AILog.id)))
                .limit(12)
                .all()
            )
            model_rows = (
                db.query(
                    AILog.model_name,
                    func.count(AILog.id),
                    func.coalesce(func.sum(AILog.prompt_tokens), 0),
                    func.coalesce(func.sum(AILog.completion_tokens), 0),
                    func.coalesce(func.sum(AILog.total_tokens), 0),
                )
                .filter(AILog.created_at >= cutoff_30d)
                .filter(AILog.status == "success")
                .group_by(AILog.model_name)
                .order_by(desc(func.coalesce(func.sum(AILog.total_tokens), 0)))
                .limit(12)
                .all()
            )
            error_rows = (
                db.query(AILog)
                .filter(AILog.status != "success")
                .order_by(desc(AILog.created_at))
                .limit(10)
                .all()
            )
            summary_24h = log_window_summary(cutoff_24h)
            summary_7d = log_window_summary(cutoff_7d)
            summary_30d = log_window_summary(cutoff_30d)
            summary_month = log_window_summary(month_start)
            payload.update(
                {
                    "calls_24h": summary_24h["calls"],
                    "calls_7d": summary_7d["calls"],
                    "calls_30d": summary_30d["calls"],
                    "active_ai_users_30d": count_or_zero(
                        db.query(func.count(func.distinct(AILog.user_id))).filter(AILog.created_at >= cutoff_30d)
                    ),
                    "input_tokens_24h": summary_24h["input_tokens"],
                    "output_tokens_24h": summary_24h["output_tokens"],
                    "tokens_24h": summary_24h["tokens"],
                    "estimated_cost_24h": summary_24h["estimated_cost"],
                    "input_tokens_7d": summary_7d["input_tokens"],
                    "output_tokens_7d": summary_7d["output_tokens"],
                    "tokens_7d": summary_7d["tokens"],
                    "estimated_cost_7d": summary_7d["estimated_cost"],
                    "input_tokens_30d": summary_30d["input_tokens"],
                    "output_tokens_30d": summary_30d["output_tokens"],
                    "tokens_30d": summary_30d["tokens"],
                    "estimated_cost_30d": summary_30d["estimated_cost"],
                    "current_month": {
                        **payload["current_month"],
                        "calls": summary_month["calls"],
                        "input_tokens": summary_month["input_tokens"],
                        "output_tokens": summary_month["output_tokens"],
                        "tokens": summary_month["tokens"],
                        "estimated_cost": summary_month["estimated_cost"],
                    },
                    "by_task": [
                        {
                            "task_type": task_type or "unknown",
                            "calls": int(count or 0),
                            "input_tokens": int(input_tokens or 0),
                            "output_tokens": int(output_tokens or 0),
                            "tokens": int(tokens or 0),
                        }
                        for task_type, count, input_tokens, output_tokens, tokens in task_rows
                    ],
                    "by_model": [
                        {
                            "model_name": model_name or "unknown",
                            "calls": int(count or 0),
                            "input_tokens": int(input_tokens or 0),
                            "output_tokens": int(output_tokens or 0),
                            "tokens": int(tokens or 0),
                            "estimated_cost": round(
                                _dashboard_estimate_ai_cost(model_name, int(input_tokens or 0), int(output_tokens or 0)),
                                6,
                            ),
                        }
                        for model_name, count, input_tokens, output_tokens, tokens in model_rows
                    ],
                    "recent_errors": [
                        {
                            "id": int(row.id),
                            "user_id": int(row.user_id),
                            "task_type": row.task_type,
                            "model_name": row.model_name,
                            "status": row.status,
                            "error_code": row.error_code,
                            "created_at": _iso(row.created_at),
                        }
                        for row in error_rows
                    ],
                }
            )
        if table_status.get("ai_usage_monthly"):
            monthly_row = (
                db.query(
                    func.coalesce(func.sum(AIUsageMonthly.total_calls), 0),
                    func.coalesce(func.sum(AIUsageMonthly.tokens_input), 0),
                    func.coalesce(func.sum(AIUsageMonthly.tokens_output), 0),
                    func.coalesce(func.sum(AIUsageMonthly.total_cost), 0),
                )
                .filter(AIUsageMonthly.year_month == current_month)
                .one()
            )
            calls, tokens_input, tokens_output, cost = monthly_row
            payload["current_month"] = {
                "year_month": current_month,
                "calls": int(calls or 0),
                "input_tokens": int(tokens_input or 0),
                "output_tokens": int(tokens_output or 0),
                "tokens": int(tokens_input or 0) + int(tokens_output or 0),
                "cost": _float_value(cost),
                "estimated_cost": _float_value(cost),
            }
        return payload

    def load_user_workspace() -> Dict[str, Any]:
        payload: Dict[str, Any] = {
            "available": bool(
                table_status.get("user_jobs")
                or table_status.get("user_interviews")
                or table_status.get("user_resumes")
                or table_status.get("user_chat_sessions")
            ),
            "tracked_jobs": 0,
            "active_tracked_jobs": 0,
            "interviews": 0,
            "upcoming_interviews": 0,
            "resumes": 0,
            "chat_sessions": 0,
            "job_status": [],
        }
        if table_status.get("user_jobs"):
            status_rows = (
                db.query(UserJob.status, func.count(UserJob.id))
                .filter(UserJob.is_deleted == False)
                .group_by(UserJob.status)
                .order_by(desc(func.count(UserJob.id)))
                .all()
            )
            payload.update(
                {
                    "tracked_jobs": count_model(UserJob),
                    "active_tracked_jobs": count_or_zero(
                        db.query(func.count(UserJob.id)).filter(UserJob.is_deleted == False)
                    ),
                    "job_status": [{"status": status or "unknown", "jobs": int(count or 0)} for status, count in status_rows],
                }
            )
        if table_status.get("user_interviews"):
            payload["interviews"] = count_or_zero(
                db.query(func.count(UserInterview.id)).filter(UserInterview.is_deleted == False)
            )
            payload["upcoming_interviews"] = count_or_zero(
                db.query(func.count(UserInterview.id))
                .filter(UserInterview.is_deleted == False)
                .filter(UserInterview.interview_date >= now)
            )
        if table_status.get("user_resumes"):
            payload["resumes"] = count_or_zero(
                db.query(func.count(UserResume.id)).filter(UserResume.is_deleted == False)
            )
        if table_status.get("user_chat_sessions"):
            payload["chat_sessions"] = count_or_zero(
                db.query(func.count(UserChatSession.id)).filter(UserChatSession.is_deleted == False)
            )
        return payload

    users = section("users", {"available": False}, load_users)
    membership = section("membership", {"available": False}, load_membership)
    jobs = section("jobs", {"available": False}, load_jobs)
    web_activity = section("web_activity", {"available": False}, load_web_activity)
    ai_usage = section("ai_usage", {"available": False}, load_ai_usage)
    user_workspace = section("user_workspace", {"available": False}, load_user_workspace)

    return {
        "ok": not errors,
        "generated_at": now.isoformat(),
        "database": {
            "db_url": _db_url_for_display(settings.db_url),
            "ssh_tunnel": TUNNEL_INFO,
            "tables": [
                {"name": name, "available": bool(available)}
                for name, available in table_status.items()
            ],
        },
        "partial_errors": errors,
        "users": users,
        "membership": membership,
        "jobs": jobs,
        "web_activity": web_activity,
        "ai_usage": ai_usage,
        "user_workspace": user_workspace,
    }


def _mask_email(email: Optional[str]) -> str:
    if not email:
        return ""
    local, _, domain = email.partition("@")
    if not domain:
        return f"{local[:2]}***"
    visible = local[:2] if len(local) > 2 else local[:1]
    return f"{visible}***@{domain}"


def _dashboard_find_membership_user(db, identifier: str, provider: Optional[str] = None) -> Optional[User]:
    normalized = (identifier or "").strip()
    if not normalized:
        return None
    if provider:
        user = db.query(User).filter(User.provider == provider, User.provider_user_id == normalized).first()
        if user:
            return user
    for column in (User.phone, User.email, User.provider_user_id):
        user = db.query(User).filter(column == normalized).first()
        if user:
            return user
    return None


def _dashboard_plan_label(product_id: Optional[str], fallback: Optional[str] = None) -> str:
    product_key = (product_id or "").strip()
    if product_key in PRODUCTS:
        return PRODUCTS[product_key]["name"]
    labels = {
        "weekly": "周会员",
        "half_month": "半月会员",
        "monthly": "月度会员",
        "quarterly": "季度会员",
        "yearly": "年度会员",
        "lifetime": "终身会员",
    }
    return labels.get(product_key, fallback or product_key or "Pro 会员")


def _dashboard_source_label(source: Optional[str], platform: Optional[str] = None) -> str:
    key = (source or platform or "").strip()
    labels = {
        "apple": "iOS App Store",
        "huawei": "华为 IAP",
        "admin_zero": "后台开通",
        "scraper_dashboard": "后台开通",
        "wechat": "微信支付",
        "alipay": "支付宝",
        "redeem": "兑换码",
        "manual": "手工标记",
        "legacy": "手工标记",
    }
    return labels.get(key, key or "手工标记")


DASHBOARD_REDEEM_REWARD_TYPES = {
    "weekly": {"label": "周兑换码", "duration_days": 7},
    "half_month": {"label": "半月兑换码", "duration_days": 15},
    "monthly": {"label": "月度兑换码", "duration_days": 30},
    "quarterly": {"label": "季度兑换码", "duration_days": 90},
    "yearly": {"label": "年度兑换码", "duration_days": 365},
}
DASHBOARD_REDEEM_CHANNELS = {
    "xianyu": {"label": "闲鱼", "monetization": "paid", "monetization_label": "营收码"},
    "xiaohongshu": {"label": "小红书", "monetization": "paid", "monetization_label": "营收码"},
    "campaign": {"label": "活动发放", "monetization": "free", "monetization_label": "免费码"},
}
DASHBOARD_REDEEM_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"


def _dashboard_user_display_name(user: User) -> str:
    return (
        (user.nickname or "").strip()
        or (user.provider_user_id or "").strip()
        or _mask_phone(user.phone)
        or _mask_email(user.email)
        or f"用户 {user.id}"
    )


def _dashboard_redeem_reward_label(reward_type: Optional[str]) -> str:
    reward = DASHBOARD_REDEEM_REWARD_TYPES.get((reward_type or "").strip())
    if reward:
        return reward["label"]
    return _dashboard_plan_label(reward_type)


def _dashboard_redeem_channel_meta(channel: Optional[str]) -> Dict[str, str]:
    key = (channel or "").strip()
    return DASHBOARD_REDEEM_CHANNELS.get(
        key,
        {"label": key or "未标记渠道", "monetization": "unknown", "monetization_label": "未标记"},
    )


def _dashboard_parse_json(value: Optional[str]) -> Dict[str, Any]:
    if not value:
        return {}
    try:
        data = json.loads(value)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _dashboard_redeem_code_item(row: RedeemCode) -> Dict[str, Any]:
    meta = _dashboard_parse_json(row.meta_json)
    channel_meta = _dashboard_redeem_channel_meta(row.channel)
    monetization = meta.get("monetization") or channel_meta["monetization"]
    monetization_label = meta.get("monetization_label") or ("免费码" if monetization == "free" else "营收码" if monetization == "paid" else "未标记")
    return {
        "id": int(row.id),
        "code_text": row.code_text,
        "reward_type": row.reward_type,
        "reward_label": _dashboard_redeem_reward_label(row.reward_type),
        "status": row.status,
        "batch_no": row.batch_no,
        "channel": row.channel,
        "channel_label": meta.get("channel_label") or channel_meta["label"],
        "monetization": monetization,
        "monetization_label": monetization_label,
        "redeemed_by_user_id": int(row.redeemed_by_user_id) if row.redeemed_by_user_id else None,
        "redeemed_at": _iso(row.redeemed_at),
        "expires_at": _iso(row.expires_at),
        "remark": row.remark,
        "created_by": row.created_by,
        "created_at": _iso(row.created_at),
    }


def _dashboard_generate_redeem_batch_no(now: Optional[datetime] = None) -> str:
    current_time = now or datetime.utcnow()
    return f"RC-DASH-{current_time.strftime('%Y%m%d%H%M%S')}-{secrets.token_hex(2).upper()}"


def _dashboard_generate_redeem_code_text(db, used_codes: set[str]) -> str:
    for _ in range(1000):
        suffix = "".join(secrets.choice(DASHBOARD_REDEEM_CODE_ALPHABET) for _ in range(10))
        code_text = f"JP{suffix}"
        if code_text in used_codes:
            continue
        exists = db.query(RedeemCode.id).filter(RedeemCode.code_text == code_text).first()
        if not exists:
            used_codes.add(code_text)
            return code_text
    raise HTTPException(status_code=500, detail="兑换码生成失败，请重试")


def _dashboard_sync_expired_redeem_codes(db) -> int:
    now = datetime.utcnow()
    updated = (
        db.query(RedeemCode)
        .filter(RedeemCode.status == "unused", RedeemCode.expires_at.isnot(None), RedeemCode.expires_at <= now)
        .update({RedeemCode.status: "expired", RedeemCode.updated_at: now}, synchronize_session=False)
    )
    if updated:
        db.commit()
    return int(updated or 0)


def _dashboard_parse_optional_datetime(raw_value: Any) -> Optional[datetime]:
    if not raw_value:
        return None
    try:
        value = str(raw_value).strip()
        if not value:
            return None
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if parsed.tzinfo:
            parsed = parsed.astimezone().replace(tzinfo=None)
        return parsed
    except Exception:
        raise HTTPException(status_code=400, detail="兑换码有效期格式无效")


def _dashboard_is_lifetime_expire(value: Optional[datetime]) -> bool:
    return bool(value and value.year >= 9000)


def _dashboard_latest_membership_order(db, user_id: int) -> Optional[PaymentOrder]:
    return (
        db.query(PaymentOrder)
        .filter(PaymentOrder.user_id == user_id, PaymentOrder.status.in_(["paid", "success", "completed"]))
        .order_by(desc(PaymentOrder.paid_at), desc(PaymentOrder.created_at), desc(PaymentOrder.id))
        .first()
    )


def _dashboard_latest_membership_entitlement(db, user_id: int) -> Optional[MembershipEntitlement]:
    return (
        db.query(MembershipEntitlement)
        .filter(MembershipEntitlement.user_id == user_id)
        .order_by(desc(MembershipEntitlement.updated_at), desc(MembershipEntitlement.created_at), desc(MembershipEntitlement.id))
        .first()
    )


def _dashboard_free_subscription_summary() -> Dict[str, Any]:
    return {
        "source": "free",
        "source_label": "-",
        "kind": "free",
        "product_id": None,
        "plan_label": "Free",
        "expire_at": None,
        "expire_text": "-",
        "next_billing_at": None,
        "next_billing_text": "-",
        "latest_order_no": None,
        "latest_order_payment_method": None,
        "latest_order_platform": None,
        "latest_order_paid_at": None,
    }


def _dashboard_parse_meta_datetime(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        if parsed.tzinfo:
            parsed = parsed.astimezone().replace(tzinfo=None)
        return parsed
    except Exception:
        return None


def _dashboard_entitlement_event_payload(item: MembershipEntitlement) -> list[Dict[str, Any]]:
    meta = _dashboard_parse_json(item.meta_json)
    source_ref_id = item.source_ref_id
    base = {
        "source": item.source,
        "kind": item.kind,
        "product_id": item.product_id,
        "source_ref_type": item.source_ref_type,
        "source_ref_id": source_ref_id,
    }
    events: list[Dict[str, Any]] = []
    started_at = item.start_at or item.created_at
    if started_at:
        events.append(
            {
                **base,
                "status": "started",
                "status_label": "开始",
                "start_at": _iso(started_at),
                "end_at": None,
                "event_at": _iso(started_at),
            }
        )

    ended_at: Optional[datetime] = None
    ended_label = ""
    if item.status == "revoked":
        ended_at = _dashboard_parse_meta_datetime(meta.get("revoked_at")) or item.updated_at
        ended_label = "移出"
    elif item.status == "expired":
        ended_at = item.end_at or item.updated_at
        ended_label = "到期"

    if ended_at:
        events.append(
            {
                **base,
                "status": item.status,
                "status_label": ended_label,
                "start_at": None,
                "end_at": _iso(ended_at),
                "event_at": _iso(ended_at),
            }
        )
    return events


def _dashboard_subscription_summary(db, user: User) -> Dict[str, Any]:
    latest_order = _dashboard_latest_membership_order(db, int(user.id))
    latest_entitlement = _dashboard_latest_membership_entitlement(db, int(user.id))
    if not user.is_pro:
        return _dashboard_free_subscription_summary()
    product_id = user.pro_type or latest_entitlement.product_id if latest_entitlement else user.pro_type
    if not product_id and latest_order:
        product_id = latest_order.product_id
    source = latest_entitlement.source if latest_entitlement else None
    if not source and latest_order:
        source = latest_order.payment_method or latest_order.platform
    kind = latest_entitlement.kind if latest_entitlement else ("lifetime" if product_id == "lifetime" else "subscription")
    expire_at = user.pro_expire_at or (latest_entitlement.end_at if latest_entitlement else None) or (latest_order.subscription_end if latest_order else None)
    next_billing_at = latest_order.subscription_end if latest_order and latest_order.payment_method in {"apple", "huawei"} else None
    if not next_billing_at and source in {"apple", "huawei"}:
        next_billing_at = expire_at
    if kind == "lifetime" or product_id == "lifetime" or _dashboard_is_lifetime_expire(expire_at):
        expire_text = "长期有效"
        next_billing_text = "无自动扣款"
    elif expire_at:
        expire_text = _iso(expire_at)
        next_billing_text = _iso(next_billing_at) if next_billing_at else "-"
    else:
        expire_text = "未设置到期"
        next_billing_text = "-"
    return {
        "source": source or "legacy",
        "source_label": _dashboard_source_label(source, latest_order.platform if latest_order else None),
        "kind": kind,
        "product_id": product_id,
        "plan_label": _dashboard_plan_label(product_id, latest_order.product_name if latest_order else None),
        "expire_at": _iso(expire_at),
        "expire_text": expire_text,
        "next_billing_at": _iso(next_billing_at),
        "next_billing_text": next_billing_text,
        "latest_order_no": latest_order.order_no if latest_order else None,
        "latest_order_payment_method": latest_order.payment_method if latest_order else None,
        "latest_order_platform": latest_order.platform if latest_order else None,
        "latest_order_paid_at": _iso(latest_order.paid_at) if latest_order else None,
    }


def _dashboard_user_membership_payload(db, user: User, include_orders: bool = True) -> Dict[str, Any]:
    orders = []
    entitlements = []
    subscription_summary = _dashboard_subscription_summary(db, user)
    if include_orders:
        order_rows = (
            db.query(PaymentOrder)
            .filter(PaymentOrder.user_id == user.id)
            .order_by(desc(PaymentOrder.created_at))
            .limit(12)
            .all()
        )
        orders = [
            {
                "order_no": order.order_no,
                "product_id": order.product_id,
                "product_name": order.product_name,
                "amount": str(order.amount),
                "currency": order.currency,
                "payment_method": order.payment_method,
                "status": order.status,
                "platform": order.platform,
                "paid_at": _iso(order.paid_at),
                "subscription_start": _iso(order.subscription_start),
                "subscription_end": _iso(order.subscription_end),
            }
            for order in order_rows
        ]
        entitlement_rows = (
            db.query(MembershipEntitlement)
            .filter(MembershipEntitlement.user_id == user.id)
            .order_by(desc(MembershipEntitlement.created_at))
            .limit(12)
            .all()
        )
        entitlement_events = []
        for item in entitlement_rows:
            entitlement_events.extend(_dashboard_entitlement_event_payload(item))
        entitlements = sorted(
            entitlement_events,
            key=lambda item: item.get("event_at") or "",
            reverse=True,
        )[:24]
    return {
        "id": int(user.id),
        "provider": user.provider,
        "provider_user_id": user.provider_user_id,
        "display_name": _dashboard_user_display_name(user),
        "phone": user.phone,
        "phone_masked": _mask_phone(user.phone),
        "email": user.email,
        "email_masked": _mask_email(user.email),
        "nickname": user.nickname,
        "is_pro": bool(user.is_pro),
        "pro_type": user.pro_type,
        "pro_expire_at": _iso(user.pro_expire_at),
        "created_at": _iso(user.created_at),
        "last_seen_at": _iso(user.last_seen_at),
        "subscription_summary": subscription_summary,
        "orders": orders,
        "entitlements": entitlements,
    }


def _dashboard_expire_stale_memberships(db) -> int:
    now = datetime.utcnow()
    updated = (
        db.query(User)
        .filter(User.is_pro == True, User.pro_expire_at.isnot(None), User.pro_expire_at <= now)
        .update({User.is_pro: False, User.updated_at: now}, synchronize_session=False)
    )
    if updated:
        db.commit()
    return int(updated or 0)


def _dashboard_create_admin_membership_order(
    db,
    user: User,
    product_id: str,
    operator: Optional[User],
    remark: str = "",
) -> PaymentOrder:
    product = PRODUCTS[product_id]
    now = datetime.utcnow()
    order_no = f"ADMIN_{now.strftime('%Y%m%d%H%M%S')}_{uuid.uuid4().hex[:10].upper()}"
    transaction_id = f"ADMIN_ZERO_{uuid.uuid4().hex[:16].upper()}"
    subscription_end = None if product_id == "lifetime" else now + timedelta(days=product["duration_days"])
    raw_data = {
        "operator_user_id": int(operator.id) if operator else None,
        "operator_phone": operator.phone if operator else None,
        "remark": remark or None,
        "source": "scraper_dashboard",
    }
    order = PaymentOrder(
        order_no=order_no,
        user_id=user.id,
        product_id=product_id,
        product_name=product["name"],
        amount=Decimal("0.00"),
        currency="CNY",
        payment_method="admin_zero",
        status="paid",
        transaction_id=transaction_id,
        subscription_start=now,
        subscription_end=subscription_end,
        environment="backend",
        platform="scraper_dashboard",
        raw_data=_safe_json_dumps(raw_data),
        paid_at=now,
        expire_at=now,
    )
    db.add(order)
    update_user_pro_status(
        user,
        product_id,
        subscription_end=subscription_end,
        db=db,
        source="admin_zero",
        source_ref_type="order_no",
        source_ref_id=order_no,
        start_at=now,
        external_transaction_id=transaction_id,
        meta={**raw_data, "order_no": order_no},
    )
    return order


@app.get("/api/admin/scraper/dashboard/subscriptions/members", include_in_schema=False)
def dashboard_subscription_members(request: Request, limit: Optional[int] = None):
    db = _dashboard_open_subscription_db("list_members")
    try:
        _dashboard_expire_stale_memberships(db)
        query = (
            db.query(User)
            .filter(User.is_pro == True)
            .order_by(User.id.asc())
        )
        if limit:
            query = query.limit(max(1, min(int(limit), 5000)))
        rows = query.all()
        return JSONResponse(
            {
                "ok": True,
                "total": len(rows),
                "items": [
                    _dashboard_user_membership_payload(db, user, include_orders=False)
                    for user in rows
                ],
            }
        )
    finally:
        db.close()


@app.get("/api/admin/scraper/dashboard/subscriptions/search", include_in_schema=False)
def dashboard_subscription_search(request: Request, q: str = "", provider: Optional[str] = None):
    keyword = (q or "").strip()
    if not keyword:
        return JSONResponse({"ok": True, "items": []})
    db = _dashboard_open_subscription_db("search_users")
    try:
        _dashboard_expire_stale_memberships(db)
        like = f"%{keyword}%"
        rows = (
            db.query(User)
            .filter(
                or_(
                    User.phone.ilike(like),
                    User.email.ilike(like),
                    User.provider_user_id.ilike(like),
                    User.nickname.ilike(like),
                )
            )
            .order_by(desc(User.updated_at))
            .limit(20)
            .all()
        )
        if provider:
            rows = [user for user in rows if user.provider == provider]
        return JSONResponse({"ok": True, "items": [_dashboard_user_membership_payload(db, user, include_orders=False) for user in rows]})
    finally:
        db.close()


@app.get("/api/admin/scraper/dashboard/subscriptions/user/{user_id}", include_in_schema=False)
def dashboard_subscription_user(request: Request, user_id: int):
    db = _dashboard_open_subscription_db("load_user")
    try:
        _dashboard_expire_stale_memberships(db)
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(status_code=404, detail="用户不存在")
        return JSONResponse({"ok": True, "user": _dashboard_user_membership_payload(db, user, include_orders=True)})
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/subscriptions/grant", include_in_schema=False)
async def dashboard_subscription_grant(request: Request):
    payload = await request.json()
    identifier = (payload.get("identifier") or "").strip()
    provider = (payload.get("provider") or "").strip() or None
    product_id = (payload.get("product_id") or "yearly").strip().lower()
    remark = (payload.get("remark") or "").strip()
    if product_id not in PRODUCTS:
        raise HTTPException(status_code=400, detail="无效会员产品")
    db = _dashboard_open_subscription_db("grant_membership")
    try:
        operator = _optional_dashboard_user(request, db)
        user = _dashboard_find_membership_user(db, identifier, provider=provider)
        if not user:
            raise HTTPException(status_code=404, detail="未找到用户，请确认手机号或账号已注册")
        order = _dashboard_create_admin_membership_order(db, user, product_id, operator, remark)
        db.commit()
        db.refresh(user)
        logger.info(
            "[dashboard] admin_zero membership granted | user_id={} | product={} | order_no={} | operator={}",
            user.id,
            product_id,
            order.order_no,
            operator.id if operator else "",
        )
        return JSONResponse(
            {
                "ok": True,
                "message": "后台 0 元支付已完成，会员已开通",
                "order_no": order.order_no,
                "payment_method": order.payment_method,
                "user": _dashboard_user_membership_payload(db, user, include_orders=True),
            }
        )
    except HTTPException:
        db.rollback()
        raise
    except SQLAlchemyError as exc:
        db.rollback()
        logger.exception(
            "[dashboard] grant membership failed | identifier={} | provider={} | product={} | error={}",
            identifier,
            provider or "",
            product_id,
            exc,
        )
        raise HTTPException(
            status_code=500,
            detail=_dashboard_database_failure_detail("grant_membership", exc),
        )
    except Exception as exc:
        db.rollback()
        logger.exception(
            "[dashboard] grant membership failed | identifier={} | provider={} | product={} | error={}",
            identifier,
            provider or "",
            product_id,
            exc,
        )
        raise HTTPException(
            status_code=500,
            detail={
                "message": "0 元开通会员失败",
                "operation": "grant_membership",
                "reason": "服务端处理异常",
                "suggestion": "订单和权益写入已回滚，请查看 dashboard 日志里的完整异常。",
                "log_hint": "JobPal-backend/logs/jobpal-scraper-dashboard.log",
                "technical_detail": _dashboard_safe_error_text(exc),
            },
        )
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/subscriptions/remove", include_in_schema=False)
async def dashboard_subscription_remove(request: Request):
    payload = await request.json()
    try:
        user_id = int(payload.get("user_id") or 0)
    except Exception:
        raise HTTPException(status_code=400, detail="用户 ID 无效")
    remark = (payload.get("remark") or "").strip()
    if not user_id:
        raise HTTPException(status_code=400, detail="请先选择用户")

    db = _dashboard_open_subscription_db("remove_membership")
    try:
        operator = _optional_dashboard_user(request, db)
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(status_code=404, detail="用户不存在")
        now = datetime.utcnow()
        active_rows = (
            db.query(MembershipEntitlement)
            .filter(MembershipEntitlement.user_id == user.id)
            .filter(MembershipEntitlement.status == "active")
            .all()
        )
        for entitlement in active_rows:
            meta = _dashboard_parse_json(entitlement.meta_json)
            meta.update(
                {
                    "revoked_by": "scraper_dashboard",
                    "revoked_at": now.isoformat(),
                    "operator_user_id": int(operator.id) if operator else None,
                    "remark": remark or None,
                }
            )
            entitlement.status = "revoked"
            entitlement.updated_at = now
            entitlement.meta_json = _safe_json_dumps(meta)

        user.is_pro = False
        user.pro_type = None
        user.pro_expire_at = None
        user.updated_at = now
        recompute_user_membership(db, user, now)
        db.commit()
        db.refresh(user)
        logger.info(
            "[dashboard] membership removed | user_id={} | revoked_entitlements={} | operator={}",
            user.id,
            len(active_rows),
            operator.id if operator else "",
        )
        return JSONResponse(
            {
                "ok": True,
                "message": "已移出会员",
                "revoked_entitlements": len(active_rows),
                "user": _dashboard_user_membership_payload(db, user, include_orders=True),
            }
        )
    except HTTPException:
        db.rollback()
        raise
    except Exception as exc:
        db.rollback()
        logger.exception(
            "[dashboard] remove membership failed | user_id={} | error={}",
            user_id,
            exc,
        )
        raise
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/subscriptions/redeem", include_in_schema=False)
async def dashboard_subscription_redeem(request: Request):
    payload = await request.json()
    try:
        user_id = int(payload.get("user_id") or 0)
    except Exception:
        raise HTTPException(status_code=400, detail="用户 ID 无效")
    code_text = normalize_code_text(payload.get("code") or "")
    if not user_id:
        raise HTTPException(status_code=400, detail="请先选择用户")
    if not code_text:
        raise HTTPException(status_code=400, detail="请输入兑换码")

    db = _dashboard_open_subscription_db("redeem_membership_code")
    try:
        user = db.query(User).filter(User.id == user_id).first()
        if not user:
            raise HTTPException(status_code=404, detail="用户不存在")

        before_type = user.pro_type
        before_expire_at = user.pro_expire_at
        client_ip = request.client.host if request.client else None
        platform = "scraper_dashboard"

        redeem_code = (
            db.query(RedeemCode)
            .filter(RedeemCode.code_text == code_text)
            .with_for_update()
            .first()
        )
        if not redeem_code:
            write_redemption_log(
                db,
                redeem_code_id=None,
                user_id=user.id,
                input_code_text=code_text,
                reward_type=None,
                membership_before_type=before_type,
                membership_before_expire_at=before_expire_at,
                membership_after_type=user.pro_type,
                membership_after_expire_at=user.pro_expire_at,
                device_id=None,
                ip_address=client_ip,
                platform=platform,
                idempotency_key=None,
                result_status="invalid",
                failure_reason="code_not_found",
            )
            db.commit()
            raise HTTPException(status_code=400, detail="兑换码不存在")

        now = datetime.utcnow()
        sync_expired_status_if_needed(redeem_code, now)
        if redeem_code.status == "redeemed":
            failure_reason = "code_already_redeemed"
            detail = "兑换码已使用"
            result_status = "duplicate"
        elif redeem_code.status == "revoked":
            failure_reason = "code_revoked"
            detail = "兑换码已作废"
            result_status = "rejected"
        elif redeem_code.status == "expired":
            failure_reason = "code_expired"
            detail = "兑换码已过期"
            result_status = "expired"
        elif redeem_code.assigned_user_id and redeem_code.assigned_user_id != user.id:
            failure_reason = "assigned_user_mismatch"
            detail = "该兑换码仅限指定账号使用"
            result_status = "rejected"
        else:
            failure_reason = None
            detail = ""
            result_status = ""

        if failure_reason:
            write_redemption_log(
                db,
                redeem_code_id=redeem_code.id,
                user_id=user.id,
                input_code_text=code_text,
                reward_type=redeem_code.reward_type,
                membership_before_type=before_type,
                membership_before_expire_at=before_expire_at,
                membership_after_type=user.pro_type,
                membership_after_expire_at=user.pro_expire_at,
                device_id=None,
                ip_address=client_ip,
                platform=platform,
                idempotency_key=None,
                result_status=result_status,
                failure_reason=failure_reason,
            )
            db.commit()
            raise HTTPException(status_code=400, detail=detail)

        redeem_meta = {
            "redeem_code_id": redeem_code.id,
            "code_text": redeem_code.code_text,
            "platform": platform,
            "channel": redeem_code.channel,
            "source": "scraper_dashboard",
        }
        if redeem_code.reward_type == "lifetime":
            update_user_pro_status(
                user,
                "lifetime",
                db=db,
                source="redeem",
                source_ref_type="redeem_code",
                source_ref_id=str(redeem_code.id),
                start_at=now,
                meta=redeem_meta,
            )
        else:
            if is_lifetime_user(user):
                write_redemption_log(
                    db,
                    redeem_code_id=redeem_code.id,
                    user_id=user.id,
                    input_code_text=code_text,
                    reward_type=redeem_code.reward_type,
                    membership_before_type=before_type,
                    membership_before_expire_at=before_expire_at,
                    membership_after_type=user.pro_type,
                    membership_after_expire_at=user.pro_expire_at,
                    device_id=None,
                    ip_address=client_ip,
                    platform=platform,
                    idempotency_key=None,
                    result_status="rejected",
                    failure_reason="lifetime_user_cannot_redeem_term_code",
                )
                db.commit()
                raise HTTPException(status_code=400, detail="当前账号已是终身会员，无需重复兑换")
            if redeem_code.reward_type in PRODUCTS:
                update_user_pro_status(
                    user,
                    redeem_code.reward_type,
                    db=db,
                    source="redeem",
                    source_ref_type="redeem_code",
                    source_ref_id=str(redeem_code.id),
                    start_at=now,
                    meta=redeem_meta,
                )
            else:
                create_custom_redeem_bonus_entitlement(
                    db,
                    user=user,
                    reward_type=redeem_code.reward_type,
                    redeem_code=redeem_code,
                    granted_at=now,
                    meta=redeem_meta,
                )

        recompute_user_membership(db, user, now)
        redeem_code.status = "redeemed"
        redeem_code.redeemed_by_user_id = user.id
        redeem_code.redeemed_at = now
        redeem_code.updated_at = now
        write_redemption_log(
            db,
            redeem_code_id=redeem_code.id,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=redeem_code.reward_type,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=None,
            ip_address=client_ip,
            platform=platform,
            idempotency_key=None,
            result_status="success",
        )
        db.commit()
        db.refresh(user)
        db.refresh(redeem_code)
        logger.info(
            "[dashboard] redeem code used | user_id={} | code={} | reward_type={}",
            user.id,
            code_text,
            redeem_code.reward_type,
        )
        return JSONResponse(
            {
                "ok": True,
                "message": "兑换成功，会员已开通",
                "reward_type": redeem_code.reward_type,
                "reward_label": _dashboard_redeem_reward_label(redeem_code.reward_type),
                "code": _dashboard_redeem_code_item(redeem_code),
                "user": _dashboard_user_membership_payload(db, user, include_orders=True),
            }
        )
    except HTTPException:
        db.rollback()
        raise
    except Exception as exc:
        db.rollback()
        logger.exception(
            "[dashboard] redeem membership code failed | user_id={} | code={} | error={}",
            user_id,
            code_text,
            exc,
        )
        raise
    finally:
        db.close()


@app.get("/api/admin/scraper/dashboard/subscriptions/redeem-codes", include_in_schema=False)
def dashboard_subscription_redeem_codes(request: Request, limit: Optional[int] = 60):
    db = _dashboard_open_subscription_db("list_redeem_codes")
    try:
        _dashboard_sync_expired_redeem_codes(db)
        rows = (
            db.query(RedeemCode)
            .order_by(desc(RedeemCode.id))
            .limit(max(1, min(int(limit or 60), 500)))
            .all()
        )
        return JSONResponse(
            {
                "ok": True,
                "items": [_dashboard_redeem_code_item(row) for row in rows],
            }
        )
    finally:
        db.close()


@app.post("/api/admin/scraper/dashboard/subscriptions/redeem-codes/generate", include_in_schema=False)
async def dashboard_subscription_generate_redeem_codes(request: Request):
    payload = await request.json()
    reward_type = (payload.get("reward_type") or "monthly").strip().lower()
    channel = (payload.get("channel") or "campaign").strip().lower()
    remark = (payload.get("remark") or "").strip()
    batch_no = (payload.get("batch_no") or "").strip()
    expires_at = _dashboard_parse_optional_datetime(payload.get("expires_at"))
    try:
        quantity = int(payload.get("quantity") or 1)
    except Exception:
        raise HTTPException(status_code=400, detail="生成数量必须是数字")
    if reward_type not in DASHBOARD_REDEEM_REWARD_TYPES:
        raise HTTPException(status_code=400, detail="兑换码周期无效")
    if channel not in DASHBOARD_REDEEM_CHANNELS:
        raise HTTPException(status_code=400, detail="兑换码类型无效")
    if quantity < 1 or quantity > 500:
        raise HTTPException(status_code=400, detail="一次最多生成 500 个兑换码")
    if expires_at and expires_at <= datetime.utcnow():
        raise HTTPException(status_code=400, detail="兑换码有效期不能早于当前时间")

    db = _dashboard_open_subscription_db("generate_redeem_codes")
    try:
        operator = _optional_dashboard_user(request, db)
        now = datetime.utcnow()
        batch_no = batch_no or _dashboard_generate_redeem_batch_no(now)
        channel_meta = DASHBOARD_REDEEM_CHANNELS[channel]
        reward_meta = DASHBOARD_REDEEM_REWARD_TYPES[reward_type]
        creator = (
            _dashboard_user_display_name(operator)
            if operator
            else (payload.get("created_by") or "scraper_dashboard")
        )
        used_codes: set[str] = set()
        created_rows = []
        for _ in range(quantity):
            code_text = _dashboard_generate_redeem_code_text(db, used_codes)
            meta = {
                "source": "scraper_dashboard",
                "channel": channel,
                "channel_label": channel_meta["label"],
                "monetization": channel_meta["monetization"],
                "monetization_label": channel_meta["monetization_label"],
                "is_revenue_code": channel_meta["monetization"] == "paid",
                "is_free_code": channel_meta["monetization"] == "free",
                "reward_label": reward_meta["label"],
                "duration_days": reward_meta["duration_days"],
                "one_time": True,
            }
            row = RedeemCode(
                code_text=code_text,
                reward_type=reward_type,
                status="unused",
                batch_no=batch_no,
                channel=channel,
                expires_at=expires_at,
                remark=remark or None,
                meta_json=_safe_json_dumps(meta),
                created_by=str(creator)[:64],
                created_at=now,
                updated_at=now,
            )
            db.add(row)
            db.flush()
            created_rows.append(row)
        db.commit()
        for row in created_rows:
            db.refresh(row)
        logger.info(
            "[dashboard] redeem codes generated | count={} | reward={} | channel={} | batch={}",
            len(created_rows),
            reward_type,
            channel,
            batch_no,
        )
        return JSONResponse(
            {
                "ok": True,
                "message": f"已生成 {len(created_rows)} 个{reward_meta['label']}",
                "batch_no": batch_no,
                "reward_type": reward_type,
                "reward_label": reward_meta["label"],
                "channel": channel,
                "channel_label": channel_meta["label"],
                "monetization": channel_meta["monetization"],
                "monetization_label": channel_meta["monetization_label"],
                "items": [_dashboard_redeem_code_item(row) for row in created_rows],
            }
        )
    except HTTPException:
        db.rollback()
        raise
    except Exception as exc:
        db.rollback()
        logger.exception(
            "[dashboard] generate redeem codes failed | reward={} | channel={} | quantity={} | error={}",
            reward_type,
            channel,
            quantity,
            exc,
        )
        raise
    finally:
        db.close()


@app.get("/api/admin/scraper/dashboard/production/data", include_in_schema=False)
def dashboard_production_data():
    def _load(db):
        return _load_production_dashboard_data(db)

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/jobs/data", include_in_schema=False)
def dashboard_jobs_data(
    request: Request,
    q: str = "",
    keyword: str = "",
    country: str = "",
    city: str = "",
    source: str = "",
    company: str = "",
    education: str = "",
    experience: str = "",
    job_type: str = "",
    salary_min: Optional[int] = None,
    salary_max: Optional[int] = None,
    is_remote: Optional[bool] = None,
    is_active: Optional[bool] = None,
    days: int = 0,
    sort: str = "newest",
    limit: int = 100,
    offset: int = 0,
):
    query_text = (keyword or q or "").strip()
    limit = max(1, min(int(limit or 100), 200))
    offset = max(0, int(offset or 0))
    days = max(0, int(days or 0))

    def _load(db):
        user = _current_dashboard_user(request, db, required=False)
        query = db.query(Job)
        if is_active is None:
            query = query.filter(Job.is_active == True)
        else:
            query = query.filter(Job.is_active == bool(is_active))
        if query_text:
            like = f"%{query_text}%"
            query = query.filter(
                (Job.title.ilike(like))
                | (Job.company.ilike(like))
                | (cast(Job.city, String).ilike(like))
                | (Job.source.ilike(like))
                | (Job.description.ilike(like))
                | (Job.search_text.ilike(like))
            )
        if country and not city:
            country_terms = COUNTRY_CITY_KEYWORDS.get(country.strip(), [country.strip()])
            country_filters = [cast(Job.city, String).ilike(f"%{term}%") for term in country_terms if term]
            if country_filters:
                query = query.filter(or_(*country_filters))
        if city:
            query = query.filter(cast(Job.city, String).ilike(f"%{city}%"))
        if source:
            query = query.filter(Job.source == source)
        if company:
            query = query.filter(Job.company.ilike(f"%{company}%"))
        if education:
            query = query.filter(Job.education_required.ilike(f"%{education}%"))
        if experience:
            query = query.filter(Job.experience_required.ilike(f"%{experience}%"))
        if job_type:
            query = query.filter(Job.job_type == job_type)
        if salary_min is not None:
            query = query.filter((Job.salary_max == None) | (Job.salary_max >= int(salary_min)))
        if salary_max is not None:
            query = query.filter((Job.salary_min == None) | (Job.salary_min <= int(salary_max)))
        if is_remote is not None:
            query = query.filter(Job.is_remote == bool(is_remote))
        if days:
            query = query.filter(Job.created_at >= _now() - timedelta(days=days))
        total = query.count()
        if sort == "salary_desc":
            query = query.order_by(desc(func.coalesce(Job.salary_max, Job.salary_min, 0)), desc(Job.created_at))
        elif sort == "quality":
            query = query.order_by(desc(Job.search_quality_score), desc(Job.created_at))
        elif sort == "company":
            query = query.order_by(Job.company.asc(), desc(Job.created_at))
        else:
            query = query.order_by(desc(Job.created_at))
        rows = (
            query
            .offset(offset)
            .limit(limit)
            .all()
        )
        saved_ids: set[int] = set()
        if user and rows:
            row_ids = [int(job.id) for job in rows]
            saved_ids = {
                int(row[0])
                for row in (
                    db.query(SavedJob.job_id)
                    .filter(SavedJob.user_id == user.id)
                    .filter(SavedJob.job_id.in_(row_ids))
                    .all()
                )
            }
        return {
            "total": int(total),
            "limit": limit,
            "offset": offset,
            "items": [_job_to_dashboard_item(job, saved_ids) for job in rows],
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/jobs/filters", include_in_schema=False)
def dashboard_jobs_filters():
    def _load(db):
        def values(column, limit=80):
            rows = (
                db.query(column)
                .filter(Job.is_active == True)
                .filter(column.isnot(None))
                .group_by(column)
                .order_by(desc(func.count(Job.id)))
                .limit(limit)
                .all()
            )
            return [row[0] for row in rows if row and row[0]]

        city_rows = db.query(Job.city).filter(Job.is_active == True).limit(3000).all()
        city_counts: Dict[str, int] = {}
        country_counts: Dict[str, int] = {}
        for (city_value,) in city_rows:
            cities = city_value if isinstance(city_value, list) else [city_value]
            for item in cities:
                if item:
                    city_text = str(item)
                    for standard_city in _extract_standard_china_cities(city_text):
                        city_counts[standard_city] = city_counts.get(standard_city, 0) + 1
                    country = _infer_country_from_city_text(city_text)
                    if country:
                        country_counts[country] = country_counts.get(country, 0) + 1
        cities = [city for city, _ in sorted(city_counts.items(), key=lambda item: (-item[1], item[0]))]
        countries = [
            country
            for country, _ in sorted(country_counts.items(), key=lambda item: (item[0] != "中国", -item[1], item[0]))
        ]
        return {
            "cities": cities,
            "countries": countries or ["中国"],
            "sources": values(Job.source, 50),
            "companies": values(Job.company, 120),
            "education": values(Job.education_required, 40),
            "experience": values(Job.experience_required, 60),
            "job_types": values(Job.job_type, 20),
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/jobs/suggest", include_in_schema=False)
def dashboard_jobs_suggest(q: str = "", limit: int = 8):
    query_text = (q or "").strip().lower()
    limit = max(1, min(int(limit or 8), 12))
    if len(query_text) < 1:
        return JSONResponse({"items": []})

    def _load(db):
        rows = (
            db.query(Job.title, Job.company, Job.city, Job.source, Job.tags, Job.skills)
            .filter(Job.is_active == True)
            .order_by(desc(Job.updated_at), desc(Job.created_at))
            .limit(1200)
            .all()
        )
        seen: set[str] = set()
        suggestions = []

        def add(value: Any, kind: str, hint: str = "") -> None:
            if value is None:
                return
            text_value = str(value).strip()
            if not text_value:
                return
            key = text_value.lower()
            if query_text not in key or key in seen:
                return
            seen.add(key)
            suggestions.append({"text": text_value, "kind": kind, "hint": hint})

        for title, company, city, source, tags, skills in rows:
            add(title, "职位")
            add(company, "公司")
            add(source, "来源")
            city_values = city if isinstance(city, list) else [city]
            for city_value in city_values:
                add(city_value, "城市")
            for tag in (tags or [])[:8]:
                add(tag, "标签", str(company or ""))
            for skill in (skills or [])[:8]:
                add(skill, "技能", str(company or ""))
            if len(suggestions) >= limit:
                break
        return {"items": suggestions[:limit]}

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/jobs/{job_id}/detail", include_in_schema=False)
def dashboard_job_detail(job_id: int):
    def _load(db):
        job = db.query(Job).filter(Job.id == int(job_id)).first()
        if not job:
            raise HTTPException(status_code=404, detail="职位不存在")
        return {"ok": True, "job": _job_to_admin_item(job)}

    try:
        return JSONResponse(_with_db_retry(_load))
    except HTTPException as exc:
        return JSONResponse({"ok": False, "error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.put("/api/admin/scraper/dashboard/jobs/{job_id}", include_in_schema=False)
async def dashboard_update_job(job_id: int, request: Request):
    try:
        payload = await request.json()
    except Exception:
        return JSONResponse({"ok": False, "error": "request body must be JSON"}, status_code=400)
    if not isinstance(payload, dict):
        return JSONResponse({"ok": False, "error": "request body must be an object"}, status_code=400)

    def _update(db):
        job = db.query(Job).filter(Job.id == int(job_id)).first()
        if not job:
            raise HTTPException(status_code=404, detail="职位不存在")

        text_fields = [
            "title",
            "company",
            "salary_raw",
            "description",
            "benefits",
            "company_intro",
            "job_requirements",
            "job_responsibilities",
            "company_size",
            "company_industry",
            "experience_required",
            "education_required",
            "job_type",
            "source",
            "source_id",
            "url",
            "publisher_name",
            "contact_email",
            "contact_phone",
            "contact_wechat",
            "company_address",
            "application_url",
            "inactive_reason",
            "link_check_status",
            "link_check_reason",
        ]
        for field in text_fields:
            if field in payload:
                setattr(job, field, _nullable_text(payload.get(field)))

        for field in ("salary_min", "salary_max", "view_count", "apply_count"):
            if field in payload:
                setattr(job, field, _optional_int(payload.get(field)))

        if "city" in payload:
            job.city = _payload_list(payload.get("city"))
        if "city_list" in payload:
            job.city = _payload_list(payload.get("city_list"))
        if "tags" in payload:
            job.tags = _payload_list(payload.get("tags"))
        if "skills" in payload:
            job.skills = _payload_list(payload.get("skills"))
        if "is_remote" in payload:
            job.is_remote = _payload_bool(payload.get("is_remote"))
        if "is_active" in payload:
            job.is_active = _payload_bool(payload.get("is_active"))

        if not _nullable_text(job.title):
            raise HTTPException(status_code=400, detail="职位名称不能为空")
        if not _nullable_text(job.company):
            raise HTTPException(status_code=400, detail="公司名称不能为空")
        if not _nullable_text(job.source):
            raise HTTPException(status_code=400, detail="来源不能为空")
        if not _nullable_text(job.url):
            raise HTTPException(status_code=400, detail="职位链接不能为空")

        _refresh_job_search_fields(job)
        db.commit()
        db.refresh(job)
        return {"ok": True, "job": _job_to_admin_item(job)}

    try:
        return JSONResponse(_with_db_retry(_update))
    except HTTPException as exc:
        return JSONResponse({"ok": False, "error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/companies/data", include_in_schema=False)
def dashboard_companies_data(
    q: str = "",
    category: str = "",
    status: str = "",
    limit: int = 120,
    offset: int = 0,
):
    query_text = str(q or "").strip().lower()
    category = str(category or "").strip()
    status = str(status or "").strip()
    limit = max(1, min(int(limit or 120), 300))
    offset = max(0, int(offset or 0))

    def _load(db):
        active_rows = (
            db.query(Job.company, func.count(Job.id))
            .filter(Job.is_active == True)
            .group_by(Job.company)
            .all()
        )
        active_by_company = {str(company or ""): int(count or 0) for company, count in active_rows if company}
        job_rows = (
            db.query(Job.company, func.count(Job.id), func.max(Job.created_at), func.max(Job.updated_at))
            .filter(Job.company.isnot(None))
            .group_by(Job.company)
            .all()
        )
        job_stats_by_company = {
            str(company): {
                "total_jobs": int(total or 0),
                "active_jobs": active_by_company.get(str(company), 0),
                "latest_created_at": _iso(latest_created_at),
                "latest_updated_at": _iso(latest_updated_at),
            }
            for company, total, latest_created_at, latest_updated_at in job_rows
            if str(company or "").strip()
        }
        profiles = db.query(CompanyProfile).all()
        profiles_by_id = {profile.company_id: profile for profile in profiles if profile.company_id}
        profiles_by_name = {profile.company_name: profile for profile in profiles if profile.company_name}

        entries: list[Dict[str, Any]] = []
        seen_names: set[str] = set()
        seen_ids: set[str] = set()
        for company_id in get_all_company_ids():
            entry = _company_admin_entry(company_id)
            name = str(entry.get("name") or company_id)
            profile = profiles_by_id.get(_company_profile_storage_id(company_id)) or profiles_by_id.get(company_id) or profiles_by_name.get(name)
            stats = job_stats_by_company.get(name, {})
            entries.append(
                {
                    **entry,
                    "profile": _company_profile_admin_dict(profile, entry),
                    "total_jobs": int(stats.get("total_jobs") or 0),
                    "active_jobs": int(stats.get("active_jobs") or 0),
                    "latest_created_at": stats.get("latest_created_at"),
                    "latest_updated_at": stats.get("latest_updated_at"),
                }
            )
            seen_names.add(name)
            seen_ids.add(company_id)
        for candidate_id in COMPANY_CANDIDATE_META:
            if candidate_id in seen_ids:
                continue
            entry = _company_admin_entry(candidate_id)
            name = str(entry.get("name") or candidate_id)
            profile = profiles_by_id.get(_company_profile_storage_id(candidate_id)) or profiles_by_id.get(candidate_id) or profiles_by_name.get(name)
            stats = job_stats_by_company.get(name, {})
            entries.append(
                {
                    **entry,
                    "profile": _company_profile_admin_dict(profile, entry),
                    "total_jobs": int(stats.get("total_jobs") or 0),
                    "active_jobs": int(stats.get("active_jobs") or 0),
                    "latest_created_at": stats.get("latest_created_at"),
                    "latest_updated_at": stats.get("latest_updated_at"),
                }
            )
            seen_names.add(name)
        for company_name, stats in job_stats_by_company.items():
            if company_name in seen_names:
                continue
            company_id = _company_job_key(company_name)
            entry = _company_admin_entry(company_id)
            profile = profiles_by_id.get(_company_profile_storage_id(company_id)) or profiles_by_id.get(company_id) or profiles_by_name.get(company_name)
            entries.append(
                {
                    **entry,
                    "profile": _company_profile_admin_dict(profile, entry),
                    "total_jobs": int(stats.get("total_jobs") or 0),
                    "active_jobs": int(stats.get("active_jobs") or 0),
                    "latest_created_at": stats.get("latest_created_at"),
                    "latest_updated_at": stats.get("latest_updated_at"),
                }
            )

        for entry in entries:
            profile = entry.get("profile") or {}
            entry["profile_status"] = profile.get("status") or "pending"
            entry["display_category"] = profile.get("category") or entry.get("category") or entry.get("group") or "未分类"

        filtered = entries
        if query_text:
            filtered = [
                entry
                for entry in filtered
                if query_text
                in " ".join(
                    str(value or "").lower()
                    for value in (
                        entry.get("id"),
                        entry.get("name"),
                        entry.get("name_en"),
                        entry.get("display_category"),
                        entry.get("profile", {}).get("title"),
                        entry.get("profile", {}).get("description"),
                    )
                )
            ]
        if category:
            filtered = [entry for entry in filtered if str(entry.get("display_category") or "") == category]
        if status:
            filtered = [entry for entry in filtered if str(entry.get("profile_status") or "") == status]
        filtered.sort(key=lambda item: (-int(item.get("active_jobs") or 0), str(item.get("name") or item.get("id") or "")))
        categories = sorted({str(entry.get("display_category") or "未分类") for entry in entries})
        statuses = sorted({str(entry.get("profile_status") or "pending") for entry in entries})
        return {
            "ok": True,
            "total": len(filtered),
            "limit": limit,
            "offset": offset,
            "items": filtered[offset : offset + limit],
            "categories": categories,
            "statuses": statuses,
            "stats": {
                "all_companies": len(entries),
                "with_active_jobs": sum(1 for entry in entries if int(entry.get("active_jobs") or 0) > 0),
                "with_profiles": sum(1 for entry in entries if entry.get("profile", {}).get("from_database")),
            },
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.get("/api/admin/scraper/dashboard/companies/{company_id}/manage", include_in_schema=False)
def dashboard_company_manage_detail(company_id: str):
    def _load(db):
        company = _company_admin_entry(company_id)
        profile = _company_profile_for_admin(db, company_id, company)
        names = {company.get("name"), profile.company_name if profile else None}
        stats = _company_job_stats(db, names)
        return {
            "ok": True,
            "company": company,
            "profile": _company_profile_admin_dict(profile, company),
            "job_stats": stats,
        }

    try:
        return JSONResponse(_with_db_retry(_load))
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.put("/api/admin/scraper/dashboard/companies/{company_id}/profile", include_in_schema=False)
async def dashboard_update_company_profile(company_id: str, request: Request):
    try:
        payload = await request.json()
    except Exception:
        return JSONResponse({"ok": False, "error": "request body must be JSON"}, status_code=400)
    if not isinstance(payload, dict):
        return JSONResponse({"ok": False, "error": "request body must be an object"}, status_code=400)

    def _update(db):
        company = _company_admin_entry(company_id)
        profile = _company_profile_for_admin(db, company_id, company)
        old_company_name = str((profile.company_name if profile else None) or company.get("name") or "").strip()
        new_company_name = _nullable_text(payload.get("company_name")) or old_company_name or company_id
        if not new_company_name:
            raise HTTPException(status_code=400, detail="公司名称不能为空")
        if not profile:
            profile = CompanyProfile(company_id=_company_profile_storage_id(company_id), company_name=new_company_name)
            db.add(profile)

        profile.company_name = new_company_name
        profile.company_name_en = _nullable_text(payload.get("company_name_en"))
        profile.category = _nullable_text(payload.get("category"))
        profile.title = _nullable_text(payload.get("title")) or new_company_name
        profile.description = _nullable_text(payload.get("description"))
        if "image_url" in payload:
            profile.image_url = _nullable_text(payload.get("image_url"))
            if profile.image_url:
                profile.image_source = "dashboard_manual_url"
        if "image_source" in payload and _nullable_text(payload.get("image_source")):
            profile.image_source = _nullable_text(payload.get("image_source"))
        profile.source_url = _nullable_text(payload.get("source_url"))
        profile.source_label = _nullable_text(payload.get("source_label")) or "管理员编辑"
        profile.confidence = _nullable_text(payload.get("confidence")) or "high"
        profile.status = _nullable_text(payload.get("status")) or ("ok" if (profile.description or profile.image_url) else "pending")
        profile.review_status = _nullable_text(payload.get("review_status")) or "approved"
        profile.error_message = None
        profile.fetched_at = _now()
        profile.expires_at = _now() + timedelta(seconds=COMPANY_PROFILE_CACHE_TTL_SECONDS)
        raw_payload = profile.raw_payload if isinstance(profile.raw_payload, dict) else {}
        raw_payload.update(
            {
                "manual_updated_at": _now().isoformat(),
                "manual_source": "dashboard_company_editor",
                "company_size": _nullable_text(payload.get("company_size")),
                "company_industry": _nullable_text(payload.get("company_industry")),
            }
        )
        profile.raw_payload = raw_payload

        synced_jobs = 0
        if _payload_bool(payload.get("sync_jobs")):
            match_names = {
                old_company_name,
                str(company.get("name") or "").strip(),
                _nullable_text(payload.get("original_company")),
            }
            match_names = {name for name in match_names if name}
            jobs = db.query(Job).filter(Job.company.in_(match_names)).all() if match_names else []
            for job in jobs:
                job.company = new_company_name
                if "company_size" in payload:
                    job.company_size = _nullable_text(payload.get("company_size"))
                if "company_industry" in payload:
                    job.company_industry = _nullable_text(payload.get("company_industry"))
                _refresh_job_search_fields(job)
                synced_jobs += 1

        db.commit()
        db.refresh(profile)
        company = _company_admin_entry(company_id)
        stats = _company_job_stats(db, {new_company_name, old_company_name})
        return {
            "ok": True,
            "company": company,
            "profile": _company_profile_admin_dict(profile, company),
            "job_stats": stats,
            "synced_jobs": synced_jobs,
        }

    try:
        return JSONResponse(_with_db_retry(_update))
    except HTTPException as exc:
        return JSONResponse({"ok": False, "error": exc.detail}, status_code=exc.status_code)
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


@app.post("/api/admin/scraper/dashboard/companies/{company_id}/image", include_in_schema=False)
async def dashboard_upload_company_image(company_id: str, file: UploadFile = File(...)):
    content = await file.read()
    if not content:
        return JSONResponse({"ok": False, "error": "图片文件为空"}, status_code=400)
    if len(content) > 5 * 1024 * 1024:
        return JSONResponse({"ok": False, "error": "图片不能超过 5MB"}, status_code=400)
    suffix = Path(file.filename or "").suffix.lower()
    content_type = str(file.content_type or "").lower()
    if suffix not in {".png", ".jpg", ".jpeg", ".webp", ".gif"}:
        if "png" in content_type:
            suffix = ".png"
        elif "jpeg" in content_type or "jpg" in content_type:
            suffix = ".jpg"
        elif "webp" in content_type:
            suffix = ".webp"
        elif "gif" in content_type:
            suffix = ".gif"
        else:
            return JSONResponse({"ok": False, "error": "仅支持 png / jpg / webp / gif"}, status_code=400)
    safe_id = re.sub(r"[^a-zA-Z0-9_.-]+", "_", company_id)[:90] or "company"
    filename = f"{safe_id}-{int(time.time())}{suffix}"
    COMPANY_IMAGE_UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    target_path = COMPANY_IMAGE_UPLOAD_DIR / filename
    target_path.write_bytes(content)
    image_url = f"{COMPANY_IMAGE_UPLOAD_URL_PREFIX}/{filename}"

    def _update(db):
        company = _company_admin_entry(company_id)
        profile = _company_profile_for_admin(db, company_id, company)
        if not profile:
            profile = CompanyProfile(company_id=_company_profile_storage_id(company_id), company_name=str(company.get("name") or company_id))
            db.add(profile)
        profile.image_url = image_url
        profile.image_source = "dashboard_upload"
        profile.status = "ok"
        profile.confidence = "high"
        profile.review_status = "approved"
        profile.source_label = profile.source_label or "管理员上传"
        profile.fetched_at = _now()
        profile.expires_at = _now() + timedelta(seconds=COMPANY_PROFILE_CACHE_TTL_SECONDS)
        raw_payload = profile.raw_payload if isinstance(profile.raw_payload, dict) else {}
        raw_payload.update({"manual_image_uploaded_at": _now().isoformat(), "manual_image_filename": filename})
        profile.raw_payload = raw_payload
        db.commit()
        db.refresh(profile)
        return {"ok": True, "image_url": image_url, "profile": _company_profile_admin_dict(profile, company)}

    try:
        return JSONResponse(_with_db_retry(_update))
    except Exception as exc:
        return JSONResponse({"ok": False, "error": str(exc)}, status_code=500)


def _recent_job_counts_by_crawler(minutes: int = 10) -> Dict[str, Dict[str, int]]:
    cutoff = _now() - timedelta(minutes=minutes)
    batch_ids = _batch_source_ids()

    def _load(db):
        rows = (
            db.query(Job.source, func.count(Job.id))
            .filter(Job.created_at >= cutoff)
            .group_by(Job.source)
            .all()
        )
        counts: Dict[str, Dict[str, int]] = {}
        for source, count in rows:
            crawler_id = _source_to_crawler_type(str(source or ""), batch_ids)
            if not crawler_id:
                continue
            bucket = counts.setdefault(crawler_id, {"created_last_window": 0})
            bucket["created_last_window"] += int(count or 0)
        return counts

    try:
        return _with_db_retry(_load)
    except Exception:
        return {}


def _restart_scraper_worker_payload() -> tuple[Dict[str, Any], int]:
    service = f"gui/{os.getuid()}/com.jobpal.scraper-worker"
    plist = Path.home() / "Library" / "LaunchAgents" / "com.jobpal.scraper-worker.plist"
    source_plist = APP_DIR / "deploy" / "launchd" / "com.jobpal.scraper-worker.plist.example"
    try:
        if not plist.exists():
            if not source_plist.exists():
                return (
                    {
                        "error": "launchd plist template is missing",
                        "plist": str(plist),
                        "template": str(source_plist),
                    },
                    409,
                )
            plist.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source_plist, plist)

        commands = [
            ["launchctl", "bootout", f"gui/{os.getuid()}", str(plist)],
            ["launchctl", "bootstrap", f"gui/{os.getuid()}", str(plist)],
            ["launchctl", "enable", service],
            ["launchctl", "kickstart", "-k", service],
        ]
        results = []
        for command in commands:
            completed = subprocess.run(
                command,
                cwd=str(APP_DIR),
                text=True,
                capture_output=True,
                timeout=20,
                check=False,
            )
            results.append(
                {
                    "command": " ".join(command),
                    "action": command[1],
                    "returncode": completed.returncode,
                    "stdout": completed.stdout,
                    "stderr": completed.stderr,
                }
            )
            if command[1] == "bootout":
                continue
            if completed.returncode != 0:
                break

        failed = next((item for item in results if item["returncode"] != 0 and item["action"] != "bootout"), None)
        if failed:
            return (
                {
                    "error": "launchctl refresh failed",
                    "failed": failed,
                    "results": results,
                    "service": service,
                },
                500,
            )
        return (
            {
                "ok": True,
                "service": service,
                "plist": str(plist),
                "results": results,
            },
            200,
        )
    except subprocess.TimeoutExpired:
        return {"error": "launchctl kickstart timed out", "service": service}, 504
    except Exception as exc:
        return {"error": str(exc), "service": service}, 500


@app.post("/api/admin/scraper/dashboard/worker/restart", include_in_schema=False)
async def restart_scraper_worker():
    payload, status_code = _restart_scraper_worker_payload()
    return JSONResponse(payload, status_code=status_code)


@app.post("/api/admin/scraper/dashboard/control", include_in_schema=False)
async def update_scraper_control(request: Request):
    payload = await request.json()
    source = str(payload.get("source") or "")
    enabled = payload.get("enabled")
    if source not in _dashboard_control_sources():
        return JSONResponse({"error": "source is not supported"}, status_code=400)
    if not isinstance(enabled, bool):
        return JSONResponse({"error": "enabled must be a boolean"}, status_code=400)
    if source == "job_link_health_check":
        result = _set_job_link_health_schedule(enabled)
        restart_payload, restart_status = _restart_scraper_worker_payload()
        return JSONResponse(
            {
                "ok": True,
                **result,
                "control_file": str(CONTROL_FILE),
                "restart_required": restart_status != 200,
                "worker_refresh": restart_payload,
            }
        )
    enabled_sources = _set_source_enabled(source, enabled)
    return JSONResponse(
        {
            "ok": True,
            "source": source,
            "enabled": enabled,
            "enabled_sources": sorted(enabled_sources),
            "control_file": str(CONTROL_FILE),
            "restart_required": False,
        }
    )


@app.post("/api/admin/scraper/dashboard/schedule", include_in_schema=False)
async def update_scraper_schedule(request: Request):
    payload = await request.json()
    source = str(payload.get("source") or "")
    enabled = payload.get("enabled")
    frequency = payload.get("frequency")
    if source not in _dashboard_control_sources():
        return JSONResponse({"error": "source is not supported"}, status_code=400)
    if enabled is not None and not isinstance(enabled, bool):
        return JSONResponse({"error": "enabled must be a boolean"}, status_code=400)
    if frequency is not None:
        frequency = str(frequency)
        if frequency not in SCHEDULE_PRESETS:
            return JSONResponse({"error": "frequency is not supported"}, status_code=400)
    try:
        if source == "job_link_health_check":
            result = _set_job_link_health_schedule(
                _read_job_link_health_auto_enabled() if enabled is None else enabled,
                frequency=frequency,
            )
            restart_payload, restart_status = _restart_scraper_worker_payload()
            return JSONResponse(
                {
                    "ok": True,
                    **result,
                    "presets": SCHEDULE_PRESETS,
                    "control_file": str(CONTROL_FILE),
                    "restart_required": restart_status != 200,
                    "worker_refresh": restart_payload,
                }
            )
        result = _set_source_auto_schedule(
            source,
            source in _read_auto_enabled_sources() if enabled is None else enabled,
            frequency=frequency,
        )
    except ValueError as exc:
        return JSONResponse({"error": str(exc)}, status_code=400)
    restart_payload, restart_status = _restart_scraper_worker_payload()
    return JSONResponse(
        {
            "ok": True,
            **result,
            "presets": SCHEDULE_PRESETS,
            "control_file": str(CONTROL_FILE),
            "restart_required": restart_status != 200,
            "worker_refresh": restart_payload,
        }
    )


async def _run_source_once(source: str) -> Dict[str, Any]:
    _configure_dashboard_file_logging()
    logger.info(f"[dashboard] manual run requested for {source}")
    _ensure_dashboard_database_connection()
    scheduler = JobScrapeScheduler()
    result = await scheduler.run_now(source=source, manual=True)
    logger.info(f"[dashboard] manual run finished for {source}: {result}")
    return result


def _run_source_subprocess(source: str) -> None:
    """Entry point used by dashboard-spawned child processes."""
    if os.environ.get("SCRAPER_DASHBOARD_PARENT_WRITES_RUNTIME") != "1":
        _write_dashboard_runtime_source(source)
    try:
        asyncio.run(_run_source_once(source))
    finally:
        _clear_runtime_source(source)


def _run_job_link_health_once_subprocess() -> None:
    if os.environ.get("SCRAPER_DASHBOARD_PARENT_WRITES_RUNTIME") != "1":
        _write_dashboard_runtime_source("job_link_health_check")
    try:
        _configure_dashboard_file_logging()
        _ensure_dashboard_database_connection()
        from app.database import SessionLocal
        from app.services.job_link_health_service import JobLinkHealthService

        db = SessionLocal()
        try:
            result = asyncio.run(
                JobLinkHealthService.check_jobs(
                    db,
                    limit=int(getattr(settings, "job_link_health_limit", 300)),
                    concurrency=int(getattr(settings, "job_link_health_concurrency", 8)),
                    stale_hours=int(getattr(settings, "job_link_health_stale_hours", 24)),
                    include_recent=False,
                    only_active=True,
                )
            )
            logger.info(f"[dashboard] job link health manual run finished: {result}")
            runtime_path = Path(settings.scraper_runtime_status_file)
            if runtime_path.exists():
                try:
                    payload = json.loads(runtime_path.read_text(encoding="utf-8"))
                except Exception:
                    payload = {}
                last_runs = payload.get("last_runs") if isinstance(payload.get("last_runs"), dict) else {}
                last_runs["job_link_health_check"] = {
                    "source": "job_link_health_check",
                    "status": "completed",
                    "finished_at": _now().isoformat(),
                    "result": result,
                }
                payload["last_runs"] = last_runs
                runtime_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        finally:
            db.close()
    finally:
        _clear_runtime_source("job_link_health_check")


def _cleanup_manual_processes() -> None:
    for source, process in list(_manual_run_processes.items()):
        if process.poll() is not None:
            _manual_run_processes.pop(source, None)


def _clear_runtime_source(source: str) -> None:
    base_path = Path(settings.scraper_lock_file)
    source_lock = base_path.with_name(f"{base_path.stem}.{source}{base_path.suffix}")
    try:
        source_lock.unlink(missing_ok=True)
    except Exception:
        pass
    runtime_path = Path(settings.scraper_runtime_status_file)
    if runtime_path.exists():
        try:
            payload = json.loads(runtime_path.read_text(encoding="utf-8"))
            tasks = payload.get("tasks") if isinstance(payload.get("tasks"), dict) else {}
            tasks.pop(source, None)
            payload["tasks"] = tasks
            payload["phase"] = "running" if tasks else "idle"
            payload["updated_at"] = _now().isoformat()
            runtime_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        except Exception:
            pass


def _write_dashboard_runtime_source(source: str, pid: Optional[int] = None) -> None:
    runtime_path = Path(settings.scraper_runtime_status_file)
    runtime_path.parent.mkdir(parents=True, exist_ok=True)
    now = _now().isoformat()
    try:
        payload = json.loads(runtime_path.read_text(encoding="utf-8")) if runtime_path.exists() else {}
    except Exception:
        payload = {}
    tasks = payload.get("tasks") if isinstance(payload.get("tasks"), dict) else {}
    tasks[source] = {
        "pid": pid or os.getpid(),
        "source": source,
        "phase": "running",
        "started_at": now,
        "updated_at": now,
        "manual": True,
    }
    payload.update(
        {
            "pid": pid or os.getpid(),
            "source": source if len(tasks) == 1 else None,
            "phase": "running",
            "updated_at": now,
            "tasks": tasks,
        }
    )
    runtime_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


@app.post("/api/admin/scraper/dashboard/run-once", include_in_schema=False)
async def run_scraper_once(request: Request):
    try:
        _cleanup_manual_processes()
        try:
            payload = await request.json()
        except Exception:
            return JSONResponse({"error": "request body must be JSON"}, status_code=400)
        requested_sources = payload.get("sources")
        if isinstance(requested_sources, list):
            sources = [str(source) for source in requested_sources if str(source or "").strip()]
        else:
            sources = [str(payload.get("source") or "")]
        sources = list(dict.fromkeys(sources))
        if not sources:
            return JSONResponse({"error": "source is required"}, status_code=400)
        for source in sources:
            if source not in ALL_SUPPORTED_SOURCES and source != "job_link_health_check":
                return JSONResponse({"error": f"{source} is not supported"}, status_code=400)
            if source == "companies":
                return JSONResponse({"error": "please run a specific company batch"}, status_code=400)
        enabled_sources = _read_enabled_sources()
        paused_sources = [
            source for source in sources
            if source != "job_link_health_check" and source not in enabled_sources
        ]
        if paused_sources:
            return JSONResponse({"error": f"{','.join(paused_sources)} is paused; resume it before running"}, status_code=409)
        runtime = _read_runtime_status()
        running_tasks = runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}
        already_running = [source for source in sources if source in running_tasks or source in _manual_run_processes]
        source_locked = [
            source
            for source in sources
            if source not in already_running
            and (lock := _read_source_lock(source)).get("exists")
            and lock.get("pid_running")
        ]
        already_running.extend(source_locked)
        if already_running:
            return JSONResponse({"error": f"{','.join(already_running)} is already running"}, status_code=409)

        started = []
        for source in sources:
            child_env = os.environ.copy()
            child_env["USE_SSH_TUNNEL"] = "false"
            child_env["SCRAPER_DASHBOARD_PARENT_WRITES_RUNTIME"] = "1"
            cmd = [sys.executable, str(Path(__file__).resolve()), "--run-source", source]
            if source == "job_link_health_check":
                cmd = [sys.executable, str(Path(__file__).resolve()), "--run-job-link-health"]
            process = subprocess.Popen(
                cmd,
                cwd=str(APP_DIR),
                env=child_env,
                start_new_session=True,
            )
            _manual_run_processes[source] = process
            _write_dashboard_runtime_source(source, pid=process.pid)
            started.append(source)
        return JSONResponse({"ok": True, "sources": started, "status": "started"})
    except Exception as exc:
        logger.exception("[dashboard] run-once failed")
        return JSONResponse({"error": str(exc), "status": "failed"}, status_code=500)


@app.post("/api/admin/scraper/dashboard/pause", include_in_schema=False)
async def pause_scraper_run(request: Request):
    try:
        payload = await request.json()
        source = str(payload.get("source") or "")
        if source not in _company_batch_sources() and source != "companies":
            return JSONResponse({"error": f"{source} does not support resumable pause"}, status_code=400)
        runtime = _read_runtime_status()
        tasks = runtime.get("tasks") if isinstance(runtime.get("tasks"), dict) else {}
        if source not in tasks and source not in _manual_run_processes:
            return JSONResponse({"error": f"{source} is not currently running"}, status_code=409)
        progress = _request_company_crawler_pause(source)
        return JSONResponse(
            {
                "ok": True,
                "source": source,
                "status": "pause_requested",
                "progress": progress,
                "message": "pause requested; crawler will stop after the current company",
            }
        )
    except Exception as exc:
        logger.exception("[dashboard] pause failed")
        return JSONResponse({"error": str(exc), "status": "failed"}, status_code=500)


@app.post("/api/admin/scraper/dashboard/abort", include_in_schema=False)
async def abort_scraper_run(request: Request):
    _cleanup_manual_processes()
    payload = await request.json()
    source = str(payload.get("source") or "")
    if source not in ALL_SUPPORTED_SOURCES:
        return JSONResponse({"error": f"{source} is not supported"}, status_code=400)
    process = _manual_run_processes.get(source)
    if process and process.poll() is None:
        try:
            os.killpg(process.pid, signal.SIGTERM)
        except Exception:
            process.terminate()
        _manual_run_processes.pop(source, None)
        _clear_runtime_source(source)
        return JSONResponse({"ok": True, "source": source, "status": "terminated"})
    return JSONResponse({"error": f"{source} is not running in dashboard process"}, status_code=404)


@app.get("/api/admin/scraper/dashboard", response_class=HTMLResponse, include_in_schema=False)
def dashboard_page():
    return HTMLResponse(DASHBOARD_HTML)


@app.get("/api/admin/scraper/dashboard/jobs", include_in_schema=False)
def jobs_page(request: Request):
    return HTMLResponse(JOBS_ADMIN_HTML)


@app.get("/api/admin/scraper/dashboard/companies", response_class=HTMLResponse, include_in_schema=False)
def companies_page():
    return HTMLResponse(COMPANIES_ADMIN_HTML)


@app.get("/api/admin/scraper/dashboard/home", include_in_schema=False)
def home_page():
    return HTMLResponse(DASHBOARD_HOME_HTML)


@app.get("/api/admin/scraper/dashboard/production", response_class=HTMLResponse, include_in_schema=False)
def production_dashboard_page():
    return HTMLResponse(PRODUCTION_HTML)


@app.get("/api/admin/scraper/dashboard/rag-knowledge", response_class=HTMLResponse, include_in_schema=False)
def rag_knowledge_dashboard_page():
    return HTMLResponse(RAG_KNOWLEDGE_HTML)


@app.get("/api/admin/scraper/dashboard/subscriptions", response_class=HTMLResponse, include_in_schema=False)
def subscriptions_dashboard_page():
    return HTMLResponse(SUBSCRIPTIONS_ADMIN_HTML)


SUBSCRIPTIONS_ADMIN_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 后台订阅</title>
  <style>
    :root { color-scheme:light; --bg:#f5f7fb; --surface:#fff; --soft:#f8fafc; --text:#18202d; --muted:#667085; --border:#dfe5ef; --blue:#0b63ce; --green:#0f7a43; --amber:#9a6700; --red:#b42318; --input:#fff; }
    :root[data-theme="dark"] { color-scheme:dark; --bg:#0b111c; --surface:#111827; --soft:#0f172a; --text:#e5edf7; --muted:#97a6ba; --border:#253247; --blue:#86b7ff; --green:#6ee7a5; --amber:#facc15; --red:#fb7185; --input:#0f172a; }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    .topbar { position:sticky; top:0; z-index:20; background:color-mix(in srgb,var(--surface) 94%,transparent); border-bottom:1px solid var(--border); backdrop-filter:blur(16px); }
    .topbar-inner, main { width:min(100% - 32px, 1320px); margin:0 auto; }
    .topbar-inner { min-height:64px; display:flex; align-items:center; justify-content:space-between; gap:16px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { font-weight:900; letter-spacing:0; color:var(--text); font-size:18px; }
    .main-nav { display:flex; align-items:center; gap:14px; flex-wrap:wrap; }
    .nav { color:var(--muted); font-weight:760; padding:8px 0; border-bottom:2px solid transparent; white-space:nowrap; }
    .nav.active { color:var(--blue); border-bottom-color:var(--blue); }
    button,input,select,textarea { font:inherit; }
    input,select,textarea { width:100%; min-height:40px; border:1px solid var(--border); border-radius:8px; background:var(--input); color:var(--text); padding:8px 10px; }
    textarea { min-height:82px; resize:vertical; }
    button { min-height:40px; border:1px solid var(--border); border-radius:8px; background:var(--surface); color:var(--text); padding:0 14px; cursor:pointer; font-weight:780; }
    button.primary { background:var(--blue); border-color:var(--blue); color:#fff; }
    button.danger { background:var(--red); border-color:var(--red); color:#fff; }
    button:disabled { opacity:.6; cursor:not-allowed; }
    main { padding:24px 0 48px; }
    .page-head { display:flex; align-items:flex-start; justify-content:space-between; gap:16px; margin-bottom:18px; }
    h1 { margin:0 0 6px; font-size:28px; letter-spacing:0; }
    h2 { margin:0 0 12px; font-size:18px; letter-spacing:0; }
    h3 { margin:0; font-size:15px; letter-spacing:0; }
    .muted { color:var(--muted); }
    .dashboard-stack { display:grid; gap:14px; }
    .operations-layout { display:grid; grid-template-columns:360px minmax(0,1fr); gap:14px; align-items:start; }
    .member-ops-panel { display:grid; gap:12px; }
    #selectedPanel .empty { padding:16px; }
    .member-section,.redeem-section { margin-bottom:0; }
    .section-head { display:flex; align-items:flex-start; justify-content:space-between; gap:12px; margin-bottom:12px; }
    .member-scroll { max-height:430px; overflow:auto; padding-right:4px; }
    .member-grid { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:8px; }
    .member-card { min-height:112px; border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:9px 10px; cursor:pointer; display:grid; gap:6px; }
    .member-card:hover { border-color:var(--blue); }
    .member-card strong { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:13px; }
    .member-meta { display:flex; flex-wrap:wrap; gap:5px; color:var(--muted); font-size:11px; }
    .member-subscription { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:4px 8px; color:var(--muted); font-size:11px; }
    .member-subscription span { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
    .member-subscription b { color:var(--text); font-weight:850; }
    section,.user-card { border:1px solid var(--border); border-radius:8px; background:var(--surface); padding:14px; }
    .redeem-layout { display:grid; grid-template-columns:360px minmax(0,1fr); gap:14px; align-items:start; }
    .redeem-form-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:10px; }
    .helper { color:var(--muted); font-size:12px; line-height:1.55; }
    .generated-box { display:none; margin-top:12px; }
    .generated-box textarea { min-height:108px; font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace; font-size:12px; }
    .code-list { display:grid; gap:8px; max-height:328px; overflow:auto; padding-right:4px; }
    .code-card { display:grid; grid-template-columns:minmax(140px,1.2fr) repeat(4,minmax(0,.7fr)); gap:8px; align-items:center; border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:9px 10px; font-size:12px; }
    .code-card code { color:var(--text); font-weight:900; letter-spacing:.02em; }
    .code-card span { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; color:var(--muted); }
    .form { display:grid; gap:12px; }
    .compact-summary { display:grid; grid-template-columns:repeat(5,minmax(0,1fr)); gap:8px; }
    .compact-metric { border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:8px 10px; min-width:0; }
    .compact-metric span { display:block; color:var(--muted); font-size:11px; }
    .compact-metric strong { display:block; margin-top:2px; font-size:14px; line-height:1.25; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
    .action-grid { display:grid; grid-template-columns:1.1fr 1fr .9fr; gap:10px; align-items:start; }
    .action-block { display:grid; grid-template-columns:1fr; gap:8px; align-content:start; min-width:0; border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:10px; }
    .action-block h3 { font-size:13px; }
    .action-block textarea { min-height:44px; }
    .action-block button { min-height:36px; }
    .action-block .inline-fields { display:grid; grid-template-columns:minmax(120px,.75fr) minmax(0,1fr); gap:8px; }
    .section-title-row { display:flex; align-items:center; justify-content:space-between; gap:12px; margin-bottom:12px; }
    .section-title-row h2 { margin:0; }
    label { display:grid; gap:6px; color:var(--muted); font-size:12px; font-weight:760; }
    .notice { display:none; margin:12px 0; padding:11px 12px; border:1px solid var(--border); border-radius:8px; background:var(--soft); color:var(--muted); }
    .notice.ok { color:var(--green); border-color:color-mix(in srgb,var(--green) 35%,var(--border)); }
    .notice.error { color:var(--red); border-color:color-mix(in srgb,var(--red) 35%,var(--border)); }
    .user-list { display:grid; gap:10px; }
    .user-card { display:grid; gap:10px; cursor:pointer; }
    .user-card.active { border-color:var(--blue); box-shadow:0 0 0 2px color-mix(in srgb,var(--blue) 20%,transparent); }
    .row { display:flex; align-items:center; justify-content:space-between; gap:10px; flex-wrap:wrap; }
    .pill { display:inline-flex; align-items:center; min-height:22px; padding:2px 8px; border:1px solid var(--border); border-radius:999px; color:var(--muted); font-size:12px; font-weight:800; white-space:nowrap; }
    .pill.ok { color:var(--green); border-color:color-mix(in srgb,var(--green) 35%,var(--border)); }
    .pill.money { color:var(--amber); border-color:color-mix(in srgb,var(--amber) 38%,var(--border)); }
    .pill.free { color:var(--blue); border-color:color-mix(in srgb,var(--blue) 35%,var(--border)); }
    .metric { border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:12px; }
    .metric span { display:block; color:var(--muted); font-size:12px; }
    .metric strong { display:block; margin-top:4px; font-size:20px; }
    .table-wrap { overflow:auto; border:1px solid var(--border); border-radius:8px; background:var(--surface); }
    table { width:100%; border-collapse:collapse; min-width:720px; }
    th,td { padding:8px 10px; border-bottom:1px solid var(--border); text-align:left; vertical-align:top; }
    th { color:var(--muted); font-size:12px; background:var(--soft); }
    .empty { border:1px dashed var(--border); border-radius:8px; padding:28px; text-align:center; color:var(--muted); background:var(--soft); }
    @media (max-width:1200px) { .member-grid { grid-template-columns:repeat(3,minmax(0,1fr)); } .code-card { grid-template-columns:repeat(2,minmax(0,1fr)); } .action-grid { grid-template-columns:1fr; } .compact-summary { grid-template-columns:repeat(3,minmax(0,1fr)); } }
    @media (max-width:900px) { .page-head,.topbar-inner,.brand { align-items:flex-start; flex-direction:column; } .operations-layout,.member-grid,.redeem-layout,.redeem-form-grid,.action-grid,.compact-summary,.action-block .inline-fields { grid-template-columns:1fr; } main,.topbar-inner { width:min(100% - 24px,1320px); } }
  </style>
  <script>
    (function(){try{const saved=localStorage.getItem("jobpal-dashboard-theme");const dark=window.matchMedia&&window.matchMedia("(prefers-color-scheme: dark)").matches;document.documentElement.dataset.theme=saved||(dark?"dark":"light");}catch{document.documentElement.dataset.theme="light";}})();
  </script>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <a class="logo" href="/">JobPal</a>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav active" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <button onclick="toggleTheme()">黑色模式</button>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>后台订阅</h1>
        <div class="muted">输入手机号、邮箱或账号 ID，创建后台 0 元支付订单并开通会员。订单会写入 payment_orders，权益会写入 membership_entitlements。</div>
      </div>
    </div>
    <div id="notice" class="notice"></div>
    <div class="dashboard-stack">
      <div class="operations-layout">
        <section>
          <h2>搜索用户</h2>
          <div class="muted" style="margin-bottom:12px;">先定位账号，再在右侧开通、兑换或移出会员。</div>
          <div class="form">
            <label>手机号 / 邮箱 / 账号 ID
              <input id="query" placeholder="例如 13800000000 或 provider_user_id" onkeydown="if(event.key==='Enter') searchUsers()" />
            </label>
            <label>登录来源（可选）
              <select id="provider">
                <option value="">不限制</option>
                <option value="phone">phone</option>
                <option value="apple">apple</option>
                <option value="huawei">huawei</option>
                <option value="wechat">wechat</option>
                <option value="anonymous">anonymous</option>
              </select>
            </label>
            <button class="primary" onclick="searchUsers()">搜索</button>
          </div>
          <div id="userList" class="user-list" style="margin-top:14px;"></div>
        </section>
        <section>
          <div class="section-title-row">
            <h2>开通会员</h2>
            <span class="muted">开通 / 兑换 / 移出</span>
          </div>
          <div id="selectedPanel" class="empty">先搜索并选择一个用户。</div>
        </section>
      </div>
      <section class="redeem-section">
        <div class="section-head">
          <div>
            <h2>生成会员兑换码</h2>
            <div class="muted">兑换码均为一次性，一次有效，用完作废。闲鱼 / 小红书为营收码，活动发放为免费码。</div>
          </div>
          <button onclick="loadRedeemCodes()">刷新兑换码</button>
        </div>
        <div class="redeem-layout">
          <div>
            <div class="form">
              <div class="redeem-form-grid">
                <label>兑换码周期
                  <select id="redeemRewardType">
                    <option value="weekly">周兑换码</option>
                    <option value="half_month">半月兑换码</option>
                    <option value="monthly">月度兑换码</option>
                    <option value="quarterly">季度兑换码</option>
                    <option value="yearly">年度兑换码</option>
                  </select>
                </label>
                <label>兑换码类型
                  <select id="redeemChannel">
                    <option value="xianyu">闲鱼 · 营收码</option>
                    <option value="xiaohongshu">小红书 · 营收码</option>
                    <option value="campaign">活动发放 · 免费码</option>
                  </select>
                </label>
                <label>生成数量
                  <input id="redeemQuantity" type="number" min="1" max="500" value="10" />
                </label>
                <label>兑换码有效期（可选）
                  <input id="redeemExpiresAt" type="datetime-local" />
                </label>
              </div>
              <label>备注
                <textarea id="redeemRemark" placeholder="例如：闲鱼 7 月第一批、小红书评论抽奖、校园活动"></textarea>
              </label>
              <div class="helper">生成后会写入 redeem_codes。用户兑换成功后，兑换码状态变为 redeemed，并写入 redeem_code_redemptions 与 membership_entitlements。</div>
              <button class="primary" id="generateRedeemButton" onclick="generateRedeemCodes()">生成一次性兑换码</button>
            </div>
            <div id="generatedBox" class="generated-box">
              <label>本次生成
                <textarea id="generatedCodes" readonly></textarea>
              </label>
              <button onclick="copyGeneratedCodes()">复制本次兑换码</button>
            </div>
          </div>
          <div>
            <h2>最近兑换码</h2>
            <div id="redeemCodeList" class="code-list">
              <div class="empty">正在读取兑换码...</div>
            </div>
          </div>
        </div>
      </section>
      <section class="member-section">
        <div class="section-head">
          <div>
            <h2>当前会员用户（<span id="memberTotal">0</span>）</h2>
            <div class="muted">展示所有当前已开通 Pro 的用户。点击用户可查看支付记录、权益流水并继续续期。</div>
          </div>
          <button onclick="loadMembers()">刷新会员列表</button>
        </div>
        <div class="member-scroll">
          <div id="memberList" class="member-grid">
            <div class="empty">正在读取会员用户...</div>
          </div>
        </div>
      </section>
    </div>
  </main>
  <script>
    let selectedUser = null;
    function applyTheme(theme){const next=theme==="dark"?"dark":"light";document.documentElement.dataset.theme=next;try{localStorage.setItem("jobpal-dashboard-theme",next)}catch{}}
    function toggleTheme(){applyTheme(document.documentElement.dataset.theme==="dark"?"light":"dark")}
    function esc(value){return String(value??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#039;"}[c]))}
    function showNotice(message,type){const el=document.getElementById("notice");el.textContent=message;el.className=`notice ${type||""}`;el.style.display=message?"block":"none"}
    function dateText(value){if(!value)return "-";const d=new Date(value);return Number.isNaN(d.getTime())?esc(value):d.toLocaleString("zh-CN",{hour12:false})}
    function subscriptionSummary(user){return user?.subscription_summary||{}}
    function displayExpire(summary){
      if(summary?.expire_text==="长期有效"||summary?.expire_text==="未设置到期")return summary.expire_text;
      return summary?.expire_at?dateText(summary.expire_at):(summary?.expire_text||"-");
    }
    function displayBilling(summary){
      if(summary?.next_billing_text==="无自动扣款")return summary.next_billing_text;
      return summary?.next_billing_at?dateText(summary.next_billing_at):(summary?.next_billing_text||"-");
    }
    function displayName(user){return user?.display_name||user?.nickname||user?.provider_user_id||`用户 ${user?.id||""}`}
    function identityText(user){return user?.provider_user_id||user?.phone_masked||user?.email_masked||"-"}
    function statusPill(user){const summary=subscriptionSummary(user);return user?.is_pro?`<span class="pill ok">👑 ${esc(summary.plan_label||user.pro_type||"Pro")}</span>`:'<span class="pill">Free</span>'}
    function entitlementStatusText(item){return item?.status_label||({started:"开始",revoked:"移出",expired:"到期"}[item?.status]||item?.status||"-")}
    function codeStatusPill(code){
      const cls=code.status==="unused"?"ok":code.status==="redeemed"?"free":code.status==="revoked"?"money":"";
      const label={unused:"未使用",redeemed:"已兑换",expired:"已过期",revoked:"已作废"}[code.status]||code.status||"-";
      return `<span class="pill ${cls}">${esc(label)}</span>`;
    }
    function moneyPill(code){return `<span class="pill ${code.monetization==="free"?"free":"money"}">${esc(code.monetization_label||"-")}</span>`}
    function errorDetailText(value){
      if(!value)return "";
      if(typeof value==="string")return value;
      if(Array.isArray(value)){
        return value.map(item=>errorDetailText(item)).filter(Boolean).join("；");
      }
      if(typeof value==="object"){
        const parts=[];
        if(value.message)parts.push(value.message);
        if(value.reason)parts.push(`原因：${value.reason}`);
        if(value.suggestion)parts.push(`处理建议：${value.suggestion}`);
        if(value.operation)parts.push(`操作：${value.operation}`);
        if(value.tables)parts.push(`相关表：${value.tables}`);
        if(value.log_hint)parts.push(`日志：${value.log_hint}`);
        if(value.technical_detail)parts.push(`技术细节：${value.technical_detail}`);
        return parts.length?parts.join("；"):JSON.stringify(value);
      }
      return String(value);
    }
    async function api(path, options={}){
      let res;
      try{
        res=await fetch(path,{cache:"no-store",...options});
      }catch(error){
        throw new Error(`网络请求失败：${error?.message||"无法连接 dashboard 服务"}`);
      }
      const text=await res.text();
      const contentType=res.headers.get("content-type")||"";
      let data={};
      if(text&&contentType.includes("application/json")){
        try{data=JSON.parse(text)}catch{data={detail:"服务返回了无法解析的 JSON"}}
      }else if(text){
        data={detail:`服务返回非 JSON 响应：${text.slice(0,180)}`};
      }
      if(!res.ok||data.ok===false){
        const detail=errorDetailText(data.detail)||errorDetailText(data.error)||errorDetailText(data.message)||res.statusText||"请求失败";
        throw new Error(`HTTP ${res.status}：${detail}`);
      }
      return data;
    }
    async function loadMembers(){
      const box=document.getElementById("memberList");
      box.innerHTML='<div class="empty">正在读取会员用户...</div>';
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/members");
        renderMemberList(data.items||[],data.total);
      }catch(error){
        box.innerHTML=`<div class="empty">${esc(error.message)}</div>`;
      }
    }
    function renderMemberList(items,total){
      const box=document.getElementById("memberList");
      const totalEl=document.getElementById("memberTotal");
      if(totalEl)totalEl.textContent=String(total??items.length??0);
      if(!items.length){box.innerHTML='<div class="empty">暂无已开通会员用户</div>';return}
      box.innerHTML=items.map(user=>{
        const summary=subscriptionSummary(user);
        return `
          <div class="member-card" data-member-id="${esc(user.id)}">
            <div class="row"><strong title="${esc(displayName(user))}">${esc(displayName(user))}</strong>${statusPill(user)}</div>
            <div class="member-meta">
              <span>ID ${esc(user.id)}</span>
              <span>${esc(user.provider||"-")}</span>
              <span title="${esc(identityText(user))}">${esc(identityText(user))}</span>
            </div>
            <div class="member-subscription">
              <span>来源：<b>${esc(summary.source_label||"-")}</b></span>
              <span>订阅：<b>${esc(summary.plan_label||user.pro_type||"Pro")}</b></span>
              <span>到期：<b>${esc(displayExpire(summary))}</b></span>
              ${summary.source==="apple"||summary.source==="huawei"||summary.latest_order_payment_method==="apple"||summary.latest_order_payment_method==="huawei"?`<span>下次扣款：<b>${esc(displayBilling(summary))}</b></span>`:""}
            </div>
          </div>`;
      }).join("");
      box.querySelectorAll("[data-member-id]").forEach(card=>card.addEventListener("click",()=>loadUser(card.dataset.memberId)));
    }
    function renderRedeemCodes(items){
      const box=document.getElementById("redeemCodeList");
      if(!items.length){box.innerHTML='<div class="empty">暂无兑换码</div>';return}
      box.innerHTML=items.map(code=>`
        <div class="code-card">
          <span><code>${esc(code.code_text)}</code></span>
          <span>${esc(code.reward_label||code.reward_type)}</span>
          <span>${esc(code.channel_label||code.channel||"-")}</span>
          <span>${moneyPill(code)}</span>
          <span>${codeStatusPill(code)}</span>
        </div>
      `).join("");
    }
    async function loadRedeemCodes(){
      const box=document.getElementById("redeemCodeList");
      box.innerHTML='<div class="empty">正在读取兑换码...</div>';
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/redeem-codes?limit=80");
        renderRedeemCodes(data.items||[]);
      }catch(error){
        box.innerHTML=`<div class="empty">${esc(error.message)}</div>`;
      }
    }
    function renderGeneratedCodes(items){
      const box=document.getElementById("generatedBox");
      const textarea=document.getElementById("generatedCodes");
      textarea.value=(items||[]).map(item=>item.code_text).join("\\n");
      box.style.display=items?.length?"block":"none";
    }
    async function copyGeneratedCodes(){
      const value=document.getElementById("generatedCodes").value;
      if(!value){showNotice("没有可复制的兑换码。","error");return}
      try{
        await navigator.clipboard.writeText(value);
        showNotice("本次生成的兑换码已复制。","ok");
      }catch{
        document.getElementById("generatedCodes").select();
        showNotice("已选中兑换码，可以手动复制。","ok");
      }
    }
    async function generateRedeemCodes(){
      const button=document.getElementById("generateRedeemButton");
      button.disabled=true;
      showNotice("正在生成兑换码...");
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/redeem-codes/generate",{
          method:"POST",
          headers:{"Content-Type":"application/json"},
          body:JSON.stringify({
            reward_type:document.getElementById("redeemRewardType").value,
            channel:document.getElementById("redeemChannel").value,
            quantity:document.getElementById("redeemQuantity").value,
            expires_at:document.getElementById("redeemExpiresAt").value||null,
            remark:document.getElementById("redeemRemark").value
          })
        });
        renderGeneratedCodes(data.items||[]);
        renderRedeemCodes([...(data.items||[])]);
        showNotice(`${data.message}，类型：${data.channel_label} / ${data.monetization_label}，批次：${data.batch_no}`,"ok");
        loadRedeemCodes();
      }catch(error){showNotice(error.message,"error")}
      finally{button.disabled=false}
    }
    async function searchUsers(){
      const q=document.getElementById("query").value.trim();
      const provider=document.getElementById("provider").value;
      if(!q){showNotice("请输入手机号、邮箱或账号 ID。","error");return}
      showNotice("正在搜索用户...");
      try{
        const params=new URLSearchParams({q});
        if(provider)params.set("provider",provider);
        const data=await api(`/api/admin/scraper/dashboard/subscriptions/search?${params}`);
        renderUserList(data.items||[]);
        showNotice(data.items?.length?`找到 ${data.items.length} 个用户。`:"没有找到匹配用户。",data.items?.length?"ok":"");
      }catch(error){showNotice(error.message,"error")}
    }
    function renderUserList(items){
      const box=document.getElementById("userList");
      if(!items.length){box.innerHTML='<div class="empty">暂无匹配用户</div>';return}
      box.innerHTML=items.map(user=>{
        const summary=subscriptionSummary(user);
        return `
          <div class="user-card" data-user-id="${esc(user.id)}">
            <div class="row"><strong>${esc(displayName(user))}</strong>${statusPill(user)}</div>
            <div class="muted">${esc(user.provider||"-")} · ${esc(identityText(user))} · ${esc(summary.plan_label||user.pro_type||"Free")} · 到期 ${esc(displayExpire(summary))}</div>
          </div>`;
      }).join("");
      box.querySelectorAll("[data-user-id]").forEach(card=>card.addEventListener("click",()=>loadUser(card.dataset.userId)));
    }
    async function loadUser(userId){
      showNotice("正在读取会员与订单记录...");
      try{
        const data=await api(`/api/admin/scraper/dashboard/subscriptions/user/${encodeURIComponent(userId)}`);
        selectedUser=data.user;
        renderSelectedUser();
        document.querySelectorAll(".user-card").forEach(card=>card.classList.toggle("active",card.dataset.userId===String(userId)));
        showNotice("用户记录已加载。","ok");
      }catch(error){showNotice(error.message,"error")}
    }
    function renderTable(headers, rows){
      if(!rows.length)return '<div class="empty">暂无记录</div>';
      return `<div class="table-wrap"><table><thead><tr>${headers.map(h=>`<th>${esc(h)}</th>`).join("")}</tr></thead><tbody>${rows.join("")}</tbody></table></div>`;
    }
    function renderSelectedUser(){
      const user=selectedUser;
      const summary=subscriptionSummary(user);
      document.getElementById("selectedPanel").className="";
      document.getElementById("selectedPanel").innerHTML=`
        <div class="member-ops-panel">
        <div class="compact-summary">
          <div class="compact-metric"><span>用户</span><strong title="${esc(displayName(user))}">${esc(displayName(user))}</strong></div>
          <div class="compact-metric"><span>状态</span><strong>${user.is_pro?"👑 Pro":"Free"}</strong></div>
          <div class="compact-metric"><span>类型</span><strong>${esc(summary.plan_label||user.pro_type||"-")}</strong></div>
          <div class="compact-metric"><span>来源 / 扣款</span><strong title="${esc(summary.source_label||"-")} / ${esc(displayBilling(summary))}">${esc(summary.source_label||"-")} / ${esc(displayBilling(summary))}</strong></div>
          <div class="compact-metric"><span>到期</span><strong title="${esc(displayExpire(summary))}">${esc(displayExpire(summary))}</strong></div>
        </div>
        <div class="action-grid">
          <div class="action-block">
            <h3>0 元后台开通</h3>
            <div class="inline-fields">
              <label>周期
                <select id="grantProduct">
                  <option value="yearly">年会员</option>
                  <option value="quarterly">季会员</option>
                  <option value="monthly">月会员</option>
                  <option value="lifetime">永久会员</option>
                </select>
              </label>
              <label>备注
                <textarea id="grantRemark" placeholder="客服补偿、内部测试"></textarea>
              </label>
            </div>
            <button class="primary" id="grantButton" onclick="grantMembership()">创建 0 元订单并开通</button>
          </div>
          <div class="action-block">
            <h3>兑换码开通</h3>
            <label>会员兑换码
              <input id="redeemCodeForUser" placeholder="输入一次性会员兑换码" autocomplete="one-time-code" />
            </label>
            <button class="primary" id="redeemForUserButton" onclick="redeemMembershipCode()">使用兑换码开通</button>
          </div>
          <div class="action-block">
            <h3>移出会员</h3>
            <label>移出备注
              <textarea id="removeMembershipRemark" placeholder="例如：误开通、退款后关闭、测试账号清理"></textarea>
            </label>
            <button class="danger" id="removeMembershipButton" onclick="removeMembership()" ${user.is_pro?"":"disabled"}>移出当前会员</button>
          </div>
        </div>
        </div>
        <h2>最近支付记录</h2>
        ${renderTable(["订单","商品","金额","方式","状态","支付时间","到期/下次扣款"],(user.orders||[]).map(o=>`<tr><td>${esc(o.order_no)}</td><td>${esc(o.product_name||o.product_id)}</td><td>${esc(o.currency||"CNY")} ${esc(o.amount)}</td><td>${esc(o.payment_method||o.platform||"-")}</td><td>${esc(o.status||"-")}</td><td>${dateText(o.paid_at)}</td><td>${dateText(o.subscription_end)}</td></tr>`))}
        <h2 style="margin-top:16px;">最近权益流水</h2>
        ${renderTable(["来源","类型","商品","状态","开始","结束","关联"],(user.entitlements||[]).map(e=>`<tr><td>${esc(e.source)}</td><td>${esc(e.kind)}</td><td>${esc(e.product_id||"-")}</td><td>${esc(entitlementStatusText(e))}</td><td>${dateText(e.start_at)}</td><td>${dateText(e.end_at)}</td><td>${esc(e.source_ref_id||"-")}</td></tr>`))}
      `;
    }
    async function grantMembership(){
      if(!selectedUser)return;
      if(!confirm("确认要为该用户创建 0 元后台支付订单并开通会员吗？"))return;
      const button=document.getElementById("grantButton");
      button.disabled=true;
      showNotice("正在创建 0 元订单...");
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/grant",{
          method:"POST",
          headers:{"Content-Type":"application/json"},
          body:JSON.stringify({
            identifier:selectedUser.phone||selectedUser.email||selectedUser.provider_user_id,
            provider:selectedUser.provider,
            product_id:document.getElementById("grantProduct").value,
            remark:document.getElementById("grantRemark").value
          })
        });
        selectedUser=data.user;
        renderSelectedUser();
        showNotice(`${data.message}，订单号：${data.order_no}`,"ok");
        loadMembers();
      }catch(error){showNotice(error.message,"error")}
      finally{button.disabled=false}
    }
    async function redeemMembershipCode(){
      if(!selectedUser)return;
      const input=document.getElementById("redeemCodeForUser");
      const code=input.value.trim();
      if(!code){showNotice("请输入兑换码。","error");input.focus();return}
      if(!confirm("确认要为该用户使用此兑换码开通会员吗？"))return;
      const button=document.getElementById("redeemForUserButton");
      button.disabled=true;
      showNotice("正在兑换会员码...");
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/redeem",{
          method:"POST",
          headers:{"Content-Type":"application/json"},
          body:JSON.stringify({user_id:selectedUser.id,code})
        });
        selectedUser=data.user;
        renderSelectedUser();
        showNotice(`${data.message}，类型：${data.reward_label||data.reward_type}`,"ok");
        loadMembers();
        loadRedeemCodes();
      }catch(error){showNotice(error.message,"error")}
      finally{button.disabled=false}
    }
    async function removeMembership(){
      if(!selectedUser)return;
      if(!selectedUser.is_pro){showNotice("该用户当前不是会员，无需移出。","error");return}
      if(!confirm("确认要将该用户移出会员吗？当前有效权益会被标记为 revoked。"))return;
      const button=document.getElementById("removeMembershipButton");
      button.disabled=true;
      showNotice("正在移出会员...");
      try{
        const data=await api("/api/admin/scraper/dashboard/subscriptions/remove",{
          method:"POST",
          headers:{"Content-Type":"application/json"},
          body:JSON.stringify({
            user_id:selectedUser.id,
            remark:document.getElementById("removeMembershipRemark").value
          })
        });
        selectedUser=data.user;
        renderSelectedUser();
        showNotice(`${data.message}，已停用 ${data.revoked_entitlements} 条有效权益。`,"ok");
        loadMembers();
      }catch(error){showNotice(error.message,"error")}
      finally{button.disabled=false}
    }
    loadMembers();
    loadRedeemCodes();
  </script>
</body>
</html>
"""


RAG_KNOWLEDGE_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal RAG 知识库</title>
  <style>
    :root { color-scheme: light; --bg:#f5f7fb; --surface:#fff; --soft:#f8fafc; --text:#18202d; --muted:#667085; --border:#dfe5ef; --blue:#0b63ce; --green:#0f7a43; --amber:#9a6700; --red:#b42318; --input:#fff; }
    :root[data-theme="dark"] { color-scheme: dark; --bg:#0b111c; --surface:#111827; --soft:#0f172a; --text:#e5edf7; --muted:#97a6ba; --border:#253247; --blue:#86b7ff; --green:#6ee7a5; --amber:#facc15; --red:#fb7185; --input:#0f172a; }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    .topbar { position:sticky; top:0; z-index:20; background:color-mix(in srgb,var(--surface) 94%,transparent); border-bottom:1px solid var(--border); backdrop-filter:blur(16px); }
    .topbar-inner, main { width:min(100% - 32px, 1320px); margin:0 auto; }
    .topbar-inner { min-height:64px; display:flex; align-items:center; justify-content:space-between; gap:16px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { font-weight:900; letter-spacing:0; color:var(--text); font-size:18px; }
    .main-nav { display:flex; align-items:center; gap:14px; flex-wrap:wrap; }
    .nav { color:var(--muted); font-weight:760; padding:8px 0; border-bottom:2px solid transparent; white-space:nowrap; }
    .nav.active { color:var(--blue); border-bottom-color:var(--blue); }
    button, input, select, textarea { font:inherit; }
    button { border:1px solid var(--border); background:var(--surface); color:var(--text); border-radius:8px; padding:9px 12px; cursor:pointer; font-weight:780; }
    button.primary { background:var(--blue); border-color:var(--blue); color:#fff; }
    button.danger { color:var(--red); border-color:color-mix(in srgb,var(--red) 45%,var(--border)); }
    button:disabled { opacity:.6; cursor:not-allowed; }
    input, select, textarea { width:100%; min-height:38px; border:1px solid var(--border); border-radius:8px; background:var(--input); color:var(--text); padding:8px 10px; }
    textarea { min-height:260px; resize:vertical; line-height:1.55; }
    main { padding:24px 0 48px; }
    .page-head { display:flex; align-items:flex-start; justify-content:space-between; gap:16px; margin-bottom:18px; }
    .page-actions { display:flex; gap:10px; flex-wrap:wrap; justify-content:flex-end; }
    h1 { margin:0 0 6px; font-size:28px; letter-spacing:0; }
    h2 { margin:0 0 12px; font-size:18px; letter-spacing:0; }
    h3 { margin:0 0 10px; font-size:16px; letter-spacing:0; }
    .muted { color:var(--muted); }
    .notice { display:none; margin:12px 0; padding:11px 12px; border:1px solid var(--border); border-radius:8px; background:var(--soft); color:var(--muted); }
    .notice.error { color:var(--red); border-color:color-mix(in srgb,var(--red) 35%,var(--border)); }
    .quality-strip { display:flex; gap:8px; flex-wrap:wrap; margin:-6px 0 18px; color:var(--muted); }
    .metric-grid { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-bottom:18px; }
    .metric, section { border:1px solid var(--border); border-radius:8px; background:var(--surface); padding:14px; }
    .metric-label { color:var(--muted); font-size:12px; font-weight:800; }
    .metric-value { margin-top:4px; font-size:26px; font-weight:900; }
    .layout { display:grid; grid-template-columns:360px minmax(0,1fr); gap:14px; align-items:start; }
    .source-list, .type-list { display:grid; gap:10px; }
    .source-item, .type-item { border:1px solid var(--border); border-radius:8px; padding:11px; background:var(--soft); }
    .source-item { cursor:pointer; }
    .source-item.active { border-color:var(--blue); box-shadow:0 0 0 1px color-mix(in srgb,var(--blue) 35%,transparent) inset; }
    .source-title, .type-title { display:flex; align-items:center; justify-content:space-between; gap:10px; font-weight:850; }
    .pill { display:inline-flex; align-items:center; min-height:22px; padding:2px 8px; border:1px solid var(--border); border-radius:999px; color:var(--muted); font-size:12px; font-weight:800; white-space:nowrap; }
    .pill.ok { color:var(--green); border-color:color-mix(in srgb,var(--green) 35%,var(--border)); }
    .toolbar { display:grid; grid-template-columns:minmax(160px,220px) minmax(220px,1fr) auto auto; gap:10px; align-items:center; margin-bottom:12px; }
    .upload-row { display:grid; grid-template-columns:minmax(220px,1fr) minmax(150px,220px) auto; gap:10px; margin-bottom:12px; align-items:center; }
    .table-wrap { overflow:auto; border:1px solid var(--border); border-radius:8px; }
    table { width:100%; border-collapse:collapse; min-width:840px; background:var(--surface); }
    th, td { padding:10px 12px; border-bottom:1px solid var(--border); text-align:left; vertical-align:top; }
    th { color:var(--muted); font-size:12px; background:var(--soft); position:sticky; top:0; }
    td.content { max-width:560px; color:var(--text); }
    tr.clickable { cursor:pointer; }
    tr.clickable:hover td { background:color-mix(in srgb,var(--blue) 7%,transparent); }
    .row-actions { display:flex; gap:8px; flex-wrap:wrap; }
    .empty { border:1px dashed var(--border); border-radius:8px; padding:28px; text-align:center; color:var(--muted); background:var(--soft); }
    .drawer-backdrop { position:fixed; inset:0; z-index:60; display:none; background:rgba(15,23,42,.48); }
    .drawer-backdrop.open { display:block; }
    .drawer { position:absolute; top:0; right:0; width:min(860px,100%); min-height:100%; background:var(--surface); border-left:1px solid var(--border); padding:18px; overflow:auto; }
    .drawer-head { display:flex; align-items:flex-start; justify-content:space-between; gap:12px; margin-bottom:14px; }
    .form-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:12px; }
    .field { display:grid; gap:6px; color:var(--muted); font-size:12px; font-weight:800; }
    .field.full { grid-column:1 / -1; }
    .drawer-actions { display:flex; gap:10px; flex-wrap:wrap; justify-content:flex-end; margin-top:14px; }
    .chunk-list { display:grid; gap:8px; margin-top:12px; }
    .chunk-item { border:1px solid var(--border); border-radius:8px; background:var(--soft); padding:10px; }
    @media (max-width:900px) { .page-head,.topbar-inner,.brand { align-items:flex-start; flex-direction:column; } .metric-grid,.layout,.toolbar,.upload-row,.form-grid { grid-template-columns:1fr; } main,.topbar-inner { width:min(100% - 24px,1320px); } .page-actions { justify-content:flex-start; } }
  </style>
  <script>
    (function(){try{const saved=localStorage.getItem("jobpal-dashboard-theme");const dark=window.matchMedia&&window.matchMedia("(prefers-color-scheme: dark)").matches;document.documentElement.dataset.theme=saved||(dark?"dark":"light");}catch{document.documentElement.dataset.theme="light";}})();
  </script>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <a class="logo" href="/">JobPal</a>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav active" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <button onclick="toggleTheme()">黑色模式</button>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>RAG 知识库</h1>
        <div class="muted">查看 Jojo 当前可检索的求职方法论、简历模板、面试题库、面经总结和行业技能知识。</div>
      </div>
      <div class="page-actions">
        <button onclick="newDocument()">新建文档</button>
        <button id="seedBtn" class="primary" onclick="seedKnowledge()">初始化默认库</button>
      </div>
    </div>
    <div id="notice" class="notice"></div>
    <div class="metric-grid">
      <div class="metric"><div class="metric-label">知识来源</div><div id="sourceCount" class="metric-value">-</div></div>
      <div class="metric"><div class="metric-label">文档</div><div id="docCount" class="metric-value">-</div></div>
      <div class="metric"><div class="metric-label">切片</div><div id="chunkCount" class="metric-value">-</div></div>
      <div class="metric"><div class="metric-label">活跃切片</div><div id="activeChunkCount" class="metric-value">-</div></div>
    </div>
    <div id="qualityStrip" class="quality-strip"></div>
    <div class="layout">
      <div style="display:grid; gap:14px;">
        <section>
          <h2>知识来源</h2>
          <div id="sourceList" class="source-list"></div>
        </section>
        <section>
          <h2>类型分布</h2>
          <div id="typeList" class="type-list"></div>
        </section>
      </div>
      <section>
        <h2>RAG 文档</h2>
        <div class="upload-row">
          <input id="uploadFile" type="file" accept=".txt,.md,.markdown,.docx,.pdf,text/plain,text/markdown,application/pdf,application/vnd.openxmlformats-officedocument.wordprocessingml.document" />
          <select id="uploadKnowledgeType">
            <option value="career_knowledge">求职方法论</option>
            <option value="resume_template">简历模板</option>
            <option value="interview_experience">面试题库/面经</option>
            <option value="skill_knowledge">技能知识</option>
            <option value="industry_knowledge">行业知识</option>
          </select>
          <button onclick="uploadDocument()">上传文档</button>
        </div>
        <div class="toolbar">
          <select id="knowledgeType" onchange="loadDocuments()"><option value="">全部类型</option></select>
          <input id="query" placeholder="搜索 RAG、简历、面试、校招、offer..." onkeydown="if(event.key==='Enter') loadDocuments()" />
          <button onclick="loadDocuments()">搜索</button>
          <button onclick="clearSearch()">清空</button>
        </div>
        <div id="documentPanel" class="table-wrap"></div>
      </section>
    </div>
    <div id="drawerBackdrop" class="drawer-backdrop" onclick="closeDrawer(event)">
      <aside class="drawer" onclick="event.stopPropagation()">
        <div class="drawer-head">
          <div>
            <h2 id="drawerTitle">RAG 文档</h2>
            <div id="drawerSub" class="muted"></div>
          </div>
          <button onclick="closeDrawer()">关闭</button>
        </div>
        <div class="form-grid">
          <label class="field full">标题<input id="docTitle" /></label>
          <label class="field">知识类型<select id="docKnowledgeType"></select></label>
          <label class="field">文档类型<input id="docDocumentType" placeholder="uploaded / methodology / research_summary" /></label>
          <label class="field">来源名称<input id="docSourceName" /></label>
          <label class="field">来源 URL<input id="docSourceUrl" /></label>
          <label class="field">来源标签<input id="docSourceLabel" /></label>
          <label class="field">质量分<input id="docQualityScore" type="number" min="0" max="1" step="0.01" /></label>
          <label class="field full">摘要<textarea id="docSummary" style="min-height:84px;"></textarea></label>
          <label class="field full">内容<textarea id="docContent"></textarea></label>
        </div>
        <div class="drawer-actions">
          <button id="deleteDocBtn" class="danger" onclick="deleteCurrentDocument()">删除</button>
          <button class="primary" onclick="saveDocument()">保存并重建切片</button>
        </div>
        <section style="margin-top:16px;">
          <h3>当前切片</h3>
          <div id="docChunks" class="chunk-list"></div>
        </section>
      </aside>
    </div>
  </main>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    let selectedSourceId = "";
    let currentDocumentId = null;
    let availableTypes = [];
    const typeLabels = {
      career_knowledge: "求职方法论",
      resume_template: "简历模板",
      interview_experience: "面试题库/面经",
      skill_knowledge: "技能知识",
      industry_knowledge: "行业知识",
      recruiting_timeline: "校招时间线",
      company: "公司研究"
    };
    function esc(value){return String(value ?? "").replace(/[&<>"']/g, ch => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[ch]));}
    function labelType(type){return typeLabels[type] || type || "-";}
    function setNotice(text, isError=false){const el=document.getElementById("notice");el.textContent=text||"";el.className=`notice${isError?" error":""}`;el.style.display=text?"block":"none";}
    function toggleTheme(){const next=document.documentElement.dataset.theme==="dark"?"light":"dark";document.documentElement.dataset.theme=next;try{localStorage.setItem("jobpal-dashboard-theme",next);}catch{}}
    function qualityShort(score){
      const value = Number(score || 0);
      if(value >= .89) return "公开来源";
      if(value >= .81) return "内部种子";
      if(value >= .75) return "人工编辑";
      if(value >= .70) return "用户上传";
      return "低置信";
    }
    async function seedKnowledge(){
      const btn=document.getElementById("seedBtn");
      btn.disabled=true;
      setNotice("正在初始化默认知识库...");
      try{
        const res=await fetch("/api/admin/scraper/dashboard/rag/knowledge/seed",{method:"POST",cache:"no-store"});
        const data=await res.json();
        if(!res.ok||data.error){setNotice(data.error||"初始化失败",true);return;}
        setNotice(`已初始化：${fmt.format(data.chunks_created||0)} 个新切片，${fmt.format(data.chunks_updated||0)} 个切片已更新。`);
        await loadAll();
      }catch(err){setNotice(String(err),true);}
      finally{btn.disabled=false;}
    }
    async function loadSummary(){
      const res=await fetch("/api/admin/scraper/dashboard/rag/knowledge/summary",{cache:"no-store"});
      const data=await res.json();
      if(!res.ok||data.error){setNotice(data.error||"摘要加载失败",true);return null;}
      document.getElementById("sourceCount").textContent=fmt.format(data.sources||0);
      document.getElementById("docCount").textContent=fmt.format(data.documents||0);
      document.getElementById("chunkCount").textContent=fmt.format(data.chunks||0);
      document.getElementById("activeChunkCount").textContent=fmt.format(data.active_chunks||0);
      renderSources(data.by_source||[]);
      renderTypes(data.by_type||{});
      populateTypes(data.by_type||{});
      renderQuality(data.quality_score_rubric||{});
      if(!data.tables_ready){setNotice("知识库表还没有创建，请先运行迁移或启动后端自动建表。",true);}
      else if(!(data.chunks||0)){setNotice("当前还没有知识切片，可以点击初始化默认库。");}
      else {setNotice("");}
      return data;
    }
    function renderQuality(rubric){
      const labels={"0.90":"公开可信来源","0.82":"内部种子","0.76":"人工编辑","0.72":"用户上传"};
      const entries=Object.entries(rubric);
      document.getElementById("qualityStrip").innerHTML=entries.map(([score,text])=>`
        <span class="pill" title="${esc(text)}">质量 ${esc(score)} · ${esc(labels[score]||"自定义")}</span>
      `).join("");
    }
    function renderSources(items){
      const box=document.getElementById("sourceList");
      if(!items.length){box.innerHTML='<div class="empty">暂无知识来源</div>';return;}
      box.innerHTML=items.map(item=>`
        <div class="source-item ${selectedSourceId===item.id?"active":""}" data-id="${esc(item.id)}" onclick="selectSource(this.dataset.id)">
          <div class="source-title"><span>${esc(item.name)}</span><span class="pill ok">${fmt.format(item.chunk_count||0)} 切片</span></div>
          <div class="muted" style="margin-top:6px;">${esc(item.description||"")}</div>
          <div style="margin-top:8px; display:flex; gap:6px; flex-wrap:wrap;">
            <span class="pill">${esc(item.category)}</span>
            <span class="pill">${esc(item.visibility)}</span>
            <span class="pill">${esc(item.status)}</span>
          </div>
        </div>`).join("");
    }
    function renderTypes(byType){
      const entries=Object.entries(byType).sort((a,b)=>b[1]-a[1]);
      const box=document.getElementById("typeList");
      if(!entries.length){box.innerHTML='<div class="empty">暂无类型分布</div>';return;}
      box.innerHTML=entries.map(([type,count])=>`
        <div class="type-item">
          <div class="type-title"><span>${esc(labelType(type))}</span><button data-type="${esc(type)}" onclick="selectType(this.dataset.type)">${fmt.format(count)}</button></div>
          <div class="muted" style="margin-top:6px;">${esc(type)}</div>
        </div>`).join("");
    }
    function populateTypes(byType){
      const select=document.getElementById("knowledgeType");
      const current=select.value;
      availableTypes=Array.from(new Set(Object.keys(typeLabels).concat(Object.keys(byType||{})))).sort();
      const options=['<option value="">全部类型</option>'].concat(availableTypes.map(type=>`<option value="${esc(type)}">${esc(labelType(type))} (${esc(type)})</option>`));
      select.innerHTML=options.join("");
      select.value=current;
      populateDocKnowledgeTypes();
    }
    function populateDocKnowledgeTypes(value){
      const select=document.getElementById("docKnowledgeType");
      if(!select) return;
      const current=value||select.value||document.getElementById("knowledgeType")?.value||"career_knowledge";
      select.innerHTML=availableTypes.map(type=>`<option value="${esc(type)}">${esc(labelType(type))} (${esc(type)})</option>`).join("");
      select.value=current;
    }
    function selectType(type){document.getElementById("knowledgeType").value=type;loadDocuments();}
    function selectSource(sourceId){selectedSourceId=selectedSourceId===sourceId?"":sourceId;loadAll();}
    function clearSearch(){document.getElementById("query").value="";document.getElementById("knowledgeType").value="";selectedSourceId="";loadAll();}
    async function loadDocuments(){
      const params=new URLSearchParams();
      const type=document.getElementById("knowledgeType").value;
      const q=document.getElementById("query").value.trim();
      if(type)params.set("knowledge_type",type);
      if(selectedSourceId)params.set("source_id",selectedSourceId);
      if(q)params.set("q",q);
      params.set("limit","200");
      const res=await fetch(`/api/admin/scraper/dashboard/rag/knowledge/documents?${params.toString()}`,{cache:"no-store"});
      const data=await res.json();
      if(!res.ok||data.error){setNotice(data.error||"文档加载失败",true);return;}
      renderDocuments(data.items||[]);
    }
    function renderDocuments(items){
      const box=document.getElementById("documentPanel");
      if(!items.length){box.className="";box.innerHTML='<div class="empty">没有匹配的 RAG 文档</div>';return;}
      box.className="table-wrap";
      box.innerHTML=`<table><thead><tr><th>类型</th><th>文档</th><th>摘要</th><th>来源</th><th>状态</th><th>操作</th></tr></thead><tbody>${items.map(item=>{
        const sourceName=item.source?.name||item.source_label||item.source_id||"";
        const sourceUrl=item.source_url||item.source?.source_url||item.source?.source_uri||"";
        const sourceHtml=sourceUrl?`<a href="${esc(sourceUrl)}" target="_blank" rel="noreferrer" onclick="event.stopPropagation()">${esc(item.source_label||sourceName)}</a>`:esc(sourceName);
        return `<tr class="clickable" data-id="${esc(item.id)}" onclick="openDocument(this.dataset.id)">
          <td><span class="pill">${esc(labelType(item.knowledge_type))}</span><div style="margin-top:6px;"><span class="pill">${esc(item.document_type)}</span></div></td>
          <td><strong>${esc(item.title)}</strong><div class="muted">${esc(item.id)}</div></td>
          <td class="content">${esc(item.summary||"")}</td>
          <td>${sourceHtml}<div class="muted">${esc(item.source_id||"")}</div></td>
          <td><span class="pill ok">${esc(item.review_status)}</span><div class="muted">${fmt.format(item.chunk_count||0)} 切片 · 质量 ${Number(item.quality_score||0).toFixed(2)} ${qualityShort(item.quality_score)}</div></td>
          <td><div class="row-actions"><button data-id="${esc(item.id)}" onclick="event.stopPropagation();openDocument(this.dataset.id)">打开</button></div></td>
        </tr>`;
      }).join("")}</tbody></table>`;
    }
    async function openDocument(documentId){
      setNotice("");
      const res=await fetch(`/api/admin/scraper/dashboard/rag/knowledge/documents/${encodeURIComponent(documentId)}`,{cache:"no-store"});
      const data=await res.json();
      if(!res.ok||data.error){setNotice(data.error||"文档打开失败",true);return;}
      currentDocumentId=data.document.id;
      fillDocumentForm(data.document);
      renderDocumentChunks(data.chunks||[]);
      document.getElementById("drawerBackdrop").classList.add("open");
    }
    function fillDocumentForm(doc){
      document.getElementById("drawerTitle").textContent=doc.id?"编辑 RAG 文档":"新建 RAG 文档";
      document.getElementById("drawerSub").textContent=doc.id||"";
      document.getElementById("docTitle").value=doc.title||"";
      populateDocKnowledgeTypes(doc.knowledge_type||"career_knowledge");
      document.getElementById("docDocumentType").value=doc.document_type||"uploaded";
      document.getElementById("docSourceName").value=doc.source?.name||"";
      document.getElementById("docSourceUrl").value=doc.source_url||doc.source?.source_uri||"";
      document.getElementById("docSourceLabel").value=doc.source_label||doc.source?.name||"";
      document.getElementById("docQualityScore").value=Number(doc.quality_score ?? .72).toFixed(2);
      document.getElementById("docSummary").value=doc.summary||"";
      document.getElementById("docContent").value=doc.content||"";
      document.getElementById("deleteDocBtn").style.display=doc.id?"inline-flex":"none";
    }
    function renderDocumentChunks(chunks){
      const box=document.getElementById("docChunks");
      if(!chunks.length){box.innerHTML='<div class="empty">保存后会自动生成可检索切片</div>';return;}
      box.innerHTML=chunks.map(chunk=>`
        <div class="chunk-item">
          <strong>${esc(chunk.title)}</strong>
          <div class="muted" style="margin:4px 0;">${esc(chunk.id)} · 质量 ${Number(chunk.quality_score||0).toFixed(2)}</div>
          <div>${esc(chunk.content)}</div>
        </div>`).join("");
    }
    function newDocument(){
      currentDocumentId=null;
      fillDocumentForm({
        title:"",
        knowledge_type:document.getElementById("knowledgeType").value||"career_knowledge",
        document_type:"uploaded",
        source:{name:"JobPal 用户上传知识库"},
        source_label:"",
        source_url:"",
        quality_score:.72,
        summary:"",
        content:""
      });
      renderDocumentChunks([]);
      document.getElementById("drawerBackdrop").classList.add("open");
    }
    function closeDrawer(event){
      if(event&&event.target!==document.getElementById("drawerBackdrop")) return;
      document.getElementById("drawerBackdrop").classList.remove("open");
    }
    function documentPayload(){
      const score=Number(document.getElementById("docQualityScore").value);
      return {
        title:document.getElementById("docTitle").value.trim(),
        knowledge_type:document.getElementById("docKnowledgeType").value,
        document_type:document.getElementById("docDocumentType").value.trim()||"uploaded",
        source_name:document.getElementById("docSourceName").value.trim()||undefined,
        source_url:document.getElementById("docSourceUrl").value.trim()||undefined,
        source_label:document.getElementById("docSourceLabel").value.trim()||undefined,
        quality_score:Number.isFinite(score)?score:undefined,
        summary:document.getElementById("docSummary").value.trim()||undefined,
        content:document.getElementById("docContent").value.trim(),
        visibility:"internal",
        review_status:"approved"
      };
    }
    async function saveDocument(){
      const payload=documentPayload();
      if(!payload.title||!payload.content){setNotice("标题和内容都需要填写。",true);return;}
      const url=currentDocumentId
        ? `/api/admin/scraper/dashboard/rag/knowledge/documents/${encodeURIComponent(currentDocumentId)}`
        : "/api/admin/scraper/dashboard/rag/knowledge/documents";
      const res=await fetch(url,{method:currentDocumentId?"PUT":"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(payload)});
      const data=await res.json();
      if(!res.ok||data.error||data.ok===false){setNotice(data.error||"保存失败",true);return;}
      currentDocumentId=data.document.id;
      fillDocumentForm(data.document);
      renderDocumentChunks(data.chunks||[]);
      setNotice("文档已保存，切片已重建。");
      await loadAll();
    }
    async function deleteCurrentDocument(){
      if(!currentDocumentId) return;
      if(!confirm("确定删除这个 RAG 文档和它的所有切片吗？")) return;
      const res=await fetch(`/api/admin/scraper/dashboard/rag/knowledge/documents/${encodeURIComponent(currentDocumentId)}`,{method:"DELETE"});
      const data=await res.json();
      if(!res.ok||data.error||data.ok===false){setNotice(data.error||"删除失败",true);return;}
      currentDocumentId=null;
      closeDrawer();
      setNotice("文档已删除。");
      await loadAll();
    }
    async function uploadDocument(){
      const input=document.getElementById("uploadFile");
      const file=input.files&&input.files[0];
      if(!file){setNotice("请先选择要上传的文档。",true);return;}
      const params=new URLSearchParams();
      params.set("knowledge_type",document.getElementById("uploadKnowledgeType").value||"career_knowledge");
      params.set("document_type","uploaded");
      const form=new FormData();
      form.append("file",file);
      const res=await fetch(`/api/admin/scraper/dashboard/rag/knowledge/upload?${params.toString()}`,{method:"POST",body:form});
      const data=await res.json();
      if(!res.ok||data.error||data.ok===false){setNotice(data.error||"上传失败",true);return;}
      input.value="";
      setNotice("上传完成，已生成 RAG 切片。");
      await loadAll();
      await openDocument(data.document.id);
    }
    async function loadAll(){await loadSummary();await loadDocuments();}
    loadAll();
  </script>
</body>
</html>"""


JOBS_ADMIN_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 职位信息看板</title>
  <style>
    :root { color-scheme: light; --bg:#f5f7fb; --surface:#fff; --soft:#f8fafc; --text:#18202d; --muted:#667085; --border:#dfe5ef; --blue:#0b63ce; --green:#0f7a43; --amber:#9a6700; --red:#b42318; --input:#fff; }
    :root[data-theme="dark"] { color-scheme: dark; --bg:#0b111c; --surface:#111827; --soft:#0f172a; --text:#e5edf7; --muted:#97a6ba; --border:#253247; --blue:#86b7ff; --green:#6ee7a5; --amber:#facc15; --red:#fb7185; --input:#0f172a; }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    button,input,select,textarea { font:inherit; }
    button { cursor:pointer; }
    .topbar { position:sticky; top:0; z-index:20; border-bottom:1px solid var(--border); background:color-mix(in srgb,var(--surface) 92%,transparent); backdrop-filter:blur(14px); }
    .topbar-inner { width:min(1440px,calc(100% - 32px)); min-height:66px; margin:0 auto; display:flex; align-items:center; justify-content:space-between; gap:18px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { color:var(--blue); font-weight:850; font-size:26px; white-space:nowrap; }
    .main-nav { display:flex; align-items:center; gap:18px; flex-wrap:wrap; }
    .nav { color:var(--muted); font-weight:700; padding:22px 0 20px; border-bottom:2px solid transparent; white-space:nowrap; }
    .nav.active { color:var(--text); border-color:var(--blue); }
    main { width:min(1440px,calc(100% - 32px)); margin:0 auto; padding:22px 0 48px; }
    .page-head { display:flex; justify-content:space-between; align-items:end; gap:16px; padding:8px 0 18px; border-bottom:1px solid var(--border); }
    h1 { margin:0; font-size:30px; line-height:1.18; letter-spacing:0; }
    .muted { color:var(--muted); }
    .small { font-size:12px; }
    .toolbar { display:grid; grid-template-columns:2fr repeat(5,minmax(120px,1fr)) auto; gap:10px; margin:18px 0 12px; align-items:center; }
    input,select,textarea { width:100%; min-height:38px; border:1px solid var(--border); border-radius:8px; background:var(--input); color:var(--text); padding:8px 10px; }
    textarea { min-height:96px; resize:vertical; }
    button.primary { min-height:38px; border:1px solid var(--blue); border-radius:8px; background:var(--blue); color:#fff; font-weight:800; padding:0 14px; }
    button.secondary { min-height:36px; border:1px solid var(--border); border-radius:8px; background:var(--surface); color:var(--text); padding:0 12px; }
    .metrics { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-top:18px; }
    .metric,.panel { border:1px solid var(--border); border-radius:8px; background:var(--surface); padding:14px; }
    .metric strong { display:block; margin-top:5px; font-size:26px; line-height:1.1; }
    .table-wrap { overflow:auto; border:1px solid var(--border); border-radius:8px; background:var(--surface); }
    table { width:100%; border-collapse:collapse; min-width:1080px; }
    th,td { padding:10px 12px; border-bottom:1px solid var(--border); text-align:left; vertical-align:top; }
    th { color:var(--muted); font-size:12px; background:var(--soft); position:sticky; top:0; z-index:1; }
    tr:hover td { background:color-mix(in srgb,var(--blue) 7%,transparent); }
    .badge { display:inline-flex; align-items:center; min-height:22px; border-radius:999px; padding:2px 8px; background:var(--soft); color:var(--muted); font-size:12px; font-weight:750; }
    .badge.ok { color:var(--green); }
    .badge.bad { color:var(--red); }
    .drawer-backdrop { position:fixed; inset:0; z-index:40; display:none; background:rgba(15,23,42,.42); }
    .drawer-backdrop.open { display:block; }
    .drawer { position:absolute; top:0; right:0; width:min(760px,100%); height:100%; overflow:auto; background:var(--surface); border-left:1px solid var(--border); padding:18px; }
    .drawer-head { display:flex; justify-content:space-between; align-items:start; gap:12px; margin-bottom:14px; }
    .form-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:12px; }
    .field.full { grid-column:1 / -1; }
    label { display:grid; gap:6px; color:var(--muted); font-size:12px; font-weight:760; }
    label span { color:var(--muted); }
    .checks { display:flex; gap:14px; flex-wrap:wrap; align-items:center; }
    .checks label { display:flex; grid-template-columns:none; align-items:center; gap:8px; font-size:13px; color:var(--text); }
    .checks input { width:auto; min-height:auto; }
    .notice { min-height:20px; color:var(--muted); }
    @media (max-width:980px) { .toolbar,.metrics,.form-grid { grid-template-columns:1fr; } .page-head { display:block; } }
  </style>
  <script>
    (function(){try{const saved=localStorage.getItem("jobpal-dashboard-theme");const dark=window.matchMedia&&window.matchMedia("(prefers-color-scheme: dark)").matches;document.documentElement.dataset.theme=saved||(dark?"dark":"light");}catch{document.documentElement.dataset.theme="light";}})();
  </script>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <a class="logo" href="/">JobPal</a>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav active" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <button class="secondary" onclick="toggleTheme()">黑色模式</button>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>职位信息看板</h1>
        <div class="muted">直接编辑数据库中的职位标题、公司、薪资、JD、投递链接和上下架状态。</div>
      </div>
      <div id="status" class="notice">加载中</div>
    </div>
    <div class="metrics">
      <div class="metric"><span class="muted small">当前结果</span><strong id="metricTotal">-</strong></div>
      <div class="metric"><span class="muted small">本页职位</span><strong id="metricPage">-</strong></div>
      <div class="metric"><span class="muted small">当前筛选</span><strong id="metricFilter">全部</strong></div>
      <div class="metric"><span class="muted small">偏移量</span><strong id="metricOffset">0</strong></div>
    </div>
    <div class="toolbar">
      <input id="keyword" type="search" placeholder="搜索职位、公司、技能、JD" onkeydown="submitSearch(event)">
      <select id="company"></select>
      <select id="source"></select>
      <select id="city"></select>
      <select id="active"><option value="">全部状态</option><option value="true">仅上架</option><option value="false">仅下架</option></select>
      <select id="sort"><option value="newest">最新入库</option><option value="salary_desc">薪资最高</option><option value="company">公司 A-Z</option><option value="quality">搜索质量</option></select>
      <button class="primary" onclick="searchJobs(0)">搜索</button>
    </div>
    <div class="table-wrap">
      <table>
        <thead><tr><th>ID</th><th>职位</th><th>公司</th><th>城市</th><th>薪资</th><th>来源</th><th>状态</th><th>入库</th><th>操作</th></tr></thead>
        <tbody id="jobRows"><tr><td colspan="9">加载中</td></tr></tbody>
      </table>
    </div>
    <div style="display:flex;justify-content:space-between;align-items:center;margin-top:12px;gap:12px;">
      <button class="secondary" onclick="page(-1)">上一页</button>
      <span id="pageText" class="muted small"></span>
      <button class="secondary" onclick="page(1)">下一页</button>
    </div>
  </main>
  <div id="drawerBackdrop" class="drawer-backdrop" onclick="closeDrawer(event)">
    <aside class="drawer" onclick="event.stopPropagation()">
      <div class="drawer-head">
        <div><h2 id="drawerTitle" style="margin:0;">编辑职位</h2><div id="drawerSub" class="muted small"></div></div>
        <button class="secondary" onclick="closeDrawer()">关闭</button>
      </div>
      <div id="jobForm" class="form-grid"></div>
      <div class="checks" style="margin-top:12px;">
        <label><input id="field_is_remote" type="checkbox"> 远程</label>
        <label><input id="field_is_active" type="checkbox"> 上架</label>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;margin-top:16px;gap:12px;">
        <span id="saveStatus" class="notice"></span>
        <button class="primary" onclick="saveJob()">保存职位</button>
      </div>
    </aside>
  </div>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    const limit = 50;
    let offset = 0;
    let currentJob = null;
    const textFields = [
      ["title","职位名称"],["company","公司名称"],["city","城市，多个用逗号分隔"],["salary_min","最低月薪"],["salary_max","最高月薪"],["salary_raw","原始薪资"],
      ["source","来源"],["url","原职位链接"],["application_url","官方投递链接"],["company_size","公司规模"],["company_industry","公司行业"],["experience_required","经验要求"],
      ["education_required","学历要求"],["job_type","工作类型"],["tags","标签"],["skills","技能"],["publisher_name","发布者"],["contact_email","邮箱"],["contact_phone","电话"],["contact_wechat","微信"],
      ["company_address","公司地址"]
    ];
    const areaFields = [["description","职位描述"],["job_responsibilities","岗位职责"],["job_requirements","任职要求"],["benefits","福利待遇"],["company_intro","公司简介"],["inactive_reason","下架原因"]];
    function esc(v){return String(v ?? "").replace(/[&<>"']/g,m=>({"&":"&amp;","<":"&lt;",">":"&gt;","\"":"&quot;","'":"&#39;"}[m]));}
    function dateText(v){return v ? new Date(v).toLocaleString("zh-CN",{hour12:false}) : "-";}
    function salary(job){if(job.salary_raw)return job.salary_raw;if(job.salary_min||job.salary_max)return `${job.salary_min||"-"}-${job.salary_max||"-"}`;return "-";}
    function setStatus(text,isError=false){const el=document.getElementById("status");el.textContent=text;el.style.color=isError?"var(--red)":"var(--muted)";}
    function toggleTheme(){const next=document.documentElement.dataset.theme==="dark"?"light":"dark";document.documentElement.dataset.theme=next;localStorage.setItem("jobpal-dashboard-theme",next);}
    function optionList(items,label){return `<option value="">${label}</option>`+(items||[]).map(v=>`<option value="${esc(v)}">${esc(v)}</option>`).join("");}
    async function loadFilters(){const res=await fetch("/api/admin/scraper/dashboard/jobs/filters",{cache:"no-store"});const data=await res.json();document.getElementById("company").innerHTML=optionList(data.companies,"全部公司");document.getElementById("source").innerHTML=optionList(data.sources,"全部来源");document.getElementById("city").innerHTML=optionList(data.cities,"全部城市");}
    function params(){const p=new URLSearchParams({limit,offset});const keyword=document.getElementById("keyword").value.trim();const company=document.getElementById("company").value;const source=document.getElementById("source").value;const city=document.getElementById("city").value;const active=document.getElementById("active").value;const sort=document.getElementById("sort").value;if(keyword)p.set("q",keyword);if(company)p.set("company",company);if(source)p.set("source",source);if(city)p.set("city",city);if(active)p.set("is_active",active);if(sort)p.set("sort",sort);return p;}
    async function searchJobs(nextOffset=0){offset=Math.max(0,nextOffset);setStatus("读取职位中");const p=params();p.set("offset",offset);const res=await fetch(`/api/admin/scraper/dashboard/jobs/data?${p.toString()}`,{cache:"no-store"});const data=await res.json();if(!res.ok||data.error){setStatus(data.error||"加载失败",true);return;}const items=data.items||[];renderRows(items,data.total);setStatus(`已读取 ${fmt.format(items.length)} 条`);}
    function renderRows(items,total){document.getElementById("metricTotal").textContent=fmt.format(total||0);document.getElementById("metricPage").textContent=fmt.format(items.length);document.getElementById("metricOffset").textContent=fmt.format(offset);document.getElementById("metricFilter").textContent=document.getElementById("keyword").value.trim()||"全部";document.getElementById("pageText").textContent=`${fmt.format(offset+1)} - ${fmt.format(offset+items.length)} / ${fmt.format(total||0)}`;document.getElementById("jobRows").innerHTML=items.length?items.map(job=>`<tr><td>${job.id}</td><td><strong>${esc(job.title)}</strong><div class="muted small">${esc(job.experience_required||"-")} · ${esc(job.education_required||"-")}</div></td><td>${esc(job.company||"-")}</td><td>${esc(job.city||"-")}</td><td>${esc(salary(job))}</td><td><span class="badge">${esc(job.source||"-")}</span></td><td>${job.is_active?'<span class="badge ok">上架</span>':'<span class="badge bad">下架</span>'}</td><td>${dateText(job.created_at)}</td><td><button class="secondary" onclick="openJob(${job.id})">编辑</button></td></tr>`).join(""):'<tr><td colspan="9">没有匹配职位</td></tr>';}
    function page(dir){searchJobs(offset + dir*limit);}
    function submitSearch(event){if(event.key==="Enter")searchJobs(0);}
    function renderForm(job){document.getElementById("drawerTitle").textContent=job.title||"编辑职位";document.getElementById("drawerSub").textContent=`ID ${job.id} · ${job.company||""}`;const inputs=textFields.map(([key,label])=>`<label><span>${label}</span><input id="field_${key}" value="${esc(Array.isArray(job[key])?job[key].join('，'):(key==='city'?job.city:job[key])||"")}"></label>`);const areas=areaFields.map(([key,label])=>`<label class="field full"><span>${label}</span><textarea id="field_${key}">${esc(job[key]||"")}</textarea></label>`);document.getElementById("jobForm").innerHTML=[...inputs,...areas].join("");document.getElementById("field_is_remote").checked=!!job.is_remote;document.getElementById("field_is_active").checked=!!job.is_active;}
    async function openJob(id){document.getElementById("drawerBackdrop").classList.add("open");document.getElementById("jobForm").innerHTML="加载中";const res=await fetch(`/api/admin/scraper/dashboard/jobs/${id}/detail`,{cache:"no-store"});const data=await res.json();if(!res.ok||data.error){document.getElementById("jobForm").innerHTML=`<div style="color:var(--red)">${esc(data.error||"加载失败")}</div>`;return;}currentJob=data.job;renderForm(currentJob);}
    function closeDrawer(event){if(event&&event.target.id!=="drawerBackdrop")return;document.getElementById("drawerBackdrop").classList.remove("open");currentJob=null;}
    async function saveJob(){if(!currentJob)return;const payload={};[...textFields,...areaFields].forEach(([key])=>{const el=document.getElementById(`field_${key}`);if(el)payload[key]=el.value;});payload.is_remote=document.getElementById("field_is_remote").checked;payload.is_active=document.getElementById("field_is_active").checked;document.getElementById("saveStatus").textContent="保存中";const res=await fetch(`/api/admin/scraper/dashboard/jobs/${currentJob.id}`,{method:"PUT",headers:{"Content-Type":"application/json"},body:JSON.stringify(payload)});const data=await res.json();if(!res.ok||data.error){document.getElementById("saveStatus").textContent=data.error||"保存失败";document.getElementById("saveStatus").style.color="var(--red)";return;}currentJob=data.job;document.getElementById("saveStatus").style.color="var(--green)";document.getElementById("saveStatus").textContent="已保存";renderForm(currentJob);searchJobs(offset);}
    loadFilters().then(()=>searchJobs(0)).catch(err=>setStatus(err.message,true));
  </script>
</body>
</html>"""


COMPANIES_ADMIN_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 公司信息看板</title>
  <style>
    :root { color-scheme: light; --bg:#f5f7fb; --surface:#fff; --soft:#f8fafc; --text:#18202d; --muted:#667085; --border:#dfe5ef; --blue:#0b63ce; --green:#0f7a43; --amber:#9a6700; --red:#b42318; --input:#fff; }
    :root[data-theme="dark"] { color-scheme: dark; --bg:#0b111c; --surface:#111827; --soft:#0f172a; --text:#e5edf7; --muted:#97a6ba; --border:#253247; --blue:#86b7ff; --green:#6ee7a5; --amber:#facc15; --red:#fb7185; --input:#0f172a; }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    button,input,select,textarea { font:inherit; }
    button { cursor:pointer; }
    .topbar { position:sticky; top:0; z-index:20; border-bottom:1px solid var(--border); background:color-mix(in srgb,var(--surface) 92%,transparent); backdrop-filter:blur(14px); }
    .topbar-inner { width:min(1440px,calc(100% - 32px)); min-height:66px; margin:0 auto; display:flex; align-items:center; justify-content:space-between; gap:18px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { color:var(--blue); font-weight:850; font-size:26px; white-space:nowrap; }
    .main-nav { display:flex; align-items:center; gap:18px; flex-wrap:wrap; }
    .nav { color:var(--muted); font-weight:700; padding:22px 0 20px; border-bottom:2px solid transparent; white-space:nowrap; }
    .nav.active { color:var(--text); border-color:var(--blue); }
    main { width:min(1440px,calc(100% - 32px)); margin:0 auto; padding:22px 0 48px; }
    .page-head { display:flex; justify-content:space-between; align-items:end; gap:16px; padding:8px 0 18px; border-bottom:1px solid var(--border); }
    h1 { margin:0; font-size:30px; line-height:1.18; letter-spacing:0; }
    .muted { color:var(--muted); }
    .small { font-size:12px; }
    .toolbar { display:grid; grid-template-columns:2fr minmax(150px,1fr) minmax(150px,1fr) auto; gap:10px; margin:18px 0 12px; align-items:center; }
    input,select,textarea { width:100%; min-height:38px; border:1px solid var(--border); border-radius:8px; background:var(--input); color:var(--text); padding:8px 10px; }
    textarea { min-height:120px; resize:vertical; }
    button.primary { min-height:38px; border:1px solid var(--blue); border-radius:8px; background:var(--blue); color:#fff; font-weight:800; padding:0 14px; }
    button.secondary { min-height:36px; border:1px solid var(--border); border-radius:8px; background:var(--surface); color:var(--text); padding:0 12px; }
    .metrics { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:12px; margin-top:18px; }
    .metric,.card,.panel { border:1px solid var(--border); border-radius:8px; background:var(--surface); padding:14px; }
    .metric strong { display:block; margin-top:5px; font-size:26px; line-height:1.1; }
    .company-grid { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; }
    .card { text-align:left; cursor:pointer; display:grid; gap:8px; min-height:150px; }
    .card:hover,.card.active { border-color:var(--blue); background:color-mix(in srgb,var(--blue) 7%,var(--surface)); }
    .card-head { display:grid; grid-template-columns:42px minmax(0,1fr); gap:10px; align-items:center; }
    .avatar { width:42px; height:42px; border-radius:8px; border:1px solid var(--border); background:var(--soft); display:grid; place-items:center; overflow:hidden; color:var(--blue); font-weight:850; }
    .avatar img { width:100%; height:100%; object-fit:contain; background:#fff; }
    .card strong { overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
    .badge { display:inline-flex; align-items:center; min-height:22px; border-radius:999px; padding:2px 8px; background:var(--soft); color:var(--muted); font-size:12px; font-weight:750; }
    .badge.ok { color:var(--green); }
    .drawer-backdrop { position:fixed; inset:0; z-index:40; display:none; background:rgba(15,23,42,.42); }
    .drawer-backdrop.open { display:block; }
    .drawer { position:absolute; top:0; right:0; width:min(780px,100%); height:100%; overflow:auto; background:var(--surface); border-left:1px solid var(--border); padding:18px; }
    .drawer-head { display:flex; justify-content:space-between; align-items:start; gap:12px; margin-bottom:14px; }
    .profile-top { display:grid; grid-template-columns:160px minmax(0,1fr); gap:14px; margin-bottom:14px; }
    .preview { min-height:140px; border:1px solid var(--border); border-radius:8px; background:var(--soft); display:grid; place-items:center; overflow:hidden; color:var(--blue); font-size:44px; font-weight:850; }
    .preview img { width:100%; height:100%; object-fit:contain; background:#fff; }
    .form-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:12px; }
    .field.full { grid-column:1 / -1; }
    label { display:grid; gap:6px; color:var(--muted); font-size:12px; font-weight:760; }
    .checks { display:flex; gap:14px; flex-wrap:wrap; align-items:center; }
    .checks label { display:flex; grid-template-columns:none; align-items:center; gap:8px; font-size:13px; color:var(--text); }
    .checks input { width:auto; min-height:auto; }
    .sample-jobs { display:grid; gap:8px; margin-top:12px; }
    .sample-job { border:1px solid var(--border); border-radius:8px; padding:10px; background:var(--soft); }
    .notice { min-height:20px; color:var(--muted); }
    @media (max-width:1100px) { .company-grid { grid-template-columns:repeat(2,minmax(0,1fr)); } }
    @media (max-width:760px) { .toolbar,.metrics,.company-grid,.form-grid,.profile-top { grid-template-columns:1fr; } .page-head { display:block; } }
  </style>
  <script>
    (function(){try{const saved=localStorage.getItem("jobpal-dashboard-theme");const dark=window.matchMedia&&window.matchMedia("(prefers-color-scheme: dark)").matches;document.documentElement.dataset.theme=saved||(dark?"dark":"light");}catch{document.documentElement.dataset.theme="light";}})();
  </script>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <a class="logo" href="/">JobPal</a>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav active" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <button class="secondary" onclick="toggleTheme()">黑色模式</button>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>公司信息看板</h1>
        <div class="muted">编辑公司画像、简介、分类和图片，并可同步公司名称/行业/规模到职位。</div>
      </div>
      <div id="status" class="notice">加载中</div>
    </div>
    <div class="metrics">
      <div class="metric"><span class="muted small">公司总量</span><strong id="metricAll">-</strong></div>
      <div class="metric"><span class="muted small">有活跃职位</span><strong id="metricActive">-</strong></div>
      <div class="metric"><span class="muted small">已有画像</span><strong id="metricProfiles">-</strong></div>
    </div>
    <div class="toolbar">
      <input id="keyword" type="search" placeholder="搜索公司名称、ID、简介" onkeydown="submitSearch(event)">
      <select id="category"></select>
      <select id="profileStatus"></select>
      <button class="primary" onclick="loadCompanies(0)">搜索</button>
    </div>
    <div id="companyGrid" class="company-grid"></div>
    <div style="display:flex;justify-content:space-between;align-items:center;margin-top:12px;gap:12px;">
      <button class="secondary" onclick="page(-1)">上一页</button>
      <span id="pageText" class="muted small"></span>
      <button class="secondary" onclick="page(1)">下一页</button>
    </div>
  </main>
  <div id="drawerBackdrop" class="drawer-backdrop" onclick="closeDrawer(event)">
    <aside class="drawer" onclick="event.stopPropagation()">
      <div class="drawer-head">
        <div><h2 id="drawerTitle" style="margin:0;">编辑公司</h2><div id="drawerSub" class="muted small"></div></div>
        <button class="secondary" onclick="closeDrawer()">关闭</button>
      </div>
      <div class="profile-top">
        <div id="imagePreview" class="preview"></div>
        <div class="panel">
          <div id="jobStats" class="muted"></div>
          <div style="display:grid;grid-template-columns:1fr auto;gap:10px;margin-top:12px;">
            <input id="imageFile" type="file" accept="image/png,image/jpeg,image/webp,image/gif">
            <button class="secondary" onclick="uploadImage()">上传图片</button>
          </div>
        </div>
      </div>
      <div id="companyForm" class="form-grid"></div>
      <div class="checks" style="margin-top:12px;">
        <label><input id="field_sync_jobs" type="checkbox"> 同步公司名称/行业/规模到职位</label>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;margin-top:16px;gap:12px;">
        <span id="saveStatus" class="notice"></span>
        <button class="primary" onclick="saveCompany()">保存公司信息</button>
      </div>
      <div id="sampleJobs" class="sample-jobs"></div>
    </aside>
  </div>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    const limit = 80;
    let offset = 0;
    let currentCompany = null;
    let currentDetail = null;
    const fields = [
      ["company_name","公司名称"],["company_name_en","英文名"],["category","分类"],["title","画像标题"],["image_url","图片 URL"],["source_url","来源 URL"],
      ["source_label","来源标签"],["confidence","可信度"],["status","画像状态"],["review_status","审核状态"],["company_size","公司规模"],["company_industry","公司行业"]
    ];
    function esc(v){return String(v ?? "").replace(/[&<>"']/g,m=>({"&":"&amp;","<":"&lt;",">":"&gt;","\"":"&quot;","'":"&#39;"}[m]));}
    function dateText(v){return v ? new Date(v).toLocaleString("zh-CN",{hour12:false}) : "-";}
    function setStatus(text,isError=false){const el=document.getElementById("status");el.textContent=text;el.style.color=isError?"var(--red)":"var(--muted)";}
    function toggleTheme(){const next=document.documentElement.dataset.theme==="dark"?"light":"dark";document.documentElement.dataset.theme=next;localStorage.setItem("jobpal-dashboard-theme",next);}
    function optionList(items,label){return `<option value="">${label}</option>`+(items||[]).map(v=>`<option value="${esc(v)}">${esc(v)}</option>`).join("");}
    function params(){const p=new URLSearchParams({limit,offset});const q=document.getElementById("keyword").value.trim();const category=document.getElementById("category").value;const status=document.getElementById("profileStatus").value;if(q)p.set("q",q);if(category)p.set("category",category);if(status)p.set("status",status);return p;}
    function initial(name){return esc(String(name||"?").trim().slice(0,1)||"?");}
    function imageMarkup(url,name){return url?`<img src="${esc(url)}" alt="${esc(name||"公司图片")}" onerror="this.replaceWith(document.createTextNode('${initial(name)}'))">`:initial(name);}
    async function loadCompanies(nextOffset=0){offset=Math.max(0,nextOffset);setStatus("读取公司中");const selectedCategory=document.getElementById("category").value;const selectedStatus=document.getElementById("profileStatus").value;const p=params();p.set("offset",offset);const res=await fetch(`/api/admin/scraper/dashboard/companies/data?${p.toString()}`,{cache:"no-store"});const data=await res.json();if(!res.ok||data.error){setStatus(data.error||"加载失败",true);return;}document.getElementById("category").innerHTML=optionList(data.categories,"全部分类");document.getElementById("profileStatus").innerHTML=optionList(data.statuses,"全部画像状态");document.getElementById("category").value=selectedCategory;document.getElementById("profileStatus").value=selectedStatus;renderCompanies(data);setStatus(`已读取 ${fmt.format((data.items||[]).length)} 家`);}
    function renderCompanies(data){const items=data.items||[];document.getElementById("metricAll").textContent=fmt.format(data.stats?.all_companies||0);document.getElementById("metricActive").textContent=fmt.format(data.stats?.with_active_jobs||0);document.getElementById("metricProfiles").textContent=fmt.format(data.stats?.with_profiles||0);document.getElementById("pageText").textContent=`${fmt.format(offset+1)} - ${fmt.format(offset+items.length)} / ${fmt.format(data.total||0)}`;document.getElementById("companyGrid").innerHTML=items.length?items.map(company=>{const profile=company.profile||{};return `<button class="card" onclick='openCompany(${JSON.stringify(company.id)})'><div class="card-head"><div class="avatar">${imageMarkup(profile.image_url,company.name)}</div><div><strong title="${esc(company.name)}">${esc(company.name)}</strong><div class="muted small">${esc(company.id)}</div></div></div><div><span class="badge ${profile.status==="ok"?"ok":""}">${esc(profile.status||"pending")}</span> <span class="badge">${esc(company.display_category||"-")}</span></div><div class="muted small">活跃 ${fmt.format(company.active_jobs||0)} / 总 ${fmt.format(company.total_jobs||0)}</div><div class="muted small">${esc((profile.description||"").slice(0,52))}</div></button>`;}).join(""):'<div class="panel muted">没有匹配公司</div>';}
    function page(dir){loadCompanies(offset + dir*limit);}
    function submitSearch(event){if(event.key==="Enter")loadCompanies(0);}
    function renderDetail(data){currentDetail=data;const company=data.company||{};const profile=data.profile||{};const stats=data.job_stats||{};document.getElementById("drawerTitle").textContent=profile.company_name||company.name||"编辑公司";document.getElementById("drawerSub").textContent=`${company.id||""} · ${company.group||company.category||""}`;document.getElementById("imagePreview").innerHTML=imageMarkup(profile.image_url,profile.company_name||company.name);document.getElementById("jobStats").innerHTML=`职位 ${fmt.format(stats.total_jobs||0)} 个，活跃 ${fmt.format(stats.active_jobs||0)} 个<br>最近入库：${dateText(stats.latest_created_at)}`;const values={...profile,company_size:stats.company_size||profile.raw_payload?.company_size||"",company_industry:stats.company_industry||profile.raw_payload?.company_industry||""};const inputs=fields.map(([key,label])=>`<label><span>${label}</span><input id="field_${key}" value="${esc(values[key]||"")}"></label>`);inputs.push(`<label class="field full"><span>公司简介</span><textarea id="field_description">${esc(profile.description||"")}</textarea></label>`);document.getElementById("companyForm").innerHTML=inputs.join("");document.getElementById("field_sync_jobs").checked=false;document.getElementById("sampleJobs").innerHTML=(stats.sample_jobs||[]).length?`<h3 style="margin:14px 0 0;">相关职位</h3>`+(stats.sample_jobs||[]).map(job=>`<div class="sample-job"><strong>${esc(job.title)}</strong><div class="muted small">${esc(job.company)} · ${esc(job.city||"-")}</div></div>`).join(""):"";}
    async function openCompany(id){currentCompany=id;document.getElementById("drawerBackdrop").classList.add("open");document.getElementById("companyForm").innerHTML="加载中";const res=await fetch(`/api/admin/scraper/dashboard/companies/${encodeURIComponent(id)}/manage`,{cache:"no-store"});const data=await res.json();if(!res.ok||data.error){document.getElementById("companyForm").innerHTML=`<div style="color:var(--red)">${esc(data.error||"加载失败")}</div>`;return;}renderDetail(data);}
    function closeDrawer(event){if(event&&event.target.id!=="drawerBackdrop")return;document.getElementById("drawerBackdrop").classList.remove("open");currentCompany=null;currentDetail=null;}
    async function saveCompany(){if(!currentCompany)return;const payload={};fields.forEach(([key])=>{const el=document.getElementById(`field_${key}`);if(el)payload[key]=el.value;});payload.description=document.getElementById("field_description").value;payload.sync_jobs=document.getElementById("field_sync_jobs").checked;payload.original_company=currentDetail?.profile?.company_name||currentDetail?.company?.name||"";document.getElementById("saveStatus").textContent="保存中";const res=await fetch(`/api/admin/scraper/dashboard/companies/${encodeURIComponent(currentCompany)}/profile`,{method:"PUT",headers:{"Content-Type":"application/json"},body:JSON.stringify(payload)});const data=await res.json();if(!res.ok||data.error){document.getElementById("saveStatus").textContent=data.error||"保存失败";document.getElementById("saveStatus").style.color="var(--red)";return;}document.getElementById("saveStatus").style.color="var(--green)";document.getElementById("saveStatus").textContent=`已保存${data.synced_jobs?`，同步 ${data.synced_jobs} 个职位`:""}`;renderDetail(data);loadCompanies(offset);}
    async function uploadImage(){if(!currentCompany)return;const file=document.getElementById("imageFile").files[0];if(!file){document.getElementById("saveStatus").textContent="请选择图片";return;}const body=new FormData();body.append("file",file);document.getElementById("saveStatus").textContent="上传中";const res=await fetch(`/api/admin/scraper/dashboard/companies/${encodeURIComponent(currentCompany)}/image`,{method:"POST",body});const data=await res.json();if(!res.ok||data.error){document.getElementById("saveStatus").textContent=data.error||"上传失败";document.getElementById("saveStatus").style.color="var(--red)";return;}document.getElementById("field_image_url").value=data.image_url;document.getElementById("imagePreview").innerHTML=imageMarkup(data.image_url,currentDetail?.profile?.company_name);document.getElementById("saveStatus").style.color="var(--green)";document.getElementById("saveStatus").textContent="图片已上传";}
    loadCompanies(0).catch(err=>setStatus(err.message,true));
  </script>
</body>
</html>"""


PRODUCTION_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 生产数据看板</title>
  <script>
    (function () {
      try {
        const saved = localStorage.getItem("jobpal-dashboard-theme");
        const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
        document.documentElement.dataset.theme = saved || (prefersDark ? "dark" : "light");
      } catch {
        document.documentElement.dataset.theme = "light";
      }
    })();
  </script>
  <style>
    :root {
      color-scheme: light;
      --bg: #f5f7fb;
      --surface: #ffffff;
      --surface-soft: #f8fafc;
      --text: #18202d;
      --muted: #667085;
      --border: #dfe5ef;
      --border-strong: #c7d1df;
      --blue: #0b63ce;
      --blue-soft: #eaf3ff;
      --green: #0f7a43;
      --green-soft: #e9f7ef;
      --amber: #9a6700;
      --amber-soft: #fff4d6;
      --rose: #b42318;
      --rose-soft: #fff0ef;
      --violet: #6d38b3;
      --violet-soft: #f3eefe;
      --shadow: 0 14px 38px rgba(15, 23, 42, .08);
      --input: #ffffff;
    }
    :root[data-theme="dark"] {
      color-scheme: dark;
      --bg: #0b111c;
      --surface: #111827;
      --surface-soft: #0f172a;
      --text: #e5edf7;
      --muted: #97a6ba;
      --border: #253247;
      --border-strong: #3a4a62;
      --blue: #86b7ff;
      --blue-soft: rgba(59, 130, 246, .16);
      --green: #6ee7a5;
      --green-soft: rgba(34, 197, 94, .14);
      --amber: #facc15;
      --amber-soft: rgba(250, 204, 21, .14);
      --rose: #fb7185;
      --rose-soft: rgba(244, 63, 94, .14);
      --violet: #c4b5fd;
      --violet-soft: rgba(139, 92, 246, .15);
      --shadow: 0 20px 55px rgba(0, 0, 0, .32);
      --input: #0f172a;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--bg);
      color: var(--text);
      font: 14px/1.45 -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif;
    }
    a { color: var(--blue); text-decoration: none; }
    a:hover { text-decoration: underline; }
    button, input, select { font: inherit; }
    button { cursor: pointer; }
    .topbar {
      position: sticky;
      top: 0;
      z-index: 20;
      border-bottom: 1px solid var(--border);
      background: color-mix(in srgb, var(--surface) 92%, transparent);
      backdrop-filter: blur(14px);
      box-shadow: var(--shadow);
    }
    .topbar-inner {
      width: min(1440px, calc(100% - 32px));
      min-height: 66px;
      margin: 0 auto;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 18px;
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 22px;
      min-width: 0;
    }
    .logo {
      color: var(--blue);
      font-weight: 850;
      font-size: 26px;
      white-space: nowrap;
    }
    .main-nav {
      display: flex;
      align-items: center;
      gap: 18px;
      flex-wrap: wrap;
    }
    .nav {
      color: var(--muted);
      font-weight: 700;
      padding: 22px 0 20px;
      border-bottom: 2px solid transparent;
      white-space: nowrap;
    }
    .nav.active {
      color: var(--text);
      border-color: var(--blue);
    }
    .actions {
      display: flex;
      align-items: center;
      justify-content: flex-end;
      gap: 10px;
      flex-wrap: wrap;
      max-width: 100%;
      min-width: 0;
    }
    .pill {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      min-height: 34px;
      border: 1px solid var(--border);
      border-radius: 999px;
      background: var(--surface);
      color: var(--text);
      padding: 0 12px;
      font-weight: 750;
      box-shadow: 0 8px 20px rgba(15, 23, 42, .05);
      min-width: 0;
      max-width: 100%;
      overflow-wrap: anywhere;
    }
    #dbChip {
      max-width: min(520px, 100%);
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
    }
    .theme-toggle {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      min-height: 34px;
      border: 1px solid var(--border);
      border-radius: 999px;
      background: var(--surface);
      color: var(--text);
      padding: 4px 6px 4px 11px;
      user-select: none;
    }
    .theme-toggle input {
      position: absolute;
      opacity: 0;
      pointer-events: none;
    }
    .switch-track {
      position: relative;
      width: 42px;
      height: 24px;
      border-radius: 999px;
      border: 1px solid var(--border-strong);
      background: var(--surface-soft);
      flex: 0 0 auto;
    }
    .switch-track::after {
      content: "";
      position: absolute;
      top: 2px;
      left: 2px;
      width: 18px;
      height: 18px;
      border-radius: 999px;
      background: var(--muted);
      transition: transform .16s ease, background .16s ease;
    }
    .theme-toggle input:checked + .switch-track {
      background: var(--blue);
      border-color: var(--blue);
    }
    .theme-toggle input:checked + .switch-track::after {
      transform: translateX(18px);
      background: #fff;
    }
    main {
      width: min(1440px, calc(100% - 32px));
      margin: 0 auto;
      padding: 22px 0 48px;
    }
    .page-head {
      display: grid;
      grid-template-columns: minmax(0, 1fr) auto;
      align-items: end;
      gap: 18px;
      padding: 8px 0 18px;
      border-bottom: 1px solid var(--border);
    }
    h1 {
      margin: 0;
      font-size: 30px;
      line-height: 1.18;
      letter-spacing: 0;
    }
    .subline {
      margin-top: 8px;
      color: var(--muted);
      display: flex;
      gap: 10px;
      flex-wrap: wrap;
      align-items: center;
    }
    .refresh {
      min-height: 38px;
      border: 1px solid var(--blue);
      border-radius: 8px;
      background: var(--blue);
      color: #fff;
      font-weight: 800;
      padding: 0 14px;
    }
    .notice {
      margin-top: 14px;
      border: 1px solid var(--border);
      border-left: 4px solid var(--amber);
      background: var(--amber-soft);
      color: var(--text);
      padding: 10px 12px;
      border-radius: 6px;
      display: none;
    }
    .notice.error {
      border-left-color: var(--rose);
      background: var(--rose-soft);
    }
    .metric-grid {
      display: grid;
      grid-template-columns: repeat(6, minmax(0, 1fr));
      gap: 12px;
      margin-top: 18px;
    }
    .metric {
      min-height: 116px;
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--surface);
      padding: 14px;
      display: grid;
      align-content: space-between;
      box-shadow: 0 8px 24px rgba(15, 23, 42, .05);
    }
    .metric-label {
      color: var(--muted);
      font-size: 12px;
      font-weight: 760;
    }
    .metric-value {
      margin-top: 6px;
      font-size: 30px;
      line-height: 1.05;
      font-weight: 850;
      letter-spacing: 0;
      overflow-wrap: anywhere;
    }
    .metric-foot {
      margin-top: 8px;
      color: var(--muted);
      font-size: 12px;
      min-height: 18px;
    }
    .metric.blue { background: linear-gradient(180deg, var(--surface), var(--blue-soft)); }
    .metric.green { background: linear-gradient(180deg, var(--surface), var(--green-soft)); }
    .metric.amber { background: linear-gradient(180deg, var(--surface), var(--amber-soft)); }
    .metric.rose { background: linear-gradient(180deg, var(--surface), var(--rose-soft)); }
    .metric.violet { background: linear-gradient(180deg, var(--surface), var(--violet-soft)); }
    .band {
      padding: 24px 0 4px;
      border-bottom: 1px solid var(--border);
    }
    .band-head {
      display: flex;
      align-items: baseline;
      justify-content: space-between;
      gap: 12px;
      margin-bottom: 12px;
    }
    h2 {
      margin: 0;
      font-size: 18px;
      letter-spacing: 0;
    }
    .muted { color: var(--muted); }
    .small { font-size: 12px; }
    .mini-grid {
      display: grid;
      grid-template-columns: repeat(4, minmax(0, 1fr));
      gap: 10px;
      margin-bottom: 12px;
    }
    .mini {
      min-height: 76px;
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--surface);
      padding: 11px 12px;
    }
    .mini .label {
      color: var(--muted);
      font-size: 12px;
      font-weight: 750;
    }
    .mini .value {
      margin-top: 5px;
      font-size: 22px;
      font-weight: 850;
      overflow-wrap: anywhere;
    }
    .table-grid {
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 14px;
    }
    .table-box {
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--surface);
      overflow: hidden;
      min-width: 0;
      contain: inline-size;
    }
    .table-title {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      min-height: 42px;
      padding: 0 12px;
      border-bottom: 1px solid var(--border);
      font-weight: 820;
    }
    .table-wrap {
      overflow: auto;
      max-height: 440px;
      max-width: 100%;
      contain: inline-size;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      min-width: 560px;
    }
    th, td {
      padding: 10px 12px;
      border-bottom: 1px solid var(--border);
      text-align: left;
      vertical-align: top;
      white-space: nowrap;
    }
    th {
      position: sticky;
      top: 0;
      z-index: 1;
      background: var(--surface-soft);
      color: var(--muted);
      font-size: 12px;
      font-weight: 820;
    }
    tr:last-child td { border-bottom: 0; }
    td.wrap {
      white-space: normal;
      min-width: 180px;
      overflow-wrap: anywhere;
    }
    .badge {
      display: inline-flex;
      align-items: center;
      min-height: 22px;
      border-radius: 999px;
      padding: 2px 8px;
      font-size: 12px;
      font-weight: 760;
      border: 1px solid var(--border);
      background: var(--surface-soft);
      color: var(--text);
    }
    .badge.ok { color: var(--green); background: var(--green-soft); border-color: color-mix(in srgb, var(--green) 35%, var(--border)); }
    .badge.warn { color: var(--amber); background: var(--amber-soft); border-color: color-mix(in srgb, var(--amber) 35%, var(--border)); }
    .badge.bad { color: var(--rose); background: var(--rose-soft); border-color: color-mix(in srgb, var(--rose) 35%, var(--border)); }
    .empty {
      padding: 28px 12px;
      text-align: center;
      color: var(--muted);
    }
    .loading {
      min-height: 180px;
      display: grid;
      place-items: center;
      color: var(--muted);
      border: 1px dashed var(--border);
      border-radius: 8px;
      background: var(--surface);
      margin-top: 18px;
    }
    @media (max-width: 1180px) {
      .metric-grid { grid-template-columns: repeat(3, minmax(0, 1fr)); }
      .mini-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
      .table-grid { grid-template-columns: 1fr; }
    }
    @media (max-width: 760px) {
      .topbar { position: static; }
      .topbar-inner, .page-head { grid-template-columns: 1fr; }
      .topbar-inner { align-items: flex-start; padding: 12px 0; flex-direction: column; }
      .brand { width: 100%; flex-direction: column; align-items: flex-start; gap: 10px; }
      .main-nav { width: 100%; gap: 14px; }
      .nav { padding: 6px 0 8px; }
      .actions { justify-content: flex-start; width: 100%; }
      .metric-grid, .mini-grid { grid-template-columns: 1fr; }
      h1 { font-size: 25px; }
      .metric-value { font-size: 27px; }
      main, .topbar-inner { width: min(100% - 24px, 1440px); }
    }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <div class="logo">JobPal</div>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav active" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <div class="actions">
        <span id="dbChip" class="pill">数据库连接中</span>
        <label class="theme-toggle" title="切换黑白模式">
          <span id="themeLabel">白色模式</span>
          <input id="themeSwitch" type="checkbox" onchange="toggleTheme(this.checked)" />
          <span class="switch-track" aria-hidden="true"></span>
        </label>
      </div>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>生产数据看板</h1>
        <div class="subline">
          <span id="generated">加载中</span>
          <span id="tableSummary"></span>
        </div>
      </div>
      <button id="refreshButton" class="refresh" onclick="loadProduction()">刷新数据</button>
    </div>
    <div id="notice" class="notice"></div>
    <section id="loading" class="loading">正在读取生产数据库。</section>
    <section id="metrics" class="metric-grid" style="display:none;"></section>

    <section class="band">
      <div class="band-head">
        <h2>用户增长</h2>
        <span class="muted small">users.created_at / users.last_seen_at</span>
      </div>
      <div id="userMini" class="mini-grid"></div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>登录来源</span><span class="muted small">provider</span></div>
          <div id="providerTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>最新注册用户</span><span class="muted small">已脱敏</span></div>
          <div id="latestUsersTable" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="band-head">
        <h2>会员与收入</h2>
        <span class="muted small">users / payment_orders / membership_entitlements</span>
      </div>
      <div id="membershipMini" class="mini-grid"></div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>会员类型</span><span class="muted small">pro_type</span></div>
          <div id="proTypeTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>最近付费订单</span><span class="muted small">paid orders</span></div>
          <div id="ordersTable" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="band-head">
        <h2>网页活跃量</h2>
        <span class="muted small">search_query_logs / jobs.view_count / jobs.apply_count / saved_jobs</span>
      </div>
      <div id="activityMini" class="mini-grid"></div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>热门搜索词</span><span class="muted small">近30天</span></div>
          <div id="topSearchTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>零结果搜索</span><span class="muted small">近30天</span></div>
          <div id="zeroSearchTable" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="band-head">
        <h2>职位与公司</h2>
        <span class="muted small">jobs / company_profiles</span>
      </div>
      <div id="jobsMini" class="mini-grid"></div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>来源分布</span><span class="muted small">活跃职位</span></div>
          <div id="sourceTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>公司职位榜</span><span class="muted small">Top 20</span></div>
          <div id="companyTable" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="band-head">
        <h2>AI 与用户求职资产</h2>
        <span class="muted small">ai_logs / ai_usage_monthly / user_jobs</span>
      </div>
      <div id="aiMini" class="mini-grid"></div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>AI 任务分布</span><span class="muted small">近30天</span></div>
          <div id="aiTaskTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>AI 模型成本</span><span class="muted small">近30天估算</span></div>
          <div id="aiModelTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>用户求职状态</span><span class="muted small">同步数据</span></div>
          <div id="workspaceTable" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="band-head">
        <h2>数据口径</h2>
        <span class="muted small">所有数字来自当前配置的数据库连接</span>
      </div>
      <div class="table-grid">
        <div class="table-box">
          <div class="table-title"><span>指标来源</span><span class="muted small">口径</span></div>
          <div id="definitionTable" class="table-wrap"></div>
        </div>
        <div class="table-box">
          <div class="table-title"><span>表可用性</span><span class="muted small">当前环境</span></div>
          <div id="tableStatusTable" class="table-wrap"></div>
        </div>
      </div>
    </section>
  </main>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    const moneyFmt = new Intl.NumberFormat("zh-CN", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    let productionData = null;

    function applyTheme(theme) {
      const nextTheme = theme === "dark" ? "dark" : "light";
      document.documentElement.dataset.theme = nextTheme;
      const switchEl = document.getElementById("themeSwitch");
      const labelEl = document.getElementById("themeLabel");
      if (switchEl) switchEl.checked = nextTheme === "dark";
      if (labelEl) labelEl.textContent = nextTheme === "dark" ? "黑色模式" : "白色模式";
    }

    function toggleTheme(checked) {
      const theme = checked ? "dark" : "light";
      applyTheme(theme);
      try { localStorage.setItem("jobpal-dashboard-theme", theme); } catch {}
    }

    function esc(value) {
      return String(value ?? "").replace(/[&<>"']/g, c => ({
        "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#039;"
      }[c]));
    }

    function num(value) {
      if (value === null || value === undefined || value === "") return "-";
      const n = Number(value);
      return Number.isFinite(n) ? fmt.format(n) : esc(value);
    }

    function money(value, currency) {
      const n = Number(value || 0);
      const prefix = currency === "CNY" || !currency ? "¥" : `${currency} `;
      return `${prefix}${moneyFmt.format(n)}`;
    }

    function costMoney(value) {
      const n = Number(value || 0);
      return `¥${n.toFixed(n >= 1 ? 2 : 4)}`;
    }

    function percent(value) {
      if (value === null || value === undefined) return "-";
      return `${(Number(value) * 100).toFixed(1)}%`;
    }

    function dateText(value) {
      if (!value) return "-";
      const date = new Date(value);
      if (Number.isNaN(date.getTime())) return esc(value);
      return date.toLocaleString("zh-CN", { hour12: false });
    }

    function badge(value, type) {
      return `<span class="badge ${type || ""}">${esc(value)}</span>`;
    }

    function metric(label, value, foot, color) {
      return `<div class="metric ${color || ""}"><div><div class="metric-label">${esc(label)}</div><div class="metric-value">${value}</div></div><div class="metric-foot">${esc(foot || "")}</div></div>`;
    }

    function mini(label, value, foot) {
      return `<div class="mini"><div class="label">${esc(label)}</div><div class="value">${value}</div><div class="muted small">${esc(foot || "")}</div></div>`;
    }

    function table(headers, rows) {
      if (!rows || rows.length === 0) return '<div class="empty">暂无数据</div>';
      return `<table><thead><tr>${headers.map(h => `<th>${esc(h)}</th>`).join("")}</tr></thead><tbody>${rows.join("")}</tbody></table>`;
    }

    function td(value, cls) {
      return `<td${cls ? ` class="${cls}"` : ""}>${value}</td>`;
    }

    function renderMetrics(data) {
      const users = data.users || {};
      const membership = data.membership || {};
      const web = data.web_activity || {};
      const jobs = data.jobs || {};
      const paid = membership.paid_orders || {};
      document.getElementById("metrics").innerHTML = [
        metric("注册用户", num(users.registered_users), `总账号 ${num(users.total_accounts)}`, "blue"),
        metric("24小时活跃用户", num(users.active_users_24h), `30天活跃率 ${percent(users.active_rate_30d)}`, "green"),
        metric("Pro 用户", num(membership.active_pro_users), `转化率 ${percent(membership.pro_conversion_rate)}`, "violet"),
        metric("7天网页活跃量", num(web.web_activity_7d ?? web.searches_7d), `搜索 ${num(web.searches_7d)} · 收藏 ${num(web.saved_jobs_7d)}`, "amber"),
        metric("活跃职位", num(jobs.active_jobs), `30天新增 ${num(jobs.created_30d)}`, "blue"),
        metric("30天 CNY 收入", money(paid.cny_paid_amount_30d || 0, "CNY"), `付费订单 ${num(paid.paid_orders_30d || 0)}`, "green"),
        metric("30天 AI 花费", costMoney((data.ai_usage || {}).estimated_cost_30d || 0), `Token ${num((data.ai_usage || {}).tokens_30d || 0)}`, "rose"),
      ].join("");
      document.getElementById("metrics").style.display = "grid";
    }

    function renderUsers(data) {
      const users = data.users || {};
      document.getElementById("userMini").innerHTML = [
        mini("新增用户 24h", num(users.new_users_24h), `7天 ${num(users.new_users_7d)} / 30天 ${num(users.new_users_30d)}`),
        mini("最近活跃 7天", num(users.active_users_7d), `30天 ${num(users.active_users_30d)}`),
        mini("绑定手机号", num(users.phone_bound_users), `邮箱 ${num(users.email_bound_users)}`),
        mini("AI 同意用户", num(users.ai_consent_users), `匿名账号 ${num(users.anonymous_users)}`),
      ].join("");
      document.getElementById("providerTable").innerHTML = table(
        ["来源", "用户数", "最近注册", "最近活跃"],
        (users.by_provider || []).map(row => `<tr>${td(badge(row.provider, "ok"))}${td(num(row.users))}${td(dateText(row.latest_signup_at))}${td(dateText(row.latest_seen_at))}</tr>`)
      );
      document.getElementById("latestUsersTable").innerHTML = table(
        ["ID", "来源", "手机号", "平台", "会员", "注册时间"],
        (users.latest_users || []).map(user => `<tr>${td(num(user.id))}${td(esc(user.provider || "-"))}${td(esc(user.phone_masked || user.email_masked || "-"))}${td(esc(user.device_platform || "-"))}${td(user.is_pro ? badge(user.pro_type || "Pro", "ok") : badge("Free"))}${td(dateText(user.created_at))}</tr>`)
      );
    }

    function renderMembership(data) {
      const membership = data.membership || {};
      const paid = membership.paid_orders || {};
      const entitlements = membership.entitlements || {};
      document.getElementById("membershipMini").innerHTML = [
        mini("当前 Pro 用户", num(membership.active_pro_users), `users.is_pro ${num(membership.pro_flag_users)}`),
        mini("7天内到期", num(membership.pro_expiring_7d), `已过期标记 ${num(membership.expired_pro_users)}`),
        mini("累计付费订单", num(paid.total_paid_orders), `付费用户 ${num(paid.paid_users)}`),
        mini("CNY 累计收入", money(paid.cny_paid_amount || 0, "CNY"), `30天 ${money(paid.cny_paid_amount_30d || 0, "CNY")}`),
      ].join("");
      document.getElementById("proTypeTable").innerHTML = table(
        ["类型", "用户数", "最晚到期"],
        (membership.by_type || []).map(row => `<tr>${td(badge(row.pro_type, "ok"))}${td(num(row.users))}${td(dateText(row.latest_expire_at))}</tr>`)
      );
      document.getElementById("ordersTable").innerHTML = paid.available ? table(
        ["订单", "用户", "商品", "金额", "平台", "支付时间"],
        (paid.recent_orders || []).map(order => `<tr>${td(esc(order.order_no || "-"), "wrap")}${td(esc(order.phone_masked || order.user_id || "-"))}${td(esc(order.product_name || order.product_id || "-"), "wrap")}${td(money(order.amount, order.currency))}${td(esc(order.platform || order.payment_method || "-"))}${td(dateText(order.paid_at))}</tr>`)
      ) : '<div class="empty">payment_orders 表不可用</div>';
      if (entitlements.available && (!membership.by_type || membership.by_type.length === 0)) {
        document.getElementById("proTypeTable").innerHTML = table(
          ["权益来源", "活跃权益"],
          (entitlements.by_source || []).map(row => `<tr>${td(badge(row.source, "ok"))}${td(num(row.entitlements))}</tr>`)
        );
      }
    }

    function renderActivity(data) {
      const web = data.web_activity || {};
      const jobs = data.jobs || {};
      document.getElementById("activityMini").innerHTML = [
        mini("网页搜索 24h", num(web.searches_24h), `7天 ${num(web.searches_7d)} / 30天 ${num(web.searches_30d)}`),
        mini("零结果搜索 7天", num(web.zero_result_7d), `平均延迟 ${web.avg_latency_ms_7d ? `${Math.round(web.avg_latency_ms_7d)}ms` : "-"}`),
        mini("职位详情浏览", num(jobs.total_views), "jobs.view_count 累计"),
        mini("投递点击", num(jobs.total_apply_clicks), `转化 ${percent(jobs.view_to_apply_rate)}`),
      ].join("");
      document.getElementById("topSearchTable").innerHTML = web.available ? table(
        ["搜索词", "次数", "平均结果", "最近搜索"],
        (web.top_searches || []).map(row => `<tr>${td(esc(row.query), "wrap")}${td(num(row.searches))}${td(num(row.avg_results))}${td(dateText(row.latest_at))}</tr>`)
      ) : '<div class="empty">search_query_logs 表不可用</div>';
      document.getElementById("zeroSearchTable").innerHTML = web.available ? table(
        ["搜索词", "次数", "最近搜索"],
        (web.zero_result_queries || []).map(row => `<tr>${td(esc(row.query), "wrap")}${td(num(row.searches))}${td(dateText(row.latest_at))}</tr>`)
      ) : '<div class="empty">search_query_logs 表不可用</div>';
    }

    function renderJobs(data) {
      const jobs = data.jobs || {};
      document.getElementById("jobsMini").innerHTML = [
        mini("职位总量", num(jobs.total_jobs), `下架/失效 ${num(jobs.inactive_jobs)}`),
        mini("公司数", num(jobs.unique_companies), `公司画像 ${num(jobs.company_profiles?.total || 0)}`),
        mini("远程职位", num(jobs.remote_active_jobs), `24h 新增 ${num(jobs.created_24h)}`),
        mini("数据质量", `${num(jobs.missing_salary_jobs)} / ${num(jobs.short_jd_jobs)}`, "缺薪资 / 短 JD"),
      ].join("");
      document.getElementById("sourceTable").innerHTML = table(
        ["来源", "活跃职位", "浏览", "投递点击", "最新入库"],
        (jobs.by_source || []).map(row => `<tr>${td(badge(row.source, "ok"))}${td(num(row.active_jobs))}${td(num(row.views))}${td(num(row.apply_clicks))}${td(dateText(row.latest_created_at))}</tr>`)
      );
      document.getElementById("companyTable").innerHTML = table(
        ["公司", "活跃职位", "浏览", "投递点击", "平均薪资", "最新入库"],
        (jobs.top_companies || []).map(row => `<tr>${td(esc(row.company), "wrap")}${td(num(row.active_jobs))}${td(num(row.views))}${td(num(row.apply_clicks))}${td(row.avg_salary ? money(row.avg_salary, "CNY") : "-")}${td(dateText(row.latest_created_at))}</tr>`)
      );
    }

    function renderAiAndWorkspace(data) {
      const ai = data.ai_usage || {};
      const workspace = data.user_workspace || {};
      document.getElementById("aiMini").innerHTML = [
        mini("AI 调用 24h", num(ai.calls_24h), `7天 ${num(ai.calls_7d)} / 30天 ${num(ai.calls_30d)}`),
        mini("30天 Token", num(ai.tokens_30d), `输入 ${num(ai.input_tokens_30d)} / 输出 ${num(ai.output_tokens_30d)}`),
        mini("30天预计花费", costMoney(ai.estimated_cost_30d || 0), `24h ${costMoney(ai.estimated_cost_24h || 0)} / 7天 ${costMoney(ai.estimated_cost_7d || 0)}`),
        mini("本月 AI 成本", costMoney(ai.current_month?.estimated_cost ?? ai.current_month?.cost ?? 0), `${esc(ai.current_month?.year_month || "")} · Token ${num(ai.current_month?.tokens || 0)}`),
        mini("用户求职资产", num(workspace.active_tracked_jobs), `面试 ${num(workspace.interviews)} · 简历 ${num(workspace.resumes)}`),
      ].join("");
      document.getElementById("aiTaskTable").innerHTML = ai.available ? table(
        ["任务", "调用", "输入Token", "输出Token", "总Token"],
        (ai.by_task || []).map(row => `<tr>${td(badge(row.task_type, "ok"))}${td(num(row.calls))}${td(num(row.input_tokens))}${td(num(row.output_tokens))}${td(num(row.tokens))}</tr>`)
      ) : '<div class="empty">AI 使用表不可用</div>';
      document.getElementById("aiModelTable").innerHTML = ai.available ? table(
        ["模型", "调用", "输入Token", "输出Token", "总Token", "预计花费"],
        (ai.by_model || []).map(row => `<tr>${td(badge(row.model_name, "ok"))}${td(num(row.calls))}${td(num(row.input_tokens))}${td(num(row.output_tokens))}${td(num(row.tokens))}${td(costMoney(row.estimated_cost))}</tr>`)
      ) : '<div class="empty">AI 使用表不可用</div>';
      document.getElementById("workspaceTable").innerHTML = workspace.available ? table(
        ["求职状态", "数量"],
        (workspace.job_status || []).map(row => `<tr>${td(badge(row.status, "ok"))}${td(num(row.jobs))}</tr>`)
      ) : '<div class="empty">用户同步表不可用</div>';
    }

    function renderDefinitions(data) {
      const definitions = [
        ["注册用户", "users 表中非匿名 provider 或绑定手机号/邮箱的账号数"],
        ["活跃用户", "users.last_seen_at 落在对应时间窗口内的账号数"],
        ["Pro 用户", "users.is_pro=true 且 pro_expire_at 为空或晚于当前时间"],
        ["网页活跃量", "近7天 search_query_logs 搜索次数 + saved_jobs 收藏次数"],
        ["职位浏览/投递点击", "jobs.view_count / jobs.apply_count 的累计计数"],
        ["收入", "payment_orders 中 status=paid/success/completed 或 paid_at 非空的订单；货币不混算"],
        ["AI 使用", "ai_logs 近30天调用、输入/输出 token 与按模型单价估算成本；ai_usage_monthly 为本月聚合成本"],
      ];
      document.getElementById("definitionTable").innerHTML = table(
        ["指标", "口径"],
        definitions.map(row => `<tr>${td(esc(row[0]))}${td(esc(row[1]), "wrap")}</tr>`)
      );
      document.getElementById("tableStatusTable").innerHTML = table(
        ["表", "状态"],
        (data.database?.tables || []).map(row => `<tr>${td(esc(row.name))}${td(row.available ? badge("可用", "ok") : badge("缺失", "bad"))}</tr>`)
      );
    }

    function renderAll(data) {
      productionData = data;
      document.getElementById("loading").style.display = "none";
      document.getElementById("generated").textContent = `生成时间：${dateText(data.generated_at)}`;
      const tables = data.database?.tables || [];
      const ready = tables.filter(item => item.available).length;
      document.getElementById("tableSummary").textContent = `可用表 ${ready}/${tables.length}`;
      document.getElementById("dbChip").textContent = data.database?.db_url || "数据库";
      const notice = document.getElementById("notice");
      if (data.partial_errors && data.partial_errors.length) {
        notice.style.display = "block";
        notice.className = "notice error";
        notice.textContent = `部分数据读取失败：${data.partial_errors.join("；")}`;
      } else {
        notice.style.display = "block";
        notice.className = "notice";
        notice.textContent = "数据已从当前生产数据库连接读取。";
      }
      renderMetrics(data);
      renderUsers(data);
      renderMembership(data);
      renderActivity(data);
      renderJobs(data);
      renderAiAndWorkspace(data);
      renderDefinitions(data);
    }

    async function loadProduction() {
      const button = document.getElementById("refreshButton");
      button.disabled = true;
      button.textContent = "读取中";
      try {
        const res = await fetch("/api/admin/scraper/dashboard/production/data", { cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        renderAll(data);
      } catch (err) {
        document.getElementById("loading").style.display = "grid";
        document.getElementById("loading").innerHTML = `<span style="color:var(--rose);">加载失败：${esc(err.message)}</span>`;
        const notice = document.getElementById("notice");
        notice.style.display = "block";
        notice.className = "notice error";
        notice.textContent = err.message;
      } finally {
        button.disabled = false;
        button.textContent = "刷新数据";
      }
    }

    applyTheme(document.documentElement.dataset.theme);
    loadProduction();
  </script>
</body>
</html>"""


DASHBOARD_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 爬虫看板</title>
  <script>
    (function () {
      try {
        const saved = localStorage.getItem("jobpal-dashboard-theme");
        const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
        document.documentElement.dataset.theme = saved || (prefersDark ? "dark" : "light");
      } catch {
        document.documentElement.dataset.theme = "light";
      }
    })();
  </script>
  <style>
    :root {
      color-scheme: light;
      --bg: #eef2f7;
      --panel: #ffffff;
      --panel-strong: #ffffff;
      --panel-soft: #f8fafc;
      --text: #1d2430;
      --muted: #687386;
      --border: #dfe4ec;
      --border-strong: #cfd8e6;
      --green: #16794c;
      --red: #b42318;
      --amber: #9a6700;
      --blue: #2563eb;
      --blue-strong: #1d4ed8;
      --blue-soft: #eef5ff;
      --shadow: 0 18px 55px rgba(30, 41, 59, .11);
      --shadow-soft: 0 10px 28px rgba(30, 41, 59, .08);
      --hero-bg:
        linear-gradient(135deg, rgba(219, 234, 254, .92) 0%, rgba(255, 255, 255, .96) 48%, rgba(240, 253, 244, .9) 100%);
      --hero-border: rgba(148, 163, 184, .35);
      --input-bg: #ffffff;
      --log-bg: #111827;
      --log-text: #d7dde8;
    }
    :root[data-theme="dark"] {
      color-scheme: dark;
      --bg: #0b111c;
      --panel: #111827;
      --panel-strong: #172033;
      --panel-soft: #0f172a;
      --text: #e5edf7;
      --muted: #93a4bb;
      --border: #253247;
      --border-strong: #34435a;
      --green: #4ade80;
      --red: #fb7185;
      --amber: #fbbf24;
      --blue: #7aa7ff;
      --blue-strong: #9bbcff;
      --blue-soft: rgba(59, 130, 246, .17);
      --shadow: 0 24px 80px rgba(0, 0, 0, .42);
      --shadow-soft: 0 14px 40px rgba(0, 0, 0, .32);
      --hero-bg:
        linear-gradient(135deg, rgba(30, 41, 59, .96) 0%, rgba(17, 24, 39, .98) 48%, rgba(12, 38, 36, .92) 100%);
      --hero-border: rgba(148, 163, 184, .18);
      --input-bg: #0f172a;
      --log-bg: #070b12;
      --log-text: #dbeafe;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--bg);
      color: var(--text);
      font: 14px/1.45 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    }
    a { color: var(--blue); text-decoration: none; }
    a:hover { text-decoration: underline; }
    button, input, select { font: inherit; }
    .topbar {
      --topbar-surface: #ffffff;
      --topbar-surface-soft: #f8fafc;
      --topbar-text: #18202d;
      --topbar-muted: #667085;
      --topbar-border: #dfe5ef;
      --topbar-border-strong: #c7d1df;
      --topbar-blue: #0b63ce;
      --topbar-shadow: 0 14px 38px rgba(15, 23, 42, .08);
      position: sticky;
      top: 0;
      z-index: 20;
      border-bottom: 1px solid var(--topbar-border);
      background: color-mix(in srgb, var(--topbar-surface) 92%, transparent);
      backdrop-filter: blur(14px);
      box-shadow: var(--topbar-shadow);
    }
    :root[data-theme="dark"] .topbar {
      --topbar-surface: #111827;
      --topbar-surface-soft: #0f172a;
      --topbar-text: #e5edf7;
      --topbar-muted: #97a6ba;
      --topbar-border: #253247;
      --topbar-border-strong: #3a4a62;
      --topbar-blue: #86b7ff;
      --topbar-shadow: 0 20px 55px rgba(0, 0, 0, .32);
    }
    .topbar-inner {
      width: min(1440px, calc(100% - 32px));
      min-height: 66px;
      margin: 0 auto;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 18px;
    }
    .brand {
      display: flex;
      align-items: center;
      gap: 22px;
      min-width: 0;
    }
    .logo {
      color: var(--topbar-blue);
      font-weight: 850;
      font-size: 26px;
      line-height: 1;
      white-space: nowrap;
      text-decoration: none;
    }
    .logo:hover { text-decoration: none; }
    .main-nav {
      display: flex;
      align-items: center;
      gap: 18px;
      flex-wrap: wrap;
    }
    .nav {
      color: var(--topbar-muted);
      font-weight: 700;
      padding: 22px 0 20px;
      border-bottom: 2px solid transparent;
      text-decoration: none;
      white-space: nowrap;
    }
    .nav:hover { text-decoration: none; color: var(--topbar-blue); }
    .nav.active {
      color: var(--topbar-text);
      border-color: var(--topbar-blue);
    }
    .topbar-actions {
      display: flex;
      align-items: center;
      justify-content: flex-end;
      gap: 10px;
      flex-wrap: wrap;
      max-width: 100%;
      min-width: 0;
    }
    .topbar-pill {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      min-height: 34px;
      border: 1px solid var(--topbar-border);
      border-radius: 999px;
      background: var(--topbar-surface);
      color: var(--topbar-text);
      padding: 0 12px;
      font-weight: 750;
      box-shadow: 0 8px 20px rgba(15, 23, 42, .05);
      min-width: 0;
      max-width: min(520px, 100%);
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
    }
    .theme-toggle {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      min-height: 34px;
      border: 1px solid var(--topbar-border);
      border-radius: 999px;
      background: var(--topbar-surface);
      color: var(--topbar-text);
      padding: 4px 6px 4px 11px;
      user-select: none;
      cursor: pointer;
    }
    .theme-toggle input {
      position: absolute;
      opacity: 0;
      pointer-events: none;
    }
    .theme-toggle .switch-track {
      position: relative;
      width: 42px;
      height: 24px;
      border-radius: 999px;
      border: 1px solid var(--topbar-border-strong);
      background: var(--topbar-surface-soft);
      flex: 0 0 auto;
    }
    .theme-toggle .switch-track::after {
      content: "";
      position: absolute;
      top: 2px;
      left: 2px;
      width: 18px;
      height: 18px;
      border-radius: 999px;
      background: var(--topbar-muted);
      transition: transform .16s ease, background .16s ease;
    }
    .theme-toggle input:checked + .switch-track {
      background: var(--topbar-blue);
      border-color: var(--topbar-blue);
    }
    .theme-toggle input:checked + .switch-track::after {
      transform: translateX(18px);
      background: #fff;
    }
    main {
      width: min(1440px, calc(100% - 32px));
      margin: 0 auto;
      padding: 22px 0 40px;
    }
    .page-head {
      display: grid;
      grid-template-columns: minmax(0, 1fr) auto;
      align-items: end;
      gap: 18px;
      padding: 8px 0 18px;
      border-bottom: 1px solid var(--border);
    }
    h1 {
      margin: 0;
      font-size: 30px;
      line-height: 1.18;
      letter-spacing: 0;
    }
    .subline {
      margin-top: 8px;
      color: var(--muted);
      display: flex;
      gap: 10px;
      flex-wrap: wrap;
      align-items: center;
    }
    .metric-grid {
      display: grid;
      grid-template-columns: repeat(5, minmax(150px, 1fr));
      gap: 12px;
      margin-top: 18px;
    }
    .metric-grid .card {
      min-height: 94px;
      display: grid;
      align-content: space-between;
    }
    .metric-grid a.card:hover { text-decoration: none; }
    .host-status { display: flex; gap: 8px; flex-wrap: wrap; justify-content: flex-end; }
    .subline .host-status { justify-content: flex-start; }
    .host-chip {
      display: inline-flex;
      align-items: center;
      gap: 6px;
      min-height: 24px;
      padding: 2px 8px;
      border: 1px solid var(--border);
      border-radius: 999px;
      background: var(--panel);
      font-size: 12px;
      white-space: nowrap;
    }
    .grid { display: grid; gap: 14px; }
    .cards { grid-template-columns: repeat(5, minmax(150px, 1fr)); }
    .two { grid-template-columns: minmax(0, 1.1fr) minmax(0, .9fr); margin-top: 14px; }
    .card, section {
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 14px;
      box-shadow: var(--shadow-soft);
    }
    .metric-label { color: var(--muted); font-size: 12px; }
    .metric-value { font-size: 28px; font-weight: 700; margin-top: 6px; }
    .ok { color: var(--green); }
    .bad { color: var(--red); }
    .warn { color: var(--amber); }
    .blue { color: var(--blue); }
    h2 { margin: 0 0 10px; font-size: 16px; }
    table { width: 100%; border-collapse: collapse; }
    th, td { padding: 9px 8px; border-bottom: 1px solid var(--border); text-align: left; vertical-align: top; }
    th { color: var(--muted); font-weight: 600; font-size: 12px; }
    tr:last-child td { border-bottom: 0; }
    .crawler-table { table-layout: fixed; }
    .crawler-table .select-cell { width: 38px; }
    .crawler-table .crawler-name-cell { width: 160px; }
    .crawler-table .crawler-state-cell { width: 112px; }
    .crawler-table .crawler-time-cell { width: 118px; }
    .crawler-table .crawler-schedule-cell { width: 210px; }
    .crawler-table .action-cell { width: 104px; }
    .crawler-table .crawler-total-cell { width: 142px; }
    .crawler-table .crawler-remark-cell { width: 340px; }
    .crawler-cumulative {
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 6px 10px;
      white-space: nowrap;
    }
    .crawler-cumulative > div {
      min-width: 0;
    }
    .crawler-cumulative strong {
      display: block;
      font-size: 15px;
      line-height: 1.2;
    }
    .crawler-cumulative span {
      color: var(--muted);
      font-size: 12px;
    }
    .table-topline {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      margin-bottom: 8px;
    }
    .table-scroll {
      max-height: 420px;
      overflow: auto;
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--panel);
    }
    .table-scroll table { background: var(--panel); }
    .table-scroll th {
      position: sticky;
      top: 0;
      z-index: 1;
      background: var(--panel-soft);
    }
    .pill {
      display: inline-flex;
      align-items: center;
      min-height: 24px;
      padding: 2px 8px;
      border-radius: 999px;
      border: 1px solid var(--border);
      background: var(--panel-soft);
      font-size: 12px;
      white-space: nowrap;
    }
    .pill.running { color: var(--green); border-color: rgba(22, 121, 76, .35); background: rgba(22, 121, 76, .10); }
    .pill.failed { color: var(--red); border-color: rgba(180, 35, 24, .35); background: rgba(180, 35, 24, .10); }
    .pill.warn { color: var(--amber); border-color: rgba(180, 83, 9, .35); background: rgba(180, 83, 9, .10); }
    .pill.completed { color: var(--blue); border-color: rgba(37, 99, 235, .35); background: var(--blue-soft); }
    .toolbar { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin: 16px 0 10px; }
    .toolbar-left, .toolbar-right { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
    .notice {
      position: fixed;
      top: 14px;
      right: 14px;
      z-index: 20;
      max-width: min(420px, calc(100vw - 28px));
      padding: 9px 10px;
      border: 1px solid var(--border);
      border-radius: 6px;
      background: var(--panel-soft);
      color: var(--muted);
      font-size: 12px;
      line-height: 1.4;
      box-shadow: 0 10px 24px rgba(15, 23, 42, 0.12);
    }
    .notice.ok { border-color: rgba(22, 121, 76, .35); background: rgba(22, 121, 76, .10); color: var(--green); }
    .notice.bad { border-color: rgba(180, 35, 24, .35); background: rgba(180, 35, 24, .10); color: var(--red); }
    .segmented { display: flex; gap: 8px; flex-wrap: wrap; margin: 8px 0 12px; }
    .segmented button.active { border-color: var(--blue); color: var(--blue-strong); background: var(--blue-soft); }
    button {
      appearance: none;
      border: 1px solid var(--border);
      background: var(--panel);
      color: var(--text);
      border-radius: 6px;
      padding: 7px 11px;
      cursor: pointer;
    }
    button:disabled {
      opacity: .55;
      cursor: not-allowed;
    }
    button.primary {
      border-color: var(--blue);
      background: var(--blue-strong);
      color: #fff;
    }
    button.danger {
      border-color: rgba(180, 35, 24, .35);
      color: var(--red);
      background: rgba(180, 35, 24, .08);
    }
    .actions { display: flex; gap: 8px; flex-wrap: nowrap; align-items: center; min-width: 78px; }
    .action-cell { width: 104px; min-width: 104px; }
    .icon-button {
      width: 34px;
      height: 34px;
      padding: 0;
      display: inline-flex;
      align-items: center;
      justify-content: center;
      font-size: 15px;
      line-height: 1;
    }
    .select-cell { width: 40px; }
    .crawler-select {
      width: 18px;
      height: 18px;
      min-width: 18px;
      min-height: 18px;
      margin: 2px 0 0;
      accent-color: var(--blue);
    }
    .schedule-controls {
      display: grid;
      grid-template-columns: auto minmax(116px, 1fr);
      gap: 6px 8px;
      align-items: center;
      min-width: 190px;
    }
    .schedule-controls label {
      display: inline-flex;
      align-items: center;
      gap: 5px;
      white-space: nowrap;
    }
    .schedule-controls input[type="checkbox"] {
      width: 16px;
      height: 16px;
      min-width: 16px;
      min-height: 16px;
      margin: 0;
      accent-color: var(--blue);
      flex: none;
    }
    .schedule-controls .switch input[type="checkbox"] {
      position: absolute;
      width: 1px;
      height: 1px;
      min-width: 1px;
      min-height: 1px;
      margin: 0;
      opacity: 0;
      pointer-events: none;
    }
    .schedule-controls select {
      min-width: 116px;
      width: 100%;
    }
    .schedule-controls .muted {
      grid-column: 1 / -1;
    }
    .switch {
      position: relative;
      display: inline-flex;
      align-items: center;
      gap: 7px;
      min-height: 26px;
      cursor: pointer;
      user-select: none;
    }
    .switch-track {
      position: relative;
      width: 40px;
      height: 22px;
      border-radius: 999px;
      background: var(--border-strong);
      border: 1px solid var(--border-strong);
      transition: background .16s ease, border-color .16s ease;
      flex: 0 0 auto;
    }
    .switch-track::after {
      content: "";
      position: absolute;
      width: 18px;
      height: 18px;
      top: 1px;
      left: 1px;
      border-radius: 50%;
      background: var(--panel-strong);
      box-shadow: 0 1px 3px rgba(15, 23, 42, .25);
      transition: transform .16s ease;
    }
    .switch input:checked + .switch-track {
      background: var(--blue);
      border-color: var(--blue);
    }
    .switch input:checked + .switch-track::after {
      transform: translateX(18px);
    }
    .switch input:focus-visible + .switch-track {
      outline: 2px solid rgba(37, 99, 235, .28);
      outline-offset: 2px;
    }
    .switch input:disabled + .switch-track {
      opacity: .55;
    }
    .switch:has(input:disabled) {
      cursor: not-allowed;
    }
    .switch-label {
      color: var(--muted);
      line-height: 1;
    }
    .muted { color: var(--muted); }
    .companies { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 14px; }
    .company-list {
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(160px, 1fr));
      gap: 8px;
      max-height: 360px;
      overflow: auto;
      padding-right: 4px;
    }
    .company {
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 8px;
      min-width: 0;
      background: var(--panel-soft);
    }
    .company.clickable { cursor: pointer; text-align: left; width: 100%; }
    .company.clickable:hover { border-color: var(--blue); background: var(--blue-soft); }
    .company.clickable.selected { border-color: var(--blue); box-shadow: inset 0 0 0 1px var(--blue); }
    .company.in-whitelist { border-color: rgba(22, 121, 76, .35); background: rgba(22, 121, 76, .08); }
    .company.whitelist-incomplete { border-color: rgba(180, 35, 24, .35); background: rgba(180, 35, 24, .08); }
    .company.whitelist-incomplete .company-condition { color: var(--red); }
    .company-condition {
      flex: 0 0 auto;
      font-size: 12px;
      color: var(--text);
      font-weight: 600;
      line-height: 1.2;
    }
    .company-title-row {
      display: flex;
      align-items: baseline;
      justify-content: space-between;
      gap: 8px;
      min-width: 0;
    }
    .company-title-row strong {
      min-width: 0;
      flex: 1 1 auto;
    }
    .company strong, .truncate { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; display: block; }
    .candidate-tools {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 10px;
      flex-wrap: wrap;
      margin: 8px 0 12px;
    }
    .prefetch-group {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      flex-wrap: wrap;
    }
    .prefetch-progress {
      min-width: 128px;
      color: var(--muted);
      font-size: 12px;
      line-height: 1.2;
    }
    .prefetch-progress.running {
      color: var(--blue);
      font-weight: 700;
    }
    .search-group {
      display: flex;
      align-items: center;
      gap: 8px;
      min-width: min(460px, 100%);
    }
    .search-button { min-width: 82px; }
    .modal-backdrop {
      position: fixed;
      inset: 0;
      z-index: 50;
      display: none;
      align-items: center;
      justify-content: center;
      padding: 28px;
      background: rgba(15, 23, 42, 0.42);
    }
    .modal-backdrop.open { display: flex; }
    .company-detail-modal {
      border: 1px solid var(--border);
      border-radius: 10px;
      background: var(--panel);
      width: min(860px, 100%);
      min-height: 220px;
      max-height: min(780px, calc(100vh - 56px));
      overflow: auto;
      padding: 16px;
      box-shadow: 0 20px 50px rgba(15, 23, 42, 0.22);
    }
    .detail-title { display: flex; align-items: flex-start; justify-content: space-between; gap: 10px; margin-bottom: 10px; }
    .company-profile {
      display: grid;
      grid-template-columns: 260px minmax(0, 1fr);
      gap: 14px;
      align-items: stretch;
      margin: 8px 0 14px;
      border: 1px solid var(--border);
      border-radius: 8px;
      overflow: hidden;
      background: var(--panel-soft);
    }
    .company-profile-image {
      min-height: 168px;
      background: var(--panel);
      overflow: hidden;
      display: flex;
      align-items: center;
      justify-content: center;
    }
    .company-profile-image img {
      width: 100%;
      height: 100%;
      min-height: 168px;
      object-fit: contain;
      display: block;
      padding: 28px;
      box-sizing: border-box;
    }
    .company-profile-fallback {
      min-height: 168px;
      display: grid;
      place-items: center;
      color: var(--blue);
      font-size: 42px;
      font-weight: 800;
      letter-spacing: 0;
    }
    .company-profile-body {
      min-width: 0;
      padding: 12px 14px;
      display: flex;
      flex-direction: column;
      gap: 8px;
      justify-content: center;
    }
    .company-profile-body h3 {
      margin: 0;
      font-size: 16px;
      line-height: 1.3;
    }
    .company-profile-description {
      margin: 0;
      color: var(--text);
      line-height: 1.65;
      overflow-wrap: anywhere;
    }
    .company-profile-meta {
      display: flex;
      gap: 8px;
      align-items: center;
      flex-wrap: wrap;
    }
    .condition-list { display: grid; gap: 6px; margin: 10px 0; }
    .condition-row { display: flex; align-items: center; justify-content: space-between; gap: 10px; border: 1px solid var(--border); border-radius: 6px; padding: 7px 8px; background: var(--panel); }
    .job-sample { border-top: 1px solid var(--border); padding: 10px 0; }
    .job-sample:first-child { border-top: 0; }
    .job-preview { margin-top: 6px; color: var(--muted); font-size: 12px; white-space: pre-wrap; overflow-wrap: anywhere; }
    .candidate-search { max-width: 360px; min-width: 240px; flex: 1 1 260px; }
    .inline-company-list {
      display: flex;
      flex-wrap: wrap;
      gap: 6px;
      margin-top: 6px;
      max-width: 520px;
    }
    .company-strip {
      display: flex;
      flex-wrap: wrap;
      gap: 6px;
      margin-top: 6px;
      max-width: 360px;
    }
    .company-mini {
      display: inline-flex;
      align-items: center;
      border: 1px solid var(--border);
      border-radius: 999px;
      padding: 1px 7px;
      background: var(--panel-soft);
      min-width: 0;
      max-width: 92px;
    }
    .company-mini strong { display: block; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 12px; font-weight: 500; color: var(--blue); min-width: 0; }
    .crawler-remark {
      min-width: 0;
      max-width: 320px;
    }
    .crawler-remark-summary {
      display: -webkit-box;
      -webkit-line-clamp: 2;
      -webkit-box-orient: vertical;
      overflow: hidden;
      color: var(--text);
      line-height: 1.45;
    }
    .crawler-remark-meta {
      color: var(--muted);
      font-size: 12px;
      margin-top: 3px;
    }
    .crawler-more {
      margin-top: 5px;
    }
    .crawler-more > summary {
      cursor: pointer;
      color: var(--blue);
      font-size: 12px;
      width: fit-content;
    }
    .crawler-more-body {
      display: grid;
      gap: 8px;
      margin-top: 8px;
      max-width: 460px;
      color: var(--muted);
      font-size: 12px;
      line-height: 1.5;
    }
    .crawler-more-body .company-strip {
      max-width: 440px;
    }
    .tag {
      display: inline-flex;
      align-items: center;
      max-width: 72px;
      min-height: 18px;
      padding: 1px 6px;
      border-radius: 999px;
      border: 1px solid rgba(37, 99, 235, .32);
      background: var(--blue-soft);
      color: var(--blue);
      font-size: 10px;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
      flex: 0 0 auto;
    }
    details.company-detail > summary {
      cursor: pointer;
      color: var(--blue);
      font-size: 12px;
      margin-top: 6px;
    }
    .small { font-size: 12px; }
    .config-panel {
      margin: 10px 0 0;
      border: 1px solid var(--border);
      border-radius: 8px;
      background: var(--panel-soft);
      overflow: hidden;
    }
    .config-panel-header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 10px;
      padding: 10px 12px;
      border-bottom: 1px solid var(--border);
      font-weight: 700;
    }
    .error { color: var(--red); white-space: pre-wrap; }
    .diag {
      margin-top: 14px;
    }
    .diag-summary {
      display: grid;
      grid-template-columns: repeat(5, minmax(0, 1fr));
      gap: 10px;
      align-items: stretch;
    }
    .diag-item { border: 1px solid var(--border); border-radius: 6px; padding: 10px; background: var(--panel-soft); }
    .diag-item.compact { min-height: 62px; }
    .diag-details {
      margin-top: 10px;
      border: 1px solid var(--border);
      border-radius: 6px;
      background: var(--panel-soft);
      overflow: hidden;
    }
    .diag-details > summary {
      cursor: pointer;
      padding: 10px;
      color: var(--blue);
      font-size: 12px;
      list-style: none;
    }
    .diag-details > summary::-webkit-details-marker { display: none; }
    .diag-detail-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
      gap: 10px;
      padding: 0 10px 10px;
    }
    details.logs-panel {
      margin-top: 14px;
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 0;
      overflow: hidden;
    }
    details.logs-panel > summary {
      cursor: pointer;
      padding: 14px;
      font-weight: 700;
      list-style: none;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
    }
    details.logs-panel > summary::-webkit-details-marker { display: none; }
    .log-controls {
      display: flex;
      gap: 10px;
      align-items: center;
      flex-wrap: wrap;
      padding: 0 14px 12px;
      border-bottom: 1px solid var(--border);
    }
    select, input {
      border: 1px solid var(--border);
      border-radius: 6px;
      padding: 7px 9px;
      background: var(--input-bg);
      color: var(--text);
      min-height: 34px;
    }
    input { min-width: min(420px, 100%); flex: 1; }
    pre.log-view {
      margin: 0;
      padding: 14px;
      height: 360px;
      overflow: auto;
      background: var(--log-bg);
      color: var(--log-text);
      font: 12px/1.55 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
      white-space: pre-wrap;
      word-break: break-word;
    }
    .log-line { display: block; }
    .log-line.info { color: #8fd0ff; }
    .log-line.warn { color: #ffd166; }
    .log-line.error { color: #ff8f8f; font-weight: 700; }
    .log-line.debug { color: #a8b3c5; }
    mark {
      background: #ffdf6b;
      color: #10151f;
      border-radius: 2px;
      padding: 0 2px;
    }
    @media (max-width: 1000px) {
      .cards, .two, .companies, .diag-summary, .metric-grid { grid-template-columns: 1fr; }
      .topbar { position: static; }
      .topbar-inner { align-items: flex-start; padding: 12px 0; flex-direction: column; }
      .brand { width: 100%; flex-direction: column; align-items: flex-start; gap: 10px; }
      .main-nav { width: 100%; gap: 14px; }
      .nav { padding: 6px 0 8px; }
      .topbar-actions { justify-content: flex-start; width: 100%; }
      .page-head { grid-template-columns: 1fr; }
      main, .topbar-inner { width: min(100% - 24px, 1440px); }
      .host-status { justify-content: flex-start; }
      .modal-backdrop { padding: 12px; align-items: stretch; }
      .company-detail-modal { max-height: calc(100vh - 24px); }
      .company-profile { grid-template-columns: 1fr; }
      .company-profile-image, .company-profile-image img, .company-profile-fallback { min-height: 180px; }
    }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <a class="logo" href="/">JobPal</a>
        <nav class="main-nav">
          <a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav active" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <div class="topbar-actions">
        <span id="dbChip" class="topbar-pill">数据库连接中</span>
        <label class="theme-toggle" title="切换黑白模式">
          <span id="themeLabel">白色模式</span>
          <input id="themeSwitch" type="checkbox" onchange="toggleTheme(this.checked)" />
          <span class="switch-track" aria-hidden="true"></span>
        </label>
      </div>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>爬虫看板</h1>
        <div class="subline">
          <span id="generated">加载中</span>
          <span id="mode"></span>
          <span id="hostStatus" class="host-status"></span>
        </div>
      </div>
    </div>
    <div id="operationNotice" class="notice" style="display:none;"></div>
    <div class="metric-grid">
      <div class="card"><div class="metric-label">爬虫状态</div><div id="workerState" class="metric-value">-</div></div>
      <div class="card"><div class="metric-label">当前运行时长</div><div id="runtime" class="metric-value">-</div></div>
      <div class="card"><div class="metric-label">累计抓到</div><div id="found" class="metric-value">-</div></div>
      <div class="card"><div class="metric-label">累计写入</div><div id="added" class="metric-value">-</div></div>
      <a class="card" href="/api/admin/scraper/dashboard/jobs" style="text-decoration:none; color:inherit;"><div class="metric-label">活跃职位</div><div id="activeJobs" class="metric-value">-</div></a>
    </div>
    <div id="error" class="error"></div>
    <section>
      <h2>数据库连接诊断</h2>
      <div id="dbDiag" class="diag"></div>
    </section>

    <section style="margin-top:14px;">
      <div class="toolbar">
        <h2>爬虫类型状态</h2>
        <div class="toolbar-right">
          <button onclick="toggleSettingsPanel()">配置</button>
          <button onclick="restartWorker()">刷新本地 worker</button>
          <span class="muted small">手动运行本地爬虫；暂停后不会被手动触发，也不会被本地 worker 调度</span>
        </div>
      </div>
      <div id="crawlerTabs" class="segmented"></div>
      <p class="muted small">公司官网按业务分类运行：互联网/全球科技大厂、成长型硬科技、央国企/产业集团。不同类型可以同时跑，同一类型不会重复并发。</p>
      <div id="crawlerTypes"></div>
      <div id="settingsPanel" class="config-panel" style="display:none;">
        <div class="config-panel-header">
          <span>本地 worker 配置</span>
          <button onclick="toggleSettingsPanel(false)">关闭</button>
        </div>
        <table><tbody id="settings"></tbody></table>
      </div>
    </section>

    <section style="margin-top:14px;">
      <div class="toolbar">
        <h2>职位链接检查任务</h2>
        <div class="toolbar-right">
          <span class="muted small">检查数据库已有职位的结构完整性和外链质量，不合格就自动下架</span>
        </div>
      </div>
      <div id="jobLinkHealthTask"></div>
    </section>

    <section style="margin-top:14px;">
      <h2>最近运行记录</h2>
      <div id="recent"></div>
    </section>

    <section style="margin-top:14px;">
      <h2>按来源统计</h2>
      <div id="sources"></div>
    </section>

    <section style="margin-top:14px;">
      <div class="toolbar">
        <h2>全量候选名单</h2>
        <div class="toolbar-right">
          <span id="allCompanyCount" class="muted"></span>
        </div>
      </div>
      <div class="candidate-tools">
        <div class="prefetch-group">
          <button id="prefetchProfilesButton" onclick="prefetchCompanyProfiles(false)" title="后台抓取缺失或过期的公司画像并写入数据库">预抓取公司画像</button>
          <button id="prefetchAllProfilesButton" onclick="prefetchCompanyProfiles(true)" title="全量重新抓取当前白名单公司的公司画像，并逐家显示进度">全量预抓取公司画像</button>
          <span id="prefetchProfilesProgress" class="prefetch-progress"></span>
        </div>
        <div class="search-group">
          <input id="companySearch" class="candidate-search" type="search" placeholder="搜索公司名称" autocomplete="off" onkeydown="submitCompanySearch(event)" />
          <button class="search-button" onclick="renderAllCompanies(latestData || {})">搜索</button>
        </div>
      </div>
      <div id="allCompanies" class="company-list"></div>
      <div id="companyDetailModal" class="modal-backdrop" onclick="closeCompanyDetail(event)">
        <div id="companyDetail" class="company-detail-modal" role="dialog" aria-modal="true" aria-label="公司白名单详情" onclick="event.stopPropagation()">
          <div class="empty muted">正在加载详情。</div>
        </div>
      </div>
    </section>

    <details id="logsPanel" class="logs-panel" open>
      <summary>
        <span>本地日志</span>
        <span id="logMeta" class="muted small"></span>
      </summary>
      <div class="log-controls">
        <select id="logFile" onchange="renderLogs()">
          <option value="worker">本地爬虫 worker 日志</option>
        </select>
        <input id="logSearch" type="search" placeholder="搜索日志，例如 timeout / failed / saved / company id" oninput="renderLogs()" />
        <button onclick="clearLogSearch()">清空</button>
      </div>
      <pre id="logView" class="log-view">加载中</pre>
    </details>
  </main>
  <script>
    const statusUrl = "/api/admin/scraper/dashboard/status";
    const fmt = new Intl.NumberFormat("zh-CN");
    let latestData = null;
    let latestLogs = null;
    let selectedCrawlerType = "all";
    let selectedCrawlerIds = new Set();
    let noticeTimer = null;
    let loadInFlight = false;
    let showAllRecentRuns = false;
    let showAllSourceStats = false;
    let selectedCompanyId = null;
    let companyDetailCache = {};
    let whitelistCheckRunning = false;
    let prefetchPollTimer = null;
    const compactTableLimit = 10;
    const schedulePresets = {
      hourly: "每小时一次",
      every_2_hours: "每 2 小时一次",
      every_6_hours: "每 6 小时一次",
      daily: "每天一次",
      weekly: "每周一次",
    };

    function applyTheme(theme) {
      const nextTheme = theme === "dark" ? "dark" : "light";
      document.documentElement.dataset.theme = nextTheme;
      const switchEl = document.getElementById("themeSwitch");
      const labelEl = document.getElementById("themeLabel");
      if (switchEl) switchEl.checked = nextTheme === "dark";
      if (labelEl) labelEl.textContent = nextTheme === "dark" ? "黑色模式" : "白色模式";
    }

    function toggleTheme(checked) {
      const theme = checked ? "dark" : "light";
      applyTheme(theme);
      try {
        localStorage.setItem("jobpal-dashboard-theme", theme);
      } catch {}
    }

    function esc(value) {
      return String(value ?? "").replace(/[&<>"']/g, c => ({
        "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#039;"
      }[c]));
    }

    function time(value) {
      if (!value) return "-";
      const d = new Date(value);
      if (Number.isNaN(d.getTime())) return value;
      return d.toLocaleString("zh-CN", { hour12: false });
    }

    function bytes(value) {
      if (value === null || value === undefined) return "-";
      const units = ["B", "KB", "MB", "GB", "TB"];
      let num = Number(value);
      if (!Number.isFinite(num)) return "-";
      let unit = 0;
      while (Math.abs(num) >= 1024 && unit < units.length - 1) {
        num /= 1024;
        unit += 1;
      }
      return `${num.toFixed(unit === 0 ? 0 : 1)} ${units[unit]}`;
    }

    function pct(value) {
      if (value === null || value === undefined) return "-";
      const num = Number(value);
      if (!Number.isFinite(num)) return "-";
      return `${(num * 100).toFixed(1)}%`;
    }

    function duration(value) {
      if (value === null || value === undefined) return "-";
      let seconds = Math.max(0, Number(value) || 0);
      const days = Math.floor(seconds / 86400);
      seconds %= 86400;
      const hours = Math.floor(seconds / 3600);
      seconds %= 3600;
      const minutes = Math.floor(seconds / 60);
      if (days) return `${days}天 ${hours}小时`;
      if (hours) return `${hours}小时 ${minutes}分钟`;
      return `${minutes}分钟`;
    }

    function statusPill(status) {
      const cls = status === "running" ? "running" : status === "failed" ? "failed" : "completed";
      return `<span class="pill ${cls}">${esc(status || "-")}</span>`;
    }

    function showNotice(message, type = "", autoHideMs = type === "bad" ? 0 : 3000) {
      const notice = document.getElementById("operationNotice");
      if (!notice) return;
      if (noticeTimer) {
        clearTimeout(noticeTimer);
        noticeTimer = null;
      }
      notice.textContent = message;
      notice.className = `notice ${type}`;
      notice.style.display = message ? "block" : "none";
      if (message && autoHideMs > 0) {
        noticeTimer = setTimeout(() => {
          notice.style.display = "none";
          noticeTimer = null;
        }, autoHideMs);
      }
    }

    function setActionButtonsDisabled(disabled) {
      document.querySelectorAll("button").forEach(button => {
        if (button.dataset.originalDisabled === undefined) {
          button.dataset.originalDisabled = button.disabled ? "1" : "0";
        }
        button.disabled = disabled || button.dataset.originalDisabled === "1";
      });
      if (!disabled) {
        document.querySelectorAll("button").forEach(button => {
          delete button.dataset.originalDisabled;
        });
      }
    }

    function renderHostStatus(data) {
      const host = data.local_machine || {};
      const mem = host.memory || {};
      const disk = host.disk || {};
      const cpu = host.cpu_percent === null || host.cpu_percent === undefined ? "-" : `${host.cpu_percent}%`;
      const memory = mem.percent === null || mem.percent === undefined ? "-" : `${mem.percent}%`;
      const diskPct = disk.percent === null || disk.percent === undefined ? "-" : `${disk.percent}%`;
      const memoryTitle = [
        "本机非可回收内存占用",
        mem.used_bytes ? `已用 ${bytes(mem.used_bytes)}` : "",
        mem.available_bytes ? `可回收/可用 ${bytes(mem.available_bytes)}` : "",
        mem.source ? `口径 ${mem.source}` : "",
      ].filter(Boolean).join(" · ");
      document.getElementById("hostStatus").innerHTML = `
        <span class="host-chip" title="本机 CPU 占用">CPU ${esc(cpu)}</span>
        <span class="host-chip" title="${esc(memoryTitle)}">MEM ${esc(memory)}</span>
        <span class="host-chip" title="项目所在磁盘占用">DISK ${esc(diskPct)}</span>
      `;
    }

    function logsTable(logs, showAll = false) {
      if (!Array.isArray(logs)) return '<p class="muted">运行记录暂不可用</p>';
      if (!logs || logs.length === 0) return '<p class="muted">暂无记录</p>';
      const visible = showAll ? logs : logs.slice(0, compactTableLimit);
      const needsToggle = logs.length > compactTableLimit;
      const summary = needsToggle
        ? `显示 ${fmt.format(visible.length)} / ${fmt.format(logs.length)} 条`
        : `共 ${fmt.format(logs.length)} 条`;
      return `${tableTopline(summary, needsToggle, showAll, "toggleRecentRuns")}
      <div class="${showAll ? "table-scroll" : ""}"><table><thead><tr>
        <th>状态</th><th>爬虫类型</th><th>来源</th><th>抓到</th><th>写入</th><th>重复/更新</th><th>失败</th><th>耗时</th><th>开始</th><th>错误</th>
      </tr></thead><tbody>${visible.map(log => `<tr>
        <td>${statusPill(log.status)}</td>
        <td><strong>${esc(log.crawler_label || log.display_source || log.source)}</strong><div class="muted small">${esc(log.crawler_type || log.source || "-")}</div></td>
        <td><strong>${esc(log.display_source || log.source)}</strong>${log.company_hint ? `<div class="muted small">本批次：${esc(log.company_hint)}</div>` : ""}</td>
        <td>${fmt.format(log.total_found || 0)}</td>
        <td>${fmt.format(log.new_added || 0)}</td>
        <td>${fmt.format(log.updated || 0)}</td>
        <td>${fmt.format(log.failed || 0)}</td>
        <td>${esc(log.duration_human)}</td>
        <td>${time(log.started_at)}</td>
        <td class="small">${esc(log.error_message || "")}</td>
      </tr>`).join("")}</tbody></table></div>`;
    }

    function sourceTable(rows, showAll = false) {
      if (!rows || rows.length === 0) return '<p class="muted">暂无统计</p>';
      const visible = showAll ? rows : rows.slice(0, compactTableLimit);
      const needsToggle = rows.length > compactTableLimit;
      const summary = needsToggle
        ? `显示 ${fmt.format(visible.length)} / ${fmt.format(rows.length)} 个来源`
        : `共 ${fmt.format(rows.length)} 个来源`;
      return `${tableTopline(summary, needsToggle, showAll, "toggleSourceStats")}
      <div class="${showAll ? "table-scroll" : ""}"><table><thead><tr>
        <th>来源</th><th>运行次数</th><th>累计抓到</th><th>累计写入</th><th>重复/更新</th><th>最近开始</th>
      </tr></thead><tbody>${visible.map(row => `<tr>
        <td>${esc(row.source)}</td>
        <td>${fmt.format(row.runs || 0)}</td>
        <td>${fmt.format(row.total_found || 0)}</td>
        <td>${fmt.format(row.new_added || 0)}</td>
        <td>${fmt.format(row.updated || 0)}</td>
        <td>${time(row.last_started_at)}</td>
      </tr>`).join("")}</tbody></table></div>`;
    }

    function tableTopline(summary, needsToggle, showAll, toggleFn) {
      return `<div class="table-topline">
        <span class="muted small">${esc(summary)}</span>
        ${needsToggle ? `<button onclick="${toggleFn}()">${showAll ? "收起" : "展开全部"}</button>` : ""}
      </div>`;
    }

    function toggleRecentRuns() {
      showAllRecentRuns = !showAllRecentRuns;
      if (latestData) {
        document.getElementById("recent").innerHTML = logsTable(latestData.recent_logs || [], showAllRecentRuns);
      }
    }

    function toggleSourceStats() {
      showAllSourceStats = !showAllSourceStats;
      if (latestData) {
        document.getElementById("sources").innerHTML = sourceTable(latestData.stats?.by_source || [], showAllSourceStats);
      }
    }

    function dbDiagnostics(data) {
      const db = data.database || {};
      const tunnel = db.ssh_tunnel || {};
      const diag = db.diagnostics || {};
      const server = diag.server || {};
      const schema = diag.schema || {};
      const memory = diag.memory || {};
      const pressure = diag.pressure || {};
      const pressureText = pressure.level === "high" ? "高" : pressure.level === "medium" ? "中" : pressure.level === "low" ? "低" : "-";
      const pressureClass = pressure.level === "high" ? "bad" : pressure.level === "medium" ? "warn" : "ok";
      const summaryItems = [
        ["数据库", db.ok ? "正常" : "失败", db.ok ? "ok" : "bad"],
        ["压力", `${pressureText} · ${pressure.threads_running ?? "-"} 个执行中`, pressureClass],
        ["当前库大小", schema.total_bytes !== null && schema.total_bytes !== undefined ? `${bytes(schema.total_bytes)}（表 ${fmt.format(schema.table_count || 0)} 张）` : "-", ""],
        ["连接数", pressure.max_connections ? `${fmt.format(pressure.threads_connected || 0)} / ${fmt.format(pressure.max_connections)}（${pct(pressure.connection_pressure)}）` : "-", pressureClass],
        ["Buffer Pool", memory.innodb_buffer_pool_size_bytes ? `${bytes(memory.innodb_buffer_pool_used_bytes)} / ${bytes(memory.innodb_buffer_pool_size_bytes)}` : "-", ""],
      ];
      const detailItems = [
        ["SSH 隧道", tunnel.enabled ? (tunnel.active ? `已连接 127.0.0.1:${tunnel.local_bind_port}` : `未连接：${tunnel.error || "-"}`) : "未启用", tunnel.active ? "ok" : "bad"],
        ["当前 DB URL", db.db_url || "-", ""],
        ["数据库实例", server.database_name ? `${server.database_name} · ${server.hostname || "-"}:${server.port || "-"}` : "-", ""],
        ["MySQL 版本", server.version ? `${server.version} · ${server.version_comment || ""}` : "-", ""],
        ["库数据 / 索引", `${bytes(schema.data_bytes)} / ${bytes(schema.index_bytes)}`, ""],
        ["压力判断", `${pressureText} · ${(pressure.reasons || []).join("；") || "-"}`, pressureClass],
        ["执行中线程", pressure.threads_running !== null && pressure.threads_running !== undefined ? `${fmt.format(pressure.threads_running || 0)} 个` : "-", pressure.threads_running >= 8 ? "bad" : pressure.threads_running >= 3 ? "warn" : "ok"],
        ["启动以来 QPS", pressure.qps_since_start !== null && pressure.qps_since_start !== undefined ? `${pressure.qps_since_start}，慢查询 ${fmt.format(pressure.slow_queries_since_start || 0)} 次` : "-", ""],
        ["运行时长", duration(pressure.uptime_seconds), ""],
        ["InnoDB Buffer Pool", memory.innodb_buffer_pool_size_bytes ? `${bytes(memory.innodb_buffer_pool_used_bytes)} / ${bytes(memory.innodb_buffer_pool_size_bytes)}（${pct(memory.innodb_buffer_pool_usage)}）` : "-", ""],
        ["Buffer 命中率", memory.innodb_buffer_pool_hit_rate !== null && memory.innodb_buffer_pool_hit_rate !== undefined ? pct(memory.innodb_buffer_pool_hit_rate) : "-", memory.innodb_buffer_pool_hit_rate < 0.95 ? "warn" : "ok"],
        ["MySQL 已分配内存", memory.mysql_allocated_bytes !== null && memory.mysql_allocated_bytes !== undefined ? bytes(memory.mysql_allocated_bytes) : "不可用", ""],
        ["服务器整机内存", memory.server_total_bytes ? bytes(memory.server_total_bytes) : (memory.server_total_note || "MySQL 账号无法读取"), "warn"],
      ];
      const itemHtml = (items, extraClass = "") => items.map(([label, value, cls]) => `
        <div class="diag-item ${extraClass}">
          <div class="metric-label">${esc(label)}</div>
          <div class="${cls} small" style="margin-top:6px; overflow-wrap:anywhere;">${esc(value)}</div>
        </div>
      `).join("");
      document.getElementById("dbDiag").innerHTML = `
        <div class="diag-summary">${itemHtml(summaryItems, "compact")}</div>
        <details class="diag-details">
          <summary>展开完整数据库诊断</summary>
          <div class="diag-detail-grid">${itemHtml(detailItems)}</div>
        </details>
      `;
    }

    function renderCrawlerTypes(data) {
      const rows = data.stats?.crawler_types || [];
      const availableIds = new Set(rows.map(row => row.id));
      selectedCrawlerIds = new Set([...selectedCrawlerIds].filter(id => availableIds.has(id)));
      const tabs = [{ id: "all", label: "全部" }, ...rows.map(row => ({ id: row.id, label: row.label }))];
      document.getElementById("crawlerTabs").innerHTML = tabs.map(tab => `
        <button class="${selectedCrawlerType === tab.id ? "active" : ""}" data-crawler-type="${esc(tab.id)}">${esc(tab.label)}</button>
      `).join("");
      document.querySelectorAll("#crawlerTabs button").forEach(button => {
        button.onclick = () => selectCrawlerType(button.dataset.crawlerType || "all");
      });
      const visible = selectedCrawlerType === "all" ? rows : rows.filter(row => row.id === selectedCrawlerType);
      if (visible.length === 0) {
        document.getElementById("crawlerTypes").innerHTML = '<p class="muted">暂无爬虫类型配置</p>';
        return;
      }
      document.getElementById("crawlerTypes").innerHTML = `
        <div class="toolbar">
          <div class="toolbar-left">
            <button onclick="toggleVisibleCrawlerSelection(true)">全选当前</button>
            <button onclick="toggleVisibleCrawlerSelection(false)">清空选择</button>
            <span class="muted small">已选 ${fmt.format(selectedCrawlerIds.size)} 个</span>
          </div>
          <div class="toolbar-right">
            <button class="primary" onclick="runSelectedCrawlers()" ${selectedCrawlerIds.size ? "" : "disabled"} title="批量运行已选择的爬虫">▶ 批量运行</button>
          </div>
        </div>
        <table class="crawler-table"><thead><tr>
        <th class="select-cell">选择</th><th class="crawler-name-cell">爬虫</th><th class="crawler-state-cell">当前状态</th><th class="crawler-time-cell">上次运行时间</th><th class="crawler-schedule-cell">自动运行</th><th class="action-cell">操作</th><th class="crawler-total-cell">累计</th><th class="crawler-remark-cell">包含公司/备注</th>
      </tr></thead><tbody>${visible.map(row => `<tr>
        <td><input class="crawler-select" type="checkbox" ${selectedCrawlerIds.has(row.id) ? "checked" : ""} ${canSelectCrawler(row) ? "" : "disabled"} onchange='setCrawlerSelected(${JSON.stringify(row.id)}, this.checked)' title="选择 ${esc(row.label)}"></td>
        <td><strong>${esc(row.label)}</strong><div class="muted small">${esc(row.id)} · ${row.kind === "company_batch" ? "公司官网" : "平台爬虫"}</div></td>
        <td>${crawlerState(row, data)}</td>
        <td>${time(row.last_run_at || row.last_started_at)}</td>
        <td>${crawlerScheduleControls(row)}</td>
        <td class="action-cell">${crawlerActions(row, data)}</td>
        <td>${crawlerCumulative(row)}</td>
        <td>${crawlerRemark(row)}</td>
      </tr>`).join("")}</tbody></table>`;
    }

    function renderJobLinkHealthTask(data) {
      const task = data.job_link_health_task || {};
      const options = Object.entries(schedulePresets).map(([value, label]) => `
        <option value="${esc(value)}" ${task.frequency === value ? "selected" : ""}>${esc(label)}</option>
      `).join("");
      const status = task.running
        ? `<span class="pill running">运行中</span>`
        : task.last_status === "completed"
          ? `<span class="pill">空闲</span>`
          : `<span class="pill">${esc(task.last_status || "空闲")}</span>`;
      document.getElementById("jobLinkHealthTask").innerHTML = `
        <table><thead><tr>
          <th>任务</th><th>当前状态</th><th>上次运行时间</th><th>自动运行</th><th class="action-cell">操作</th><th>累计检查</th><th>最近结果/备注</th>
        </tr></thead><tbody><tr>
          <td>
            <strong>${esc(task.label || "职位健康检查")}</strong>
            <div class="muted small">job_link_health_check · 数据库任务</div>
          </td>
          <td>
            ${status}
            <div class="small" style="margin-top:6px;">上次完成：${time(task.last_finished_at)}</div>
            <div class="muted small">${task.running ? `已运行 ${esc(task.runtime_human || "-")}` : `开始时间：${time(task.started_at)}`}</div>
          </td>
          <td>${time(task.last_run_at || task.last_finished_at || task.started_at)}</td>
          <td>
            <div class="schedule-controls">
              <label class="switch small" title="${task.auto_enabled ? "关闭自动运行" : "开启自动运行"}">
                <input type="checkbox" ${task.auto_enabled ? "checked" : ""} onchange='setJobLinkHealthSchedule({ enabled: this.checked })'>
                <span class="switch-track" aria-hidden="true"></span>
                <span class="switch-label">自动</span>
              </label>
              <select ${task.auto_enabled ? "" : "disabled"} onchange='setJobLinkHealthSchedule({ frequency: this.value })'>
                ${options}
              </select>
              <div class="muted small">${task.auto_enabled ? `按${esc(task.frequency_label || "-")}运行` : "不自动运行"}</div>
            </div>
          </td>
          <td>
            <div class="actions">
              <button class="icon-button primary" onclick='runJobLinkHealthOnce()' ${task.running ? "disabled" : ""} title="运行一次">▶</button>
              ${task.auto_enabled
                ? `<button class="icon-button danger" onclick='setJobLinkHealthSchedule({ enabled: false })' title="暂停">⏸</button>`
                : `<button class="icon-button" onclick='setJobLinkHealthSchedule({ enabled: true })' title="恢复">↻</button>`}
            </div>
            <div class="muted small">${task.running ? "正在执行，完成后会刷新结果" : "立即触发一次数据库职位健康检查"}</div>
          </td>
          <td>
            ${fmt.format(task.checked || 0)}
          </td>
          <td>
            <div class="small">可用 ${fmt.format(task.ok || 0)} · 失效 ${fmt.format(task.invalid || 0)} · 错误 ${fmt.format(task.error || 0)}</div>
            <div class="muted small">${esc(task.description || "")}</div>
          </td>
        </tr></tbody></table>
      `;
    }

    function runningCompanyText(row) {
      if (!row.current_company_name && !row.current_company_id) return "";
      const company = row.current_company_name || row.current_company_id;
      const progress = row.current_company_index && row.target_company_count
        ? ` · ${fmt.format(row.current_company_index)} / ${fmt.format(row.target_company_count)}`
        : "";
      return `当前：${company}${progress}`;
    }

    function crawlerProgressText(row) {
      const progress = row.progress || {};
      const total = Number(progress.target_count || (Array.isArray(row.companies) ? row.companies.length : 0));
      const nextIndex = Number(progress.next_index || 0);
      if (!total || !progress.resume_available) return "";
      const nextCompany = progress.next_company_name || progress.next_company_id || "";
      const nextDisplay = progress.next_display_index || (nextIndex + 1);
      return `已完成 ${fmt.format(nextIndex)} / ${fmt.format(total)}${nextCompany ? ` · 下个：${nextCompany} (${fmt.format(nextDisplay)}/${fmt.format(total)})` : ""}`;
    }

    function canSelectCrawler(row) {
      return !!row.enabled && !row.mocked && !row.running;
    }

    function crawlerScheduleControls(row) {
      const sourceArg = JSON.stringify(row.id);
      const disabled = row.mocked || !row.enabled;
      const options = Object.entries(schedulePresets).map(([value, label]) => `
        <option value="${esc(value)}" ${row.frequency === value ? "selected" : ""}>${esc(label)}</option>
      `).join("");
      return `<div class="schedule-controls">
        <label class="switch small" title="${row.auto_enabled ? "关闭自动运行" : "开启自动运行"}">
          <input type="checkbox" ${row.auto_enabled ? "checked" : ""} ${disabled ? "disabled" : ""} onchange='setCrawlerSchedule(${sourceArg}, { enabled: this.checked })'>
          <span class="switch-track" aria-hidden="true"></span>
          <span class="switch-label">自动</span>
        </label>
        <select ${disabled || !row.auto_enabled ? "disabled" : ""} onchange='setCrawlerSchedule(${sourceArg}, { frequency: this.value })' title="定时任务频率">
          ${options}
        </select>
        <div class="muted small">${row.auto_enabled ? `按${esc(row.frequency_label || schedulePresets[row.frequency] || "当前频率")}运行` : "不自动运行"}</div>
      </div>`;
    }

    function crawlerState(row, data) {
      if (row.running) {
        const pausing = !!row.pause_requested;
        return `<span class="pill ${pausing ? "warn" : "running"}">${pausing ? "暂停中" : "运行中"}</span>
          <div class="small" style="margin-top:6px;">开始：${time(row.last_started_at)}</div>
          <div class="muted small">已运行：${esc(row.last_duration_human || "-")}</div>
          ${runningCompanyText(row) ? `<div class="muted small">${esc(runningCompanyText(row))}</div>` : ""}
          <div class="muted small">本轮抓到 ${fmt.format(row.running_total_found || 0)}，本轮新增 ${fmt.format(row.running_new_added || 0)}</div>
          ${pausing ? '<div class="muted small">当前公司完成后暂停，可继续恢复。</div>' : ""}`;
      }
      if (row.mocked) return '<span class="pill failed">暂不可用</span>';
      const progressText = crawlerProgressText(row);
      if (row.progress_status === "paused" && row.resume_available) {
        return `<span class="pill warn">已暂停</span>${progressText ? `<div class="muted small" style="margin-top:6px;">${esc(progressText)}</div>` : ""}`;
      }
      if (row.progress_status === "interrupted" && row.resume_available) {
        return `<span class="pill failed">异常中断</span>${progressText ? `<div class="muted small" style="margin-top:6px;">${esc(progressText)}</div>` : ""}`;
      }
      if (row.resume_available) {
        return `<span class="pill warn">可恢复</span>${progressText ? `<div class="muted small" style="margin-top:6px;">${esc(progressText)}</div>` : ""}`;
      }
      if (!row.enabled) return '<span class="pill">已暂停</span>';
      return '<span class="pill">空闲</span>';
    }

    function crawlerCumulative(row) {
      return `<div class="crawler-cumulative">
        <div><strong>${fmt.format(row.total_found || 0)}</strong><span>抓到</span></div>
        <div><strong>${fmt.format(row.new_added || 0)}</strong><span>写入</span></div>
      </div>`;
    }

    function crawlerLastResult(row) {
      const result = row.last_run_result;
      if (!result) return '<span class="muted small">暂无记录</span>';
      const status = result.status || "";
      const bad = ["failed", "budget_exceeded"].includes(status) || status.startsWith("skipped") || status === "disabled";
      const warn = status === "mocked" || status.startsWith("delayed");
      const cls = bad ? "failed" : warn ? "warn" : "";
      const counts = [];
      const companyTotal = Array.isArray(row.companies) ? row.companies.length : 0;
      const processedCompanies = Number(result.processed_company_count || 0);
      if (companyTotal > 0) counts.push(`公司 ${fmt.format(processedCompanies)}/${fmt.format(companyTotal)}`);
      if (Number(result.total_found || 0) > 0) counts.push(`抓到 ${fmt.format(result.total_found || 0)}`);
      if (Number(result.saved_total || 0) > 0) counts.push(`写入 ${fmt.format(result.saved_total || 0)}`);
      if (Number(result.failure_count || 0) > 0) counts.push(`失败 ${fmt.format(result.failure_count || 0)}`);
      if (result.duration_human) counts.push(`耗时 ${result.duration_human}`);
      return `<div>
        <span class="pill ${cls}">${esc(result.status_label || status || "-")}</span>
        ${result.manual ? '<span class="muted small">手动</span>' : ""}
        ${counts.length ? `<div class="small" style="margin-top:6px;">${esc(counts.join(" · "))}</div>` : ""}
        ${result.reason ? `<div class="muted small" style="max-width:280px;">${esc(result.reason)}</div>` : ""}
      </div>`;
    }

    function crawlerActions(row, data) {
      const sourceArg = JSON.stringify(row.id);
      if (row.running) {
        const pauseButton = row.kind === "company_batch"
          ? `<button class="icon-button" onclick='pauseCrawlerRun(${sourceArg})' ${row.pause_requested ? "disabled" : ""} title="暂停：当前公司完成后停在进度点">⏸</button>`
          : "";
        return `<div class="actions">
          ${pauseButton}
          <button class="icon-button danger" onclick='abortCrawlerRun(${sourceArg})' title="中止：下次可从已完成进度后恢复">■</button>
        </div>`;
      }
      const canRun = row.enabled && !row.mocked;
      const runTitle = row.resume_available ? "从上次进度恢复" : "运行一次";
      const runIcon = row.resume_available ? "↻" : "▶";
      const secondary = row.enabled
        ? `<button class="icon-button danger" onclick='setCrawlerEnabled(${sourceArg}, false)' title="停用爬虫">⏸</button>`
        : `<button class="icon-button" onclick='setCrawlerEnabled(${sourceArg}, true)' ${row.mocked ? "disabled" : ""} title="启用爬虫">↻</button>`;
      return `<div class="actions">
        <button class="icon-button primary" onclick='runCrawlerOnce(${sourceArg})' ${canRun ? "" : "disabled"} title="${runTitle}">${runIcon}</button>
        ${secondary}
      </div>`;
    }

    function crawlerRemark(row) {
      if (row.mocked) {
        return `<div class="crawler-remark">
          <div class="crawler-remark-summary muted">当前配置为 mock，运行按钮不可用。</div>
          ${crawlerMoreDetails(row)}
        </div>`;
      }
      if (row.kind !== "company_batch") {
        return `<div class="crawler-remark">
          <div class="crawler-remark-summary">${esc(row.description || "平台型爬虫，不使用公司白名单")}</div>
          ${crawlerMoreDetails(row)}
        </div>`;
      }
      const companies = row.companies || [];
      const preview = companies.slice(0, 3).map(companyMini).join("");
      const remainingCount = Math.max(0, companies.length - 3);
      const companyDetails = companies.length
        ? `<div><strong>公司列表</strong><div class="company-strip">${companies.map(companyMini).join("")}</div></div>`
        : "";
      return `<div class="crawler-remark">
        <div class="crawler-remark-summary">${esc(row.description || "")}</div>
        <div class="crawler-remark-meta">${fmt.format(companies.length)} 家公司${remainingCount ? ` · 默认展示 3 家` : ""}</div>
        ${preview ? `<div class="company-strip">${preview}${remainingCount ? `<span class="company-mini"><strong>+${fmt.format(remainingCount)}</strong></span>` : ""}</div>` : ""}
        ${crawlerMoreDetails(row, companyDetails)}
      </div>`;
    }

    function companyMini(company) {
      return `<div class="company-mini" title="${esc(company.name || company.id)}">
        <strong>${esc(company.id)}</strong>
      </div>`;
    }

    function crawlerMoreDetails(row, extraHtml = "") {
      const hasResult = !!row.last_run_result;
      const body = [
        hasResult ? `<div><strong>上次运行结果</strong><div style="margin-top:4px;">${crawlerLastResult(row)}</div></div>` : "",
        row.description ? `<div><strong>备注</strong><div>${esc(row.description)}</div></div>` : "",
        extraHtml
      ].filter(Boolean).join("");
      if (!body) return "";
      return `<details class="crawler-more">
        <summary>展开更多</summary>
        <div class="crawler-more-body">${body}</div>
      </details>`;
    }

    function setCrawlerSelected(source, checked) {
      if (checked) selectedCrawlerIds.add(source);
      else selectedCrawlerIds.delete(source);
      if (latestData) renderCrawlerTypes(latestData);
    }

    function toggleVisibleCrawlerSelection(checked) {
      if (!latestData) return;
      const rows = latestData.stats?.crawler_types || [];
      const visible = selectedCrawlerType === "all" ? rows : rows.filter(row => row.id === selectedCrawlerType);
      visible.filter(canSelectCrawler).forEach(row => {
        if (checked) selectedCrawlerIds.add(row.id);
        else selectedCrawlerIds.delete(row.id);
      });
      renderCrawlerTypes(latestData);
    }

    async function parseApiResponse(res) {
      const contentType = res.headers.get("content-type") || "";
      if (contentType.includes("application/json")) {
        return await res.json();
      }
      const text = await res.text();
      return {
        error: text.trim() || `HTTP ${res.status}`,
        status: res.status,
      };
    }

    async function setCrawlerEnabled(source, enabled) {
      try {
        const res = await fetch("/api/admin/scraper/dashboard/control", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source, enabled })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        document.getElementById("error").textContent = enabled ? "已启用。现在可以手动运行一次。" : "已停用。这个爬虫不会被手动触发，也不会被本地 worker 调度。";
        await load();
      } catch (err) {
        document.getElementById("error").textContent = `控制失败：${err.message}`;
      }
    }

    async function setJobLinkHealthSchedule(update) {
      try {
        const payload = { source: "job_link_health_check", ...update };
        const path = Object.prototype.hasOwnProperty.call(update, "frequency")
          ? "/api/admin/scraper/dashboard/schedule"
          : "/api/admin/scraper/dashboard/control";
        const res = await fetch(path, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(payload),
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        if (data.restart_required) {
          const reason = data.worker_refresh?.error ? `：${data.worker_refresh.error}` : "";
          showNotice(`职位链接检查任务配置已保存，但自动刷新本地 worker 失败${reason}。请点击“刷新本地 worker”让配置生效。`, "bad", 0);
        } else {
          showNotice("职位链接检查任务配置已更新，并已刷新本地 worker。", "ok", 5000);
        }
        await load();
      } catch (err) {
        showNotice(`职位链接检查任务配置失败：${err.message}`, "bad", 0);
      }
    }

    async function runJobLinkHealthOnce() {
      try {
        const res = await fetch("/api/admin/scraper/dashboard/run-once", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source: "job_link_health_check" }),
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        showNotice("职位链接检查任务已启动", "ok");
        await load();
      } catch (err) {
        showNotice(`职位链接检查任务启动失败：${err.message}`, "bad", 0);
      }
    }

    async function setCrawlerSchedule(source, patch) {
      try {
        showNotice("正在保存定时任务设置...", "");
        const res = await fetch("/api/admin/scraper/dashboard/schedule", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source, ...patch })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        if (data.restart_required) {
          const reason = data.worker_refresh?.error ? `：${data.worker_refresh.error}` : "";
          showNotice(`已保存定时任务设置，但自动刷新本地 worker 失败${reason}。请点击“刷新本地 worker”让新频率生效。`, "bad", 0);
        } else {
          showNotice("已保存定时任务设置，并已刷新本地 worker。下一次会按当前频率自动触发。", "ok", 5000);
        }
        await load();
      } catch (err) {
        showNotice(`保存定时任务失败：${err.message}`, "bad");
      }
    }

    async function runCrawlerOnce(source) {
      try {
        showNotice("正在发送运行请求...", "");
        const res = await fetch("/api/admin/scraper/dashboard/run-once", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        showNotice(`已启动 ${source}`, "ok");
        setTimeout(load, 1200);
      } catch (err) {
        showNotice(`运行失败：${err.message}`, "bad");
      }
    }

    async function pauseCrawlerRun(source) {
      try {
        showNotice(`正在请求暂停 ${source}...`, "");
        const res = await fetch("/api/admin/scraper/dashboard/pause", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        showNotice(`已请求暂停 ${source}，当前公司完成后会停在进度点。`, "ok");
        setTimeout(load, 800);
      } catch (err) {
        showNotice(`暂停失败：${err.message}`, "bad");
      }
    }

    async function abortCrawlerRun(source) {
      try {
        showNotice(`正在中止 ${source}...`, "");
        const res = await fetch("/api/admin/scraper/dashboard/abort", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        showNotice(`已中止 ${source}`, "ok");
        setTimeout(load, 1200);
      } catch (err) {
        showNotice(`中止失败：${err.message}`, "bad");
      }
    }

    async function runSelectedCrawlers() {
      const sources = [...selectedCrawlerIds];
      if (sources.length === 0) return;
      setActionButtonsDisabled(true);
      try {
        showNotice(`正在批量运行 ${sources.length} 个爬虫...`, "");
        const res = await fetch("/api/admin/scraper/dashboard/run-once", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ sources })
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        const started = data.sources || [];
        started.forEach(source => selectedCrawlerIds.delete(source));
        showNotice(
          `已启动 ${started.length} 个爬虫`,
          "ok",
          3000
        );
        setTimeout(load, 1200);
      } catch (err) {
        showNotice(`批量运行失败：${err.message}`, "bad");
      } finally {
        setActionButtonsDisabled(false);
      }
    }

    async function restartWorker() {
      setActionButtonsDisabled(true);
      try {
        showNotice("正在刷新本地 worker...", "");
        const res = await fetch("/api/admin/scraper/dashboard/worker/restart", {
          method: "POST",
          headers: { "Content-Type": "application/json" }
        });
        const data = await parseApiResponse(res);
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        showNotice("本地 worker 已刷新。稍后查看运行态和日志。", "ok");
        setTimeout(load, 2500);
      } catch (err) {
        showNotice(`刷新本地 worker 失败：${err.message}`, "bad");
      } finally {
        setActionButtonsDisabled(false);
      }
    }

    function selectCrawlerType(id) {
      selectedCrawlerType = id;
      if (latestData) {
        renderCrawlerTypes(latestData);
      }
    }

    function companyClassName(company, extra = "") {
      return [
        "company",
        extra,
        company.in_whitelist ? "in-whitelist" : "",
        company.whitelist_incomplete ? "whitelist-incomplete" : "",
        selectedCompanyId === company.id ? "selected" : "",
      ].filter(Boolean).join(" ");
    }

    function companyCard(company) {
      const url = company.url ? `<a class="small truncate" href="${esc(company.url)}" target="_blank" rel="noreferrer">${esc(company.url)}</a>` : "";
      return `<div class="${companyClassName(company)}"><strong title="${esc(company.id)}">${esc(company.name)}</strong><div class="muted small">${esc(company.id)}</div>${company.in_whitelist === false ? '<span class="pill">未在白名单</span>' : ''}${url}</div>`;
    }

    function highlight(text, query) {
      const escaped = esc(text);
      if (!query) return escaped;
      const safeQuery = query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      try {
        return escaped.replace(new RegExp(safeQuery, "gi"), match => `<mark>${match}</mark>`);
      } catch {
        return escaped;
      }
    }

    function renderLogs() {
      if (!latestLogs) return;
      const selected = document.getElementById("logFile").value;
      const query = document.getElementById("logSearch").value.trim();
      const log = latestLogs?.[selected] || {};
      const lines = log.lines || [];
      const filtered = query
        ? lines.filter(line => line.toLowerCase().includes(query.toLowerCase()))
        : lines;
      document.getElementById("logMeta").textContent = `${selected} · ${log.exists ? fmt.format(log.size_bytes || 0) + " bytes" : "文件不存在"} · ${filtered.length}/${lines.length} 行`;
      if (log.error) {
        document.getElementById("logView").innerHTML = `读取日志失败：${esc(log.error)}`;
        return;
      }
      if (!log.exists) {
        document.getElementById("logView").textContent = `日志文件不存在：${log.path || "-"}\n\n这通常表示本地 scraper worker 还没启动，或启动后还没写第一行日志。\n可以运行：/Users/stev/Projects/jobPal/JobPal-backend/scripts/local/start_local_scraper_stack.sh`;
        return;
      }
      if (filtered.length === 0) {
        document.getElementById("logView").textContent = query ? "没有匹配的日志" : "日志为空";
        return;
      }
      const view = document.getElementById("logView");
      view.innerHTML = filtered.map(line => `<span class="log-line ${logLevelClass(line)}">${highlight(line, query)}</span>`).join("");
      view.scrollTop = view.scrollHeight;
    }

    function logLevelClass(line) {
      const text = String(line || "");
      if (/\|\s*(ERROR|CRITICAL|FATAL)\s*\|/i.test(text) || /\b(error|exception|traceback|failed|失败)\b/i.test(text)) return "error";
      if (/\|\s*(WARN|WARNING)\s*\|/i.test(text) || /\b(warn|warning|timeout|stale|skipped|跳过|警告)\b/i.test(text)) return "warn";
      if (/\|\s*DEBUG\s*\|/i.test(text) || /\bdebug\b/i.test(text)) return "debug";
      if (/\|\s*INFO\s*\|/i.test(text) || /\binfo\b/i.test(text)) return "info";
      return "";
    }

    function clearLogSearch() {
      document.getElementById("logSearch").value = "";
      renderLogs();
    }

    function submitCompanySearch(event) {
      if (event.key === "Enter") renderAllCompanies(latestData || {});
    }

    function showCompanyDetailModal() {
      document.getElementById("companyDetailModal")?.classList.add("open");
      document.body.style.overflow = "hidden";
    }

    function closeCompanyDetail(event) {
      if (event && event.target && event.target.id !== "companyDetailModal") return;
      document.getElementById("companyDetailModal")?.classList.remove("open");
      document.body.style.overflow = "";
    }

    function renderAllCompanies(data) {
      const companies = data.all_companies || [];
      const query = (document.getElementById("companySearch")?.value || "").trim().toLowerCase();
      const filtered = query
        ? companies.filter(company => [company.name, company.name_en, company.id].some(value => String(value || "").toLowerCase().includes(query)))
        : companies;
      const inCount = companies.filter(company => company.in_whitelist).length;
      const integratedCount = companies.filter(company => company.integrated).length;
      document.getElementById("allCompanyCount").textContent = query
        ? `${filtered.length} / ${companies.length} 家候选 · ${inCount} 家白名单`
        : `${companies.length} 家候选 · ${integratedCount} 家已接入 · ${inCount} 家在当前白名单`;
      document.getElementById("allCompanies").innerHTML = filtered.length ? filtered.map(company => `
        <button class="${companyClassName(company, "clickable")}" onclick='openCompanyDetail(${JSON.stringify(company.id)})'>
          <div class="company-title-row">
            <strong title="${esc(company.id)}">${esc(company.name)}</strong>
            <span class="company-condition">${conditionCountText(company)}</span>
          </div>
          <div class="muted small">${esc(company.id)}</div>
          <div class="muted small">${esc(company.group || company.category || "-")} · 画像 ${esc(profileStatusText(company.profile))}</div>
        </button>
      `).join("") : '<div class="empty muted">没有匹配的公司。</div>';
    }

    function profileStatusText(profile) {
      if (!profile || profile.status === "pending") return "待抓取";
      const stale = profile.stale ? "过期" : "";
      const confidence = profile.confidence ? `/${profile.confidence}` : "";
      return `${profile.status}${confidence}${stale ? `/${stale}` : ""}`;
    }

    function conditionCountText(company) {
      const count = company.condition_count || null;
      if (!count || count.total === undefined || count.passed === undefined) {
        return "-";
      }
      return `${fmt.format(count.passed)}/${fmt.format(count.total)}`;
    }

    async function openCompanyDetail(companyId, refresh = false) {
      selectedCompanyId = companyId;
      renderAllCompanies(latestData || {});
      const panel = document.getElementById("companyDetail");
      showCompanyDetailModal();
      panel.innerHTML = '<div class="empty muted">正在加载详情；点击重新验证会现场检查准入条件...</div>';
      try {
        const cacheKey = `${companyId}:${refresh ? "refresh" : "cache"}`;
        let data = refresh ? null : companyDetailCache[cacheKey];
        if (!data) {
          const res = await fetch(`/api/admin/scraper/dashboard/companies/${encodeURIComponent(companyId)}/detail${refresh ? "?refresh=true" : ""}`, { cache: "no-store" });
          data = await res.json();
          if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
          companyDetailCache[cacheKey] = data;
        }
        renderCompanyDetail(data);
      } catch (err) {
        panel.innerHTML = `<div class="error">详情加载失败：${esc(err.message)}</div>`;
      }
    }

    async function checkAllWhitelistCompanies() {
      if (!latestData || whitelistCheckRunning) return;
      if (latestData?.whitelist?.rebuild_mocked) {
        showNotice("白名单扩充/重算任务当前处于 mock 关闭状态；如需恢复，请设置 SCRAPER_MOCK_WHITELIST_REBUILD=false 后重启 dashboard。", "", 0);
        return;
      }
      const companies = (latestData.all_companies || []).filter(company => company.in_whitelist);
      if (!companies.length) return;
      const integratedCount = (latestData.all_companies || []).filter(company => company.integrated).length;
      if (!window.confirm(`将强制检查 ${integratedCount} 家已接入公司。满足新条件的公司会加入白名单，不满足的会立即移出白名单。继续吗？`)) return;
      whitelistCheckRunning = true;
      setActionButtonsDisabled(true);
      try {
        showNotice(`正在重算 ${integratedCount} 家已接入公司；满足会加入，不满足会移出...`, "", 0);
        const res = await fetch("/api/admin/scraper/dashboard/companies/rebuild-whitelist", { method: "POST", cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        if (data.mocked) {
          showNotice(data.message || "白名单扩充/重算任务当前处于 mock 关闭状态。", "", 0);
          return;
        }
          companyDetailCache = {};
        selectedCompanyId = null;
        await load();
        showNotice(`白名单重算完成：检查 ${data.checked} 家，满足 ${data.eligible} 家，新增 ${data.added} 家，移出 ${data.removed} 家`, data.removed ? "bad" : "ok", 0);
      } catch (err) {
        showNotice(`白名单检查中断：${err.message}`, "bad", 0);
      } finally {
        whitelistCheckRunning = false;
        setActionButtonsDisabled(false);
      }
    }

    async function refreshCompanyProfile(companyId) {
      const targetId = companyId || selectedCompanyId;
      if (!targetId) return;
      setActionButtonsDisabled(true);
      try {
        showNotice(`正在抓取 ${targetId} 的公司画像并写入数据库...`, "", 0);
        const res = await fetch(`/api/admin/scraper/dashboard/companies/${encodeURIComponent(targetId)}/profile/refresh`, { method: "POST", cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        companyDetailCache = {};
        await openCompanyDetail(targetId, false);
        await load();
        showNotice(`公司画像已写入数据库：${targetId}`, data.profile?.status === "ok" ? "ok" : "", 3500);
      } catch (err) {
        showNotice(`公司画像抓取失败：${err.message}`, "bad", 0);
      } finally {
        setActionButtonsDisabled(false);
      }
    }

    function updatePrefetchProgress(status) {
      const progressEl = document.getElementById("prefetchProfilesProgress");
      const buttonEl = document.getElementById("prefetchProfilesButton");
      const allButtonEl = document.getElementById("prefetchAllProfilesButton");
      const running = !!status?.running;
      if (buttonEl) buttonEl.disabled = running;
      if (allButtonEl) allButtonEl.disabled = running;
      if (progressEl) {
        progressEl.className = `prefetch-progress ${running ? "running" : ""}`;
        if (running) {
          const current = status.current_company_name || status.current_company_id || "";
          progressEl.textContent = `${status.progress_text || "0/0"}${current ? ` · ${current}` : ""}`;
        } else if (status?.total) {
          progressEl.textContent = status.progress_text || `${status.processed || 0}/${status.total || 0}`;
        } else {
          progressEl.textContent = "";
        }
      }
      if (!running && prefetchPollTimer) {
        clearInterval(prefetchPollTimer);
        prefetchPollTimer = null;
      }
    }

    async function pollPrefetchStatus(forceReloadOnDone = false) {
      try {
        const res = await fetch("/api/admin/scraper/dashboard/company-profiles/prefetch/status", { cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        const wasRunning = !!latestData?.company_profile_prefetch?.running;
        latestData = latestData ? { ...latestData, company_profile_prefetch: data.status } : latestData;
        updatePrefetchProgress(data.status);
        if (!data.status?.running && wasRunning) {
          companyDetailCache = {};
          if (forceReloadOnDone) await load();
          const failed = Number(data.status?.failed || 0);
          showNotice(
            `公司画像预抓取完成：${data.status?.progress_text || ""}，成功 ${data.status?.succeeded || 0} 家，失败 ${failed} 家`,
            failed ? "bad" : "ok",
            failed ? 0 : 5000
          );
        }
      } catch (err) {
        showNotice(`公司画像预抓取状态刷新失败：${err.message}`, "bad", 5000);
      }
    }

    function startPrefetchPolling() {
      if (prefetchPollTimer) return;
      prefetchPollTimer = setInterval(() => pollPrefetchStatus(true), 1200);
    }

    async function prefetchCompanyProfiles(full = false) {
      const progressEl = document.getElementById("prefetchProfilesProgress");
      try {
        if (progressEl) progressEl.textContent = "0/0";
        const url = full
          ? "/api/admin/scraper/dashboard/company-profiles/prefetch?full=true"
          : "/api/admin/scraper/dashboard/company-profiles/prefetch";
        const res = await fetch(url, { method: "POST", cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        updatePrefetchProgress(data.status);
        if (data.status?.running) startPrefetchPolling();
        if (!data.started) {
          showNotice(`公司画像预抓取已在运行：${data.status?.progress_text || ""}`, "", 3000);
        } else if ((data.status?.total || 0) === 0) {
          showNotice("所有当前候选画像都已入库。", "ok", 3000);
        } else {
          showNotice(`${full ? "全量" : "本轮"}公司画像预抓取已启动：${data.status?.progress_text || "0/0"}`, "", 0);
        }
      } catch (err) {
        if (progressEl) progressEl.textContent = "失败";
        showNotice(`公司画像预抓取失败：${err.message}`, "bad", 0);
      }
    }

    function conditionPill(passed) {
      return passed ? '<span class="pill running">满足</span>' : '<span class="pill failed">不满足</span>';
    }

    function companyInitial(company) {
      const text = String(company.name || company.id || "?").trim();
      return esc(text.slice(0, 1) || "?");
    }

    function confidenceLabel(value) {
      if (value === "high") return "高可信";
      if (value === "medium") return "中可信";
      if (value === "low") return "低可信";
      return "待确认";
    }

    function renderCompanyProfile(profile, company) {
      const imageUrl = profile?.image_url || "";
      const description = profile?.description || "暂未从公司官网公开页面提取到可靠简介。";
      const sourceUrl = profile?.source_url || company.url || company.career_url || "";
      const title = company.name || profile?.company_name || profile?.title || company.id || "公司";
      const metaParts = [
        profile?.source_label || "公开网页",
        confidenceLabel(profile?.confidence),
        profile?.from_database ? "数据库" : "尚未入库",
        profile?.stale ? "已过期" : "",
      ].filter(Boolean);
      return `
        <div class="company-profile">
          <div class="company-profile-image">
            ${imageUrl
              ? `<img src="${esc(imageUrl)}" alt="${esc(company.name || company.id || "公司Logo")}" loading="lazy" referrerpolicy="no-referrer" onerror="this.parentElement.innerHTML='<div class=&quot;company-profile-fallback&quot;>${companyInitial(company)}</div>'" />`
              : `<div class="company-profile-fallback">${companyInitial(company)}</div>`}
          </div>
          <div class="company-profile-body">
            <h3>${esc(title)}</h3>
            <p class="company-profile-description">${esc(description)}</p>
            <div class="company-profile-meta">
              <span class="muted small">${esc(metaParts.join(" · "))}</span>
              ${sourceUrl ? `<a class="small truncate" href="${esc(sourceUrl)}" target="_blank" rel="noreferrer">来源页面</a>` : ""}
              <button onclick='refreshCompanyProfile(${JSON.stringify(company.id)})'>抓取/刷新画像</button>
            </div>
          </div>
        </div>
      `;
    }

    function renderCompanyDetail(data) {
      const panel = document.getElementById("companyDetail");
      const company = data.company || {};
      const profile = data.profile || null;
      const validation = data.validation || null;
      if (data.empty || !validation) {
        const candidateUrl = company.url || company.career_url || "";
        panel.innerHTML = `
          <div class="detail-title">
            <div>
              <h2>${esc(company.name || company.id || "-")}</h2>
              <div class="muted small">${esc(company.id || "")} · ${esc(company.group || company.category || "-")}</div>
            </div>
            <div style="display:flex; align-items:center; gap:8px;">
              <button class="icon-button" onclick="closeCompanyDetail()">x</button>
            </div>
          </div>
          ${renderCompanyProfile(profile, company)}
          <table style="margin-top:10px;"><tbody>
            <tr><th>候选链接</th><td>${candidateUrl ? `<a class="small truncate" href="${esc(candidateUrl)}" target="_blank" rel="noreferrer">${esc(candidateUrl)}</a>` : "-"}</td></tr>
            <tr><th>来源</th><td class="small">${esc(company.source_note || "-")}</td></tr>
            <tr><th>接入状态</th><td>${company.generic_candidate_config ? "候选通用配置，可验证，未进白名单" : (company.integrated ? "已接入公司爬虫配置" : "仅候选，未接入爬虫配置")}</td></tr>
          </tbody></table>
          <div class="empty muted">${esc(data.message || "暂无详情数据。")}</div>
          ${company.integrated ? `<div class="toolbar" style="margin-top:12px;"><button onclick='openCompanyDetail(${JSON.stringify(company.id)}, true)'>验证并达标加白</button></div>` : ""}
        `;
        return;
      }
      const stats = validation.stats || {};
      const jobs = validation.jobs || [];
      const criteria = validation.criteria || [];
      const statusLabel = validation.status === "eligible" ? "满足白名单" : validation.status || "-";
      const validationSource = validation.validation_source === "whitelist_candidate_once" ? "白名单准入验证" : (validation.from_cache ? "读取缓存" : "现场验证");
      const newlyWhitelisted = validation.newly_whitelisted ? '<span class="pill completed">本次验证已准入白名单</span>' : "";
      panel.innerHTML = `
        <div class="detail-title">
          <div>
            <h2>${esc(company.name || validation.company_name || company.id || "-")}</h2>
            <div class="muted small">${esc(company.id || validation.company_id || "")} · ${esc(company.group || company.category || "-")}</div>
          </div>
          <div style="display:flex; align-items:center; gap:8px;">
            <span class="pill ${validation.status === "eligible" ? "running" : "failed"}">${esc(statusLabel)}</span>
            ${newlyWhitelisted}
            <button class="icon-button" onclick="closeCompanyDetail()">x</button>
          </div>
        </div>
        ${renderCompanyProfile(profile, company)}
        ${validation.career_url ? `<a class="small truncate" href="${esc(validation.career_url)}" target="_blank" rel="noreferrer">${esc(validation.career_url)}</a>` : ""}
        <div class="muted small" style="margin-top:8px;">${esc(validationSource)} · ${time(validation.generated_at)} · 耗时 ${esc(validation.elapsed_seconds ?? "-")}s</div>
        <div class="condition-list">
          ${criteria.map(item => `<div class="condition-row"><span>${esc(item.label)}</span>${conditionPill(item.passed)}</div>`).join("")}
        </div>
        <table style="margin-top:10px;"><tbody>
          <tr><th>观测岗位</th><td>${fmt.format(stats.observed_jobs || 0)}</td></tr>
          <tr><th>完整岗位</th><td>${fmt.format(stats.fully_complete_jobs || 0)}</td></tr>
          <tr><th>完整率</th><td>${stats.fully_complete_rate === null || stats.fully_complete_rate === undefined ? "-" : pct(stats.fully_complete_rate)}</td></tr>
          <tr><th>缓存文件</th><td class="small">${esc(validation.cache_path || "-")}</td></tr>
        </tbody></table>
        <div class="toolbar" style="margin-top:12px;">
          <h2>爬虫实例</h2>
          <button onclick='openCompanyDetail(${JSON.stringify(company.id || validation.company_id)}, true)'>重新验证</button>
        </div>
        ${jobs.length ? jobs.map(job => `
          <div class="job-sample">
            <strong>${esc(job.title || "-")}</strong>
            <div class="muted small">${esc(job.company || "-")} · ${esc(job.city || "-")} · JD ${fmt.format(job.jd_length || 0)} 字</div>
            ${job.url ? `<a class="small truncate" href="${esc(job.url)}" target="_blank" rel="noreferrer">${esc(job.url)}</a>` : ""}
            <div class="job-preview">${esc(job.jd_preview || "")}</div>
          </div>
        `).join("") : `<div class="empty muted">${esc(validation.error || "没有抓到岗位样例。")}</div>`}
      `;
    }

    function toggleSettingsPanel(force) {
      const panel = document.getElementById("settingsPanel");
      if (!panel) return;
      const show = typeof force === "boolean" ? force : panel.style.display === "none";
      panel.style.display = show ? "block" : "none";
    }

    function render(data) {
      latestData = data;
      document.getElementById("error").textContent = "";
      document.getElementById("dbChip").textContent = data.database?.db_url || (data.database?.ok ? "数据库正常" : "数据库连接异常");
      if (data.database && data.database.error) {
        document.getElementById("error").textContent = data.database.ok
          ? `部分数据库统计暂不可用：${data.database.error}`
          : `数据库统计暂不可用：${data.database.error}`;
      }
      document.getElementById("generated").textContent = `刷新于 ${time(data.generated_at)}`;
      document.getElementById("mode").textContent = data.service?.mode || "";
      renderHostStatus(data);
      const running = !!data.service?.worker_running;
      const workerState = document.getElementById("workerState");
      workerState.textContent = running ? "运行中" : "空闲";
      workerState.className = `metric-value ${running ? "ok" : "warn"}`;
      document.getElementById("runtime").textContent = data.runtime?.runtime_human || data.worker_lock?.runtime_human || "-";
      document.getElementById("found").textContent = fmt.format(data.stats?.all_time?.total_found || 0);
      document.getElementById("added").textContent = fmt.format(data.stats?.all_time?.new_added || 0);
      document.getElementById("activeJobs").textContent = fmt.format(data.stats?.jobs?.active || 0);
      dbDiagnostics(data);
      renderCrawlerTypes(data);
      renderJobLinkHealthTask(data);
      document.getElementById("recent").innerHTML = logsTable(data.recent_logs || [], showAllRecentRuns);
      document.getElementById("sources").innerHTML = sourceTable(data.stats?.by_source || [], showAllSourceStats);
      updatePrefetchProgress(data.company_profile_prefetch || {});
      if (data.company_profile_prefetch?.running) startPrefetchPolling();
      const settings = data.settings || {};
      const lock = data.worker_lock || {};
      document.getElementById("settings").innerHTML = [
        ["lock 文件", lock.path],
        ["lock PID", lock.pid ? `${lock.pid} (${lock.pid_running ? "存在" : "不存在"})` : "-"],
        ["state 文件", settings.state_file],
        ["时区", settings.timezone],
        ["启动补跑", settings.run_on_start ? "开启" : "关闭"],
        ["单轮预算", `${settings.round_budget_minutes} 分钟`],
        ["公司页数", settings.company_max_pages],
        ["CPU 门禁", `> ${settings.cpu_threshold_percent}% 等待，< ${settings.cpu_resume_threshold_percent}% 继续`],
        ["内存门禁", "已关闭"],
        ["running 日志判定", "超过 lock stale 时间的 running 记录不计入当前运行状态"],
        ["数据库连接", data.database?.ok ? "正常" : "异常"],
        ["SSH 隧道", data.database?.ssh_tunnel?.enabled ? (data.database?.ssh_tunnel?.active ? `已连接 127.0.0.1:${data.database.ssh_tunnel.local_bind_port}` : `未连接：${data.database?.ssh_tunnel?.error || "-"}`) : "未启用"],
        ["DB URL", data.database?.db_url || "-"],
      ].map(([k, v]) => `<tr><th>${esc(k)}</th><td>${esc(v)}</td></tr>`).join("");
      renderAllCompanies(data);
    }

    async function load() {
      if (loadInFlight) return;
      loadInFlight = true;
      try {
        const res = await fetch(statusUrl, { cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        render(data);
      } catch (err) {
        if (latestData) {
          showNotice(`状态刷新失败：${err.message}。已保留上一帧数据。`, "bad", 5000);
        } else {
          document.getElementById("error").textContent = `加载失败：${err.message}`;
        }
      } finally {
        loadInFlight = false;
      }
    }

    document.addEventListener("keydown", event => {
      if (event.key === "Escape") closeCompanyDetail();
    });

    async function loadLogs() {
      try {
        const res = await fetch("/api/admin/scraper/dashboard/logs", { cache: "no-store" });
        const data = await res.json();
        if (!res.ok || data.error) throw new Error(data.error || `HTTP ${res.status}`);
        latestLogs = data.logs || {};
        renderLogs();
      } catch (err) {
        document.getElementById("logMeta").textContent = `日志加载失败：${err.message}`;
      }
    }

    applyTheme(document.documentElement.dataset.theme);
    load();
    loadLogs();
    setInterval(load, 10000);
    setInterval(loadLogs, 3000);
  </script>
</body>
</html>"""


DASHBOARD_HOME_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 看板首页</title>
  <script>
    (function () {
      try {
        const saved = localStorage.getItem("jobpal-dashboard-theme");
        const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
        document.documentElement.dataset.theme = saved || (prefersDark ? "dark" : "light");
      } catch {
        document.documentElement.dataset.theme = "light";
      }
    })();
  </script>
  <style>
    :root {
      color-scheme: light;
      --bg:#f5f7fb; --surface:#fff; --surface-soft:#f8fafc; --text:#18202d; --muted:#667085;
      --border:#dfe5ef; --border-strong:#c7d1df; --blue:#0b63ce; --blue-soft:#eaf3ff;
      --green:#0f7a43; --green-soft:#e9f7ef; --amber:#9a6700; --amber-soft:#fff4d6;
      --rose:#b42318; --rose-soft:#fff0ef; --violet:#6d38b3; --violet-soft:#f3eefe;
      --shadow:0 14px 38px rgba(15,23,42,.08);
    }
    :root[data-theme="dark"] {
      color-scheme: dark;
      --bg:#0b111c; --surface:#111827; --surface-soft:#0f172a; --text:#e5edf7; --muted:#97a6ba;
      --border:#253247; --border-strong:#3a4a62; --blue:#86b7ff; --blue-soft:rgba(59,130,246,.16);
      --green:#6ee7a5; --green-soft:rgba(34,197,94,.14); --amber:#facc15; --amber-soft:rgba(250,204,21,.14);
      --rose:#fb7185; --rose-soft:rgba(244,63,94,.14); --violet:#c4b5fd; --violet-soft:rgba(139,92,246,.15);
      --shadow:0 20px 55px rgba(0,0,0,.32);
    }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    a:hover { text-decoration:underline; }
    button { font:inherit; cursor:pointer; }
    .topbar { position:sticky; top:0; z-index:20; border-bottom:1px solid var(--border); background:color-mix(in srgb,var(--surface) 92%,transparent); backdrop-filter:blur(14px); box-shadow:var(--shadow); }
    .topbar-inner, main { width:min(1440px,calc(100% - 32px)); margin:0 auto; }
    .topbar-inner { min-height:66px; display:flex; align-items:center; justify-content:space-between; gap:18px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { color:var(--blue); font-weight:850; font-size:26px; white-space:nowrap; }
    .main-nav { display:flex; align-items:center; gap:18px; flex-wrap:wrap; }
    .nav { color:var(--muted); font-weight:700; padding:22px 0 20px; border-bottom:2px solid transparent; white-space:nowrap; }
    .nav.active { color:var(--text); border-color:var(--blue); }
    .actions { display:flex; align-items:center; justify-content:flex-end; gap:10px; flex-wrap:wrap; }
    .pill, .theme-toggle { min-height:34px; border:1px solid var(--border); border-radius:999px; background:var(--surface); color:var(--text); padding:0 12px; font-weight:750; display:inline-flex; align-items:center; justify-content:center; }
    .theme-toggle { gap:8px; padding:4px 6px 4px 11px; user-select:none; }
    .theme-toggle input { position:absolute; opacity:0; pointer-events:none; }
    .switch-track { position:relative; width:42px; height:24px; border-radius:999px; border:1px solid var(--border-strong); background:var(--surface-soft); flex:0 0 auto; }
    .switch-track::after { content:""; position:absolute; top:2px; left:2px; width:18px; height:18px; border-radius:999px; background:var(--muted); transition:transform .16s ease,background .16s ease; }
    .theme-toggle input:checked + .switch-track { background:var(--blue); border-color:var(--blue); }
    .theme-toggle input:checked + .switch-track::after { transform:translateX(18px); background:#fff; }
    main { padding:22px 0 48px; }
    .page-head { display:grid; grid-template-columns:minmax(0,1fr) auto; align-items:end; gap:18px; padding:8px 0 18px; border-bottom:1px solid var(--border); }
    h1 { margin:0; font-size:30px; line-height:1.18; letter-spacing:0; }
    h2 { margin:0; font-size:18px; letter-spacing:0; }
    .subline { margin-top:8px; color:var(--muted); display:flex; gap:10px; flex-wrap:wrap; align-items:center; }
    .refresh { min-height:38px; border:1px solid var(--blue); border-radius:8px; background:var(--blue); color:#fff; font-weight:800; padding:0 14px; }
    .notice { margin-top:14px; border:1px solid var(--border); border-left:4px solid var(--amber); background:var(--amber-soft); color:var(--text); padding:10px 12px; border-radius:6px; display:none; }
    .notice.error { border-left-color:var(--rose); background:var(--rose-soft); }
    .metric-grid { display:grid; grid-template-columns:repeat(6,minmax(0,1fr)); gap:12px; margin-top:18px; }
    .metric { min-height:118px; border:1px solid var(--border); border-radius:8px; background:var(--surface); padding:14px; display:grid; align-content:space-between; box-shadow:0 8px 24px rgba(15,23,42,.05); }
    .metric-label { color:var(--muted); font-size:12px; font-weight:760; }
    .metric-value { margin-top:6px; font-size:30px; line-height:1.05; font-weight:850; letter-spacing:0; overflow-wrap:anywhere; }
    .metric-foot { margin-top:8px; color:var(--muted); font-size:12px; min-height:18px; }
    .metric.blue { background:linear-gradient(180deg,var(--surface),var(--blue-soft)); }
    .metric.green { background:linear-gradient(180deg,var(--surface),var(--green-soft)); }
    .metric.amber { background:linear-gradient(180deg,var(--surface),var(--amber-soft)); }
    .metric.rose { background:linear-gradient(180deg,var(--surface),var(--rose-soft)); }
    .metric.violet { background:linear-gradient(180deg,var(--surface),var(--violet-soft)); }
    .band { padding:24px 0 4px; border-bottom:1px solid var(--border); }
    .band-head { display:flex; align-items:baseline; justify-content:space-between; gap:12px; margin-bottom:12px; }
    .muted { color:var(--muted); }
    .small { font-size:12px; }
    .layout { display:grid; grid-template-columns:minmax(0,1.15fr) minmax(340px,.85fr); gap:14px; align-items:start; }
    .panel { border:1px solid var(--border); border-radius:8px; background:var(--surface); overflow:hidden; min-width:0; }
    .panel-title { min-height:42px; padding:0 12px; border-bottom:1px solid var(--border); display:flex; align-items:center; justify-content:space-between; gap:10px; font-weight:820; }
    .quick-grid { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:10px; padding:12px; }
    .quick { min-height:74px; border:1px solid var(--border); border-radius:8px; background:var(--surface-soft); padding:11px 12px; color:var(--text); display:grid; align-content:space-between; }
    .quick strong { font-size:15px; }
    .quick span { color:var(--muted); font-size:12px; }
    .mini-grid { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:10px; padding:12px; }
    .mini { min-height:74px; border:1px solid var(--border); border-radius:8px; background:var(--surface-soft); padding:11px 12px; }
    .mini .label { color:var(--muted); font-size:12px; font-weight:750; }
    .mini .value { margin-top:5px; font-size:22px; font-weight:850; overflow-wrap:anywhere; }
    .table-wrap { overflow:auto; max-height:430px; }
    table { width:100%; border-collapse:collapse; min-width:560px; }
    th, td { padding:10px 12px; border-bottom:1px solid var(--border); text-align:left; vertical-align:top; white-space:nowrap; }
    th { position:sticky; top:0; z-index:1; background:var(--surface-soft); color:var(--muted); font-size:12px; font-weight:820; }
    tr:last-child td { border-bottom:0; }
    td.wrap { white-space:normal; min-width:190px; overflow-wrap:anywhere; }
    .badge { display:inline-flex; align-items:center; min-height:22px; border-radius:999px; padding:2px 8px; font-size:12px; font-weight:760; border:1px solid var(--border); background:var(--surface-soft); color:var(--text); }
    .badge.ok { color:var(--green); background:var(--green-soft); border-color:color-mix(in srgb,var(--green) 35%,var(--border)); }
    .badge.warn { color:var(--amber); background:var(--amber-soft); border-color:color-mix(in srgb,var(--amber) 35%,var(--border)); }
    .badge.bad { color:var(--rose); background:var(--rose-soft); border-color:color-mix(in srgb,var(--rose) 35%,var(--border)); }
    .empty, .loading { padding:28px 12px; text-align:center; color:var(--muted); }
    .loading { min-height:180px; display:grid; place-items:center; border:1px dashed var(--border); border-radius:8px; background:var(--surface); margin-top:18px; }
    @media (max-width:1180px) { .metric-grid { grid-template-columns:repeat(3,minmax(0,1fr)); } .layout { grid-template-columns:1fr; } }
    @media (max-width:760px) {
      .topbar { position:static; } .topbar-inner,.page-head { grid-template-columns:1fr; }
      .topbar-inner { align-items:flex-start; padding:12px 0; flex-direction:column; }
      .brand { width:100%; flex-direction:column; align-items:flex-start; gap:10px; }
      .main-nav { width:100%; gap:14px; } .nav { padding:6px 0 8px; }
      .actions { justify-content:flex-start; width:100%; } .metric-grid,.mini-grid,.quick-grid { grid-template-columns:1fr; }
      h1 { font-size:25px; } .metric-value { font-size:27px; }
      main,.topbar-inner { width:min(100% - 24px,1440px); }
    }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div class="brand">
        <div class="logo">JobPal</div>
        <nav class="main-nav">
          <a class="nav active" href="/api/admin/scraper/dashboard/home">首页</a>
          <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
          <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
          <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
          <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
          <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
        </nav>
      </div>
      <div class="actions">
        <span id="dbChip" class="pill">数据库连接中</span>
        <label class="theme-toggle" title="切换黑白模式">
          <span id="themeLabel">白色模式</span>
          <input id="themeSwitch" type="checkbox" onchange="toggleTheme(this.checked)" />
          <span class="switch-track" aria-hidden="true"></span>
        </label>
      </div>
    </div>
  </header>
  <main>
    <div class="page-head">
      <div>
        <h1>看板首页</h1>
        <div class="subline">
          <span id="generated">加载中</span>
          <span id="runtimeSummary"></span>
        </div>
      </div>
      <button id="refreshButton" class="refresh" onclick="loadHome()">刷新数据</button>
    </div>
    <div id="notice" class="notice"></div>
    <section id="loading" class="loading">正在读取看板关键数据。</section>
    <section id="metrics" class="metric-grid" style="display:none;"></section>

    <section class="band">
      <div class="band-head">
        <h2>快速入口</h2>
        <span class="muted small">JobPal dashboard</span>
      </div>
      <div class="panel">
        <div class="quick-grid">
          <a class="quick" href="/api/admin/scraper/dashboard"><strong>爬虫看板</strong><span>运行状态、来源开关、日志</span></a>
          <a class="quick" href="/api/admin/scraper/dashboard/jobs"><strong>职位信息</strong><span>检索、编辑、上下架</span></a>
          <a class="quick" href="/api/admin/scraper/dashboard/companies"><strong>公司信息</strong><span>画像、Logo、白名单</span></a>
          <a class="quick" href="/api/admin/scraper/dashboard/subscriptions"><strong>后台订阅</strong><span>会员、兑换码、订单</span></a>
          <a class="quick" href="/api/admin/scraper/dashboard/production"><strong>生产数据</strong><span>用户、收入、AI 成本</span></a>
          <a class="quick" href="/api/admin/scraper/dashboard/rag-knowledge"><strong>RAG知识库</strong><span>文档、切片、质量</span></a>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="layout">
        <div class="panel">
          <div class="panel-title"><span>最近爬虫运行</span><span class="muted small">recent logs</span></div>
          <div id="recentRuns" class="table-wrap"></div>
        </div>
        <div class="panel">
          <div class="panel-title"><span>爬虫来源</span><span class="muted small">enabled sources</span></div>
          <div id="sourceSummary" class="table-wrap"></div>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="layout">
        <div class="panel">
          <div class="panel-title"><span>生产健康</span><span class="muted small">users / jobs / revenue</span></div>
          <div id="productionMini" class="mini-grid"></div>
        </div>
        <div class="panel">
          <div class="panel-title"><span>AI 成本</span><span class="muted small">tokens / estimated cost</span></div>
          <div id="aiMini" class="mini-grid"></div>
        </div>
      </div>
    </section>
  </main>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    const moneyFmt = new Intl.NumberFormat("zh-CN", { minimumFractionDigits: 2, maximumFractionDigits: 4 });

    function applyTheme(theme) {
      const nextTheme = theme === "dark" ? "dark" : "light";
      document.documentElement.dataset.theme = nextTheme;
      const switchEl = document.getElementById("themeSwitch");
      const labelEl = document.getElementById("themeLabel");
      if (switchEl) switchEl.checked = nextTheme === "dark";
      if (labelEl) labelEl.textContent = nextTheme === "dark" ? "黑色模式" : "白色模式";
    }
    function toggleTheme(checked) {
      const theme = checked ? "dark" : "light";
      applyTheme(theme);
      try { localStorage.setItem("jobpal-dashboard-theme", theme); } catch {}
    }
    function esc(value) {
      return String(value ?? "").replace(/[&<>"']/g, c => ({
        "&":"&amp;", "<":"&lt;", ">":"&gt;", '"':"&quot;", "'":"&#039;"
      }[c]));
    }
    function num(value) {
      if (value === null || value === undefined || value === "") return "-";
      const n = Number(value);
      return Number.isFinite(n) ? fmt.format(n) : esc(value);
    }
    function money(value) {
      const n = Number(value || 0);
      return `¥${moneyFmt.format(n)}`;
    }
    function percent(value) {
      if (value === null || value === undefined) return "-";
      return `${(Number(value) * 100).toFixed(1)}%`;
    }
    function dateText(value) {
      if (!value) return "-";
      const date = new Date(value);
      if (Number.isNaN(date.getTime())) return esc(value);
      return date.toLocaleString("zh-CN", { hour12:false });
    }
    function metric(label, value, foot, color) {
      return `<div class="metric ${color || ""}"><div><div class="metric-label">${esc(label)}</div><div class="metric-value">${value}</div></div><div class="metric-foot">${esc(foot || "")}</div></div>`;
    }
    function mini(label, value, foot) {
      return `<div class="mini"><div class="label">${esc(label)}</div><div class="value">${value}</div><div class="muted small">${esc(foot || "")}</div></div>`;
    }
    function badge(value, type) {
      return `<span class="badge ${type || ""}">${esc(value)}</span>`;
    }
    function td(value, cls) {
      return `<td${cls ? ` class="${cls}"` : ""}>${value}</td>`;
    }
    function table(headers, rows) {
      if (!rows || rows.length === 0) return '<div class="empty">暂无数据</div>';
      return `<table><thead><tr>${headers.map(h => `<th>${esc(h)}</th>`).join("")}</tr></thead><tbody>${rows.join("")}</tbody></table>`;
    }
    function runtimeBadge(status) {
      const phase = status?.runtime?.phase || "idle";
      if (phase === "running") return badge("运行中", "ok");
      if (status?.database?.ok === false) return badge("数据库异常", "bad");
      return badge("空闲", "warn");
    }
    function renderHome(status, production) {
      const stats = status.stats || {};
      const jobsStatus = stats.jobs || {};
      const users = production.users || {};
      const membership = production.membership || {};
      const paid = membership.paid_orders || {};
      const ai = production.ai_usage || {};
      const aiMonth = ai.current_month || {};
      const dbOk = status.database?.ok !== false && production.ok !== false;

      document.getElementById("loading").style.display = "none";
      document.getElementById("metrics").style.display = "grid";
      document.getElementById("generated").textContent = `生成时间：${dateText(production.generated_at || status.generated_at)}`;
      document.getElementById("runtimeSummary").innerHTML = runtimeBadge(status);
      document.getElementById("dbChip").textContent = production.database?.db_url || status.database?.db_url || "数据库";

      const notice = document.getElementById("notice");
      if (!dbOk || (production.partial_errors || []).length) {
        notice.style.display = "block";
        notice.className = "notice error";
        notice.textContent = (production.partial_errors || []).join("；") || status.database?.error || "部分看板数据读取失败";
      } else {
        notice.style.display = "block";
        notice.className = "notice";
        notice.textContent = "关键数据已从当前看板连接读取。";
      }

      document.getElementById("metrics").innerHTML = [
        metric("爬虫状态", (status.runtime?.phase === "running" ? "运行中" : "空闲"), `任务 ${num(Object.keys(status.runtime?.tasks || {}).length)}`, status.runtime?.phase === "running" ? "green" : "amber"),
        metric("活跃职位", num(production.jobs?.active_jobs ?? jobsStatus.active), `24h新增 ${num(production.jobs?.created_24h ?? jobsStatus.created_last_24h)}`, "blue"),
        metric("24h活跃用户", num(users.active_users_24h), `7天 ${num(users.active_users_7d)} / 30天 ${num(users.active_users_30d)}`, "green"),
        metric("当前 Pro 用户", num(membership.active_pro_users), `转化率 ${percent(membership.pro_conversion_rate)}`, "violet"),
        metric("30天收入", money(paid.cny_paid_amount_30d || 0), `累计 ${money(paid.cny_paid_amount || 0)}`, "green"),
        metric("本月 AI 花费", money(aiMonth.estimated_cost ?? aiMonth.cost ?? 0), `Token ${num(aiMonth.tokens || 0)}`, "rose"),
      ].join("");

      document.getElementById("recentRuns").innerHTML = table(
        ["来源", "状态", "新增", "更新", "失败", "结束时间"],
        (status.recent_logs || []).slice(0, 10).map(row => `<tr>${td(esc(row.source || "-"))}${td(badge(row.status || "-", row.status === "success" ? "ok" : row.status === "failed" ? "bad" : "warn"))}${td(num(row.new_added))}${td(num(row.updated))}${td(num(row.failed))}${td(dateText(row.finished_at || row.started_at))}</tr>`)
      );
      document.getElementById("sourceSummary").innerHTML = table(
        ["来源", "运行", "频率", "最近结果"],
        (status.stats?.crawler_types || []).map(row => `<tr>${td(esc(row.label || row.source || "-"))}${td(row.enabled ? badge("启用", "ok") : badge("关闭"))}${td(esc(row.frequency_label || "-"))}${td(esc(row.last_status || "-"))}</tr>`)
      );
      document.getElementById("productionMini").innerHTML = [
        mini("注册用户", num(users.registered_users), `总账号 ${num(users.total_accounts)}`),
        mini("网页活跃 7天", num(production.web_activity?.web_activity_7d ?? production.web_activity?.searches_7d), `搜索 ${num(production.web_activity?.searches_7d)}`),
        mini("职位浏览/投递", `${num(production.jobs?.total_views)} / ${num(production.jobs?.total_apply_clicks)}`, `转化 ${percent(production.jobs?.view_to_apply_rate)}`),
      ].join("");
      document.getElementById("aiMini").innerHTML = [
        mini("AI 调用", num(ai.calls_30d), `24h ${num(ai.calls_24h)} / 7天 ${num(ai.calls_7d)}`),
        mini("30天 Token", num(ai.tokens_30d), `输入 ${num(ai.input_tokens_30d)} / 输出 ${num(ai.output_tokens_30d)}`),
        mini("30天预计花费", money(ai.estimated_cost_30d || 0), `本月 ${money(aiMonth.estimated_cost ?? aiMonth.cost ?? 0)}`),
      ].join("");
    }
    async function fetchJson(url) {
      const res = await fetch(url, { cache:"no-store" });
      const data = await res.json();
      if (!res.ok || data.error) throw new Error(data.error || data.detail || `HTTP ${res.status}`);
      return data;
    }
    async function loadHome() {
      const button = document.getElementById("refreshButton");
      button.disabled = true;
      button.textContent = "读取中";
      try {
        const [status, production] = await Promise.all([
          fetchJson("/api/admin/scraper/dashboard/status"),
          fetchJson("/api/admin/scraper/dashboard/production/data"),
        ]);
        renderHome(status, production);
      } catch (err) {
        document.getElementById("loading").style.display = "grid";
        document.getElementById("loading").innerHTML = `<span style="color:var(--rose);">加载失败：${esc(err.message)}</span>`;
        const notice = document.getElementById("notice");
        notice.style.display = "block";
        notice.className = "notice error";
        notice.textContent = err.message;
      } finally {
        button.disabled = false;
        button.textContent = "刷新数据";
      }
    }
    applyTheme(document.documentElement.dataset.theme);
    loadHome();
  </script>
</body>
</html>"""


HOME_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 首页</title>
  <style>
    :root { --text:#24272d; --muted:#667085; --border:#d8dce3; --line:#edf0f4; --bg:#f7f8fa; --panel:#fff; --blue:#0b57d0; --green:#0f7a43; --red:#b42318; }
    * { box-sizing:border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:14px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif; }
    a { color:var(--blue); text-decoration:none; }
    button,input { font:inherit; }
    .topbar { height:62px; display:flex; align-items:center; justify-content:space-between; padding:0 22px; background:#fff; border-bottom:1px solid var(--line); gap:16px; }
    .brand { display:flex; align-items:center; gap:22px; min-width:0; }
    .logo { font-size:28px; font-weight:800; color:var(--blue); }
    .main-nav { display:flex; gap:18px; align-items:center; }
    .nav { color:#4b5563; padding:22px 0 20px; }
    .nav.active { color:#111827; border-bottom:2px solid var(--blue); }
    .top-actions { display:flex; gap:12px; align-items:center; }
    .login-btn,.primary { min-height:36px; border:1px solid var(--blue); border-radius:999px; background:var(--blue); color:#fff; padding:0 14px; font-weight:750; cursor:pointer; }
    .ghost { min-height:36px; border:1px solid var(--border); border-radius:999px; background:#fff; color:#303640; padding:0 14px; cursor:pointer; }
    main { max-width:1180px; margin:0 auto; padding:20px 18px 40px; }
    .hero { display:grid; grid-template-columns:minmax(0,1.1fr) minmax(320px,.9fr); gap:18px; align-items:stretch; }
    .panel { background:#fff; border:1px solid var(--border); border-radius:12px; padding:18px; }
    .welcome h1 { margin:0 0 8px; font-size:26px; letter-spacing:0; }
    .muted { color:var(--muted); }
    .search { display:grid; grid-template-columns:1fr 160px auto; gap:10px; margin-top:22px; }
    .search input { min-height:44px; border:1px solid var(--border); border-radius:10px; padding:0 12px; background:#fff; }
    .stats { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-top:18px; }
    .stat { background:#fff; border:1px solid var(--border); border-radius:10px; padding:14px; }
    .stat-label { color:var(--muted); font-size:12px; }
    .stat-value { font-size:25px; font-weight:800; margin-top:5px; }
    .quick { display:grid; gap:10px; }
    .quick a,.quick button { width:100%; text-align:left; background:#fff; border:1px solid var(--border); border-radius:10px; min-height:44px; padding:0 13px; cursor:pointer; color:#303640; }
    .section-title { display:flex; justify-content:space-between; align-items:center; gap:10px; margin:22px 0 10px; }
    .section-title h2 { margin:0; font-size:18px; }
    .job-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:12px; }
    .job-card { background:#fff; border:1px solid var(--border); border-radius:12px; padding:14px; min-width:0; }
    .job-card h3 { margin:8px 0 6px; font-size:17px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
    .meta { color:#4b5563; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
    .badge-row { display:flex; gap:6px; flex-wrap:wrap; margin-top:10px; }
    .badge { display:inline-flex; min-height:22px; align-items:center; border-radius:6px; padding:2px 7px; background:#f1f3f6; color:#4b5563; font-size:12px; font-weight:650; }
    .badge.blue { color:var(--blue); background:#eaf2ff; }
    .save { float:right; width:34px; height:32px; border:1px solid var(--border); border-radius:999px; background:#fff; color:#5b6472; cursor:pointer; }
    .save.saved { color:var(--red); background:#fff1f1; }
    .empty { padding:26px; border:1px dashed var(--border); border-radius:12px; background:#fff; color:var(--muted); text-align:center; }
    .modal-backdrop { position:fixed; inset:0; z-index:30; display:none; align-items:center; justify-content:center; background:rgba(15,23,42,.42); padding:18px; }
    .modal-backdrop.open { display:flex; }
    .login-modal { width:min(420px,100%); background:#fff; border:1px solid var(--border); border-radius:16px; padding:22px; box-shadow:0 24px 60px rgba(15,23,42,.24); }
    .login-modal h2 { margin:0 0 14px; font-size:20px; }
    .login-modal input { width:100%; min-height:42px; border:1px solid var(--border); border-radius:10px; padding:0 12px; margin-top:10px; }
    .login-actions { display:flex; justify-content:space-between; gap:10px; margin-top:14px; }
    .login-error { color:var(--red); min-height:20px; margin-top:10px; font-size:12px; }
    @media (max-width:850px) { .hero,.job-grid,.stats { grid-template-columns:1fr; } .search { grid-template-columns:1fr; } .top-actions .muted { display:none; } .main-nav { gap:12px; } }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="brand">
      <div class="logo">JobPal</div>
      <nav class="main-nav">
        <a class="nav active" href="/api/admin/scraper/dashboard/home">首页</a>
        <a class="nav" href="/api/admin/scraper/dashboard/jobs">职位信息</a>
        <a class="nav" href="/api/admin/scraper/dashboard/companies">公司信息</a>
        <button class="nav" style="border:0;background:transparent;cursor:pointer;" onclick="scrollSaved()">收藏</button>
        <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
        <a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>
        <a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>
        <a class="nav" href="/api/admin/scraper/dashboard/production">生产数据</a>
      </nav>
    </div>
    <div class="top-actions">
      <span id="authUser" class="muted">未登录</span>
      <button id="authButton" class="login-btn" onclick="openLogin()">登录</button>
    </div>
  </header>
  <main>
    <div class="hero">
      <section class="panel welcome">
        <h1 id="welcomeTitle">JobPal 首页</h1>
        <div id="welcomeSub" class="muted">搜索活跃职位、查看收藏，并从本地爬虫数据继续求职跟进。</div>
        <div class="search">
          <input id="keyword" type="search" placeholder="职位、公司、技能" onkeydown="submitOnEnter(event)" />
          <input id="city" type="search" placeholder="城市" onkeydown="submitOnEnter(event)" />
          <button class="primary" onclick="goSearch()">搜索职位</button>
        </div>
      </section>
      <section class="panel">
        <div class="quick">
          <a href="/jobs">浏览全部活跃职位</a>
          <button onclick="scrollSaved()">查看我的收藏</button>
          <button onclick="alert('本地 Web 首页已提供日历入口状态；面试日程仍以 iOS App 的日历模块为准。')">日历 / 面试提醒</button>
          <button onclick="alert('本地爬虫职位来自数据库；手动添加求职跟进仍以 iOS App 首页为准。')">添加求职跟进</button>
        </div>
      </section>
    </div>
    <div class="stats">
      <div class="stat"><div class="stat-label">活跃职位</div><div id="activeJobs" class="stat-value">-</div></div>
      <div class="stat"><div class="stat-label">24小时新增</div><div id="newJobs" class="stat-value">-</div></div>
      <div class="stat"><div class="stat-label">远程职位</div><div id="remoteJobs" class="stat-value">-</div></div>
      <div class="stat"><div class="stat-label">我的收藏</div><div id="savedJobsCount" class="stat-value">-</div></div>
    </div>
    <div class="section-title"><h2>最近活跃职位</h2><a href="/jobs">查看更多</a></div>
    <section id="recentJobs" class="job-grid"></section>
    <div id="savedSection" class="section-title"><h2>我的收藏</h2><button class="ghost" onclick="refresh()">刷新</button></div>
    <section id="savedJobs" class="job-grid"></section>
  </main>
  <div id="loginModal" class="modal-backdrop" onclick="closeLogin(event)">
    <div class="login-modal" onclick="event.stopPropagation()">
      <h2>登录 JobPal</h2>
      <div class="muted">复用 iOS 的手机号验证码登录。</div>
      <input id="loginPhone" inputmode="tel" placeholder="手机号" maxlength="11" />
      <input id="loginCode" inputmode="numeric" placeholder="验证码" maxlength="6" />
      <div class="login-actions"><button class="ghost" onclick="sendCode()">发送验证码</button><button class="login-btn" onclick="loginWithCode()">登录</button></div>
      <div id="loginError" class="login-error"></div>
    </div>
  </div>
  <script>
    const fmt = new Intl.NumberFormat("zh-CN");
    let authState = { logged_in:false, user:null };
    let homeData = null;
    function esc(value){return String(value??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#039;"}[c]));}
    function sourceName(source){const s=String(source||"").toLowerCase();return ({eleduck:"电鸭",guopin:"国聘",v2ex:"V2EX"}[s])||source||"-";}
    function salary(job){if(job.salary_raw)return job.salary_raw;if(job.salary_min&&job.salary_max)return `${Math.round(job.salary_min/1000)}K-${Math.round(job.salary_max/1000)}K`;if(job.salary_min)return `${Math.round(job.salary_min/1000)}K+`;return "薪资面议";}
    async function loadAuth(){const res=await fetch("/api/admin/scraper/dashboard/auth/me",{cache:"no-store"});authState=await res.json();renderAuth();}
    function renderAuth(){document.getElementById("authUser").textContent=authState.logged_in?(authState.user?.nickname||authState.user?.phone_masked||"已登录"):"未登录";document.getElementById("authButton").textContent=authState.logged_in?"退出":"登录";document.getElementById("authButton").onclick=authState.logged_in?logout:openLogin;}
    async function loadHome(){const res=await fetch("/api/admin/scraper/dashboard/home/data",{cache:"no-store"});homeData=await res.json();if(!res.ok||homeData.error)throw new Error(homeData.error||`HTTP ${res.status}`);renderHome();}
    function renderHome(){const user=homeData.user;document.getElementById("welcomeTitle").textContent=user?`${user.nickname||user.phone_masked||"你好"}，欢迎回来`:"JobPal 首页";document.getElementById("welcomeSub").textContent=user?.job_intention?`当前求职意向：${user.job_intention}`:"搜索活跃职位、查看收藏，并从本地爬虫数据继续求职跟进。";document.getElementById("activeJobs").textContent=fmt.format(homeData.stats.active_jobs||0);document.getElementById("newJobs").textContent=fmt.format(homeData.stats.created_last_24h||0);document.getElementById("remoteJobs").textContent=fmt.format(homeData.stats.remote_jobs||0);document.getElementById("savedJobsCount").textContent=fmt.format(homeData.stats.saved_jobs||0);document.getElementById("recentJobs").innerHTML=(homeData.recent_jobs||[]).map(jobCard).join("")||'<div class="empty">暂无活跃职位</div>';document.getElementById("savedJobs").innerHTML=homeData.logged_in?((homeData.saved_jobs||[]).map(jobCard).join("")||'<div class="empty">还没有收藏职位。</div>'):'<div class="empty">登录后可以查看和同步收藏职位。</div>';}
    function jobCard(job){return `<article class="job-card"><button class="save${job.is_saved?" saved":""}" title="${job.is_saved?"取消收藏":"收藏"}" onclick="toggleSave(${Number(job.id)})">${job.is_saved?"♥":"♡"}</button><div class="badge-row">${job.is_remote?'<span class="badge blue">远程</span>':""}<span class="badge">${esc(sourceName(job.source))}</span></div><h3 title="${esc(job.title)}">${esc(job.title||"-")}</h3><div class="meta">${esc(job.company||"-")} · ${esc(job.city||"-")}</div><div class="meta" style="font-weight:800;margin-top:7px;">${esc(salary(job))}</div><div class="badge-row">${(job.tags||[]).concat(job.skills||[]).slice(0,4).map(v=>`<span class="badge">${esc(v)}</span>`).join("")}</div><div style="margin-top:12px;"><a href="/jobs?keyword=${encodeURIComponent(job.title||"")}">查看详情</a>${job.url?` · <a href="${esc(job.url)}" target="_blank" rel="noreferrer">原职位</a>`:""}</div></article>`;}
    async function toggleSave(id){if(!authState.logged_in){openLogin();return;}const res=await fetch("/api/admin/scraper/dashboard/saved-jobs/toggle",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({job_id:id})});const data=await res.json();if(!res.ok||data.error){alert(data.error||"收藏失败");return;}await refresh();}
    function openLogin(){document.getElementById("loginModal").classList.add("open");document.getElementById("loginError").textContent="";}
    function closeLogin(event){if(!event||event.target.id==="loginModal")document.getElementById("loginModal").classList.remove("open");}
    async function sendCode(){const phone=document.getElementById("loginPhone").value.trim();const res=await fetch("/api/admin/scraper/dashboard/auth/send-code",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({phone})});const data=await res.json();document.getElementById("loginError").textContent=data.message||data.detail||(res.ok?"验证码已发送":"发送失败");}
    async function loginWithCode(){const phone=document.getElementById("loginPhone").value.trim();const code=document.getElementById("loginCode").value.trim();const res=await fetch("/api/admin/scraper/dashboard/auth/login",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({mode:"code",phone,code})});const data=await res.json();if(!res.ok||!data.success){document.getElementById("loginError").textContent=data.detail||"登录失败";return;}closeLogin();await refresh();}
    async function logout(){await fetch("/api/admin/scraper/dashboard/auth/logout",{method:"POST"});await refresh();}
    async function refresh(){await loadAuth();await loadHome();}
    function goSearch(){const p=new URLSearchParams();const keyword=document.getElementById("keyword").value.trim();const city=document.getElementById("city").value.trim();if(keyword)p.set("keyword",keyword);if(city)p.set("city",city);location.href=`/jobs?${p.toString()}`;}
    function submitOnEnter(event){if(event.key==="Enter")goSearch();}
    function scrollSaved(){document.getElementById("savedSection").scrollIntoView({behavior:"smooth",block:"start"});}
    refresh().catch(err=>{document.getElementById("recentJobs").innerHTML=`<div class="empty" style="color:#b42318;">加载失败：${esc(err.message)}</div>`;});
  </script>
</body>
</html>"""


if __name__ == "__main__":
    import uvicorn

    if len(sys.argv) >= 3 and sys.argv[1] == "--run-source":
        _run_source_subprocess(sys.argv[2])
        raise SystemExit(0)
    if len(sys.argv) >= 2 and sys.argv[1] == "--run-job-link-health":
        _run_job_link_health_once_subprocess()
        raise SystemExit(0)

    port = int(os.environ.get("SCRAPER_DASHBOARD_PORT", "8765"))
    uvicorn.run(app, host="127.0.0.1", port=port, log_level="info")

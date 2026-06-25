#!/usr/bin/env python3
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
import hmac
import hashlib
import shutil
import subprocess
import threading
import signal
import time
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
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import String, cast, desc, func, inspect, or_, text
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
settings = get_settings()
_ssh_tunnel = None
_original_db_url = settings.db_url
CONTROL_FILE = APP_DIR / ".local" / "scraper_controls.env"
COMPANY_VALIDATION_DIR = APP_DIR / ".local" / "company_validation"
COMPANY_CONFIGS_FILE = APP_DIR / "app" / "services" / "scraper" / "sources" / "company_configs.py"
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
from app.models.job import CompanyProfile, Job, JobScrapeLog  # noqa: E402
from app.models.saved_job import SavedJob  # noqa: E402
from app.models.user import User  # noqa: E402
from app.services.sms_service import SmsService  # noqa: E402
from app.services.job_service import ScrapeLogService  # noqa: E402
from app.services.scheduler import ALL_SUPPORTED_SOURCES, JobScrapeScheduler  # noqa: E402
from app.api.routes.public_job import router as public_job_router  # noqa: E402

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
    return hashlib.sha256(f"{password}{settings.secret_key}".encode()).hexdigest()


def _dashboard_verify_password(password: str, password_hash: str) -> bool:
    current_hash = _dashboard_hash_password(password)
    legacy_hash = hashlib.sha256(password.encode()).hexdigest()
    return hmac.compare_digest(current_hash, password_hash) or hmac.compare_digest(legacy_hash, password_hash)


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
    file_path = Path(path)
    if not file_path.exists():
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
    rejected_logo = _profile_logo_is_rejected(profile)
    rejected_title = _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url or "")
    rejected_description = _profile_description_is_rejected(profile.description, profile.company_name, profile.source_url or "")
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
    path = Path(settings.scraper_runtime_status_file)
    if not path.exists():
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


@app.get("/", include_in_schema=False)
def root():
    return HTMLResponse((APP_DIR / "app" / "web" / "jobs.html").read_text(encoding="utf-8"))


@app.get("/jobs", response_class=HTMLResponse, include_in_schema=False)
def public_jobs_page():
    return HTMLResponse((APP_DIR / "app" / "web" / "jobs.html").read_text(encoding="utf-8"))


@app.get("/favicon.ico", include_in_schema=False)
def favicon():
    return FileResponse(APP_DIR / "app" / "web" / "assets" / "jobpal-logo.png", media_type="image/png")


@app.get("/api/admin/scraper/dashboard/status", include_in_schema=False)
def dashboard_status():
    return JSONResponse(build_dashboard_status())


@app.get("/api/admin/scraper/dashboard/logs", include_in_schema=False)
def dashboard_logs():
    return JSONResponse({"logs": _read_local_logs(), "generated_at": _now().isoformat()})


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
            "user": {
                "user_id": int(user.id),
                "phone": user.phone,
                "phone_masked": _mask_phone(user.phone),
                "nickname": user.nickname,
                "email": user.email,
                "job_intention": user.job_intention,
                "is_pro": bool(user.is_pro),
                "pro_type": user.pro_type,
            },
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

    async def _send(db):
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

    db = SessionLocal()
    try:
        user = db.query(User).filter(User.phone == phone).first()
        if mode == "password":
            if not user:
                raise HTTPException(status_code=400, detail="手机号未注册，请先注册")
            if not user.password_hash:
                raise HTTPException(status_code=400, detail="该账号未设置密码，请使用验证码登录")
            if not _dashboard_verify_password(password, user.password_hash):
                raise HTTPException(status_code=400, detail="密码错误")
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
            if user:
                user.last_seen_at = datetime.utcnow()
                user.last_ip = request.client.host if request.client else "local"
                user.device_platform = "web_local_dashboard"
                user.app_version = "local-dashboard"
                db.commit()
                db.refresh(user)
            else:
                user = User(
                    provider="phone",
                    provider_user_id=phone,
                    phone=phone,
                    phone_verified=True,
                    device_platform="web_local_dashboard",
                    app_version="local-dashboard",
                    last_seen_at=datetime.utcnow(),
                    last_ip=request.client.host if request.client else "local",
                )
                db.add(user)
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
        query = db.query(Job).filter(Job.is_active == True)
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
    query = request.url.query
    return RedirectResponse(f"/jobs?{query}" if query else "/jobs", status_code=302)


@app.get("/api/admin/scraper/dashboard/home", response_class=HTMLResponse, include_in_schema=False)
def home_page():
    return HTMLResponse(HOME_HTML)


DASHBOARD_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>JobPal 本地爬虫看板</title>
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
    header {
      padding: 20px 24px 18px;
      border-bottom: 1px solid var(--border);
      background: var(--hero-bg);
      position: sticky;
      top: 0;
      z-index: 10;
      box-shadow: var(--shadow-soft);
      overflow: hidden;
    }
    header::before {
      content: "";
      position: absolute;
      inset: 0;
      pointer-events: none;
      background:
        radial-gradient(circle at 12% 0%, rgba(37, 99, 235, .14), transparent 32%),
        radial-gradient(circle at 85% 20%, rgba(22, 121, 76, .10), transparent 28%);
    }
    .header-inner {
      position: relative;
      max-width: 1440px;
      margin: 0 auto;
    }
    .header-row { display: flex; justify-content: space-between; gap: 18px; align-items: flex-start; }
    .brand-kicker {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      min-height: 28px;
      padding: 4px 10px;
      border: 1px solid var(--hero-border);
      border-radius: 999px;
      background: rgba(255, 255, 255, .52);
      color: var(--muted);
      font-size: 12px;
      backdrop-filter: blur(16px);
    }
    :root[data-theme="dark"] .brand-kicker { background: rgba(15, 23, 42, .58); }
    .live-dot {
      width: 8px;
      height: 8px;
      border-radius: 999px;
      background: var(--green);
      box-shadow: 0 0 0 4px rgba(34, 197, 94, .15);
      flex: 0 0 auto;
    }
    h1 { margin: 10px 0 0; font-size: 30px; line-height: 1.14; letter-spacing: 0; }
    .sub { color: var(--muted); margin-top: 8px; display: flex; gap: 10px; flex-wrap: wrap; align-items: center; }
    .sub a {
      color: var(--blue-strong);
      text-decoration: none;
      font-weight: 700;
    }
    .sub a:hover { text-decoration: underline; }
    .header-actions {
      display: grid;
      gap: 10px;
      justify-items: end;
      min-width: min(460px, 48vw);
    }
    .host-status { display: flex; gap: 8px; flex-wrap: wrap; justify-content: flex-end; }
    .host-chip {
      display: inline-flex;
      align-items: center;
      gap: 6px;
      min-height: 30px;
      padding: 5px 10px;
      border: 1px solid var(--hero-border);
      border-radius: 999px;
      background: rgba(255, 255, 255, .6);
      font-size: 12px;
      white-space: nowrap;
      box-shadow: 0 8px 20px rgba(30, 41, 59, .06);
      backdrop-filter: blur(16px);
    }
    :root[data-theme="dark"] .host-chip { background: rgba(15, 23, 42, .58); }
    .theme-toggle {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      border: 1px solid var(--hero-border);
      border-radius: 999px;
      padding: 5px 6px 5px 11px;
      background: rgba(255, 255, 255, .66);
      color: var(--text);
      box-shadow: 0 12px 28px rgba(30, 41, 59, .09);
      backdrop-filter: blur(16px);
      cursor: pointer;
      user-select: none;
    }
    :root[data-theme="dark"] .theme-toggle { background: rgba(15, 23, 42, .66); }
    .theme-toggle input {
      position: absolute;
      opacity: 0;
      pointer-events: none;
    }
    .theme-toggle .switch-track { width: 42px; height: 24px; }
    .theme-toggle .switch-track::after { width: 20px; height: 20px; }
    .theme-toggle input:checked + .switch-track { background: var(--blue-strong); border-color: var(--blue-strong); }
    .theme-toggle input:checked + .switch-track::after { transform: translateX(18px); }
    .hero-metrics {
      display: grid;
      grid-template-columns: repeat(5, minmax(150px, 1fr));
      gap: 12px;
      margin-top: 18px;
    }
    main { padding: 22px 24px 40px; max-width: 1440px; margin: 0 auto; }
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
    .hero-metrics .card {
      background: rgba(255, 255, 255, .72);
      border-color: var(--hero-border);
      box-shadow: 0 14px 34px rgba(30, 41, 59, .08);
      backdrop-filter: blur(18px);
    }
    :root[data-theme="dark"] .hero-metrics .card { background: rgba(15, 23, 42, .64); }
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
      .cards, .two, .companies, .diag-summary, .hero-metrics { grid-template-columns: 1fr; }
      header { position: static; }
      .header-row { flex-direction: column; }
      .header-actions { justify-items: start; min-width: 0; width: 100%; }
      .host-status { justify-content: flex-start; }
      .modal-backdrop { padding: 12px; align-items: stretch; }
      .company-detail-modal { max-height: calc(100vh - 24px); }
      .company-profile { grid-template-columns: 1fr; }
      .company-profile-image, .company-profile-image img, .company-profile-fallback { min-height: 180px; }
    }
  </style>
</head>
<body>
  <header>
    <div class="header-inner">
      <div class="header-row">
        <div>
          <div class="brand-kicker"><span class="live-dot"></span><span>本地只读控制台 · 127.0.0.1</span></div>
        <h1>JobPal 本地爬虫看板</h1>
        <div class="sub">
          <a href="/api/admin/scraper/dashboard/home">JobPal 首页</a>
          <a href="/jobs">活跃职位</a>
          <span id="generated">加载中</span>
          <span id="mode"></span>
        </div>
        <div id="operationNotice" class="notice" style="display:none;"></div>
      </div>
        <div class="header-actions">
          <label class="theme-toggle" title="切换黑白模式">
            <span id="themeLabel">白色模式</span>
            <input id="themeSwitch" type="checkbox" onchange="toggleTheme(this.checked)" />
            <span class="switch-track" aria-hidden="true"></span>
          </label>
          <div id="hostStatus" class="host-status"></div>
        </div>
      </div>
      <div class="hero-metrics">
        <div class="card"><div class="metric-label">爬虫状态</div><div id="workerState" class="metric-value">-</div></div>
        <div class="card"><div class="metric-label">当前运行时长</div><div id="runtime" class="metric-value">-</div></div>
        <div class="card"><div class="metric-label">累计抓到</div><div id="found" class="metric-value">-</div></div>
        <div class="card"><div class="metric-label">累计写入</div><div id="added" class="metric-value">-</div></div>
        <a class="card" href="/jobs" style="text-decoration:none; color:inherit;"><div class="metric-label">活跃职位</div><div id="activeJobs" class="metric-value">-</div></a>
      </div>
    </div>
  </header>
  <main>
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
        const results = [];
        for (const source of sources) {
          const res = await fetch("/api/admin/scraper/dashboard/run-once", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ source })
          });
          const data = await parseApiResponse(res);
          if (!res.ok || data.error) {
            results.push(`失败 ${source}: ${data.error || `HTTP ${res.status}`}`);
          } else {
            results.push(`已启动 ${source}`);
            selectedCrawlerIds.delete(source);
          }
        }
        const failed = results.some(line => line.startsWith("失败"));
        const startedCount = results.filter(line => line.startsWith("已启动")).length;
        showNotice(
          failed ? results.join("\n") : `已启动 ${startedCount} 个爬虫`,
          failed ? "bad" : "ok",
          failed ? 0 : 3000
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
        <a class="nav" href="/jobs">职位搜索</a>
        <button class="nav" style="border:0;background:transparent;cursor:pointer;" onclick="scrollSaved()">收藏</button>
        <a class="nav" href="/api/admin/scraper/dashboard">爬虫看板</a>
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

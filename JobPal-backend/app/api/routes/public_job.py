"""
Public job search API routes.

These endpoints intentionally expose only read/search behavior needed by the
public jobs page. Scraper logs, scheduler controls, and admin routes stay out of
this router so nginx can safely allowlist /api/public/jobs for the public
subdomain.
"""
import copy
import os
from functools import wraps
import inspect
import re
from typing import Optional
import time
from urllib.parse import urlparse

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, Response
from loguru import logger
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.routes.auth import (
    get_job_intention,
    get_user_profile_by_token,
    login_with_phone,
    login_with_phone_password,
    register_with_phone_password,
    send_sms_code,
    update_job_intention,
    update_user_profile_by_token,
)
from app.api.routes.career_profile import (
    get_current_career_profile,
    update_current_career_profile,
)
from app.api.routes.payment import get_user_pro_status
from app.api.routes.redeem_code import (
    RedeemCodeRequest,
    RedeemCodeResponse,
    redeem_code as redeem_membership_code,
)
from app.database import get_db
from app.models.job import CompanyProfile
from app.schemas.auth import (
    LoginResponse,
    PhonePasswordLoginRequest,
    PhonePasswordRegisterRequest,
    SendSmsCodeRequest,
    SendSmsCodeResponse,
    VerifySmsCodeRequest,
)
from app.schemas.career_profile import CareerProfileResponse, UpdateCareerProfileRequest
from app.schemas.job import (
    JobListItem,
    JobListResponse,
    JobResponse,
    JobSuggestResponse,
    JobSuggestionItem,
    JobStatsResponse,
)
from app.services.job_ranking_service import job_ranking_service
from app.services.job_service import HOT_CITIES, JobService
from app.services.company_category_service import (
    company_category_label,
    company_category_options,
    infer_company_category,
    normalize_company_category,
)
from app.services.job_link_health_service import JobLinkHealthService
from app.services.public_api_guard import public_jobs_guard
from app.services.scraper.sources.company_configs import (
    COMPANY_CONFIGS,
    COMPANY_CATEGORIES,
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
    DEFAULT_ACTIVE_COMPANY_IDS,
)

router = APIRouter(prefix="/public/jobs", tags=["Public Jobs"])


PROFILE_LOGO_BLOCKED_DOMAINS = (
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
PROFILE_EXTERNAL_LOGO_SOURCES = {"logo_dev_domain", "brandfetch_domain"}
PROFILE_TEXT_ONLY_SOURCE_DOMAINS = {
    "baike.baidu.com",
    "zh.wikipedia.org",
    "wikipedia.org",
    "baike.sogou.com",
    "baike.so.com",
}
PROFILE_PLATFORM_MARKERS = (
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

_PUBLIC_METADATA_CACHE: dict[tuple, tuple[float, dict]] = {}
_PUBLIC_METADATA_CACHE_MAX_ITEMS = 32
_PUBLIC_METADATA_CACHE_TTL_SECONDS = int(os.environ.get("JOBPAL_PUBLIC_METADATA_CACHE_TTL_SECONDS", "300"))
_PUBLIC_COMPANIES_CACHE_TTL_SECONDS = int(os.environ.get("JOBPAL_PUBLIC_COMPANIES_CACHE_TTL_SECONDS", "600"))


def _public_metadata_cache_enabled() -> bool:
    disabled = os.environ.get("JOBPAL_PUBLIC_METADATA_CACHE_DISABLED", "").strip().lower()
    if disabled in {"1", "true", "yes", "on"}:
        return False
    return not bool(os.environ.get("PYTEST_CURRENT_TEST"))


def _metadata_cache_get(key: tuple) -> Optional[dict]:
    if not _public_metadata_cache_enabled():
        return None
    entry = _PUBLIC_METADATA_CACHE.get(key)
    if not entry:
        return None
    expires_at, payload = entry
    if expires_at <= time.time():
        _PUBLIC_METADATA_CACHE.pop(key, None)
        return None
    return copy.deepcopy(payload)


def _metadata_cache_set(key: tuple, payload: dict, ttl_seconds: int) -> None:
    if not _public_metadata_cache_enabled() or ttl_seconds <= 0:
        return
    if len(_PUBLIC_METADATA_CACHE) >= _PUBLIC_METADATA_CACHE_MAX_ITEMS:
        now = time.time()
        expired_keys = [cache_key for cache_key, (expires_at, _) in _PUBLIC_METADATA_CACHE.items() if expires_at <= now]
        for cache_key in expired_keys:
            _PUBLIC_METADATA_CACHE.pop(cache_key, None)
        if len(_PUBLIC_METADATA_CACHE) >= _PUBLIC_METADATA_CACHE_MAX_ITEMS:
            oldest_key = min(_PUBLIC_METADATA_CACHE, key=lambda cache_key: _PUBLIC_METADATA_CACHE[cache_key][0])
            _PUBLIC_METADATA_CACHE.pop(oldest_key, None)
    _PUBLIC_METADATA_CACHE[key] = (time.time() + ttl_seconds, copy.deepcopy(payload))


def _set_public_cache_headers(response: Response, max_age_seconds: int, cache_status: str) -> None:
    response.headers["Cache-Control"] = f"public, max-age={max_age_seconds}, stale-while-revalidate={max_age_seconds * 2}"
    response.headers["X-JobPal-Cache"] = cache_status
PROFILE_RECRUITING_PLACEHOLDER_PATTERNS = (
    r"^(?:加入|到).{2,80}(?:开启|开始)你的新工作$",
    r"^加入.{2,80}$",
    r"^开启你的新工作$",
)


def public_api_guard(action: str):
    def decorator(handler):
        @wraps(handler)
        async def wrapper(*args, **kwargs):
            try:
                return await handler(*args, **kwargs)
            except HTTPException:
                raise
            except Exception as exc:
                logger.exception("[PUBLIC_JOBS] {} failed: {}", action, exc)
                raise HTTPException(
                    status_code=503,
                    detail="职位服务暂不可用，请稍后重试",
                ) from exc

        return wrapper

    return decorator


def _call_search_and_rank_compat(**params):
    signature = inspect.signature(job_ranking_service.search_and_rank)
    supported_params = {
        key: value
        for key, value in params.items()
        if key in signature.parameters
    }
    ignored_params = sorted(set(params) - set(supported_params))
    if ignored_params:
        logger.info("[PUBLIC_JOBS] search_and_rank ignores unsupported params: {}", ignored_params)
    return job_ranking_service.search_and_rank(**supported_params)


def _company_config_groups() -> dict[str, str]:
    groups = {}
    for group, configs in COMPANY_CATEGORIES.items():
        for company_id in configs:
            groups.setdefault(company_id, group)
    return groups


def _company_profiles_by_id(db: Session) -> dict[str, CompanyProfile]:
    try:
        return {
            profile.company_id: profile
            for profile in db.query(CompanyProfile).all()
            if profile.company_id
        }
    except SQLAlchemyError as exc:
        db.rollback()
        logger.warning("[PUBLIC_JOBS] company profile category lookup skipped: {}", exc)
        return {}


def _sync_company_profile_categories(db: Session, items: list[dict], profiles: dict[str, CompanyProfile]) -> None:
    try:
        changed = False
        for item in items:
            company_id = item.get("company_id")
            if not company_id:
                continue
            profile = profiles.get(company_id)
            if not profile:
                profile = CompanyProfile(
                    company_id=company_id,
                    company_name=item.get("name") or company_id,
                    company_name_en=item.get("name_en") or None,
                    category=item.get("category"),
                    title=item.get("name") or company_id,
                    description=item.get("summary"),
                    source_url=item.get("career_url"),
                    source_label=item.get("source_domain"),
                    confidence="medium",
                    status="ok",
                    review_status="auto",
                )
                db.add(profile)
                profiles[company_id] = profile
                changed = True
                continue
            if not profile.category and item.get("category"):
                profile.category = item["category"]
                changed = True
        if changed:
            db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        logger.warning("[PUBLIC_JOBS] company profile category sync skipped: {}", exc)


def _profile_registrable_domain(hostname: str) -> Optional[str]:
    host = hostname.lower().strip(".")
    if not host or host == "localhost":
        return None
    labels = [label for label in host.split(".") if label]
    if len(labels) < 2:
        return host
    if len(labels) >= 3 and ".".join(labels[-2:]) in {"com.cn", "net.cn", "org.cn", "co.jp", "com.hk"}:
        return ".".join(labels[-3:])
    return ".".join(labels[-2:])


def _profile_hostname_matches(hostname: str, blocked_domains) -> bool:
    host = hostname.lower().strip(".")
    domain = _profile_registrable_domain(host) or host
    return any(
        host == blocked
        or host.endswith(f".{blocked}")
        or domain == blocked
        or domain.endswith(f".{blocked}")
        for blocked in blocked_domains
    )


def _profile_compact_text(value: Optional[str]) -> str:
    return re.sub(r"\s+", "", str(value or "")).lower()


def _profile_text_mentions_company(value: Optional[str], company_name: str) -> bool:
    text_value = _profile_compact_text(value)
    company_hint = _profile_compact_text(re.sub(r"[（(].*?[）)]", "", company_name or ""))
    if not text_value or not company_hint:
        return False
    aliases = {
        company_hint,
        company_hint.replace("集团", ""),
        company_hint.replace("股份", ""),
        company_hint.replace("有限公司", ""),
    }
    return any(len(alias) >= 2 and alias in text_value for alias in aliases)


def _profile_source_is_blocked(source_url: str = "") -> bool:
    parsed = urlparse(str(source_url or ""))
    return bool(parsed.hostname and _profile_hostname_matches(parsed.hostname, PROFILE_LOGO_BLOCKED_DOMAINS))


def _profile_source_is_text_only(source_url: str = "") -> bool:
    parsed = urlparse(str(source_url or ""))
    return bool(parsed.hostname and _profile_hostname_matches(parsed.hostname, PROFILE_TEXT_ONLY_SOURCE_DOMAINS))


def _profile_description_is_public(profile: CompanyProfile, description: str) -> bool:
    if not description:
        return False
    text_value = _profile_compact_text(description)
    if any(re.search(pattern, text_value, re.IGNORECASE) for pattern in PROFILE_RECRUITING_PLACEHOLDER_PATTERNS):
        return False
    if _profile_text_mentions_company(description, profile.company_name):
        return True
    if not _profile_source_is_blocked(profile.source_url or ""):
        return True
    return not any(marker in text_value for marker in PROFILE_PLATFORM_MARKERS)


def _profile_image_is_public(profile: CompanyProfile, image_url: str) -> bool:
    if not image_url:
        return False
    image_source = profile.image_source or ""
    if _profile_source_is_blocked(profile.source_url or "") and image_source not in PROFILE_EXTERNAL_LOGO_SOURCES:
        return False
    if _profile_source_is_text_only(profile.source_url or "") and image_source not in PROFILE_EXTERNAL_LOGO_SOURCES:
        return False
    return True


def _public_company_profile_fields(profile: Optional[CompanyProfile]) -> dict:
    """Return company profile fields that are safe to show on the public jobs page."""
    if not profile:
        return {}

    review_status = str(profile.review_status or "").lower()
    status = str(profile.status or "").lower()
    if review_status == "rejected" or status in {"failed", "pending"}:
        return {}
    if not profile.fetched_at and not profile.raw_payload:
        return {}

    description = (profile.description or "").strip()
    image_url = (profile.image_url or "").strip()
    if not _profile_description_is_public(profile, description):
        description = ""
    if not _profile_image_is_public(profile, image_url):
        image_url = ""
    source_url = (profile.source_url or "").strip()
    source_label = (profile.source_label or "").strip()
    if not description and not image_url:
        return {}

    return {
        "profile_title": (profile.title or "").strip() or None,
        "profile_description": description or None,
        "profile_image_url": image_url or None,
        "profile_source_url": source_url or None,
        "profile_source_label": source_label or None,
        "profile_confidence": profile.confidence,
        "profile_review_status": profile.review_status,
        "profile_fetched_at": profile.fetched_at.isoformat() if profile.fetched_at else None,
        "profile_expires_at": profile.expires_at.isoformat() if profile.expires_at else None,
    }


def _company_directory_item(company_id: str, stage: str, config_group: str = "", profile: Optional[CompanyProfile] = None) -> Optional[dict]:
    config = COMPANY_CONFIGS.get(company_id)
    if not config:
        return None

    parsed = urlparse(config.career_url or "")
    host = parsed.netloc.replace("www.", "")
    source_label = host or "官方招聘入口"
    inferred_category = infer_company_category(
        company_id=config.company_id,
        company_name=config.company_name,
        industry=config.company_industry or "",
        config_group=config_group,
    )
    category = normalize_company_category(getattr(profile, "category", None) or inferred_category)
    category_label = company_category_label(category)
    tags = [
        item.strip()
        for item in [
            category_label,
            *(config.company_industry or "").replace("／", "/").split("/"),
            config.company_size,
            f"{stage}白名单" if stage else "白名单",
        ]
        if item and item.strip()
    ]
    summary_parts = []
    if config.company_industry:
        summary_parts.append(f"聚焦{config.company_industry}")
    if config.company_size:
        summary_parts.append(f"规模{config.company_size}")
    summary_parts.append("已接入 JobPal 白名单公司库，优先展示官方招聘入口与可申请职位")
    profile_fields = _public_company_profile_fields(profile)
    profile_description = profile_fields.get("profile_description")
    return {
        "company_id": config.company_id,
        "name": config.company_name,
        "value": config.company_name,
        "name_en": config.company_name_en,
        "industry": config.company_industry,
        "size": config.company_size,
        "location": config.default_location,
        "career_url": config.career_url,
        "source_domain": source_label,
        "whitelist_stage": stage,
        "category": category,
        "category_label": category_label,
        "note": "白名单公司",
        "summary": profile_description or ("，".join(summary_parts) + "。"),
        "tags": tags[:6],
        **profile_fields,
    }


@router.get("/companies")
async def get_public_companies(response: Response, db: Session = Depends(get_db)):
    """Public company directory built from the verified company whitelist."""
    cache_key = ("companies",)
    cached = _metadata_cache_get(cache_key)
    if cached is not None:
        _set_public_cache_headers(response, _PUBLIC_COMPANIES_CACHE_TTL_SECONDS, "hit")
        return cached

    stages = {
        **{company_id: "P0" for company_id in COMPANY_P0_IDS},
        **{company_id: "P1" for company_id in COMPANY_P1_IDS},
    }
    config_groups = _company_config_groups()
    profiles = _company_profiles_by_id(db)
    items = []
    seen = set()
    for company_id in DEFAULT_ACTIVE_COMPANY_IDS:
        if company_id in seen:
            continue
        seen.add(company_id)
        item = _company_directory_item(
            company_id,
            stages.get(company_id, "白名单"),
            config_groups.get(company_id, ""),
            profiles.get(company_id),
        )
        if item:
            items.append(item)

    items.sort(key=lambda item: item["name"])
    _sync_company_profile_categories(db, items, profiles)
    categories = company_category_options(item.get("category") for item in items)
    payload = {
        "total": len(items),
        "categories": categories,
        "items": items,
    }
    _metadata_cache_set(cache_key, payload, _PUBLIC_COMPANIES_CACHE_TTL_SECONDS)
    _set_public_cache_headers(response, _PUBLIC_COMPANIES_CACHE_TTL_SECONDS, "miss")
    return payload


@router.get("", response_model=JobListResponse)
@public_api_guard("list")
async def list_public_jobs(
    req: Request,
    keyword: Optional[str] = Query(None, description="搜索关键词"),
    city: Optional[str] = Query(None, description="城市筛选"),
    source: Optional[str] = Query(None, description="来源筛选"),
    salary_min: Optional[int] = Query(None, description="最低薪资筛选"),
    salary_max: Optional[int] = Query(None, description="最高薪资筛选"),
    is_remote: Optional[bool] = Query(None, description="是否远程"),
    education: Optional[str] = Query(None, description="学历筛选"),
    experience: Optional[str] = Query(None, description="经验筛选"),
    company: Optional[str] = Query(None, description="公司筛选"),
    days: int = Query(30, description="最近N天发布", ge=1, le=90),
    page: int = Query(1, ge=1, description="页码"),
    page_size: int = Query(20, ge=1, le=50, description="每页数量"),
    include_total: bool = Query(True, description="是否计算精确总数；网页首屏可关闭以降低延迟"),
    db: Session = Depends(get_db),
):
    """Public read-only job search."""
    public_jobs_guard.enforce_unauth_list_page(req, page)
    started_at = time.time()
    result = _call_search_and_rank_compat(
        db=db,
        keyword=keyword,
        user_intention=None,
        city=city,
        source=source,
        salary_min=salary_min,
        salary_max=salary_max,
        is_remote=is_remote,
        education=education,
        experience=experience,
        company=company,
        days=days,
        page=page,
        page_size=page_size,
        include_total=include_total,
    )
    query_log = None
    if keyword or city:
        query_log = JobService.log_search_query(
            db=db,
            query=keyword or "",
            normalized_query=result.get("query_info", {}).get("normalized_query") if result.get("query_info") else None,
            corrected_query=result.get("corrected_query"),
            query_type=result.get("query_info", {}).get("query_type") if result.get("query_info") else None,
            city=city,
            result_count=result["total"],
            suggestion_count=len(result.get("suggestions") or []),
            zero_result=(result["total"] == 0),
            used_fallback=bool(result.get("fallback_reason")),
            latency_ms=int((time.time() - started_at) * 1000),
        )

    return JobListResponse(
        total=result["total"],
        page=result["page"],
        page_size=result["page_size"],
        items=[JobListItem(**item) for item in result["items"]],
        has_more_in_city=result.get("has_more_in_city"),
        other_city_count=result.get("other_city_count"),
        suggestions=result.get("suggestions"),
        corrected_query=result.get("corrected_query"),
        fallback_reason=result.get("fallback_reason"),
        query_log_id=query_log.id if query_log else None,
    )


@router.get("/stats", response_model=JobStatsResponse)
@public_api_guard("stats")
async def get_public_job_stats(response: Response, db: Session = Depends(get_db)):
    """Public aggregate job stats."""
    cache_key = ("stats",)
    cached = _metadata_cache_get(cache_key)
    if cached is not None:
        _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "hit")
        return cached
    payload = JobService.get_job_stats(db)
    _metadata_cache_set(cache_key, payload, _PUBLIC_METADATA_CACHE_TTL_SECONDS)
    _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "miss")
    return payload


@router.get("/cities")
@public_api_guard("cities")
async def get_public_cities(response: Response, db: Session = Depends(get_db)):
    """Public city options."""
    cache_key = ("cities",)
    cached = _metadata_cache_get(cache_key)
    if cached is not None:
        _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "hit")
        return cached
    available_cities = JobService.get_unique_cities(db, normalized=True)
    payload = {
        "hot_cities": HOT_CITIES,
        "available_cities": available_cities,
        "cities": available_cities,
    }
    _metadata_cache_set(cache_key, payload, _PUBLIC_METADATA_CACHE_TTL_SECONDS)
    _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "miss")
    return payload


@router.get("/filter-options")
@public_api_guard("filter_options")
async def get_public_filter_options(
    response: Response,
    days: int = Query(90, description="最近N天发布", ge=1, le=365),
    company_limit: int = Query(80, description="返回公司数量上限", ge=1, le=200),
    db: Session = Depends(get_db),
):
    """Public filter options."""
    cache_key = ("filter_options", days, company_limit)
    cached = _metadata_cache_get(cache_key)
    if cached is not None:
        _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "hit")
        return cached
    if hasattr(JobService, "get_filter_options"):
        payload = JobService.get_filter_options(db, days=days, company_limit=company_limit)
        _metadata_cache_set(cache_key, payload, _PUBLIC_METADATA_CACHE_TTL_SECONDS)
        _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "miss")
        return payload
    payload = {
        "education": [{"label": "学历不限", "value": "", "count": None}],
        "experience": [{"label": "经验不限", "value": "", "count": None}],
        "company": [{"label": "公司不限", "value": "", "count": None}],
    }
    _metadata_cache_set(cache_key, payload, _PUBLIC_METADATA_CACHE_TTL_SECONDS)
    _set_public_cache_headers(response, _PUBLIC_METADATA_CACHE_TTL_SECONDS, "miss")
    return payload


@router.get("/suggest", response_model=JobSuggestResponse)
@public_api_guard("suggest")
async def suggest_public_jobs(
    q: str = Query(..., min_length=1, description="搜索前缀 / 联想关键词"),
    limit: int = Query(8, ge=1, le=20, description="建议数量"),
    db: Session = Depends(get_db),
):
    """Public search suggestions."""
    suggestions = JobService.get_search_suggestions(db, q, limit=limit)
    corrections = [item for item in suggestions if item["type"] == "correction"]
    return JobSuggestResponse(
        query=q,
        corrected_query=corrections[0]["text"] if corrections else None,
        suggestions=[JobSuggestionItem(**item) for item in suggestions],
    )


@router.post("/auth/send-code", response_model=SendSmsCodeResponse)
async def send_public_login_sms_code(
    request: SendSmsCodeRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Compatibility auth endpoint for the public jobs page nginx allowlist."""
    return await send_sms_code(request, req, db)


@router.post("/auth/login", response_model=LoginResponse)
async def login_public_jobs_with_phone_code(
    request: VerifySmsCodeRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Compatibility auth endpoint for the public jobs page nginx allowlist."""
    return await login_with_phone(request, req, db)


@router.post("/auth/phone-login", response_model=LoginResponse)
async def login_public_jobs_with_phone_password(
    request: PhonePasswordLoginRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Compatibility auth endpoint for the public jobs page nginx allowlist."""
    return await login_with_phone_password(request, req, db)


@router.post("/auth/phone-register", response_model=LoginResponse)
async def register_public_jobs_with_phone_password(
    request: PhonePasswordRegisterRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Compatibility auth endpoint for the public jobs page nginx allowlist."""
    return await register_with_phone_password(request, req, db)


@router.get("/auth/user/profile")
async def get_public_jobs_user_profile(
    req: Request,
    db: Session = Depends(get_db),
):
    """Expose the token-protected account profile through the public web allowlist."""
    return await get_user_profile_by_token(req, db)


@router.put("/auth/user/profile")
async def update_public_jobs_user_profile(
    req: Request,
    db: Session = Depends(get_db),
):
    """Update the signed-in account profile through the public web allowlist."""
    return await update_user_profile_by_token(req, db)


@router.get("/auth/user/job-intention")
async def get_public_jobs_job_intention(
    req: Request,
    db: Session = Depends(get_db),
):
    """Expose the token-protected job intention through the public web allowlist."""
    return await get_job_intention(req, db)


@router.put("/auth/user/job-intention")
async def update_public_jobs_job_intention(
    req: Request,
    db: Session = Depends(get_db),
):
    """Update the signed-in job intention through the public web allowlist."""
    return await update_job_intention(req, db)


@router.get("/career-profile/me", response_model=CareerProfileResponse)
async def get_public_jobs_career_profile(
    req: Request,
    db: Session = Depends(get_db),
):
    """Load the signed-in user's cloud career profile for the web workspace."""
    return await get_current_career_profile(req, db)


@router.put("/career-profile/me", response_model=CareerProfileResponse)
async def update_public_jobs_career_profile(
    payload: UpdateCareerProfileRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Persist the signed-in user's cloud career profile from the web workspace."""
    return await update_current_career_profile(payload, req, db)


@router.get("/payment/user/pro-status")
async def get_public_jobs_user_pro_status(
    req: Request,
    authorization: str = Header(None, alias="Authorization"),
    db: Session = Depends(get_db),
):
    """Compatibility membership endpoint for the public jobs page nginx allowlist."""
    return await get_user_pro_status(req, authorization, db)


@router.post("/redeem-code/redeem", response_model=RedeemCodeResponse)
async def redeem_public_jobs_membership_code(
    payload: RedeemCodeRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """Compatibility redeem endpoint for the public jobs page nginx allowlist."""
    return await redeem_membership_code(payload, req, db)


@router.get("/{job_id}", response_model=JobResponse)
@public_api_guard("detail")
async def get_public_job_detail(
    job_id: int,
    req: Request,
    db: Session = Depends(get_db),
):
    """Public job detail."""
    public_jobs_guard.enforce_unauth_detail_limit(req, job_id)
    job = JobService.get_job_by_id(db, job_id)
    if not job or not job.is_active:
        raise HTTPException(status_code=404, detail="职位不存在")
    JobService.increment_view_count(db, job_id)
    return JobResponse.model_validate(job)


@router.post("/{job_id}/apply-click")
@public_api_guard("apply_click")
async def track_public_apply_click(
    job_id: int,
    req: Request,
    db: Session = Depends(get_db),
):
    """Track a public apply click and return the original apply URL."""
    public_jobs_guard.enforce_unauth_apply_limit(req, job_id)
    job = JobService.get_job_by_id(db, job_id)
    if not job or not job.is_active:
        raise HTTPException(status_code=404, detail="职位不存在")
    if job.link_check_status == "invalid":
        JobLinkHealthService.mark_job_invalid(db, job, job.link_check_reason or "invalid_link")
        raise HTTPException(status_code=404, detail="职位已失效")
    JobService.increment_apply_count(db, job_id)
    return {
        "success": True,
        "redirect_url": job.application_url or job.url,
    }

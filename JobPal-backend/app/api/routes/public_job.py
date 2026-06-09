"""
Public job search API routes.

These endpoints intentionally expose only read/search behavior needed by the
public jobs page. Scraper logs, scheduler controls, and admin routes stay out of
this router so nginx can safely allowlist /api/public/jobs for the public
subdomain.
"""
from functools import wraps
import inspect
from typing import Optional
import time

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from loguru import logger
from sqlalchemy.orm import Session

from app.api.routes.auth import (
    login_with_phone,
    login_with_phone_password,
    send_sms_code,
)
from app.database import get_db
from app.schemas.auth import (
    LoginResponse,
    PhonePasswordLoginRequest,
    SendSmsCodeRequest,
    SendSmsCodeResponse,
    VerifySmsCodeRequest,
)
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
from app.services.job_link_health_service import JobLinkHealthService
from app.services.job_filter_normalizer import (
    normalize_company,
    normalize_education,
    normalize_experience,
)

router = APIRouter(prefix="/public/jobs", tags=["Public Jobs"])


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


def _matches_optional_filters(item: dict, education: Optional[str], experience: Optional[str], company: Optional[str]) -> bool:
    target_education = normalize_education(education)
    target_experience = normalize_experience(experience)
    target_company = normalize_company(company)
    if target_education and normalize_education(item.get("education_required")) != target_education:
        return False
    if target_experience and normalize_experience(item.get("experience_required")) != target_experience:
        return False
    if target_company and normalize_company(item.get("company")) != target_company:
        return False
    return True


@router.get("", response_model=JobListResponse)
@public_api_guard("list")
async def list_public_jobs(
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
    db: Session = Depends(get_db),
):
    """Public read-only job search."""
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
    )
    if education or experience or company:
        result["items"] = [
            item for item in result.get("items", [])
            if _matches_optional_filters(item, education, experience, company)
        ]
        result["total"] = len(result["items"])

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
async def get_public_job_stats(db: Session = Depends(get_db)):
    """Public aggregate job stats."""
    return JobStatsResponse(**JobService.get_job_stats(db))


@router.get("/cities")
@public_api_guard("cities")
async def get_public_cities(db: Session = Depends(get_db)):
    """Public city options."""
    available_cities = JobService.get_unique_cities(db, normalized=True)
    return {
        "hot_cities": HOT_CITIES,
        "available_cities": available_cities,
        "cities": available_cities,
    }


@router.get("/filter-options")
@public_api_guard("filter_options")
async def get_public_filter_options(
    days: int = Query(90, description="最近N天发布", ge=1, le=365),
    company_limit: int = Query(80, description="返回公司数量上限", ge=1, le=200),
    db: Session = Depends(get_db),
):
    """Public filter options."""
    if hasattr(JobService, "get_filter_options"):
        return JobService.get_filter_options(db, days=days, company_limit=company_limit)
    return {
        "education": [{"label": "学历不限", "value": "", "count": None}],
        "experience": [{"label": "经验不限", "value": "", "count": None}],
        "company": [{"label": "公司不限", "value": "", "count": None}],
    }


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


@router.get("/{job_id}", response_model=JobResponse)
@public_api_guard("detail")
async def get_public_job_detail(
    job_id: int,
    db: Session = Depends(get_db),
):
    """Public job detail."""
    job = JobService.get_job_by_id(db, job_id)
    if not job or not job.is_active:
        raise HTTPException(status_code=404, detail="职位不存在")
    JobService.increment_view_count(db, job_id)
    return JobResponse.model_validate(job)


@router.post("/{job_id}/apply-click")
@public_api_guard("apply_click")
async def track_public_apply_click(
    job_id: int,
    db: Session = Depends(get_db),
):
    """Track a public apply click and return the original apply URL."""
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

"""
Job API routes - endpoints for job listings.

智能排序说明：
1. /jobs 接口已升级为智能排序，后端计算匹配分数并排序
2. 排序规则：相关性(45%) + 匹配度(25%) + 新鲜度(15%) + 质量(15%)
3. 城市优先级：目标城市 > 远程 > 同地区其他城市（不跨国）
4. 前端只需展示，无需二次排序
"""
from typing import Optional, List
from datetime import datetime, timedelta
import time
from fastapi import APIRouter, Depends, HTTPException, Query, BackgroundTasks, Body, Request
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.api.dependencies import _verify_token
from app.models.user import User
from app.services.agent.memory_service import MemoryService
from app.services.job_service import JobService, ScrapeLogService
from app.services.job_link_health_service import JobLinkHealthService
from app.services.job_ranking_service import job_ranking_service
from app.services.scheduler import get_scheduler
from app.services.job_quality import complete_job_filter
from app.schemas.job import (
    JobResponse, 
    JobListResponse, 
    JobListItem,
    JobSearchParams,
    JobStatsResponse,
    ScrapeLogResponse,
    SearchQueryLogResponse,
    JobSuggestResponse,
    JobSuggestionItem,
    UserIntention
)

router = APIRouter(prefix="/jobs", tags=["Jobs"])


def _optional_memory_user(request: Request, db: Session) -> Optional[User]:
    authorization = request.headers.get("Authorization", "")
    if authorization.startswith("Bearer "):
        payload = _verify_token(authorization.replace("Bearer ", ""))
        if payload and payload.get("user_id"):
            user = db.query(User).filter(User.id == payload["user_id"]).first()
            if user:
                return user
    user_id = request.headers.get("X-User-Id")
    if user_id:
        try:
            from app.services.user_service import UserService
            return UserService(db).get_or_create_user(
                provider_user_id=user_id,
                provider="anonymous",
                ip_address=request.client.host if request.client else None,
                device_platform="web",
                app_version=request.headers.get("X-App-Version"),
            )
        except Exception:
            logger.debug("Could not resolve optional memory user for apply-click")
    return None


def _job_memory_snapshot(job) -> dict:
    return {
        "job_id": job.id,
        "title": job.title,
        "job_title": job.title,
        "company": job.company,
        "city": "/".join(job.city or []) if isinstance(job.city, list) else (job.city or ""),
        "salary_raw": job.salary_raw,
        "salary_min": job.salary_min,
        "salary_max": job.salary_max,
        "experience_required": job.experience_required,
        "education_required": job.education_required,
        "is_remote": bool(job.is_remote),
        "source": job.source,
        "url": job.url,
        "surface": "backend_apply_click",
    }


@router.get("", response_model=JobListResponse)
async def list_jobs(
    keyword: Optional[str] = Query(None, description="搜索关键词"),
    city: Optional[str] = Query(None, description="城市筛选"),
    source: Optional[str] = Query(None, description="来源筛选 (v2ex, boss, lagou, eleduck)"),
    salary_min: Optional[int] = Query(None, description="最低薪资筛选"),
    salary_max: Optional[int] = Query(None, description="最高薪资筛选"),
    is_remote: Optional[bool] = Query(None, description="是否远程"),
    education: Optional[str] = Query(None, description="学历筛选（使用 /jobs/filter-options 返回的 value）"),
    experience: Optional[str] = Query(None, description="经验筛选（使用 /jobs/filter-options 返回的 value）"),
    company: Optional[str] = Query(None, description="公司筛选（使用 /jobs/filter-options 返回的 value）"),
    days: int = Query(30, description="最近N天发布", ge=1, le=90),
    page: int = Query(1, ge=1, description="页码"),
    page_size: int = Query(20, ge=1, le=100, description="每页数量"),
    exclude_ids: Optional[str] = Query(None, description="排除的职位ID列表（逗号分隔）"),
    # 用户求职意向（用于智能排序）
    intention_position: Optional[str] = Query(None, description="求职意向-目标岗位"),
    intention_cities: Optional[str] = Query(None, description="求职意向-目标城市（逗号分隔）"),
    intention_salary_min: Optional[int] = Query(None, description="求职意向-期望最低月薪"),
    intention_salary_max: Optional[int] = Query(None, description="求职意向-期望最高月薪"),
    intention_experience: Optional[str] = Query(None, description="求职意向-工作经验"),
    intention_job_type: Optional[str] = Query(None, description="求职意向-工作类型"),
    db: Session = Depends(get_db)
):
    """
    获取职位列表（智能排序版本）
    
    ## 排序规则
    - **相关性 (45%)**: 关键词与职位标题/技能的匹配程度
    - **匹配度 (25%)**: 与用户求职意向的匹配程度（薪资、经验、工作类型）
    - **新鲜度 (15%)**: 发布时间越近分数越高
    - **质量 (15%)**: 职位信息完整度
    
    ## 城市优先级
    1. 目标城市的职位优先展示
    2. 远程工作等同于所有城市
    3. 目标城市职位展示完后，再推荐同地区其他城市
    4. 不跨国推荐（中国用户不会看到海外职位）
    
    ## 参数说明
    - **keyword**: 搜索关键词（优先级高于 intention_position）
    - **city**: 城市筛选（优先级高于 intention_cities）
    - **intention_***: 用户求职意向，用于个性化排序
    """
    started_at = time.time()

    # 解析排除的ID列表
    excluded_ids = []
    if exclude_ids:
        try:
            excluded_ids = [int(id.strip()) for id in exclude_ids.split(",") if id.strip()]
        except ValueError:
            pass
    
    # 解析求职意向城市列表
    intention_city_list = []
    if intention_cities:
        intention_city_list = [c.strip() for c in intention_cities.split(",") if c.strip()]
    
    # 构建用户意向
    user_intention = {}
    if intention_position:
        user_intention["position"] = intention_position
    if intention_city_list:
        user_intention["work_cities"] = intention_city_list
    if intention_salary_min:
        user_intention["salary_min"] = intention_salary_min
    if intention_salary_max:
        user_intention["salary_max"] = intention_salary_max
    if intention_experience:
        user_intention["experience"] = intention_experience
    if intention_job_type:
        user_intention["job_type"] = intention_job_type
    
    # 使用智能排序服务
    result = job_ranking_service.search_and_rank(
        db=db,
        keyword=keyword,
        user_intention=user_intention if user_intention else None,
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
        exclude_ids=excluded_ids,
    )
    
    # 构建响应
    items = []
    for item in result["items"]:
        items.append(JobListItem(
            id=item["id"],
            title=item["title"],
            company=item["company"],
            city=item.get("city"),
            salary_min=item.get("salary_min"),
            salary_max=item.get("salary_max"),
            salary_raw=item.get("salary_raw"),
            is_remote=item.get("is_remote", False),
            tags=item.get("tags"),
            skills=item.get("skills"),
            source=item["source"],
            url=item["url"],
            pub_date=item.get("pub_date"),
            created_at=item.get("created_at"),
            # 列表快速预览字段
            experience_required=item.get("experience_required"),
            education_required=item.get("education_required"),
            company_size=item.get("company_size"),
            # 智能排序字段
            match_score=item.get("match_score"),
            score_details=item.get("score_details"),
            city_priority=item.get("city_priority"),
            match_reasons=item.get("match_reasons"),
        ))
    
    query_log = None
    if keyword or intention_position or city:
        latency_ms = int((time.time() - started_at) * 1000)
        query_log = JobService.log_search_query(
            db=db,
            query=search_term if (search_term := (keyword or intention_position or "")) else "",
            normalized_query=result.get("query_info", {}).get("normalized_query") if result.get("query_info") else None,
            corrected_query=result.get("corrected_query"),
            query_type=result.get("query_info", {}).get("query_type") if result.get("query_info") else None,
            city=city,
            result_count=result["total"],
            suggestion_count=len(result.get("suggestions") or []),
            zero_result=(result["total"] == 0),
            used_fallback=bool(result.get("fallback_reason")),
            latency_ms=latency_ms,
        )

    return JobListResponse(
        total=result["total"],
        page=result["page"],
        page_size=result["page_size"],
        items=items,
        has_more_in_city=result.get("has_more_in_city"),
        other_city_count=result.get("other_city_count"),
        suggestions=result.get("suggestions"),
        corrected_query=result.get("corrected_query"),
        fallback_reason=result.get("fallback_reason"),
        query_log_id=query_log.id if query_log else None,
    )


@router.get("/stats", response_model=JobStatsResponse)
async def get_job_stats(db: Session = Depends(get_db)):
    """
    获取职位统计数据
    
    返回总职位数、各来源分布、各城市分布、平均薪资等
    """
    stats = JobService.get_job_stats(db)
    return JobStatsResponse(**stats)


@router.get("/cities")
async def get_cities(db: Session = Depends(get_db)):
    """
    获取城市列表
    
    返回:
    - hot_cities: 热门城市列表（默认展示）
    - available_cities: 数据库中有职位的城市（归一化后）
    - cities: 兼容旧版本（同 available_cities）
    """
    from app.services.job_service import HOT_CITIES
    
    # 获取数据库中实际有职位的城市（归一化后）
    available_cities = JobService.get_unique_cities(db, normalized=True)
    
    return {
        "hot_cities": HOT_CITIES,
        "available_cities": available_cities,
        "cities": available_cities,  # 兼容旧版本
    }


@router.get("/sources")
async def get_sources(db: Session = Depends(get_db)):
    """获取所有数据来源列表"""
    sources = JobService.get_unique_sources(db)
    return {"sources": sources}


@router.get("/filter-options")
async def get_filter_options(
    days: int = Query(90, description="最近N天发布", ge=1, le=365),
    company_limit: int = Query(80, description="返回公司数量上限", ge=1, le=300),
    db: Session = Depends(get_db)
):
    """
    获取已合并的筛选选项。

    学历、经验、公司会把同义/脏数据合并为稳定标签，例如：
    - bachelor / 本科及以上 -> 本科
    - 3年以上 / 三年以上工作经验 / 3+ years -> 3-5年
    - 淘天集团 / 饿了么 / 阿里巴巴集团 -> 阿里巴巴
    """
    return JobService.get_filter_options(db, days=days, company_limit=company_limit)


@router.get("/city-check/{city}")
async def check_city_jobs(
    city: str,
    days: int = Query(30, description="最近N天"),
    db: Session = Depends(get_db)
):
    """
    检查指定城市是否有职位
    
    返回:
    - city: 查询的城市
    - normalized_city: 归一化后的城市名
    - job_count: 职位数量
    - has_jobs: 是否有职位
    - nearby_cities: 附近城市列表（当无职位时提供）
    - remote_count: 远程职位数量
    """
    from app.services.job_service import normalize_city, get_nearby_cities
    
    normalized = normalize_city(city)
    job_count = JobService.get_city_job_count(db, city, days=days)
    
    result = {
        "city": city,
        "normalized_city": normalized,
        "job_count": job_count,
        "has_jobs": job_count > 0,
    }
    
    # 如果没有职位，提供附近城市信息
    if job_count == 0:
        nearby = get_nearby_cities(city)
        nearby_with_counts = []
        for nc in nearby:
            nc_count = JobService.get_city_job_count(db, nc, days=days)
            if nc_count > 0:
                nearby_with_counts.append({"city": nc, "job_count": nc_count})
        result["nearby_cities"] = nearby_with_counts
        
        # 远程职位数量
        from sqlalchemy import func
        from datetime import timedelta
        from app.models.job import Job
        cutoff = datetime.utcnow() - timedelta(days=days)
        remote_count = db.query(func.count(Job.id)).filter(
            Job.is_active == True,
            Job.is_remote == True,
            complete_job_filter(),
            Job.pub_date >= cutoff
        ).scalar() or 0
        result["remote_count"] = remote_count
    
    return result




@router.get("/suggest", response_model=JobSuggestResponse)
async def suggest_jobs(
    q: str = Query(..., min_length=1, description="搜索前缀 / 联想关键词"),
    limit: int = Query(8, ge=1, le=20, description="建议数量"),
    db: Session = Depends(get_db)
):
    """返回搜索联想和纠错建议。"""
    suggestions = JobService.get_search_suggestions(db, q, limit=limit)
    corrected = None
    corrections = [item for item in suggestions if item["type"] == "correction"]
    if corrections:
        corrected = corrections[0]["text"]

    return JobSuggestResponse(
        query=q,
        corrected_query=corrected,
        suggestions=[JobSuggestionItem(**item) for item in suggestions],
    )


@router.get("/search-logs", response_model=list[SearchQueryLogResponse])
async def get_search_logs(
    limit: int = Query(20, ge=1, le=100, description="返回数量"),
    db: Session = Depends(get_db)
):
    """获取最近搜索日志。"""
    logs = JobService.get_search_logs(db, limit=limit)
    return [SearchQueryLogResponse.model_validate(log) for log in logs]

@router.get("/scrape-logs", response_model=list[ScrapeLogResponse])
async def get_scrape_logs(
    source: Optional[str] = Query(None, description="筛选特定来源"),
    limit: int = Query(20, ge=1, le=100, description="返回数量"),
    db: Session = Depends(get_db)
):
    """
    获取爬虫运行日志
    
    用于监控爬虫运行状态
    """
    if source:
        logs = ScrapeLogService.get_logs_by_source(db, source, limit)
    else:
        logs = ScrapeLogService.get_recent_logs(db, limit)
    
    return [ScrapeLogResponse.model_validate(log) for log in logs]


@router.get("/{job_id}", response_model=JobResponse)
async def get_job_detail(
    job_id: int,
    db: Session = Depends(get_db)
):
    """
    获取职位详情
    
    返回职位的完整信息，包括 JD 描述
    """
    job = JobService.get_job_by_id(db, job_id)
    if not job or not job.is_active:
        raise HTTPException(status_code=404, detail="职位不存在")
    
    # Increment view count
    JobService.increment_view_count(db, job_id)
    
    return JobResponse.model_validate(job)


@router.post("/{job_id}/apply-click")
async def track_apply_click(
    job_id: int,
    request: Request,
    db: Session = Depends(get_db)
):
    """
    记录用户点击申请按钮
    
    用于统计职位申请点击率
    """
    job = JobService.get_job_by_id(db, job_id)
    if not job or not job.is_active:
        raise HTTPException(status_code=404, detail="职位不存在")
    if job.link_check_status == "invalid":
        JobLinkHealthService.mark_job_invalid(db, job, job.link_check_reason or "invalid_link")
        raise HTTPException(status_code=404, detail="职位已失效")
    
    JobService.increment_apply_count(db, job_id)
    user = _optional_memory_user(request, db)
    if user:
        try:
            client_event_id = request.headers.get("X-Client-Event-Id")
            MemoryService(db).record_event(
                user,
                {
                    "event_type": "job_apply_clicked",
                    "client_event_id": client_event_id,
                    "session_id": request.headers.get("X-Memory-Session-Id"),
                    "subject_type": "job",
                    "subject_id": str(job_id),
                    "source": "backend_apply_click",
                    "payload": _job_memory_snapshot(job),
                    "importance": 0.65,
                },
                promote=True,
            )
        except Exception as exc:
            logger.warning("Apply-click memory event failed | job_id={} error={}", job_id, exc)
    
    return {
        "success": True,
        "redirect_url": job.application_url or job.url
    }


# ==================== Scheduler Endpoints ====================

@router.get("/scheduler/status")
async def get_scheduler_status():
    """
    获取爬虫调度器状态
    
    返回调度器运行状态、下次运行时间、上次运行结果等
    """
    try:
        scheduler = get_scheduler()
        return scheduler.get_status()
    except Exception as e:
        logger.error(f"Failed to get scheduler status: {e}")
        return {
            "is_running": False,
            "error": str(e)
        }


@router.post("/scheduler/trigger")
async def trigger_scrape(
    background_tasks: BackgroundTasks,
    source: Optional[str] = Query(None, description="指定触发的数据源：companies, eleduck, guopin"),
):
    """
    手动触发爬虫任务
    
    在后台运行爬虫，立即返回响应
    """
    try:
        scheduler = get_scheduler()
        background_tasks.add_task(scheduler.run_now, source, True)
        
        return {
            "success": True,
            "message": "爬虫任务已触发，正在后台运行",
            "source": source or "all",
        }
    except Exception as e:
        logger.error(f"Failed to trigger scrape: {e}")
        raise HTTPException(status_code=500, detail=f"触发爬虫失败: {str(e)}")

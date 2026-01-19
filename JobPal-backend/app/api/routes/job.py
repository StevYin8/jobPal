"""
Job API routes - endpoints for job listings.
"""
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query, BackgroundTasks
from sqlalchemy.orm import Session
from loguru import logger

from app.database import get_db
from app.services.job_service import JobService, ScrapeLogService
from app.services.scheduler import get_scheduler
from app.schemas.job import (
    JobResponse, 
    JobListResponse, 
    JobListItem,
    JobSearchParams,
    JobStatsResponse,
    ScrapeLogResponse
)

router = APIRouter(prefix="/jobs", tags=["Jobs"])


@router.get("", response_model=JobListResponse)
async def list_jobs(
    keyword: Optional[str] = Query(None, description="搜索关键词"),
    city: Optional[str] = Query(None, description="城市筛选"),
    source: Optional[str] = Query(None, description="来源筛选 (v2ex, boss, lagou)"),
    salary_min: Optional[int] = Query(None, description="最低薪资筛选"),
    salary_max: Optional[int] = Query(None, description="最高薪资筛选"),
    is_remote: Optional[bool] = Query(None, description="是否远程"),
    days: int = Query(30, description="最近N天发布", ge=1, le=90),
    page: int = Query(1, ge=1, description="页码"),
    page_size: int = Query(20, ge=1, le=100, description="每页数量"),
    exclude_ids: Optional[str] = Query(None, description="排除的职位ID列表（逗号分隔）"),
    min_relevance: Optional[float] = Query(None, description="最低相关度阈值（0-100）"),
    db: Session = Depends(get_db)
):
    """
    获取职位列表（支持筛选和分页）
    
    - **keyword**: 关键词搜索（匹配职位名、公司名、描述）
    - **city**: 城市筛选
    - **source**: 数据来源筛选
    - **salary_min/max**: 薪资范围筛选
    - **is_remote**: 是否支持远程
    - **days**: 只显示最近N天发布的职位（默认30天）
    - **exclude_ids**: 排除已查看的职位ID（用于刷新获取新数据）
    - **min_relevance**: 最低相关度阈值（配合keyword使用）
    """
    # 解析排除的ID列表
    excluded_ids = []
    if exclude_ids:
        try:
            excluded_ids = [int(id.strip()) for id in exclude_ids.split(",") if id.strip()]
        except ValueError:
            pass
    
    params = JobSearchParams(
        keyword=keyword,
        city=city,
        source=source,
        salary_min=salary_min,
        salary_max=salary_max,
        is_remote=is_remote,
        days=days,
        page=page,
        page_size=page_size
    )
    
    result = JobService.search_jobs(db, params, exclude_ids=excluded_ids, min_relevance=min_relevance)
    
    return JobListResponse(
        total=result["total"],
        page=result["page"],
        page_size=result["page_size"],
        items=[JobListItem.model_validate(job) for job in result["items"]]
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
    """获取所有有职位的城市列表"""
    cities = JobService.get_unique_cities(db)
    return {"cities": cities}


@router.get("/sources")
async def get_sources(db: Session = Depends(get_db)):
    """获取所有数据来源列表"""
    sources = JobService.get_unique_sources(db)
    return {"sources": sources}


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
    if not job:
        raise HTTPException(status_code=404, detail="职位不存在")
    
    # Increment view count
    JobService.increment_view_count(db, job_id)
    
    return JobResponse.model_validate(job)


@router.post("/{job_id}/apply-click")
async def track_apply_click(
    job_id: int,
    db: Session = Depends(get_db)
):
    """
    记录用户点击申请按钮
    
    用于统计职位申请点击率
    """
    job = JobService.get_job_by_id(db, job_id)
    if not job:
        raise HTTPException(status_code=404, detail="职位不存在")
    
    JobService.increment_apply_count(db, job_id)
    
    return {
        "success": True,
        "redirect_url": job.url  # 返回原始链接供前端跳转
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
async def trigger_scrape(background_tasks: BackgroundTasks):
    """
    手动触发爬虫任务
    
    在后台运行爬虫，立即返回响应
    """
    try:
        scheduler = get_scheduler()
        
        if not scheduler._is_running:
            raise HTTPException(
                status_code=503, 
                detail="调度器未运行，请检查配置"
            )
        
        # Run scrape in background
        background_tasks.add_task(scheduler.run_now)
        
        return {
            "success": True,
            "message": "爬虫任务已触发，正在后台运行"
        }
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to trigger scrape: {e}")
        raise HTTPException(status_code=500, detail=f"触发爬虫失败: {str(e)}")

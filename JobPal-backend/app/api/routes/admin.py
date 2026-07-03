"""
Admin API routes - endpoints for administrative tasks.
"""
from typing import Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from loguru import logger
from pydantic import BaseModel, Field

from app.database import get_db
from app.services.agent.knowledge_base_service import KnowledgeBaseService
from app.services.scraper.factory import ScraperFactory
from app.services.job_link_health_service import JobLinkHealthService

router = APIRouter(prefix="/admin", tags=["Admin"])


class TriggerScrapeRequest(BaseModel):
    """触发爬虫请求"""
    source: str = Field("v2ex", description="数据源 (v2ex, boss, lagou)")
    max_pages: int = Field(2, ge=1, le=50, description="最大爬取页数")
    fetch_details: bool = Field(True, description="是否获取详情")
    save_to_db: bool = Field(True, description="是否保存到数据库")


class TriggerScrapeResponse(BaseModel):
    """触发爬虫响应"""
    success: bool
    source: str
    total_jobs: int
    new_jobs: int
    updated_jobs: int
    duration_seconds: float
    message: Optional[str] = None


class LinkHealthTriggerRequest(BaseModel):
    """触发职位链接健康检查。"""
    limit: int = Field(100, ge=1, le=1000, description="最多检查职位数")
    concurrency: int = Field(8, ge=1, le=30, description="并发数")
    stale_hours: int = Field(24, ge=1, le=720, description="只检查超过 N 小时未检查的职位")
    include_recent: bool = Field(False, description="是否忽略 stale_hours，强制检查最近已查职位")
    source: Optional[str] = Field(None, description="按来源筛选")
    company: Optional[str] = Field(None, description="按公司名称精确筛选")
    only_active: bool = Field(True, description="是否只检查仍在搜索池中的职位")


@router.post("/rag/knowledge/seed")
async def seed_rag_knowledge(db: Session = Depends(get_db)):
    """初始化或更新 Jojo RAG 默认知识库。"""
    result = KnowledgeBaseService(db).seed_default_knowledge()
    if not result.get("ok"):
        raise HTTPException(status_code=500, detail=result.get("message") or result.get("error") or "知识库初始化失败")
    return result


@router.get("/rag/knowledge/summary")
async def get_rag_knowledge_summary(db: Session = Depends(get_db)):
    """查看当前 RAG 知识库来源、文档、切片和类型分布。"""
    return KnowledgeBaseService(db).summary()


@router.get("/rag/knowledge/chunks")
async def list_rag_knowledge_chunks(
    knowledge_type: Optional[str] = Query(None, description="知识类型，如 resume_template / interview_experience"),
    q: Optional[str] = Query(None, description="按标题或内容搜索"),
    limit: int = Query(50, ge=1, le=200),
    db: Session = Depends(get_db),
):
    """查看可被 Jojo RAG 读取的知识切片。"""
    return KnowledgeBaseService(db).list_chunks(knowledge_type=knowledge_type, query_text=q, limit=limit)


async def _run_link_health_background(payload: LinkHealthTriggerRequest) -> None:
    from app.database import SessionLocal

    db = SessionLocal()
    try:
        await JobLinkHealthService.check_jobs(
            db,
            limit=payload.limit,
            concurrency=payload.concurrency,
            stale_hours=payload.stale_hours,
            include_recent=payload.include_recent,
            source=payload.source,
            company=payload.company,
            only_active=payload.only_active,
        )
    except Exception as exc:
        logger.exception("Background job link health check failed: {}", exc)
    finally:
        db.close()


@router.post("/scraper/trigger", response_model=TriggerScrapeResponse)
async def trigger_scraper_sync(
    request: TriggerScrapeRequest,
    db: Session = Depends(get_db)
):
    """
    同步触发爬虫任务（等待完成后返回结果）
    
    适合测试和小规模爬取，会等待爬虫完成后返回详细结果
    
    - **source**: 数据源 (目前支持 v2ex)
    - **max_pages**: 最大爬取页数
    - **fetch_details**: 是否获取职位详情
    - **save_to_db**: 是否保存到数据库
    """
    import time
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    logger.info(f"Admin triggered scraper: source={request.source}, max_pages={request.max_pages}")
    
    start_time = time.time()
    
    try:
        # 目前只支持 v2ex
        if request.source.lower() != "v2ex":
            raise HTTPException(
                status_code=400,
                detail=f"不支持的数据源: {request.source}，目前只支持 v2ex"
            )
        
        scraper = V2EXScraper()
        
        # 统计变量
        job_count = [0]
        
        def on_job_fetched(job, count):
            job_count[0] = count
            logger.info(f"Fetched job {count}: {job.title}")
        
        # 执行爬取
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=request.max_pages,
            days_limit=30,
            save_to_db=request.save_to_db,
            on_job_fetched=on_job_fetched if request.fetch_details else None
        )
        
        await scraper.close()
        
        duration = time.time() - start_time
        
        # 计算新增和更新数量（简化版，实际应该从数据库查询）
        total_jobs = len(jobs)
        new_jobs = total_jobs  # 简化：假设都是新的
        updated_jobs = 0
        
        logger.info(
            f"Scraper completed: source={request.source}, "
            f"total={total_jobs}, duration={duration:.1f}s"
        )
        
        return TriggerScrapeResponse(
            success=True,
            source=request.source,
            total_jobs=total_jobs,
            new_jobs=new_jobs,
            updated_jobs=updated_jobs,
            duration_seconds=round(duration, 2),
            message=f"成功爬取 {total_jobs} 个职位"
        )
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Scraper failed: {e}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"爬虫执行失败: {str(e)}"
        )


@router.get("/jobs/link-health/stats")
async def get_job_link_health_stats(db: Session = Depends(get_db)):
    """查看职位链接健康检查统计。"""
    return JobLinkHealthService.get_stats(db)


@router.post("/jobs/link-health/check")
async def trigger_job_link_health_check(
    request: LinkHealthTriggerRequest,
    background_tasks: BackgroundTasks,
    run_in_background: bool = Query(True, description="是否后台执行"),
    db: Session = Depends(get_db),
):
    """手动触发数据库职位链接检查；失效职位会自动置为 inactive。"""
    if run_in_background:
        background_tasks.add_task(_run_link_health_background, request)
        return {
            "success": True,
            "message": "职位链接检查已触发，正在后台运行",
            "limit": request.limit,
            "source": request.source,
            "company": request.company,
        }
    summary = await JobLinkHealthService.check_jobs(
        db,
        limit=request.limit,
        concurrency=request.concurrency,
        stale_hours=request.stale_hours,
        include_recent=request.include_recent,
        source=request.source,
        company=request.company,
        only_active=request.only_active,
    )
    return {"success": True, **summary}


@router.post("/jobs/{job_id}/link-health/check")
async def check_single_job_link(job_id: int, db: Session = Depends(get_db)):
    """重查单个职位链接，适合管理端详情页按钮使用。"""
    try:
        result = await JobLinkHealthService.check_job_by_id(db, job_id)
        return {"success": True, **result.__dict__}
    except ValueError:
        raise HTTPException(status_code=404, detail="职位不存在")


@router.get("/scraper/test")
async def test_scraper():
    """
    测试爬虫连接（不保存数据）
    
    快速测试爬虫是否能正常工作
    """
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    try:
        scraper = V2EXScraper()
        
        # 只获取第一页列表
        jobs = await scraper.fetch_job_list(page=1)
        
        await scraper.close()
        
        return {
            "success": True,
            "message": f"爬虫测试成功，找到 {len(jobs)} 个职位",
            "sample_jobs": [
                {
                    "title": job.title,
                    "company": job.company,
                    "city": job.city,
                    "url": job.url
                }
                for job in jobs[:3]  # 返回前3个作为示例
            ]
        }
        
    except Exception as e:
        logger.error(f"Scraper test failed: {e}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"爬虫测试失败: {str(e)}"
        )

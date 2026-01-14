"""
Admin API routes - endpoints for administrative tasks.
"""
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from loguru import logger
from pydantic import BaseModel, Field

from app.database import get_db
from app.services.scraper.factory import ScraperFactory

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

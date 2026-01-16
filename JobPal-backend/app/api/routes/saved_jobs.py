"""
Saved Jobs API routes for managing user's favorited job listings.
"""
from datetime import datetime
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Header
from sqlalchemy.orm import Session
from sqlalchemy import desc
from loguru import logger
from pydantic import BaseModel

from app.api.dependencies import get_db
from app.models.saved_job import SavedJob
from app.models.job import Job
from app.models.user import User
from app.api.routes.auth import verify_token

router = APIRouter(prefix="/saved-jobs", tags=["Saved Jobs"])


# MARK: - Schemas

class SaveJobRequest(BaseModel):
    job_id: int


class SaveJobResponse(BaseModel):
    success: bool
    message: str
    is_saved: bool


class SavedJobItem(BaseModel):
    id: int
    job_id: int
    title: str
    company: str
    city: Optional[List[str]]
    salary_min: Optional[int]
    salary_max: Optional[int]
    salary_raw: Optional[str]
    is_remote: bool
    source: str
    url: str
    pub_date: Optional[datetime]
    saved_at: datetime

    class Config:
        from_attributes = True


class SavedJobsListResponse(BaseModel):
    total: int
    items: List[SavedJobItem]


class SavedJobIdsResponse(BaseModel):
    job_ids: List[int]


# MARK: - Helper Functions

def get_current_user(
    authorization: str = Header(None),
    db: Session = Depends(get_db)
) -> User:
    """Get current user from JWT token."""
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="未登录")
    
    token = authorization.replace("Bearer ", "")
    payload = verify_token(token)
    
    user = db.query(User).filter(User.id == payload["user_id"]).first()
    if not user:
        raise HTTPException(status_code=401, detail="用户不存在")
    
    return user


# MARK: - API Routes

@router.post("/save", response_model=SaveJobResponse)
async def save_job(
    request: SaveJobRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Save/favorite a job listing.
    If already saved, returns success with is_saved=True.
    """
    logger.info(f"[SAVED_JOBS] 收藏职位 | user_id={user.id} | job_id={request.job_id}")
    
    # Check if job exists
    job = db.query(Job).filter(Job.id == request.job_id).first()
    if not job:
        raise HTTPException(status_code=404, detail="职位不存在")
    
    # Check if already saved
    existing = db.query(SavedJob).filter(
        SavedJob.user_id == user.id,
        SavedJob.job_id == request.job_id
    ).first()
    
    if existing:
        logger.info(f"[SAVED_JOBS] 职位已收藏 | user_id={user.id} | job_id={request.job_id}")
        return SaveJobResponse(
            success=True,
            message="职位已收藏",
            is_saved=True
        )
    
    # Create new saved job
    saved_job = SavedJob(
        user_id=user.id,
        job_id=request.job_id
    )
    db.add(saved_job)
    db.commit()
    
    logger.info(f"[SAVED_JOBS] 收藏成功 | user_id={user.id} | job_id={request.job_id}")
    
    return SaveJobResponse(
        success=True,
        message="收藏成功",
        is_saved=True
    )


@router.post("/unsave", response_model=SaveJobResponse)
async def unsave_job(
    request: SaveJobRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Remove a job from saved/favorites.
    """
    logger.info(f"[SAVED_JOBS] 取消收藏 | user_id={user.id} | job_id={request.job_id}")
    
    # Find and delete
    saved_job = db.query(SavedJob).filter(
        SavedJob.user_id == user.id,
        SavedJob.job_id == request.job_id
    ).first()
    
    if saved_job:
        db.delete(saved_job)
        db.commit()
        logger.info(f"[SAVED_JOBS] 取消收藏成功 | user_id={user.id} | job_id={request.job_id}")
    
    return SaveJobResponse(
        success=True,
        message="已取消收藏",
        is_saved=False
    )


@router.get("/list", response_model=SavedJobsListResponse)
async def get_saved_jobs(
    page: int = 1,
    page_size: int = 20,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get user's saved jobs list with job details.
    """
    logger.info(f"[SAVED_JOBS] 获取收藏列表 | user_id={user.id} | page={page}")
    
    # Get total count
    total = db.query(SavedJob).filter(SavedJob.user_id == user.id).count()
    
    # Get saved jobs with job details
    offset = (page - 1) * page_size
    saved_jobs = db.query(SavedJob, Job).join(
        Job, SavedJob.job_id == Job.id
    ).filter(
        SavedJob.user_id == user.id
    ).order_by(
        desc(SavedJob.created_at)
    ).offset(offset).limit(page_size).all()
    
    items = []
    for saved_job, job in saved_jobs:
        items.append(SavedJobItem(
            id=saved_job.id,
            job_id=job.id,
            title=job.title,
            company=job.company,
            city=job.city,
            salary_min=job.salary_min,
            salary_max=job.salary_max,
            salary_raw=job.salary_raw,
            is_remote=job.is_remote,
            source=job.source,
            url=job.url,
            pub_date=job.pub_date,
            saved_at=saved_job.created_at
        ))
    
    logger.info(f"[SAVED_JOBS] 返回收藏列表 | user_id={user.id} | total={total} | items={len(items)}")
    
    return SavedJobsListResponse(
        total=total,
        items=items
    )


@router.get("/ids", response_model=SavedJobIdsResponse)
async def get_saved_job_ids(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get list of saved job IDs for the current user.
    Used for checking if jobs are saved in list views.
    """
    saved_jobs = db.query(SavedJob.job_id).filter(
        SavedJob.user_id == user.id
    ).all()
    
    job_ids = [sj.job_id for sj in saved_jobs]
    
    return SavedJobIdsResponse(job_ids=job_ids)


@router.get("/check/{job_id}")
async def check_job_saved(
    job_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Check if a specific job is saved by the current user.
    """
    saved_job = db.query(SavedJob).filter(
        SavedJob.user_id == user.id,
        SavedJob.job_id == job_id
    ).first()
    
    return {
        "job_id": job_id,
        "is_saved": saved_job is not None
    }


@router.get("/count")
async def get_saved_count(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Get total count of saved jobs for the current user.
    """
    count = db.query(SavedJob).filter(SavedJob.user_id == user.id).count()
    
    return {"count": count}

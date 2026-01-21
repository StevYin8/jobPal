"""
Job Service - CRUD operations and business logic for job listings.
"""
import hashlib
from datetime import datetime, timedelta
from typing import Optional, List, Dict, Any
from sqlalchemy.orm import Session
from sqlalchemy import func, desc, or_, and_
from loguru import logger

from app.models.job import Job, JobScrapeLog
from app.schemas.job import JobCreate, JobUpdate, JobSearchParams


class JobService:
    """Service for managing job listings."""
    
    @staticmethod
    def generate_url_hash(url: str) -> str:
        """Generate MD5 hash of URL for deduplication."""
        return hashlib.md5(url.encode('utf-8')).hexdigest()
    
    @staticmethod
    def create_job(db: Session, job_data: JobCreate) -> Job:
        """
        Create a new job listing.
        If job with same URL exists, update it instead.
        
        Returns:
            Job: Created or updated job object
        """
        url_hash = JobService.generate_url_hash(job_data.url)
        
        # Check if job already exists
        existing_job = db.query(Job).filter(Job.url_hash == url_hash).first()
        
        if existing_job:
            # Update existing job
            logger.debug(f"Updating existing job: {job_data.title} @ {job_data.company}")
            for key, value in job_data.model_dump(exclude_unset=True).items():
                if key != 'url':  # Don't update URL
                    setattr(existing_job, key, value)
            existing_job.last_scraped_at = datetime.utcnow()
            db.commit()
            db.refresh(existing_job)
            return existing_job
        
        # Create new job
        logger.info(f"Creating new job: {job_data.title} @ {job_data.company}")
        job = Job(
            **job_data.model_dump(),
            url_hash=url_hash,
            last_scraped_at=datetime.utcnow()
        )
        db.add(job)
        db.commit()
        db.refresh(job)
        return job
    
    @staticmethod
    def bulk_create_jobs(db: Session, jobs_data: List[JobCreate]) -> Dict[str, int]:
        """
        Bulk create/update job listings.
        
        Returns:
            dict: Statistics {new_added, updated, failed}
        """
        stats = {"new_added": 0, "updated": 0, "failed": 0}
        
        for job_data in jobs_data:
            try:
                url_hash = JobService.generate_url_hash(job_data.url)
                existing_job = db.query(Job).filter(Job.url_hash == url_hash).first()
                
                if existing_job:
                    # Update
                    for key, value in job_data.model_dump(exclude_unset=True).items():
                        if key != 'url':
                            setattr(existing_job, key, value)
                    existing_job.last_scraped_at = datetime.utcnow()
                    stats["updated"] += 1
                else:
                    # Create
                    job = Job(
                        **job_data.model_dump(),
                        url_hash=url_hash,
                        last_scraped_at=datetime.utcnow()
                    )
                    db.add(job)
                    stats["new_added"] += 1
            except Exception as e:
                logger.error(f"Failed to create/update job: {e}")
                stats["failed"] += 1
        
        db.commit()
        logger.info(f"Bulk job operation: {stats}")
        return stats
    
    @staticmethod
    def get_job_by_id(db: Session, job_id: int) -> Optional[Job]:
        """Get a single job by ID."""
        return db.query(Job).filter(Job.id == job_id).first()
    
    @staticmethod
    def get_job_by_url(db: Session, url: str) -> Optional[Job]:
        """Get a job by its original URL."""
        url_hash = JobService.generate_url_hash(url)
        return db.query(Job).filter(Job.url_hash == url_hash).first()
    
    @staticmethod
    def search_jobs(
        db: Session, 
        params: JobSearchParams, 
        exclude_ids: Optional[List[int]] = None,
        min_relevance: Optional[float] = None
    ) -> Dict[str, Any]:
        """
        Search jobs with filters and pagination.
        
        Args:
            db: Database session
            params: Search parameters
            exclude_ids: List of job IDs to exclude (for refresh)
            min_relevance: Minimum relevance score (0-100) when using keyword search
        
        Returns:
            dict: {total, page, page_size, items}
        """
        query = db.query(Job).filter(Job.is_active == True)
        
        # Exclude specific job IDs (用于刷新时排除已查看的职位)
        if exclude_ids:
            query = query.filter(~Job.id.in_(exclude_ids))
        
        # Keyword search (title, company, description)
        if params.keyword:
            keyword_pattern = f"%{params.keyword}%"
            query = query.filter(
                or_(
                    Job.title.ilike(keyword_pattern),
                    Job.company.ilike(keyword_pattern),
                    Job.description.ilike(keyword_pattern)
                )
            )
        
        # City filter - 支持数组字段筛选
        # 重要：远程职位（is_remote=True）不受城市限制，应该在城市筛选时也显示
        if params.city:
            # city 字段是 JSON 数组，检查是否包含指定城市
            # 使用 cast 和 like 来兼容不同数据库
            from sqlalchemy import cast, String
            query = query.filter(
                or_(
                    cast(Job.city, String).like(f'%"{params.city}"%'),
                    Job.is_remote == True  # 远程职位不受城市限制
                )
            )
        
        # Source filter
        if params.source:
            query = query.filter(Job.source == params.source)
        
        # Salary filter
        if params.salary_min is not None:
            query = query.filter(Job.salary_max >= params.salary_min)
        if params.salary_max is not None:
            query = query.filter(Job.salary_min <= params.salary_max)
        
        # Remote filter
        if params.is_remote is not None:
            query = query.filter(Job.is_remote == params.is_remote)
        
        # Date filter (recent N days)
        # 注意：如果 pub_date 为 NULL，使用 created_at 作为 fallback
        # 这样既能过滤旧数据，又不会排除 pub_date 为空的新爬取数据
        if params.days:
            cutoff_date = datetime.utcnow() - timedelta(days=params.days)
            query = query.filter(
                or_(
                    Job.pub_date >= cutoff_date,
                    and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
                )
            )
        
        # Get total count (before pagination)
        total = query.count()
        
        # Apply pagination and ordering
        offset = (params.page - 1) * params.page_size
        items = query.order_by(desc(Job.pub_date)).offset(offset).limit(params.page_size).all()
        
        return {
            "total": total,
            "page": params.page,
            "page_size": params.page_size,
            "items": items
        }
    
    @staticmethod
    def get_jobs_by_source(db: Session, source: str, limit: int = 100) -> List[Job]:
        """Get jobs from a specific source."""
        return db.query(Job).filter(
            Job.source == source,
            Job.is_active == True
        ).order_by(desc(Job.pub_date)).limit(limit).all()
    
    @staticmethod
    def update_job(db: Session, job_id: int, job_data: JobUpdate) -> Optional[Job]:
        """Update a job listing."""
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            return None
        
        for key, value in job_data.model_dump(exclude_unset=True).items():
            setattr(job, key, value)
        
        db.commit()
        db.refresh(job)
        return job
    
    @staticmethod
    def deactivate_job(db: Session, job_id: int) -> bool:
        """Mark a job as inactive (soft delete)."""
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            return False
        job.is_active = False
        db.commit()
        return True
    
    @staticmethod
    def increment_view_count(db: Session, job_id: int) -> None:
        """Increment the view count for a job."""
        db.query(Job).filter(Job.id == job_id).update(
            {Job.view_count: Job.view_count + 1}
        )
        db.commit()
    
    @staticmethod
    def increment_apply_count(db: Session, job_id: int) -> None:
        """Increment the apply count for a job."""
        db.query(Job).filter(Job.id == job_id).update(
            {Job.apply_count: Job.apply_count + 1}
        )
        db.commit()
    
    @staticmethod
    def get_job_stats(db: Session) -> Dict[str, Any]:
        """Get overall job statistics."""
        total_jobs = db.query(func.count(Job.id)).scalar()
        active_jobs = db.query(func.count(Job.id)).filter(Job.is_active == True).scalar()
        remote_jobs = db.query(func.count(Job.id)).filter(
            Job.is_remote == True, Job.is_active == True
        ).scalar()
        
        # Jobs by source
        jobs_by_source = dict(
            db.query(Job.source, func.count(Job.id))
            .filter(Job.is_active == True)
            .group_by(Job.source)
            .all()
        )
        
        # Jobs by city (top 10) - city 是 JSON 数组，需要展开统计
        jobs_with_cities = db.query(Job.city).filter(
            Job.is_active == True, 
            Job.city.isnot(None)
        ).all()
        
        city_counts = {}
        for (city_list,) in jobs_with_cities:
            if city_list and isinstance(city_list, list):
                for city in city_list:
                    if city:
                        city_counts[city] = city_counts.get(city, 0) + 1
        
        # 排序取前10
        jobs_by_city = dict(sorted(city_counts.items(), key=lambda x: x[1], reverse=True)[:10])
        
        # Average salaries
        avg_salary = db.query(
            func.avg(Job.salary_min),
            func.avg(Job.salary_max)
        ).filter(
            Job.is_active == True,
            Job.salary_min.isnot(None),
            Job.salary_max.isnot(None)
        ).first()
        
        # Last updated
        last_job = db.query(Job).order_by(desc(Job.created_at)).first()
        
        return {
            "total_jobs": total_jobs or 0,
            "active_jobs": active_jobs or 0,
            "jobs_by_source": jobs_by_source,
            "jobs_by_city": jobs_by_city,
            "avg_salary_min": round(avg_salary[0], 2) if avg_salary[0] else None,
            "avg_salary_max": round(avg_salary[1], 2) if avg_salary[1] else None,
            "remote_jobs": remote_jobs or 0,
            "last_updated": last_job.created_at if last_job else None
        }
    
    @staticmethod
    def get_unique_cities(db: Session) -> List[str]:
        """Get list of unique cities in the database."""
        # city 是 JSON 数组，需要展开后去重
        jobs = db.query(Job.city).filter(
            Job.is_active == True,
            Job.city.isnot(None)
        ).all()
        
        cities_set = set()
        for (city_list,) in jobs:
            if city_list and isinstance(city_list, list):
                for city in city_list:
                    if city:
                        cities_set.add(city)
        
        return sorted(list(cities_set))
    
    @staticmethod
    def get_unique_sources(db: Session) -> List[str]:
        """Get list of unique sources in the database."""
        sources = db.query(Job.source).distinct().all()
        return [source[0] for source in sources]
    
    @staticmethod
    def get_last_scrape_time(db: Session, source: str) -> Optional[datetime]:
        """
        Get the last scrape time for a specific source.
        
        Returns:
            datetime: Last scrape time, or None if never scraped
        """
        # Get the most recent job's last_scraped_at for this source
        last_job = db.query(Job).filter(
            Job.source == source,
            Job.last_scraped_at.isnot(None)
        ).order_by(desc(Job.last_scraped_at)).first()
        
        if last_job and last_job.last_scraped_at:
            return last_job.last_scraped_at
        
        # Fallback: check scrape logs
        last_log = db.query(JobScrapeLog).filter(
            JobScrapeLog.source == source,
            JobScrapeLog.status == "completed"
        ).order_by(desc(JobScrapeLog.finished_at)).first()
        
        if last_log and last_log.finished_at:
            return last_log.finished_at
        
        return None


class ScrapeLogService:
    """Service for managing scrape logs."""
    
    @staticmethod
    def create_log(
        db: Session, 
        source: str, 
        keyword: Optional[str] = None,
        city: Optional[str] = None
    ) -> JobScrapeLog:
        """Create a new scrape log entry."""
        log = JobScrapeLog(
            source=source,
            keyword=keyword,
            city=city,
            status="running"
        )
        db.add(log)
        db.commit()
        db.refresh(log)
        return log
    
    @staticmethod
    def update_log(
        db: Session,
        log_id: int,
        total_found: int = 0,
        new_added: int = 0,
        updated: int = 0,
        failed: int = 0,
        status: str = "completed",
        error_message: Optional[str] = None
    ) -> Optional[JobScrapeLog]:
        """Update a scrape log with results."""
        log = db.query(JobScrapeLog).filter(JobScrapeLog.id == log_id).first()
        if not log:
            return None
        
        log.total_found = total_found
        log.new_added = new_added
        log.updated = updated
        log.failed = failed
        log.status = status
        log.error_message = error_message
        log.finished_at = datetime.now()  # Use local time to match started_at (server_default=func.now())
        
        if log.started_at:
            duration = (log.finished_at - log.started_at).total_seconds()
            log.duration_seconds = int(duration)
        
        db.commit()
        db.refresh(log)
        return log
    
    @staticmethod
    def get_recent_logs(db: Session, limit: int = 20) -> List[JobScrapeLog]:
        """Get recent scrape logs."""
        return db.query(JobScrapeLog).order_by(
            desc(JobScrapeLog.started_at)
        ).limit(limit).all()
    
    @staticmethod
    def get_logs_by_source(db: Session, source: str, limit: int = 10) -> List[JobScrapeLog]:
        """Get scrape logs for a specific source."""
        return db.query(JobScrapeLog).filter(
            JobScrapeLog.source == source
        ).order_by(desc(JobScrapeLog.started_at)).limit(limit).all()


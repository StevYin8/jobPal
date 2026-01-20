"""
Scheduled Tasks - APScheduler integration for automated job scraping.

This module manages:
- Daily scheduled job scraping at 1:00 AM
- Manual trigger capabilities via API
- Graceful shutdown handling
"""
import asyncio
from datetime import datetime
from typing import Optional, Dict, Any

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from apscheduler.events import EVENT_JOB_EXECUTED, EVENT_JOB_ERROR, JobExecutionEvent
from loguru import logger


class JobScrapeScheduler:
    """
    Scheduler for automated job scraping.
    
    Default schedule: Every day at 1:00 AM (China Standard Time)
    
    Usage:
        scheduler = JobScrapeScheduler()
        scheduler.start()
        # ... application runs ...
        scheduler.shutdown()
    """
    
    _instance: Optional['JobScrapeScheduler'] = None
    
    def __new__(cls, *args, **kwargs):
        """Singleton pattern to ensure only one scheduler instance."""
        if cls._instance is None:
            cls._instance = super().__new__(cls)
            cls._instance._initialized = False
        return cls._instance
    
    def __init__(
        self,
        hour: int = 1,
        minute: int = 0,
        max_pages: int = 20,
        fetch_details: bool = True,
        max_days: int = 30,
        proxy_url: Optional[str] = None,
    ):
        """
        Initialize the scheduler.
        
        Args:
            hour: Hour to run (0-23), default 1 (1:00 AM)
            minute: Minute to run (0-59), default 0
            max_pages: Maximum pages to scrape per source
            fetch_details: Whether to fetch detailed job info
            max_days: Only keep jobs from last N days
            proxy_url: Optional proxy URL for scrapers
        """
        if self._initialized:
            return
            
        self.hour = hour
        self.minute = minute
        self.max_pages = max_pages
        self.fetch_details = fetch_details
        self.max_days = max_days
        self.proxy_url = proxy_url
        
        self.scheduler = AsyncIOScheduler(
            timezone="Asia/Shanghai",
            job_defaults={
                'coalesce': True,  # Merge missed runs
                'max_instances': 1,  # Only one instance at a time
                'misfire_grace_time': 3600,  # 1 hour grace period
            }
        )
        
        self._is_running = False
        self._last_run_result: Optional[Dict[str, Any]] = None
        self._initialized = True
        
    def _on_job_executed(self, event: JobExecutionEvent):
        """Handle successful job execution."""
        if event.job_id == "daily_scrape":
            logger.info(f"Daily scrape job completed successfully at {datetime.now()}")
            if event.retval:
                self._last_run_result = {
                    "status": "success",
                    "timestamp": datetime.now().isoformat(),
                    "results": event.retval
                }
    
    def _on_job_error(self, event: JobExecutionEvent):
        """Handle job execution errors."""
        if event.job_id == "daily_scrape":
            logger.error(f"Daily scrape job failed: {event.exception}")
            self._last_run_result = {
                "status": "error",
                "timestamp": datetime.now().isoformat(),
                "error": str(event.exception)
            }
    
    def start(self):
        """Start the scheduler."""
        if self._is_running:
            logger.warning("Scheduler is already running")
            return
        
        # Add daily scrape job
        self.scheduler.add_job(
            self._run_daily_scrape,
            trigger=CronTrigger(hour=self.hour, minute=self.minute),
            id="daily_scrape",
            name="Daily Job Scrape",
            replace_existing=True
        )
        
        # Add event listeners
        self.scheduler.add_listener(self._on_job_executed, EVENT_JOB_EXECUTED)
        self.scheduler.add_listener(self._on_job_error, EVENT_JOB_ERROR)
        
        self.scheduler.start()
        self._is_running = True
        
        next_run = self.scheduler.get_job("daily_scrape").next_run_time
        logger.info(f"Job scrape scheduler started. Next run: {next_run}")
    
    def shutdown(self, wait: bool = True):
        """
        Shutdown the scheduler.
        
        Args:
            wait: Whether to wait for running jobs to complete
        """
        if not self._is_running:
            return
            
        logger.info("Shutting down job scrape scheduler...")
        self.scheduler.shutdown(wait=wait)
        self._is_running = False
        logger.info("Job scrape scheduler stopped")
    
    async def _run_daily_scrape(self) -> Dict[str, Any]:
        """
        Run the daily scrape job.
        
        This is called by APScheduler at the scheduled time.
        Scrapes both V2EX and Eleduck:
        - V2EX: Uses fetch_all_jobs_with_details() for complete scraping
        - Eleduck: Uses Feed API for incremental updates
        """
        logger.info("=" * 60)
        logger.info("Starting scheduled daily job scrape...")
        logger.info(f"Time: {datetime.now()}")
        logger.info("=" * 60)
        
        results = {}
        
        try:
            # ==================== V2EX ====================
            from app.services.scraper.sources.v2ex import V2EXScraper
            
            scraper_v2ex = V2EXScraper(proxy_url=self.proxy_url)
            
            logger.info(f"Running V2EX scraper: max_pages={self.max_pages}, days_limit={self.max_days}")
            
            jobs_v2ex = await scraper_v2ex.fetch_all_jobs_with_details(
                max_pages=self.max_pages,
                days_limit=self.max_days,
                save_to_db=True,
                batch_size=5
            )
            
            await scraper_v2ex.close()
            
            results["v2ex"] = {
                "total_found": len(jobs_v2ex),
                "saved": len(jobs_v2ex),
            }
            
            logger.info(f"V2EX: Found and saved {len(jobs_v2ex)} jobs")
            
            # ==================== Eleduck ====================
            from app.services.scraper.sources.eleduck import EleduckScraper
            from app.database import SessionLocal
            from app.models.job import Job
            from app.services.job_service import JobService
            import hashlib
            
            scraper_eleduck = EleduckScraper(proxy_url=self.proxy_url)
            
            logger.info("Running Eleduck scraper (Feed API for incremental updates)")
            
            jobs_eleduck = await scraper_eleduck.fetch_job_list()
            await scraper_eleduck.close()
            
            # Save to database with deduplication (使用与 V2EX 相同的 Job 模型)
            db = SessionLocal()
            new_count = 0
            duplicate_count = 0
            
            try:
                for job in jobs_eleduck:
                    # 使用 URL hash 进行去重 (与 JobService 一致)
                    url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                    existing = db.query(Job).filter(Job.url_hash == url_hash).first()
                    
                    if not existing:
                        # 处理城市字段 (转换为列表格式)
                        city_list = None
                        if job.cities:
                            city_list = job.cities[:5]
                        elif job.city:
                            city_list = [job.city]
                        
                        db_job = Job(
                            title=job.title,
                            company=job.company,
                            url=job.url,
                            url_hash=url_hash,
                            source=job.source,
                            source_id=job.source_id,
                            city=city_list,
                            salary_min=job.salary_min,
                            salary_max=job.salary_max,
                            salary_raw=job.salary_raw,
                            description=job.description,
                            is_remote=job.is_remote,
                            tags=job.tags if job.tags else None,
                            skills=job.skills if job.skills else None,
                            pub_date=job.pub_date or datetime.now(),
                            last_scraped_at=datetime.now(),
                        )
                        db.add(db_job)
                        new_count += 1
                    else:
                        # 更新已存在的记录
                        existing.last_scraped_at = datetime.now()
                        duplicate_count += 1
                
                db.commit()
                
                results["eleduck"] = {
                    "total_found": len(jobs_eleduck),
                    "saved": new_count,
                    "duplicates": duplicate_count,
                }
                
                logger.info(f"Eleduck: Found {len(jobs_eleduck)} jobs, saved {new_count} new, skipped {duplicate_count} duplicates")
            
            finally:
                db.close()
            
            # Log summary
            logger.info("=" * 60)
            logger.info("Daily scrape completed!")
            logger.info(f"V2EX: {results['v2ex']['saved']} jobs")
            logger.info(f"Eleduck: {results['eleduck']['saved']} new jobs")
            logger.info(f"Total: {results['v2ex']['saved'] + results['eleduck']['saved']} jobs")
            logger.info("=" * 60)
            
            return results
            
        except Exception as e:
            logger.error(f"Daily scrape failed with error: {e}", exc_info=True)
            raise
    
    async def run_now(self) -> Dict[str, Any]:
        """
        Manually trigger a scrape run immediately.
        
        Returns:
            dict: Scrape results
        """
        logger.info("Manual scrape triggered")
        return await self._run_daily_scrape()
    
    def get_status(self) -> Dict[str, Any]:
        """
        Get scheduler status information.
        
        Returns:
            dict: Scheduler status including next run time and last result
        """
        status = {
            "is_running": self._is_running,
            "schedule": f"Daily at {self.hour:02d}:{self.minute:02d} (Asia/Shanghai)",
            "config": {
                "max_pages": self.max_pages,
                "fetch_details": self.fetch_details,
                "max_days": self.max_days,
            }
        }
        
        if self._is_running:
            job = self.scheduler.get_job("daily_scrape")
            if job:
                status["next_run"] = job.next_run_time.isoformat() if job.next_run_time else None
        
        if self._last_run_result:
            status["last_run"] = self._last_run_result
        
        return status


# Global scheduler instance
_scheduler: Optional[JobScrapeScheduler] = None


def get_scheduler() -> JobScrapeScheduler:
    """Get the global scheduler instance."""
    global _scheduler
    if _scheduler is None:
        _scheduler = JobScrapeScheduler()
    return _scheduler


def start_scheduler(
    enabled: bool = True,
    hour: int = 1,
    minute: int = 0,
    **kwargs
):
    """
    Start the global scheduler.
    
    Args:
        enabled: Whether to enable the scheduler
        hour: Hour to run (0-23)
        minute: Minute to run (0-59)
        **kwargs: Additional arguments passed to JobScrapeScheduler
    """
    if not enabled:
        logger.info("Job scrape scheduler is disabled via configuration")
        return None
    
    global _scheduler
    _scheduler = JobScrapeScheduler(hour=hour, minute=minute, **kwargs)
    _scheduler.start()
    return _scheduler


def shutdown_scheduler(wait: bool = True):
    """Shutdown the global scheduler."""
    global _scheduler
    if _scheduler:
        _scheduler.shutdown(wait=wait)
        _scheduler = None


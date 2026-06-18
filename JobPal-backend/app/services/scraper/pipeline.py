"""
Scraper Pipeline - Orchestrates scraping, cleaning, and database insertion.

This module coordinates:
1. Running scrapers for different sources
2. Cleaning and normalizing data
3. Inserting/updating jobs in database
4. Logging scrape runs
"""
import asyncio
from datetime import datetime, timedelta
from typing import List, Optional, Dict, Any
from sqlalchemy.orm import Session
from loguru import logger

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import ScraperFactory
from app.services.job_service import JobService, ScrapeLogService
from app.services.jd_parser import get_jd_parser
from app.services.job_quality import is_complete_job_payload, job_payload_quality_reason
from app.models.job import Job
from app.schemas.job import JobCreate


class ScraperPipeline:
    """
    Pipeline for running scrapers and storing results.
    
    Usage:
        pipeline = ScraperPipeline(db_session)
        result = await pipeline.run_scraper("v2ex", max_pages=5)
    """
    
    def __init__(self, db: Session, proxy_url: Optional[str] = None, parse_jd: bool = True):
        """
        Initialize pipeline.
        
        Args:
            db: SQLAlchemy database session
            proxy_url: Optional proxy URL for scrapers
            parse_jd: Whether to parse JD into structured parts (default: True)
        """
        self.db = db
        self.proxy_url = proxy_url
        self.parse_jd = parse_jd
        self.jd_parser = get_jd_parser() if parse_jd else None
    
    async def run_scraper(
        self,
        source: str,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        max_pages: int = 10,
        fetch_details: bool = False,
        max_days: int = 30,
        incremental: bool = True,
        parse_jd: Optional[bool] = None,
    ) -> Dict[str, Any]:
        """
        Run a scraper and store results in database.
        
        Args:
            source: Source name (e.g., 'v2ex', 'boss')
            keyword: Search keyword filter
            city: City filter
            max_pages: Maximum pages to scrape (used as fallback or for full scrape)
            fetch_details: Whether to fetch detailed job info
            max_days: Only keep jobs from last N days
            incremental: If True, use smart incremental scraping based on last scrape time
            parse_jd: Override instance-level parse_jd setting (optional)
            
        Returns:
            dict: Scrape statistics
        """
        # Override parse_jd if specified
        original_parse_jd = self.parse_jd
        if parse_jd is not None:
            self.parse_jd = parse_jd
            if parse_jd and not self.jd_parser:
                self.jd_parser = get_jd_parser()
        
        try:
            return await self._run_scraper_internal(
                source, keyword, city, max_pages, fetch_details, max_days, incremental
            )
        finally:
            # Restore original setting
            self.parse_jd = original_parse_jd
    
    async def _run_scraper_internal(
        self,
        source: str,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        max_pages: int = 10,
        fetch_details: bool = False,
        max_days: int = 30,
        incremental: bool = True,
    ) -> Dict[str, Any]:
        """
        Internal method for running scraper.
        """
        # Create log entry
        log = ScrapeLogService.create_log(
            self.db, 
            source=source,
            keyword=keyword,
            city=city
        )
        
        stats = {
            "source": source,
            "total_found": 0,
            "new_added": 0,
            "updated": 0,
            "failed": 0,
            "skipped_old": 0,
            "skipped_duplicate": 0,
            "skipped_incomplete": 0,
        }
        
        try:
            # Determine optimal page count for incremental scraping
            actual_max_pages = max_pages
            if incremental:
                last_scrape_time = JobService.get_last_scrape_time(self.db, source)
                if last_scrape_time:
                    hours_since_last = (datetime.now() - last_scrape_time).total_seconds() / 3600
                    
                    if hours_since_last < 24:
                        # Scraped within 24 hours: only check first 3 pages (incremental)
                        actual_max_pages = 3
                        logger.info(f"Last scrape was {hours_since_last:.1f} hours ago, using incremental mode (3 pages)")
                    elif hours_since_last < 72:
                        # Scraped 1-3 days ago: check first 5 pages
                        actual_max_pages = 5
                        logger.info(f"Last scrape was {hours_since_last:.1f} hours ago, using moderate mode (5 pages)")
                    elif hours_since_last < 168:
                        # Scraped 3-7 days ago: check first 10 pages
                        actual_max_pages = 10
                        logger.info(f"Last scrape was {hours_since_last:.1f} hours ago, using extended mode (10 pages)")
                    else:
                        # Scraped more than 7 days ago: use full max_pages
                        actual_max_pages = max_pages
                        logger.info(f"Last scrape was {hours_since_last:.1f} hours ago, using full mode ({max_pages} pages)")
                else:
                    # Never scraped before: full scrape
                    logger.info(f"No previous scrape found for {source}, using full mode ({max_pages} pages)")
            
            # Create scraper instance
            scraper = ScraperFactory.create(source, proxy_url=self.proxy_url)
            logger.info(f"Starting scrape: {source}, keyword={keyword}, city={city}, pages={actual_max_pages}")
            
            cutoff_date = datetime.now() - timedelta(days=max_days)
            all_jobs: List[JobItem] = []
            consecutive_duplicate_pages = 0  # Track pages with no new jobs
            
            # Fetch job list from multiple pages
            for page in range(1, actual_max_pages + 1):
                logger.info(f"Scraping {source} page {page}/{actual_max_pages}")
                
                jobs = await scraper.fetch_job_list(
                    keyword=keyword,
                    city=city,
                    page=page
                )
                
                if not jobs:
                    logger.info(f"No more jobs on page {page}, stopping")
                    break
                
                # Check for duplicates before processing
                new_jobs_on_page = 0
                for job in jobs:
                    # Filter out old jobs
                    if job.pub_date and job.pub_date < cutoff_date:
                        stats["skipped_old"] += 1
                        continue
                    
                    # Check if job already exists (quick check to optimize)
                    url_hash = JobService.generate_url_hash(job.url)
                    existing = self.db.query(Job).filter(Job.url_hash == url_hash).first()
                    if existing:
                        stats["skipped_duplicate"] += 1
                        continue
                    
                    all_jobs.append(job)
                    new_jobs_on_page += 1
                
                stats["total_found"] += len(jobs)
                
                # Early stop optimization: if this page has no new jobs, check next page
                # If 2 consecutive pages have no new jobs, stop (for incremental mode)
                if new_jobs_on_page == 0:
                    consecutive_duplicate_pages += 1
                    if incremental and consecutive_duplicate_pages >= 2:
                        logger.info(f"Found 2 consecutive pages with no new jobs, stopping early (incremental mode)")
                        break
                else:
                    consecutive_duplicate_pages = 0
                
                # If most jobs on this page are old, stop
                old_count = sum(1 for j in jobs if j.pub_date and j.pub_date < cutoff_date)
                if old_count > len(jobs) * 0.5:
                    logger.info(f"More than half of jobs on page {page} are old, stopping")
                    break
            
            # Optionally fetch details for each job
            if fetch_details:
                logger.info(f"Fetching details for {len(all_jobs)} jobs")
                detailed_jobs = []
                for i, job in enumerate(all_jobs):
                    try:
                        detail = await scraper.fetch_job_detail(job.url)
                        if detail:
                            detailed_jobs.append(detail)
                        else:
                            detailed_jobs.append(job)
                        
                        # Progress logging
                        if (i + 1) % 10 == 0:
                            logger.info(f"Fetched details: {i + 1}/{len(all_jobs)}")
                    except Exception as e:
                        logger.warning(f"Failed to fetch detail for {job.url}: {e}")
                        detailed_jobs.append(job)
                
                all_jobs = detailed_jobs
            
            # Convert to JobCreate and insert
            job_creates = []
            for job in all_jobs:
                try:
                    job_dict = job.to_dict()
                    
                    # Parse JD if enabled and description exists
                    if self.parse_jd and self.jd_parser and job_dict.get("description"):
                        logger.debug(f"Parsing JD for: {job_dict.get('title', 'Unknown')}")
                        parse_result = self.jd_parser.parse_jd(
                            jd_text=job_dict["description"],
                            title=job_dict.get("title")
                        )
                        
                        # Add parsed fields to job dict
                        if parse_result.get("parse_success"):
                            job_dict["company_intro"] = parse_result.get("company_intro")
                            job_dict["job_requirements"] = parse_result.get("job_requirements")
                            job_dict["job_responsibilities"] = parse_result.get("job_responsibilities")
                            logger.debug(f"JD parsed successfully for: {job_dict.get('title')}")
                        else:
                            logger.warning(f"JD parsing failed for: {job_dict.get('title')}")
                        
                        # Add contact info and other extracted fields (regardless of parse_success)
                        job_dict["contact_email"] = parse_result.get("contact_email")
                        job_dict["contact_phone"] = parse_result.get("contact_phone")
                        job_dict["contact_wechat"] = parse_result.get("contact_wechat")
                        job_dict["company_address"] = parse_result.get("company_address")
                        job_dict["benefits"] = parse_result.get("benefits")
                        job_dict["education_required"] = parse_result.get("education_required")
                        
                        # Log contact info extraction
                        if any([parse_result.get("contact_email"), parse_result.get("contact_phone"), parse_result.get("contact_wechat")]):
                            logger.info(f"Extracted contact info for: {job_dict.get('title')} | "
                                      f"email={bool(parse_result.get('contact_email'))}, "
                                      f"phone={bool(parse_result.get('contact_phone'))}, "
                                      f"wechat={bool(parse_result.get('contact_wechat'))}")
                    
                    if not is_complete_job_payload(job_dict):
                        stats["skipped_incomplete"] += 1
                        logger.debug(
                            "Skipping incomplete scraped job: {} @ {} ({})",
                            job_dict.get("title"),
                            job_dict.get("company"),
                            job_payload_quality_reason(job_dict),
                        )
                        continue

                    job_create = JobCreate(**job_dict)
                    job_creates.append(job_create)
                except Exception as e:
                    logger.warning(f"Failed to create JobCreate: {e}")
                    stats["failed"] += 1
            
            # Bulk insert
            if job_creates:
                insert_stats = JobService.bulk_create_jobs(self.db, job_creates)
                stats["new_added"] = insert_stats["new_added"]
                stats["updated"] = insert_stats["updated"]
                stats["failed"] += insert_stats["failed"]
                stats["skipped_incomplete"] += insert_stats.get("skipped_incomplete", 0)
            
            # Close scraper
            await scraper.close()
            
            # Update log
            ScrapeLogService.update_log(
                self.db,
                log.id,
                total_found=stats["total_found"],
                new_added=stats["new_added"],
                updated=stats["updated"],
                failed=stats["failed"],
                status="completed"
            )
            
            logger.info(f"Scrape completed: {stats}")
            
        except Exception as e:
            logger.error(f"Scrape failed: {e}")
            stats["error"] = str(e)
            
            ScrapeLogService.update_log(
                self.db,
                log.id,
                total_found=stats["total_found"],
                new_added=stats["new_added"],
                updated=stats["updated"],
                failed=stats["failed"],
                status="failed",
                error_message=str(e)
            )
        
        return stats
    
    async def run_all_scrapers(
        self,
        sources: Optional[List[str]] = None,
        incremental: bool = True,
        **kwargs
    ) -> Dict[str, Dict[str, Any]]:
        """
        Run multiple scrapers sequentially.
        
        Args:
            sources: List of sources to run (default: all registered)
            incremental: Enable incremental scraping (default: True)
            **kwargs: Arguments passed to run_scraper
            
        Returns:
            dict: Stats for each source
        """
        if sources is None:
            sources = ScraperFactory.get_available_sources()
        
        results = {}
        for source in sources:
            try:
                logger.info(f"Running scraper: {source}")
                result = await self.run_scraper(source, incremental=incremental, **kwargs)
                results[source] = result
            except Exception as e:
                logger.error(f"Failed to run {source} scraper: {e}")
                results[source] = {"error": str(e)}
        
        return results


async def run_scheduled_scrape(db: Session, proxy_url: Optional[str] = None, parse_jd: bool = True):
    """
    Run a scheduled scrape of all sources with incremental mode.
    Called by scheduler (e.g., daily at 1 AM).
    
    Uses incremental scraping: only scrapes new pages based on last scrape time.
    
    Args:
        db: Database session
        proxy_url: Optional proxy URL
        parse_jd: Whether to parse JD into structured parts (default: True)
    """
    pipeline = ScraperPipeline(db, proxy_url=proxy_url, parse_jd=parse_jd)
    
    # Run all scrapers with incremental mode enabled
    results = await pipeline.run_all_scrapers(
        max_pages=20,  # Max pages for full scrape (when needed)
        fetch_details=True,
        max_days=30,
        incremental=True  # Enable smart incremental scraping
    )
    
    logger.info(f"Scheduled scrape completed: {results}")
    return results

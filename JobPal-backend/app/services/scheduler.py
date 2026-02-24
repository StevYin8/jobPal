"""
Scheduled Tasks - APScheduler integration for automated job scraping.

This module manages:
- Daily scheduled job scraping at 1:00 AM
- Manual trigger capabilities via API
- Graceful shutdown handling
- Job scrape logs recording
"""
import asyncio
from datetime import datetime
from typing import Optional, Dict, Any

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from apscheduler.events import EVENT_JOB_EXECUTED, EVENT_JOB_ERROR, JobExecutionEvent
from loguru import logger

from app.database import SessionLocal
from app.services.job_service import ScrapeLogService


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
        - V2EX: Uses fetch_all_jobs_with_details() with httpx
        - Eleduck: Uses Playwright 页面爬虫（深度解析）
        
        All scrape runs are recorded in job_scrape_logs table.
        """
        logger.info("=" * 60)
        logger.info("Starting scheduled daily job scrape...")
        logger.info(f"Time: {datetime.now()}")
        logger.info("=" * 60)
        
        results = {}
        eleduck_page_timeout = 20 * 60  # 单页最多 20 分钟，防止卡死
        guopin_page_timeout = 10 * 60   # 国聘单页最多 10 分钟
        company_timeout = 20 * 60       # 单公司最多 20 分钟
        
        # ==================== V2EX (已禁用) ====================
        # 原因: V2EX 对数据中心 IP (Railway/阿里云) 有限制，无法访问
        # 解决方案: 在本地 Mac 挂梯子运行 test_v2ex.py 手动爬取
        # 如需恢复，取消下方注释即可
        logger.info("V2EX scraper is DISABLED (IP restriction issue)")
        results["v2ex"] = {"status": "disabled", "reason": "IP restriction - run locally with VPN"}
        
        # -------------------- V2EX 代码（已注释）--------------------
        # db = SessionLocal()
        # v2ex_log = None
        # try:
        #     from app.services.scraper.sources.v2ex_playwright import V2EXPlaywrightScraper
        #     
        #     # Create scrape log
        #     v2ex_log = ScrapeLogService.create_log(db, source="v2ex")
        #     logger.info(f"Created V2EX scrape log: id={v2ex_log.id}")
        #     
        #     scraper_v2ex = V2EXPlaywrightScraper(proxy_url=self.proxy_url, headless=True)
        #     
        #     logger.info(f"Running V2EX Playwright scraper: max_pages={self.max_pages}, days_limit={self.max_days}")
        #     
        #     # 使用 Playwright 页面爬虫，抓取多页
        #     all_v2ex_jobs = []
        #     
        #     for page_num in range(1, self.max_pages + 1):
        #         logger.info(f"Fetching V2EX page {page_num}/{self.max_pages}")
        #         
        #         try:
        #             page_jobs = await scraper_v2ex.fetch_job_list(
        #                 page=page_num,
        #                 fetch_detail=True,
        #                 check_duplicate=True,
        #             )
        #             
        #             if not page_jobs:
        #                 logger.info(f"No more new jobs on V2EX page {page_num}, stopping")
        #                 break
        #             
        #             all_v2ex_jobs.extend(page_jobs)
        #             logger.info(f"V2EX page {page_num}: found {len(page_jobs)} new jobs")
        #             
        #         except Exception as e:
        #             logger.error(f"Error fetching V2EX page {page_num}: {e}")
        #             break
        #         
        #         await asyncio.sleep(3)  # 页面间隔
        #     
        #     # 保存到数据库
        #     saved_count = 0
        #     if all_v2ex_jobs:
        #         saved_count = await scraper_v2ex.save_jobs_to_db(all_v2ex_jobs)
        #     
        #     await scraper_v2ex.close()
        #     
        #     results["v2ex"] = {
        #         "total_found": len(all_v2ex_jobs),
        #         "saved": saved_count,
        #     }
        #     
        #     # Update scrape log
        #     ScrapeLogService.update_log(
        #         db, 
        #         v2ex_log.id,
        #         total_found=len(all_v2ex_jobs),
        #         new_added=saved_count,
        #         status="completed"
        #     )
        #     
        #     logger.info(f"V2EX: Found {len(all_v2ex_jobs)} jobs, saved {saved_count} new")
        #     
        # except Exception as e:
        #     logger.error(f"V2EX scraper failed: {e}", exc_info=True)
        #     results["v2ex"] = {"error": str(e), "total_found": 0, "saved": 0}
        #     if v2ex_log:
        #         ScrapeLogService.update_log(
        #             db, v2ex_log.id, status="failed", error_message=str(e)
        #         )
        # finally:
        #     db.close()
        # -------------------- V2EX 代码结束 --------------------
        
        # ==================== Eleduck (Playwright) ====================
        db = SessionLocal()
        eleduck_log = None
        try:
            from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
            
            # Create scrape log
            eleduck_log = ScrapeLogService.create_log(db, source="eleduck")
            logger.info(f"Created Eleduck scrape log: id={eleduck_log.id}")
            
            scraper_eleduck = EleduckPlaywrightScraper(proxy_url=self.proxy_url, headless=True)
            
            logger.info("Running Eleduck Playwright scraper (页面爬虫，深度解析)")
            
            # 使用 Playwright 页面爬虫，抓取多页
            all_eleduck_jobs = []
            max_eleduck_pages = 10  # 每次最多抓取10页（滚动次数）
            
            for page_num in range(1, max_eleduck_pages + 1):
                logger.info(f"Fetching Eleduck page {page_num}/{max_eleduck_pages}")
                
                try:
                    # page 参数在 EleduckPlaywrightScraper 中代表滚动次数
                    page_jobs = await asyncio.wait_for(
                        scraper_eleduck.fetch_job_list(
                            page=page_num,
                            fetch_detail=True,  # 深度解析
                            check_duplicate=True,  # 检查重复
                            save_batch_size=0,  # 不在 fetch 时自动保存，统一在后面保存
                        ),
                        timeout=eleduck_page_timeout,
                    )
                    
                    if not page_jobs:
                        logger.info(f"No more new jobs on Eleduck page {page_num}, stopping")
                        break
                    
                    all_eleduck_jobs.extend(page_jobs)
                    logger.info(f"Eleduck page {page_num}: found {len(page_jobs)} new jobs")
                    
                except asyncio.TimeoutError:
                    logger.error(
                        f"Eleduck page {page_num} timed out after {eleduck_page_timeout}s, stopping"
                    )
                    break
                except Exception as e:
                    logger.error(f"Error fetching Eleduck page {page_num}: {e}")
                    break
                
                await asyncio.sleep(2)  # 页面间隔
            
            # 保存到数据库
            saved_count = 0
            if all_eleduck_jobs:
                saved_count = await scraper_eleduck.save_jobs_to_db(all_eleduck_jobs)
            
            await scraper_eleduck.close()
            
            results["eleduck"] = {
                "total_found": len(all_eleduck_jobs),
                "saved": saved_count,
                "duplicates": len(all_eleduck_jobs) - saved_count,
            }
            
            # Update scrape log
            ScrapeLogService.update_log(
                db,
                eleduck_log.id,
                total_found=len(all_eleduck_jobs),
                new_added=saved_count,
                updated=len(all_eleduck_jobs) - saved_count,
                status="completed"
            )
            
            logger.info(f"Eleduck: Found {len(all_eleduck_jobs)} jobs, saved {saved_count} new")
            
        except Exception as e:
            logger.error(f"Eleduck scraper failed: {e}", exc_info=True)
            results["eleduck"] = {"error": str(e), "total_found": 0, "saved": 0}
            if eleduck_log:
                ScrapeLogService.update_log(
                    db, eleduck_log.id, status="failed", error_message=str(e)
                )
        finally:
            db.close()
        
        # ==================== GuoPin (国聘网) ====================
        # 使用优化的爬虫逻辑：
        # - 爬取 50 页
        # - 连续 5 页没有新数据时自动停止
        # - 每 10 个职位一批存入数据库
        # - 使用 SSH 隧道连接数据库
        db = SessionLocal()
        guopin_log = None
        try:
            from app.services.scraper.sources.guopin import GuoPinScraper
            
            # Create scrape log
            guopin_log = ScrapeLogService.create_log(db, source="guopin")
            logger.info(f"Created GuoPin scrape log: id={guopin_log.id}")
            
            scraper_guopin = GuoPinScraper(proxy_url=self.proxy_url)
            
            logger.info("Running GuoPin scraper (国聘网爬虫 - 优化版)")
            logger.info("  - 最大页数: 50")
            logger.info("  - 批量大小: 10")
            logger.info("  - 停止条件: 连续 5 页无新数据")
            
            # 统计信息
            stats = {
                "total_found": 0,
                "already_exists": 0,
                "to_fetch": 0,
                "fetched": 0,
                "saved": 0,
                "failed": 0,
                "pages_processed": 0,
            }
            
            max_pages = 50
            batch_size = 10
            max_consecutive_empty = 5
            consecutive_empty_pages = 0
            
            for page in range(1, max_pages + 1):
                logger.info(f"GuoPin page {page}/{max_pages}")
                
                try:
                    # 1. 获取职位列表
                    jobs = await asyncio.wait_for(
                        scraper_guopin.fetch_job_list(page=page, page_size=20),
                        timeout=guopin_page_timeout,
                    )
                    
                    if not jobs:
                        logger.info(f"No more jobs on GuoPin page {page}, stopping")
                        break
                    
                    stats["total_found"] += len(jobs)
                    stats["pages_processed"] = page
                    logger.info(f"  Found {len(jobs)} jobs")
                    
                    # 2. 检查数据库，过滤已存在的职位
                    job_urls = [job.url for job in jobs]
                    existing_urls = await scraper_guopin.check_existing_jobs(job_urls)
                    
                    # 过滤出需要抓取详情的职位
                    new_jobs = [job for job in jobs if job.url not in existing_urls]
                    stats["already_exists"] += len(existing_urls)
                    
                    logger.info(f"  After filtering: {len(new_jobs)} new jobs")
                    
                    if not new_jobs:
                        consecutive_empty_pages += 1
                        logger.info(f"  ⚠️  No new jobs (consecutive: {consecutive_empty_pages}/{max_consecutive_empty})")
                        
                        if consecutive_empty_pages >= max_consecutive_empty:
                            logger.info(f"  🛑 Stopping: {max_consecutive_empty} consecutive pages with no new data")
                            break
                        
                        await asyncio.sleep(2)
                        continue
                    else:
                        consecutive_empty_pages = 0  # 重置计数
                    
                    # 3. 抓取详情并按批次保存
                    logger.info(f"  Fetching details...")
                    
                    valid_jobs = []  # 当前批次的职位
                    
                    for i in range(0, len(new_jobs), batch_size):
                        batch = new_jobs[i:i + batch_size]
                        batch_num = i // batch_size + 1
                        total_batches = (len(new_jobs) + batch_size - 1) // batch_size
                        
                        logger.info(f"  Batch {batch_num}/{total_batches}: processing {len(batch)} jobs")
                        
                        for j, job in enumerate(batch, 1):
                            try:
                                detail = await scraper_guopin.fetch_job_detail(job.url)
                                
                                if detail:
                                    stats["fetched"] += 1
                                    valid_jobs.append(detail)
                                else:
                                    stats["failed"] += 1
                                
                                await asyncio.sleep(1)
                                
                            except Exception as e:
                                stats["failed"] += 1
                                logger.error(f"    Error fetching detail: {e}")
                        
                        # 保存当前批次
                        if valid_jobs:
                            logger.info(f"  💾 Saving {len(valid_jobs)} jobs to database...")
                            saved_count = await scraper_guopin.save_jobs_to_db(valid_jobs)
                            stats["saved"] += saved_count
                            logger.info(f"  ✅ Saved {saved_count} jobs")
                            valid_jobs = []  # 清空已保存的
                    
                    stats["to_fetch"] += len(new_jobs)
                    
                except asyncio.TimeoutError:
                    logger.error(
                        f"GuoPin page {page} timed out after {guopin_page_timeout}s, stopping"
                    )
                    break
                except Exception as e:
                    logger.error(f"Error on GuoPin page {page}: {e}")
                    break
                
                # 页面间延迟
                if page < max_pages:
                    await asyncio.sleep(2)
            
            await scraper_guopin.close()
            
            results["guopin"] = {
                "total_found": stats["total_found"],
                "saved": stats["saved"],
                "duplicates": stats["already_exists"],
                "failed": stats["failed"],
                "pages_processed": stats["pages_processed"],
            }
            
            # Update scrape log
            ScrapeLogService.update_log(
                db,
                guopin_log.id,
                total_found=stats["total_found"],
                new_added=stats["saved"],
                failed=stats["failed"],
                status="completed"
            )
            
            logger.info(f"GuoPin: Found {stats['total_found']} jobs, saved {stats['saved']} new")
            
        except Exception as e:
            logger.error(f"GuoPin scraper failed: {e}", exc_info=True)
            results["guopin"] = {"error": str(e), "total_found": 0, "saved": 0}
            if guopin_log:
                ScrapeLogService.update_log(
                    db, guopin_log.id, status="failed", error_message=str(e)
                )
        finally:
            db.close()
        
        # ==================== 公司官网爬虫 (Company Career Scraper) ====================
        # 当前已启用的公司列表（测试通过后再添加更多公司）
        # 要新增公司：在下方列表加上 company_id 即可（需要在 company_configs.py 中有对应配置）
        ENABLED_COMPANIES = [
            "alibaba",     # 阿里巴巴（聚合模式，自动发现子站）
            "tencent",     # 腾讯（Vue SPA，需要专用 TencentScraper）
            "bytedance",   # 字节跳动
            "meituan",     # 美团
            "baidu",       # 百度
            "pinduoduo",   # 拼多多
            "didi",        # 滴滴（React SPA，API fallback）
            "kuaishou",    # 快手（Ant Design Table + custom_js API）
            "xiaomi",      # 小米（飞书招聘 SaaS，API 拦截）
            "bilibili",    # B站（Vue SPA，API 拦截）
            "xiaohongshu", # 小红书（自建招聘平台，API 拦截）
        ]
        
        company_total_saved = 0
        
        for company_id in ENABLED_COMPANIES:
            db = SessionLocal()
            company_log = None
            try:
                from app.services.scraper.sources.company_configs import get_config_by_id
                
                config = get_config_by_id(company_id)
                if not config:
                    logger.warning(f"[公司官网] 未找到配置: {company_id}，跳过")
                    results[company_id] = {"error": "config not found", "total_found": 0, "saved": 0}
                    continue
                
                # Create scrape log
                company_log = ScrapeLogService.create_log(db, source=company_id)
                logger.info(f"[公司官网] 开始爬取: {config.company_name} (id={company_id}, log={company_log.id})")
                
                # 根据 config.scraper_class 自动选择专用爬虫或通用爬虫
                scraper = config.create_scraper(headless=True)
                
                # 爬取职位（增量模式：逐页去重+保存，遇到全部重复则停止）
                max_pages = config.pagination.get("max_pages", 10) if config.pagination else 10
                new_jobs = await asyncio.wait_for(
                    scraper.fetch_all_jobs(
                        keyword=None,
                        city=None,
                        max_pages=max_pages,
                        fetch_details=False,
                        incremental=True,
                    ),
                    timeout=company_timeout,
                )
                
                stats = scraper.incremental_stats
                saved_count = stats["new_saved"]
                company_total_saved += saved_count
                
                results[company_id] = {
                    "total_found": stats["total_found"],
                    "saved": saved_count,
                    "duplicates": stats["duplicates"],
                }
                
                # Update scrape log
                ScrapeLogService.update_log(
                    db,
                    company_log.id,
                    total_found=stats["total_found"],
                    new_added=saved_count,
                    updated=stats["duplicates"],
                    status="completed"
                )
                
                logger.info(
                    f"[公司官网] {config.company_name}: "
                    f"发现 {stats['total_found']} 个职位, 新增 {saved_count} 个, "
                    f"重复 {stats['duplicates']} 个"
                )
                
            except asyncio.TimeoutError:
                timeout_msg = f"company timeout after {company_timeout}s"
                logger.error(f"[公司官网] {company_id} 爬取失败: {timeout_msg}")
                results[company_id] = {"error": timeout_msg, "total_found": 0, "saved": 0}
                if company_log:
                    ScrapeLogService.update_log(
                        db, company_log.id, status="failed", error_message=timeout_msg
                    )
            except Exception as e:
                logger.error(f"[公司官网] {company_id} 爬取失败: {e}", exc_info=True)
                results[company_id] = {"error": str(e), "total_found": 0, "saved": 0}
                if company_log:
                    ScrapeLogService.update_log(
                        db, company_log.id, status="failed", error_message=str(e)
                    )
            finally:
                db.close()
            
            # 公司之间间隔，避免并发压力
            await asyncio.sleep(5)
        
        # Log summary
        v2ex_status = results.get("v2ex", {}).get("status", "")
        v2ex_saved = results.get("v2ex", {}).get("saved", 0) if v2ex_status != "disabled" else 0
        eleduck_saved = results.get("eleduck", {}).get("saved", 0)
        guopin_saved = results.get("guopin", {}).get("saved", 0)
        
        logger.info("=" * 60)
        logger.info("Daily scrape completed!")
        if v2ex_status == "disabled":
            logger.info("V2EX: DISABLED (IP restriction)")
        else:
            logger.info(f"V2EX: {v2ex_saved} jobs")
        logger.info(f"Eleduck: {eleduck_saved} new jobs")
        logger.info(f"GuoPin: {guopin_saved} new jobs")
        
        # 公司官网爬虫汇总
        for cid in ENABLED_COMPANIES:
            cid_saved = results.get(cid, {}).get("saved", 0)
            cid_status = results.get(cid, {}).get("error", None)
            if cid_status:
                logger.info(f"{cid}: FAILED ({cid_status})")
            else:
                logger.info(f"{cid}: {cid_saved} new jobs")
        
        total_saved = eleduck_saved + guopin_saved + company_total_saved
        logger.info(f"Total: {total_saved} jobs")
        logger.info("=" * 60)
        
        return results
    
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

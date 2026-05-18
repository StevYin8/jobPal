"""Scraper scheduler with staggered jobs, runtime gates, and circuit breaker protection."""
from __future__ import annotations

import asyncio
import hashlib
import inspect
from datetime import datetime, timedelta
from typing import Any, Dict, Optional, List

from apscheduler.events import EVENT_JOB_ERROR, EVENT_JOB_EXECUTED, JobExecutionEvent
from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from apscheduler.triggers.date import DateTrigger
from loguru import logger

from app.config import Settings, get_settings
from app.services.scraper.base import JobItem
from app.database import SessionLocal
from app.services.job_service import ScrapeLogService
from app.services.scraper_runtime import (
    ProcessRunLock,
    ScraperStateStore,
    apply_process_priority,
    capture_system_pressure,
    evaluate_system_pressure,
    validate_linux_runtime_limits,
)

SUPPORTED_SOURCES = (
    "companies",  # legacy aggregate/manual compatibility
    "companies_batch_a",
    "companies_batch_b",
    "companies_batch_c",
    "eleduck",
    "guopin",
)

COMPANY_BATCH_SOURCE_TO_JOB_ID = {
    "companies_batch_a": "scrape_companies_batch_a",
    "companies_batch_b": "scrape_companies_batch_b",
    "companies_batch_c": "scrape_companies_batch_c",
}
COMPANY_BATCH_SOURCES = ("companies_batch_a", "companies_batch_b", "companies_batch_c")
ALL_COMPANY_SOURCES = ("companies", *COMPANY_BATCH_SOURCES)
ALL_SUPPORTED_SOURCES = (*ALL_COMPANY_SOURCES, "eleduck", "guopin")
DEFAULT_RUN_NOW_SOURCES = (*COMPANY_BATCH_SOURCES, "eleduck", "guopin")


class JobScrapeScheduler:
    _instance: Optional["JobScrapeScheduler"] = None

    def __new__(cls, *args, **kwargs):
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
        settings: Optional[Settings] = None,
    ):
        if self._initialized:
            return

        self.settings = settings or get_settings()
        self.hour = hour
        self.minute = minute
        self.max_pages = max_pages
        self.fetch_details = fetch_details
        self.max_days = max_days
        self.proxy_url = proxy_url or self.settings.scraper_proxy_url or None

        self.scheduler = AsyncIOScheduler(
            timezone=self.settings.scraper_timezone,
            job_defaults={
                "coalesce": True,
                "max_instances": 1,
                "misfire_grace_time": 3600,
            },
        )
        self._is_running = False
        self._last_run_result: Optional[Dict[str, Any]] = None
        self._state_store = ScraperStateStore(
            self.settings.scraper_state_file,
            alert_webhook_url=self.settings.scraper_alert_webhook_url,
            alert_timeout_seconds=self.settings.scraper_alert_timeout_seconds,
        )
        self._run_lock = ProcessRunLock(
            self.settings.scraper_lock_file,
            stale_after_seconds=self.settings.scraper_lock_stale_after_seconds,
        )
        self._initialized = True

    def _on_job_executed(self, event: JobExecutionEvent) -> None:
        logger.info(f"Scraper job executed: {event.job_id}")
        if event.retval:
            self._last_run_result = {
                "status": "success",
                "timestamp": datetime.now().isoformat(),
                "results": event.retval,
            }

    def _on_job_error(self, event: JobExecutionEvent) -> None:
        logger.error(f"Scraper job failed: {event.job_id} -> {event.exception}")
        self._last_run_result = {
            "status": "error",
            "timestamp": datetime.now().isoformat(),
            "error": str(event.exception),
        }

    def start(self):
        if self._is_running:
            logger.warning("Scheduler is already running")
            return

        apply_process_priority(self.settings.scraper_nice)
        validate_linux_runtime_limits(
            self.settings.scraper_expected_memory_max_mb,
            self.settings.scraper_expected_cpu_quota_percent,
        )

        company_batch_schedules = {
            "companies_batch_a": self.settings.scraper_schedule_companies_batch_a,
            "companies_batch_b": self.settings.scraper_schedule_companies_batch_b,
            "companies_batch_c": self.settings.scraper_schedule_companies_batch_c,
        }
        for batch_source, cron_expr in company_batch_schedules.items():
            self.scheduler.add_job(
                self._run_scheduled_source,
                trigger=CronTrigger.from_crontab(
                    cron_expr,
                    timezone=self.settings.scraper_timezone,
                ),
                args=[batch_source],
                id=f"scrape_{batch_source}",
                name=f"{batch_source} Scraper",
                replace_existing=True,
            )

        # Mock eleduck if configured
        if not self.settings.scraper_mock_eleduck:
            self.scheduler.add_job(
                self._run_scheduled_source,
                trigger=CronTrigger.from_crontab(
                    self.settings.scraper_schedule_eleduck,
                    timezone=self.settings.scraper_timezone,
                ),
                args=["eleduck"],
                id="scrape_eleduck",
                name="Eleduck Scraper",
                replace_existing=True,
            )
        else:
            logger.info("Eleduck scraper is mocked (temporarily disabled)")
        
        self.scheduler.add_job(
            self._run_scheduled_source,
            trigger=CronTrigger.from_crontab(
                self.settings.scraper_schedule_guopin,
                timezone=self.settings.scraper_timezone,
            ),
            args=["guopin"],
            id="scrape_guopin",
            name="Guopin Scraper",
            replace_existing=True,
        )

        self.scheduler.add_listener(self._on_job_executed, EVENT_JOB_EXECUTED)
        self.scheduler.add_listener(self._on_job_error, EVENT_JOB_ERROR)
        self.scheduler.start()
        self._is_running = True

        next_runs = {
            job.id: job.next_run_time.isoformat() if job and job.next_run_time else None
            for job in [
                self.scheduler.get_job("scrape_companies_batch_a"),
                self.scheduler.get_job("scrape_companies_batch_b"),
                self.scheduler.get_job("scrape_companies_batch_c"),
                self.scheduler.get_job("scrape_eleduck"),
                self.scheduler.get_job("scrape_guopin"),
            ]
            if job
        }
        logger.info(f"Scraper scheduler started: {next_runs}")

    def shutdown(self, wait: bool = True):
        if not self._is_running:
            return
        logger.info("Shutting down scraper scheduler...")
        self.scheduler.shutdown(wait=wait)
        self._is_running = False
        logger.info("Scraper scheduler stopped")

    async def _run_scheduled_source(self, source: str) -> Dict[str, Any]:
        return await self._run_source(source=source, manual=False, retry_count=0)

    async def run_now(self, source: Optional[str] = None, manual: bool = True) -> Dict[str, Any]:
        if source is not None and source not in ALL_SUPPORTED_SOURCES:
            raise ValueError(f"Unsupported source: {source}")

        if source:
            return await self._run_source(source=source, manual=manual, retry_count=0)

        results: Dict[str, Any] = {}
        for current_source in DEFAULT_RUN_NOW_SOURCES:
            results[current_source] = await self._run_source(
                source=current_source,
                manual=manual,
                retry_count=0,
            )
        return results

    async def _run_source(
        self,
        source: str,
        manual: bool,
        retry_count: int,
    ) -> Dict[str, Any]:
        if source not in ALL_SUPPORTED_SOURCES:
            raise ValueError(f"Unsupported source: {source}")

        # Check if source is mocked
        if source == "eleduck" and self.settings.scraper_mock_eleduck:
            result = {
                "status": "mocked",
                "source": source,
                "reason": "temporarily_disabled_for_company_expansion",
            }
            logger.info(f"[{source}] skipped because it is mocked")
            return result

        source_state = self._state_store.get_source_state(source)
        low_load_mode = self._state_store.should_use_low_load(source)

        if not manual and self._state_store.is_circuit_open(source):
            result = {
                "status": "skipped_circuit_open",
                "source": source,
                "circuit_open_until": source_state.get("circuit_open_until"),
            }
            logger.warning(f"[{source}] skipped because circuit is open")
            return result

        if not self._run_lock.acquire():
            result = {
                "status": "skipped_due_to_mutex",
                "source": source,
                "reason": "another scraper run is in progress",
            }
            logger.warning(f"[{source}] skipped because another scraper run holds the lock")
            return result

        started_at = datetime.now()
        round_timeout_seconds = self.settings.scraper_budget_round_minutes * 60
        peak_cpu_percent = 0.0
        peak_memory_mb = 0.0

        try:
            jitter_seconds = 0 if manual else self._calculate_jitter_seconds(source)
            if jitter_seconds:
                logger.info(f"[{source}] applying jitter delay: {jitter_seconds}s")
                await asyncio.sleep(jitter_seconds)

            health = self.preflight_health_check()
            peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_1m_percent") or 0.0))
            peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_5m_percent") or 0.0))
            peak_memory_mb = max(peak_memory_mb, float(health["details"].get("peak_process_memory_mb") or 0.0))

            if not health["healthy"] and not manual:
                if retry_count < self.settings.scraper_health_max_retries:
                    retry_at = datetime.now() + timedelta(minutes=self.settings.scraper_health_retry_delay_minutes)
                    self._schedule_retry(source, retry_count + 1, retry_at)
                    logger.warning(
                        f"[{source}] delayed due to system pressure, retry at {retry_at.isoformat()}"
                    )
                    return {
                        "status": "delayed_due_to_system_pressure",
                        "source": source,
                        "retry_at": retry_at.isoformat(),
                        "details": health["details"],
                    }

                metrics = {
                    "peak_cpu_percent": peak_cpu_percent,
                    "peak_memory_mb": peak_memory_mb,
                    "system_pressure": health["details"],
                }
                self._state_store.record_anomaly(
                    source=source,
                    reason="skipped_due_to_system_pressure",
                    metrics=metrics,
                    threshold=self.settings.scraper_circuit_break_threshold,
                    break_hours=self.settings.scraper_circuit_break_hours,
                    peak_cpu_alert_percent=self.settings.scraper_peak_cpu_alert_percent,
                    alert_streak_threshold=self.settings.scraper_high_cpu_alert_streak,
                )
                logger.warning(f"[{source}] skipped due to system pressure: {health['reason']}")
                return {
                    "status": "skipped_due_to_system_pressure",
                    "source": source,
                    "details": health["details"],
                }

            if not health["healthy"] and manual:
                logger.warning(f"[{source}] manual override under system pressure: {health['reason']}")

            run_result = await asyncio.wait_for(
                self._execute_source_run(source, low_load_mode),
                timeout=round_timeout_seconds,
            )

            finished_snapshot = capture_system_pressure()
            peak_cpu_percent = max(
                peak_cpu_percent,
                finished_snapshot.cpu_1m_percent,
                finished_snapshot.cpu_5m_percent,
                float(run_result.get("metrics", {}).get("peak_cpu_percent") or 0.0),
            )
            peak_memory_mb = max(
                peak_memory_mb,
                finished_snapshot.peak_process_memory_mb,
                float(run_result.get("metrics", {}).get("peak_memory_mb") or 0.0),
            )

            duration_seconds = (datetime.now() - started_at).total_seconds()
            metrics = {
                **run_result.get("metrics", {}),
                "duration_seconds": round(duration_seconds, 2),
                "peak_cpu_percent": round(peak_cpu_percent, 2),
                "peak_memory_mb": round(peak_memory_mb, 2),
                "low_load_mode": low_load_mode,
            }
            run_result["metrics"] = metrics

            anomaly_reason = run_result.get("anomaly_reason")
            if anomaly_reason:
                self._state_store.record_anomaly(
                    source=source,
                    reason=anomaly_reason,
                    metrics=metrics,
                    threshold=self.settings.scraper_circuit_break_threshold,
                    break_hours=self.settings.scraper_circuit_break_hours,
                    peak_cpu_alert_percent=self.settings.scraper_peak_cpu_alert_percent,
                    alert_streak_threshold=self.settings.scraper_high_cpu_alert_streak,
                )
            else:
                self._state_store.record_success(
                    source=source,
                    metrics=metrics,
                    peak_cpu_alert_percent=self.settings.scraper_peak_cpu_alert_percent,
                    alert_streak_threshold=self.settings.scraper_high_cpu_alert_streak,
                )

            logger.info(
                f"[{source}] completed status={run_result['status']} duration={metrics['duration_seconds']}s "
                f"peak_cpu={metrics['peak_cpu_percent']} peak_mem={metrics['peak_memory_mb']}MB"
            )
            return run_result

        except asyncio.TimeoutError:
            duration_seconds = (datetime.now() - started_at).total_seconds()
            metrics = {
                "duration_seconds": round(duration_seconds, 2),
                "peak_cpu_percent": round(peak_cpu_percent, 2),
                "peak_memory_mb": round(peak_memory_mb, 2),
                "low_load_mode": low_load_mode,
            }
            self._state_store.record_anomaly(
                source=source,
                reason="budget_exceeded",
                metrics=metrics,
                threshold=self.settings.scraper_circuit_break_threshold,
                break_hours=self.settings.scraper_circuit_break_hours,
                peak_cpu_alert_percent=self.settings.scraper_peak_cpu_alert_percent,
                alert_streak_threshold=self.settings.scraper_high_cpu_alert_streak,
            )
            logger.error(f"[{source}] budget exceeded after {duration_seconds:.2f}s")
            return {
                "status": "budget_exceeded",
                "source": source,
                "metrics": metrics,
                "anomaly_reason": "budget_exceeded",
            }
        finally:
            self._run_lock.release()

    def _schedule_retry(self, source: str, retry_count: int, retry_at: datetime) -> None:
        job_id = f"retry_{source}_{int(retry_at.timestamp())}"
        self.scheduler.add_job(
            self._run_source,
            trigger=DateTrigger(run_date=retry_at, timezone=self.settings.scraper_timezone),
            kwargs={"source": source, "manual": False, "retry_count": retry_count},
            id=job_id,
            name=f"Retry {source}",
            replace_existing=True,
        )

    def preflight_health_check(self) -> Dict[str, Any]:
        snapshot = capture_system_pressure()
        result = evaluate_system_pressure(
            snapshot=snapshot,
            cpu_5m_threshold_percent=self.settings.scraper_health_cpu_5m_threshold_percent,
            memory_available_threshold_percent=self.settings.scraper_health_memory_available_threshold_percent,
            load1_per_cpu_threshold=self.settings.scraper_health_load1_per_cpu_threshold,
        )
        return {
            "healthy": result.healthy,
            "reason": result.reason,
            "details": result.details,
        }

    async def _execute_source_run(self, source: str, low_load_mode: bool) -> Dict[str, Any]:
        if source in ALL_COMPANY_SOURCES:
            return await self._run_companies(low_load_mode, source=source)
        if source == "eleduck":
            return await self._run_eleduck(low_load_mode)
        if source == "guopin":
            return await self._run_guopin(low_load_mode)
        raise ValueError(f"Unsupported source: {source}")

    def _get_company_ids_for_source(self, source: str) -> list[str]:
        source_to_ids = {
            "companies": self.settings.scraper_company_ids,
            "companies_batch_a": self.settings.scraper_company_batch_a_ids,
            "companies_batch_b": self.settings.scraper_company_batch_b_ids,
            "companies_batch_c": self.settings.scraper_company_batch_c_ids,
        }
        company_ids = source_to_ids.get(source)
        if company_ids is None:
            raise ValueError(f"Unsupported company source: {source}")
        return self._split_csv(company_ids)

    def _build_company_quality_summary(self, jobs: List[JobItem]) -> Dict[str, Any]:
        total = len(jobs)
        if total == 0:
            return {
                "observed_jobs": 0,
                "required_fields_present": {
                    "title": 0,
                    "url": 0,
                    "city": 0,
                    "description": 0,
                },
                "required_field_completeness_rate": None,
                "fully_complete_jobs": 0,
                "fully_complete_rate": None,
            }

        title_ok = sum(1 for job in jobs if bool(getattr(job, "title", None)))
        url_ok = sum(1 for job in jobs if bool(getattr(job, "url", None)))
        city_ok = sum(
            1
            for job in jobs
            if bool(getattr(job, "city", None)) or bool(getattr(job, "cities", None))
        )
        description_ok = sum(
            1
            for job in jobs
            if bool(getattr(job, "description", None))
            or bool(getattr(job, "job_requirements", None))
            or bool(getattr(job, "job_responsibilities", None))
        )
        fully_complete = sum(
            1
            for job in jobs
            if bool(getattr(job, "title", None))
            and bool(getattr(job, "url", None))
            and (bool(getattr(job, "city", None)) or bool(getattr(job, "cities", None)))
            and (
                bool(getattr(job, "description", None))
                or bool(getattr(job, "job_requirements", None))
                or bool(getattr(job, "job_responsibilities", None))
            )
        )
        total_required_slots = total * 4
        present_required_slots = title_ok + url_ok + city_ok + description_ok

        return {
            "observed_jobs": total,
            "required_fields_present": {
                "title": title_ok,
                "url": url_ok,
                "city": city_ok,
                "description": description_ok,
            },
            "required_field_completeness_rate": round(present_required_slots / total_required_slots, 4),
            "fully_complete_jobs": fully_complete,
            "fully_complete_rate": round(fully_complete / total, 4),
        }

    async def _sample_company_detail_metrics(self, config, jobs: List[JobItem]) -> Dict[str, Any]:
        sample_size = max(0, int(self.settings.scraper_company_detail_sample_size))
        sample_jobs = [job for job in jobs if getattr(job, "url", None)][:sample_size]
        if not sample_jobs:
            return {
                "detail_sample_size": 0,
                "detail_sample_success": 0,
                "detail_success_rate": None,
            }

        detail_scraper = config.create_scraper(headless=True)
        success = 0
        try:
            for job in sample_jobs:
                try:
                    detail = await asyncio.wait_for(
                        detail_scraper.fetch_job_detail(job.url),
                        timeout=min(45, self.settings.scraper_budget_company_timeout_seconds),
                    )
                    if detail and (
                        getattr(detail, "description", None)
                        or getattr(detail, "job_requirements", None)
                        or getattr(detail, "job_responsibilities", None)
                    ):
                        success += 1
                except Exception:
                    continue
        finally:
            await self._maybe_await(getattr(detail_scraper, "close", None))

        return {
            "detail_sample_size": len(sample_jobs),
            "detail_sample_success": success,
            "detail_success_rate": round(success / len(sample_jobs), 4) if sample_jobs else None,
        }

    async def _run_companies(self, low_load_mode: bool, source: str = "companies") -> Dict[str, Any]:
        from app.services.scraper.sources.company_configs import get_config_by_id

        company_ids = self._get_company_ids_for_source(source)
        if low_load_mode:
            keep = max(1, (len(company_ids) + self.settings.scraper_low_load_divisor - 1) // self.settings.scraper_low_load_divisor)
            company_ids = company_ids[:keep]

        max_pages = self.settings.scraper_company_max_pages
        if low_load_mode:
            max_pages = max(1, max_pages // self.settings.scraper_low_load_divisor)

        metrics: Dict[str, Any] = {
            "company_durations": {},
            "saved_by_company": {},
            "quality_by_company": {},
            "peak_cpu_percent": 0.0,
            "peak_memory_mb": 0.0,
        }
        results: Dict[str, Any] = {}
        failure_count = 0
        saved_total = 0

        for company_id in company_ids:
            company_started = datetime.now()
            snapshot = capture_system_pressure()
            metrics["peak_cpu_percent"] = max(
                metrics["peak_cpu_percent"],
                snapshot.cpu_1m_percent,
                snapshot.cpu_5m_percent,
            )
            metrics["peak_memory_mb"] = max(
                metrics["peak_memory_mb"],
                snapshot.peak_process_memory_mb,
            )

            db = SessionLocal()
            company_log = None
            scraper = None
            try:
                config = get_config_by_id(company_id)
                if not config:
                    raise RuntimeError("config not found")

                company_log = ScrapeLogService.create_log(db, source=company_id)
                scraper = config.create_scraper(headless=True)
                jobs = await asyncio.wait_for(
                    scraper.fetch_all_jobs(
                        keyword=None,
                        city=None,
                        max_pages=max_pages,
                        fetch_details=True,
                        incremental=True,
                    ),
                    timeout=self.settings.scraper_budget_company_timeout_seconds,
                )

                stats = getattr(scraper, "incremental_stats", {}) or {}
                saved_count = int(stats.get("new_saved") or 0)
                saved_total += saved_count
                quality_summary = self._build_company_quality_summary(jobs)
                detail_summary = await self._sample_company_detail_metrics(config, jobs)
                results[company_id] = {
                    "total_found": int(stats.get("total_found") or 0),
                    "saved": saved_count,
                    "duplicates": int(stats.get("duplicates") or 0),
                    **quality_summary,
                    **detail_summary,
                    "validation_basis": "new_jobs_only",
                }
                metrics["saved_by_company"][company_id] = saved_count
                metrics["quality_by_company"][company_id] = {
                    **quality_summary,
                    **detail_summary,
                }

                ScrapeLogService.update_log(
                    db,
                    company_log.id,
                    total_found=results[company_id]["total_found"],
                    new_added=saved_count,
                    updated=results[company_id]["duplicates"],
                    status="completed",
                )
            except asyncio.TimeoutError:
                failure_count += 1
                results[company_id] = {"error": "timeout_failed", "saved": 0}
                if company_log:
                    ScrapeLogService.update_log(
                        db,
                        company_log.id,
                        status="failed",
                        error_message="timeout_failed",
                    )
            except Exception as exc:
                failure_count += 1
                results[company_id] = {"error": str(exc), "saved": 0}
                if company_log:
                    ScrapeLogService.update_log(
                        db,
                        company_log.id,
                        status="failed",
                        error_message=str(exc),
                    )
            finally:
                if scraper is not None:
                    await self._maybe_await(getattr(scraper, "close", None))
                db.close()

            metrics["company_durations"][company_id] = round(
                (datetime.now() - company_started).total_seconds(), 2
            )
            after_snapshot = capture_system_pressure()
            metrics["peak_cpu_percent"] = max(
                metrics["peak_cpu_percent"],
                after_snapshot.cpu_1m_percent,
                after_snapshot.cpu_5m_percent,
            )
            metrics["peak_memory_mb"] = max(
                metrics["peak_memory_mb"],
                after_snapshot.peak_process_memory_mb,
            )
            await asyncio.sleep(2)

        anomaly_reason = "timeout_failed" if failure_count else None
        status = "completed_low_load" if low_load_mode and not failure_count else "completed"
        if failure_count:
            status = "partial_failed"

        return {
            "status": status,
            "source": source,
            "batch": source if source != "companies" else None,
            "target_companies": company_ids,
            "results": results,
            "saved_total": saved_total,
            "metrics": metrics,
            "anomaly_reason": anomaly_reason,
        }

    async def _run_eleduck(self, low_load_mode: bool) -> Dict[str, Any]:
        from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

        max_pages = self.settings.scraper_eleduck_max_pages
        if low_load_mode:
            max_pages = max(1, max_pages // self.settings.scraper_low_load_divisor)

        db = SessionLocal()
        scrape_log = None
        scraper = None
        metrics: Dict[str, Any] = {
            "pages_processed": 0,
            "peak_cpu_percent": 0.0,
            "peak_memory_mb": 0.0,
        }
        all_jobs = []

        try:
            scrape_log = ScrapeLogService.create_log(db, source="eleduck")
            scraper = EleduckPlaywrightScraper(proxy_url=self.proxy_url, headless=True)

            for page_num in range(1, max_pages + 1):
                page_jobs = await asyncio.wait_for(
                    scraper.fetch_job_list(
                        page=page_num,
                        fetch_detail=True,
                        check_duplicate=True,
                        save_batch_size=0,
                    ),
                    timeout=self.settings.scraper_eleduck_page_timeout_seconds,
                )
                metrics["pages_processed"] = page_num
                snapshot = capture_system_pressure()
                metrics["peak_cpu_percent"] = max(
                    metrics["peak_cpu_percent"],
                    snapshot.cpu_1m_percent,
                    snapshot.cpu_5m_percent,
                )
                metrics["peak_memory_mb"] = max(
                    metrics["peak_memory_mb"],
                    snapshot.peak_process_memory_mb,
                )

                if not page_jobs:
                    break
                all_jobs.extend(page_jobs)
                await asyncio.sleep(2)

            saved_count = 0
            if all_jobs:
                saved_count = await scraper.save_jobs_to_db(all_jobs)

            ScrapeLogService.update_log(
                db,
                scrape_log.id,
                total_found=len(all_jobs),
                new_added=saved_count,
                updated=len(all_jobs) - saved_count,
                status="completed",
            )
            return {
                "status": "completed_low_load" if low_load_mode else "completed",
                "source": "eleduck",
                "results": {
                    "eleduck": {
                        "total_found": len(all_jobs),
                        "saved": saved_count,
                        "duplicates": len(all_jobs) - saved_count,
                    }
                },
                "metrics": metrics,
                "anomaly_reason": None,
            }
        except asyncio.TimeoutError:
            if scrape_log:
                ScrapeLogService.update_log(
                    db,
                    scrape_log.id,
                    total_found=len(all_jobs),
                    new_added=0,
                    status="failed",
                    error_message="timeout_failed",
                )
            return {
                "status": "failed",
                "source": "eleduck",
                "results": {"eleduck": {"error": "timeout_failed"}},
                "metrics": metrics,
                "anomaly_reason": "timeout_failed",
            }
        except Exception as exc:
            if scrape_log:
                ScrapeLogService.update_log(
                    db,
                    scrape_log.id,
                    total_found=len(all_jobs),
                    new_added=0,
                    status="failed",
                    error_message=str(exc),
                )
            return {
                "status": "failed",
                "source": "eleduck",
                "results": {"eleduck": {"error": str(exc)}},
                "metrics": metrics,
                "anomaly_reason": "timeout_failed",
            }
        finally:
            if scraper is not None:
                await self._maybe_await(getattr(scraper, "close", None))
            db.close()

    async def _run_guopin(self, low_load_mode: bool) -> Dict[str, Any]:
        from app.services.scraper.sources.guopin import GuoPinScraper

        max_pages = self.settings.scraper_guopin_max_pages
        if low_load_mode:
            max_pages = max(1, max_pages // self.settings.scraper_low_load_divisor)

        db = SessionLocal()
        scrape_log = None
        scraper = None
        metrics: Dict[str, Any] = {
            "pages_processed": 0,
            "peak_cpu_percent": 0.0,
            "peak_memory_mb": 0.0,
            "failed_details": 0,
        }
        stats = {
            "total_found": 0,
            "already_exists": 0,
            "saved": 0,
        }

        try:
            scrape_log = ScrapeLogService.create_log(db, source="guopin")
            scraper = GuoPinScraper(proxy_url=self.proxy_url)

            for page_num in range(1, max_pages + 1):
                jobs = await asyncio.wait_for(
                    scraper.fetch_job_list(page=page_num, page_size=20),
                    timeout=self.settings.scraper_guopin_page_timeout_seconds,
                )
                metrics["pages_processed"] = page_num
                snapshot = capture_system_pressure()
                metrics["peak_cpu_percent"] = max(
                    metrics["peak_cpu_percent"],
                    snapshot.cpu_1m_percent,
                    snapshot.cpu_5m_percent,
                )
                metrics["peak_memory_mb"] = max(
                    metrics["peak_memory_mb"],
                    snapshot.peak_process_memory_mb,
                )

                if not jobs:
                    break

                stats["total_found"] += len(jobs)
                existing_urls = await scraper.check_existing_jobs([job.url for job in jobs])
                new_jobs = [job for job in jobs if job.url not in existing_urls]
                stats["already_exists"] += len(existing_urls)

                detailed_jobs = []
                for job in new_jobs:
                    try:
                        detail = await asyncio.wait_for(
                            scraper.fetch_job_detail(job.url),
                            timeout=self.settings.scraper_guopin_detail_timeout_seconds,
                        )
                        if detail:
                            detailed_jobs.append(detail)
                    except asyncio.TimeoutError:
                        metrics["failed_details"] += 1
                    except Exception:
                        metrics["failed_details"] += 1
                    await asyncio.sleep(1)

                if detailed_jobs:
                    stats["saved"] += await scraper.save_jobs_to_db(detailed_jobs)

                await asyncio.sleep(2)

            ScrapeLogService.update_log(
                db,
                scrape_log.id,
                total_found=stats["total_found"],
                new_added=stats["saved"],
                updated=stats["already_exists"],
                failed=metrics["failed_details"],
                status="completed",
            )
            return {
                "status": "completed_low_load" if low_load_mode else "completed",
                "source": "guopin",
                "results": {
                    "guopin": {
                        "total_found": stats["total_found"],
                        "saved": stats["saved"],
                        "duplicates": stats["already_exists"],
                        "failed": metrics["failed_details"],
                    }
                },
                "metrics": metrics,
                "anomaly_reason": None,
            }
        except asyncio.TimeoutError:
            if scrape_log:
                ScrapeLogService.update_log(
                    db,
                    scrape_log.id,
                    total_found=stats["total_found"],
                    new_added=stats["saved"],
                    status="failed",
                    error_message="timeout_failed",
                )
            return {
                "status": "failed",
                "source": "guopin",
                "results": {"guopin": {"error": "timeout_failed"}},
                "metrics": metrics,
                "anomaly_reason": "timeout_failed",
            }
        except Exception as exc:
            if scrape_log:
                ScrapeLogService.update_log(
                    db,
                    scrape_log.id,
                    total_found=stats["total_found"],
                    new_added=stats["saved"],
                    status="failed",
                    error_message=str(exc),
                )
            return {
                "status": "failed",
                "source": "guopin",
                "results": {"guopin": {"error": str(exc)}},
                "metrics": metrics,
                "anomaly_reason": "timeout_failed",
            }
        finally:
            if scraper is not None:
                await self._maybe_await(getattr(scraper, "close", None))
            db.close()

    def get_status(self) -> Dict[str, Any]:
        next_runs: Dict[str, Optional[str]] = {}
        for job_id in (
            "scrape_companies_batch_a",
            "scrape_companies_batch_b",
            "scrape_companies_batch_c",
            "scrape_eleduck",
            "scrape_guopin",
        ):
            job = self.scheduler.get_job(job_id)
            next_runs[job_id] = job.next_run_time.isoformat() if job and job.next_run_time else None

        # Add mocked sources status
        mocked_sources = {}
        if self.settings.scraper_mock_eleduck:
            mocked_sources["eleduck"] = {
                "status": "mocked",
                "reason": "temporarily_disabled_for_company_expansion"
            }
        if self.settings.scraper_mock_v2ex:
            mocked_sources["v2ex"] = {
                "status": "mocked",
                "reason": "temporarily_disabled_for_company_expansion"
            }

        return {
            "is_running": self._is_running,
            "timezone": self.settings.scraper_timezone,
            "schedules": {
                "companies": self.settings.scraper_schedule_companies,
                "companies_batch_a": self.settings.scraper_schedule_companies_batch_a,
                "companies_batch_b": self.settings.scraper_schedule_companies_batch_b,
                "companies_batch_c": self.settings.scraper_schedule_companies_batch_c,
                "eleduck": self.settings.scraper_schedule_eleduck,
                "guopin": self.settings.scraper_schedule_guopin,
            },
            "company_batches": {
                "companies": self._split_csv(self.settings.scraper_company_ids),
                "companies_batch_a": self._split_csv(self.settings.scraper_company_batch_a_ids),
                "companies_batch_b": self._split_csv(self.settings.scraper_company_batch_b_ids),
                "companies_batch_c": self._split_csv(self.settings.scraper_company_batch_c_ids),
            },
            "next_runs": next_runs,
            "mocked_sources": mocked_sources,
            "circuit_state": self._state_store.load().get("sources", {}),
            "last_run": self._last_run_result,
        }

    def _calculate_jitter_seconds(self, source: str) -> int:
        jitter_minutes = self.settings.scraper_schedule_jitter_minutes
        if jitter_minutes <= 0:
            return 0
        seed = f"{datetime.now().strftime('%Y-%m-%d')}:{source}"
        digest = hashlib.md5(seed.encode("utf-8")).hexdigest()
        offset = int(digest[:8], 16) % (jitter_minutes * 2 + 1)
        offset -= jitter_minutes
        return offset * 60

    def _split_csv(self, value: str) -> list[str]:
        return [item.strip() for item in value.split(",") if item.strip()]

    async def _maybe_await(self, maybe_callable) -> Any:
        if maybe_callable is None:
            return None
        value = maybe_callable() if callable(maybe_callable) else maybe_callable
        if inspect.isawaitable(value):
            return await value
        return value


_scheduler: Optional[JobScrapeScheduler] = None


def get_scheduler() -> JobScrapeScheduler:
    global _scheduler
    if _scheduler is None:
        _scheduler = JobScrapeScheduler(settings=get_settings())
    return _scheduler


def start_scheduler(enabled: bool = True, hour: int = 1, minute: int = 0, **kwargs):
    if not enabled:
        logger.info("Job scrape scheduler is disabled via configuration")
        return None

    global _scheduler
    _scheduler = JobScrapeScheduler(hour=hour, minute=minute, settings=get_settings(), **kwargs)
    _scheduler.start()
    return _scheduler


def shutdown_scheduler(wait: bool = True):
    global _scheduler
    if _scheduler:
        _scheduler.shutdown(wait=wait)
        _scheduler = None

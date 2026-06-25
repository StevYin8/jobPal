"""Scraper scheduler with staggered jobs, runtime gates, and circuit breaker protection."""
from __future__ import annotations

import asyncio
import hashlib
import inspect
import json
import os
import threading
from datetime import datetime, timedelta
from pathlib import Path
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
from app.services.job_link_health_service import JobLinkHealthService
from app.services.scraper_runtime import (
    ProcessRunLock,
    ScraperStateStore,
    apply_process_priority,
    capture_system_pressure,
    evaluate_system_pressure,
    validate_linux_runtime_limits,
)
from app.services.scraper.sources.company_configs import COMPANY_BATCHES

COMPANY_BATCH_SOURCES = tuple(COMPANY_BATCHES.keys())
COMPANY_BATCH_SOURCE_TO_JOB_ID = {
    source: f"scrape_{source}"
    for source in COMPANY_BATCH_SOURCES
}
ALL_COMPANY_SOURCES = ("companies", *COMPANY_BATCH_SOURCES)
ALL_SUPPORTED_SOURCES = (*ALL_COMPANY_SOURCES, "eleduck", "guopin")
SUPPORTED_SOURCES = ALL_SUPPORTED_SOURCES
DEFAULT_RUN_NOW_SOURCES = (*COMPANY_BATCH_SOURCES, "eleduck", "guopin")
SCHEDULE_PRESETS: Dict[str, Dict[str, str]] = {
    "hourly": {"label": "每小时一次", "cron": "0 * * * *"},
    "every_2_hours": {"label": "每 2 小时一次", "cron": "0 */2 * * *"},
    "every_6_hours": {"label": "每 6 小时一次", "cron": "0 */6 * * *"},
    "daily": {"label": "每天一次", "cron": "0 1 * * *"},
    "weekly": {"label": "每周一次", "cron": "0 1 * * 1"},
}


def _split_enabled_sources(value: str) -> set[str]:
    return {item.strip() for item in (value or "").split(",") if item.strip()}


def _read_enabled_sources_from_file(path: str, fallback: set[str]) -> set[str]:
    if not path:
        return fallback
    file_path = Path(path)
    if not file_path.exists():
        return fallback
    try:
        for line in file_path.read_text(encoding="utf-8").splitlines():
            if line.startswith("SCRAPER_ENABLED_SOURCES="):
                raw = line.split("=", 1)[1].strip().strip('"').strip("'")
                return _split_enabled_sources(raw)
    except Exception as exc:
        logger.warning(f"Failed to read scraper control file {path}: {exc}")
    return fallback


def _read_source_set_from_file(path: str, key: str, fallback: set[str]) -> set[str]:
    if not path:
        return fallback
    file_path = Path(path)
    if not file_path.exists():
        return fallback
    try:
        for line in file_path.read_text(encoding="utf-8").splitlines():
            if line.startswith(f"{key}="):
                raw = line.split("=", 1)[1].strip().strip('"').strip("'")
                return _split_enabled_sources(raw)
    except Exception as exc:
        logger.warning(f"Failed to read scraper control value {key} from {path}: {exc}")
    return fallback


def _read_control_value_from_file(path: str, key: str, fallback: str) -> str:
    if not path:
        return fallback
    file_path = Path(path)
    if not file_path.exists():
        return fallback
    try:
        for line in file_path.read_text(encoding="utf-8").splitlines():
            if line.startswith(f"{key}="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    except Exception as exc:
        logger.warning(f"Failed to read scraper control value {key} from {path}: {exc}")
    return fallback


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
        self._run_locks: Dict[str, ProcessRunLock] = {}
        self._runtime_status_lock = threading.Lock()
        self._progress_lock = threading.Lock()
        self.enabled_sources = self._read_enabled_sources()
        self._initialized = True

    def _read_enabled_sources(self) -> set[str]:
        fallback = _split_enabled_sources(self.settings.scraper_enabled_sources)
        return _read_enabled_sources_from_file(self.settings.scraper_control_file, fallback)

    def _read_auto_enabled_sources(self) -> set[str]:
        fallback = _split_enabled_sources(self.settings.scraper_auto_enabled_sources)
        return _read_source_set_from_file(self.settings.scraper_control_file, "SCRAPER_AUTO_ENABLED_SOURCES", fallback)

    def _schedule_preset_for_source(self, source: str) -> str:
        env_key = f"SCRAPER_SCHEDULE_PRESET_{source.upper()}"
        setting_key = f"scraper_schedule_preset_{source}"
        fallback = str(os.environ.get(env_key) or getattr(self.settings, setting_key, "daily") or "daily")
        preset = _read_control_value_from_file(self.settings.scraper_control_file, env_key, fallback)
        return preset if preset in SCHEDULE_PRESETS else "daily"

    def _cron_for_source(self, source: str, default_cron: str) -> str:
        preset = self._schedule_preset_for_source(source)
        return SCHEDULE_PRESETS.get(preset, {}).get("cron") or default_cron

    def _settings_or_env_value(self, setting_key: str, default: str) -> str:
        env_key = setting_key.upper()
        return str(os.environ.get(env_key) or getattr(self.settings, setting_key, default) or default)

    def _company_batch_ids_setting_key(self, source: str) -> str:
        return f"scraper_company_{source.removeprefix('companies_')}_ids"

    def _company_batch_schedule_setting_key(self, source: str) -> str:
        return f"scraper_schedule_{source}"

    def _company_batch_ids_value(self, source: str) -> str:
        return self._settings_or_env_value(
            self._company_batch_ids_setting_key(source),
            ",".join(COMPANY_BATCHES.get(source, ())),
        )

    def _company_batch_schedule_value(self, source: str) -> str:
        return self._settings_or_env_value(
            self._company_batch_schedule_setting_key(source),
            "0 1 * * *",
        )

    def _progress_file_path(self) -> Path:
        configured_path = str(getattr(self.settings, "scraper_progress_file", "") or "").strip()
        if configured_path:
            return Path(configured_path)
        runtime_path = str(getattr(self.settings, "scraper_runtime_status_file", "") or "").strip()
        if runtime_path:
            path = Path(runtime_path)
            return path.with_name(f"{path.stem}_progress.json")
        state_path = Path(self.settings.scraper_state_file)
        return state_path.with_name(f"{state_path.stem}_progress.json")

    def _read_progress_state(self) -> Dict[str, Any]:
        path = self._progress_file_path()
        if not path.exists():
            return {"sources": {}}
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(payload, dict):
                payload.setdefault("sources", {})
                return payload
        except Exception as exc:
            logger.warning(f"Failed to read scraper progress file {path}: {exc}")
        return {"sources": {}}

    def _write_progress_state(self, payload: Dict[str, Any]) -> None:
        path = self._progress_file_path()
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = path.with_suffix(path.suffix + ".tmp")
        tmp_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        tmp_path.replace(path)

    def _source_progress(self, source: str) -> Dict[str, Any]:
        with self._progress_lock:
            payload = self._read_progress_state()
            sources = payload.get("sources") if isinstance(payload.get("sources"), dict) else {}
            progress = sources.get(source) if isinstance(sources.get(source), dict) else {}
            return dict(progress)

    def _update_source_progress(self, source: str, **updates: Any) -> Dict[str, Any]:
        with self._progress_lock:
            payload = self._read_progress_state()
            sources = payload.setdefault("sources", {})
            progress = sources.get(source) if isinstance(sources.get(source), dict) else {}
            progress = {
                **progress,
                **updates,
                "source": source,
                "updated_at": datetime.now().isoformat(),
            }
            sources[source] = progress
            payload["sources"] = sources
            payload["updated_at"] = progress["updated_at"]
            self._write_progress_state(payload)
            return dict(progress)

    def request_source_pause(self, source: str) -> Dict[str, Any]:
        if source not in ALL_COMPANY_SOURCES:
            raise ValueError(f"Pause/resume progress is only supported for company sources: {source}")
        progress = self._update_source_progress(
            source,
            status="pause_requested",
            pause_requested=True,
            pause_requested_at=datetime.now().isoformat(),
        )
        logger.info(f"[{source}] pause requested")
        return progress

    def _is_pause_requested(self, source: str) -> bool:
        return bool(self._source_progress(source).get("pause_requested"))

    def _clear_pause_request(self, source: str) -> Dict[str, Any]:
        return self._update_source_progress(source, pause_requested=False)

    def _job_link_health_auto_enabled(self) -> bool:
        raw = _read_control_value_from_file(
            self.settings.scraper_control_file,
            "JOB_LINK_HEALTH_AUTO_ENABLED",
            "true" if self.settings.job_link_health_auto_enabled else "false",
        )
        return str(raw).strip().lower() in {"1", "true", "yes", "on"}

    def _job_link_health_schedule(self) -> str:
        return _read_control_value_from_file(
            self.settings.scraper_control_file,
            "JOB_LINK_HEALTH_SCHEDULE",
            self.settings.job_link_health_schedule,
        )

    def _is_source_enabled(self, source: str) -> bool:
        return source in self._read_enabled_sources()

    def _get_source_run_lock(self, source: str) -> ProcessRunLock:
        lock_source = source.replace("/", "_").replace(":", "_")
        if lock_source not in self._run_locks:
            base_path = Path(self.settings.scraper_lock_file)
            source_path = base_path.with_name(f"{base_path.stem}.{lock_source}{base_path.suffix}")
            self._run_locks[lock_source] = ProcessRunLock(
                str(source_path),
                stale_after_seconds=self.settings.scraper_lock_stale_after_seconds,
            )
        return self._run_locks[lock_source]

    def _write_runtime_status(self, source: Optional[str], phase: str, extra: Optional[Dict[str, Any]] = None) -> None:
        path = self.settings.scraper_runtime_status_file
        if not path:
            return
        file_path = Path(path)
        file_path.parent.mkdir(parents=True, exist_ok=True)
        with self._runtime_status_lock:
            existing = {}
            if file_path.exists():
                try:
                    existing = json.loads(file_path.read_text(encoding="utf-8"))
                except Exception:
                    existing = {}
            tasks = existing.get("tasks") if isinstance(existing.get("tasks"), dict) else {}
            last_runs = existing.get("last_runs") if isinstance(existing.get("last_runs"), dict) else {}
            now = datetime.now().isoformat()
            task_payload = {
                "pid": os.getpid(),
                "source": source,
                "phase": phase,
                "updated_at": now,
                **(extra or {}),
            }
            if source:
                if phase == "running":
                    previous = tasks.get(source) if isinstance(tasks.get(source), dict) else {}
                    task_payload["started_at"] = previous.get("started_at") or now
                    tasks[source] = task_payload
                else:
                    previous = tasks.pop(source, {}) if isinstance(tasks.get(source), dict) else {}
                    task_payload["started_at"] = previous.get("started_at")
                    last_runs[source] = task_payload
            payload = {
                "pid": os.getpid(),
                "source": source if len(tasks) <= 1 else None,
                "phase": "running" if tasks else "idle",
                "updated_at": now,
                "tasks": tasks,
                "last_runs": last_runs,
            }
            if len(tasks) == 1:
                only_task = next(iter(tasks.values()))
                payload["source"] = only_task.get("source")
                payload["started_at"] = only_task.get("started_at")
            file_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")

    def _runtime_result_payload(self, result: Optional[Dict[str, Any]]) -> Dict[str, Any]:
        if not isinstance(result, dict):
            return {}
        payload: Dict[str, Any] = {
            "status": result.get("status"),
            "reason": result.get("reason"),
            "error": result.get("error"),
            "anomaly_reason": result.get("anomaly_reason"),
            "metrics": result.get("metrics") if isinstance(result.get("metrics"), dict) else None,
            "result": result,
        }
        return {key: value for key, value in payload.items() if value is not None}

    def _record_skipped_runtime_result(self, source: str, result: Dict[str, Any], manual: bool) -> None:
        self._write_runtime_status(
            source,
            "idle",
            {
                "manual": manual,
                "finished_at": datetime.now().isoformat(),
                **self._runtime_result_payload(result),
            },
        )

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

        auto_enabled_sources = self._read_auto_enabled_sources()
        company_batch_schedules = {
            batch_source: self._company_batch_schedule_value(batch_source)
            for batch_source in COMPANY_BATCH_SOURCES
        }
        for batch_source, cron_expr in company_batch_schedules.items():
            if batch_source not in self.enabled_sources:
                logger.info(f"{batch_source} scraper is disabled by SCRAPER_ENABLED_SOURCES")
                continue
            if batch_source not in auto_enabled_sources:
                logger.info(f"{batch_source} auto schedule is disabled by SCRAPER_AUTO_ENABLED_SOURCES")
                continue
            self.scheduler.add_job(
                self._run_scheduled_source,
                trigger=CronTrigger.from_crontab(
                    self._cron_for_source(batch_source, cron_expr),
                    timezone=self.settings.scraper_timezone,
                ),
                args=[batch_source],
                id=COMPANY_BATCH_SOURCE_TO_JOB_ID[batch_source],
                name=f"{batch_source} Scraper",
                replace_existing=True,
            )

        # Mock eleduck if configured
        if "eleduck" not in self.enabled_sources:
            logger.info("Eleduck scraper is disabled by SCRAPER_ENABLED_SOURCES")
        elif "eleduck" not in auto_enabled_sources:
            logger.info("Eleduck auto schedule is disabled by SCRAPER_AUTO_ENABLED_SOURCES")
        elif not self.settings.scraper_mock_eleduck:
            self.scheduler.add_job(
                self._run_scheduled_source,
                trigger=CronTrigger.from_crontab(
                    self._cron_for_source("eleduck", self.settings.scraper_schedule_eleduck),
                    timezone=self.settings.scraper_timezone,
                ),
                args=["eleduck"],
                id="scrape_eleduck",
                name="Eleduck Scraper",
                replace_existing=True,
            )
        else:
            logger.info("Eleduck scraper is mocked (temporarily disabled)")
        
        if "guopin" in self.enabled_sources and "guopin" in auto_enabled_sources:
            self.scheduler.add_job(
                self._run_scheduled_source,
                trigger=CronTrigger.from_crontab(
                    self._cron_for_source("guopin", self.settings.scraper_schedule_guopin),
                    timezone=self.settings.scraper_timezone,
                ),
                args=["guopin"],
                id="scrape_guopin",
                name="Guopin Scraper",
                replace_existing=True,
            )
        elif "guopin" in self.enabled_sources:
            logger.info("Guopin auto schedule is disabled by SCRAPER_AUTO_ENABLED_SOURCES")
        else:
            logger.info("Guopin scraper is disabled by SCRAPER_ENABLED_SOURCES")

        daily_sequence_sources = self._get_daily_sequence_sources()
        if "daily_sequence" in auto_enabled_sources and daily_sequence_sources:
            self.scheduler.add_job(
                self._run_daily_sequence,
                trigger=CronTrigger.from_crontab(
                    self.settings.scraper_schedule_daily_sequence,
                    timezone=self.settings.scraper_timezone,
                ),
                id="scrape_daily_sequence",
                name="Daily Sequential Scraper Run",
                replace_existing=True,
            )
        elif "daily_sequence" in auto_enabled_sources:
            logger.info("Daily scraper sequence has no runnable sources")
        else:
            logger.info("Daily scraper sequence auto schedule is disabled by SCRAPER_AUTO_ENABLED_SOURCES")

        if self._job_link_health_auto_enabled():
            self.scheduler.add_job(
                self._run_job_link_health_check,
                trigger=CronTrigger.from_crontab(
                    self._job_link_health_schedule(),
                    timezone=self.settings.scraper_timezone,
                ),
                id="job_link_health_check",
                name="Job Link Health Check",
                replace_existing=True,
            )
        else:
            logger.info("Job link health auto schedule is disabled")

        self.scheduler.add_listener(self._on_job_executed, EVENT_JOB_EXECUTED)
        self.scheduler.add_listener(self._on_job_error, EVENT_JOB_ERROR)
        self.scheduler.start()
        self._is_running = True

        next_runs = {
            job.id: job.next_run_time.isoformat() if job and job.next_run_time else None
            for job in [
                *[
                    self.scheduler.get_job(job_id)
                    for job_id in COMPANY_BATCH_SOURCE_TO_JOB_ID.values()
                ],
                self.scheduler.get_job("scrape_eleduck"),
                self.scheduler.get_job("scrape_guopin"),
                self.scheduler.get_job("scrape_daily_sequence"),
                self.scheduler.get_job("job_link_health_check"),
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

    async def _run_daily_sequence(self) -> Dict[str, Any]:
        sources = self._get_daily_sequence_sources()
        results: Dict[str, Any] = {}
        logger.info(f"Starting daily scraper sequence: {sources}")
        for source in sources:
            if not self._is_source_enabled(source):
                results[source] = {
                    "status": "disabled",
                    "source": source,
                    "reason": "disabled_by_scraper_control",
                }
                continue
            if source == "eleduck" and self.settings.scraper_mock_eleduck:
                results[source] = {
                    "status": "mocked",
                    "source": source,
                    "reason": "temporarily_disabled_for_company_expansion",
                }
                continue
            results[source] = await self._run_source(
                source=source,
                manual=False,
                retry_count=0,
            )
        logger.info(f"Daily scraper sequence finished: {results}")
        return {
            "status": "completed",
            "source": "daily_sequence",
            "sequence": sources,
            "results": results,
        }

    async def _run_job_link_health_check(self) -> Dict[str, Any]:
        db = SessionLocal()
        try:
            result = await JobLinkHealthService.check_jobs(
                db,
                limit=self.settings.job_link_health_limit,
                concurrency=self.settings.job_link_health_concurrency,
                stale_hours=self.settings.job_link_health_stale_hours,
                include_recent=False,
                only_active=True,
            )
            return {
                "status": "completed",
                "source": "job_link_health_check",
                "result": result,
            }
        finally:
            db.close()

    async def run_now(self, source: Optional[str] = None, manual: bool = True) -> Dict[str, Any]:
        if source is not None and source not in ALL_SUPPORTED_SOURCES:
            raise ValueError(f"Unsupported source: {source}")

        if source:
            return await self._run_source(source=source, manual=manual, retry_count=0)

        results: Dict[str, Any] = {}
        for current_source in DEFAULT_RUN_NOW_SOURCES:
            if current_source not in self._read_enabled_sources():
                results[current_source] = {
                    "status": "disabled",
                    "source": current_source,
                    "reason": "disabled_by_scraper_enabled_sources",
                }
                continue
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

        if not self._is_source_enabled(source):
            result = {
                "status": "disabled",
                "source": source,
                "reason": "disabled_by_scraper_control",
            }
            logger.info(f"[{source}] skipped because it is disabled")
            self._record_skipped_runtime_result(source, result, manual)
            return result

        # Check if source is mocked
        if source == "eleduck" and self.settings.scraper_mock_eleduck:
            result = {
                "status": "mocked",
                "source": source,
                "reason": "temporarily_disabled_for_company_expansion",
            }
            logger.info(f"[{source}] skipped because it is mocked")
            self._record_skipped_runtime_result(source, result, manual)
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
            self._record_skipped_runtime_result(source, result, manual)
            return result

        run_lock = self._get_source_run_lock(source)
        if not run_lock.acquire():
            queued_result = await self._handle_source_lock_busy(source, manual, retry_count)
            if queued_result is not None:
                return queued_result

        started_at = datetime.now()
        round_timeout_seconds = self.settings.scraper_budget_round_minutes * 60
        peak_cpu_percent = 0.0
        peak_memory_mb = 0.0
        final_result: Optional[Dict[str, Any]] = None

        try:
            self._write_runtime_status(source, "running", {"manual": manual, "retry_count": retry_count})
            jitter_seconds = 0 if manual else self._calculate_jitter_seconds(source)
            if jitter_seconds:
                logger.info(f"[{source}] applying jitter delay: {jitter_seconds}s")
                await asyncio.sleep(jitter_seconds)

            health = self.preflight_health_check()
            peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_1m_percent") or 0.0))
            peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_5m_percent") or 0.0))
            peak_memory_mb = max(peak_memory_mb, float(health["details"].get("peak_process_memory_mb") or 0.0))

            if not health["healthy"]:
                await self._wait_for_cpu_to_cool_down(source, health)
                health = self.preflight_health_check()
                peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_1m_percent") or 0.0))
                peak_cpu_percent = max(peak_cpu_percent, float(health["details"].get("cpu_5m_percent") or 0.0))
                peak_memory_mb = max(peak_memory_mb, float(health["details"].get("peak_process_memory_mb") or 0.0))

            if not health["healthy"] and not manual:
                next_retry_count = retry_count + 1
                retry_at = datetime.now() + timedelta(minutes=self.settings.scraper_health_retry_delay_minutes)
                self._schedule_retry(source, next_retry_count, retry_at)
                logger.warning(
                    f"[{source}] queued due to system pressure, retry #{next_retry_count} at {retry_at.isoformat()}"
                )
                if retry_count < self.settings.scraper_health_max_retries:
                    final_result = {
                        "status": "queued_due_to_system_pressure",
                        "source": source,
                        "reason": health["reason"],
                        "retry_at": retry_at.isoformat(),
                        "retry_count": next_retry_count,
                        "details": health["details"],
                    }
                    return final_result
                metrics = {
                    "peak_cpu_percent": peak_cpu_percent,
                    "peak_memory_mb": peak_memory_mb,
                    "system_pressure": health["details"],
                }
                self._record_queue_reason(source, "queued_due_to_system_pressure", metrics)
                final_result = {
                    "status": "queued_due_to_system_pressure",
                    "source": source,
                    "reason": health["reason"],
                    "retry_at": retry_at.isoformat(),
                    "retry_count": next_retry_count,
                    "details": health["details"],
                }
                return final_result

            if not health["healthy"] and manual:
                logger.warning(f"[{source}] continuing after CPU gate wait, current pressure: {health['reason']}")

            if source in ALL_COMPANY_SOURCES:
                logger.info(
                    f"[{source}] round budget disabled for company crawler; "
                    "running until configured companies finish or health gates stop it"
                )
                run_result = await self._execute_source_run(source, low_load_mode)
            else:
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
            final_result = run_result
            return run_result

        except asyncio.CancelledError:
            if source in ALL_COMPANY_SOURCES:
                self._update_source_progress(
                    source,
                    status="interrupted",
                    interruption_reason="cancelled",
                    interrupted_at=datetime.now().isoformat(),
                )
            raise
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
            final_result = {
                "status": "budget_exceeded",
                "source": source,
                "metrics": metrics,
                "anomaly_reason": "budget_exceeded",
            }
            return final_result
        except Exception as exc:
            duration_seconds = (datetime.now() - started_at).total_seconds()
            metrics = {
                "duration_seconds": round(duration_seconds, 2),
                "peak_cpu_percent": round(peak_cpu_percent, 2),
                "peak_memory_mb": round(peak_memory_mb, 2),
                "low_load_mode": low_load_mode,
            }
            if source in ALL_COMPANY_SOURCES:
                self._update_source_progress(
                    source,
                    status="interrupted",
                    interruption_reason=str(exc),
                    interrupted_at=datetime.now().isoformat(),
                )
            final_result = {
                "status": "failed",
                "source": source,
                "error": str(exc),
                "metrics": metrics,
                "anomaly_reason": "unhandled_exception",
            }
            raise
        finally:
            run_lock.release()
            self._write_runtime_status(
                source,
                "idle",
                {
                    "manual": manual,
                    "finished_at": datetime.now().isoformat(),
                    **self._runtime_result_payload(final_result),
                },
            )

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

    async def _handle_source_lock_busy(
        self,
        source: str,
        manual: bool,
        retry_count: int,
    ) -> Optional[Dict[str, Any]]:
        reason = "the same scraper source is already running"
        if manual:
            result = {
                "status": "queued_due_to_mutex",
                "source": source,
                "reason": reason,
            }
            logger.warning(f"[{source}] queued because the same source run holds the lock")
            self._record_skipped_runtime_result(source, result, manual)
            return result

        retry_at = datetime.now() + timedelta(minutes=self.settings.scraper_health_retry_delay_minutes)
        next_retry_count = retry_count + 1
        self._schedule_retry(source, next_retry_count, retry_at)
        result = {
            "status": "queued_due_to_mutex",
            "source": source,
            "reason": reason,
            "retry_at": retry_at.isoformat(),
            "retry_count": next_retry_count,
        }
        logger.warning(
            f"[{source}] queued because the same source run holds the lock, "
            f"retry #{next_retry_count} at {retry_at.isoformat()}"
        )
        self._record_skipped_runtime_result(source, result, manual)
        return result

    def _record_queue_reason(self, source: str, reason: str, metrics: Dict[str, Any]) -> None:
        state = self._state_store.load()
        sources = state.setdefault("sources", {})
        source_state = sources.setdefault(source, {})
        skip_reasons = source_state.setdefault("skip_reasons", {})
        skip_reasons[reason] = int(skip_reasons.get(reason) or 0) + 1
        source_state.update(
            {
                "last_result": reason,
                "last_metrics": metrics,
                "last_queued_at": datetime.now().isoformat(),
            }
        )
        self._state_store.save(state)

    async def _wait_for_cpu_to_cool_down(self, source: str, initial_health: Dict[str, Any]) -> None:
        start_threshold = float(self.settings.scraper_health_cpu_5m_threshold_percent)
        resume_threshold = float(getattr(
            self.settings,
            "scraper_health_cpu_resume_threshold_percent",
            80.0,
        ))
        check_interval_seconds = 30
        waited_seconds = 0
        health = initial_health
        while True:
            details = health.get("details") or {}
            cpu_5m = float(details.get("cpu_5m_percent") or 0.0)
            if cpu_5m < resume_threshold:
                logger.info(
                    f"[{source}] CPU gate released: "
                    f"cpu_5m={cpu_5m:.1f}% < {resume_threshold:.1f}%"
                )
                return
            logger.warning(
                f"[{source}] CPU gate active: cpu_5m={cpu_5m:.1f}% "
                f"> {start_threshold:.1f}%, waiting until < {resume_threshold:.1f}%"
            )
            await asyncio.sleep(check_interval_seconds)
            waited_seconds += check_interval_seconds
            snapshot = capture_system_pressure()
            if snapshot.cpu_5m_percent < resume_threshold:
                logger.info(
                    f"[{source}] CPU gate released after {waited_seconds}s: "
                    f"cpu_5m={snapshot.cpu_5m_percent:.1f}% < {resume_threshold:.1f}%"
                )
                return
            health_result = evaluate_system_pressure(
                snapshot=snapshot,
                cpu_5m_threshold_percent=start_threshold,
                memory_available_threshold_percent=self.settings.scraper_health_memory_available_threshold_percent,
                load1_per_cpu_threshold=self.settings.scraper_health_load1_per_cpu_threshold,
            )
            health = {
                "healthy": health_result.healthy,
                "reason": health_result.reason,
                "details": health_result.details,
            }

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
        if source == "companies":
            return self._split_csv(self.settings.scraper_company_ids)
        if source in COMPANY_BATCH_SOURCES:
            return self._split_csv(self._company_batch_ids_value(source))
        raise ValueError(f"Unsupported company source: {source}")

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
        round_total_found = 0
        round_updated = 0
        resume_start_index = 0
        progress = self._source_progress(source)
        progress_company_ids = progress.get("target_companies")
        progress_next_index = int(progress.get("next_index") or 0)
        if (
            isinstance(progress_company_ids, list)
            and progress_company_ids == company_ids
            and 0 < progress_next_index < len(company_ids)
            and str(progress.get("status") or "") in {"running", "pause_requested", "paused", "interrupted"}
        ):
            resume_start_index = progress_next_index
            logger.info(f"[{source}] resuming company crawler from index {resume_start_index}/{len(company_ids)}")

        self._update_source_progress(
            source,
            status="running",
            cursor_kind="company_index",
            target_companies=company_ids,
            target_count=len(company_ids),
            next_index=resume_start_index,
            resume_start_index=resume_start_index,
            pause_requested=False,
            started_at=datetime.now().isoformat(),
            finished_at=None,
            resume_available=resume_start_index > 0,
        )

        for index in range(resume_start_index, len(company_ids)):
            company_id = company_ids[index]
            if self._is_pause_requested(source):
                self._update_source_progress(
                    source,
                    status="paused",
                    pause_requested=False,
                    next_index=index,
                    next_company_id=company_id,
                    next_company_index=index + 1,
                    target_count=len(company_ids),
                    resume_available=index < len(company_ids),
                    paused_at=datetime.now().isoformat(),
                    result_snapshot={
                        "saved_total": saved_total,
                        "total_found": round_total_found,
                        "updated": round_updated,
                        "failure_count": failure_count,
                    },
                )
                return {
                    "status": "paused",
                    "source": source,
                    "batch": source if source != "companies" else None,
                    "target_companies": company_ids,
                    "next_index": index,
                    "next_company_id": company_id,
                    "results": results,
                    "saved_total": saved_total,
                    "metrics": metrics,
                    "anomaly_reason": None,
                }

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

            company_log_id = None
            scraper = None
            current_company_name = company_id
            try:
                config = get_config_by_id(company_id)
                if not config:
                    raise RuntimeError("config not found")
                current_company_name = config.company_name
                self._write_runtime_status(
                    source,
                    "running",
                    {
                        "current_company_id": company_id,
                        "current_company_name": current_company_name,
                        "current_company_index": index + 1,
                        "target_company_count": len(company_ids),
                        "round_total_found": round_total_found,
                        "round_new_added": saved_total,
                        "round_updated": round_updated,
                        "round_failed": failure_count,
                    },
                )

                db = SessionLocal()
                try:
                    company_log = ScrapeLogService.create_log(db, source=company_id)
                    company_log_id = company_log.id
                finally:
                    db.close()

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
                total_found = int(stats.get("total_found") or 0)
                duplicates = int(stats.get("duplicates") or 0)
                saved_total += saved_count
                round_total_found += total_found
                round_updated += duplicates
                quality_summary = self._build_company_quality_summary(jobs)
                detail_summary = await self._sample_company_detail_metrics(config, jobs)
                results[company_id] = {
                    "total_found": total_found,
                    "saved": saved_count,
                    "duplicates": duplicates,
                    **quality_summary,
                    **detail_summary,
                    "validation_basis": "new_jobs_only",
                }
                metrics["saved_by_company"][company_id] = saved_count
                metrics["quality_by_company"][company_id] = {
                    **quality_summary,
                    **detail_summary,
                }

                if company_log_id:
                    db = SessionLocal()
                    try:
                        ScrapeLogService.update_log(
                            db,
                            company_log_id,
                            total_found=results[company_id]["total_found"],
                            new_added=saved_count,
                            updated=results[company_id]["duplicates"],
                            status="completed",
                        )
                    finally:
                        db.close()
            except asyncio.TimeoutError:
                failure_count += 1
                results[company_id] = {"error": "timeout_failed", "saved": 0}
                if company_log_id:
                    db = SessionLocal()
                    try:
                        ScrapeLogService.update_log(
                            db,
                            company_log_id,
                            status="failed",
                            error_message="timeout_failed",
                        )
                    finally:
                        db.close()
            except Exception as exc:
                failure_count += 1
                results[company_id] = {"error": str(exc), "saved": 0}
                if company_log_id:
                    db = SessionLocal()
                    try:
                        ScrapeLogService.update_log(
                            db,
                            company_log_id,
                            status="failed",
                            error_message=str(exc),
                        )
                    finally:
                        db.close()
            finally:
                if scraper is not None:
                    await self._maybe_await(getattr(scraper, "close", None))

            metrics["company_durations"][company_id] = round(
                (datetime.now() - company_started).total_seconds(), 2
            )
            next_index = index + 1
            next_company_id = company_ids[next_index] if next_index < len(company_ids) else None
            self._update_source_progress(
                source,
                status="running",
                cursor_kind="company_index",
                target_companies=company_ids,
                target_count=len(company_ids),
                next_index=next_index,
                next_company_id=next_company_id,
                next_company_index=next_index + 1 if next_company_id else None,
                last_completed_company_id=company_id,
                last_completed_index=index,
                resume_available=next_index < len(company_ids),
                result_snapshot={
                    "saved_total": saved_total,
                    "total_found": round_total_found,
                    "updated": round_updated,
                    "failure_count": failure_count,
                },
            )
            self._write_runtime_status(
                source,
                "running",
                {
                    "current_company_id": company_id,
                    "current_company_name": current_company_name,
                    "current_company_index": index + 1,
                    "target_company_count": len(company_ids),
                    "round_total_found": round_total_found,
                    "round_new_added": saved_total,
                    "round_updated": round_updated,
                    "round_failed": failure_count,
                },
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

            if next_index < len(company_ids) and self._is_pause_requested(source):
                self._update_source_progress(
                    source,
                    status="paused",
                    pause_requested=False,
                    next_index=next_index,
                    next_company_id=next_company_id,
                    next_company_index=next_index + 1 if next_company_id else None,
                    target_count=len(company_ids),
                    resume_available=True,
                    paused_at=datetime.now().isoformat(),
                    result_snapshot={
                        "saved_total": saved_total,
                        "total_found": round_total_found,
                        "updated": round_updated,
                        "failure_count": failure_count,
                    },
                )
                return {
                    "status": "paused",
                    "source": source,
                    "batch": source if source != "companies" else None,
                    "target_companies": company_ids,
                    "next_index": next_index,
                    "next_company_id": next_company_id,
                    "results": results,
                    "saved_total": saved_total,
                    "metrics": metrics,
                    "anomaly_reason": None,
                }

        anomaly_reason = "timeout_failed" if failure_count else None
        status = "completed_low_load" if low_load_mode and not failure_count else "completed"
        if failure_count:
            status = "partial_failed"
        self._update_source_progress(
            source,
            status="completed",
            pause_requested=False,
            next_index=len(company_ids),
            next_company_id=None,
            next_company_index=None,
            target_count=len(company_ids),
            resume_available=False,
            finished_at=datetime.now().isoformat(),
            result_snapshot={
                "saved_total": saved_total,
                "total_found": round_total_found,
                "updated": round_updated,
                "failure_count": failure_count,
            },
        )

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
            "consecutive_duplicate_pages": 0,
            "stop_reason": None,
        }
        stats = {
            "total_found": 0,
            "already_exists": 0,
            "saved": 0,
        }

        try:
            scrape_log = ScrapeLogService.create_log(db, source="guopin")
            scraper = GuoPinScraper(proxy_url=self.proxy_url)
            duplicate_page_stop_threshold = max(
                1,
                int(self.settings.scraper_guopin_duplicate_page_stop_threshold),
            )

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
                    metrics["stop_reason"] = "no_jobs_on_page"
                    break

                stats["total_found"] += len(jobs)
                existing_urls = await scraper.check_existing_jobs([job.url for job in jobs])
                new_jobs = [job for job in jobs if job.url not in existing_urls]
                stats["already_exists"] += len(existing_urls)

                if not new_jobs:
                    metrics["consecutive_duplicate_pages"] += 1
                    logger.info(
                        f"[guopin] page {page_num} has no new jobs "
                        f"({metrics['consecutive_duplicate_pages']}/{duplicate_page_stop_threshold} duplicate pages)"
                    )
                    if metrics["consecutive_duplicate_pages"] >= duplicate_page_stop_threshold:
                        metrics["stop_reason"] = "consecutive_duplicate_pages"
                        break
                    await asyncio.sleep(2)
                    continue

                metrics["consecutive_duplicate_pages"] = 0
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

            if not metrics["stop_reason"] and metrics["pages_processed"] >= max_pages:
                metrics["stop_reason"] = "max_pages_reached"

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
                        "stop_reason": metrics["stop_reason"],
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
            *COMPANY_BATCH_SOURCE_TO_JOB_ID.values(),
            "scrape_eleduck",
            "scrape_guopin",
            "scrape_daily_sequence",
            "job_link_health_check",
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
                **{
                    batch_source: self._company_batch_schedule_value(batch_source)
                    for batch_source in COMPANY_BATCH_SOURCES
                },
                "eleduck": self.settings.scraper_schedule_eleduck,
                "guopin": self.settings.scraper_schedule_guopin,
                "daily_sequence": self.settings.scraper_schedule_daily_sequence,
                "job_link_health_check": self._job_link_health_schedule(),
            },
            "daily_sequence_sources": self._get_daily_sequence_sources(),
            "company_batches": {
                "companies": self._split_csv(self.settings.scraper_company_ids),
                **{
                    batch_source: self._split_csv(self._company_batch_ids_value(batch_source))
                    for batch_source in COMPANY_BATCH_SOURCES
                },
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

    def _get_daily_sequence_sources(self) -> list[str]:
        sources = []
        for source in self._split_csv(self.settings.scraper_daily_sequence_sources):
            if source not in ALL_SUPPORTED_SOURCES:
                logger.warning(f"Ignoring unsupported daily scraper sequence source: {source}")
                continue
            if source == "eleduck" and self.settings.scraper_mock_eleduck:
                continue
            sources.append(source)
        return sources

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

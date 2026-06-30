"""Scheduled Jojo memory maintenance."""
from __future__ import annotations

import threading
from uuid import uuid4
from typing import Optional

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from loguru import logger
from sqlalchemy import text

from app.config import get_settings
from app.database import SessionLocal
from app.services.agent.memory_service import MemoryService


_scheduler: Optional[AsyncIOScheduler] = None
_maintenance_lock = threading.Lock()
_DB_LOCK_NAME = "jobpal_jojo_memory_maintenance"


def _try_acquire_db_lock(db, owner: str) -> bool:
    try:
        dialect = db.get_bind().dialect.name
        if dialect in {"mysql", "mariadb"}:
            return bool(db.execute(text("SELECT GET_LOCK(:name, 0)"), {"name": _DB_LOCK_NAME}).scalar())
        if dialect == "postgresql":
            return bool(db.execute(text("SELECT pg_try_advisory_lock(hashtext(:name))"), {"name": _DB_LOCK_NAME}).scalar())
    except Exception:
        logger.warning("Jojo memory DB advisory lock unavailable; falling back to process lock")
    return True


def _release_db_lock(db) -> None:
    try:
        dialect = db.get_bind().dialect.name
        if dialect in {"mysql", "mariadb"}:
            db.execute(text("SELECT RELEASE_LOCK(:name)"), {"name": _DB_LOCK_NAME})
        elif dialect == "postgresql":
            db.execute(text("SELECT pg_advisory_unlock(hashtext(:name))"), {"name": _DB_LOCK_NAME})
    except Exception:
        logger.warning("Jojo memory DB advisory lock release failed")


def run_memory_maintenance_once(batch_size: Optional[int] = None, cursor_user_id: Optional[int] = None) -> dict:
    if not _maintenance_lock.acquire(blocking=False):
        result = {"skipped": True, "reason": "maintenance_already_running"}
        logger.warning("Jojo memory maintenance skipped | result={}", result)
        return result
    db = SessionLocal()
    db_lock_acquired = False
    try:
        owner = f"memory_maintenance_{uuid4().hex[:10]}"
        db_lock_acquired = _try_acquire_db_lock(db, owner)
        if not db_lock_acquired:
            result = {"skipped": True, "reason": "distributed_lock_held"}
            logger.warning("Jojo memory maintenance skipped | result={}", result)
            return result
        settings = get_settings()
        result = MemoryService(db).run_maintenance(
            None,
            batch_size=batch_size or settings.memory_maintenance_batch_size,
            cursor_user_id=cursor_user_id,
        )
        logger.info("Jojo memory maintenance completed | result={}", result)
        return result
    except Exception:
        logger.exception("Jojo memory maintenance failed")
        raise
    finally:
        if db_lock_acquired:
            _release_db_lock(db)
        db.close()
        _maintenance_lock.release()


def start_memory_maintenance_scheduler(
    enabled: bool = False,
    hour: int = 3,
    minute: int = 30,
) -> Optional[AsyncIOScheduler]:
    global _scheduler
    if not enabled:
        logger.info("Jojo memory maintenance scheduler not started")
        return None
    if _scheduler and _scheduler.running:
        return _scheduler

    settings = get_settings()
    scheduler = AsyncIOScheduler(
        timezone=settings.scraper_timezone,
        job_defaults={
            "coalesce": True,
            "max_instances": 1,
            "misfire_grace_time": 3600,
        },
    )
    scheduler.add_job(
        run_memory_maintenance_once,
        CronTrigger(hour=hour, minute=minute, timezone=settings.scraper_timezone),
        id="jojo_memory_maintenance",
        replace_existing=True,
    )
    scheduler.start()
    _scheduler = scheduler
    logger.info("Jojo memory maintenance scheduler started | hour={} minute={}", hour, minute)
    return scheduler


def shutdown_memory_maintenance_scheduler(wait: bool = True) -> None:
    global _scheduler
    if _scheduler and _scheduler.running:
        _scheduler.shutdown(wait=wait)
        logger.info("Jojo memory maintenance scheduler stopped")
    _scheduler = None

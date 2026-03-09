"""Standalone scraper worker process."""
from __future__ import annotations

import asyncio
import os
import signal
import sys
from contextlib import suppress

from loguru import logger

from app.config import get_settings
from app.services.scheduler import shutdown_scheduler, start_scheduler


def configure_worker_logging() -> None:
    settings = get_settings()
    logger.remove()
    logger.add(
        sys.stdout,
        level=settings.log_level.upper(),
        format="<green>{time:YYYY-MM-DD HH:mm:ss}</green> | <level>{level: <8}</level> | <cyan>{name}</cyan>:<cyan>{function}</cyan>:<cyan>{line}</cyan> - <level>{message}</level>",
    )

    log_dir = os.environ.get("LOG_DIR", "/var/log/jobpal")
    if os.path.exists(log_dir) or os.environ.get("ENABLE_FILE_LOG"):
        try:
            os.makedirs(log_dir, exist_ok=True)
            logger.add(
                f"{log_dir}/jobpal-scraper-worker.log",
                level=settings.log_level.upper(),
                format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | {name}:{function}:{line} - {message}",
                rotation="10 MB",
                retention="7 days",
                compression="gz",
                enqueue=True,
            )
        except Exception as exc:
            logger.warning(f"Could not setup worker file logging: {exc}")


async def run_scraper_worker() -> None:
    configure_worker_logging()
    settings = get_settings()

    logger.info("Starting JobPal scraper worker...")
    scheduler = start_scheduler(
        enabled=settings.scraper_scheduler_enabled,
        hour=settings.scraper_schedule_hour,
        minute=settings.scraper_schedule_minute,
        max_pages=settings.scraper_max_pages,
        fetch_details=settings.scraper_fetch_details,
        max_days=settings.scraper_max_days,
        proxy_url=settings.scraper_proxy_url or None,
    )

    if not scheduler:
        logger.warning("Scraper worker is disabled by configuration")
        return

    stop_event = asyncio.Event()

    def _handle_stop(*_args):
        logger.info("Received stop signal for scraper worker")
        stop_event.set()

    loop = asyncio.get_running_loop()
    for signame in (signal.SIGINT, signal.SIGTERM):
        with suppress(NotImplementedError):
            loop.add_signal_handler(signame, _handle_stop)

    await stop_event.wait()
    shutdown_scheduler(wait=True)
    logger.info("JobPal scraper worker stopped")

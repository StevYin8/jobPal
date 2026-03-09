#!/usr/bin/env python3
"""Standalone scraper worker entrypoint."""
import asyncio

from app.worker.scraper_worker import run_scraper_worker


if __name__ == "__main__":
    asyncio.run(run_scraper_worker())

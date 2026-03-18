#!/usr/bin/env python3
"""Backfill structured search fields for jobs table.

Usage:
  python3 scripts/backfill_job_search_fields.py --batch-size 500
"""

import argparse
from loguru import logger

from app.database import get_db_sync
from app.services.job_service import JobService


def main() -> None:
    parser = argparse.ArgumentParser(description="Backfill jobs.title_normalized/company_normalized/search_text/search_quality_score")
    parser.add_argument("--batch-size", type=int, default=200, help="batch size per commit")
    args = parser.parse_args()

    with get_db_sync() as db:
        stats = JobService.backfill_search_fields(db, batch_size=args.batch_size)
        logger.info(f"Backfill done: {stats}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Run one job-link health check pass.

Examples:
  .venv/bin/python scripts/local/check_job_links_once.py --companies 毕马威中国,饿了么 --include-recent
  .venv/bin/python scripts/local/check_job_links_once.py --source companies --limit 200
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from app.database import SessionLocal  # noqa: E402
from app.services.job_link_health_service import JobLinkHealthService  # noqa: E402


async def _run(args: argparse.Namespace) -> dict:
    companies = [item.strip() for item in (args.companies or "").split(",") if item.strip()]
    db = SessionLocal()
    try:
        if companies:
            summaries = {}
            for company in companies:
                summaries[company] = await JobLinkHealthService.check_jobs(
                    db,
                    limit=args.limit,
                    concurrency=args.concurrency,
                    stale_hours=args.stale_hours,
                    include_recent=args.include_recent,
                    source=args.source,
                    company=company,
                    only_active=not args.include_inactive,
                )
            return {"companies": summaries}

        return await JobLinkHealthService.check_jobs(
            db,
            limit=args.limit,
            concurrency=args.concurrency,
            stale_hours=args.stale_hours,
            include_recent=args.include_recent,
            source=args.source,
            only_active=not args.include_inactive,
        )
    finally:
        db.close()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--limit", type=int, default=100)
    parser.add_argument("--concurrency", type=int, default=8)
    parser.add_argument("--stale-hours", type=int, default=24)
    parser.add_argument("--include-recent", action="store_true")
    parser.add_argument("--include-inactive", action="store_true")
    parser.add_argument("--source")
    parser.add_argument("--companies", help="Comma-separated exact company names")
    args = parser.parse_args()

    result = asyncio.run(_run(args))
    print(json.dumps(result, ensure_ascii=False, indent=2, default=str))


if __name__ == "__main__":
    main()

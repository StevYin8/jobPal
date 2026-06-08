#!/usr/bin/env python3
"""Audit whitelisted company job detail URLs.

This script is intentionally report-only. It fetches a small sample of jobs for
each whitelisted company and validates that every job URL is reachable and
matches the scraped title. Fix/removal decisions should be made from the report.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from app.services.scraper.sources.company_configs import (  # noqa: E402
    COMPANY_CONFIGS,
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
)


def _jd_text(job: Any) -> str:
    return "\n".join(
        str(part).strip()
        for part in (
            getattr(job, "description", None),
            getattr(job, "job_requirements", None),
            getattr(job, "job_responsibilities", None),
        )
        if part and str(part).strip()
    )


def _city_value(job: Any) -> Any:
    return getattr(job, "cities", None) or getattr(job, "city", None) or getattr(job, "company_address", None)


def _sample(job: Any) -> dict[str, Any]:
    city = _city_value(job)
    return {
        "title": getattr(job, "title", None),
        "company": getattr(job, "company", None),
        "url": getattr(job, "url", None),
        "city": ", ".join(city) if isinstance(city, list) else city,
        "jd_length": len(_jd_text(job)),
    }


def _has_core_fields(job: Any) -> bool:
    return bool(
        getattr(job, "title", None)
        and getattr(job, "company", None)
        and getattr(job, "url", None)
        and _city_value(job)
        and len(_jd_text(job)) > 20
    )


async def audit_company(company_id: str, max_pages: int, timeout: int) -> dict[str, Any]:
    config = COMPANY_CONFIGS[company_id]
    scraper = config.create_scraper(headless=True)
    started = time.time()
    try:
        jobs = await asyncio.wait_for(
            scraper.fetch_all_jobs(max_pages=max_pages, fetch_details=False),
            timeout=timeout,
        )
        observed = len(jobs)
        url_checked = 0
        invalid_jobs = []
        complete_jobs = [job for job in jobs if _has_core_fields(job)]
        if complete_jobs:
            scraper.config.validate_detail_url_on_list = True
            scraper.config.detail_url_validation_limit = len(complete_jobs)
            scraper.config.detail_url_validation_concurrency = 4
            valid_jobs = await asyncio.wait_for(
                scraper._filter_jobs_by_valid_detail_urls(complete_jobs),
                timeout=timeout,
            )
            valid_ids = {id(job) for job in valid_jobs}
            url_checked = min(len(complete_jobs), scraper.config.detail_url_validation_limit)
            invalid_jobs = [_sample(job) for job in complete_jobs if id(job) not in valid_ids]

        missing_core = [_sample(job) for job in jobs if not _has_core_fields(job)]
        missing_url_count = sum(1 for job in jobs if not getattr(job, "url", None))
        short_jd_count = sum(1 for job in jobs if len(_jd_text(job)) <= 20)
        status = "ok"
        reason = ""
        if not jobs:
            status = "fail"
            reason = "no_jobs"
        elif missing_url_count == observed:
            status = "fail"
            reason = "all_jobs_missing_url"
        elif invalid_jobs:
            status = "fail"
            reason = "invalid_detail_url"
        elif missing_core:
            status = "fail"
            reason = "missing_core_fields"

        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": status,
            "reason": reason,
            "elapsed_seconds": round(time.time() - started, 2),
            "observed_jobs": observed,
            "url_checked": url_checked,
            "invalid_count": len(invalid_jobs),
            "missing_core_count": len(missing_core),
            "missing_url_count": missing_url_count,
            "short_jd_count": short_jd_count,
            "invalid_jobs": invalid_jobs[:10],
            "missing_core_jobs": missing_core[:10],
            "sample_jobs": [_sample(job) for job in jobs[:3]],
        }
    except asyncio.TimeoutError:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "error",
            "reason": "timeout",
            "elapsed_seconds": round(time.time() - started, 2),
        }
    except Exception as exc:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "error",
            "reason": type(exc).__name__,
            "error": str(exc)[:500],
            "elapsed_seconds": round(time.time() - started, 2),
        }
    finally:
        await scraper.close()


async def run(args: argparse.Namespace) -> None:
    if args.companies:
        company_ids = [item.strip() for item in args.companies.split(",") if item.strip()]
    else:
        company_ids = list(COMPANY_P0_IDS + COMPANY_P1_IDS)
    if args.start:
        company_ids = company_ids[args.start:]
    if args.limit:
        company_ids = company_ids[:args.limit]

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    summary = {"ok": 0, "fail": 0, "error": 0}
    with out_path.open("a", encoding="utf-8") as fh:
        for index, company_id in enumerate(company_ids, start=1):
            result = await audit_company(company_id, args.max_pages, args.timeout)
            result["generated_at"] = datetime.now().isoformat()
            result["sequence"] = index
            fh.write(json.dumps(result, ensure_ascii=False) + "\n")
            fh.flush()
            summary[result["status"]] = summary.get(result["status"], 0) + 1
            print(json.dumps({
                "company_id": result["company_id"],
                "status": result["status"],
                "reason": result.get("reason"),
                "observed_jobs": result.get("observed_jobs"),
                "invalid_count": result.get("invalid_count"),
                "elapsed_seconds": result.get("elapsed_seconds"),
            }, ensure_ascii=False), flush=True)
            await asyncio.sleep(args.sleep)
    print(json.dumps({"summary": summary, "out": str(out_path)}, ensure_ascii=False))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--companies")
    parser.add_argument("--start", type=int, default=0)
    parser.add_argument("--limit", type=int, default=0)
    parser.add_argument("--max-pages", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=90)
    parser.add_argument("--sleep", type=float, default=0.5)
    parser.add_argument("--out", default=".local/company_validation/whitelist_url_audit.jsonl")
    args = parser.parse_args()
    asyncio.run(run(args))


if __name__ == "__main__":
    main()

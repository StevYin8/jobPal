#!/usr/bin/env python3
"""
Company stability validation runner for JobPal backend scraper PRD.

Usage:
  python scripts/company_stability_validation.py \
    --companies ctrip,beike,oppo,vivo,weibo,qihoo360,vipshop,mihoyo \
    --rounds 1 \
    --out /tmp/company_stability_round1.json
"""

import argparse
import asyncio
import json
import os
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

# Batch mode: avoid DB writes / SSH prompts during validation
os.environ.setdefault("COMPANY_SCRAPER_BATCH", "1")

from app.services.scraper.sources.company_configs import get_config_by_id

DETAIL_SAMPLE_SIZE = 3
DEFAULT_TIMEOUT_PER_COMPANY = 120


def _quality_stats(jobs) -> Dict[str, Any]:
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

    title_ok = sum(1 for j in jobs if getattr(j, "title", None))
    url_ok = sum(1 for j in jobs if getattr(j, "url", None))
    city_ok = sum(1 for j in jobs if getattr(j, "city", None) or getattr(j, "cities", None))
    description_ok = sum(
        1
        for j in jobs
        if getattr(j, "description", None)
        or getattr(j, "job_requirements", None)
        or getattr(j, "job_responsibilities", None)
    )
    fully_complete = sum(
        1
        for j in jobs
        if getattr(j, "title", None)
        and getattr(j, "url", None)
        and (getattr(j, "city", None) or getattr(j, "cities", None))
        and (
            getattr(j, "description", None)
            or getattr(j, "job_requirements", None)
            or getattr(j, "job_responsibilities", None)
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


async def _sample_detail_metrics(scraper, jobs) -> Dict[str, Any]:
    sample_jobs = [j for j in jobs if getattr(j, "url", None)][:DETAIL_SAMPLE_SIZE]
    if not sample_jobs:
        return {
            "detail_sample_size": 0,
            "detail_sample_success": 0,
            "detail_success_rate": None,
        }

    success = 0
    for job in sample_jobs:
        try:
            detail = await asyncio.wait_for(scraper.fetch_job_detail(job.url), timeout=45)
            if detail and (
                getattr(detail, "description", None)
                or getattr(detail, "job_requirements", None)
                or getattr(detail, "job_responsibilities", None)
            ):
                success += 1
        except Exception:
            continue

    return {
        "detail_sample_size": len(sample_jobs),
        "detail_sample_success": success,
        "detail_success_rate": round(success / len(sample_jobs), 4) if sample_jobs else None,
    }


async def validate_company(company_id: str, timeout_per_company: int) -> Dict[str, Any]:
    config = get_config_by_id(company_id)
    if not config:
        return {
            "company_id": company_id,
            "status": "failed",
            "error": "config_not_found",
        }

    scraper = config.create_scraper(headless=True)
    started = time.time()
    try:
        jobs = await asyncio.wait_for(
            scraper.fetch_all_jobs(max_pages=1, fetch_details=False),
            timeout=timeout_per_company,
        )
        quality = _quality_stats(jobs)
        detail = await _sample_detail_metrics(scraper, jobs)

        status = "ok" if quality["observed_jobs"] > 0 else "zero"
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "page_type": config.page_type.value,
            "status": status,
            "elapsed_seconds": round(time.time() - started, 2),
            **quality,
            **detail,
        }
    except asyncio.TimeoutError:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "page_type": config.page_type.value,
            "status": "timeout",
            "elapsed_seconds": round(time.time() - started, 2),
        }
    except Exception as exc:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "page_type": config.page_type.value,
            "status": "failed",
            "elapsed_seconds": round(time.time() - started, 2),
            "error": str(exc)[:300],
        }
    finally:
        await scraper.close()


async def run_validation(companies: List[str], rounds: int, timeout_per_company: int) -> Dict[str, Any]:
    report: Dict[str, Any] = {
        "generated_at": datetime.now().isoformat(),
        "rounds": rounds,
        "companies": companies,
        "round_results": [],
        "company_summary": {},
    }

    for round_index in range(1, rounds + 1):
        round_started = time.time()
        results = []
        for company_id in companies:
            result = await validate_company(company_id, timeout_per_company)
            result["round"] = round_index
            results.append(result)
            await asyncio.sleep(1)

        report["round_results"].append(
            {
                "round": round_index,
                "elapsed_seconds": round(time.time() - round_started, 2),
                "results": results,
            }
        )

    for company_id in companies:
        company_rounds = [
            r
            for round_result in report["round_results"]
            for r in round_result["results"]
            if r["company_id"] == company_id
        ]
        ok_rounds = [r for r in company_rounds if r["status"] == "ok"]
        quality_rates = [r["required_field_completeness_rate"] for r in ok_rounds if r.get("required_field_completeness_rate") is not None]
        detail_rates = [r["detail_success_rate"] for r in ok_rounds if r.get("detail_success_rate") is not None]
        report["company_summary"][company_id] = {
            "rounds_total": len(company_rounds),
            "ok_rounds": len(ok_rounds),
            "all_rounds_ok": len(ok_rounds) == len(company_rounds) and len(company_rounds) > 0,
            "avg_required_field_completeness_rate": round(sum(quality_rates) / len(quality_rates), 4) if quality_rates else None,
            "avg_detail_success_rate": round(sum(detail_rates) / len(detail_rates), 4) if detail_rates else None,
            "stable_candidate": (
                len(ok_rounds) == len(company_rounds)
                and len(company_rounds) >= 3
                and quality_rates
                and min(quality_rates) >= 0.95
                and detail_rates
                and min(detail_rates) >= 0.85
            ),
        }

    return report


def main() -> None:
    parser = argparse.ArgumentParser(description="Run company stability validation rounds")
    parser.add_argument("--companies", required=True, help="Comma-separated company ids")
    parser.add_argument("--rounds", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=DEFAULT_TIMEOUT_PER_COMPANY)
    parser.add_argument("--out", required=True, help="Output JSON path")
    args = parser.parse_args()

    companies = [item.strip() for item in args.companies.split(",") if item.strip()]
    report = asyncio.run(run_validation(companies, args.rounds, args.timeout))

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(str(out_path))


if __name__ == "__main__":
    main()

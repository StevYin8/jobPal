"""Job application URL and record health checks.

The service marks jobs inactive when their external detail/apply URL is known
bad or the record itself is materially incomplete, so public search never
returns broken or low-quality listings.
"""
from __future__ import annotations

import asyncio
import re
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional

import httpx
from loguru import logger
from sqlalchemy import and_, asc, desc, func, or_
from sqlalchemy.orm import Session

from app.models.job import Job


INVALID_TEXT_PATTERNS = (
    "职位已失效",
    "该职位已失效",
    "职位不存在",
    "岗位已失效",
    "岗位不存在",
    "职位已下线",
    "职位已关闭",
    "职位已结束",
    "job is no longer available",
    "position is no longer available",
    "job not found",
    "position not found",
)

SOFT_404_TEXT_PATTERNS = (
    "http error 404",
    "404 not found",
    "找不到",
    "页面不存在",
    "not found",
)


@dataclass
class LinkCheckResult:
    job_id: int
    status: str
    reason: str
    url: Optional[str] = None
    http_status: Optional[int] = None
    final_url: Optional[str] = None

    @property
    def is_invalid(self) -> bool:
        return self.status == "invalid"


class JobLinkHealthService:
    """Validate stored job records and hide invalid jobs from search."""

    DEFAULT_LIMIT = 100
    DEFAULT_CONCURRENCY = 8
    DEFAULT_STALE_HOURS = 24
    REQUEST_TIMEOUT_SECONDS = 12
    MAX_RESPONSE_BYTES = 500_000
    MIN_TITLE_LENGTH = 2
    MIN_COMPANY_LENGTH = 2
    MIN_JD_LENGTH = 20
    MIN_CITY_LENGTH = 2

    @classmethod
    def get_stats(cls, db: Session) -> Dict[str, Any]:
        rows = db.query(Job.link_check_status, func.count(Job.id)).group_by(Job.link_check_status).all()
        by_status = {(status or "unchecked"): count for status, count in rows}
        inactive_link_count = db.query(func.count(Job.id)).filter(
            Job.is_active == False,
            Job.inactive_reason.in_(("link_invalid", "link_check_invalid")),
        ).scalar() or 0
        latest_checked_at = db.query(func.max(Job.link_checked_at)).scalar()
        unchecked_count = db.query(func.count(Job.id)).filter(
            or_(Job.link_check_status.is_(None), Job.link_check_status == "unchecked")
        ).scalar() or 0
        stale_cutoff = datetime.utcnow() - timedelta(hours=cls.DEFAULT_STALE_HOURS)
        stale_count = db.query(func.count(Job.id)).filter(
            Job.is_active == True,
            or_(Job.link_checked_at.is_(None), Job.link_checked_at < stale_cutoff),
        ).scalar() or 0
        return {
            "by_status": by_status,
            "inactive_link_count": inactive_link_count,
            "unchecked_count": unchecked_count,
            "stale_active_count": stale_count,
            "latest_checked_at": latest_checked_at.isoformat() if latest_checked_at else None,
        }

    @classmethod
    async def check_jobs(
        cls,
        db: Session,
        *,
        limit: int = DEFAULT_LIMIT,
        concurrency: int = DEFAULT_CONCURRENCY,
        stale_hours: int = DEFAULT_STALE_HOURS,
        include_recent: bool = False,
        source: Optional[str] = None,
        company: Optional[str] = None,
        only_active: bool = True,
    ) -> Dict[str, Any]:
        jobs = cls._select_jobs_for_check(
            db,
            limit=limit,
            stale_hours=stale_hours,
            include_recent=include_recent,
            source=source,
            company=company,
            only_active=only_active,
        )
        return await cls._check_selected_jobs(db, jobs, concurrency=concurrency)

    @classmethod
    async def check_job_by_id(cls, db: Session, job_id: int) -> LinkCheckResult:
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            raise ValueError(f"Job not found: {job_id}")
        summary = await cls._check_selected_jobs(db, [job], concurrency=1)
        result = summary["results"][0]
        return LinkCheckResult(**result)

    @classmethod
    def mark_job_invalid(cls, db: Session, job: Job, reason: str, status: str = "invalid") -> None:
        now = datetime.utcnow()
        job.is_active = False
        job.inactive_reason = cls._inactive_reason_from_check_reason(reason)
        job.link_check_status = status
        job.link_check_reason = reason[:255]
        job.link_checked_at = now
        job.updated_at = now
        db.commit()

    @classmethod
    def _select_jobs_for_check(
        cls,
        db: Session,
        *,
        limit: int,
        stale_hours: int,
        include_recent: bool,
        source: Optional[str],
        company: Optional[str],
        only_active: bool,
    ) -> List[Job]:
        query = db.query(Job)
        if only_active:
            query = query.filter(Job.is_active == True)
        if source:
            query = query.filter(Job.source == source)
        if company:
            query = query.filter(Job.company == company)
        query = query.filter(or_(Job.application_url.isnot(None), Job.url.isnot(None)))
        if not include_recent:
            cutoff = datetime.utcnow() - timedelta(hours=stale_hours)
            query = query.filter(or_(Job.link_checked_at.is_(None), Job.link_checked_at < cutoff))
        return (
            query
            .order_by(asc(Job.link_checked_at.isnot(None)), asc(Job.link_checked_at), desc(Job.updated_at))
            .limit(limit)
            .all()
        )

    @classmethod
    async def _check_selected_jobs(cls, db: Session, jobs: List[Job], *, concurrency: int) -> Dict[str, Any]:
        if not jobs:
            return {"checked": 0, "ok": 0, "invalid": 0, "error": 0, "results": []}

        job_payloads = [
            {
                "id": job.id,
                "title": job.title,
                "company": job.company,
                "city": job.city,
                "company_address": job.company_address,
                "description": job.description,
                "job_requirements": job.job_requirements,
                "job_responsibilities": job.job_responsibilities,
                "url": job.application_url or job.url,
            }
            for job in jobs
        ]
        semaphore = asyncio.Semaphore(max(1, concurrency))

        async with httpx.AsyncClient(
            timeout=httpx.Timeout(cls.REQUEST_TIMEOUT_SECONDS),
            follow_redirects=True,
            headers={
                "User-Agent": (
                    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                    "AppleWebKit/537.36 (KHTML, like Gecko) "
                    "Chrome/125.0 Safari/537.36"
                )
            },
        ) as client:
            tasks = [cls._check_one(client, semaphore, payload) for payload in job_payloads]
            results = await asyncio.gather(*tasks)

        now = datetime.utcnow()
        jobs_by_id = {job.id: job for job in jobs}
        counters = {"checked": len(results), "ok": 0, "invalid": 0, "error": 0}
        for result in results:
            job = jobs_by_id.get(result.job_id)
            if not job:
                continue
            counters[result.status] = counters.get(result.status, 0) + 1
            job.link_check_status = result.status
            job.link_check_reason = result.reason[:255]
            job.link_checked_at = now
            if result.is_invalid:
                job.is_active = False
                job.inactive_reason = cls._inactive_reason_from_check_reason(result.reason)
            elif result.status == "ok":
                job.inactive_reason = None if job.is_active else job.inactive_reason
            job.updated_at = now

        db.commit()
        result_payloads = [result.__dict__ for result in results]
        logger.info("Job link health checked: {}", {**counters, "sample": result_payloads[:5]})
        return {**counters, "results": result_payloads}

    @classmethod
    async def _check_one(
        cls,
        client: httpx.AsyncClient,
        semaphore: asyncio.Semaphore,
        payload: Dict[str, Any],
    ) -> LinkCheckResult:
        async with semaphore:
            job_id = int(payload["id"])
            url = payload.get("url")
            structural_reason = cls._check_record_structure(payload)
            if structural_reason:
                return LinkCheckResult(job_id, "invalid", structural_reason, url=url)
            if not url:
                return LinkCheckResult(job_id, "invalid", "missing_url", url=url)
            try:
                response = await client.get(url)
                status_code = response.status_code
                final_url = str(response.url)
                if status_code in (404, 410):
                    return LinkCheckResult(job_id, "invalid", f"http_{status_code}", url, status_code, final_url)
                if status_code >= 500:
                    return LinkCheckResult(job_id, "error", f"http_{status_code}", url, status_code, final_url)
                if status_code >= 400:
                    return LinkCheckResult(job_id, "invalid", f"http_{status_code}", url, status_code, final_url)

                text = response.text[: cls.MAX_RESPONSE_BYTES]
                normalized_text = cls._normalize_text(text)
                matched_invalid = cls._match_any(normalized_text, INVALID_TEXT_PATTERNS)
                if matched_invalid:
                    return LinkCheckResult(job_id, "invalid", f"text:{matched_invalid}", url, status_code, final_url)
                matched_404 = cls._match_any(normalized_text, SOFT_404_TEXT_PATTERNS)
                if matched_404 and not cls._looks_like_job_page(normalized_text, payload):
                    return LinkCheckResult(job_id, "invalid", f"soft_404:{matched_404}", url, status_code, final_url)
                if cls._is_probably_wrong_detail_page(normalized_text, payload):
                    return LinkCheckResult(job_id, "invalid", "detail_mismatch", url, status_code, final_url)
                return LinkCheckResult(job_id, "ok", "reachable", url, status_code, final_url)
            except (httpx.TimeoutException, httpx.ConnectError, httpx.NetworkError) as exc:
                return LinkCheckResult(job_id, "error", exc.__class__.__name__, url=url)
            except Exception as exc:
                logger.warning("Unexpected link check failure for job {}: {}", job_id, exc)
                return LinkCheckResult(job_id, "error", exc.__class__.__name__, url=url)

    @staticmethod
    def _normalize_text(text: str) -> str:
        text = re.sub(r"<script\b[^<]*(?:(?!</script>)<[^<]*)*</script>", " ", text, flags=re.I)
        text = re.sub(r"<style\b[^<]*(?:(?!</style>)<[^<]*)*</style>", " ", text, flags=re.I)
        text = re.sub(r"<[^>]+>", " ", text)
        text = re.sub(r"\s+", " ", text)
        return text.lower()

    @classmethod
    def _check_record_structure(cls, payload: Dict[str, Any]) -> Optional[str]:
        title = str(payload.get("title") or "").strip()
        if len(title) < cls.MIN_TITLE_LENGTH:
            return "missing_title"

        company = str(payload.get("company") or "").strip()
        if len(company) < cls.MIN_COMPANY_LENGTH:
            return "missing_company"

        if not cls._has_location(payload):
            return "missing_location"

        jd_text = cls._combined_jd_text(payload)
        if len(jd_text) < cls.MIN_JD_LENGTH:
            return f"jd_too_short_lt_{cls.MIN_JD_LENGTH}"

        url = str(payload.get("url") or "").strip()
        if not re.match(r"^https?://", url, flags=re.I):
            return "invalid_url_format"

        if cls._looks_like_placeholder(title) or cls._looks_like_placeholder(company):
            return "placeholder_fields"

        return None

    @classmethod
    def _has_location(cls, payload: Dict[str, Any]) -> bool:
        city_value = payload.get("city")
        if isinstance(city_value, list):
            city_text = " ".join(str(item).strip() for item in city_value if item)
        else:
            city_text = str(city_value or "").strip()
        address = str(payload.get("company_address") or "").strip()
        return len(city_text) >= cls.MIN_CITY_LENGTH or len(address) >= cls.MIN_CITY_LENGTH

    @staticmethod
    def _combined_jd_text(payload: Dict[str, Any]) -> str:
        parts = [
            str(payload.get("description") or "").strip(),
            str(payload.get("job_requirements") or "").strip(),
            str(payload.get("job_responsibilities") or "").strip(),
        ]
        return " ".join(part for part in parts if part).strip()

    @staticmethod
    def _looks_like_placeholder(value: str) -> bool:
        normalized = value.strip().lower()
        return normalized in {"n/a", "na", "null", "none", "-", "--", "unknown", "待补充", "暂无"}

    @staticmethod
    def _inactive_reason_from_check_reason(reason: str) -> str:
        if reason.startswith("missing_") or reason.startswith("jd_too_short") or reason in {"invalid_url_format", "placeholder_fields"}:
            return "record_invalid"
        return "link_invalid"

    @staticmethod
    def _match_any(text: str, patterns: tuple[str, ...]) -> Optional[str]:
        for pattern in patterns:
            if pattern.lower() in text:
                return pattern
        return None

    @classmethod
    def _looks_like_job_page(cls, text: str, payload: Dict[str, Any]) -> bool:
        title = str(payload.get("title") or "").strip().lower()
        company = str(payload.get("company") or "").strip().lower()
        title_tokens = cls._significant_tokens(title)
        title_hit = bool(title and title in text) or sum(1 for token in title_tokens if token in text) >= min(2, len(title_tokens))
        company_hit = bool(company and company in text)
        job_words_hit = any(word in text for word in ("岗位职责", "职位描述", "任职要求", "job description", "apply"))
        return title_hit or (company_hit and job_words_hit)

    @classmethod
    def _is_probably_wrong_detail_page(cls, text: str, payload: Dict[str, Any]) -> bool:
        title = str(payload.get("title") or "").strip().lower()
        if not title or len(title) < 6:
            return False
        if cls._looks_like_job_page(text, payload):
            return False
        generic_job_site = any(word in text for word in ("社会招聘", "校园招聘", "职位列表", "jobs", "careers"))
        missing_detail_words = not any(word in text for word in ("岗位职责", "职位描述", "任职要求", "job description"))
        return generic_job_site and missing_detail_words

    @staticmethod
    def _significant_tokens(text: str) -> List[str]:
        tokens = re.split(r"[\s,/|()（）:：\-]+", text)
        return [token for token in tokens if len(token) >= 3]

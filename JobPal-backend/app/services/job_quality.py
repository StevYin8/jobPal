"""Shared quality gates for scraped public jobs."""
from __future__ import annotations

import json
from typing import Any, Dict
from urllib.parse import urlparse

from sqlalchemy import String, and_, cast, func, or_

from app.models.job import Job


JD_MIN_LENGTH = 20
UNKNOWN_COMPANY_NAMES = {
    "",
    "unknown",
    "unknown company",
    "n/a",
    "na",
    "none",
    "null",
    "tbd",
    "待确认",
    "公司待确认",
    "公司未显示",
    "未填写",
    "未知",
    "未知公司",
    "未知企业",
    "外企",
    "某公司",
    "某大厂",
    "未透露公司",
    "保密公司",
}


def _clean_text(value: Any) -> str:
    return str(value or "").strip()


def _has_text(value: Any) -> bool:
    return bool(_clean_text(value))


def is_unknown_company(value: Any) -> bool:
    text = _clean_text(value)
    if not text:
        return True
    normalized = text.lower()
    if normalized in UNKNOWN_COMPANY_NAMES:
        return True
    return text.startswith((
        "未知公司",
        "未知企业",
        "未知 -",
        "未知-",
        "外企-",
        "某公司",
        "某大厂",
    )) or normalized.startswith("unknown")


def known_company_filter():
    """SQLAlchemy filter excluding placeholder company names."""
    company_text = func.trim(func.coalesce(Job.company, ""))
    company_lower = func.lower(company_text)
    return and_(
        company_text != "",
        ~company_lower.in_(tuple(UNKNOWN_COMPANY_NAMES)),
        ~Job.company.ilike("未知公司%"),
        ~Job.company.ilike("未知企业%"),
        ~Job.company.ilike("未知 -%"),
        ~Job.company.ilike("未知-%"),
        ~Job.company.ilike("外企-%"),
        ~Job.company.ilike("某公司%"),
        ~Job.company.ilike("某大厂%"),
        ~Job.company.ilike("unknown%"),
    )


def _city_has_value(value: Any) -> bool:
    if value is None:
        return False
    if isinstance(value, str):
        text = value.strip()
        if not text:
            return False
        if text.startswith("[") or text.startswith("{"):
            try:
                return _city_has_value(json.loads(text))
            except (TypeError, json.JSONDecodeError):
                return True
        return True
    if isinstance(value, (list, tuple, set)):
        return any(_city_has_value(item) for item in value)
    return _has_text(value)


def _is_real_url(value: Any) -> bool:
    url = _clean_text(value)
    if not url:
        return False
    parsed = urlparse(url)
    return parsed.scheme in {"http", "https"} and bool(parsed.netloc)


def job_payload_quality_flags(payload: Dict[str, Any]) -> Dict[str, bool]:
    """Return the five required public-job completeness flags."""
    description = _clean_text(payload.get("description"))
    company = payload.get("company")
    return {
        "title": _has_text(payload.get("title")),
        "company": _has_text(company) and not is_unknown_company(company),
        "url": _is_real_url(payload.get("url")),
        "location": _city_has_value(payload.get("city")) or _has_text(payload.get("company_address")),
        "description": len(description) > JD_MIN_LENGTH,
    }


def is_complete_job_payload(payload: Dict[str, Any]) -> bool:
    return all(job_payload_quality_flags(payload).values())


def job_payload_quality_reason(payload: Dict[str, Any]) -> str:
    labels = {
        "title": "missing_title",
        "company": "missing_company",
        "url": "missing_real_url",
        "location": "missing_city_or_address",
        "description": f"description_length_lte_{JD_MIN_LENGTH}",
    }
    flags = job_payload_quality_flags(payload)
    return ",".join(labels[key] for key, passed in flags.items() if not passed)


def complete_job_filter():
    """SQLAlchemy filter matching the same five public-job requirements."""
    city_text = func.trim(cast(Job.city, String))
    address_text = func.trim(func.coalesce(Job.company_address, ""))
    return and_(
        func.trim(func.coalesce(Job.title, "")) != "",
        known_company_filter(),
        or_(Job.url.ilike("http://%"), Job.url.ilike("https://%")),
        or_(
            and_(
                Job.city.isnot(None),
                city_text != "",
                city_text != "[]",
                city_text != "null",
                city_text != '""',
            ),
            address_text != "",
        ),
        func.length(func.trim(func.coalesce(Job.description, ""))) > JD_MIN_LENGTH,
    )

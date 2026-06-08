import pytest

from app.services.job_link_health_service import JobLinkHealthService


def test_link_health_detects_expired_job_text():
    text = JobLinkHealthService._normalize_text("<main>该职位已失效</main>")

    assert JobLinkHealthService._match_any(text, ("该职位已失效",)) == "该职位已失效"


def test_link_health_accepts_page_with_title_match():
    payload = {"title": "Manager, Corporate Real Estate", "company": "KPMG"}
    text = JobLinkHealthService._normalize_text(
        "<h1>Manager, Corporate Real Estate</h1><section>Job Description</section>"
    )

    assert JobLinkHealthService._looks_like_job_page(text, payload)


def test_link_health_rejects_missing_location():
    payload = {
        "title": "后端开发工程师",
        "company": "JobPal",
        "city": None,
        "company_address": "",
        "description": "负责后端服务开发与维护，参与系统设计和性能优化。",
        "job_requirements": "",
        "job_responsibilities": "",
        "url": "https://example.com/job/1",
    }

    assert JobLinkHealthService._check_record_structure(payload) == "missing_location"


def test_link_health_rejects_short_jd():
    payload = {
        "title": "后端开发工程师",
        "company": "JobPal",
        "city": ["上海"],
        "company_address": "",
        "description": "太短了",
        "job_requirements": "",
        "job_responsibilities": "",
        "url": "https://example.com/job/1",
    }

    assert JobLinkHealthService._check_record_structure(payload) == "jd_too_short_lt_20"


@pytest.mark.parametrize(
    "text",
    [
        "<main>社会招聘 职位列表 搜索岗位</main>",
        "<main>Careers Jobs Search</main>",
    ],
)
def test_link_health_flags_generic_career_page_without_detail(text):
    payload = {"title": "Manager, Corporate Real Estate", "company": "KPMG"}
    normalized = JobLinkHealthService._normalize_text(text)

    assert JobLinkHealthService._is_probably_wrong_detail_page(normalized, payload)

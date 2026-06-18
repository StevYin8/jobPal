from app.services.scraper.base import JobItem
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper, CompanyConfig


def test_clean_job_text_fields_coerces_scalar_metadata_to_string():
    scraper = CompanyCareerScraper(
        config=CompanyConfig(company_id="huawei", company_name="华为", career_url="https://example.com")
    )
    job = JobItem(
        title="AI Engineer",
        company="华为",
        url="https://example.com/job/1",
        source="官网",
        experience_required=3,
        education_required=4,
        source_id=12345,
    )

    cleaned = scraper._clean_job_text_fields(job)

    assert cleaned.experience_required == "3"
    assert cleaned.education_required == "4"
    assert cleaned.source_id == "12345"


def test_clean_job_text_fields_truncates_unusually_long_requirements():
    scraper = CompanyCareerScraper(
        config=CompanyConfig(company_id="dji", company_name="大疆", career_url="https://example.com")
    )
    job = JobItem(
        title="算法工程师",
        company="大疆",
        url="https://example.com/job/2",
        source="官网",
        source_id="dji-2",
        job_requirements="<p>" + ("任职要求" * 2_000) + "</p>",
    )

    cleaned = scraper._clean_job_text_fields(job)

    assert len(cleaned.job_requirements) == 8_000
    assert "<p>" not in cleaned.job_requirements

from bs4 import BeautifulSoup

from app.services.scraper.adaptive_selectors import (
    extract_adaptive_field,
    find_job_like_cards,
)
from app.services.scraper.sources.company_career_scraper import (
    CompanyCareerScraper,
    CompanyConfig,
    FieldSelector,
)


def test_find_job_like_cards_from_changed_dom():
    soup = BeautifulSoup(
        """
        <main>
          <div class="top-nav">首页 社会招聘 校园招聘</div>
          <section class="opening-row" data-position-id="42">
            <span class="role-name">后端开发工程师</span>
            <span>上海市</span>
            <span>本科</span>
            <a href="/jobs/42">查看</a>
          </section>
          <section class="opening-row" data-position-id="43">
            <span class="role-name">AI 平台工程师</span>
            <span>北京市</span>
            <span>3年以上</span>
          </section>
        </main>
        """,
        "html.parser",
    )

    cards = find_job_like_cards(soup)

    assert len(cards) == 2
    assert extract_adaptive_field(cards[0], "title") == "后端开发工程师"
    assert extract_adaptive_field(cards[0], "city") == "上海市"
    assert extract_adaptive_field(cards[0], "url") == "/jobs/42"


def test_company_scraper_uses_adaptive_item_fallback_only_when_enabled():
    config = CompanyConfig(
        company_id="demo",
        company_name="Demo",
        career_url="https://example.com/careers",
        job_item_selector=".old-card",
        list_fields={
            "title": FieldSelector(".old-title"),
            "url": FieldSelector("a", attribute="href"),
        },
        adaptive_selectors_enabled=True,
    )
    scraper = CompanyCareerScraper(config)
    soup = BeautifulSoup(
        """
        <div class="opening-row" data-job-id="abc">
          <a href="/job/abc"><span class="role-name">推荐算法工程师</span></a>
          <span>深圳市</span>
          <span>5年以上</span>
        </div>
        """,
        "html.parser",
    )

    jobs = scraper._parse_job_list(soup)

    assert len(jobs) == 1
    assert jobs[0].title == "推荐算法工程师"
    assert jobs[0].city == "深圳市"
    assert jobs[0].url == "https://example.com/job/abc"
    assert jobs[0].experience_required == "5年以上"


def test_company_scraper_keeps_adaptive_fallback_disabled_by_default():
    config = CompanyConfig(
        company_id="demo",
        company_name="Demo",
        career_url="https://example.com/careers",
        job_item_selector=".old-card",
        list_fields={"title": FieldSelector(".old-title")},
    )
    scraper = CompanyCareerScraper(config)
    soup = BeautifulSoup(
        """
        <div class="opening-row" data-job-id="abc">
          <span class="role-name">推荐算法工程师</span>
          <span>深圳市</span>
        </div>
        """,
        "html.parser",
    )

    assert scraper._parse_job_list(soup) == []

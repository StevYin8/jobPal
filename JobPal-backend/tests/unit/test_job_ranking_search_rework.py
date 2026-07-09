from datetime import datetime

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base
from app.models.job import Job
from app.services.job_ranking_service import JobRankingService
from app.services.job_service import JobService


service = JobRankingService()


def make_job(**overrides):
    base = {
        "title": "后端工程师",
        "company": "默认公司",
        "city": ["上海"],
        "description": "负责后端服务开发",
        "skills": ["python", "backend"],
        "tags": ["后端"],
        "source": "boss",
        "url": "https://example.com/job/1",
        "is_remote": False,
        "experience_required": "3-5年",
        "job_type": "full-time",
    }
    base.update(overrides)
    return Job(**base)


def test_analyze_query_detects_company_role_city_mixed_intent():
    query_info = service._analyze_query("小红书 产品经理 上海")

    assert query_info["query_type"] == "mixed_query"
    assert "小红书" in query_info["company_canonicals"]
    assert "产品经理" in query_info["role_canonicals"]
    assert "上海" in query_info["city_terms"]


def test_company_query_prioritizes_company_match_over_description_noise():
    query_info = service._analyze_query("字节")

    company_hit = make_job(company="字节跳动", title="后端工程师")
    desc_noise = make_job(
        company="某创业公司",
        title="运营经理",
        description="负责字节生态合作，和抖音渠道协同推进",
        skills=["运营"],
        tags=["运营"],
    )

    score_company = service._calculate_relevance(company_hit, "字节", query_info)
    score_noise = service._calculate_relevance(desc_noise, "字节", query_info)

    assert score_company > score_noise
    assert score_company >= 70


def test_role_query_prioritizes_title_match_over_description_match():
    query_info = service._analyze_query("产品经理")

    title_hit = make_job(company="小红书", title="高级产品经理", skills=["产品"], tags=["产品经理"])
    desc_only = make_job(
        company="腾讯",
        title="Java工程师",
        description="需要与产品经理密切合作，推进需求上线",
        skills=["java"],
        tags=["后端"],
    )

    score_title = service._calculate_relevance(title_hit, "产品经理", query_info)
    score_desc = service._calculate_relevance(desc_only, "产品经理", query_info)

    assert score_title > score_desc
    assert score_title >= 70


def test_mixed_query_prioritizes_company_and_role_double_match():
    query_info = service._analyze_query("腾讯 后端")

    both_hit = make_job(company="腾讯", title="高级后端工程师", skills=["go", "backend"], tags=["后端"])
    company_only = make_job(company="腾讯", title="产品经理", skills=["产品"], tags=["产品经理"])
    role_only = make_job(company="阿里云", title="后端开发工程师", skills=["java", "backend"], tags=["后端"])

    both_score, _, _, _ = service._calculate_job_score(both_hit, "腾讯 后端", query_info, {}, [])
    company_score, _, _, _ = service._calculate_job_score(company_only, "腾讯 后端", query_info, {}, [])
    role_score, _, _, _ = service._calculate_job_score(role_only, "腾讯 后端", query_info, {}, [])

    assert both_score > company_score
    assert both_score > role_score


def test_city_priority_handles_list_city_values():
    job = make_job(city=["北京市，上海市"])

    assert service._calculate_city_priority(job, ["北京"]) == service.CITY_PRIORITY_EXACT


def test_company_alias_dji_can_match_dajiang():
    query_info = service._analyze_query("dji")
    job = make_job(company="大疆创新", title="嵌入式工程师", skills=["c++"], tags=["嵌入式"])

    assert service._match_company(job, query_info) in {"alias", "canonical", "exact"}


def test_company_filter_participates_in_recall(monkeypatch):
    captured_terms = []

    monkeypatch.setattr(
        "app.services.job_ranking_service.JobService.get_search_suggestions",
        lambda *args, **kwargs: [],
    )
    monkeypatch.setattr(
        "app.services.job_ranking_service.JobService.suggest_corrections",
        lambda *args, **kwargs: [],
    )

    def fake_recall_jobs(**kwargs):
        captured_terms.append(kwargs["search_term"])
        return []

    monkeypatch.setattr(service, "_recall_jobs", fake_recall_jobs)
    monkeypatch.setattr(service, "_get_zero_result_fallback_jobs", lambda *args, **kwargs: [])

    result = service.search_and_rank(db=None, company="蚂蚁集团", days=30)

    assert result["total"] == 0
    assert captured_terms[0] == "蚂蚁集团"


def test_empty_initial_search_uses_recent_feed_fast_path(monkeypatch):
    calls = []

    def fail_recall_jobs(**_kwargs):
        raise AssertionError("empty initial search should not enter smart recall")

    def fake_recent_feed(**kwargs):
        calls.append(kwargs)
        return {
            "total": 12,
            "page": kwargs["page"],
            "page_size": kwargs["page_size"],
            "items": [{"id": 1, "title": "产品经理", "company": "JobPal", "source": "test", "url": "https://example.com/job/1"}],
            "has_more_in_city": False,
            "other_city_count": 0,
            "suggestions": [],
            "corrected_query": None,
            "fallback_reason": None,
            "query_info": kwargs["query_info"],
        }

    monkeypatch.setattr(service, "_recall_jobs", fail_recall_jobs)
    monkeypatch.setattr(service, "_recent_jobs_feed", fake_recent_feed)

    result = service.search_and_rank(db=object(), days=30, page=1, page_size=20)

    assert result["total"] == 12
    assert calls
    assert calls[0]["days"] == 30
    assert calls[0]["page_size"] == 20


def test_recent_feed_item_does_not_include_long_detail_fields():
    job = make_job(
        id=1,
        description="这是一个很长的职位描述" * 20,
        company_intro="公司简介" * 20,
        job_requirements="岗位要求" * 20,
        job_responsibilities="岗位职责" * 20,
    )

    item = service._recent_feed_item_to_dict(job)

    assert item["id"] == 1
    assert item["title"] == "后端工程师"
    assert "description" not in item
    assert "company_intro" not in item
    assert "job_requirements" not in item
    assert "job_responsibilities" not in item


def test_empty_initial_search_recent_feed_executes_against_database():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    db = Session()
    try:
        db.add(Job(
            id=1,
            title="高级产品经理",
            company="小红书",
            source="boss",
            url="https://example.com/jobs/recent-feed-1",
            url_hash=JobService.generate_url_hash("https://example.com/jobs/recent-feed-1"),
            city=["上海"],
            description="负责搜索策略、推荐系统和增长实验落地，和研发团队一起提升用户找工作的效率。",
            skills=["sql", "abtest"],
            tags=["产品经理"],
            view_count=12,
            apply_count=3,
            is_active=True,
            pub_date=datetime.utcnow(),
            search_quality_score=92,
        ))
        db.add(Job(
            id=2,
            title="后端工程师",
            company="腾讯",
            source="boss",
            url="https://example.com/jobs/recent-feed-2",
            url_hash=JobService.generate_url_hash("https://example.com/jobs/recent-feed-2"),
            city=["深圳"],
            description="负责高并发服务端系统开发、接口稳定性治理和业务核心链路性能优化。",
            skills=["go", "mysql"],
            tags=["后端"],
            view_count=10,
            apply_count=2,
            is_active=True,
            pub_date=datetime.utcnow(),
            search_quality_score=80,
        ))
        db.commit()

        result = service.search_and_rank(db=db, days=30, page=1, page_size=20)

        assert result["total"] == 2
        assert result["items"][0]["id"] == 1
        assert result["items"][0]["company"] == "小红书"
        assert "description" not in result["items"][0]

        first_page = service.search_and_rank(db=db, days=30, page=1, page_size=1, include_total=False)
        second_page = service.search_and_rank(db=db, days=30, page=2, page_size=1, include_total=False)

        assert first_page["total"] == 2
        assert [item["id"] for item in first_page["items"]] == [1]
        assert second_page["total"] == 2
        assert [item["id"] for item in second_page["items"]] == [2]
    finally:
        db.close()

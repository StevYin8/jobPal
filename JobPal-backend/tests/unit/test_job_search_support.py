from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app.database import Base
from app.models.job import Job
from app.services.job_service import JobService


def _make_session():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    return Session()


def _seed_jobs(db):
    db.add_all([
        Job(
            id=1,
            title="高级产品经理",
            company="小红书",
            source="boss",
            url="https://example.com/jobs/1",
            url_hash=JobService.generate_url_hash("https://example.com/jobs/1"),
            city=["上海"],
            description="负责搜索策略与推荐系统优化",
            skills=["sql", "abtest"],
            tags=["产品经理"],
            view_count=12,
            apply_count=3,
            is_active=True,
        ),
        Job(
            id=2,
            title="后端工程师",
            company="腾讯",
            source="boss",
            url="https://example.com/jobs/2",
            url_hash=JobService.generate_url_hash("https://example.com/jobs/2"),
            city=["深圳"],
            description="负责高并发服务端系统开发",
            skills=["go", "mysql"],
            tags=["后端"],
            view_count=20,
            apply_count=5,
            is_active=True,
        ),
    ])
    db.commit()


def test_enrich_search_fields_builds_structured_fields():
    payload = JobService.enrich_search_fields({
        "title": "高级 产品经理",
        "company": "小红书",
        "city": ["上海"],
        "description": "负责搜索体验优化",
        "tags": ["产品经理"],
        "skills": ["sql"],
    })

    assert payload["title_normalized"] == "高级 产品经理"
    assert payload["company_normalized"] == "小红书"
    assert "搜索体验优化" in payload["search_text"]
    assert payload["search_quality_score"] > 0


def test_suggest_corrections_and_suggestions_work():
    db = _make_session()
    _seed_jobs(db)
    JobService.backfill_search_fields(db)

    corrections = JobService.suggest_corrections(db, "小红暑")
    assert corrections

    suggestions = JobService.get_search_suggestions(db, "小红")
    texts = [item["text"] for item in suggestions]
    assert any("小红书" in t for t in texts)


def test_search_query_logs_can_be_written():
    class FakeDB:
        def __init__(self):
            self.obj = None

        def add(self, obj):
            self.obj = obj

        def commit(self):
            pass

        def refresh(self, obj):
            obj.id = 1

    db = FakeDB()

    log = JobService.log_search_query(
        db=db,
        query="小红书 产品经理",
        normalized_query="小红书 产品经理",
        corrected_query=None,
        query_type="mixed_query",
        city="上海",
        result_count=8,
        suggestion_count=3,
        zero_result=False,
        used_fallback=False,
        latency_ms=18,
    )

    assert log.id == 1
    assert log.query == "小红书 产品经理"


def test_backfill_search_fields_updates_existing_jobs():
    db = _make_session()
    _seed_jobs(db)

    stats = JobService.backfill_search_fields(db, batch_size=1)
    assert stats["updated"] >= 2

    job = db.query(Job).filter(Job.company == "腾讯").first()
    assert job.title_normalized is not None
    assert job.company_normalized == "腾讯"
    assert job.search_text is not None
    assert job.search_quality_score > 0

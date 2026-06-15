import os
import sys
from datetime import datetime

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models.agent import AgentFeedback, AgentMemory  # noqa: E402
from app.models.job import Job  # noqa: E402
from app.models.user import User  # noqa: E402
from app.services.agent.recommendation_service import RecommendationService  # noqa: E402
from app.services.agent.user_model_service import CareerUserModelService  # noqa: E402


def make_session():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine)()


def make_user(db):
    user = User(
        id=1,
        provider="phone",
        provider_user_id="13800000000",
        phone="13800000000",
        job_intention="AI Agent 产品经理",
        job_intention_detail='{"position":"AI Agent 产品经理","work_cities":["杭州"],"salary_min":25,"salary_max":45}',
        career_profile_data='{"headline":"AI 产品经理","skills":["产品","RAG","LLM"]}',
    )
    db.add(user)
    db.commit()
    return user


def make_job(db, job_id, title, company="测试公司", city=None, skills=None, salary_max=40000):
    job = Job(
        id=job_id,
        title=title,
        company=company,
        city=city or ["杭州"],
        salary_min=25000,
        salary_max=salary_max,
        salary_raw="25-40k",
        description=f"负责 {title}，需要 RAG、LLM、产品规划、跨团队沟通。",
        skills=skills or ["RAG", "LLM", "产品"],
        tags=["AI"],
        source="test",
        url=f"https://example.com/jobs/{job_id}",
        url_hash=f"hash-{job_id}",
        is_active=True,
        search_quality_score=80,
        pub_date=datetime.utcnow(),
    )
    db.add(job)
    db.commit()
    return job


def test_user_model_includes_table_memories_and_negative_feedback():
    db = make_session()
    user = make_user(db)
    db.add(AgentMemory(
        memory_id="mem_1",
        user_id=user.id,
        memory_type="preference",
        key="job_preference",
        value="不要再推荐外包岗位",
        confidence=0.95,
        priority="high",
        visibility="user_visible",
        source="test",
        status="active",
        created_at=datetime.utcnow(),
        updated_at=datetime.utcnow(),
    ))
    db.add(AgentFeedback(user_id=user.id, event_type="not_interested", reason="salary_low"))
    db.commit()

    model = CareerUserModelService(db).build(user)

    assert "AI Agent 产品经理" in model["target_roles"]
    assert "杭州" in model["target_cities"]
    labels = [item["label"] for item in model["negative_preferences"]]
    assert any("外包" in label for label in labels)
    assert any("薪资" in label for label in labels)


def test_recommendations_include_reasons_risks_and_next_actions():
    db = make_session()
    user = make_user(db)
    make_job(db, 10, "AI Agent 产品经理")
    make_job(db, 11, "驻场外包产品经理", salary_max=18000)

    result = RecommendationService(db).recommend_jobs(user, limit=2)

    assert result["recommendations"]
    first = result["recommendations"][0]
    assert first["job"]["title"]
    assert first["reasons"]
    assert first["next_actions"]
    assert "user_model" in result


def test_not_interested_feedback_excludes_recent_negative_job():
    db = make_session()
    user = make_user(db)
    make_job(db, 20, "AI Agent 产品经理")
    service = RecommendationService(db)
    service.record_feedback(user, event_type="not_interested", job_id=20, reason="irrelevant")

    result = service.recommend_jobs(user, limit=5)

    assert all(item["job"]["id"] != 20 for item in result["recommendations"])


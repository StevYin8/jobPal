import os
import sys
from datetime import datetime, timedelta

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)

from app.database import Base  # noqa: E402
from app.models.agent import AgentFeedback, AgentMemoryEvent, AgentTask  # noqa: E402
from app.models.tool_calling import AiGeneratedArtifact, AiToolCall  # noqa: E402
from app.models.user import User  # noqa: E402
from app.models.user_sync import UserInterview, UserJob, UserResume  # noqa: E402
from app.services.agent.memory_eval_service import MemoryEvalService  # noqa: E402
from app.services.agent.tool_calling.builtin_tools import ReflectionWriteTool  # noqa: E402
from app.services.agent.tool_calling.schemas import ToolExecutionContext  # noqa: E402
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
        job_intention="AI Agent 工程师",
        job_intention_detail='{"position":"AI Agent 工程师","work_cities":["上海"]}',
    )
    db.add(user)
    db.commit()
    return user


def test_user_model_exposes_explicit_workflow_state_for_written_assessment():
    db = make_session()
    user = make_user(db)
    now = datetime.utcnow()
    db.add(UserJob(
        id=1,
        user_id=user.id,
        client_id="job_1",
        company_name="JobPal",
        position="AI Agent 工程师",
        status="applied",
        client_created_at=now,
        client_updated_at=now,
    ))
    db.add(UserResume(
        user_id=user.id,
        client_id="resume_1",
        name="默认简历",
        is_default=True,
        client_created_at=now,
        client_updated_at=now,
        last_updated=now,
    ))
    db.add(UserInterview(
        id=1,
        user_id=user.id,
        client_id="interview_1",
        job_client_id="job_1",
        company_name="JobPal",
        job_title="AI Agent 工程师",
        interview_type="ability",
        custom_type_name="在线笔试",
        interview_date=now + timedelta(days=1),
        status="scheduled",
        result="none",
        client_created_at=now,
        client_updated_at=now,
    ))
    db.commit()

    model = CareerUserModelService(db).build(user)

    assert model["workflow_state"]["state"] == "written_test_pending"
    assert model["workflow_state"]["label"] == "待笔试"
    assert model["workflow_state"]["next_gate"] == "prepare_written_assessment"


def test_reflection_write_persists_event_and_followup_task_without_long_term_memory():
    db = make_session()
    user = make_user(db)
    context = ToolExecutionContext(user=user, db=db, conversation_id="conv_1", session_id="session_1")

    result = ReflectionWriteTool().execute(
        {
            "topic": "面试后",
            "facts": "今天完成了 JobPal AI Agent 工程师面试，项目追问答得一般，需要复盘。",
        },
        context,
    )

    assert "已生成并保存" in result["summary"]
    assert db.query(AgentMemoryEvent).filter_by(user_id=user.id, event_type="reflection_written").count() == 1
    task = db.query(AgentTask).filter_by(user_id=user.id, task_type="reflection").first()
    assert task is not None
    assert "落实复盘动作" in task.title
    assert result["result"]["reflection"]["next_task"]["task_id"] == task.task_id


def test_memory_eval_reports_agent_maturity_metrics():
    db = make_session()
    user = make_user(db)
    now = datetime.utcnow()
    db.add_all([
        AgentFeedback(user_id=user.id, event_type="job_saved", job_id=10),
        AgentFeedback(user_id=user.id, event_type="not_interested", job_id=11, reason="outsourcing"),
        AiToolCall(
            id="call_optimize",
            user_id=user.id,
            tool_name="resume.optimize_suggestions",
            tool_version="1.0.0",
            arguments={},
            status="SUCCEEDED",
            requires_approval=False,
            created_at=now,
        ),
        AiToolCall(
            id="call_version",
            user_id=user.id,
            tool_name="resume.version_create",
            tool_version="1.0.0",
            arguments={},
            status="SUCCEEDED",
            requires_approval=True,
            created_at=now,
        ),
        AiGeneratedArtifact(
            id="artifact_resume",
            user_id=user.id,
            artifact_type="resume_version",
            title="AI Agent 简历版本",
            status="draft",
            payload={"content": "optimized"},
            created_at=now,
            updated_at=now,
        ),
        UserJob(
            id=2,
            user_id=user.id,
            client_id="job_2",
            company_name="JobPal",
            position="AI Agent 工程师",
            status="applied",
            client_created_at=now,
            client_updated_at=now,
        ),
        AgentMemoryEvent(
            event_id="event_reflection",
            user_id=user.id,
            event_type="reflection_written",
            subject_type="reflection",
            source="test",
            text="已复盘",
            payload_json={"topic": "投递后"},
            importance=0.78,
            occurred_at=now,
            created_at=now,
        ),
    ])
    db.commit()

    service = MemoryEvalService(db)

    recommendation = service._recommendation_adoption_probe(user)
    resume = service._resume_improvement_probe(user)
    reflection = service._reflection_coverage_probe(user)
    permission = service._permission_gate_probe(user)

    assert recommendation["adoption_rate"] == 0.5
    assert resume["adoption_rate"] == 1.0
    assert reflection["coverage_rate"] == 1.0
    assert permission["accuracy"] == 1.0


def test_memory_eval_runs_longmemeval_style_benchmark():
    db = make_session()
    user = make_user(db)

    result = MemoryEvalService(db).run(user)
    longmem = result["longmemeval_cases"]

    assert longmem["tested"] >= 4
    assert longmem["session_recall_at_5"] is not None
    assert longmem["answerability_at_5"] is not None
    assert longmem["abstention_accuracy"] is not None
    assert longmem["knowledge_update_accuracy"] is not None
    assert "longmemeval_session_recall_at_5" in result["metrics"]
    assert any(item["question_type"] == "knowledge-update" for item in longmem["results"])

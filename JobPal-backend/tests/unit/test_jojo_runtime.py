"""Offline contract/fault tests for the backend-only Jojo execution path."""
import importlib.util
import json
import os
import sys
from datetime import datetime, timedelta
from pathlib import Path

import pytest
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from app.database import Base
from app.models import User, AgentRun, AgentRunEvent, AiToolCall, AiToolApproval, AiGeneratedArtifact
from app.models.ai_usage import AILog, AIUsageMonthly
from app.schemas.agent_runtime import CreateRun, RunDecision, RunMutation, SupplyInput, Steering, ResolveApproval
from app.services.agent.runtime.context import SourceResolver
from app.services.agent.runtime.loop import AgentLoop
from app.services.agent.runtime.model import MeteredModel
from app.services.agent.runtime.state import RunError, RunStore, digest
from app.services.agent.runtime.verifiers import verify_candidate
from app.services.agent.runtime.worker import RunWorker

ORIGINAL = "\n".join([
    "# 张三的简历",
    "负责Python后端开发和关系数据库设计，使用自动化测试保障业务接口稳定性。",
    "项目：求职管理平台，负责岗位检索、简历解析与任务状态的持久化设计。",
    "技能：Python、SQL、FastAPI，能够根据日志排查接口错误并维护测试。",
])
CANDIDATE = "\n".join([ORIGINAL.splitlines()[0], *reversed(ORIGINAL.splitlines()[1:])])


class FakeSources:
    changed = False

    def resolve(self, user, refs):
        if not refs.get("resume_id"):
            raise RunError("MISSING_INPUT", "请选择简历", 422)
        return {"resume_text": ORIGINAL, "jd_text": "后端工程师，需要Python和SQL以及可靠的业务开发经验。",
                "resume_id": refs["resume_id"], "resume_hash": digest(ORIGINAL), "job_id": None}

    def unchanged(self, user, run):
        return not self.changed

    def validate_locked(self, user, run):
        return not self.changed


class FakeClient:
    def __init__(self, content=CANDIDATE):
        self.content, self.calls = content, 0

    def call_chat(self, **kwargs):
        self.calls += 1
        system = kwargs["messages"][0]["content"]
        if "你是有界" in system:
            data = {"decision_type": "call_tool", "tool": {"name": "resume.draft", "version": "1.0.0", "arguments": {}}}
        else:
            data = {"title": "后端岗位版本", "content": self.content,
                    "claims": [{"text": line, "source_quote": line if line in ORIGINAL else ""} for line in self.content.splitlines()],
                    "changes": ["把技能和项目置于优先位置"]}
        return json.dumps(data, ensure_ascii=False), {"input_tokens": 100, "output_tokens": 120}


@pytest.fixture
def setup():
    engine = create_engine("sqlite://", poolclass=StaticPool, connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    sessions = sessionmaker(bind=engine)
    db = sessions()
    for user_id in (1, 2):
        db.add(User(id=user_id, provider="phone", provider_user_id="test-" + str(user_id)))
    db.commit()
    yield db, sessions
    db.close()
    engine.dispose()


def create(db, key="request-1", refs=True):
    return RunStore(db).create(1, CreateRun(client_request_id=key, conversation_id="conv-1",
        goal={"instruction": "针对岗位优化，预览后确认保存"}, input_refs={"resume_id": "resume-1"} if refs else {}))


def advance(db, sessions, run, sources=None, client=None, decisions=None):
    claim = RunWorker(sessions).claim()
    assert claim and claim[0] == run.id
    loop = AgentLoop(db, run.id, claim[1], resolver=sources or FakeSources(), client=client or FakeClient(), decisions=decisions)
    for _ in range(35):
        db.expire_all()
        run = RunStore(db).get(run.id)
        if run.status not in {"RUNNING", "VERIFYING"}:
            break
        loop.advance()
    db.expire_all()
    return RunStore(db).get(run.id)


def approve(db, run, decision="approve", key="approve-1"):
    waiting = run.waiting_json
    payload = ResolveApproval(request_id=key, expected_version=run.state_version, decision=decision, preview_hash=waiting["preview_hash"])
    return RunStore(db).approve(1, run.id, waiting["approval_id"], payload)


def test_full_task_verifies_exact_approved_body_and_metering(setup):
    db, sessions = setup
    client = FakeClient()
    run = advance(db, sessions, create(db), client=client)
    assert run.status == "WAITING_APPROVAL"
    assert "diff" in run.waiting_json
    candidate_id = run.waiting_json["candidate_id"]
    event_payloads = json.dumps([e.payload_json for e in db.query(AgentRunEvent).all()], ensure_ascii=False)
    assert ORIGINAL not in event_payloads and CANDIDATE not in event_payloads
    run = advance(db, sessions, approve(db, run), client=client)
    assert run.status == "COMPLETED"
    assert run.verification_json["verdict"] == "PASS"
    artifact = db.query(AiGeneratedArtifact).filter_by(id=candidate_id).one()
    assert artifact.status == "saved" and artifact.payload["content"] == CANDIDATE
    assert client.calls == 2  # No hidden generation during save or completion.
    assert db.query(AILog).count() == 2
    assert db.query(AIUsageMonthly).one().total_calls == 2
    assert db.query(AiToolCall).filter_by(run_id=run.id, tool_version="2.0.0", status="SUCCEEDED").count() == 1


def test_idempotent_create_and_conflicting_payload(setup):
    db, _ = setup
    run = create(db)
    assert create(db).id == run.id
    with pytest.raises(RunError, match="同一请求"):
        RunStore(db).create(1, CreateRun(client_request_id="request-1", conversation_id="other", goal={"instruction": "不同任务"}))
    assert db.query(AgentRun).count() == 1


def test_one_active_run_per_user(setup):
    db, _ = setup
    create(db)
    with pytest.raises(RunError) as exc:
        create(db, "request-2")
    assert exc.value.code == "ACTIVE_RUN_EXISTS"


def test_user_scope_and_terminal_immutability(setup):
    db, _ = setup
    run = create(db)
    with pytest.raises(RunError) as exc:
        RunStore(db).get(run.id, 2)
    assert exc.value.status == 404
    mutation = RunMutation(request_id="cancel-1", expected_version=run.state_version)
    RunStore(db).cancel(1, run.id, mutation)
    assert RunStore(db).cancel(1, run.id, mutation).status == "CANCELLED"
    with pytest.raises(RunError) as exc:
        RunStore(db).steer(1, run.id, Steering(request_id="steer-1", expected_version=run.state_version, instruction="再修改"))
    assert exc.value.code == "RUN_TERMINAL"


def test_missing_material_waits_and_resumes_same_run(setup):
    db, sessions = setup
    run = advance(db, sessions, create(db, refs=False))
    assert run.status == "WAITING_INPUT"
    run_id = run.id
    run = RunStore(db).inputs(1, run.id, SupplyInput(request_id="input-1", expected_version=run.state_version,
        waiting_id=run.waiting_json["id"], input_refs={"resume_id": "resume-1"}))
    run = advance(db, sessions, run)
    assert run.id == run_id and run.status == "WAITING_APPROVAL"


def test_unknown_fact_requires_explicit_candidate_scoped_confirmation(setup):
    db, sessions = setup
    client = FakeClient(CANDIDATE + "\n管理了20人的团队并提升营收300%。")
    run = advance(db, sessions, create(db), client=client)
    assert run.status == "WAITING_INPUT" and run.waiting_json["kind"] == "claims"
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 0
    waiting = dict(run.waiting_json)
    with pytest.raises(RunError):
        RunStore(db).inputs(1, run.id, SupplyInput(request_id="bad", expected_version=run.state_version,
            waiting_id=waiting["id"], candidate_id="other", confirmed_claim_ids=waiting["claim_ids"]))
    db.rollback()
    run = RunStore(db).get(run.id)
    run = RunStore(db).inputs(1, run.id, SupplyInput(request_id="confirm", expected_version=run.state_version,
        waiting_id=waiting["id"], candidate_id=waiting["candidate_id"], confirmed_claim_ids=waiting["claim_ids"]))
    assert advance(db, sessions, run, client=client).status == "WAITING_APPROVAL"


def test_heading_cannot_hide_an_unsupported_claim():
    result = verify_candidate({"resume_text": ORIGINAL}, {"content": CANDIDATE + "\n# 世界500强技术总监", "claims": []})
    assert result["verdict"] == "INCONCLUSIVE"
    assert any("总监" in gap["text"] for gap in result["gaps"])


@pytest.mark.parametrize("decision", ["reject", "approve"])
def test_duplicate_approval_does_not_requeue_or_duplicate_save(setup, decision):
    db, sessions = setup
    run = advance(db, sessions, create(db))
    waiting = dict(run.waiting_json)
    payload = ResolveApproval(request_id="approve-1", expected_version=run.state_version, decision=decision, preview_hash=waiting["preview_hash"])
    store = RunStore(db)
    run = store.approve(1, run.id, waiting["approval_id"], payload)
    if decision == "approve":
        run = advance(db, sessions, run)
        assert run.status == "COMPLETED"
    else:
        assert run.status == "CANCELLED"
    assert store.approve(1, run.id, waiting["approval_id"], payload).status == run.status
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == (decision == "approve")


def test_approval_expiry_never_saves(setup):
    db, sessions = setup
    run = advance(db, sessions, create(db))
    approval = db.query(AiToolApproval).filter_by(id=run.waiting_json["approval_id"]).one()
    approval.expires_at = datetime.utcnow() - timedelta(seconds=1)
    db.commit()
    run = approve(db, run)
    assert run.status == "WAITING_INPUT" and run.reason_code == "APPROVAL_EXPIRED"
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 0


def test_material_changes_after_approval_invalidate_preview(setup):
    db, sessions = setup
    sources = FakeSources()
    run = approve(db, advance(db, sessions, create(db), sources=sources))
    sources.changed = True
    run = advance(db, sessions, run, sources=sources)
    assert run.status == "WAITING_INPUT" and run.reason_code == "PREVIEW_EXPIRED"
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 0


def test_steering_fences_prior_worker_and_approval(setup):
    db, sessions = setup
    run = advance(db, sessions, create(db))
    approval_id = run.waiting_json["approval_id"]
    old_epoch = run.control_epoch
    run = RunStore(db).steer(1, run.id, Steering(request_id="steer", expected_version=run.state_version, instruction="只调整结构"))
    assert run.status == "RUNNING" and run.control_epoch == old_epoch + 1
    assert db.query(AiToolApproval).filter_by(id=approval_id).one().status == "EXPIRED"
    assert not run.checkpoint_json


def test_crash_after_save_commit_recovers_without_second_write(setup):
    db, sessions = setup
    run = approve(db, advance(db, sessions, create(db)))
    claim = RunWorker(sessions).claim()
    loop = AgentLoop(db, run.id, claim[1], resolver=FakeSources(), client=FakeClient())
    loop.advance()  # Save transaction committed; worker dies before final verification.
    run = RunStore(db).get(run.id)
    assert run.phase == "saved" and run.status == "VERIFYING"
    run.lease_expires_at = datetime.utcnow() - timedelta(seconds=1)
    db.commit()
    run = advance(db, sessions, run)
    assert run.status == "COMPLETED"
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 1


def test_expired_lease_cannot_submit_tool_or_completion(setup):
    db, sessions = setup
    run = create(db)
    first = RunWorker(sessions).claim()
    run = RunStore(db).get(run.id)
    run.lease_expires_at = datetime.utcnow() - timedelta(seconds=1)
    db.commit()
    second = RunWorker(sessions).claim()
    assert second[1] != first[1]
    loop = AgentLoop(db, run.id, first[1], resolver=FakeSources(), client=FakeClient())
    loop.advance()
    assert db.query(AiToolCall).count() == 0
    assert RunStore(db).get(run.id).lease_token == second[1]


def test_repeated_no_progress_and_decision_budget_stop(setup):
    db, sessions = setup
    class Repeat:
        def decide(self, context, tools):
            return RunDecision(decision_type="request_verification")
    run = advance(db, sessions, create(db), decisions=Repeat())
    assert run.status == "FAILED" and run.reason_code == "NO_PROGRESS"


def test_budget_rejects_model_before_network_call(setup):
    db, sessions = setup
    run = create(db)
    claim = RunWorker(sessions).claim()
    run = RunStore(db).get(run.id)
    run.budget_json = {**run.budget_json, "model_calls": 0}
    db.commit()
    client = FakeClient()
    with pytest.raises(RunError) as exc:
        MeteredModel(db, run.id, claim[1], client).call("test", {})
    assert exc.value.code == "BUDGET_EXHAUSTED" and client.calls == 0


def test_model_unknown_usage_is_reserved_and_not_retried(setup):
    db, sessions = setup
    class LostClient:
        def call_chat(self, **kwargs):
            raise TimeoutError("response lost")
    run = advance(db, sessions, create(db), client=LostClient())
    assert run.status == "FAILED" and run.reason_code == "MODEL_RESULT_UNKNOWN"
    assert next(iter(run.usage_json["calls"].values()))["status"] == "UNKNOWN"
    assert db.query(AILog).count() == 0


def test_settlement_replay_is_exactly_once(setup):
    db, sessions = setup
    run = create(db)
    claim = RunWorker(sessions).claim()
    model = MeteredModel(db, run.id, claim[1], FakeClient())
    model.call("test", {})
    run = RunStore(db).get(run.id)
    call_id = next(iter(run.usage_json["calls"]))
    model._settle(call_id, {"input_tokens": 100, "output_tokens": 120}, run.release_manifest["model"])
    assert db.query(AILog).count() == 1 and db.query(AIUsageMonthly).one().total_calls == 1


def test_events_are_ordered_and_request_version_conflicts(setup):
    db, sessions = setup
    run = create(db)
    old_version = run.state_version
    run = advance(db, sessions, run)
    with pytest.raises(RunError) as exc:
        RunStore(db).cancel(1, run.id, RunMutation(request_id="old", expected_version=old_version))
    assert exc.value.code == "VERSION_CONFLICT"
    events = RunStore(db).events(run, 0)
    assert [e["seq"] for e in events] == list(range(1, run.last_event_seq + 1))
    assert [e["seq"] for e in RunStore(db).events(run, events[2]["seq"])] == list(range(4, run.last_event_seq + 1))


def test_source_resolver_never_uses_another_users_resume(setup):
    db, _ = setup
    from app.models.user_sync import UserResume
    now = datetime.utcnow()
    db.add(UserResume(user_id=2, client_id="private", name="other", client_created_at=now, client_updated_at=now))
    db.commit()
    with pytest.raises(RunError) as exc:
        SourceResolver(db).resolve(db.query(User).filter_by(id=1).one(), {"resume_id": "private"})
    assert exc.value.code == "MISSING_INPUT"


def test_migration_upgrade_and_downgrade_on_disposable_database():
    from alembic.migration import MigrationContext
    from alembic.operations import Operations
    engine = create_engine("sqlite://")
    spec = importlib.util.spec_from_file_location("runtime_migration", ROOT / "alembic/versions/20261113_000001_jojo_durable_runs.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    with engine.begin() as connection:
        for table in ("users", "ai_tool_calls", "ai_generated_artifacts"):
            connection.execute(text("CREATE TABLE " + table + " (id VARCHAR(80) PRIMARY KEY)"))
        module.op = Operations(MigrationContext.configure(connection))
        module.upgrade()
        assert "agent_runs" in inspect(connection).get_table_names()
        assert "operation_id" in {c["name"] for c in inspect(connection).get_columns("ai_tool_calls")}
        module.downgrade()
        assert "agent_runs" not in inspect(connection).get_table_names()
        assert {c["name"] for c in inspect(connection).get_columns("ai_tool_calls")} == {"id"}


def test_worker_executes_without_http_connection(tmp_path):
    engine = create_engine("sqlite:///" + str(tmp_path / "runs.db"), connect_args={"check_same_thread": False})
    Base.metadata.create_all(engine)
    sessions = sessionmaker(bind=engine)
    with sessions() as db:
        db.add(User(id=1, provider="phone", provider_user_id="worker-test"))
        db.commit()
        run_id = create(db).id
    worker = RunWorker(sessions, loop_factory=lambda db, run_id, token: AgentLoop(db, run_id, token, resolver=FakeSources(), client=FakeClient()))
    assert worker.run_once()
    with sessions() as db:
        run = RunStore(db).get(run_id)
        assert run.status == "WAITING_APPROVAL" and run.lease_token is None
    engine.dispose()


def test_http_api_auth_scope_idempotency_events_and_download(setup, monkeypatch):
    from fastapi import FastAPI
    from fastapi.testclient import TestClient
    from app.api.routes import jojo_runs, jojo_tools
    from app.api.routes.auth import create_access_token
    from app.database import get_db
    from app.config import get_settings
    db, sessions = setup
    app = FastAPI()
    app.include_router(jojo_runs.router, prefix="/api")
    app.include_router(jojo_tools.router, prefix="/api")
    def dependency():
        with sessions() as session:
            yield session
    app.dependency_overrides[get_db] = dependency
    monkeypatch.setattr(get_settings(), "jojo_runs_enabled", True)
    # SSE uses fresh sessions after the request's authorization transaction.
    monkeypatch.setattr(jojo_runs, "SessionLocal", sessions)
    client = TestClient(app)
    headers = {"Authorization": "Bearer " + create_access_token(1, "test-1")}
    other_headers = {"Authorization": "Bearer " + create_access_token(2, "test-2")}
    body = {"client_request_id": "http-1", "conversation_id": "conv-http",
            "goal": {"instruction": "请优化并预览保存"}, "input_refs": {"resume_id": "resume-1"}}
    assert client.post("/api/jojo/runs", json=body, headers={"X-User-Id": "device-1"}).status_code == 401
    response = client.post("/api/jojo/runs", json=body, headers=headers)
    assert response.status_code == 202
    run_id = response.json()["data"]["run_id"]
    assert client.post("/api/jojo/runs", json=body, headers=headers).json()["data"]["run_id"] == run_id
    assert client.get("/api/jojo/runs/" + run_id, headers=other_headers).status_code == 404
    assert len(client.get("/api/jojo/runs", headers=headers).json()["data"]["runs"]) == 1
    run = advance(db, sessions, RunStore(db).get(run_id))
    waiting = run.waiting_json
    assert client.get("/api/jojo/artifacts", headers=headers).json()["data"]["artifacts"] == []
    assert client.post("/api/jojo/tool-calls/" + waiting["tool_call_id"] + "/execute", headers=headers).status_code == 409
    assert client.post("/api/jojo/tool-calls/" + waiting["tool_call_id"] + "/approve", json={"approved": True}, headers=headers).status_code == 409
    response = client.post("/api/jojo/runs/" + run_id + "/approvals/" + waiting["approval_id"],
                           json={"request_id": "http-approval", "expected_version": run.state_version,
                                 "decision": "approve", "preview_hash": waiting["preview_hash"]}, headers=headers)
    assert response.status_code == 200
    run = advance(db, sessions, RunStore(db).get(run_id))
    assert run.status == "COMPLETED"
    page = client.get("/api/jojo/runs/" + run_id + "/events", headers=headers).json()["data"]
    assert not page["has_more"] and page["next_seq"] == run.last_event_seq
    stream = client.get("/api/jojo/runs/" + run_id + "/events?stream=true", headers=headers)
    assert "event: artifact.saved" in stream.text
    artifact_id = run.checkpoint_json["saved_id"]
    download = client.get("/api/jojo/artifacts/" + artifact_id + "/download", headers=headers)
    assert download.status_code == 200 and download.text == CANDIDATE
    assert client.get("/api/jojo/artifacts/" + artifact_id + "/download", headers=other_headers).status_code == 404
    monkeypatch.setattr(get_settings(), "jojo_runs_enabled", False)
    assert client.post("/api/jojo/runs", json={**body, "client_request_id": "new"}, headers=headers).status_code == 503
    assert client.get("/api/jojo/runs/" + run_id, headers=headers).status_code == 200


def test_legacy_missing_content_cannot_save_original_and_replay_is_safe(setup):
    from app.services.agent.tool_calling.builtin_tools import build_default_registry
    from app.services.agent.tool_calling.router import ToolRouter
    from app.services.agent.tool_calling.tracing import ToolTraceStore
    from app.services.agent.tool_calling.schemas import ToolExecutionContext
    db, _ = setup
    user = db.query(User).filter_by(id=1).one()
    router = ToolRouter(build_default_registry(), trace_store=ToolTraceStore(db))
    context = ToolExecutionContext(user=user, db=db, agent_context={"resumes": [{"content": ORIGINAL}]})
    pending = router.create_tool_call(context, {"tool_name": "resume.version_create", "arguments": {"title": "missing"}})
    router.approve_tool_call(pending.tool_call_id, True)
    result = router.execute_tool_call(context, pending.tool_call_id)
    assert result.status.value == "FAILED" and db.query(AiGeneratedArtifact).count() == 0
    pending = router.create_tool_call(context, {"tool_name": "resume.version_create", "arguments": {"title": "valid", "content": CANDIDATE}})
    router.approve_tool_call(pending.tool_call_id, True)
    result = router.execute_tool_call(context, pending.tool_call_id)
    assert result.status.value == "SUCCEEDED"
    router.execute_tool_call(context, pending.tool_call_id)
    assert db.query(AiGeneratedArtifact).count() == 1
    assert router.approve_tool_call(pending.tool_call_id, False) is None


def test_save_failure_rolls_back_candidate_call_and_event_together(setup, monkeypatch):
    db, sessions = setup
    run = approve(db, advance(db, sessions, create(db)))
    claim = RunWorker(sessions).claim()
    loop = AgentLoop(db, run.id, claim[1], resolver=FakeSources(), client=FakeClient())
    original_commit = db.commit
    def fail_commit():
        raise RuntimeError("injected failure before transaction commit")
    monkeypatch.setattr(db, "commit", fail_commit)
    with pytest.raises(RuntimeError):
        loop.tools.commit_save()
    db.rollback()
    monkeypatch.setattr(db, "commit", original_commit)
    artifact = db.query(AiGeneratedArtifact).filter_by(run_id=run.id).one()
    assert artifact.status == "review_ready" and artifact.operation_id is None
    assert db.query(AgentRunEvent).filter_by(run_id=run.id, event_type="artifact.saved").count() == 0
    loop.advance()
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 1


def test_expired_lease_without_replacement_cannot_act(setup):
    db, sessions = setup
    run = create(db)
    claim = RunWorker(sessions).claim()
    run = RunStore(db).get(run.id)
    run.lease_expires_at = datetime.utcnow() - timedelta(seconds=1)
    db.commit()
    loop = AgentLoop(db, run.id, claim[1], resolver=FakeSources(), client=FakeClient())
    loop.advance()
    assert not RunStore(db).get(run.id).source_manifest
    assert not RunWorker(sessions).heartbeat(run.id, claim[1])


def test_wait_expiry_is_checked_without_sweeper(setup):
    db, sessions = setup
    run = advance(db, sessions, create(db, refs=False))
    waiting = dict(run.waiting_json)
    run.waiting_json = {**waiting, "expires_at": (datetime.utcnow() - timedelta(seconds=1)).isoformat()}
    db.commit()
    run = RunStore(db).inputs(1, run.id, SupplyInput(request_id="late", expected_version=run.state_version,
        waiting_id=waiting["id"], input_refs={"resume_id": "resume-1"}))
    assert run.status == "CANCELLED" and run.reason_code == "INPUT_EXPIRED"


@pytest.mark.parametrize("tokens", [(100, 120), (0, 0)])
def test_operator_reconciliation_releases_unknown_reservation_once(setup, tokens):
    from app.services.agent.runtime.model import reconcile_usage
    db, sessions = setup
    class LostClient:
        def call_chat(self, **kwargs):
            raise TimeoutError("response lost")
    run = advance(db, sessions, create(db), client=LostClient())
    call_id = next(iter(run.usage_json["calls"]))
    reconcile_usage(db, run.id, call_id, *tokens, reference="verified-provider-record")
    reconcile_usage(db, run.id, call_id, *tokens, reference="verified-provider-record")
    expected = int(sum(tokens) > 0)
    assert db.query(AILog).count() == expected
    assert db.query(AIUsageMonthly).count() == expected
    db.expire_all()
    run = RunStore(db).get(run.id)
    assert run.usage_json["calls"][call_id]["status"] == ("SUCCEEDED" if expected else "NOT_EXECUTED")
    events = [event.payload_json for event in db.query(AgentRunEvent).filter_by(run_id=run.id).all()]
    assert any("reconciliation_reference_hash" in event for event in events)
    assert "verified-provider-record" not in json.dumps(events)


def test_candidate_tampering_invalidates_approval(setup):
    db, sessions = setup
    run = approve(db, advance(db, sessions, create(db)))
    artifact = db.query(AiGeneratedArtifact).filter_by(id=run.waiting_json["candidate_id"]).one()
    artifact.payload = {**artifact.payload, "content": artifact.payload["content"] + "\n未经批准的变更"}
    db.commit()
    run = advance(db, sessions, run)
    assert run.status == "WAITING_INPUT"
    assert db.query(AiGeneratedArtifact).filter_by(status="saved").count() == 0


def test_unique_active_slot_is_released_only_at_terminal(setup):
    from sqlalchemy.exc import IntegrityError
    db, _ = setup
    run = create(db)
    db.add(AgentRun(id="duplicate", user_id=1, active_user_id=1, task_id="duplicate-task", conversation_id="other",
                    client_request_id="other", request_hash="x", task_type=run.task_type, goal_json={}, budget_json={}, release_manifest={}))
    with pytest.raises(IntegrityError):
        db.commit()
    db.rollback()
    run = RunStore(db).get(run.id)
    RunStore(db).cancel(1, run.id, RunMutation(request_id="cancel", expected_version=run.state_version))
    assert create(db, key="next-goal").id != run.id

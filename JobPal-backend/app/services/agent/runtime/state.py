"""State authority and idempotent user mutations for durable runs."""
import hashlib
import json
from datetime import datetime, timedelta
from sqlalchemy.exc import IntegrityError

from app.config import get_settings
from app.models.agent import AgentTask
from app.models.agent_runtime import AgentRun, AgentRunEvent
from app.models.tool_calling import AiGeneratedArtifact, AiToolApproval, AiToolCall
from app.models.user import User
from app.services.agent.tool_calling.tracing import new_id

TERMINAL = {"COMPLETED", "FAILED", "CANCELLED"}
READY = {"CREATED", "RUNNING", "VERIFYING", "RECONCILING", "CANCEL_REQUESTED"}
TRANSITIONS = {
    "CREATED": {"RUNNING", "CANCELLED", "FAILED"},
    "RUNNING": {"RUNNING", "WAITING_INPUT", "WAITING_APPROVAL", "VERIFYING", "FAILED", "CANCEL_REQUESTED"},
    "WAITING_INPUT": {"RUNNING", "CANCELLED", "FAILED"},
    "WAITING_APPROVAL": {"RUNNING", "WAITING_INPUT", "CANCELLED", "FAILED"},
    "VERIFYING": {"RUNNING", "COMPLETED", "WAITING_INPUT", "FAILED", "CANCEL_REQUESTED"},
    "RECONCILING": {"RUNNING", "VERIFYING", "CANCELLED", "FAILED"},
    "CANCEL_REQUESTED": {"CANCELLED", "RECONCILING", "FAILED"},
}


def digest(value):
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True, default=str).encode()).hexdigest()


class RunError(Exception):
    def __init__(self, code, message, status=409):
        self.code, self.message, self.status = code, message, status
        super().__init__(message)


class RunStore:
    def __init__(self, db):
        self.db = db

    def get(self, run_id, user_id=None, lock=False):
        query = self.db.query(AgentRun).filter(AgentRun.id == run_id)
        if user_id is not None:
            query = query.filter(AgentRun.user_id == user_id)
        if lock:
            query = query.populate_existing().with_for_update()
        run = query.first()
        if not run:
            raise RunError("RUN_NOT_FOUND", "任务不存在", 404)
        return run

    def event(self, run, event_type, payload=None, request_id=None, request_hash=None):
        run.last_event_seq += 1
        run.state_version += 1
        run.updated_at = datetime.utcnow()
        self.db.add(AgentRunEvent(
            id=new_id("re"), run_id=run.id, seq=run.last_event_seq,
            event_type=event_type, payload_json=payload or {},
            request_id=request_id, request_hash=request_hash,
        ))

    def transition(self, run, status, reason=None):
        if status not in TRANSITIONS.get(run.status, set()):
            raise RunError("INVALID_TRANSITION", "任务状态不允许此操作")
        run.status, run.reason_code = status, reason
        if status in TERMINAL:
            run.active_user_id = None
            run.finished_at = datetime.utcnow()
            run.waiting_json = None
            self.release(run)
            task = self.db.query(AgentTask).filter_by(task_id=run.task_id, user_id=run.user_id).first()
            if task:
                task.status = "done" if status == "COMPLETED" else "archived"
        self.event(run, "run.status_changed", {"status": status, "reason_code": reason})

    def release(self, run):
        run.lease_owner = run.lease_token = run.lease_expires_at = None

    def waiting(self, run, reason, question, kind="input", extra=None):
        run.waiting_json = {
            "id": new_id("wait"), "kind": kind, "question": question,
            "expires_at": (datetime.utcnow() + timedelta(days=get_settings().jojo_run_wait_days)).isoformat(),
            **(extra or {}),
        }
        self.transition(run, "WAITING_INPUT", reason)
        self.release(run)

    def create(self, user_id, payload):
        data = payload.model_dump()
        request_hash = digest(data)
        self.db.query(User).filter_by(id=user_id).with_for_update().one()
        existing = self.db.query(AgentRun).filter_by(user_id=user_id, client_request_id=payload.client_request_id).first()
        if existing:
            if existing.request_hash != request_hash:
                raise RunError("IDEMPOTENCY_CONFLICT", "同一请求标识不能用于不同目标")
            self.db.commit()
            return existing
        active = self.db.query(AgentRun).filter(AgentRun.user_id == user_id, AgentRun.status.notin_(TERMINAL)).first()
        if active:
            raise RunError("ACTIVE_RUN_EXISTS", "请先继续或结束当前任务：" + active.id, 429)
        settings = get_settings()
        run_id, task_id = new_id("run"), new_id("task")
        run = AgentRun(
            id=run_id, task_id=task_id, user_id=user_id, active_user_id=user_id,
            conversation_id=payload.conversation_id, client_request_id=payload.client_request_id,
            request_hash=request_hash, task_type=payload.task_type, goal_json=payload.goal.model_dump(),
            input_refs=payload.input_refs.model_dump(exclude_none=True),
            status="CREATED", phase="materials", state_version=0, plan_version=1,
            control_epoch=0, last_event_seq=0,
            plan_json=["核对材料", "生成候选", "核对事实", "预览批准", "保存与验收"],
            facts_json={}, checkpoint_json={}, artifact_refs=[], source_manifest={}, usage_json={},
            budget_json={"decisions": settings.jojo_run_max_decisions, "tools": settings.jojo_run_max_tools,
                         "model_calls": settings.jojo_run_max_model_calls, "tokens": settings.jojo_run_max_tokens,
                         "cost": settings.jojo_run_max_cost, "active_seconds": settings.jojo_run_active_seconds},
            release_manifest={"runtime": "1.0.0", "decision_schema": "1", "context": "1", "verifier": "1",
                              "model": settings.ai_model_name,
                              "tools": {"resume.parse": "1.0.0", "resume.draft": "1.0.0", "resume.version_create": "2.0.0"}},
        )
        self.db.add(run)
        self.db.add(AgentTask(task_id=task_id, user_id=user_id, task_type=payload.task_type,
                              title="针对目标岗位优化简历", status="open", source="jojo_runtime"))
        try:
            self.db.flush()
            self.event(run, "run.created", {"task_type": run.task_type})
            self.db.commit()
        except IntegrityError:
            self.db.rollback()
            existing = self.db.query(AgentRun).filter_by(user_id=user_id, client_request_id=payload.client_request_id).first()
            if existing and existing.request_hash == request_hash:
                return existing
            if existing:
                raise RunError("IDEMPOTENCY_CONFLICT", "同一请求标识不能用于不同目标")
            if self.db.query(AgentRun).filter_by(active_user_id=user_id).first():
                raise RunError("ACTIVE_RUN_EXISTS", "请先继续或结束当前任务", 429)
            raise
        return run

    def mutation(self, user_id, run_id, payload, action, callback):
        run = self.get(run_id, user_id, lock=True)
        request_hash = digest({"action": action, "body": payload.model_dump()})
        previous = self.db.query(AgentRunEvent).filter_by(run_id=run_id, request_id=payload.request_id).first()
        if previous:
            if previous.request_hash != request_hash:
                raise RunError("IDEMPOTENCY_CONFLICT", "同一请求标识的内容发生变化")
            self.db.commit()
            return run
        if run.status in TERMINAL:
            raise RunError("RUN_TERMINAL", "任务已经结束，请创建后续任务")
        if run.state_version != payload.expected_version:
            raise RunError("VERSION_CONFLICT", "任务已更新，请重新读取状态")
        callback(run)
        self.event(run, action, request_id=payload.request_id, request_hash=request_hash)
        self.db.commit()
        return run

    def invalidate_approval(self, run):
        waiting = run.waiting_json or {}
        approval_id = waiting.get("approval_id")
        if approval_id:
            row = self.db.query(AiToolApproval).filter_by(id=approval_id, user_id=run.user_id).first()
            if row:
                row.status = "EXPIRED"
            call = self.db.query(AiToolCall).filter_by(id=waiting.get("tool_call_id"), run_id=run.id).first()
            if call and call.status != "SUCCEEDED":
                call.status = "CANCELLED"

    def inputs(self, user_id, run_id, payload):
        def apply(run):
            if run.status != "WAITING_INPUT" or (run.waiting_json or {}).get("id") != payload.waiting_id:
                raise RunError("WAITING_CONFLICT", "补充信息不属于当前等待项")
            if datetime.fromisoformat(run.waiting_json["expires_at"]) <= datetime.utcnow():
                self.transition(run, "CANCELLED", "INPUT_EXPIRED")
                return
            if payload.confirmed_claim_ids:
                if payload.candidate_id != (run.checkpoint_json or {}).get("candidate_id"):
                    raise RunError("CANDIDATE_CONFLICT", "候选版本已更新")
                allowed = set((run.waiting_json or {}).get("claim_ids") or [])
                if not set(payload.confirmed_claim_ids).issubset(allowed):
                    raise RunError("INVALID_CONFIRMATION", "确认项不属于当前候选")
                facts = dict(run.facts_json or {})
                facts["confirmed_claim_ids"] = sorted(set(facts.get("confirmed_claim_ids", [])) | set(payload.confirmed_claim_ids))
                run.facts_json = facts
                run.phase = "candidate_check"
            refs = payload.input_refs.model_dump(exclude_none=True)
            if refs:
                run.input_refs = {**run.input_refs, **refs}
                if "jd_text" in refs:
                    run.input_refs = {k: v for k, v in run.input_refs.items() if k != "job_id"}
                elif "job_id" in refs:
                    run.input_refs = {k: v for k, v in run.input_refs.items() if k != "jd_text"}
                run.source_manifest, run.checkpoint_json, run.facts_json = {}, {}, {}
                run.verification_json = None
                run.phase = "materials"
            elif payload.answer:
                run.goal_json = {"instruction": run.goal_json["instruction"] + "\n用户补充：" + payload.answer}
                run.phase = "analysis" if run.source_manifest else "materials"
            elif not payload.confirmed_claim_ids:
                raise RunError("MISSING_INPUT", "请提供材料或明确确认事实", 422)
            run.waiting_json = None
            run.control_epoch += 1
            self.transition(run, "RUNNING")
        return self.mutation(user_id, run_id, payload, "input.received", apply)

    def steer(self, user_id, run_id, payload):
        def apply(run):
            if run.phase == "saved":
                raise RunError("ALREADY_SAVED", "保存已提交，请等待验收或创建后续修改")
            self.invalidate_approval(run)
            run.goal_json = {"instruction": payload.instruction}
            run.plan_version += 1
            run.control_epoch += 1
            run.checkpoint_json, run.facts_json, run.waiting_json = {}, {}, None
            run.verification_json = None
            run.phase = "materials"
            self.release(run)
            self.transition(run, "RUNNING")
        return self.mutation(user_id, run_id, payload, "plan.updated", apply)

    def cancel(self, user_id, run_id, payload):
        def apply(run):
            self.invalidate_approval(run)
            run.control_epoch += 1
            # Runtime writes are same-database transactions; locking this run
            # waits for any save commit and preserves that result in the snapshot.
            self.transition(run, "CANCELLED", "USER_CANCELLED")
        return self.mutation(user_id, run_id, payload, "run.cancelled", apply)

    def approve(self, user_id, run_id, approval_id, payload):
        def apply(run):
            waiting = run.waiting_json or {}
            if run.status != "WAITING_APPROVAL" or waiting.get("approval_id") != approval_id:
                raise RunError("APPROVAL_CONFLICT", "批准项已失效")
            approval = self.db.query(AiToolApproval).filter_by(id=approval_id, user_id=user_id).with_for_update().first()
            if not approval or approval.status != "PENDING_USER_APPROVAL":
                raise RunError("APPROVAL_CONFLICT", "批准项已处理")
            if approval.expires_at <= datetime.utcnow():
                self.invalidate_approval(run)
                run.phase = "materials"
                self.waiting(run, "APPROVAL_EXPIRED", "预览已过期，请重新选择材料以生成预览")
                return
            if waiting.get("preview_hash") != payload.preview_hash:
                raise RunError("PREVIEW_CONFLICT", "批准内容与当前预览不一致")
            call = self.db.query(AiToolCall).filter_by(id=approval.tool_call_id, run_id=run.id).one()
            if payload.decision == "reject":
                approval.status, approval.rejected_at, call.status = "REJECTED", datetime.utcnow(), "CANCELLED"
                self.transition(run, "CANCELLED", "USER_DECLINED_SAVE")
            else:
                approval.status, approval.approved_at = "APPROVED", datetime.utcnow()
                call.status, call.approval_status = "QUEUED", "APPROVED"
                run.phase = "commit"
                self.transition(run, "RUNNING")
        return self.mutation(user_id, run_id, payload, "approval.resolved:" + approval_id, apply)

    def snapshot(self, run):
        return {
            "run_id": run.id, "task_id": run.task_id, "conversation_id": run.conversation_id,
            "task_type": run.task_type, "status": run.status, "phase": run.phase,
            "reason_code": run.reason_code, "state_version": run.state_version,
            "plan_version": run.plan_version, "last_event_seq": run.last_event_seq,
            "plan": run.plan_json, "waiting": run.waiting_json,
            "artifact_refs": run.artifact_refs, "verification": run.verification_json,
            "usage": run.usage_json, "created_at": run.created_at.isoformat(),
            "finished_at": run.finished_at.isoformat() if run.finished_at else None,
        }

    def events(self, run, after_seq, limit=100):
        return [{"seq": e.seq, "event_type": e.event_type, "payload": e.payload_json,
                 "created_at": e.created_at.isoformat()}
                for e in self.db.query(AgentRunEvent).filter(AgentRunEvent.run_id == run.id, AgentRunEvent.seq > after_seq)
                .order_by(AgentRunEvent.seq).limit(limit).all()]

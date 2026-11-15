"""Bounded feedback loop. Only verification may complete a run."""
import time

from app.models.tool_calling import AiGeneratedArtifact
from app.models.user import User
from app.services.agent.runtime.context import SourceResolver, build_context
from app.services.agent.runtime.model import DecisionAdapter, MeteredModel
from app.services.agent.runtime.state import RunError, RunStore, TERMINAL, digest
from app.services.agent.runtime.tools import RuntimeTools
from app.services.agent.runtime.verifiers import verify_candidate, verify_saved
from app.services.agent.tool_calling.errors import ToolCallingError


class AgentLoop:
    def __init__(self, db, run_id, token, resolver=None, client=None, decisions=None):
        self.db, self.run_id, self.token = db, run_id, token
        self.store = RunStore(db)
        run = self.store.get(run_id)
        self.user = db.query(User).filter_by(id=run.user_id).one()
        self.resolver = resolver or SourceResolver(db)
        model = MeteredModel(db, run_id, token, client=client)
        self.decisions = decisions or DecisionAdapter(model)
        self.tools = RuntimeTools(db, self.user, run_id, token, self.resolver, model)

    def advance(self):
        started = time.monotonic()
        try:
            run = self.tools.locked()
            if run.phase == "materials":
                try:
                    source = self.resolver.resolve(self.user, run.input_refs)
                except RunError as exc:
                    if exc.code not in {"MISSING_INPUT", "INPUT_TOO_LARGE"}:
                        raise
                    self.store.waiting(run, exc.code, exc.message)
                    self.db.commit()
                    return
                run.source_manifest = source
                run.phase = "analysis"
                self.store.event(run, "input.validated", {"resume_id": source["resume_id"], "job_id": source.get("job_id")})
                self.db.commit()
                return
            if run.phase == "commit":
                self.tools.commit_save()
                return
            if run.phase == "saved":
                artifact = self.db.query(AiGeneratedArtifact).filter_by(id=run.checkpoint_json.get("saved_id"), run_id=run.id, user_id=run.user_id).first()
                run.verification_json = verify_saved(run, artifact, run.checkpoint_json.get("approved", {}))
                self.store.event(run, "verification.finished", {"verdict": run.verification_json["verdict"]})
                self.store.transition(run, "COMPLETED" if run.verification_json["verdict"] == "PASS" else "FAILED",
                                      None if run.verification_json["verdict"] == "PASS" else "SAVE_VERIFICATION_FAILED")
                self.db.commit()
                return
            if run.phase == "candidate_check":
                self.verify()
                return
            usage = dict(run.usage_json or {})
            if usage.get("decisions", 0) >= run.budget_json["decisions"] or usage.get("active_seconds", 0) >= run.budget_json["active_seconds"]:
                raise RunError("BUDGET_EXHAUSTED", "执行预算已耗尽")
            usage["decisions"] = usage.get("decisions", 0) + 1
            run.usage_json = usage
            context = build_context(run)
            epoch = run.control_epoch
            self.db.commit()
            decision = self.decisions.decide(context, self.tools.available())
            self.db.rollback()
            run = self.tools.locked()
            if run.control_epoch != epoch:
                raise RunError("LEASE_LOST", "用户已修改目标")
            if decision.decision_type == "call_tool":
                self.db.commit()
                try:
                    self.tools.execute(decision.tool)
                except ToolCallingError:
                    self.db.rollback()
                    run = self.tools.locked()
                    run.checkpoint_json = {**run.checkpoint_json, "last_observation": {"error": "INVALID_ARGUMENT"}}
                    self.store.event(run, "tool.rejected", {"error_code": "INVALID_ARGUMENT"})
                    self.db.commit()
            elif decision.decision_type == "request_input":
                self.store.waiting(run, "MODEL_REQUESTED_INPUT", decision.question)
                self.db.commit()
            elif decision.decision_type == "revise_plan":
                run.plan_json, run.plan_version = decision.plan, run.plan_version + 1
                self.store.event(run, "plan.updated", {"plan_version": run.plan_version})
                self.db.commit()
            elif decision.decision_type == "request_verification":
                if not run.checkpoint_json.get("candidate_id"):
                    run.checkpoint_json = {**run.checkpoint_json, "last_observation": {"error": "MISSING_CANDIDATE"}}
                    self.store.event(run, "verification.missing_candidate")
                    self.db.commit()
                else:
                    run.phase = "candidate_check"
                    self.db.commit()
            else:
                self.store.transition(run, "FAILED", "MODEL_BLOCKED")
                self.db.commit()
            self.check_progress()
        except RunError as exc:
            self.db.rollback()
            if exc.code == "LEASE_LOST":
                return
            run = self.store.get(self.run_id, lock=True)
            if run.lease_token == self.token and run.status not in TERMINAL:
                self.store.transition(run, "FAILED", exc.code)
                self.db.commit()
        finally:
            self.record_time(time.monotonic() - started)

    def verify(self):
        run = self.tools.locked()
        artifact = self.db.query(AiGeneratedArtifact).filter_by(id=run.checkpoint_json["candidate_id"], run_id=run.id, user_id=run.user_id).one()
        result = verify_candidate(run.source_manifest, artifact.payload, run.facts_json.get("confirmed_claim_ids", []))
        run.verification_json = result
        self.store.event(run, "verification.finished", {"verdict": result["verdict"], "candidate_id": artifact.id})
        if result["verdict"] == "PASS":
            self.db.commit()
            self.tools.request_save()
        elif result["verdict"] == "INCONCLUSIVE":
            self.store.waiting(run, "FACT_CONFIRMATION_REQUIRED", "请核对并明确确认候选中这些改写事实，或修改要求重新生成",
                               kind="claims", extra={"candidate_id": artifact.id, "claim_ids": [g["id"] for g in result["gaps"]]})
            self.db.commit()
        else:
            run.phase = "analysis"
            run.checkpoint_json = {**run.checkpoint_json, "last_observation": {"error": "INVALID_CANDIDATE", "gaps": result["gaps"]}}
            self.db.commit()

    def check_progress(self):
        run = self.store.get(self.run_id, lock=True)
        if run.status != "RUNNING" or run.lease_token != self.token:
            return
        checkpoint = dict(run.checkpoint_json)
        current = digest({"facts": run.facts_json, "candidate": checkpoint.get("candidate_id"), "phase": run.phase})
        same = checkpoint.get("progress_hash") == current
        checkpoint["no_progress"] = checkpoint.get("no_progress", 0) + 1 if same else 0
        checkpoint["progress_hash"] = current
        run.checkpoint_json = checkpoint
        if checkpoint["no_progress"] >= 3:
            self.store.transition(run, "FAILED", "NO_PROGRESS")
        self.db.commit()

    def record_time(self, elapsed):
        self.db.rollback()
        run = self.store.get(self.run_id, lock=True)
        # Accounting may finish after a user cancels; it must never resurrect
        # the run or submit stale model results.
        usage = dict(run.usage_json or {})
        usage["active_seconds"] = usage.get("active_seconds", 0) + elapsed
        run.usage_json = usage
        self.db.commit()

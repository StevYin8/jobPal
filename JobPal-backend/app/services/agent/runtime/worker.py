"""Database-backed worker: python -m app.services.agent.runtime.worker."""
import argparse
import threading
from datetime import datetime, timedelta
from time import sleep

from sqlalchemy import or_

from app.config import get_settings
from app.database import SessionLocal
from app.models.agent_runtime import AgentRun
from app.services.agent.runtime.loop import AgentLoop
from app.services.agent.runtime.state import READY, RunStore
from app.services.agent.tool_calling.tracing import new_id


class RunWorker:
    def __init__(self, session_factory=SessionLocal, lease_seconds=30, loop_factory=AgentLoop):
        self.sessions, self.lease_seconds, self.loop_factory = session_factory, lease_seconds, loop_factory
        self.owner = new_id("worker")

    def claim(self):
        with self.sessions() as db:
            now = datetime.utcnow()
            run = db.query(AgentRun).filter(
                AgentRun.status.in_(READY), AgentRun.next_attempt_at <= now,
                or_(AgentRun.lease_token.is_(None), AgentRun.lease_expires_at <= now),
            ).order_by(AgentRun.next_attempt_at, AgentRun.created_at).with_for_update().first()
            if not run:
                return None
            store = RunStore(db)
            if run.status == "CREATED":
                store.transition(run, "RUNNING")
            calls = dict((run.usage_json or {}).get("calls", {}))
            unknown = False
            for key, call in calls.items():
                if call["status"] == "RESERVED":
                    calls[key] = {**call, "status": "UNKNOWN"}
                    unknown = True
            if unknown:
                run.usage_json = {**run.usage_json, "calls": calls}
                store.transition(run, "FAILED", "MODEL_RESULT_UNKNOWN")
                db.commit()
                return None
            token = new_id("lease")
            run.lease_token, run.lease_owner = token, self.owner
            run.lease_expires_at = now + timedelta(seconds=self.lease_seconds)
            db.commit()
            return run.id, token

    def heartbeat(self, run_id, token):
        with self.sessions() as db:
            count = db.query(AgentRun).filter_by(id=run_id, lease_token=token).filter(AgentRun.lease_expires_at > datetime.utcnow()).update(
                {"lease_expires_at": datetime.utcnow() + timedelta(seconds=self.lease_seconds)}, synchronize_session=False)
            db.commit()
            return bool(count)

    def sweep_waits(self):
        with self.sessions() as db:
            store = RunStore(db)
            runs = db.query(AgentRun).filter(AgentRun.status.in_({"WAITING_INPUT", "WAITING_APPROVAL"})).with_for_update().all()
            for run in runs:
                value = (run.waiting_json or {}).get("expires_at")
                if not value or datetime.fromisoformat(value) > datetime.utcnow():
                    continue
                if run.status == "WAITING_APPROVAL":
                    store.invalidate_approval(run)
                    run.phase = "materials"
                    store.waiting(run, "APPROVAL_EXPIRED", "预览已过期，请重新提供材料以生成预览")
                else:
                    store.transition(run, "CANCELLED", "INPUT_EXPIRED")
            db.commit()

    def run_once(self):
        self.sweep_waits()
        claim = self.claim()
        if not claim:
            return False
        run_id, token = claim
        stopped = threading.Event()

        def keep_alive():
            while not stopped.wait(max(1, self.lease_seconds / 3)):
                try:
                    if not self.heartbeat(run_id, token):
                        break
                except Exception:
                    break

        thread = threading.Thread(target=keep_alive, daemon=True)
        thread.start()
        try:
            with self.sessions() as db:
                loop = self.loop_factory(db, run_id, token)
                for _ in range(40):
                    db.expire_all()
                    run = RunStore(db).get(run_id)
                    if run.status not in {"RUNNING", "VERIFYING"} or run.lease_token != token:
                        break
                    loop.advance()
                else:
                    run = RunStore(db).get(run_id, lock=True)
                    if run.lease_token == token:
                        RunStore(db).transition(run, "FAILED", "EXECUTION_LIMIT")
                        db.commit()
        except Exception:
            # Do not re-run a poisoned task indefinitely. Unexpected failures
            # are surfaced without leaking source material into logs/events.
            with self.sessions() as db:
                run = RunStore(db).get(run_id, lock=True)
                if run.lease_token == token and run.status in {"RUNNING", "VERIFYING"}:
                    RunStore(db).transition(run, "FAILED", "RUNTIME_ERROR")
                    db.commit()
            raise
        finally:
            stopped.set()
            thread.join(timeout=2)
            with self.sessions() as db:
                db.query(AgentRun).filter_by(id=run_id, lease_token=token).update(
                    {"lease_owner": None, "lease_token": None, "lease_expires_at": None}, synchronize_session=False)
                db.commit()
        return True


def main():
    parser = argparse.ArgumentParser(description="Run durable Jojo tasks")
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--reconcile-run")
    parser.add_argument("--call-id")
    parser.add_argument("--input-tokens", type=int)
    parser.add_argument("--output-tokens", type=int)
    parser.add_argument("--reference")
    args = parser.parse_args()
    if args.reconcile_run:
        if not args.call_id or args.input_tokens is None or args.output_tokens is None or not args.reference:
            parser.error("reconciliation requires call-id, input-tokens, output-tokens and a verified billing reference")
        from app.services.agent.runtime.model import reconcile_usage
        with SessionLocal() as db:
            reconcile_usage(db, args.reconcile_run, args.call_id, args.input_tokens, args.output_tokens, args.reference)
        return
    if not get_settings().jojo_runs_enabled:
        parser.error("JOJO_RUNS_ENABLED must be enabled explicitly")
    worker = RunWorker()
    while True:
        worker.run_once()
        if args.once:
            break
        sleep(1)


if __name__ == "__main__":
    main()

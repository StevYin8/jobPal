"""Authenticated, opt-in task API. No legacy client contract is changed."""
import asyncio
import json

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.api.routes.resume_library import get_current_user
from app.config import get_settings
from app.database import SessionLocal, get_db
from app.models.agent_runtime import AgentRun, AgentRunEvent
from app.models.user import User
from app.schemas.agent_runtime import CreateRun, ResolveApproval, RunMutation, Steering, SupplyInput
from app.schemas.common import APIResponse
from app.services.agent.runtime.state import RunError, RunStore, TERMINAL

router = APIRouter(prefix="/jojo/runs", tags=["Jojo Runs"])


def invoke(db, action):
    try:
        return APIResponse.ok(action())
    except RunError as exc:
        db.rollback()
        raise HTTPException(exc.status, detail={"code": exc.code, "message": exc.message})


@router.post("", status_code=202)
def create_run(payload: CreateRun, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    if not get_settings().jojo_runs_enabled:
        raise HTTPException(503, detail={"code": "RUNS_DISABLED", "message": "任务接口尚未开放"})
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.create(user.id, payload)))


@router.get("")
def list_runs(status: str = None, conversation_id: str = None, before_id: str = None,
              limit: int = Query(20, ge=1, le=100), user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    def read():
        query = db.query(AgentRun).filter_by(user_id=user.id)
        if status:
            query = query.filter_by(status=status)
        if conversation_id:
            query = query.filter_by(conversation_id=conversation_id)
        # Stable keyset cursor includes time because IDs are intentionally opaque.
        if before_id:
            from sqlalchemy import or_, and_
            before = RunStore(db).get(before_id, user.id)
            query = query.filter(or_(AgentRun.created_at < before.created_at,
                                      and_(AgentRun.created_at == before.created_at, AgentRun.id < before.id)))
        rows = query.order_by(AgentRun.created_at.desc(), AgentRun.id.desc()).limit(limit).all()
        store = RunStore(db)
        return {"runs": [store.snapshot(r) for r in rows], "next_cursor": rows[-1].id if len(rows) == limit else None}
    return invoke(db, read)


@router.get("/{run_id}")
def get_run(run_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.get(run_id, user.id)))


@router.post("/{run_id}/inputs")
def supply_input(run_id: str, payload: SupplyInput, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.inputs(user.id, run_id, payload)))


@router.post("/{run_id}/steering")
def steer_run(run_id: str, payload: Steering, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.steer(user.id, run_id, payload)))


@router.post("/{run_id}/approvals/{approval_id}")
def resolve_approval(run_id: str, approval_id: str, payload: ResolveApproval,
                     user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.approve(user.id, run_id, approval_id, payload)))


@router.post("/{run_id}/cancel")
def cancel_run(run_id: str, payload: RunMutation, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    store = RunStore(db)
    return invoke(db, lambda: store.snapshot(store.cancel(user.id, run_id, payload)))


def event_page(db, run_id, user_id, after_seq):
    store = RunStore(db)
    run = store.get(run_id, user_id)
    first = db.query(AgentRunEvent.seq).filter_by(run_id=run_id).order_by(AgentRunEvent.seq).first()
    if first and after_seq < first[0] - 1:
        raise RunError("EVENT_CURSOR_EXPIRED", "事件已过期，请重新读取任务快照", 410)
    if not first and after_seq < run.last_event_seq:
        raise RunError("EVENT_CURSOR_EXPIRED", "事件已清理，请重新读取任务快照", 410)
    if after_seq > run.last_event_seq:
        raise RunError("INVALID_CURSOR", "事件游标超出范围", 422)
    events = store.events(run, after_seq)
    next_seq = events[-1]["seq"] if events else after_seq
    return {"events": events, "next_seq": next_seq, "last_event_seq": run.last_event_seq,
            "status": run.status, "has_more": next_seq < run.last_event_seq}


@router.get("/{run_id}/events")
def read_events(run_id: str, after_seq: int = Query(0, ge=0), stream: bool = False,
                user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    result = invoke(db, lambda: event_page(db, run_id, user.id, after_seq))
    if not stream:
        return result
    user_id = user.id
    db.rollback()

    async def generate():
        cursor = after_seq
        for _ in range(60):
            # Fresh, short transactions: SSE disconnect never cancels a task.
            with SessionLocal() as session:
                page = event_page(session, run_id, user_id, cursor)
            for event in page["events"]:
                cursor = event["seq"]
                yield "id: %s\nevent: %s\ndata: %s\n\n" % (cursor, event["event_type"], json.dumps(event, ensure_ascii=False))
            if page["status"] in TERMINAL and not page["has_more"]:
                break
            yield ": heartbeat\n\n"
            await asyncio.sleep(0.5)

    return StreamingResponse(generate(), media_type="text/event-stream", headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})

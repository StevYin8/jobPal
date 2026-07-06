"""System-decided memory service for jojo agent."""
import hashlib
import json
import math
import re
from datetime import datetime, timedelta
from uuid import uuid4
from typing import Any, Dict, List, Optional, Sequence, Tuple

from sqlalchemy import bindparam, desc, inspect, or_, text
from sqlalchemy.orm import Session

from app.models.agent import (
    AgentMemory,
    AgentMemoryAuditLog,
    AgentMemoryEpisode,
    AgentMemoryEvent,
    AgentMemoryJob,
    AgentMemoryLink,
    AgentMemoryVectorIndex,
)
from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.rag_service import EmbeddingService
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, safe_json_loads, truncate


class MemoryService:
    """Memory backed by users.career_profile_data.

    jojo decides whether a conversation contains durable career memory. The
    frontend does not ask users to confirm each save.
    """

    MEMORY_KEY = "agent_memories"
    ACTIVE_STATUSES = ("active",)
    MANAGEABLE_STATUSES = ("active", "candidate")
    USER_VISIBLE_STATUSES = ("active", "candidate", "archived", "superseded")
    SENSITIVE_HINTS = {
        "身份证", "护照", "银行卡", "密码", "验证码", "病", "抑郁", "焦虑症",
        "政治", "宗教", "性取向", "婚育", "怀孕", "残疾", "家庭住址",
    }
    MEMORY_TYPES = {
        "profile", "preference", "goal", "skill", "task", "explicit",
        "conversation_summary", "target_job", "resume_version",
        "project_experience", "interview_history", "salary_preference",
        "risk_preference", "procedural", "behavior_pattern",
    }
    EVENT_DEFAULT_IMPORTANCE = {
        "chat_user_message": 0.35,
        "job_search": 0.30,
        "job_viewed": 0.20,
        "job_saved": 0.55,
        "job_unsaved": 0.35,
        "job_not_interested": 0.55,
        "job_apply_clicked": 0.65,
        "job_applied": 0.75,
        "dashboard_job_created": 0.45,
        "dashboard_job_status_changed": 0.70,
        "resume_uploaded": 0.65,
        "resume_updated": 0.55,
        "resume_optimized": 0.70,
        "interview_scheduled": 0.75,
        "interview_completed": 0.85,
        "reflection_written": 0.78,
        "memory_feedback": 0.80,
    }
    EVENT_ALIASES = {
        "view_job": "job_viewed",
        "job_clicked": "job_viewed",
        "recommended_job_clicked": "job_viewed",
        "save_job": "job_saved",
        "saved_job": "job_saved",
        "favorite_job": "job_saved",
        "unsave_job": "job_unsaved",
        "remove_saved_job": "job_unsaved",
        "ignored": "job_not_interested",
        "not_interested": "job_not_interested",
        "irrelevant": "job_not_interested",
        "too_hard": "job_not_interested",
        "not_fit": "job_not_interested",
        "not_relevant": "job_not_interested",
        "hide_job": "job_not_interested",
        "apply_click": "job_apply_clicked",
        "apply_clicked": "job_apply_clicked",
        "applied": "job_applied",
        "interested": "job_saved",
    }
    JOB_EVENT_TYPES = {
        "job_search", "job_feed_loaded", "job_viewed", "job_saved", "job_unsaved",
        "job_not_interested", "job_apply_clicked", "job_applied", "dashboard_job_created",
        "dashboard_job_status_changed",
    }
    RESUME_EVENT_TYPES = {"resume_uploaded", "resume_updated", "resume_optimized"}
    INTERVIEW_EVENT_TYPES = {"interview_scheduled", "interview_completed"}
    REFLECTION_EVENT_TYPES = {"reflection_written"}
    MEMORY_SCOPES = {
        "career", "resume", "job_recommendation", "interview",
        "chat_personalization", "private", "system_only",
    }
    DEFAULT_MEMORY_TOKEN_BUDGET = 900
    AVERAGE_TOKEN_CHARS = 4
    EMBEDDING_VERSION = "jojo_memory_embedding_v2"
    RETRIEVAL_SCAN_LIMIT = 600
    NATIVE_VECTOR_DIMENSION = 1024
    LINK_RELATIONS = {
        "supports", "contradicts", "updates", "supersedes", "caused_by", "same_thread",
    }
    GENERIC_REINFORCEMENT_TERMS = {
        "ai", "岗位", "职位", "产品", "用户", "求职", "推荐", "公司", "工作",
        "简历", "面试", "能力", "相关", "职业", "目标", "job", "role", "career",
    }
    ROLE_HINT_TERMS = {
        "产品经理", "后端", "前端", "算法", "数据", "运营", "增长", "测试", "安全",
        "工程师", "架构师", "研究员", "设计师", "分析师", "开发", "agent", "llm",
        "ai", "rag", "nlp", "推荐", "机器学习", "深度学习",
    }
    ROLE_STOP_TERMS = {
        "用户", "职位", "岗位", "公司", "城市", "推荐", "求职", "画像", "记忆",
        "最近", "近期", "希望", "想找", "不想", "不要", "相关", "能力",
    }
    ROLE_FAMILY_ALIASES = {
        "ai pm": "AI 产品经理",
        "aipm": "AI 产品经理",
        "ai产品经理": "AI 产品经理",
        "ai 产品经理": "AI 产品经理",
        "agent产品经理": "AI 产品经理",
        "agent 产品经理": "AI 产品经理",
        "llm产品经理": "AI 产品经理",
        "llm 产品经理": "AI 产品经理",
        "大模型产品经理": "AI 产品经理",
        "智能体产品经理": "AI 产品经理",
        "llm agent": "LLM Agent",
        "llm agent工程师": "Agent 工程师",
        "agent工程师": "Agent 工程师",
        "agent 工程师": "Agent 工程师",
    }

    def __init__(
        self,
        db: Session,
        ai_service: Optional[Any] = None,
        embedding_service: Optional[EmbeddingService] = None,
        enable_external_ai: Optional[bool] = None,
        defer_external_ai: bool = True,
    ):
        self.db = db
        self.ai_service = ai_service
        self.embedding_service = embedding_service
        self.enable_external_ai = self._should_use_external_ai(enable_external_ai)
        self.defer_external_ai = defer_external_ai

    def _should_use_external_ai(self, explicit: Optional[bool]) -> bool:
        if explicit is not None:
            return explicit
        if not self.db:
            return False
        try:
            bind = self.db.get_bind()
            url = str(getattr(bind, "url", "") or "")
            return not url.startswith("sqlite://")
        except Exception:
            return True

    def _serialize_memory(self, memory: AgentMemory) -> Dict[str, Any]:
        return {
            "id": memory.id,
            "memory_id": memory.memory_id,
            "user_id": memory.user_id,
            "memory_type": memory.memory_type,
            "type": memory.memory_type,
            "key": memory.key,
            "value": memory.value,
            "source": memory.source,
            "confidence": memory.confidence,
            "priority": memory.priority,
            "visibility": memory.visibility,
            "status": memory.status,
            "applies_to_recommendations": memory.applies_to_recommendations,
            "decision_reason": memory.decision_reason,
            "scope": memory.scope,
            "source_refs": memory.source_refs or [],
            "source_event_ids": memory.source_event_ids or [],
            "summary": memory.summary,
            "keywords": memory.keywords or [],
            "tags": memory.tags or [],
            "importance": memory.importance,
            "memory_strength": memory.memory_strength,
            "retention_policy": memory.retention_policy,
            "valid_until": memory.valid_until.isoformat() if memory.valid_until else None,
            "last_used_at": memory.last_used_at.isoformat() if memory.last_used_at else None,
            "use_count": memory.use_count or 0,
            "embedding": memory.embedding,
            "canonical_field": memory.canonical_field,
            "supersedes_memory_id": memory.supersedes_memory_id,
            "memory_level": memory.memory_level,
            "lifecycle_state": memory.lifecycle_state,
            "parent_memory_id": memory.parent_memory_id,
            "version": memory.version,
            "version_group_id": memory.version_group_id,
            "last_reinforced_at": memory.last_reinforced_at.isoformat() if memory.last_reinforced_at else None,
            "metadata": memory.metadata_json or {},
            "created_at": memory.created_at.isoformat() if memory.created_at else None,
            "updated_at": memory.updated_at.isoformat() if memory.updated_at else None,
        }

    def _serialize_event(self, event: AgentMemoryEvent) -> Dict[str, Any]:
        return {
            "id": event.id,
            "event_id": event.event_id,
            "user_id": event.user_id,
            "session_id": event.session_id,
            "correlation_id": event.correlation_id,
            "episode_id": event.episode_id,
            "schema_version": event.schema_version,
            "event_type": event.event_type,
            "subject_type": event.subject_type,
            "subject_id": event.subject_id,
            "source": event.source,
            "text": event.text,
            "payload": event.payload_json or {},
            "privacy_level": event.privacy_level,
            "retention_policy": event.retention_policy,
            "importance": event.importance,
            "occurred_at": event.occurred_at.isoformat() if event.occurred_at else None,
            "created_at": event.created_at.isoformat() if event.created_at else None,
        }

    def _serialize_episode(self, episode: AgentMemoryEpisode) -> Dict[str, Any]:
        return {
            "id": episode.id,
            "episode_id": episode.episode_id,
            "user_id": episode.user_id,
            "session_id": episode.session_id,
            "correlation_id": episode.correlation_id,
            "episode_type": episode.episode_type,
            "title": episode.title,
            "summary": episode.summary,
            "status": episode.status,
            "source": episode.source,
            "event_ids": episode.event_ids or [],
            "subject_ids": episode.subject_ids or [],
            "signals": episode.signals_json or {},
            "privacy_level": episode.privacy_level,
            "importance": episode.importance,
            "memory_strength": episode.memory_strength,
            "start_at": episode.start_at.isoformat() if episode.start_at else None,
            "end_at": episode.end_at.isoformat() if episode.end_at else None,
            "metadata": episode.metadata_json or {},
            "created_at": episode.created_at.isoformat() if episode.created_at else None,
            "updated_at": episode.updated_at.isoformat() if episode.updated_at else None,
        }

    def _serialize_link(self, link: AgentMemoryLink) -> Dict[str, Any]:
        return {
            "link_id": link.link_id,
            "from_memory_id": link.from_memory_id,
            "to_memory_id": link.to_memory_id,
            "relation_type": link.relation_type,
            "weight": link.weight,
            "reason": link.reason,
            "judge_source": getattr(link, "judge_source", None),
            "created_at": link.created_at.isoformat() if link.created_at else None,
        }

    def _legacy_json_memories(self, user: User, statuses: Sequence[str] = ACTIVE_STATUSES) -> List[Dict[str, Any]]:
        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        status_set = set(statuses)
        return [m for m in memories if m.get("status", "active") in status_set]

    def list_user_memories(self, user: User, statuses: Sequence[str] = ACTIVE_STATUSES) -> List[Dict[str, Any]]:
        if not self.db:
            return self._legacy_json_memories(user, statuses=statuses)

        status_set = list(statuses)
        rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.status.in_(status_set))
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .all()
        )
        items = [self._serialize_memory(row) for row in rows]

        # Backward compatibility while older deployments still have memories in
        # users.career_profile_data.
        existing_ids = {item.get("memory_id") for item in items}
        for item in self._legacy_json_memories(user, statuses=statuses):
            if item.get("memory_id") not in existing_ids:
                migrated = dict(item)
                migrated["legacy"] = True
                items.append(migrated)
        return [item for item in items if self._memory_is_current(item)]

    def list_user_events(self, user: User, limit: int = 50, event_type: Optional[str] = None) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        query = self.db.query(AgentMemoryEvent).filter(AgentMemoryEvent.user_id == user.id)
        if event_type:
            query = query.filter(AgentMemoryEvent.event_type == event_type)
        rows = query.order_by(desc(AgentMemoryEvent.occurred_at), desc(AgentMemoryEvent.id)).limit(max(1, min(limit, 200))).all()
        return [self._serialize_event(row) for row in rows]

    def list_user_episodes(
        self,
        user: User,
        limit: int = 50,
        status: Optional[str] = None,
        episode_type: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        query = self.db.query(AgentMemoryEpisode).filter(AgentMemoryEpisode.user_id == user.id)
        if status:
            query = query.filter(AgentMemoryEpisode.status == status)
        if episode_type:
            query = query.filter(AgentMemoryEpisode.episode_type == episode_type)
        rows = (
            query.order_by(desc(AgentMemoryEpisode.end_at), desc(AgentMemoryEpisode.id))
            .limit(max(1, min(limit, 200)))
            .all()
        )
        return [self._serialize_episode(row) for row in rows]

    def list_audit_logs(self, user: User, limit: int = 50, memory_id: Optional[str] = None) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        query = self.db.query(AgentMemoryAuditLog).filter(AgentMemoryAuditLog.user_id == user.id)
        if memory_id:
            query = query.filter(AgentMemoryAuditLog.memory_id == memory_id)
        rows = (
            query.order_by(desc(AgentMemoryAuditLog.created_at), desc(AgentMemoryAuditLog.id))
            .limit(max(1, min(limit, 200)))
            .all()
        )
        return [
            {
                "audit_id": row.audit_id,
                "memory_id": row.memory_id,
                "event_id": row.event_id,
                "operation": row.operation,
                "actor": row.actor,
                "reason": row.reason,
                "before": row.before_json,
                "after": row.after_json,
                "created_at": row.created_at.isoformat() if row.created_at else None,
            }
            for row in rows
        ]

    def normalize_event(self, event: Dict[str, Any]) -> Dict[str, Any]:
        """Normalize cross-client behavior events into Jojo's shared schema."""
        raw = dict(event or {})
        payload = raw.get("payload") or raw.get("payload_json") or {}
        if not isinstance(payload, dict):
            payload = {"value": payload}
        payload = dict(payload)
        raw_type = str(raw.get("event_type") or "unknown_event").strip()
        event_type = self.EVENT_ALIASES.get(raw_type, raw_type)
        session_id = (
            raw.get("session_id")
            or payload.get("session_id")
            or payload.get("search_session_id")
            or payload.get("thread_id")
            or payload.get("conversation_id")
        )
        correlation_id = (
            raw.get("correlation_id")
            or payload.get("correlation_id")
            or payload.get("search_session_id")
            or payload.get("thread_id")
            or session_id
        )
        source = raw.get("source") or payload.get("source") or "client"
        payload.setdefault("event_type_raw", raw_type)
        payload.setdefault("schema_version", int(raw.get("schema_version") or 1))
        if session_id:
            payload.setdefault("session_id", str(session_id))
        if correlation_id:
            payload.setdefault("correlation_id", str(correlation_id))
        normalized = {
            **raw,
            "event_type": event_type,
            "source": source,
            "session_id": str(session_id) if session_id else None,
            "correlation_id": str(correlation_id) if correlation_id else None,
            "schema_version": int(raw.get("schema_version") or 1),
            "payload": payload,
        }
        if not normalized.get("subject_type"):
            if event_type in self.JOB_EVENT_TYPES:
                normalized["subject_type"] = "job"
            elif event_type in self.RESUME_EVENT_TYPES:
                normalized["subject_type"] = "resume"
            elif event_type in self.INTERVIEW_EVENT_TYPES:
                normalized["subject_type"] = "interview"
        if normalized.get("subject_id") is None:
            subject_id = (
                payload.get("job_id")
                or payload.get("resume_id")
                or payload.get("interview_id")
                or payload.get("id")
            )
            if subject_id is not None:
                normalized["subject_id"] = str(subject_id)
        return normalized

    def _attach_event_to_episode(
        self,
        user: User,
        event: AgentMemoryEvent,
        allow_llm: bool = True,
    ) -> Optional[Dict[str, Any]]:
        if not self.db:
            return None
        episode_type = self._episode_type_for_event(event.event_type)
        if not episode_type:
            return None

        episode = self._find_episode_for_event(user, event, episode_type)
        now = datetime.utcnow()
        if not episode:
            episode = AgentMemoryEpisode(
                episode_id=f"episode_{uuid4().hex[:16]}",
                user_id=user.id,
                session_id=event.session_id,
                correlation_id=event.correlation_id,
                episode_type=episode_type,
                title=self._episode_default_title(episode_type),
                summary="",
                status="open",
                source=event.source or "system",
                event_ids=[],
                subject_ids=[],
                signals_json={},
                privacy_level=event.privacy_level,
                importance=float(event.importance or 0.3),
                memory_strength=0.5,
                start_at=event.occurred_at or now,
                end_at=event.occurred_at or now,
                created_at=now,
                updated_at=now,
            )
            self.db.add(episode)
            self.db.flush()

        before = self._serialize_episode(episode)
        event_ids = self._merge_limited(episode.event_ids or [], [event.event_id], 80)
        subject_token = f"{event.subject_type}:{event.subject_id}" if event.subject_type and event.subject_id else None
        subject_ids = self._merge_limited(episode.subject_ids or [], [subject_token] if subject_token else [], 80)
        signals = self._update_episode_signals(episode.signals_json or {}, event)
        episode.event_ids = event_ids
        episode.subject_ids = subject_ids
        episode.signals_json = signals
        episode.title = self._episode_title(episode.episode_type, signals)
        episode_fields = self._episode_fields(episode.episode_type, signals)
        llm_episode = self._llm_episode_builder(episode.episode_type, signals, episode_fields) if allow_llm else None
        if llm_episode:
            episode_fields = {**episode_fields, **(llm_episode.get("episode_fields") or {})}
            episode.summary = truncate(llm_episode.get("summary") or self._episode_summary(episode.episode_type, signals, episode_fields), 1200)
            builder_source = "qwen_llm"
        else:
            episode.summary = self._episode_summary(episode.episode_type, signals, episode_fields)
            builder_source = "deterministic_fallback"
        episode.metadata_json = {
            **(episode.metadata_json or {}),
            "episode_builder": "llm_episode_builder_v1",
            "episode_builder_source": builder_source,
            "episode_fields": episode_fields,
            "llm_refinement_pending": bool(self.enable_external_ai and not allow_llm),
        }
        episode.privacy_level = "sensitive" if event.privacy_level == "sensitive" else episode.privacy_level
        episode.importance = min(1.0, max(float(episode.importance or 0.3), float(event.importance or 0.3)))
        episode.memory_strength = min(1.0, float(episode.memory_strength or 0.5) + 0.02)
        occurred_at = event.occurred_at or now
        episode.start_at = min(episode.start_at or occurred_at, occurred_at)
        episode.end_at = max(episode.end_at or occurred_at, occurred_at)
        episode.updated_at = now
        if episode.status == "archived":
            episode.status = "open"
        event.episode_id = episode.episode_id
        self.db.commit()
        self._write_audit(
            user,
            operation="episode_updated",
            actor="system",
            event_id=event.event_id,
            reason=f"Event grouped into {episode.episode_type}.",
            before=before,
            after=self._serialize_episode(episode),
            commit=True,
        )
        return self._serialize_episode(episode)

    def _episode_type_for_event(self, event_type: str) -> Optional[str]:
        if event_type in self.JOB_EVENT_TYPES:
            return "job_search_thread"
        if event_type in self.RESUME_EVENT_TYPES:
            return "resume_work"
        if event_type in self.INTERVIEW_EVENT_TYPES:
            return "interview_pipeline"
        if event_type in self.REFLECTION_EVENT_TYPES:
            return "reflection_loop"
        if event_type == "chat_user_message":
            return "jojo_conversation"
        if event_type == "memory_feedback":
            return "memory_governance"
        return None

    def _event_idempotency_key(
        self,
        user: User,
        event: Dict[str, Any],
        payload: Dict[str, Any],
        occurred_at: datetime,
    ) -> Optional[str]:
        explicit_key = (
            event.get("idempotency_key")
            or event.get("client_event_id")
            or payload.get("idempotency_key")
            or payload.get("client_event_id")
            or payload.get("event_id")
        )
        if explicit_key:
            return f"user:{user.id}|client:{explicit_key}"
        return None

    def _redact_sensitive_payload(self, payload: Dict[str, Any]) -> Dict[str, Any]:
        safe_keys = {
            "id", "job_id", "resume_id", "interview_id", "title", "job_title",
            "company", "city", "source", "idempotency_key", "client_event_id",
        }
        redacted: Dict[str, Any] = {}
        for key, value in (payload or {}).items():
            if key in safe_keys and not self._is_sensitive(str(value or "")):
                redacted[key] = value
            else:
                redacted[key] = "[redacted_sensitive_payload]"
        return redacted

    def _enqueue_memory_job(
        self,
        user: User,
        job_type: str,
        target_type: str,
        target_id: Optional[str],
        payload: Optional[Dict[str, Any]] = None,
        priority: int = 50,
        run_after: Optional[datetime] = None,
        max_attempts: int = 5,
    ) -> Optional[AgentMemoryJob]:
        if not self.db or not target_id:
            return None
        existing = (
            self.db.query(AgentMemoryJob)
            .filter(
                AgentMemoryJob.user_id == user.id,
                AgentMemoryJob.job_type == job_type,
                AgentMemoryJob.target_type == target_type,
                AgentMemoryJob.target_id == str(target_id),
                AgentMemoryJob.status.in_(("queued", "running", "failed")),
            )
            .order_by(desc(AgentMemoryJob.created_at), desc(AgentMemoryJob.id))
            .first()
        )
        now = datetime.utcnow()
        if existing:
            existing.payload_json = {**(existing.payload_json or {}), **(payload or {})}
            existing.priority = min(int(existing.priority or priority), int(priority))
            existing.run_after = min(existing.run_after or now, run_after or now)
            if existing.status == "failed" and int(existing.attempt_count or 0) < int(existing.max_attempts or max_attempts):
                existing.status = "queued"
            existing.updated_at = now
            self.db.commit()
            return existing
        row = AgentMemoryJob(
            job_id=f"mjob_{uuid4().hex[:16]}",
            user_id=user.id,
            job_type=job_type,
            target_type=target_type,
            target_id=str(target_id),
            status="queued",
            priority=int(priority),
            payload_json=payload or {},
            attempt_count=0,
            max_attempts=max_attempts,
            run_after=run_after or now,
            created_at=now,
            updated_at=now,
        )
        self.db.add(row)
        self.db.commit()
        return row

    def _sync_memory_vector_index(self, memory: AgentMemory) -> None:
        if not self.db or not memory:
            return
        retrieval_text = self._memory_row_text(memory)
        metadata = dict(memory.metadata_json or {})
        row = (
            self.db.query(AgentMemoryVectorIndex)
            .filter(AgentMemoryVectorIndex.memory_id == memory.memory_id)
            .first()
        )
        now = datetime.utcnow()
        if not row:
            row = AgentMemoryVectorIndex(
                memory_id=memory.memory_id,
                user_id=memory.user_id,
                created_at=now,
            )
            self.db.add(row)
        row.user_id = memory.user_id
        row.status = memory.status
        row.memory_type = memory.memory_type
        row.scope = memory.scope or "career"
        row.retrieval_text = retrieval_text
        row.keywords = memory.keywords or []
        row.embedding = memory.embedding or hash_embedding(retrieval_text)
        row.embedding_backend = metadata.get("embedding_backend") or "unknown"
        row.embedding_version = metadata.get("embedding_version") or self.EMBEDDING_VERSION
        row.metadata_json = {
            "memory_strength": memory.memory_strength,
            "importance": memory.importance,
            "confidence": memory.confidence,
            "canonical_field": memory.canonical_field,
        }
        row.source_memory_updated_at = memory.updated_at
        row.last_indexed_at = now
        row.updated_at = now
        self._sync_native_vector_index(row.memory_id, row.embedding)

    def _delete_memory_vector_index(self, memory_id: str) -> None:
        if not self.db:
            return
        self.db.query(AgentMemoryVectorIndex).filter(
            AgentMemoryVectorIndex.memory_id == memory_id
        ).delete(synchronize_session=False)

    def _sync_native_vector_index(self, memory_id: str, vector: Optional[List[float]]) -> None:
        if not self.db or not vector:
            return
        try:
            if self.db.get_bind().dialect.name != "postgresql":
                return
            if len(vector) != self.NATIVE_VECTOR_DIMENSION:
                return
            if not self._has_table_column("agent_memory_vector_index", "embedding_vector"):
                return
            vector_literal = "[" + ",".join(f"{float(value):.8f}" for value in vector) + "]"
            self.db.flush()
            self.db.execute(
                text(
                    "UPDATE agent_memory_vector_index "
                    "SET embedding_vector = CAST(:embedding_vector AS vector) "
                    "WHERE memory_id = :memory_id"
                ),
                {"embedding_vector": vector_literal, "memory_id": memory_id},
            )
        except Exception:
            # Native vector sync is an optimization; JSON embedding remains the
            # portable source of truth when pgvector is unavailable.
            return

    def _has_table_column(self, table_name: str, column_name: str) -> bool:
        if not self.db:
            return False
        try:
            return column_name in {
                column["name"]
                for column in inspect(self.db.get_bind()).get_columns(table_name)
            }
        except Exception:
            return False

    def _find_episode_for_event(self, user: User, event: AgentMemoryEvent, episode_type: str) -> Optional[AgentMemoryEpisode]:
        query = self.db.query(AgentMemoryEpisode).filter(
            AgentMemoryEpisode.user_id == user.id,
            AgentMemoryEpisode.episode_type == episode_type,
            AgentMemoryEpisode.status == "open",
        )
        if event.session_id:
            found = query.filter(AgentMemoryEpisode.session_id == event.session_id).order_by(desc(AgentMemoryEpisode.end_at)).first()
            if found:
                return found
        if event.correlation_id:
            found = query.filter(AgentMemoryEpisode.correlation_id == event.correlation_id).order_by(desc(AgentMemoryEpisode.end_at)).first()
            if found:
                return found
        cutoff = (event.occurred_at or datetime.utcnow()) - timedelta(hours=6)
        return (
            query.filter(AgentMemoryEpisode.end_at >= cutoff)
            .order_by(desc(AgentMemoryEpisode.end_at), desc(AgentMemoryEpisode.id))
            .first()
        )

    def _episode_default_title(self, episode_type: str) -> str:
        return {
            "job_search_thread": "职位探索",
            "resume_work": "简历更新",
            "interview_pipeline": "面试推进",
            "reflection_loop": "求职复盘",
            "jojo_conversation": "Jojo 对话",
            "memory_governance": "记忆管理",
        }.get(episode_type, "求职活动")

    def _update_episode_signals(self, signals: Dict[str, Any], event: AgentMemoryEvent) -> Dict[str, Any]:
        payload = event.payload_json or {}
        output = dict(signals or {})
        counts = dict(output.get("counts") or {})
        counts[event.event_type] = int(counts.get(event.event_type) or 0) + 1
        output["counts"] = counts
        output["sources"] = self._merge_limited(output.get("sources") or [], [event.source], 12)
        output["queries"] = self._merge_limited(output.get("queries") or [], [payload.get("query") or payload.get("keyword")], 12)
        output["cities"] = self._merge_limited(output.get("cities") or [], [payload.get("city")], 12)
        output["companies"] = self._merge_limited(output.get("companies") or [], [payload.get("company") or payload.get("company_name")], 16)
        output["titles"] = self._merge_limited(output.get("titles") or [], [payload.get("title") or payload.get("job_title")], 16)
        output["job_ids"] = self._merge_limited(output.get("job_ids") or [], [payload.get("job_id") or event.subject_id], 30)
        output["negative_reasons"] = self._merge_limited(output.get("negative_reasons") or [], [payload.get("reason") or payload.get("note")], 10)
        output["resume_ids"] = self._merge_limited(output.get("resume_ids") or [], [payload.get("resume_id")], 10)
        output["interview_ids"] = self._merge_limited(output.get("interview_ids") or [], [payload.get("interview_id")], 10)
        output["topics"] = self._merge_limited(output.get("topics") or [], [payload.get("topic")], 10)
        output["last_payload"] = {k: v for k, v in payload.items() if k in {"query", "keyword", "city", "title", "job_title", "company", "reason", "status"}}
        return output

    def _episode_title(self, episode_type: str, signals: Dict[str, Any]) -> str:
        if episode_type == "job_search_thread":
            topic = (signals.get("queries") or signals.get("titles") or ["职位"])[0]
            city = (signals.get("cities") or [""])[0]
            return truncate(f"{city} {topic} 职位探索".strip(), 120)
        if episode_type == "resume_work":
            return "简历更新与优化"
        if episode_type == "interview_pipeline":
            company = (signals.get("companies") or [""])[0]
            title = (signals.get("titles") or [""])[0]
            return truncate(f"{company} {title} 面试推进".strip() or "面试推进", 120)
        if episode_type == "reflection_loop":
            topic = (signals.get("topics") or ["求职"])[0]
            return truncate(f"{topic}复盘", 120)
        return self._episode_default_title(episode_type)

    def _episode_fields(self, episode_type: str, signals: Dict[str, Any]) -> Dict[str, Any]:
        counts = signals.get("counts") or {}
        if episode_type == "job_search_thread":
            queries = (signals.get("queries") or [])[:6]
            cities = (signals.get("cities") or [])[:6]
            titles = (signals.get("titles") or [])[:8]
            companies = (signals.get("companies") or [])[:8]
            viewed = int(counts.get("job_viewed") or 0)
            saved = int(counts.get("job_saved") or 0)
            applied = int(counts.get("job_apply_clicked") or 0) + int(counts.get("job_applied") or 0)
            ignored = int(counts.get("job_not_interested") or 0)
            feedback_reasons = (signals.get("negative_reasons") or [])[:6]
            if applied:
                next_intent = "继续跟进已申请职位，并准备 JD 匹配、简历改写或面试准备。"
            elif saved:
                next_intent = "对收藏职位做比较，筛选最值得申请的岗位。"
            elif ignored:
                next_intent = "调整推荐约束，减少重复出现的不合适职位。"
            else:
                next_intent = "继续探索职位并补齐城市、岗位、薪资或工作方式条件。"
            return {
                "user_goal": f"寻找{'、'.join(queries[:3]) if queries else '合适'}职位",
                "search_filters": {
                    "queries": queries,
                    "cities": cities,
                    "titles": titles[:5],
                    "companies": companies[:5],
                },
                "viewed_jobs": {"count": viewed, "titles": titles[:viewed or 5], "companies": companies[:viewed or 5]},
                "saved_jobs": {"count": saved, "titles": titles[:saved or 5], "companies": companies[:saved or 5]},
                "applied_jobs": {"count": applied, "titles": titles[:applied or 5], "companies": companies[:applied or 5]},
                "ignored_jobs": {"count": ignored, "reasons": feedback_reasons},
                "negative_feedback_reasons": feedback_reasons,
                "result": self._episode_result_label(counts),
                "next_intent": next_intent,
            }
        if episode_type == "resume_work":
            return {
                "user_goal": "更新或优化求职简历",
                "search_filters": {},
                "viewed_jobs": {"count": 0},
                "saved_jobs": {"count": 0},
                "applied_jobs": {"count": 0},
                "ignored_jobs": {"count": 0},
                "negative_feedback_reasons": [],
                "result": f"上传{counts.get('resume_uploaded', 0)}次，更新{counts.get('resume_updated', 0)}次，优化{counts.get('resume_optimized', 0)}次",
                "next_intent": "把最新简历用于 JD 匹配、投递或面试准备。",
            }
        if episode_type == "interview_pipeline":
            return {
                "user_goal": "推进面试流程",
                "search_filters": {},
                "viewed_jobs": {"count": 0},
                "saved_jobs": {"count": 0},
                "applied_jobs": {"count": 0},
                "ignored_jobs": {"count": 0},
                "negative_feedback_reasons": [],
                "result": f"安排{counts.get('interview_scheduled', 0)}次，完成{counts.get('interview_completed', 0)}次",
                "next_intent": "沉淀面试反馈，准备下一轮或复盘 offer 风险。",
            }
        if episode_type == "reflection_loop":
            topics = (signals.get("topics") or [])[:5]
            return {
                "user_goal": f"复盘{topics[0] if topics else '求职进展'}",
                "search_filters": {},
                "viewed_jobs": {"count": 0},
                "saved_jobs": {"count": 0},
                "applied_jobs": {"count": 0},
                "ignored_jobs": {"count": 0},
                "negative_feedback_reasons": [],
                "result": f"生成{counts.get('reflection_written', 0)}次复盘",
                "next_intent": "把复盘结论转成下一轮简历、投递或面试改进任务。",
            }
        return {
            "user_goal": "与 Jojo 沟通求职问题",
            "search_filters": {},
            "viewed_jobs": {"count": 0},
            "saved_jobs": {"count": 0},
            "applied_jobs": {"count": 0},
            "ignored_jobs": {"count": 0},
            "negative_feedback_reasons": [],
            "result": f"产生{sum(int(v or 0) for v in counts.values())}个相关事件",
            "next_intent": "继续根据上下文补全用户目标和下一步行动。",
        }

    def _episode_result_label(self, counts: Dict[str, Any]) -> str:
        if counts.get("job_applied") or counts.get("job_apply_clicked"):
            return "已进入申请/投递决策"
        if counts.get("job_saved"):
            return "已形成待比较职位池"
        if counts.get("job_not_interested"):
            return "已收集负反馈约束"
        if counts.get("job_viewed"):
            return "已浏览职位并形成初步兴趣线索"
        return "仍处在搜索探索阶段"

    def _llm_episode_builder(
        self,
        episode_type: str,
        signals: Dict[str, Any],
        fallback_fields: Dict[str, Any],
    ) -> Optional[Dict[str, Any]]:
        if not self.enable_external_ai:
            return None
        payload = {
            "episode_type": episode_type,
            "signals": signals,
            "fallback_fields": fallback_fields,
        }
        result = self._call_memory_llm_json(
            system_prompt=(
                "你是 JobPal 的 Jojo 记忆系统。请把用户求职事件聚合为 episodic memory。"
                "只返回 JSON，不要 markdown。"
            ),
            user_prompt=(
                "请生成 episode summary 和结构化字段。必须覆盖 user_goal, search_filters, "
                "viewed_jobs, saved_jobs, applied_jobs, ignored_jobs, negative_feedback_reasons, "
                "result, next_intent。输入：\n"
                f"{json.dumps(payload, ensure_ascii=False)}"
            ),
        )
        if not isinstance(result, dict):
            return None
        summary = str(result.get("summary") or "").strip()
        fields = result.get("episode_fields") if isinstance(result.get("episode_fields"), dict) else result
        if not summary and not fields:
            return None
        return {"summary": summary, "episode_fields": fields if isinstance(fields, dict) else {}}

    def _episode_summary(self, episode_type: str, signals: Dict[str, Any], fields: Optional[Dict[str, Any]] = None) -> str:
        counts = signals.get("counts") or {}
        if episode_type == "job_search_thread":
            fields = fields or self._episode_fields(episode_type, signals)
            filters = fields.get("search_filters") or {}
            topic = "、".join(filters.get("queries") or (signals.get("titles") or [])[:3]) or "职位"
            city = "、".join((filters.get("cities") or [])[:3])
            feedback = "、".join(fields.get("negative_feedback_reasons") or [])
            actions = [
                f"搜索{counts.get('job_search', 0)}次" if counts.get("job_search") else "",
                f"查看{counts.get('job_viewed', 0)}个" if counts.get("job_viewed") else "",
                f"收藏{counts.get('job_saved', 0)}个" if counts.get("job_saved") else "",
                f"申请/点击{counts.get('job_apply_clicked', 0) + counts.get('job_applied', 0)}次" if counts.get("job_apply_clicked") or counts.get("job_applied") else "",
                f"忽略{counts.get('job_not_interested', 0)}个" if counts.get("job_not_interested") else "",
            ]
            return (
                f"用户目标：{fields.get('user_goal') or f'围绕{topic}探索职位'}。"
                f"搜索条件：{topic}{'，城市=' + city if city else ''}。"
                f"行为结果：{'，'.join(part for part in actions if part) or fields.get('result')}。"
                f"{'负反馈原因：' + feedback + '。' if feedback else ''}"
                f"下一步意图：{fields.get('next_intent')}"
            )
        if episode_type == "resume_work":
            return f"用户进行了简历相关操作：上传{counts.get('resume_uploaded', 0)}次，优化{counts.get('resume_optimized', 0)}次。"
        if episode_type == "interview_pipeline":
            return f"用户推进了面试流程：安排{counts.get('interview_scheduled', 0)}次，完成{counts.get('interview_completed', 0)}次。"
        if episode_type == "reflection_loop":
            topic = ((signals.get("topics") or ["求职进展"])[0]) or "求职进展"
            return f"用户完成了{topic}复盘：生成{counts.get('reflection_written', 0)}次复盘，并沉淀下一步改进动作。"
        if episode_type == "jojo_conversation":
            return f"用户与 Jojo 对话 {counts.get('chat_user_message', 0)} 次。"
        return "用户产生了一组求职相关行为。"

    def list_memory_links(self, user: User, memory_id: str) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        rows = (
            self.db.query(AgentMemoryLink)
            .filter(
                AgentMemoryLink.user_id == user.id,
                or_(
                    AgentMemoryLink.from_memory_id == memory_id,
                    AgentMemoryLink.to_memory_id == memory_id,
                ),
            )
            .order_by(desc(AgentMemoryLink.weight), desc(AgentMemoryLink.created_at))
            .limit(50)
            .all()
        )
        return [self._serialize_link(row) for row in rows]

    def record_event(
        self,
        user: User,
        event: Dict[str, Any],
        promote: bool = True,
    ) -> Dict[str, Any]:
        """Record an episode/behavior event and optionally promote it.

        This is the cross-client entrypoint: iOS, Web, and backend workflows all
        write here before anything becomes a durable Jojo memory.
        """
        if not self.db:
            return {
                "event": {
                    "event_id": event.get("event_id") or f"evt_{uuid4().hex[:16]}",
                    "event_type": event.get("event_type"),
                    "payload": event.get("payload") or event.get("payload_json") or {},
                },
                "written_memories": [],
                "memory_candidates": [],
                "blocked_memories": [],
            }

        event = self.normalize_event(event)
        payload = event.get("payload") or event.get("payload_json") or {}
        if not isinstance(payload, dict):
            payload = {"value": payload}
        event_type = str(event.get("event_type") or "unknown_event")
        text = truncate(event.get("text") or self._event_text(event_type, payload), 1200)
        privacy_level = event.get("privacy_level") or ("sensitive" if self._is_sensitive(text) else "normal")
        retention_policy = event.get("retention_policy") or ("redacted" if privacy_level == "sensitive" else "standard")
        now = datetime.utcnow()
        occurred_at = self._parse_datetime(event.get("occurred_at")) or now
        idempotency_key = self._event_idempotency_key(user, event, payload, occurred_at)
        idempotency_hash = hashlib.sha1(idempotency_key.encode("utf-8")).hexdigest() if idempotency_key else None
        event_id = event.get("event_id") or (f"evt_{idempotency_hash[:24]}" if idempotency_hash else f"evt_{uuid4().hex[:16]}")
        if idempotency_key:
            existing = (
                self.db.query(AgentMemoryEvent)
                .filter(AgentMemoryEvent.user_id == user.id, AgentMemoryEvent.event_id == event_id)
                .first()
            )
            if existing:
                return {
                    "event": self._serialize_event(existing),
                    "written_memories": [],
                    "memory_candidates": [],
                    "blocked_memories": [],
                    "idempotent": True,
                }
        if privacy_level == "sensitive":
            text = "[redacted_sensitive_event]"
            payload = self._redact_sensitive_payload(payload)
        payload = {
            **payload,
            "idempotency_key": idempotency_hash,
            "idempotency_strategy": "client_event_id" if idempotency_hash else "none_record_all",
        }
        row = AgentMemoryEvent(
            event_id=event_id,
            user_id=user.id,
            session_id=event.get("session_id"),
            correlation_id=event.get("correlation_id"),
            episode_id=event.get("episode_id"),
            schema_version=int(event.get("schema_version") or 1),
            event_type=event_type,
            subject_type=event.get("subject_type"),
            subject_id=str(event.get("subject_id")) if event.get("subject_id") is not None else None,
            source=event.get("source") or "client",
            text=text,
            payload_json=payload,
            privacy_level=privacy_level,
            retention_policy=retention_policy,
            importance=float(event.get("importance") or self.EVENT_DEFAULT_IMPORTANCE.get(event_type, 0.3)),
            embedding=hash_embedding(text),
            occurred_at=occurred_at,
            created_at=now,
        )
        self.db.add(row)
        self.db.commit()
        self.db.refresh(row)
        episode = self._attach_event_to_episode(user, row, allow_llm=not self.defer_external_ai)
        if episode and self.enable_external_ai and self.defer_external_ai:
            self._enqueue_memory_job(
                user,
                job_type="episode_refine",
                target_type="episode",
                target_id=episode.get("episode_id"),
                payload={"event_id": row.event_id},
                priority=35,
            )
        self._write_audit(
            user,
            operation="event_recorded",
            actor=event.get("source") or "client",
            event_id=row.event_id,
            reason=f"Recorded {event_type} event.",
            after=self._serialize_event(row),
            commit=True,
        )

        written: List[Dict[str, Any]] = []
        candidates: List[Dict[str, Any]] = []
        blocked: List[Dict[str, Any]] = []
        if promote:
            suggestions = self.extract_memory_from_event(user, row)
            written, candidates, blocked = self.persist_memory_decisions(user, suggestions)
        return {
            "event": self._serialize_event(row),
            "written_memories": written,
            "memory_candidates": candidates,
            "blocked_memories": blocked,
            "idempotent": False,
        }

    def extract_memory_from_event(self, user: User, event: AgentMemoryEvent) -> List[Dict[str, Any]]:
        payload = event.payload_json or {}
        suggestions: List[Dict[str, Any]] = []
        source_ref = {
            "type": "event",
            "event_id": event.event_id,
            "event_type": event.event_type,
            "episode_id": event.episode_id,
            "occurred_at": event.occurred_at.isoformat() if event.occurred_at else None,
        }
        base = {
            "source": "behavior_inference",
            "source_event_ids": [event.event_id],
            "source_refs": [source_ref],
            "importance": event.importance,
        }

        if event.privacy_level == "sensitive":
            return [{
                **base,
                "type": "explicit",
                "key": "sensitive_event",
                "value": "敏感事件已脱敏，不进入长期记忆。",
                "confidence": 0.99,
                "source": "privacy_guard",
            }]

        if event.event_type == "job_search":
            suggestions.extend(self._search_event_suggestions(user, event, payload, base))
        elif event.event_type in {"job_not_interested", "not_interested", "irrelevant"}:
            suggestions.extend(self._negative_feedback_suggestions(user, event, payload, base))
        elif event.event_type in {"job_saved", "job_apply_clicked", "job_applied", "applied", "interested"}:
            suggestions.extend(self._positive_job_signal_suggestions(user, event, payload, base))
        elif event.event_type in {"resume_uploaded", "resume_updated", "resume_optimized"}:
            title = payload.get("resume_name") or payload.get("file_name") or payload.get("title") or "最近使用的简历"
            suggestions.append({
                **base,
                "type": "resume_version",
                "key": "recent_resume_activity",
                "value": f"用户最近进行了简历操作：{event.event_type} / {truncate(title, 120)}",
                "confidence": 0.82,
                "source": "agent_inference",
                "decision_reason": "简历版本和优化行为会影响求职推荐与 JD 匹配。",
            })
        elif event.event_type in {"interview_scheduled", "interview_completed"}:
            company = payload.get("company") or payload.get("company_name") or ""
            title = payload.get("title") or payload.get("job_title") or ""
            suggestions.append({
                **base,
                "type": "interview_history",
                "key": "recent_interview_event",
                "value": truncate(f"用户有面试事件：{event.event_type} {company} {title} {payload.get('feedback') or ''}", 420),
                "confidence": 0.86,
                "source": "agent_inference",
                "decision_reason": "面试是职业时间线中的高价值事件，应进入候选记忆供用户确认。",
            })
        return suggestions

    def search_memory(
        self,
        user: User,
        query: str,
        intent: str,
        limit: int = 8,
        scopes: Optional[Sequence[str]] = None,
        include_candidates: bool = False,
        reinforce: bool = False,
    ) -> List[Dict[str, Any]]:
        ranked = self._rank_memories(user, query, intent, scopes=scopes, include_candidates=include_candidates)
        selected = [memory for _score, _reason, memory in ranked[:limit]]
        selected = self._expand_with_linked_memories(user, selected, limit=limit)
        if reinforce:
            self._mark_memories_used(user, selected, reinforcement_reason="retrieval_selected")
        return selected

    def _rank_memories(
        self,
        user: User,
        query: str,
        intent: str,
        scopes: Optional[Sequence[str]] = None,
        include_candidates: bool = False,
    ) -> List[Tuple[float, str, Dict[str, Any]]]:
        keywords = set(extract_keywords(query, limit=12))
        query_vector, query_vector_backend = self._embed_text(f"{intent} {query}", text_type="query")
        statuses = ("active", "candidate") if include_candidates else self.ACTIVE_STATUSES
        memories = self._retrieval_candidate_memories(user, statuses=statuses, query_vector=query_vector)
        if not memories:
            return []
        intent_types = {
            "career_planning": {"profile", "preference", "goal", "skill", "conversation_summary", "explicit"},
            "resume_diagnosis": {"profile", "skill", "goal", "resume_version", "explicit"},
            "jd_matching": {"profile", "skill", "goal", "target_job", "explicit"},
            "interview_prep": {"profile", "project_experience", "target_job", "interview_history", "skill", "explicit"},
            "offer_analysis": {"goal", "preference", "salary_preference", "risk_preference", "explicit"},
        }.get(intent, {"profile", "preference", "goal", "explicit", "conversation_summary"})
        allowed_scopes = set(scopes or self._intent_scopes(intent))

        scored: List[Tuple[float, str, Dict[str, Any]]] = []
        for memory in memories:
            memory_scope = memory.get("scope") or "career"
            if allowed_scopes and memory_scope not in allowed_scopes and memory_scope not in {"career", "private"}:
                continue
            text = self._memory_retrieval_text(memory).lower()
            memory_keywords = set(str(item).lower() for item in memory.get("keywords") or [])
            score = 0.0
            reasons: List[str] = []
            if (memory.get("memory_type") or memory.get("type")) in intent_types:
                score += 2.0
                reasons.append("intent_type")
            if memory_scope in allowed_scopes:
                score += 0.8
                reasons.append("scope")
            lexical_hits = sum(1.0 for keyword in keywords if keyword.lower() in text or keyword.lower() in memory_keywords)
            score += lexical_hits * 1.15
            if lexical_hits:
                reasons.append(f"lexical:{int(lexical_hits)}")
            vector = memory.get("embedding") or hash_embedding(text)
            if isinstance(vector, list):
                vector_score = max(0.0, cosine(query_vector, vector))
                score += vector_score * 2.5
                if vector_score > 0.28:
                    reasons.append(f"vector:{query_vector_backend}")
            score += float(memory.get("confidence") or 0.7)
            score += float(memory.get("importance") or 0.4) * 0.9
            score += float(memory.get("memory_strength") or 0.4) * 0.7
            if memory.get("status") == "candidate":
                score -= 0.7
                reasons.append("candidate_penalty")
            if memory.get("priority") == "high":
                score += 1.0
                reasons.append("high_priority")
            if memory.get("last_used_at"):
                score += 0.15
                reasons.append("recently_used")
            if memory.get("lifecycle_state") == "activated":
                score += 0.2
                reasons.append("activated")
            if score > 0:
                scored.append((score, ",".join(reasons) or "semantic_score", memory))
        return sorted(scored, key=lambda item: item[0], reverse=True)

    def _retrieval_candidate_memories(
        self,
        user: User,
        statuses: Sequence[str],
        query_vector: Optional[List[float]] = None,
    ) -> List[Dict[str, Any]]:
        if not self.db:
            return self.list_user_memories(user, statuses=statuses)
        native_ids = self._native_vector_candidate_ids(user, statuses, query_vector, limit=self.RETRIEVAL_SCAN_LIMIT)
        indexed_rows = (
            self.db.query(AgentMemoryVectorIndex)
            .filter(
                AgentMemoryVectorIndex.user_id == user.id,
                AgentMemoryVectorIndex.status.in_(tuple(statuses)),
            )
            .order_by(desc(AgentMemoryVectorIndex.last_indexed_at), desc(AgentMemoryVectorIndex.id))
            .limit(self.RETRIEVAL_SCAN_LIMIT * 2)
            .all()
        )
        if indexed_rows or native_ids:
            ids: List[str] = []
            seen_ids = set()
            for memory_id in native_ids:
                if memory_id in seen_ids:
                    continue
                seen_ids.add(memory_id)
                ids.append(memory_id)
            for index_row in indexed_rows:
                if index_row.memory_id in seen_ids:
                    continue
                seen_ids.add(index_row.memory_id)
                ids.append(index_row.memory_id)
                if len(ids) >= self.RETRIEVAL_SCAN_LIMIT:
                    break
            rows = (
                self.db.query(AgentMemory)
                .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id.in_(ids))
                .all()
            )
            by_id = {row.memory_id: row for row in rows}
            return [self._serialize_memory(by_id[memory_id]) for memory_id in ids if memory_id in by_id]
        base = self.db.query(AgentMemory).filter(
            AgentMemory.user_id == user.id,
            AgentMemory.status.in_(tuple(statuses)),
        )
        rows: List[AgentMemory] = []
        seen = set()

        def add_rows(incoming: Sequence[AgentMemory]) -> None:
            for row in incoming:
                if row.memory_id in seen:
                    continue
                seen.add(row.memory_id)
                rows.append(row)

        add_rows(
            base.filter(or_(AgentMemory.priority == "high", AgentMemory.source == "explicit_user_request"))
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(200)
            .all()
        )
        add_rows(
            base.order_by(desc(AgentMemory.last_used_at), desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(self.RETRIEVAL_SCAN_LIMIT)
            .all()
        )
        return [self._serialize_memory(row) for row in rows[: self.RETRIEVAL_SCAN_LIMIT]]

    def _native_vector_candidate_ids(
        self,
        user: User,
        statuses: Sequence[str],
        query_vector: Optional[List[float]],
        limit: int,
    ) -> List[str]:
        if not self.db or not query_vector:
            return []
        try:
            if self.db.get_bind().dialect.name != "postgresql":
                return []
            if len(query_vector) != self.NATIVE_VECTOR_DIMENSION:
                return []
            if not self._has_table_column("agent_memory_vector_index", "embedding_vector"):
                return []
            vector_literal = "[" + ",".join(f"{float(value):.8f}" for value in query_vector) + "]"
            stmt = text(
                """
                SELECT memory_id
                FROM agent_memory_vector_index
                WHERE user_id = :user_id
                  AND status IN :statuses
                  AND embedding_vector IS NOT NULL
                ORDER BY embedding_vector <=> CAST(:query_vector AS vector)
                LIMIT :limit
                """
            ).bindparams(bindparam("statuses", expanding=True))
            rows = self.db.execute(
                stmt,
                {
                    "user_id": user.id,
                    "statuses": tuple(statuses),
                    "query_vector": vector_literal,
                    "limit": max(1, min(int(limit or self.RETRIEVAL_SCAN_LIMIT), self.RETRIEVAL_SCAN_LIMIT)),
                },
            ).fetchall()
            return [str(row[0]) for row in rows if row and row[0]]
        except Exception:
            return []

    def _memory_retrieval_text(self, memory: Dict[str, Any]) -> str:
        metadata = memory.get("metadata") or {}
        return " ".join(str(part or "") for part in [
            memory.get("memory_type") or memory.get("type"),
            memory.get("key"),
            memory.get("summary"),
            memory.get("value"),
            metadata.get("contextual_description"),
            metadata.get("applies_when"),
            metadata.get("does_not_apply_when"),
            " ".join(memory.get("keywords") or []),
            " ".join(memory.get("tags") or []),
        ])

    def _intent_scopes(self, intent: str) -> List[str]:
        return {
            "job_recommendation": ["career", "job_recommendation", "resume"],
            "job_search": ["career", "job_recommendation"],
            "jd_matching": ["career", "job_recommendation", "resume"],
            "resume_diagnosis": ["career", "resume"],
            "interview_prep": ["career", "interview", "resume", "job_recommendation"],
            "star_answer": ["career", "resume", "interview"],
            "offer_analysis": ["career", "job_recommendation", "private"],
            "memory_update": ["career", "chat_personalization", "job_recommendation", "resume", "interview"],
            "general_qa": ["career", "chat_personalization"],
        }.get(intent, ["career", "chat_personalization"])

    def build_working_context(self, user: User, query: str = "", intent: str = "general_qa") -> Dict[str, Any]:
        """Short-term whiteboard for the current Jojo turn."""
        if not self.db:
            return {"intent": intent, "query": query, "recent_events": [], "open_episodes": [], "career_portrait": None}
        recent_events = self.list_user_events(user, limit=12)
        open_episodes = self.list_user_episodes(user, limit=5, status="open")
        portrait = self._active_career_portrait(user)
        return {
            "intent": intent,
            "query": truncate(query, 500),
            "scopes": self._intent_scopes(intent),
            "recent_events": [
                {
                    "event_type": item.get("event_type"),
                    "subject_id": item.get("subject_id"),
                    "episode_id": item.get("episode_id"),
                    "payload": {
                        key: value
                        for key, value in (item.get("payload") or {}).items()
                        if key in {"query", "keyword", "city", "title", "job_title", "company", "reason", "status"}
                    },
                    "occurred_at": item.get("occurred_at"),
                }
                for item in recent_events
            ],
            "open_episodes": [
                {
                    "episode_id": item.get("episode_id"),
                    "episode_type": item.get("episode_type"),
                    "title": item.get("title"),
                    "summary": item.get("summary"),
                    "signals": item.get("signals"),
                }
                for item in open_episodes
            ],
            "career_portrait": portrait,
        }

    def plan_memory_context(
        self,
        user: User,
        query: str,
        intent: str,
        limit: int = 8,
        scopes: Optional[Sequence[str]] = None,
        include_candidates: bool = True,
        budget_tokens: Optional[int] = None,
        page_cursor: Optional[str] = None,
        reinforce: bool = False,
    ) -> Dict[str, Any]:
        """Task-aware memory scheduling for prompt injection."""
        scopes = list(scopes or self._intent_scopes(intent))
        budget = max(120, min(int(budget_tokens or self.DEFAULT_MEMORY_TOKEN_BUDGET), 2400))
        offset = self._decode_memory_cursor(page_cursor)
        working_context = self.build_working_context(user, query=query, intent=intent)
        ranked = self._rank_memories(
            user,
            query,
            intent,
            scopes=scopes,
            include_candidates=include_candidates,
        )
        active_ranked = [item for item in ranked if item[2].get("status", "active") == "active"]
        selected, selected_reason, used_tokens, next_offset = self._select_budgeted_memories(
            active_ranked,
            offset=offset,
            limit=limit,
            budget_tokens=budget,
        )
        next_page_cursor = str(next_offset) if next_offset < len(active_ranked) else None
        omitted_count = max(0, len(active_ranked) - next_offset)
        candidate_memories = [
            memory
            for _score, _reason, memory in ranked
            if include_candidates and memory.get("status") == "candidate"
        ][:3]
        if reinforce:
            self._mark_memories_used(user, selected)
        warnings = self._memory_context_warnings(
            omitted_count=omitted_count,
            next_page_cursor=next_page_cursor,
            selected=selected,
            ranked=active_ranked,
            budget_tokens=budget,
            used_tokens=used_tokens,
            reinforce=reinforce,
        )
        prompt_sections = {
            "working_context": self._compact_working_context(working_context),
            "confirmed_memories": self.generate_memory_summary(selected),
            "candidate_memories": self.generate_memory_summary(candidate_memories),
        }
        return {
            "intent": intent,
            "scopes": scopes,
            "budget_tokens": budget,
            "used_tokens": used_tokens,
            "selected_reason": selected_reason,
            "omitted_count": omitted_count,
            "next_page_cursor": next_page_cursor,
            "warnings": warnings,
            "reinforced": bool(reinforce),
            "retrieval_page": {
                "cursor": page_cursor,
                "offset": offset,
                "limit": limit,
            },
            "working_context": working_context,
            "retrieved_memories": selected,
            "candidate_memories": candidate_memories,
            "prompt_sections": prompt_sections,
            "injection_order": ["working_context", "confirmed_memories", "candidate_memories"],
        }

    def _memory_context_warnings(
        self,
        omitted_count: int,
        next_page_cursor: Optional[str],
        selected: List[Dict[str, Any]],
        ranked: List[Tuple[float, str, Dict[str, Any]]],
        budget_tokens: int,
        used_tokens: int,
        reinforce: bool,
    ) -> List[Dict[str, Any]]:
        warnings: List[Dict[str, Any]] = []
        if omitted_count > 0:
            warnings.append({
                "code": "memory_budget_truncated",
                "message": f"当前记忆上下文预算为 {budget_tokens} tokens，已省略 {omitted_count} 条记忆。需要更多上下文时使用 next_page_cursor={next_page_cursor} 继续分页。",
                "omitted_count": omitted_count,
                "next_page_cursor": next_page_cursor,
            })
        if ranked and not selected:
            warnings.append({
                "code": "memory_budget_too_small",
                "message": "当前 token budget 无法容纳任何确认记忆，请提高 budget_tokens 或降低单条记忆长度。",
                "budget_tokens": budget_tokens,
            })
        if used_tokens > budget_tokens * 0.9:
            warnings.append({
                "code": "memory_budget_near_limit",
                "message": "当前记忆上下文接近预算上限，低排名但可能相关的记忆可能被分页到下一页。",
                "used_tokens": used_tokens,
                "budget_tokens": budget_tokens,
            })
        if not reinforce:
            warnings.append({
                "code": "preview_not_reinforced",
                "message": "本次为预览/同步读取，不会增加记忆 use_count 或强化 memory_strength。",
            })
        return warnings

    def _decode_memory_cursor(self, cursor: Optional[str]) -> int:
        if not cursor:
            return 0
        try:
            return max(0, int(str(cursor)))
        except (TypeError, ValueError):
            return 0

    def _select_budgeted_memories(
        self,
        ranked: List[Tuple[float, str, Dict[str, Any]]],
        offset: int,
        limit: int,
        budget_tokens: int,
    ) -> Tuple[List[Dict[str, Any]], List[Dict[str, Any]], int, int]:
        selected: List[Dict[str, Any]] = []
        selected_reason: List[Dict[str, Any]] = []
        used_tokens = 0
        cursor = max(0, min(offset, len(ranked)))
        for index in range(cursor, len(ranked)):
            if len(selected) >= max(1, limit):
                cursor = index
                break
            score, reason, memory = ranked[index]
            estimated = self._estimate_tokens(self._memory_prompt_text(memory))
            if selected and used_tokens + estimated > budget_tokens:
                cursor = index
                break
            selected.append(memory)
            used_tokens += estimated
            selected_reason.append({
                "memory_id": memory.get("memory_id"),
                "score": round(score, 4),
                "reason": reason,
                "estimated_tokens": estimated,
            })
            cursor = index + 1
        return selected, selected_reason, used_tokens, cursor

    def _memory_prompt_text(self, memory: Dict[str, Any]) -> str:
        metadata = memory.get("metadata") or {}
        return "\n".join(str(part or "") for part in [
            f"{memory.get('memory_type') or memory.get('type')}.{memory.get('key')}",
            memory.get("value"),
            memory.get("summary"),
            metadata.get("contextual_description"),
        ])

    def _estimate_tokens(self, text: str) -> int:
        compact = str(text or "").strip()
        if not compact:
            return 0
        return max(1, math.ceil(len(compact) / self.AVERAGE_TOKEN_CHARS))

    def _call_memory_llm_json(self, system_prompt: str, user_prompt: str) -> Optional[Dict[str, Any]]:
        if not self.enable_external_ai:
            return None
        try:
            ai_service = self.ai_service
            if ai_service is None:
                from app.services.ai_service import AIService

                ai_service = AIService()
                self.ai_service = ai_service
            response_text, _usage = ai_service._call_model(
                system_prompt=system_prompt,
                user_prompt=user_prompt,
                temperature=0.2,
            )
            parsed = ai_service._parse_json_response(response_text)
            return parsed if isinstance(parsed, dict) else None
        except Exception:
            return None

    def _embed_text(self, text: str, text_type: str = "document") -> Tuple[List[float], str]:
        if not self.enable_external_ai:
            return hash_embedding(text), "hash_fallback"
        try:
            if self.embedding_service is None:
                self.embedding_service = EmbeddingService()
            vectors, backend = self.embedding_service.embed_documents([text], text_type=text_type)
            if vectors:
                return vectors[0], backend
        except Exception:
            pass
        return hash_embedding(text), "hash_fallback"

    def vector_index_status(self, user: Optional[User] = None) -> Dict[str, Any]:
        if not self.db:
            return {
                "mode": "disabled",
                "native_index": False,
                "embedding_version": self.EMBEDDING_VERSION,
            }
        query = self.db.query(AgentMemory)
        vector_query = self.db.query(AgentMemoryVectorIndex)
        if user:
            query = query.filter(AgentMemory.user_id == user.id)
            vector_query = vector_query.filter(AgentMemoryVectorIndex.user_id == user.id)
        total = query.count()
        embedded = query.filter(AgentMemory.embedding.isnot(None)).count()
        indexed = vector_query.count()
        dialect = self.db.get_bind().dialect.name
        native_available = dialect == "postgresql" and self._has_table_column("agent_memory_vector_index", "embedding_vector")
        return {
            "mode": "pgvector_ann_plus_vector_table" if native_available else "vector_index_table_bounded_scan",
            "native_index": native_available,
            "embedding_version": self.EMBEDDING_VERSION,
            "native_vector_dimension": self.NATIVE_VECTOR_DIMENSION,
            "scan_limit": self.RETRIEVAL_SCAN_LIMIT,
            "embedding_backends": sorted({
                row.embedding_backend or "unknown"
                for row in vector_query.limit(200).all()
            }),
            "total_memories": total,
            "embedded_memories": embedded,
            "indexed_memories": indexed,
            "migration_target": "pgvector_ann_on_agent_memory_vector_index",
            "migration_note": (
                "PostgreSQL pgvector 可用时使用 embedding_vector ANN 召回；"
                "其他数据库回退到独立 vector table 的 bounded JSON scan。"
            ),
        }

    def _compact_working_context(self, context: Dict[str, Any]) -> str:
        parts = [f"intent={context.get('intent')}"]
        portrait = context.get("career_portrait") or {}
        if portrait:
            parts.append(f"career_portrait={truncate(portrait.get('summary') or portrait.get('value'), 360)}")
        episodes = context.get("open_episodes") or []
        if episodes:
            parts.append("open_episodes=" + " | ".join(truncate(item.get("summary"), 180) for item in episodes[:3]))
        events = context.get("recent_events") or []
        if events:
            parts.append("recent_events=" + ", ".join(item.get("event_type") or "" for item in events[:8]))
        return "【Jojo Working Context】\n" + "\n".join(f"- {part}" for part in parts if part)

    def _active_career_portrait(self, user: User) -> Optional[Dict[str, Any]]:
        memories = self.list_user_memories(user, statuses=("active",))
        portrait = next((item for item in memories if item.get("key") == "career_portrait"), None)
        if not portrait:
            return None
        parsed = safe_json_loads(portrait.get("value"), {})
        if isinstance(parsed, dict):
            parsed["memory_id"] = portrait.get("memory_id")
            parsed["summary"] = portrait.get("summary")
            return parsed
        return portrait

    def _mark_memories_used(
        self,
        user: User,
        memories: List[Dict[str, Any]],
        reinforcement_reason: str = "retrieval_selected",
        strength_boost: float = 0.04,
    ) -> None:
        if not self.db or not memories:
            return
        ids = [item.get("memory_id") for item in memories if item.get("memory_id")]
        if not ids:
            return
        rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id.in_(ids))
            .all()
        )
        now = datetime.utcnow()
        for row in rows:
            before_strength = float(row.memory_strength or 0.5)
            row.last_used_at = now
            row.last_reinforced_at = now
            row.use_count = int(row.use_count or 0) + 1
            row.memory_strength = min(1.0, before_strength + max(0.0, strength_boost))
            row.lifecycle_state = "activated"
            metadata = dict(row.metadata_json or {})
            metadata["last_reinforcement_reason"] = reinforcement_reason
            metadata["last_reinforced_strength_before"] = round(before_strength, 4)
            metadata["last_reinforced_strength_after"] = round(float(row.memory_strength or 0.5), 4)
            row.metadata_json = metadata
        self.db.commit()

    def reinforce_memories_from_answer(
        self,
        user: User,
        memories: List[Dict[str, Any]],
        answer: str,
        reason: str = "model_answer_referenced",
        max_count: int = 4,
        cited_memory_ids: Optional[Sequence[str]] = None,
        require_citation_trace: bool = False,
    ) -> List[Dict[str, Any]]:
        """Reinforce only memories that appear to have been used in the final answer.

        Retrieval alone can be noisy, so the chat path uses this method instead
        of strengthening every selected memory before the model responds.
        """
        if not self.db or not memories or not str(answer or "").strip():
            return []
        answer_text = str(answer or "").lower()
        cited_ids = {
            str(item)
            for item in (cited_memory_ids or [])
            if str(item or "").strip()
        }
        cited_ids.update(re.findall(r"mem_[0-9a-fA-F]{8,32}", str(answer or "")))
        if require_citation_trace and not cited_ids:
            return []
        referenced: List[Dict[str, Any]] = []
        for memory in memories:
            memory_id = str(memory.get("memory_id") or "")
            if cited_ids:
                if memory_id not in cited_ids:
                    continue
                hits = ["explicit_memory_id_citation"]
            else:
                hits = self._answer_reinforcement_hits(memory, answer_text)
            if hits:
                marked = dict(memory)
                marked["reinforcement_hits"] = hits[:6]
                referenced.append(marked)
            if len(referenced) >= max_count:
                break
        if referenced:
            self._mark_memories_used(
                user,
                referenced,
                reinforcement_reason=reason,
                strength_boost=0.05,
            )
        return referenced

    def infer_memory_citation_trace(
        self,
        memories: List[Dict[str, Any]],
        answer: str,
        max_count: int = 4,
    ) -> Dict[str, Any]:
        if not memories or not str(answer or "").strip():
            return {"used_memory_ids": [], "source": "empty"}
        if self.enable_external_ai:
            payload = {
                "answer": truncate(answer, 3000),
                "memories": [
                    {
                        "memory_id": memory.get("memory_id"),
                        "type": memory.get("memory_type") or memory.get("type"),
                        "key": memory.get("key"),
                        "value": truncate(memory.get("value"), 360),
                        "context": (memory.get("metadata") or {}).get("contextual_description"),
                    }
                    for memory in memories[:12]
                    if memory.get("memory_id")
                ],
            }
            result = self._call_memory_llm_json(
                system_prompt=(
                    "你是 Jojo 的隐藏 memory citation tracer。"
                    "只判断最终回答是否实际使用了给定 memory，不要因为词汇相同就引用。只返回 JSON。"
                ),
                user_prompt=(
                    "返回 JSON：used_memory_ids(list), citations(list of {memory_id, used_reason, answer_span})。"
                    "如果没有明确使用任何记忆，used_memory_ids 为空。输入：\n"
                    f"{json.dumps(payload, ensure_ascii=False, default=str)}"
                ),
            )
            if isinstance(result, dict):
                ids = [
                    str(item)
                    for item in (result.get("used_memory_ids") or [])
                    if str(item or "").strip()
                ][:max_count]
                citations = result.get("citations") if isinstance(result.get("citations"), list) else []
                return {
                    "used_memory_ids": ids,
                    "citations": citations[:max_count],
                    "source": "qwen_llm",
                }
        citations = []
        for memory in memories:
            hits = self._answer_reinforcement_hits(memory, str(answer or "").lower())
            if hits and memory.get("memory_id"):
                citations.append({
                    "memory_id": memory.get("memory_id"),
                    "used_reason": "deterministic strong-term trace fallback",
                    "answer_span": hits[0],
                })
            if len(citations) >= max_count:
                break
        return {
            "used_memory_ids": [item["memory_id"] for item in citations],
            "citations": citations,
            "source": "deterministic_trace_fallback",
        }

    def _answer_reinforcement_hits(self, memory: Dict[str, Any], answer_text: str) -> List[str]:
        terms = self._reinforcement_terms(memory)
        hits: List[str] = []
        for term in terms:
            normalized = str(term or "").strip().lower()
            if not normalized or normalized in self.GENERIC_REINFORCEMENT_TERMS:
                continue
            if len(normalized) < 2:
                continue
            if normalized in answer_text:
                hits.append(term)
        hits = self._dedupe_terms(hits, 8)
        long_phrase_hits = [term for term in hits if len(str(term)) >= 6]
        if len(hits) >= 2 or long_phrase_hits:
            return hits
        return []

    def _reinforcement_terms(self, memory: Dict[str, Any]) -> List[str]:
        terms: List[str] = []
        for value in memory.get("keywords") or []:
            text = str(value or "").strip()
            if len(text) >= 2:
                terms.append(text)
        for value in memory.get("tags") or []:
            text = str(value or "").strip()
            if len(text) >= 3:
                terms.append(text)
        key = str(memory.get("key") or "").replace("_", " ").strip()
        if key:
            terms.append(key)
        value = str(memory.get("value") or "")
        terms.extend(extract_keywords(value, limit=8))
        return self._dedupe_terms(terms, 16)

    def generate_memory_summary(self, memories: List[Dict[str, Any]]) -> str:
        if not memories:
            return ""
        lines = []
        for memory in memories[:8]:
            memory_type = memory.get("memory_type") or memory.get("type") or "memory"
            key = memory.get("key") or "unknown"
            value = memory.get("value")
            metadata = memory.get("metadata") or {}
            context = metadata.get("contextual_description")
            confidence = float(memory.get("confidence") or 0.7)
            prefix = "prefers" if memory.get("source") == "explicit_user_request" else "may prefer" if confidence < 0.75 else "has"
            line = f"- {memory_type}.{key}: user {prefix} {truncate(value, 220)}"
            if context:
                line += f" | context: {truncate(context, 180)}"
            lines.append(line)
        return "【User Career Memory】\n" + "\n".join(lines)

    def create_memory(self, user: User, memory: Dict[str, Any]) -> Dict[str, Any]:
        if self.db:
            now = datetime.utcnow()
            payload = self._prepare_memory_payload(user, memory)
            item = AgentMemory(
                memory_id=payload.get("memory_id") or f"mem_{uuid4().hex[:16]}",
                user_id=user.id,
                memory_type=payload.get("memory_type") or payload.get("type") or "explicit",
                key=payload.get("key") or "note",
                value=str(payload.get("value") or ""),
                source=payload.get("source") or "explicit_user_request",
                confidence=float(payload.get("confidence", 0.9)),
                priority=payload.get("priority", "high"),
                visibility=payload.get("visibility", "user_visible"),
                status=payload.get("status", "active"),
                applies_to_recommendations=bool(payload.get("applies_to_recommendations", True)),
                decision_reason=payload.get("decision_reason"),
                scope=payload.get("scope") or "career",
                source_refs=payload.get("source_refs") or [],
                source_event_ids=payload.get("source_event_ids") or [],
                summary=payload.get("summary"),
                keywords=payload.get("keywords") or [],
                tags=payload.get("tags") or [],
                importance=float(payload.get("importance") or 0.5),
                memory_strength=float(payload.get("memory_strength") or 0.5),
                retention_policy=payload.get("retention_policy") or "standard",
                valid_until=self._parse_datetime(payload.get("valid_until")),
                last_used_at=self._parse_datetime(payload.get("last_used_at")),
                use_count=int(payload.get("use_count") or 0),
                embedding=payload.get("embedding"),
                canonical_field=payload.get("canonical_field"),
                supersedes_memory_id=payload.get("supersedes_memory_id"),
                memory_level=payload.get("memory_level") or self._default_memory_level(payload),
                lifecycle_state=payload.get("lifecycle_state") or self._default_lifecycle_state(payload),
                parent_memory_id=payload.get("parent_memory_id"),
                version=int(payload.get("version") or 1),
                version_group_id=payload.get("version_group_id") or payload.get("canonical_field") or f"vg_{uuid4().hex[:12]}",
                last_reinforced_at=self._parse_datetime(payload.get("last_reinforced_at")),
                metadata_json=payload.get("metadata") or payload.get("metadata_json"),
                created_at=now,
                updated_at=now,
            )
            self.db.add(item)
            self.db.commit()
            self.db.refresh(item)
            serialized = self._serialize_memory(item)
            self._write_audit(
                user,
                operation="memory_created",
                actor=payload.get("source") or "system",
                memory_id=item.memory_id,
                event_id=(item.source_event_ids or [None])[0],
                reason=item.decision_reason,
                after=serialized,
                commit=True,
            )
            self._link_and_evolve_memory(user, item, allow_llm=not self.defer_external_ai)
            self._sync_memory_vector_index(item)
            if self.enable_external_ai and self.defer_external_ai:
                metadata = dict(item.metadata_json or {})
                metadata["link_evolution_pending"] = True
                item.metadata_json = metadata
                if metadata.get("contextual_description_pending"):
                    self._enqueue_memory_job(
                        user,
                        job_type="memory_note_refine",
                        target_type="memory",
                        target_id=item.memory_id,
                        payload={},
                        priority=30,
                    )
                self._enqueue_memory_job(
                    user,
                    job_type="link_refine",
                    target_type="memory",
                    target_id=item.memory_id,
                    payload={},
                    priority=40,
                )
                self.db.commit()
            return serialized

        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        now = datetime.utcnow().isoformat()
        item = {
            "memory_id": memory.get("memory_id") or f"mem_{len(memories) + 1}_{int(datetime.utcnow().timestamp())}",
            "user_id": user.id,
            "memory_type": memory.get("memory_type") or memory.get("type") or "explicit",
            "key": memory.get("key") or "note",
            "value": memory.get("value"),
            "source": memory.get("source") or "explicit_user_request",
            "confidence": memory.get("confidence", 0.9),
            "priority": memory.get("priority", "high"),
            "created_at": now,
            "updated_at": now,
            "status": memory.get("status", "active"),
            "visibility": memory.get("visibility", "user_visible"),
            "decision_reason": memory.get("decision_reason"),
            "scope": memory.get("scope") or "career",
            "source_refs": memory.get("source_refs") or [],
            "source_event_ids": memory.get("source_event_ids") or [],
            "summary": memory.get("summary"),
            "keywords": memory.get("keywords") or extract_keywords(str(memory.get("value") or ""), limit=10),
            "tags": memory.get("tags") or [memory.get("memory_type") or memory.get("type") or "explicit"],
            "importance": memory.get("importance", 0.5),
            "memory_strength": memory.get("memory_strength", 0.5),
            "retention_policy": memory.get("retention_policy") or "standard",
            "valid_until": memory.get("valid_until"),
            "last_used_at": memory.get("last_used_at"),
            "use_count": memory.get("use_count", 0),
            "embedding": memory.get("embedding") or hash_embedding(str(memory.get("value") or "")),
            "canonical_field": memory.get("canonical_field"),
            "supersedes_memory_id": memory.get("supersedes_memory_id"),
            "memory_level": memory.get("memory_level") or "long_term",
            "lifecycle_state": memory.get("lifecycle_state") or "generated",
            "parent_memory_id": memory.get("parent_memory_id"),
            "version": memory.get("version") or 1,
            "version_group_id": memory.get("version_group_id"),
            "last_reinforced_at": memory.get("last_reinforced_at"),
        }
        memories.append(item)
        profile[self.MEMORY_KEY] = memories
        user.career_profile_data = json.dumps(profile, ensure_ascii=False)
        if self.db:
            self.db.commit()
        return item

    def update_memory(self, user: User, memory_id: str, patch: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        if self.db:
            memory = (
                self.db.query(AgentMemory)
                .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id == memory_id)
                .first()
            )
            if not memory or memory.status == "deleted":
                return None
            before = self._serialize_memory(memory)
            for key in (
                "memory_type", "key", "confidence", "priority", "visibility",
                "status", "scope", "canonical_field", "supersedes_memory_id",
                "summary", "importance", "memory_strength", "retention_policy",
                "memory_level", "lifecycle_state", "parent_memory_id",
                "version_group_id",
            ):
                if key in patch:
                    setattr(memory, key, patch[key])
            if "version" in patch:
                memory.version = int(patch.get("version") or memory.version or 1)
            if "type" in patch:
                memory.memory_type = patch["type"]
            if "value" in patch:
                memory.value = str(patch["value"] or "")
                memory.keywords = extract_keywords(memory.value, limit=12)
            if "applies_to_recommendations" in patch:
                memory.applies_to_recommendations = bool(patch["applies_to_recommendations"])
            elif patch.get("status") == "active":
                memory.applies_to_recommendations = True
            elif patch.get("status") == "candidate":
                memory.applies_to_recommendations = False
            elif patch.get("status") in {"archived", "superseded", "deleted"}:
                memory.applies_to_recommendations = False
            if "metadata" in patch or "metadata_json" in patch:
                memory.metadata_json = patch.get("metadata") or patch.get("metadata_json")
            if "source_refs" in patch:
                memory.source_refs = patch.get("source_refs") or []
            if "source_event_ids" in patch:
                memory.source_event_ids = patch.get("source_event_ids") or []
            if "keywords" in patch:
                memory.keywords = patch.get("keywords") or []
            if "tags" in patch:
                memory.tags = patch.get("tags") or []
            if "valid_until" in patch:
                memory.valid_until = self._parse_datetime(patch.get("valid_until"))
            if "last_reinforced_at" in patch:
                memory.last_reinforced_at = self._parse_datetime(patch.get("last_reinforced_at"))
            if "embedding" in patch:
                memory.embedding = patch.get("embedding")
            semantic_refresh_needed = any(
                key in patch
                for key in ("value", "key", "type", "memory_type", "summary", "metadata", "metadata_json")
            )
            if semantic_refresh_needed and "embedding" not in patch:
                supplied_metadata = patch.get("metadata") if isinstance(patch.get("metadata"), dict) else patch.get("metadata_json")
                preserve_context = isinstance(supplied_metadata, dict) and bool(supplied_metadata.get("contextual_description"))
                self._refresh_memory_semantics(
                    memory,
                    reason="user_edit",
                    allow_llm=not self.defer_external_ai,
                    preserve_contextual_description=preserve_context,
                )
            memory.updated_at = datetime.utcnow()
            memory.lifecycle_state = self._default_lifecycle_state({
                "status": memory.status,
                "use_count": memory.use_count,
                "lifecycle_state": memory.lifecycle_state,
            })
            self.db.commit()
            self.db.refresh(memory)
            self._sync_memory_vector_index(memory)
            serialized = self._serialize_memory(memory)
            self._write_audit(
                user,
                operation="memory_updated",
                actor=patch.get("actor") or "user",
                memory_id=memory.memory_id,
                reason=patch.get("decision_reason") or patch.get("reason"),
                before=before,
                after=serialized,
                commit=True,
            )
            if patch.get("status") == "active":
                self._link_and_evolve_memory(user, memory, allow_llm=not self.defer_external_ai)
                if self.enable_external_ai and self.defer_external_ai:
                    metadata = dict(memory.metadata_json or {})
                    metadata["link_evolution_pending"] = True
                    memory.metadata_json = metadata
                    if metadata.get("contextual_description_pending"):
                        self._enqueue_memory_job(
                            user,
                            job_type="memory_note_refine",
                            target_type="memory",
                            target_id=memory.memory_id,
                            payload={},
                            priority=30,
                        )
                    self._enqueue_memory_job(
                        user,
                        job_type="link_refine",
                        target_type="memory",
                        target_id=memory.memory_id,
                        payload={},
                        priority=40,
                    )
                    self.db.commit()
            return serialized

        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        for memory in memories:
            if memory.get("memory_id") == memory_id and memory.get("status", "active") != "deleted":
                for key in ("memory_type", "key", "value", "confidence", "priority", "visibility"):
                    if key in patch:
                        memory[key] = patch[key]
                memory["updated_at"] = datetime.utcnow().isoformat()
                user.career_profile_data = json.dumps(profile, ensure_ascii=False)
                self.db.commit()
                return memory
        return None

    def _parse_datetime(self, value: Any) -> Optional[datetime]:
        if isinstance(value, datetime):
            return value
        if not value:
            return None
        if isinstance(value, str):
            try:
                return datetime.fromisoformat(value.replace("Z", "+00:00")).replace(tzinfo=None)
            except ValueError:
                return None
        return None

    def archive_memory(self, user: User, memory_id: str) -> bool:
        return self._set_memory_status(user, memory_id, "archived")

    def delete_memory(self, user: User, memory_id: str) -> bool:
        return self._set_memory_status(user, memory_id, "deleted")

    def purge_memory(self, user: User, memory_id: str, include_source_events: bool = False) -> bool:
        if not self.db:
            return False
        memory = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id == memory_id)
            .first()
        )
        if not memory:
            return False
        source_event_ids = [str(item) for item in (memory.source_event_ids or []) if str(item or "").strip()]
        self._purge_memory_graph_references(user, memory_id, source_event_ids)
        self.db.query(AgentMemoryLink).filter(
            AgentMemoryLink.user_id == user.id,
            or_(
                AgentMemoryLink.from_memory_id == memory_id,
                AgentMemoryLink.to_memory_id == memory_id,
            ),
        ).delete(synchronize_session=False)
        self.db.query(AgentMemoryAuditLog).filter(
            AgentMemoryAuditLog.user_id == user.id,
            AgentMemoryAuditLog.memory_id == memory_id,
        ).delete(synchronize_session=False)
        if source_event_ids:
            if include_source_events:
                self.db.query(AgentMemoryAuditLog).filter(
                    AgentMemoryAuditLog.user_id == user.id,
                    AgentMemoryAuditLog.event_id.in_(source_event_ids),
                ).delete(synchronize_session=False)
                self.db.query(AgentMemoryEvent).filter(
                    AgentMemoryEvent.user_id == user.id,
                    AgentMemoryEvent.event_id.in_(source_event_ids),
                ).delete(synchronize_session=False)
                episodes = (
                    self.db.query(AgentMemoryEpisode)
                    .filter(AgentMemoryEpisode.user_id == user.id)
                    .all()
                )
                for episode in episodes:
                    event_ids = [item for item in (episode.event_ids or []) if item not in source_event_ids]
                    if len(event_ids) != len(episode.event_ids or []):
                        episode.event_ids = event_ids
                        episode.summary = "[purged_memory_source_removed]"
                        metadata = dict(episode.metadata_json or {})
                        metadata["source_event_purged_at"] = datetime.utcnow().isoformat()
                        episode.metadata_json = metadata
                        episode.updated_at = datetime.utcnow()
            else:
                self.db.query(AgentMemoryEvent).filter(
                    AgentMemoryEvent.user_id == user.id,
                    AgentMemoryEvent.event_id.in_(source_event_ids),
                ).update({
                    AgentMemoryEvent.text: "[purged_memory_source_redacted]",
                    AgentMemoryEvent.payload_json: {"purged": True, "reason": "memory_hard_purge"},
                    AgentMemoryEvent.embedding: None,
                    AgentMemoryEvent.privacy_level: "redacted",
                    AgentMemoryEvent.retention_policy: "purged",
                }, synchronize_session=False)
        self.db.delete(memory)
        self._delete_memory_vector_index(memory_id)
        self.db.commit()
        return True

    def _purge_memory_graph_references(
        self,
        user: User,
        memory_id: str,
        source_event_ids: Sequence[str],
    ) -> None:
        purged_memory_ids = {str(memory_id)}
        purged_event_ids = {str(item) for item in source_event_ids or [] if str(item or "").strip()}
        now = datetime.utcnow()
        rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id != memory_id)
            .all()
        )
        for row in rows:
            changed = False
            before_refs = list(row.source_refs or [])
            row.source_refs = self._redact_purged_refs(row.source_refs or [], purged_memory_ids, purged_event_ids)
            if row.source_refs != before_refs:
                changed = True
            before_events = list(row.source_event_ids or [])
            row.source_event_ids = [event_id for event_id in before_events if str(event_id) not in purged_event_ids]
            if row.source_event_ids != before_events:
                changed = True
            metadata = dict(row.metadata_json or {})
            redacted_metadata = self._redact_purged_refs(metadata, purged_memory_ids, purged_event_ids)
            if redacted_metadata != metadata:
                redacted_metadata["purged_reference_removed_at"] = now.isoformat()
                row.metadata_json = redacted_metadata
                changed = True
            parsed_value = safe_json_loads(row.value, None)
            if isinstance(parsed_value, (dict, list)):
                redacted_value = self._redact_purged_refs(parsed_value, purged_memory_ids, purged_event_ids)
                if redacted_value != parsed_value:
                    row.value = json.dumps(redacted_value, ensure_ascii=False, sort_keys=True)
                    changed = True
            if changed:
                row.updated_at = now
                self._sync_memory_vector_index(row)

        episodes = self.db.query(AgentMemoryEpisode).filter(AgentMemoryEpisode.user_id == user.id).all()
        for episode in episodes:
            changed = False
            before_event_ids = list(episode.event_ids or [])
            episode.event_ids = [event_id for event_id in before_event_ids if str(event_id) not in purged_event_ids]
            if episode.event_ids != before_event_ids:
                changed = True
            metadata = dict(episode.metadata_json or {})
            redacted_metadata = self._redact_purged_refs(metadata, purged_memory_ids, purged_event_ids)
            if redacted_metadata != metadata:
                redacted_metadata["purged_reference_removed_at"] = now.isoformat()
                episode.metadata_json = redacted_metadata
                changed = True
            if changed:
                episode.summary = "[purged_reference_removed]"
                episode.updated_at = now

        audits = self.db.query(AgentMemoryAuditLog).filter(AgentMemoryAuditLog.user_id == user.id).all()
        for audit in audits:
            changed = False
            before_json = audit.before_json
            after_json = audit.after_json
            redacted_before = self._redact_purged_refs(before_json, purged_memory_ids, purged_event_ids)
            redacted_after = self._redact_purged_refs(after_json, purged_memory_ids, purged_event_ids)
            if redacted_before != before_json:
                audit.before_json = redacted_before
                changed = True
            if redacted_after != after_json:
                audit.after_json = redacted_after
                changed = True
            if changed:
                audit.reason = "[purged_reference_removed]"

    def _redact_purged_refs(
        self,
        value: Any,
        purged_memory_ids: set,
        purged_event_ids: set,
    ) -> Any:
        if isinstance(value, list):
            result = []
            for item in value:
                redacted = self._redact_purged_refs(item, purged_memory_ids, purged_event_ids)
                if redacted == "__purged_ref_removed__":
                    continue
                result.append(redacted)
            return result
        if isinstance(value, dict):
            for ref_key in ("memory_id", "source_id", "event_id"):
                ref_value = str(value.get(ref_key) or "")
                if ref_key in {"memory_id", "source_id"} and ref_value in purged_memory_ids:
                    return "__purged_ref_removed__"
                if ref_key == "event_id" and ref_value in purged_event_ids:
                    return "__purged_ref_removed__"
            result = {}
            for key, item in value.items():
                if key in {"source_event_ids", "event_ids"} and isinstance(item, list):
                    result[key] = [event_id for event_id in item if str(event_id) not in purged_event_ids]
                    continue
                redacted = self._redact_purged_refs(item, purged_memory_ids, purged_event_ids)
                if redacted != "__purged_ref_removed__":
                    result[key] = redacted
            return result
        if isinstance(value, str):
            if value in purged_memory_ids or value in purged_event_ids:
                return "__purged_ref_removed__"
        return value

    def _set_memory_status(self, user: User, memory_id: str, status: str) -> bool:
        if self.db:
            memory = (
                self.db.query(AgentMemory)
                .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id == memory_id)
                .first()
            )
            if not memory:
                return False
            before = self._serialize_memory(memory)
            memory.status = status
            if status in {"archived", "superseded", "deleted"}:
                memory.applies_to_recommendations = False
                memory.lifecycle_state = "archived" if status == "archived" else status
            elif status == "active":
                memory.applies_to_recommendations = True
                memory.lifecycle_state = "activated"
            elif status == "candidate":
                memory.lifecycle_state = "generated"
            memory.updated_at = datetime.utcnow()
            self._sync_memory_vector_index(memory)
            self.db.commit()
            self._write_audit(
                user,
                operation=f"memory_{status}",
                actor="user",
                memory_id=memory.memory_id,
                before=before,
                after=self._serialize_memory(memory),
                commit=True,
            )
            return True

        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        for memory in memories:
            if memory.get("memory_id") == memory_id:
                memory["status"] = status
                memory["updated_at"] = datetime.utcnow().isoformat()
                user.career_profile_data = json.dumps(profile, ensure_ascii=False)
                if self.db:
                    self.db.commit()
                return True
        return False

    def should_save_memory(self, suggestion: Dict[str, Any]) -> bool:
        return self.classify_memory_suggestion(suggestion)[0] == "save"

    def classify_memory_suggestion(self, suggestion: Dict[str, Any]) -> Tuple[str, str]:
        """Return policy and reason for a memory suggestion.

        Policies:
        - save: explicit, high-confidence career memory can become active.
        - candidate: useful but inferred memory requires user confirmation.
        - block: sensitive, low-confidence, or off-scope memory is not persisted.
        """
        text = str(suggestion.get("value") or "")
        confidence = float(suggestion.get("confidence") or 0)
        source = suggestion.get("source") or ""
        memory_type = suggestion.get("memory_type") or suggestion.get("type") or ""

        if source == "privacy_guard":
            return "block", "敏感事件已脱敏，仅保留事件审计，不晋升为长期记忆。"
        if self._is_sensitive(text):
            return "block", "疑似敏感或高风险个人信息，不自动保存。"
        if confidence < 0.72:
            return "block", "置信度较低，仅作为本轮提示。"
        if memory_type not in self.MEMORY_TYPES:
            return "block", "不属于求职 Agent 的长期记忆范围。"
        if source == "explicit_user_request" and confidence >= 0.82:
            return "save", "用户明确要求或表达了长期偏好。"
        if confidence >= 0.80:
            return "candidate", "系统推断有价值，但需要用户确认后再长期使用。"
        return "block", "未达到候选记忆置信度。"

    def _is_sensitive(self, text: str) -> bool:
        return any(word in text for word in self.SENSITIVE_HINTS)

    def persist_autosaved_memories(self, user: User, suggestions: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        written, _candidates, _blocked = self.persist_memory_decisions(user, suggestions)
        return written

    def persist_memory_decisions(
        self,
        user: User,
        suggestions: List[Dict[str, Any]],
    ) -> Tuple[List[Dict[str, Any]], List[Dict[str, Any]], List[Dict[str, Any]]]:
        written: List[Dict[str, Any]] = []
        candidates: List[Dict[str, Any]] = []
        blocked: List[Dict[str, Any]] = []
        existing = self.list_user_memories(user, statuses=self.MANAGEABLE_STATUSES)
        existing_keys = {
            (
                item.get("memory_type") or item.get("type"),
                item.get("key"),
                truncate(item.get("value"), 180),
            )
            for item in existing
        }
        for suggestion in suggestions:
            policy, policy_reason = self.classify_memory_suggestion(suggestion)
            decorated = dict(suggestion)
            decorated["policy"] = policy
            decorated["policy_reason"] = policy_reason

            if policy == "block":
                decorated["status"] = "blocked"
                decorated["auto_save"] = False
                decorated["decision_reason"] = decorated.get("decision_reason") or policy_reason
                blocked.append(decorated)
                continue

            dedupe_key = (
                suggestion.get("memory_type") or suggestion.get("type"),
                suggestion.get("key"),
                truncate(suggestion.get("value"), 180),
            )
            if dedupe_key in existing_keys:
                continue
            payload = dict(decorated)
            payload["source"] = payload.get("source") or "agent_auto_memory"

            if policy == "save":
                payload["status"] = "active"
                payload["applies_to_recommendations"] = True
                written.append(self.create_memory(user, payload))
            else:
                payload["status"] = "candidate"
                payload["priority"] = payload.get("priority") or "medium"
                payload["applies_to_recommendations"] = False
                payload["valid_until"] = (datetime.utcnow() + timedelta(days=30)).isoformat()
                candidates.append(self.create_memory(user, payload))
            existing_keys.add(dedupe_key)
        return written, candidates, blocked

    def _search_event_suggestions(
        self,
        user: User,
        event: AgentMemoryEvent,
        payload: Dict[str, Any],
        base: Dict[str, Any],
    ) -> List[Dict[str, Any]]:
        suggestions: List[Dict[str, Any]] = []
        query = str(payload.get("query") or payload.get("keyword") or "").strip()
        city = str(payload.get("city") or "").strip()
        remote = payload.get("remote") if "remote" in payload else payload.get("is_remote")
        if query and self._recent_payload_count(user, "job_search", ("query", "keyword"), query) >= 3:
            suggestions.append({
                **base,
                "type": "target_job",
                "key": "repeated_search_target",
                "value": f"用户近期多次搜索：{truncate(query, 120)}",
                "confidence": 0.82,
                "source": "agent_inference",
                "decision_reason": "重复搜索同类岗位，作为候选求职目标等待用户确认。",
            })
        if city and self._recent_payload_count(user, "job_search", ("city",), city) >= 3:
            suggestions.append({
                **base,
                "type": "preference",
                "key": "target_city_signal",
                "value": f"用户近期多次筛选城市：{city}",
                "confidence": 0.82,
                "source": "agent_inference",
                "decision_reason": "重复城市筛选，作为候选地点偏好等待用户确认。",
            })
        if remote is True and self._recent_payload_count(user, "job_search", ("remote", "is_remote"), True) >= 2:
            suggestions.append({
                **base,
                "type": "preference",
                "key": "remote_preference_signal",
                "value": "用户近期多次筛选远程职位。",
                "confidence": 0.81,
                "source": "agent_inference",
                "decision_reason": "重复远程筛选，作为候选工作方式偏好。",
            })
        return suggestions

    def _negative_feedback_suggestions(
        self,
        user: User,
        event: AgentMemoryEvent,
        payload: Dict[str, Any],
        base: Dict[str, Any],
    ) -> List[Dict[str, Any]]:
        reason = str(payload.get("reason") or "").strip()
        note = str(payload.get("note") or "").strip()
        reason_labels = {
            "salary_low": "薪资偏低",
            "location_bad": "地点不合适",
            "too_junior": "岗位太初级",
            "too_senior": "岗位太资深",
            "outsourcing": "排除外包/派遣",
            "company_bad": "公司不合适",
            "tech_stack_bad": "技术栈不匹配",
            "industry_bad": "行业不合适",
            "irrelevant": "不相关",
        }
        if reason in reason_labels:
            reason = reason_labels[reason]
        inferred_negative = []
        text_blob = " ".join(str(payload.get(key) or "") for key in ("title", "job_title", "company", "note", "reason"))
        if "外包" in text_blob or "派遣" in text_blob:
            inferred_negative.append("排除外包/派遣")
        if "薪资" in text_blob and any(word in text_blob for word in ["低", "少", "不够"]):
            inferred_negative.append("薪资偏低")
        if not reason and inferred_negative:
            reason = inferred_negative[0]
        if not reason and not note:
            return []
        count = self._recent_negative_reason_count(user, reason) if reason else 1
        if count < 2 and not payload.get("explicit"):
            return []
        label = reason or truncate(note, 80)
        return [{
            **base,
            "type": "preference",
            "key": "negative_job_preference",
            "value": truncate(f"用户多次对职位给出负反馈：{label}。{note}", 260),
            "confidence": 0.83,
            "source": "agent_inference",
            "decision_reason": "重复负反馈可作为候选排除偏好，需用户确认后长期用于推荐。",
            "tags": ["negative_signal", "recommendation_feedback"],
        }]

    def _positive_job_signal_suggestions(
        self,
        user: User,
        event: AgentMemoryEvent,
        payload: Dict[str, Any],
        base: Dict[str, Any],
    ) -> List[Dict[str, Any]]:
        title = str(payload.get("title") or payload.get("job_title") or "").strip()
        company = str(payload.get("company") or payload.get("company_name") or "").strip()
        city = str(payload.get("city") or "").strip()
        text = " ".join(part for part in [company, title, city] if part)
        if not title and not text:
            return []

        event_types = ["job_saved", "job_apply_clicked", "job_applied", "applied", "interested"]
        role_signal_count = self._recent_textual_event_count(user, event_types, title, days=45)
        if event.event_type in {"job_applied", "applied", "job_apply_clicked"}:
            role_signal_count += 1
        if role_signal_count < 2:
            return []
        return [{
            **base,
            "type": "target_job",
            "key": "positive_job_signal",
            "value": truncate(f"用户近期保存或申请了相似职位：{text}", 260),
            "confidence": 0.82,
            "source": "agent_inference",
            "decision_reason": "保存/申请是高价值正反馈，重复出现后晋升为候选目标画像。",
            "tags": ["positive_signal", "job_behavior"],
        }]

    def _prepare_memory_payload(self, user: User, memory: Dict[str, Any]) -> Dict[str, Any]:
        payload = dict(memory)
        memory_type = payload.get("memory_type") or payload.get("type") or "explicit"
        value = str(payload.get("value") or "")
        payload["memory_type"] = memory_type
        payload["summary"] = payload.get("summary") or truncate(value, 220)
        payload["keywords"] = payload.get("keywords") or extract_keywords(value, limit=12)
        payload["tags"] = payload.get("tags") or [memory_type, payload.get("key") or "note"]
        payload["importance"] = float(payload.get("importance") or self._importance_for_memory(payload))
        payload["memory_strength"] = float(payload.get("memory_strength") or self._strength_for_memory(payload))
        payload["canonical_field"] = payload.get("canonical_field") or f"{memory_type}.{payload.get('key') or 'note'}"
        payload["scope"] = payload.get("scope") if payload.get("scope") in self.MEMORY_SCOPES else self._scope_for_memory(payload)
        payload["memory_level"] = payload.get("memory_level") or self._default_memory_level(payload)
        payload["lifecycle_state"] = payload.get("lifecycle_state") or self._default_lifecycle_state(payload)
        payload["retention_policy"] = payload.get("retention_policy") or ("temporary" if payload.get("status") == "candidate" else "standard")
        self._mark_superseded_if_needed(user, payload)
        metadata = dict(payload.get("metadata") or payload.get("metadata_json") or {})
        allow_llm_note = not self.defer_external_ai or payload.get("source") == "explicit_user_request"
        llm_note = self._llm_memory_note(payload) if allow_llm_note else None
        if llm_note:
            if isinstance(llm_note.get("keywords"), list):
                payload["keywords"] = self._merge_limited(payload.get("keywords") or [], llm_note.get("keywords") or [], 12)
            if isinstance(llm_note.get("tags"), list):
                payload["tags"] = self._merge_limited(payload.get("tags") or [], llm_note.get("tags") or [], 12)
            if llm_note.get("contextual_description"):
                metadata["contextual_description"] = truncate(llm_note.get("contextual_description"), 520)
                metadata["contextual_description_source"] = "qwen_llm"
        metadata.setdefault("contextual_description", self._contextual_description_for_memory(payload))
        metadata.setdefault("applies_when", self._applies_when_for_memory(payload))
        metadata.setdefault("does_not_apply_when", self._does_not_apply_when_for_memory(payload))
        metadata.setdefault("contextual_description_source", "deterministic_fallback")
        metadata.setdefault("contextual_description_pending", bool(self.enable_external_ai and not llm_note and not allow_llm_note))
        payload["metadata"] = metadata
        if not payload.get("embedding"):
            embedding, embedding_backend = self._embed_text(
                f"{memory_type} {payload.get('key') or ''} {payload.get('summary') or ''} {value} {metadata.get('contextual_description') or ''}",
                text_type="document",
            )
            payload["embedding"] = embedding
            metadata["embedding_backend"] = embedding_backend
            metadata["embedding_dim"] = len(embedding)
            metadata["embedding_version"] = self.EMBEDDING_VERSION
            payload["metadata"] = metadata
        return payload

    def _refresh_memory_semantics(
        self,
        memory: AgentMemory,
        reason: str,
        allow_llm: bool = True,
        preserve_contextual_description: bool = False,
    ) -> None:
        payload = {
            "memory_id": memory.memory_id,
            "memory_type": memory.memory_type,
            "type": memory.memory_type,
            "key": memory.key,
            "value": memory.value,
            "source": memory.source,
            "confidence": memory.confidence,
            "priority": memory.priority,
            "status": memory.status,
            "scope": memory.scope,
            "summary": memory.summary or truncate(memory.value, 220),
            "keywords": memory.keywords or [],
            "tags": memory.tags or [],
            "canonical_field": memory.canonical_field,
            "metadata": dict(memory.metadata_json or {}),
        }
        metadata = dict(memory.metadata_json or {})
        llm_note = self._llm_memory_note(payload) if allow_llm else None
        if llm_note:
            if isinstance(llm_note.get("keywords"), list):
                memory.keywords = self._merge_limited(memory.keywords or [], llm_note.get("keywords") or [], 12)
            if isinstance(llm_note.get("tags"), list):
                memory.tags = self._merge_limited(memory.tags or [], llm_note.get("tags") or [], 12)
            if llm_note.get("contextual_description") and not preserve_contextual_description:
                metadata["contextual_description"] = truncate(llm_note.get("contextual_description"), 520)
                metadata["contextual_description_source"] = "qwen_llm"
                metadata["contextual_description_pending"] = False
        elif not preserve_contextual_description:
            metadata["contextual_description"] = self._contextual_description_for_memory(payload)
            metadata["contextual_description_source"] = "deterministic_fallback"
            metadata["contextual_description_pending"] = bool(self.enable_external_ai and not allow_llm)
        else:
            metadata.setdefault("contextual_description_source", "user_supplied")
            metadata["contextual_description_pending"] = False
        if not memory.keywords:
            memory.keywords = extract_keywords(str(memory.value or ""), limit=12)
        if not memory.tags:
            memory.tags = [memory.memory_type, memory.key or "note"]
        metadata.setdefault("applies_when", self._applies_when_for_memory(payload))
        metadata.setdefault("does_not_apply_when", self._does_not_apply_when_for_memory(payload))
        embedding, embedding_backend = self._embed_text(
            " ".join(str(part or "") for part in [
                memory.memory_type,
                memory.key,
                memory.summary,
                memory.value,
                metadata.get("contextual_description"),
            ]),
            text_type="document",
        )
        memory.embedding = embedding
        metadata["embedding_backend"] = embedding_backend
        metadata["embedding_dim"] = len(embedding)
        metadata["embedding_version"] = self.EMBEDDING_VERSION
        metadata["semantic_refreshed_at"] = datetime.utcnow().isoformat()
        metadata["semantic_refresh_reason"] = reason
        memory.metadata_json = metadata

    def _scope_for_memory(self, payload: Dict[str, Any]) -> str:
        memory_type = payload.get("memory_type") or payload.get("type")
        key = str(payload.get("key") or "")
        if memory_type == "resume_version":
            return "resume"
        if memory_type == "interview_history":
            return "interview"
        if memory_type in {"target_job", "salary_preference", "risk_preference"}:
            return "job_recommendation"
        if "negative" in key or "job" in key:
            return "job_recommendation"
        if memory_type == "conversation_summary":
            return "chat_personalization"
        return "career"

    def _default_memory_level(self, payload: Dict[str, Any]) -> str:
        memory_type = payload.get("memory_type") or payload.get("type")
        if payload.get("status") == "candidate" or memory_type == "conversation_summary":
            return "mid_term"
        if memory_type in {"behavior_pattern", "task"}:
            return "short_term"
        return "long_term"

    def _default_lifecycle_state(self, payload: Dict[str, Any]) -> str:
        status = payload.get("status")
        if status in {"archived", "superseded", "deleted"}:
            return "archived" if status == "archived" else status
        if payload.get("use_count"):
            return "activated"
        if status == "active":
            return "activated"
        return "generated"

    def _importance_for_memory(self, payload: Dict[str, Any]) -> float:
        if payload.get("priority") == "high":
            return 0.82
        if payload.get("source") == "explicit_user_request":
            return 0.90
        if payload.get("memory_type") in {"interview_history", "resume_version"}:
            return 0.72
        return 0.55

    def _strength_for_memory(self, payload: Dict[str, Any]) -> float:
        confidence = float(payload.get("confidence") or 0.7)
        source_boost = 0.15 if payload.get("source") == "explicit_user_request" else 0.0
        status_boost = 0.10 if payload.get("status") == "active" else -0.05
        return max(0.1, min(1.0, confidence * 0.65 + source_boost + status_boost))

    def _contextual_description_for_memory(self, payload: Dict[str, Any]) -> str:
        memory_type = payload.get("memory_type") or payload.get("type") or "memory"
        key = payload.get("key") or "note"
        value = truncate(payload.get("value"), 180)
        source = payload.get("source") or "system"
        policy = "用户明确表达" if source == "explicit_user_request" else "Jojo 从重复行为或高价值事件中推断"
        if memory_type in {"target_job", "goal"}:
            purpose = "用于判断职位、JD 匹配、职业规划和下一步行动是否贴近用户当前目标"
        elif memory_type in {"preference", "salary_preference", "risk_preference"}:
            purpose = "用于过滤推荐、解释排序、避免反复推荐用户不想看的选项"
        elif memory_type == "resume_version":
            purpose = "用于选择简历上下文、生成改写建议和匹配岗位要求"
        elif memory_type == "interview_history":
            purpose = "用于面试准备、复盘反馈和阶段判断"
        else:
            purpose = "用于个性化 Jojo 的求职对话和任务规划"
        return truncate(f"{policy}的 {memory_type}.{key} 记忆：{value}。这条记忆重要，因为它{purpose}。", 420)

    def _llm_memory_note(self, payload: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        if not self.enable_external_ai:
            return None
        result = self._call_memory_llm_json(
            system_prompt=(
                "你是 A-MEM 风格的 JobPal 记忆 note 构造器。"
                "只返回 JSON，不要 markdown。"
            ),
            user_prompt=(
                "请为这条求职记忆生成 JSON：contextual_description, keywords, tags。"
                "contextual_description 要说明为什么重要、何时适用、何时不适用。输入：\n"
                f"{json.dumps(payload, ensure_ascii=False, default=str)}"
            ),
        )
        return result if isinstance(result, dict) else None

    def _applies_when_for_memory(self, payload: Dict[str, Any]) -> str:
        memory_type = payload.get("memory_type") or payload.get("type")
        scope = payload.get("scope") or self._scope_for_memory(payload)
        if scope == "job_recommendation":
            return "职位推荐、搜索排序、JD 匹配、申请决策或解释为什么推荐/排除某职位时适用。"
        if scope == "resume":
            return "简历诊断、简历改写、JD 对齐和投递材料准备时适用。"
        if scope == "interview":
            return "面试准备、面试复盘、阶段推进和 follow-up 建议时适用。"
        if memory_type == "conversation_summary":
            return "同一求职主题的后续对话、短期计划和任务提醒时适用。"
        return "职业规划、求职目标澄清、个性化 Jojo 回复和跨端连续体验时适用。"

    def _does_not_apply_when_for_memory(self, payload: Dict[str, Any]) -> str:
        if payload.get("status") == "candidate":
            return "用户尚未确认这条候选记忆时，不应作为硬约束或长期画像依据。"
        if payload.get("source") != "explicit_user_request":
            return "只有单次弱行为、上下文已过期、或用户后来给出相反偏好时不适用。"
        if payload.get("memory_level") == "short_term":
            return "跨会话长期画像、长期推荐策略或用户明确否定后不适用。"
        return "用户明确更新/删除、上下文不属于求职场景，或该记忆与更高版本记忆冲突时不适用。"

    def _mark_superseded_if_needed(self, user: User, payload: Dict[str, Any]) -> None:
        if not self.db or payload.get("supersedes_memory_id"):
            return
        if payload.get("status") != "active" or payload.get("source") != "explicit_user_request":
            return
        canonical = payload.get("canonical_field")
        key = payload.get("key")
        memory_type = payload.get("memory_type")
        query = self.db.query(AgentMemory).filter(
            AgentMemory.user_id == user.id,
            AgentMemory.status == "active",
        )
        if canonical:
            query = query.filter(AgentMemory.canonical_field == canonical)
        else:
            query = query.filter(AgentMemory.key == key, AgentMemory.memory_type == memory_type)
        old = query.order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id)).first()
        if not old or truncate(old.value, 240) == truncate(payload.get("value"), 240):
            return
        before = self._serialize_memory(old)
        old.status = "superseded"
        old.lifecycle_state = "superseded"
        old.applies_to_recommendations = False
        old.updated_at = datetime.utcnow()
        payload["supersedes_memory_id"] = old.memory_id
        payload["parent_memory_id"] = old.memory_id
        payload["version_group_id"] = old.version_group_id or old.canonical_field or old.memory_id
        payload["version"] = int(old.version or 1) + 1
        self._write_audit(
            user,
            operation="memory_superseded",
            actor="system",
            memory_id=old.memory_id,
            reason="新显式记忆覆盖同一 canonical field 的旧记忆。",
            before=before,
            after=self._serialize_memory(old),
            commit=False,
        )

    def _link_and_evolve_memory(self, user: User, new_memory: AgentMemory, allow_llm: bool = True) -> None:
        if not self.db:
            return
        candidates = self._link_candidate_rows(user, new_memory)
        new_text = self._memory_row_text(new_memory)
        new_vector = new_memory.embedding or hash_embedding(new_text)
        scored: List[Tuple[float, AgentMemory]] = []
        for old in candidates:
            old_text = self._memory_row_text(old)
            old_vector = old.embedding or hash_embedding(old_text)
            keyword_overlap = len(set(new_memory.keywords or []) & set(old.keywords or []))
            score = max(0.0, cosine(new_vector, old_vector)) + min(0.3, keyword_overlap * 0.06)
            if new_memory.canonical_field and new_memory.canonical_field == old.canonical_field:
                score += 0.35
            if score >= 0.22:
                scored.append((score, old))

        changed = False
        for score, old in sorted(scored, key=lambda item: item[0], reverse=True)[:5]:
            if self._link_exists(user, new_memory.memory_id, old.memory_id):
                continue
            judgement = self._judge_memory_relation(new_memory, old, score, allow_llm=allow_llm)
            relation = judgement["relation_type"]
            link = AgentMemoryLink(
                link_id=f"link_{uuid4().hex[:16]}",
                user_id=user.id,
                from_memory_id=new_memory.memory_id,
                to_memory_id=old.memory_id,
                relation_type=relation,
                weight=round(min(1.0, score), 3),
                reason=judgement["reason"],
                judge_source="qwen_llm" if allow_llm and self.enable_external_ai else "heuristic",
                created_at=datetime.utcnow(),
            )
            self.db.add(link)
            changed = True
            if relation in {"same_thread", "supports", "caused_by"}:
                old.memory_strength = min(1.0, float(old.memory_strength or 0.5) + 0.04)
                old.keywords = self._merge_limited(old.keywords or [], new_memory.keywords or [], 16)
                old.tags = self._merge_limited(old.tags or [], new_memory.tags or [], 12)
                old.metadata_json = self._evolve_memory_metadata(old, new_memory, relation, judgement["reason"])
                old.updated_at = datetime.utcnow()
            elif relation in {"contradicts", "updates", "supersedes"}:
                old.metadata_json = self._evolve_memory_metadata(old, new_memory, relation, judgement["reason"])
                old.updated_at = datetime.utcnow()

        if changed:
            self.db.commit()

    def _link_candidate_rows(self, user: User, new_memory: AgentMemory) -> List[AgentMemory]:
        """Build a broad first-stage candidate pool for memory evolution.

        Until Jojo has a database-native vector index, this gives relation
        judging a better candidate set than "latest N": exact canonical matches,
        shared source events, and then a larger recent semantic pool.
        """
        base = self.db.query(AgentMemory).filter(
            AgentMemory.user_id == user.id,
            AgentMemory.memory_id != new_memory.memory_id,
            AgentMemory.status.in_(("active", "candidate", "superseded")),
        )
        candidates: List[AgentMemory] = []
        seen = set()

        def add_rows(rows: Sequence[AgentMemory]) -> None:
            for row in rows:
                if row.memory_id in seen:
                    continue
                seen.add(row.memory_id)
                candidates.append(row)

        if new_memory.canonical_field:
            add_rows(
                base.filter(AgentMemory.canonical_field == new_memory.canonical_field)
                .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
                .limit(40)
                .all()
            )

        source_event_ids = [str(item) for item in (new_memory.source_event_ids or []) if str(item or "").strip()]
        if source_event_ids:
            source_rows = (
                base.order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
                .limit(200)
                .all()
            )
            add_rows([
                row
                for row in source_rows
                if set(source_event_ids) & {str(item) for item in (row.source_event_ids or [])}
            ])

        add_rows(
            base.order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(240)
            .all()
        )
        return candidates[:260]

    def _link_exists(self, user: User, a: str, b: str) -> bool:
        return bool(
            self.db.query(AgentMemoryLink)
            .filter(
                AgentMemoryLink.user_id == user.id,
                or_(
                    (AgentMemoryLink.from_memory_id == a) & (AgentMemoryLink.to_memory_id == b),
                    (AgentMemoryLink.from_memory_id == b) & (AgentMemoryLink.to_memory_id == a),
                ),
            )
            .first()
        )

    def _link_between(self, user: User, a: str, b: str) -> Optional[AgentMemoryLink]:
        return (
            self.db.query(AgentMemoryLink)
            .filter(
                AgentMemoryLink.user_id == user.id,
                or_(
                    (AgentMemoryLink.from_memory_id == a) & (AgentMemoryLink.to_memory_id == b),
                    (AgentMemoryLink.from_memory_id == b) & (AgentMemoryLink.to_memory_id == a),
                ),
            )
            .first()
        )

    def _refine_memory_links_with_llm(self, user: User, memory: AgentMemory, limit: int = 5) -> int:
        if not self.db or not self.enable_external_ai:
            return 0
        candidates = self._link_candidate_rows(user, memory)
        existing_links = (
            self.db.query(AgentMemoryLink)
            .filter(
                AgentMemoryLink.user_id == user.id,
                or_(
                    AgentMemoryLink.from_memory_id == memory.memory_id,
                    AgentMemoryLink.to_memory_id == memory.memory_id,
                ),
            )
            .order_by(desc(AgentMemoryLink.weight), desc(AgentMemoryLink.created_at))
            .limit(limit)
            .all()
        )
        candidate_by_id = {row.memory_id: row for row in candidates}
        for link in existing_links:
            other_id = link.to_memory_id if link.from_memory_id == memory.memory_id else link.from_memory_id
            if other_id not in candidate_by_id:
                other = self.db.query(AgentMemory).filter(
                    AgentMemory.user_id == user.id,
                    AgentMemory.memory_id == other_id,
                ).first()
                if other:
                    candidate_by_id[other.memory_id] = other

        memory_text = self._memory_row_text(memory)
        memory_vector = memory.embedding or hash_embedding(memory_text)
        scored: List[Tuple[float, AgentMemory]] = []
        for other in candidate_by_id.values():
            other_text = self._memory_row_text(other)
            other_vector = other.embedding or hash_embedding(other_text)
            keyword_overlap = len(set(memory.keywords or []) & set(other.keywords or []))
            score = max(0.0, cosine(memory_vector, other_vector)) + min(0.3, keyword_overlap * 0.06)
            if memory.canonical_field and memory.canonical_field == other.canonical_field:
                score += 0.35
            scored.append((score, other))

        refined = 0
        for score, other in sorted(scored, key=lambda item: item[0], reverse=True)[:limit]:
            judgement = self._judge_memory_relation(memory, other, score, allow_llm=True)
            link = self._link_between(user, memory.memory_id, other.memory_id)
            before = self._serialize_link(link) if link else None
            if not link:
                link = AgentMemoryLink(
                    link_id=f"link_{uuid4().hex[:16]}",
                    user_id=user.id,
                    from_memory_id=memory.memory_id,
                    to_memory_id=other.memory_id,
                    created_at=datetime.utcnow(),
                )
                self.db.add(link)
            link.relation_type = judgement["relation_type"]
            link.weight = round(min(1.0, max(float(link.weight or 0.0), score)), 3)
            link.reason = judgement["reason"]
            link.judge_source = "qwen_llm"
            metadata = self._evolve_memory_metadata(other, memory, link.relation_type, link.reason)
            metadata["last_relation_judge_source"] = "qwen_llm"
            other.metadata_json = metadata
            other.updated_at = datetime.utcnow()
            self._write_audit(
                user,
                operation="memory_link_llm_refined",
                actor="memory_job",
                memory_id=memory.memory_id,
                reason=f"LLM relation judge refined link to {other.memory_id}.",
                before=before,
                after={
                    "link_id": link.link_id,
                    "from_memory_id": link.from_memory_id,
                    "to_memory_id": link.to_memory_id,
                    "relation_type": link.relation_type,
                    "weight": link.weight,
                    "reason": link.reason,
                    "judge_source": "qwen_llm",
                },
                commit=False,
            )
            refined += 1
        return refined

    def _memory_row_text(self, memory: AgentMemory) -> str:
        metadata = memory.metadata_json or {}
        return " ".join(str(part or "") for part in [
            memory.memory_type,
            memory.key,
            memory.summary,
            memory.value,
            metadata.get("contextual_description"),
            " ".join(memory.keywords or []),
            " ".join(memory.tags or []),
        ])

    def _judge_memory_relation(
        self,
        new_memory: AgentMemory,
        old_memory: AgentMemory,
        score: float,
        allow_llm: bool = True,
    ) -> Dict[str, str]:
        llm_judgement = self._llm_memory_relation_judge(new_memory, old_memory, score) if allow_llm else None
        if llm_judgement:
            return llm_judgement
        return self._heuristic_memory_relation(new_memory, old_memory, score)

    def _heuristic_memory_relation(self, new_memory: AgentMemory, old_memory: AgentMemory, score: float) -> Dict[str, str]:
        if new_memory.supersedes_memory_id == old_memory.memory_id:
            return {
                "relation_type": "updates",
                "reason": "新记忆显式替代同一 canonical field 的旧记忆，应作为更新版本使用。",
            }
        new_text = str(new_memory.value or "")
        old_text = str(old_memory.value or "")
        negative_terms = ("不要", "不想", "别再", "不推荐", "排除", "avoid", "don't")
        if any(term in new_text for term in negative_terms) != any(term in old_text for term in negative_terms):
            if new_memory.canonical_field and new_memory.canonical_field == old_memory.canonical_field:
                return {
                    "relation_type": "contradicts",
                    "reason": "两条记忆指向同一 canonical field，但一个是正向偏好、另一个是排除/否定偏好。",
                }
        if new_memory.source_event_ids and old_memory.source_event_ids:
            new_events = set(new_memory.source_event_ids or [])
            old_events = set(old_memory.source_event_ids or [])
            if new_events & old_events:
                return {
                    "relation_type": "same_thread",
                    "reason": "两条记忆来自同一事件或 episode 线索，属于同一求职线程。",
                }
            return {
                "relation_type": "caused_by",
                "reason": "两条记忆来自连续行为事件，新的偏好可能由旧的搜索/反馈行为触发。",
            }
        if new_memory.canonical_field and new_memory.canonical_field == old_memory.canonical_field:
            return {
                "relation_type": "updates",
                "reason": "两条记忆共享 canonical field，新记忆应被视为该字段的后续状态。",
            }
        if new_memory.memory_type == old_memory.memory_type:
            return {
                "relation_type": "supports",
                "reason": f"二阶段判断：向量召回分数 {round(score, 3)}，且两条记忆类型相同、关键词相互支持。",
            }
        return {
            "relation_type": "same_thread",
            "reason": f"二阶段判断：向量召回分数 {round(score, 3)}，语义接近但不构成覆盖或冲突。",
        }

    def _llm_memory_relation_judge(
        self,
        new_memory: AgentMemory,
        old_memory: AgentMemory,
        score: float,
    ) -> Optional[Dict[str, str]]:
        if not self.enable_external_ai:
            return None
        payload = {
            "allowed_relations": sorted(self.LINK_RELATIONS),
            "vector_recall_score": round(score, 4),
            "new_memory": self._memory_relation_payload(new_memory),
            "old_memory": self._memory_relation_payload(old_memory),
        }
        result = self._call_memory_llm_json(
            system_prompt=(
                "你是 A-MEM 的 memory evolution judge。"
                "判断两条 JobPal 求职记忆的关系，只返回 JSON。"
            ),
            user_prompt=(
                "请在 supports, contradicts, updates, supersedes, caused_by, same_thread 中选择 relation_type，"
                "并给出一句 reason。若新记忆让旧记忆过期，用 updates 或 supersedes；若冲突用 contradicts。输入：\n"
                f"{json.dumps(payload, ensure_ascii=False, default=str)}"
            ),
        )
        if not isinstance(result, dict):
            return None
        relation = str(result.get("relation_type") or "").strip()
        reason = str(result.get("reason") or "").strip()
        if relation not in self.LINK_RELATIONS or not reason:
            return None
        return {"relation_type": relation, "reason": truncate(reason, 500)}

    def _memory_relation_payload(self, memory: AgentMemory) -> Dict[str, Any]:
        return {
            "memory_id": memory.memory_id,
            "memory_type": memory.memory_type,
            "key": memory.key,
            "value": truncate(memory.value, 500),
            "summary": truncate(memory.summary, 260),
            "keywords": memory.keywords or [],
            "tags": memory.tags or [],
            "canonical_field": memory.canonical_field,
            "source_event_ids": memory.source_event_ids or [],
            "metadata": {
                key: value
                for key, value in (memory.metadata_json or {}).items()
                if key in {"contextual_description", "applies_when", "does_not_apply_when", "last_evolution_relation"}
            },
        }

    def _relation_between(self, new_memory: AgentMemory, old_memory: AgentMemory) -> str:
        return self._judge_memory_relation(new_memory, old_memory, 0.0)["relation_type"]

    def _evolve_memory_metadata(
        self,
        old_memory: AgentMemory,
        new_memory: AgentMemory,
        relation: str,
        reason: str,
    ) -> Dict[str, Any]:
        metadata = dict(old_memory.metadata_json or {})
        history = list(metadata.get("evolution_history") or [])
        history.append({
            "relation_type": relation,
            "memory_id": new_memory.memory_id,
            "reason": reason,
            "created_at": datetime.utcnow().isoformat(),
        })
        metadata["evolution_history"] = history[-12:]
        metadata["last_evolved_at"] = datetime.utcnow().isoformat()
        metadata["last_evolution_relation"] = relation
        metadata["last_evolution_reason"] = reason
        return metadata

    def _expand_with_linked_memories(self, user: User, selected: List[Dict[str, Any]], limit: int) -> List[Dict[str, Any]]:
        if not self.db or not selected or len(selected) >= limit:
            return selected[:limit]
        selected_ids = [item.get("memory_id") for item in selected if item.get("memory_id")]
        if not selected_ids:
            return selected[:limit]
        links = (
            self.db.query(AgentMemoryLink)
            .filter(
                AgentMemoryLink.user_id == user.id,
                or_(
                    AgentMemoryLink.from_memory_id.in_(selected_ids),
                    AgentMemoryLink.to_memory_id.in_(selected_ids),
                ),
            )
            .order_by(desc(AgentMemoryLink.weight), desc(AgentMemoryLink.created_at))
            .limit(20)
            .all()
        )
        linked_ids: List[str] = []
        for link in links:
            other = link.to_memory_id if link.from_memory_id in selected_ids else link.from_memory_id
            if other not in selected_ids and other not in linked_ids:
                linked_ids.append(other)
        if not linked_ids:
            return selected[:limit]
        rows = (
            self.db.query(AgentMemory)
            .filter(
                AgentMemory.user_id == user.id,
                AgentMemory.memory_id.in_(linked_ids),
                AgentMemory.status.in_(self.ACTIVE_STATUSES),
            )
            .all()
        )
        by_id = {row.memory_id: row for row in rows}
        output = list(selected)
        for memory_id in linked_ids:
            if len(output) >= limit:
                break
            row = by_id.get(memory_id)
            if row:
                output.append(self._serialize_memory(row))
        return output[:limit]

    def _write_audit(
        self,
        user: User,
        operation: str,
        actor: str = "system",
        memory_id: Optional[str] = None,
        event_id: Optional[str] = None,
        reason: Optional[str] = None,
        before: Optional[Dict[str, Any]] = None,
        after: Optional[Dict[str, Any]] = None,
        commit: bool = False,
    ) -> None:
        if not self.db:
            return
        self.db.add(AgentMemoryAuditLog(
            audit_id=f"audit_{uuid4().hex[:16]}",
            user_id=user.id,
            memory_id=memory_id,
            event_id=event_id,
            operation=operation,
            actor=actor,
            reason=reason,
            before_json=before,
            after_json=after,
            created_at=datetime.utcnow(),
        ))
        if commit:
            self.db.commit()

    def _merge_limited(self, current: List[Any], incoming: List[Any], limit: int) -> List[str]:
        result: List[str] = []
        seen = set()
        for value in list(current or []) + list(incoming or []):
            text = str(value or "").strip()
            if not text or text.lower() in seen:
                continue
            seen.add(text.lower())
            result.append(text)
            if len(result) >= limit:
                break
        return result

    def _memory_is_current(self, memory: Dict[str, Any]) -> bool:
        valid_until = self._parse_datetime(memory.get("valid_until"))
        if valid_until and valid_until < datetime.utcnow() and memory.get("status") in {"active", "candidate"}:
            return False
        return memory.get("status", "active") != "deleted"

    def run_maintenance(
        self,
        user: Optional[User] = None,
        now: Optional[datetime] = None,
        batch_size: int = 100,
        cursor_user_id: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Run deterministic memory maintenance jobs.

        This is the app-level background job entrypoint: close stale episodes,
        decay stale memory, archive expired candidates, and refresh portraits.
        """
        if not self.db:
            return {
                "episodes_closed": 0,
                "memories_archived": 0,
                "memories_decayed": 0,
                "portraits_updated": 0,
                "deferred_ai_processed": {"episodes_refined": 0, "memory_notes_refined": 0, "links_refined": 0},
                "failed_users": [],
                "next_cursor_user_id": None,
            }
        now = now or datetime.utcnow()
        if user:
            users = [user]
            next_cursor_user_id = None
        else:
            user_ids = self._maintenance_user_ids(batch_size=batch_size, cursor_user_id=cursor_user_id)
            users = user_ids
            next_cursor_user_id = user_ids[-1] if len(user_ids) >= max(1, min(int(batch_size or 100), 500)) else None
        episodes_closed = 0
        memories_archived = 0
        memories_decayed = 0
        portraits_updated = 0
        deferred_ai_processed = {"episodes_refined": 0, "memory_notes_refined": 0, "links_refined": 0}
        failed_users: List[Dict[str, Any]] = []
        for target in users:
            target_user = target if isinstance(target, User) else self.db.query(User).filter(User.id == target).first()
            if not target_user:
                continue
            try:
                episodes_closed += self.close_stale_episodes(target_user, now=now)
                deferred = self.process_deferred_memory_ai(target_user, limit=30)
                for key in deferred_ai_processed:
                    deferred_ai_processed[key] += int(deferred.get(key) or 0)
                self._sync_missing_vector_indexes(target_user, limit=80)
                decay_result = self.decay_memories(target_user, now=now)
                memories_archived += decay_result["archived"]
                memories_decayed += decay_result["decayed"]
                if self.consolidate_career_portrait(target_user):
                    portraits_updated += 1
            except Exception as exc:
                self.db.rollback()
                failed_users.append({"user_id": getattr(target_user, "id", target), "error": truncate(str(exc), 240)})
        return {
            "episodes_closed": episodes_closed,
            "memories_archived": memories_archived,
            "memories_decayed": memories_decayed,
            "portraits_updated": portraits_updated,
            "deferred_ai_processed": deferred_ai_processed,
            "failed_users": failed_users,
            "next_cursor_user_id": next_cursor_user_id,
        }

    def _maintenance_user_ids(self, batch_size: int = 100, cursor_user_id: Optional[int] = None) -> List[int]:
        if not self.db:
            return []
        limit = max(1, min(int(batch_size or 100), 500))
        user_ids = set()
        for model in (AgentMemory, AgentMemoryEvent, AgentMemoryEpisode, AgentMemoryJob, AgentMemoryVectorIndex):
            query = self.db.query(model.user_id).distinct()
            if cursor_user_id is not None:
                query = query.filter(model.user_id > int(cursor_user_id))
            for row in query.order_by(model.user_id.asc()).limit(limit * 2).all():
                if row[0] is not None:
                    user_ids.add(int(row[0]))
        return sorted(user_ids)[:limit]

    def process_deferred_memory_ai(self, user: User, limit: int = 50) -> Dict[str, int]:
        if not self.db:
            return {"episodes_refined": 0, "memory_notes_refined": 0, "links_refined": 0}
        self._enqueue_legacy_pending_memory_jobs(user, limit=limit)
        if not self.enable_external_ai:
            return {"episodes_refined": 0, "memory_notes_refined": 0, "links_refined": 0}
        job_result = self.process_memory_jobs(user=user, limit=limit)
        return {
            "episodes_refined": int(job_result.get("episode_refine") or 0),
            "memory_notes_refined": int(job_result.get("memory_note_refine") or 0),
            "links_refined": int(job_result.get("link_refine") or 0),
        }

    def _enqueue_legacy_pending_memory_jobs(self, user: User, limit: int = 50) -> None:
        if not self.db:
            return
        limit = max(1, min(int(limit or 50), 100))
        episode_rows = (
            self.db.query(AgentMemoryEpisode)
            .filter(AgentMemoryEpisode.user_id == user.id)
            .order_by(desc(AgentMemoryEpisode.updated_at), desc(AgentMemoryEpisode.id))
            .limit(limit * 3)
            .all()
        )
        for episode in episode_rows:
            metadata = episode.metadata_json or {}
            if metadata.get("llm_refinement_pending"):
                self._enqueue_memory_job(
                    user,
                    job_type="episode_refine",
                    target_type="episode",
                    target_id=episode.episode_id,
                    payload={},
                    priority=35,
                )

        memory_rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.status.in_(("active", "candidate")))
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(limit * 4)
            .all()
        )
        for memory in memory_rows:
            metadata = memory.metadata_json or {}
            if metadata.get("contextual_description_pending"):
                self._enqueue_memory_job(
                    user,
                    job_type="memory_note_refine",
                    target_type="memory",
                    target_id=memory.memory_id,
                    payload={},
                    priority=30,
                )
            if metadata.get("link_evolution_pending"):
                self._enqueue_memory_job(
                    user,
                    job_type="link_refine",
                    target_type="memory",
                    target_id=memory.memory_id,
                    payload={},
                    priority=40,
                )

    def process_memory_jobs(self, user: Optional[User] = None, limit: int = 50) -> Dict[str, Any]:
        if not self.db:
            return {"completed": 0, "failed": 0, "dead_lettered": 0}
        now = datetime.utcnow()
        limit = max(1, min(int(limit or 50), 200))
        query = self.db.query(AgentMemoryJob).filter(
            AgentMemoryJob.status.in_(("queued", "failed")),
            AgentMemoryJob.run_after <= now,
        )
        if user:
            query = query.filter(AgentMemoryJob.user_id == user.id)
        jobs = (
            query.order_by(AgentMemoryJob.priority.asc(), AgentMemoryJob.run_after.asc(), AgentMemoryJob.id.asc())
            .limit(limit)
            .all()
        )
        worker_id = f"worker_{uuid4().hex[:10]}"
        counts: Dict[str, Any] = {"completed": 0, "failed": 0, "dead_lettered": 0}
        for job in jobs:
            job.status = "running"
            job.locked_at = now
            job.locked_by = worker_id
            job.updated_at = now
            self.db.commit()
            job_user = self.db.query(User).filter(User.id == job.user_id).first()
            if not job_user:
                job.status = "dead_letter"
                job.error = "user_not_found"
                job.updated_at = datetime.utcnow()
                counts["dead_lettered"] += 1
                self.db.commit()
                continue
            try:
                result = self._execute_memory_job(job_user, job)
                job.status = "completed"
                job.result_json = result or {}
                job.error = None
                job.locked_at = None
                job.locked_by = None
                job.updated_at = datetime.utcnow()
                counts["completed"] += 1
                counts[job.job_type] = int(counts.get(job.job_type) or 0) + 1
                self.db.commit()
            except Exception as exc:
                self.db.rollback()
                job = self.db.query(AgentMemoryJob).filter(AgentMemoryJob.id == job.id).first()
                if not job:
                    continue
                attempts = int(job.attempt_count or 0) + 1
                job.attempt_count = attempts
                job.error = truncate(str(exc), 1200)
                job.locked_at = None
                job.locked_by = None
                if attempts >= int(job.max_attempts or 5):
                    job.status = "dead_letter"
                    counts["dead_lettered"] += 1
                else:
                    job.status = "failed"
                    delay_minutes = min(360, 2 ** max(0, attempts - 1))
                    job.run_after = datetime.utcnow() + timedelta(minutes=delay_minutes)
                    counts["failed"] += 1
                job.updated_at = datetime.utcnow()
                self.db.commit()
        return counts

    def _execute_memory_job(self, user: User, job: AgentMemoryJob) -> Dict[str, Any]:
        if job.job_type == "episode_refine":
            return self._execute_episode_refine_job(user, job)
        if job.job_type == "memory_note_refine":
            return self._execute_memory_note_refine_job(user, job)
        if job.job_type == "link_refine":
            return self._execute_link_refine_job(user, job)
        if job.job_type == "portrait_canonicalize":
            return self._execute_portrait_canonicalize_job(user, job)
        if job.job_type == "vector_reindex":
            memory = self._memory_row_by_id(user, job.target_id)
            if memory:
                self._sync_memory_vector_index(memory)
            return {"indexed": bool(memory)}
        return {"skipped": True, "reason": f"unknown_job_type:{job.job_type}"}

    def _memory_row_by_id(self, user: User, memory_id: Optional[str]) -> Optional[AgentMemory]:
        if not self.db or not memory_id:
            return None
        return (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id == str(memory_id))
            .first()
        )

    def _execute_episode_refine_job(self, user: User, job: AgentMemoryJob) -> Dict[str, Any]:
        episode = (
            self.db.query(AgentMemoryEpisode)
            .filter(AgentMemoryEpisode.user_id == user.id, AgentMemoryEpisode.episode_id == job.target_id)
            .first()
        )
        if not episode:
            return {"skipped": True, "reason": "episode_not_found"}
        before = self._serialize_episode(episode)
        metadata = dict(episode.metadata_json or {})
        fields = metadata.get("episode_fields") or self._episode_fields(episode.episode_type, episode.signals_json or {})
        llm_episode = self._llm_episode_builder(episode.episode_type, episode.signals_json or {}, fields)
        if not llm_episode:
            raise RuntimeError("llm_episode_builder_empty")
        fields = {**fields, **(llm_episode.get("episode_fields") or {})}
        episode.summary = truncate(llm_episode.get("summary") or self._episode_summary(episode.episode_type, episode.signals_json or {}, fields), 1200)
        metadata["episode_fields"] = fields
        metadata["episode_builder_source"] = "qwen_llm"
        metadata["llm_refinement_pending"] = False
        metadata["llm_refined_at"] = datetime.utcnow().isoformat()
        episode.metadata_json = metadata
        episode.updated_at = datetime.utcnow()
        self._write_audit(
            user,
            operation="episode_llm_refined",
            actor="memory_job",
            event_id=(episode.event_ids or [None])[0],
            reason="Queued LLM episode builder refined deterministic summary.",
            before=before,
            after=self._serialize_episode(episode),
            commit=False,
        )
        return {"episode_id": episode.episode_id}

    def _execute_memory_note_refine_job(self, user: User, job: AgentMemoryJob) -> Dict[str, Any]:
        memory = self._memory_row_by_id(user, job.target_id)
        if not memory:
            return {"skipped": True, "reason": "memory_not_found"}
        before = self._serialize_memory(memory)
        self._refresh_memory_semantics(
            memory,
            reason="queued_llm_note_refinement",
            allow_llm=True,
            preserve_contextual_description=False,
        )
        self._sync_memory_vector_index(memory)
        self._write_audit(
            user,
            operation="memory_note_llm_refined",
            actor="memory_job",
            memory_id=memory.memory_id,
            reason="Queued LLM note builder refreshed contextual description and embedding.",
            before=before,
            after=self._serialize_memory(memory),
            commit=False,
        )
        return {"memory_id": memory.memory_id}

    def _execute_link_refine_job(self, user: User, job: AgentMemoryJob) -> Dict[str, Any]:
        memory = self._memory_row_by_id(user, job.target_id)
        if not memory:
            return {"skipped": True, "reason": "memory_not_found"}
        refined = self._refine_memory_links_with_llm(user, memory)
        metadata = dict(memory.metadata_json or {})
        metadata["link_evolution_pending"] = False
        metadata["link_evolution_refined_at"] = datetime.utcnow().isoformat()
        memory.metadata_json = metadata
        return {"memory_id": memory.memory_id, "links_refined": refined}

    def _execute_portrait_canonicalize_job(self, user: User, job: AgentMemoryJob) -> Dict[str, Any]:
        portrait = self._active_career_portrait(user)
        memory_id = portrait.get("memory_id") if portrait else job.target_id
        memory = self._memory_row_by_id(user, memory_id)
        if not memory:
            return {"skipped": True, "reason": "portrait_not_found"}
        profile = safe_json_loads(memory.value, {})
        if not isinstance(profile, dict):
            return {"skipped": True, "reason": "portrait_value_not_json"}
        llm_profile = self._llm_career_portrait_canonicalizer(profile)
        if not isinstance(llm_profile, dict):
            raise RuntimeError("portrait_canonicalizer_empty")
        before = self._serialize_memory(memory)
        profile.update({key: value for key, value in llm_profile.items() if value is not None})
        profile["canonicalizer_source"] = "qwen_llm"
        profile["portrait_material_hash"] = self._portrait_material_hash(profile)
        memory.value = json.dumps(profile, ensure_ascii=False, sort_keys=True)
        memory.summary = profile.get("summary") or memory.summary
        memory.keywords = profile.get("keywords") or memory.keywords
        metadata = dict(memory.metadata_json or {})
        metadata["portrait_canonicalized_at"] = datetime.utcnow().isoformat()
        memory.metadata_json = metadata
        memory.updated_at = datetime.utcnow()
        self._refresh_memory_semantics(memory, reason="portrait_canonicalized", allow_llm=False)
        self._sync_memory_vector_index(memory)
        self._write_audit(
            user,
            operation="career_portrait_canonicalized",
            actor="memory_job",
            memory_id=memory.memory_id,
            reason="Queued LLM canonicalizer normalized career portrait fields.",
            before=before,
            after=self._serialize_memory(memory),
            commit=False,
        )
        return {"memory_id": memory.memory_id}

    def _sync_missing_vector_indexes(self, user: User, limit: int = 100) -> int:
        if not self.db:
            return 0
        indexed_ids = {
            row[0]
            for row in self.db.query(AgentMemoryVectorIndex.memory_id)
            .filter(AgentMemoryVectorIndex.user_id == user.id)
            .limit(5000)
            .all()
        }
        rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.status != "deleted")
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(max(1, min(limit, 500)))
            .all()
        )
        synced = 0
        for memory in rows:
            if memory.memory_id not in indexed_ids:
                self._sync_memory_vector_index(memory)
                synced += 1
        if synced:
            self.db.commit()
        return synced

    def _legacy_process_deferred_memory_ai(self, user: User, limit: int = 50) -> Dict[str, int]:
        """Legacy inline processor retained for reference during queue migration."""
        limit = max(1, min(int(limit or 50), 100))
        episodes_refined = 0
        memory_notes_refined = 0
        links_refined = 0

        episode_rows = (
            self.db.query(AgentMemoryEpisode)
            .filter(AgentMemoryEpisode.user_id == user.id)
            .order_by(desc(AgentMemoryEpisode.updated_at), desc(AgentMemoryEpisode.id))
            .limit(limit * 3)
            .all()
        )
        for episode in episode_rows:
            metadata = dict(episode.metadata_json or {})
            if not metadata.get("llm_refinement_pending") or episodes_refined >= limit:
                continue
            before = self._serialize_episode(episode)
            fields = metadata.get("episode_fields") or self._episode_fields(episode.episode_type, episode.signals_json or {})
            llm_episode = self._llm_episode_builder(episode.episode_type, episode.signals_json or {}, fields)
            if not llm_episode:
                metadata["llm_refinement_last_attempt_at"] = datetime.utcnow().isoformat()
                metadata["llm_refinement_attempts"] = int(metadata.get("llm_refinement_attempts") or 0) + 1
                episode.metadata_json = metadata
                continue
            fields = {**fields, **(llm_episode.get("episode_fields") or {})}
            episode.summary = truncate(llm_episode.get("summary") or self._episode_summary(episode.episode_type, episode.signals_json or {}, fields), 1200)
            metadata["episode_fields"] = fields
            metadata["episode_builder_source"] = "qwen_llm"
            metadata["llm_refinement_pending"] = False
            metadata["llm_refined_at"] = datetime.utcnow().isoformat()
            episode.metadata_json = metadata
            episode.updated_at = datetime.utcnow()
            self._write_audit(
                user,
                operation="episode_llm_refined",
                actor="maintenance",
                event_id=(episode.event_ids or [None])[0],
                reason="Deferred LLM episode builder refined the deterministic summary.",
                before=before,
                after=self._serialize_episode(episode),
                commit=False,
            )
            episodes_refined += 1

        memory_rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.status.in_(("active", "candidate")))
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(limit * 4)
            .all()
        )
        for memory in memory_rows:
            metadata = dict(memory.metadata_json or {})
            if metadata.get("contextual_description_pending") and memory_notes_refined < limit:
                before = self._serialize_memory(memory)
                self._refresh_memory_semantics(
                    memory,
                    reason="deferred_llm_note_refinement",
                    allow_llm=True,
                    preserve_contextual_description=False,
                )
                self._write_audit(
                    user,
                    operation="memory_note_llm_refined",
                    actor="maintenance",
                    memory_id=memory.memory_id,
                    reason="Deferred LLM note builder refreshed contextual description and embedding.",
                    before=before,
                    after=self._serialize_memory(memory),
                    commit=False,
                )
                memory_notes_refined += 1
            metadata = dict(memory.metadata_json or {})
            if metadata.get("link_evolution_pending") and links_refined < limit:
                self._link_and_evolve_memory(user, memory, allow_llm=True)
                metadata = dict(memory.metadata_json or {})
                metadata["link_evolution_pending"] = False
                metadata["link_evolution_refined_at"] = datetime.utcnow().isoformat()
                memory.metadata_json = metadata
                links_refined += 1

        if episodes_refined or memory_notes_refined or links_refined:
            self.db.commit()
        return {
            "episodes_refined": episodes_refined,
            "memory_notes_refined": memory_notes_refined,
            "links_refined": links_refined,
        }

    def close_stale_episodes(self, user: User, now: Optional[datetime] = None, stale_hours: int = 6) -> int:
        if not self.db:
            return 0
        now = now or datetime.utcnow()
        cutoff = now - timedelta(hours=stale_hours)
        rows = (
            self.db.query(AgentMemoryEpisode)
            .filter(
                AgentMemoryEpisode.user_id == user.id,
                AgentMemoryEpisode.status == "open",
                AgentMemoryEpisode.end_at < cutoff,
            )
            .all()
        )
        for row in rows:
            before = self._serialize_episode(row)
            row.status = "closed"
            row.updated_at = now
            self._write_audit(
                user,
                operation="episode_closed",
                actor="maintenance",
                reason="Episode became stale and was closed for consolidation.",
                before=before,
                after=self._serialize_episode(row),
                commit=False,
            )
        if rows:
            self.db.commit()
        return len(rows)

    def decay_memories(self, user: User, now: Optional[datetime] = None) -> Dict[str, int]:
        if not self.db:
            return {"archived": 0, "decayed": 0}
        now = now or datetime.utcnow()
        rows = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.status.in_(("active", "candidate")))
            .all()
        )
        archived = 0
        decayed = 0
        for row in rows:
            before = self._serialize_memory(row)
            changed = False
            candidate_age_days = max(0, (now - (row.created_at or now)).days)
            behavior_candidate_expired = (
                row.status == "candidate"
                and (row.source or "") in {"agent_inference", "behavior_inference", "agent_auto_memory"}
                and candidate_age_days >= 14
            )
            if row.status == "candidate" and ((row.valid_until and row.valid_until < now) or behavior_candidate_expired):
                row.status = "archived"
                row.lifecycle_state = "archived"
                row.applies_to_recommendations = False
                archived += 1
                changed = True
            protected_explicit = (
                row.status == "active"
                and row.memory_level == "long_term"
                and row.source == "explicit_user_request"
            )
            if row.retention_policy not in {"frozen", "permanent"} and not protected_explicit:
                anchor = row.last_reinforced_at or row.last_used_at or row.updated_at or row.created_at or now
                days = max(0.0, (now - anchor).total_seconds() / 86400)
                if days >= 1:
                    current_strength = float(row.memory_strength or 0.5)
                    retention_window_days = max(3.0, current_strength * 45.0)
                    retention = math.exp(-days / retention_window_days)
                    new_strength = max(0.05, min(current_strength, retention))
                    metadata = dict(row.metadata_json or {})
                    metadata["retention_score"] = round(retention, 4)
                    metadata["retention_window_days"] = round(retention_window_days, 2)
                    metadata["last_decay_checked_at"] = now.isoformat()
                    row.metadata_json = metadata
                    if new_strength < current_strength:
                        row.memory_strength = new_strength
                        decayed += 1
                        changed = True
                if row.status == "active" and row.memory_strength < 0.12 and row.retention_policy == "temporary":
                    row.status = "archived"
                    row.lifecycle_state = "archived"
                    row.applies_to_recommendations = False
                    archived += 1
                    changed = True
            if changed:
                row.updated_at = now
                self._write_audit(
                    user,
                    operation="memory_lifecycle_updated",
                    actor="maintenance",
                    memory_id=row.memory_id,
                    reason="Decay, expiry, or lifecycle policy updated this memory.",
                    before=before,
                    after=self._serialize_memory(row),
                    commit=False,
                )
        if archived or decayed:
            self.db.commit()
        return {"archived": archived, "decayed": decayed}

    def consolidate_career_portrait(self, user: User) -> Optional[Dict[str, Any]]:
        if not self.db:
            return None
        memories = self.list_user_memories(user, statuses=("active",))
        episodes = self.list_user_episodes(user, limit=30)
        profile = self._build_career_portrait_payload(user, memories, episodes)
        if not profile:
            return None
        material_hash = self._portrait_material_hash(profile)
        profile["portrait_material_hash"] = material_hash
        existing = (
            self.db.query(AgentMemory)
            .filter(
                AgentMemory.user_id == user.id,
                AgentMemory.key == "career_portrait",
                AgentMemory.status == "active",
            )
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .first()
        )
        if existing:
            existing_profile = safe_json_loads(existing.value, {})
            existing_hash = (
                existing_profile.get("portrait_material_hash")
                if isinstance(existing_profile, dict)
                else None
            )
            if existing_hash == material_hash:
                canonicalizer_source = existing_profile.get("canonicalizer_source") if isinstance(existing_profile, dict) else None
                if self.enable_external_ai and self.defer_external_ai and canonicalizer_source != "qwen_llm":
                    self._enqueue_memory_job(
                        user,
                        job_type="portrait_canonicalize",
                        target_type="memory",
                        target_id=existing.memory_id,
                        payload={},
                        priority=60,
                    )
                return self._serialize_memory(existing)
        value = json.dumps(profile, ensure_ascii=False, sort_keys=True)
        payload = {
            "type": "profile",
            "key": "career_portrait",
            "value": value,
            "source": "career_portrait_consolidator",
            "confidence": profile.get("confidence", 0.82),
            "status": "active",
            "scope": "career",
            "summary": profile.get("summary"),
            "keywords": profile.get("keywords"),
            "tags": ["career_portrait", "consolidated", profile.get("current_stage") or profile.get("stage") or "unknown_stage"],
            "importance": 0.86,
            "memory_strength": 0.82,
            "retention_policy": "standard",
            "memory_level": "long_term",
            "source_refs": profile.get("source_refs"),
            "source_event_ids": profile.get("source_event_ids"),
            "canonical_field": "profile.career_portrait",
            "metadata": {
                "explanation": profile.get("explanation"),
                "contextual_description": "长期职业画像由 episodes 与 active 记忆合并生成，用于跨 iOS/Web 的 Jojo 个性化、推荐约束和阶段判断。",
                "evidence_count": profile.get("evidence_count"),
                "last_verified_at": profile.get("last_verified_at"),
                "portrait_material_hash": material_hash,
            },
        }
        if existing:
            updated = self.update_memory(user, existing.memory_id, {**payload, "actor": "career_portrait_consolidator"})
            if updated and self.enable_external_ai and self.defer_external_ai:
                self._enqueue_memory_job(
                    user,
                    job_type="portrait_canonicalize",
                    target_type="memory",
                    target_id=existing.memory_id,
                    payload={},
                    priority=60,
                )
            return updated
        created = self.create_memory(user, payload)
        if created and self.enable_external_ai and self.defer_external_ai:
            self._enqueue_memory_job(
                user,
                job_type="portrait_canonicalize",
                target_type="memory",
                target_id=created.get("memory_id"),
                payload={},
                priority=60,
            )
        return created

    def _portrait_material_hash(self, profile: Dict[str, Any]) -> str:
        stable = {
            key: value
            for key, value in (profile or {}).items()
            if key not in {"last_verified_at", "updated_at", "portrait_material_hash"}
        }
        return hashlib.sha1(json.dumps(stable, ensure_ascii=False, sort_keys=True, default=str).encode("utf-8")).hexdigest()

    def _build_career_portrait_payload(
        self,
        user: User,
        memories: List[Dict[str, Any]],
        episodes: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        active_without_portrait = [item for item in memories if item.get("key") != "career_portrait"]
        if not active_without_portrait and not episodes:
            return {}
        role_terms: List[str] = []
        cities: List[str] = []
        positive_signals: List[str] = []
        negative_signals: List[str] = []
        hard_constraints: List[str] = []
        soft_preferences: List[str] = []
        negative_constraints: List[str] = []
        field_evidence: Dict[str, List[Dict[str, Any]]] = {
            "target_roles": [],
            "target_cities": [],
            "hard_constraints": [],
            "soft_preferences": [],
            "negative_constraints": [],
        }
        source_refs: List[Dict[str, Any]] = []
        event_ids: List[str] = []
        for memory in active_without_portrait:
            text = str(memory.get("value") or "")
            if (memory.get("memory_type") or memory.get("type")) in {"goal", "target_job", "explicit"}:
                extracted_roles = self._extract_role_terms_for_portrait(text, limit=6)
                role_terms.extend(extracted_roles)
                field_evidence["target_roles"].extend(
                    self._field_evidence_refs(extracted_roles, "memory", memory, confidence=float(memory.get("confidence") or 0.7))
                )
            for city in ["北京", "上海", "深圳", "广州", "杭州", "成都", "武汉", "南京", "苏州", "远程"]:
                if city in text:
                    cities.append(city)
                    field_evidence["target_cities"].append(self._field_evidence_ref(city, "memory", memory, float(memory.get("confidence") or 0.7)))
            if "不要" in text or "不想" in text or "排除" in text or "外包" in text:
                negative_value = truncate(text, 140)
                negative_signals.append(truncate(text, 90))
                negative_constraints.append(negative_value)
                field_evidence["negative_constraints"].append(self._field_evidence_ref(negative_value, "memory", memory, float(memory.get("confidence") or 0.7)))
            elif memory.get("scope") == "job_recommendation":
                soft_value = truncate(text, 140)
                positive_signals.append(truncate(text, 90))
                soft_preferences.append(soft_value)
                field_evidence["soft_preferences"].append(self._field_evidence_ref(soft_value, "memory", memory, float(memory.get("confidence") or 0.7)))
            if any(word in text for word in ["必须", "只看", "不能", "不接受", "底线", "硬性"]):
                hard_value = truncate(text, 140)
                hard_constraints.append(hard_value)
                field_evidence["hard_constraints"].append(self._field_evidence_ref(hard_value, "memory", memory, float(memory.get("confidence") or 0.7)))
            source_refs.extend(memory.get("source_refs") or [{"type": "memory", "memory_id": memory.get("memory_id")}])
            event_ids.extend(memory.get("source_event_ids") or [])
        for episode in episodes:
            signals = episode.get("signals") or {}
            metadata = episode.get("metadata") or {}
            episode_fields = metadata.get("episode_fields") or {}
            episode_roles = self._extract_role_terms_for_portrait(
                " ".join((signals.get("queries") or []) + (signals.get("titles") or [])),
                limit=8,
            )
            role_terms.extend(episode_roles)
            cities.extend(signals.get("cities") or [])
            field_evidence["target_roles"].extend(self._field_evidence_refs(episode_roles, "episode", episode, confidence=0.72))
            field_evidence["target_cities"].extend(self._field_evidence_refs(signals.get("cities") or [], "episode", episode, confidence=0.72))
            if (signals.get("counts") or {}).get("job_saved") or (signals.get("counts") or {}).get("job_apply_clicked"):
                positive_signals.append(truncate(episode.get("summary"), 120))
                soft_value = truncate(episode_fields.get("next_intent") or episode.get("summary"), 140)
                soft_preferences.append(soft_value)
                field_evidence["soft_preferences"].append(self._field_evidence_ref(soft_value, "episode", episode, 0.72))
            if (signals.get("counts") or {}).get("job_not_interested"):
                negative_values = signals.get("negative_reasons") or [truncate(episode.get("summary"), 140)]
                negative_signals.extend(signals.get("negative_reasons") or [truncate(episode.get("summary"), 90)])
                negative_constraints.extend(negative_values)
                field_evidence["negative_constraints"].extend(self._field_evidence_refs(negative_values, "episode", episode, confidence=0.72))
            source_refs.append({"type": "episode", "episode_id": episode.get("episode_id"), "summary": episode.get("summary")})
            event_ids.extend(episode.get("event_ids") or [])
        role_terms = self._dedupe_terms(role_terms, 8)
        cities = self._dedupe_terms(cities, 6)
        hard_constraints = self._dedupe_terms(hard_constraints, 8)
        soft_preferences = self._dedupe_terms(soft_preferences or positive_signals, 10)
        negative_constraints = self._dedupe_terms(negative_constraints or negative_signals, 10)
        stage = self._infer_stage_from_episodes(episodes)
        summary_parts = []
        if role_terms:
            summary_parts.append(f"目标方向：{'、'.join(role_terms[:4])}")
        if cities:
            summary_parts.append(f"目标地点：{'、'.join(cities[:4])}")
        if positive_signals:
            summary_parts.append(f"近期正反馈 {len(positive_signals)} 条")
        if negative_signals:
            summary_parts.append(f"排除偏好 {len(negative_signals)} 条")
        summary = "；".join(summary_parts) or "用户处于求职探索阶段，Jojo 已积累初步行为线索。"
        explanation = f"由 {len(source_refs)} 条记忆/episode 合并生成，结合搜索、收藏、申请、反馈和显式表达。"
        evidence_count = len(source_refs)
        evidence_strength = min(1.0, round(0.35 + evidence_count * 0.06, 4))
        verified_at = datetime.utcnow().isoformat()
        profile = {
            "user_id": user.id,
            "stage": stage,
            "current_stage": stage,
            "target_roles": role_terms,
            "target_cities": cities,
            "hard_constraints": hard_constraints,
            "soft_preferences": soft_preferences[:10],
            "negative_constraints": negative_constraints[:10],
            "facts": {
                "current_stage": stage,
                "has_recent_applications": any((episode.get("signals") or {}).get("counts", {}).get("job_applied") for episode in episodes),
                "has_recent_interviews": stage == "interviewing",
            },
            "positive_signals": positive_signals[:8],
            "negative_signals": negative_signals[:8],
            "evidence_count": evidence_count,
            "evidence_strength": evidence_strength,
            "field_evidence": {key: value[:12] for key, value in field_evidence.items()},
            "last_verified_at": verified_at,
            "summary": summary,
            "explanation": explanation,
            "confidence": 0.86 if role_terms or positive_signals else 0.76,
            "keywords": self._dedupe_terms(role_terms + cities + ["求职画像", stage], 16),
            "source_refs": source_refs[:40],
            "source_event_ids": self._dedupe_terms(event_ids, 80),
            "updated_at": verified_at,
        }
        return self._canonicalize_career_portrait_profile(profile)

    def _extract_role_terms_for_portrait(self, text: str, limit: int = 8) -> List[str]:
        raw_terms = extract_keywords(text, limit=limit * 3)
        role_terms: List[str] = []
        for term in raw_terms:
            canonical = self._canonical_role_term(term)
            if canonical:
                role_terms.append(canonical)
        direct_patterns = [
            "AI 产品经理", "LLM Agent", "Agent 产品经理", "Agent 工程师",
            "后端工程师", "前端工程师", "算法工程师", "数据分析师",
            "机器学习工程师", "NLP 工程师", "产品经理",
        ]
        lower_text = str(text or "").lower()
        for pattern in direct_patterns:
            if pattern.lower() in lower_text:
                role_terms.insert(0, pattern)
        return self._dedupe_terms(role_terms, limit)

    def _canonical_role_term(self, term: Any) -> Optional[str]:
        text = str(term or "").strip()
        if not text:
            return None
        lowered = text.lower()
        if lowered in {item.lower() for item in self.ROLE_STOP_TERMS}:
            return None
        if len(text) < 2 or len(text) > 32:
            return None
        if not any(hint.lower() in lowered for hint in self.ROLE_HINT_TERMS):
            return None
        if text == "产品":
            return "产品经理"
        replacements = {
            "大模型": "LLM",
            "智能体": "Agent",
            "人工智能": "AI",
        }
        canonical = text
        for src, dst in replacements.items():
            if src in canonical:
                canonical = canonical.replace(src, dst)
        return canonical.strip()

    def _canonicalize_career_portrait_profile(self, profile: Dict[str, Any]) -> Dict[str, Any]:
        llm_profile = self._llm_career_portrait_canonicalizer(profile) if self.enable_external_ai and not self.defer_external_ai else None
        if isinstance(llm_profile, dict):
            profile.update({key: value for key, value in llm_profile.items() if value is not None})
            profile["canonicalizer_source"] = "qwen_llm"
            return profile

        aliases: Dict[str, List[str]] = {}
        canonical_roles: List[str] = []
        for role in profile.get("target_roles") or []:
            canonical = self._canonical_role_family(role)
            aliases.setdefault(canonical, [])
            if role != canonical:
                aliases[canonical].append(str(role))
            canonical_roles.append(canonical)
        profile["target_roles"] = self._dedupe_terms(canonical_roles, 8)
        profile["role_aliases"] = {key: self._dedupe_terms(value, 8) for key, value in aliases.items() if value}
        profile["canonicalizer_source"] = "deterministic_role_family_v1"
        profile["keywords"] = self._dedupe_terms((profile.get("target_roles") or []) + (profile.get("target_cities") or []) + ["求职画像", profile.get("current_stage")], 16)
        return profile

    def _canonical_role_family(self, role: Any) -> str:
        text = str(role or "").strip()
        if not text:
            return text
        key = re.sub(r"\s+", " ", text.lower()).replace(" ", "")
        spaced_key = re.sub(r"\s+", " ", text.lower())
        return self.ROLE_FAMILY_ALIASES.get(key) or self.ROLE_FAMILY_ALIASES.get(spaced_key) or text

    def _llm_career_portrait_canonicalizer(self, profile: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        result = self._call_memory_llm_json(
            system_prompt=(
                "你是 JobPal 的职业画像 canonicalizer。"
                "把同义 role/city/constraint 归并为稳定字段，只返回 JSON。"
            ),
            user_prompt=(
                "请规范化 target_roles、target_cities、hard_constraints、soft_preferences、negative_constraints，"
                "保留 role_aliases，并不要删除 evidence 字段。输入：\n"
                f"{json.dumps(profile, ensure_ascii=False, default=str)}"
            ),
        )
        return result if isinstance(result, dict) else None

    def _field_evidence_refs(
        self,
        values: Sequence[Any],
        source_type: str,
        source: Dict[str, Any],
        confidence: float,
    ) -> List[Dict[str, Any]]:
        return [
            self._field_evidence_ref(value, source_type, source, confidence)
            for value in values or []
            if str(value or "").strip()
        ]

    def _field_evidence_ref(
        self,
        value: Any,
        source_type: str,
        source: Dict[str, Any],
        confidence: float,
    ) -> Dict[str, Any]:
        source_id = source.get("memory_id") if source_type == "memory" else source.get("episode_id")
        return {
            "value": truncate(value, 140),
            "source_type": source_type,
            "source_id": source_id,
            "source_ref": {
                "type": source_type,
                "memory_id": source.get("memory_id") if source_type == "memory" else None,
                "episode_id": source.get("episode_id") if source_type == "episode" else None,
            },
            "confidence": round(max(0.0, min(1.0, confidence)), 4),
            "last_seen": source.get("updated_at") or source.get("end_at") or source.get("created_at"),
        }

    def _infer_stage_from_episodes(self, episodes: List[Dict[str, Any]]) -> str:
        counts: Dict[str, int] = {}
        for episode in episodes:
            for key, value in ((episode.get("signals") or {}).get("counts") or {}).items():
                counts[key] = counts.get(key, 0) + int(value or 0)
        if counts.get("interview_completed") or counts.get("interview_scheduled"):
            return "interviewing"
        if counts.get("job_applied") or counts.get("job_apply_clicked"):
            return "active_applying"
        if counts.get("job_saved"):
            return "shortlisting"
        return "exploring"

    def _dedupe_terms(self, values: Sequence[Any], limit: int) -> List[str]:
        result: List[str] = []
        seen = set()
        for value in values or []:
            text = str(value or "").strip()
            if not text or text.lower() in seen:
                continue
            seen.add(text.lower())
            result.append(text[:120])
            if len(result) >= limit:
                break
        return result

    def explain_memory(self, user: User, memory_id: str) -> Optional[Dict[str, Any]]:
        if not self.db:
            return None
        row = (
            self.db.query(AgentMemory)
            .filter(AgentMemory.user_id == user.id, AgentMemory.memory_id == memory_id)
            .first()
        )
        if not row:
            return None
        memory = self._serialize_memory(row)
        event_ids = memory.get("source_event_ids") or []
        events = []
        if event_ids:
            events = (
                self.db.query(AgentMemoryEvent)
                .filter(AgentMemoryEvent.user_id == user.id, AgentMemoryEvent.event_id.in_(event_ids))
                .order_by(desc(AgentMemoryEvent.occurred_at))
                .all()
            )
        audit = self.list_audit_logs(user, limit=20, memory_id=memory_id)
        why = memory.get("decision_reason") or memory.get("metadata", {}).get("explanation") or "Jojo 根据用户表达和行为信号生成了这条记忆。"
        return {
            "memory": memory,
            "why": why,
            "source_refs": memory.get("source_refs") or [],
            "source_events": [self._serialize_event(event) for event in events],
            "audit": audit,
            "version_chain": self._version_chain(user, row),
        }

    def _version_chain(self, user: User, memory: AgentMemory) -> List[Dict[str, Any]]:
        group = memory.version_group_id or memory.canonical_field
        if not group:
            return [self._serialize_memory(memory)]
        rows = (
            self.db.query(AgentMemory)
            .filter(
                AgentMemory.user_id == user.id,
                or_(AgentMemory.version_group_id == group, AgentMemory.canonical_field == memory.canonical_field),
            )
            .order_by(AgentMemory.version.asc(), AgentMemory.created_at.asc())
            .all()
        )
        return [self._serialize_memory(row) for row in rows]

    def handle_memory_command(self, user: User, text: str) -> Dict[str, Any]:
        clean = str(text or "").strip()
        if not clean:
            return {"action": "noop", "message": "没有收到记忆指令。"}
        if any(word in clean for word in ["别记", "不要记", "不要保存"]):
            self._write_audit(
                user,
                operation="memory_command_blocked_save",
                actor="user",
                reason=clean,
                commit=True,
            )
            return {"action": "blocked_save", "message": "Jojo 不会保存这条内容。"}
        if any(word in clean for word in ["忘记", "删除", "移除"]):
            target_text = clean
            for word in ["忘记", "删除", "移除", "帮我", "请", "这条", "这个", "所有", "全部", "关于", "相关", "记忆", "内容", "信息", "偏好"]:
                target_text = target_text.replace(word, " ")
            keywords = extract_keywords(target_text, limit=8)
            if not keywords:
                self._write_audit(
                    user,
                    operation="memory_command_needs_keyword",
                    actor="user",
                    reason=clean,
                    commit=True,
                )
                return {"action": "needs_keyword", "message": "请说明要忘记哪一类记忆，比如“忘记北京 Java”。"}
            archived = []
            for memory in self.list_user_memories(user, statuses=self.USER_VISIBLE_STATUSES):
                haystack = f"{memory.get('key')} {memory.get('value')} {' '.join(memory.get('keywords') or [])}"
                if any(keyword in haystack for keyword in keywords):
                    if self.archive_memory(user, memory.get("memory_id")):
                        archived.append(memory.get("memory_id"))
            return {"action": "archive_matching", "archived_memory_ids": archived, "message": f"已归档 {len(archived)} 条相关记忆。"}
        if "为什么" in clean or "why" in clean.lower():
            memories = self.search_memory(user, clean, "memory_update", limit=1)
            explanation = self.explain_memory(user, memories[0]["memory_id"]) if memories else None
            return {"action": "explain", "explanation": explanation}
        return {"action": "unknown", "message": "这条话不像记忆管理指令，Jojo 会按普通对话处理。"}

    def merge_anonymous_user(self, target_user: User, anonymous_provider_user_id: str) -> Dict[str, int]:
        if not self.db or not anonymous_provider_user_id:
            return {"events": 0, "episodes": 0, "memories": 0, "links": 0, "audits": 0}
        anonymous = (
            self.db.query(User)
            .filter(User.provider == "anonymous", User.provider_user_id == anonymous_provider_user_id)
            .first()
        )
        if not anonymous or anonymous.id == target_user.id:
            return {"events": 0, "episodes": 0, "memories": 0, "links": 0, "audits": 0}
        counts = {}
        for model, name in (
            (AgentMemoryEvent, "events"),
            (AgentMemoryEpisode, "episodes"),
            (AgentMemory, "memories"),
            (AgentMemoryLink, "links"),
            (AgentMemoryAuditLog, "audits"),
        ):
            rows = self.db.query(model).filter(model.user_id == anonymous.id).all()
            counts[name] = len(rows)
            for row in rows:
                row.user_id = target_user.id
        self._write_audit(
            target_user,
            operation="anonymous_memory_merged",
            actor="system",
            reason=f"Merged anonymous provider_user_id={anonymous_provider_user_id}",
            after=counts,
            commit=False,
        )
        self.db.commit()
        self.consolidate_career_portrait(target_user)
        return counts

    def _event_text(self, event_type: str, payload: Dict[str, Any]) -> str:
        interesting_keys = [
            "query", "keyword", "city", "title", "job_title", "company",
            "company_name", "reason", "note", "feedback", "resume_name",
        ]
        parts = [event_type]
        for key in interesting_keys:
            value = payload.get(key)
            if value:
                parts.append(f"{key}={truncate(value, 120)}")
        return " | ".join(parts)

    def _recent_payload_count(
        self,
        user: User,
        event_type: str,
        fields: Sequence[str],
        value: Any,
        days: int = 30,
    ) -> int:
        if not self.db:
            return 0
        cutoff = datetime.utcnow() - timedelta(days=days)
        rows = (
            self.db.query(AgentMemoryEvent)
            .filter(
                AgentMemoryEvent.user_id == user.id,
                AgentMemoryEvent.event_type == event_type,
                AgentMemoryEvent.occurred_at >= cutoff,
            )
            .limit(200)
            .all()
        )
        count = 0
        for row in rows:
            payload = row.payload_json or {}
            for field in fields:
                if payload.get(field) == value:
                    count += 1
                    break
        return count

    def _recent_negative_reason_count(self, user: User, reason: str, days: int = 45) -> int:
        if not self.db:
            return 0
        cutoff = datetime.utcnow() - timedelta(days=days)
        rows = (
            self.db.query(AgentMemoryEvent)
            .filter(
                AgentMemoryEvent.user_id == user.id,
                AgentMemoryEvent.event_type.in_(["job_not_interested", "not_interested", "irrelevant"]),
                AgentMemoryEvent.occurred_at >= cutoff,
            )
            .limit(200)
            .all()
        )
        return sum(1 for row in rows if (row.payload_json or {}).get("reason") == reason)

    def _recent_textual_event_count(
        self,
        user: User,
        event_types: Sequence[str],
        needle: str,
        days: int = 45,
    ) -> int:
        if not self.db or not needle:
            return 0
        cutoff = datetime.utcnow() - timedelta(days=days)
        keywords = set(extract_keywords(needle, limit=4))
        rows = (
            self.db.query(AgentMemoryEvent)
            .filter(
                AgentMemoryEvent.user_id == user.id,
                AgentMemoryEvent.event_type.in_(list(event_types)),
                AgentMemoryEvent.occurred_at >= cutoff,
            )
            .limit(200)
            .all()
        )
        count = 0
        for row in rows:
            text = f"{row.text or ''} {json.dumps(row.payload_json or {}, ensure_ascii=False)}".lower()
            if any(keyword.lower() in text for keyword in keywords):
                count += 1
        return count

    def extract_memory_from_conversation(self, request: ChatRequest, intent: str) -> List[Dict[str, Any]]:
        text = request.message or ""
        suggestions = []
        negative_explicit = any(word in text for word in ["不要再", "别再", "不想看", "不推荐", "排除"])
        explicit = negative_explicit or any(word in text for word in ["记住", "以后都", "请保存", "不要再推荐", "我主要想", "我更想"])
        if explicit:
            key = "career_preference"
            memory_type = "explicit"
            if negative_explicit:
                key = "negative_job_preference"
                memory_type = "explicit"
            elif any(word in text for word in ["目标", "方向", "岗位", "想找"]):
                key = "target_role"
                memory_type = "goal"
            elif any(word in text for word in ["城市", "远程", "薪资", "大厂", "创业"]):
                key = "job_preference"
                memory_type = "preference"
            suggestions.append({
                "type": memory_type,
                "key": key,
                "value": truncate(text, 500),
                "confidence": 0.92,
                "source": "explicit_user_request",
                "auto_save": True,
                "decision_reason": "用户明确表达长期目标或偏好。",
            })
        elif intent in {"career_planning", "jd_matching", "interview_prep"} and any(
            word in text for word in ["目标", "偏好", "短板", "不会", "薄弱", "计划", "任务", "今天", "本周", "这周", "下周", "不想", "更想"]
        ):
            suggestions.append({
                "type": "conversation_summary",
                "key": f"last_{intent}_summary",
                "value": f"用户刚刚发起 {intent} 任务：{truncate(text, 220)}",
                "confidence": 0.84,
                "source": "agent_inference",
                "auto_save": True,
                "decision_reason": "系统判断该信息与求职目标、偏好、短板或任务状态相关。",
            })
        return suggestions

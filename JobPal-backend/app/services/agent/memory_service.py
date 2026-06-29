"""System-decided memory service for jojo agent."""
import json
import math
from datetime import datetime, timedelta
from uuid import uuid4
from typing import Any, Dict, List, Optional, Sequence, Tuple

from sqlalchemy import desc, or_
from sqlalchemy.orm import Session

from app.models.agent import (
    AgentMemory,
    AgentMemoryAuditLog,
    AgentMemoryEpisode,
    AgentMemoryEvent,
    AgentMemoryLink,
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
        "apply_click": "job_apply_clicked",
        "apply_clicked": "job_apply_clicked",
    }
    JOB_EVENT_TYPES = {
        "job_search", "job_feed_loaded", "job_viewed", "job_saved", "job_unsaved",
        "job_not_interested", "job_apply_clicked", "job_applied", "dashboard_job_created",
        "dashboard_job_status_changed",
    }
    RESUME_EVENT_TYPES = {"resume_uploaded", "resume_updated", "resume_optimized"}
    INTERVIEW_EVENT_TYPES = {"interview_scheduled", "interview_completed"}
    MEMORY_SCOPES = {
        "career", "resume", "job_recommendation", "interview",
        "chat_personalization", "private", "system_only",
    }
    DEFAULT_MEMORY_TOKEN_BUDGET = 900
    AVERAGE_TOKEN_CHARS = 4
    LINK_RELATIONS = {
        "supports", "contradicts", "updates", "supersedes", "caused_by", "same_thread",
    }

    def __init__(
        self,
        db: Session,
        ai_service: Optional[Any] = None,
        embedding_service: Optional[EmbeddingService] = None,
        enable_external_ai: Optional[bool] = None,
    ):
        self.db = db
        self.ai_service = ai_service
        self.embedding_service = embedding_service
        self.enable_external_ai = self._should_use_external_ai(enable_external_ai)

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

    def _attach_event_to_episode(self, user: User, event: AgentMemoryEvent) -> Optional[Dict[str, Any]]:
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
        llm_episode = self._llm_episode_builder(episode.episode_type, signals, episode_fields)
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
        if event_type == "chat_user_message":
            return "jojo_conversation"
        if event_type == "memory_feedback":
            return "memory_governance"
        return None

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
        if privacy_level == "sensitive":
            text = "[redacted_sensitive_event]"
        now = datetime.utcnow()
        occurred_at = self._parse_datetime(event.get("occurred_at")) or now
        row = AgentMemoryEvent(
            event_id=event.get("event_id") or f"evt_{uuid4().hex[:16]}",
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
        self._attach_event_to_episode(user, row)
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
        reinforce: bool = True,
    ) -> List[Dict[str, Any]]:
        ranked = self._rank_memories(user, query, intent, scopes=scopes, include_candidates=include_candidates)
        selected = [memory for _score, _reason, memory in ranked[:limit]]
        selected = self._expand_with_linked_memories(user, selected, limit=limit)
        if reinforce:
            self._mark_memories_used(user, selected)
        return selected

    def _rank_memories(
        self,
        user: User,
        query: str,
        intent: str,
        scopes: Optional[Sequence[str]] = None,
        include_candidates: bool = False,
    ) -> List[Tuple[float, str, Dict[str, Any]]]:
        statuses = ("active", "candidate") if include_candidates else self.ACTIVE_STATUSES
        memories = self.list_user_memories(user, statuses=statuses)
        if not memories:
            return []
        keywords = set(extract_keywords(query, limit=12))
        query_vector, query_vector_backend = self._embed_text(f"{intent} {query}", text_type="query")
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
        reinforce: bool = True,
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
            include_candidates=True,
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

    def _mark_memories_used(self, user: User, memories: List[Dict[str, Any]]) -> None:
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
            row.last_used_at = now
            row.last_reinforced_at = now
            row.use_count = int(row.use_count or 0) + 1
            row.memory_strength = min(1.0, float(row.memory_strength or 0.5) + 0.04)
            row.lifecycle_state = "activated"
        self.db.commit()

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
            self._link_and_evolve_memory(user, item)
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
                memory.embedding = hash_embedding(memory.value)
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
            memory.updated_at = datetime.utcnow()
            memory.lifecycle_state = self._default_lifecycle_state({
                "status": memory.status,
                "use_count": memory.use_count,
                "lifecycle_state": memory.lifecycle_state,
            })
            self.db.commit()
            self.db.refresh(memory)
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
                self._link_and_evolve_memory(user, memory)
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
        llm_note = self._llm_memory_note(payload)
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
        payload["metadata"] = metadata
        if not payload.get("embedding"):
            payload["embedding"] = self._embed_text(
                f"{memory_type} {payload.get('key') or ''} {payload.get('summary') or ''} {value} {metadata.get('contextual_description') or ''}",
                text_type="document",
            )[0]
        return payload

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

    def _link_and_evolve_memory(self, user: User, new_memory: AgentMemory) -> None:
        if not self.db:
            return
        candidates = (
            self.db.query(AgentMemory)
            .filter(
                AgentMemory.user_id == user.id,
                AgentMemory.memory_id != new_memory.memory_id,
                AgentMemory.status.in_(("active", "candidate", "superseded")),
            )
            .order_by(desc(AgentMemory.updated_at), desc(AgentMemory.id))
            .limit(80)
            .all()
        )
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
            judgement = self._judge_memory_relation(new_memory, old, score)
            relation = judgement["relation_type"]
            link = AgentMemoryLink(
                link_id=f"link_{uuid4().hex[:16]}",
                user_id=user.id,
                from_memory_id=new_memory.memory_id,
                to_memory_id=old.memory_id,
                relation_type=relation,
                weight=round(min(1.0, score), 3),
                reason=judgement["reason"],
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

    def _judge_memory_relation(self, new_memory: AgentMemory, old_memory: AgentMemory, score: float) -> Dict[str, str]:
        llm_judgement = self._llm_memory_relation_judge(new_memory, old_memory, score)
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

    def run_maintenance(self, user: Optional[User] = None, now: Optional[datetime] = None) -> Dict[str, Any]:
        """Run deterministic memory maintenance jobs.

        This is the app-level background job entrypoint: close stale episodes,
        decay stale memory, archive expired candidates, and refresh portraits.
        """
        if not self.db:
            return {"episodes_closed": 0, "memories_archived": 0, "memories_decayed": 0, "portraits_updated": 0}
        now = now or datetime.utcnow()
        users = [user] if user else [
            row[0]
            for row in self.db.query(AgentMemory.user_id).distinct().all()
        ]
        episodes_closed = 0
        memories_archived = 0
        memories_decayed = 0
        portraits_updated = 0
        for target in users:
            target_user = target if isinstance(target, User) else self.db.query(User).filter(User.id == target).first()
            if not target_user:
                continue
            episodes_closed += self.close_stale_episodes(target_user, now=now)
            decay_result = self.decay_memories(target_user, now=now)
            memories_archived += decay_result["archived"]
            memories_decayed += decay_result["decayed"]
            if self.consolidate_career_portrait(target_user):
                portraits_updated += 1
        return {
            "episodes_closed": episodes_closed,
            "memories_archived": memories_archived,
            "memories_decayed": memories_decayed,
            "portraits_updated": portraits_updated,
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
            },
        }
        if existing:
            return self.update_memory(user, existing.memory_id, {**payload, "actor": "career_portrait_consolidator"})
        return self.create_memory(user, payload)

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
                extracted_roles = extract_keywords(text, limit=6)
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
            role_terms.extend(signals.get("queries") or [])
            role_terms.extend(signals.get("titles") or [])
            cities.extend(signals.get("cities") or [])
            field_evidence["target_roles"].extend(self._field_evidence_refs((signals.get("queries") or []) + (signals.get("titles") or []), "episode", episode, confidence=0.72))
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
        return {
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
        explicit = any(word in text for word in ["记住", "以后都", "请保存", "不要再推荐", "我主要想", "我更想"])
        if explicit:
            key = "career_preference"
            memory_type = "explicit"
            if any(word in text for word in ["目标", "方向", "岗位", "想找"]):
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

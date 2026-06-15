"""System-decided memory service for jojo agent."""
import json
from datetime import datetime
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.utils import extract_keywords, safe_json_loads, truncate


class MemoryService:
    """Memory backed by users.career_profile_data.

    jojo decides whether a conversation contains durable career memory. The
    frontend does not ask users to confirm each save.
    """

    MEMORY_KEY = "agent_memories"

    def __init__(self, db: Session):
        self.db = db

    def list_user_memories(self, user: User) -> List[Dict[str, Any]]:
        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        return [m for m in memories if m.get("status", "active") == "active"]

    def search_memory(self, user: User, query: str, intent: str, limit: int = 8) -> List[Dict[str, Any]]:
        memories = self.list_user_memories(user)
        if not memories:
            return []
        keywords = set(extract_keywords(query, limit=12))
        intent_types = {
            "career_planning": {"profile", "preference", "goal", "skill", "conversation_summary", "explicit"},
            "resume_diagnosis": {"profile", "skill", "goal", "resume_version", "explicit"},
            "jd_matching": {"profile", "skill", "goal", "target_job", "explicit"},
            "interview_prep": {"profile", "project_experience", "target_job", "interview_history", "skill", "explicit"},
            "offer_analysis": {"goal", "preference", "salary_preference", "risk_preference", "explicit"},
        }.get(intent, {"profile", "preference", "goal", "explicit", "conversation_summary"})

        scored = []
        for memory in memories:
            text = f"{memory.get('memory_type') or memory.get('type')} {memory.get('key')} {memory.get('value')}".lower()
            score = 0.0
            if (memory.get("memory_type") or memory.get("type")) in intent_types:
                score += 2.0
            score += sum(1.0 for keyword in keywords if keyword.lower() in text)
            score += float(memory.get("confidence") or 0.7)
            if memory.get("priority") == "high":
                score += 1.0
            if score > 0:
                scored.append((score, memory))
        return [memory for _score, memory in sorted(scored, key=lambda item: item[0], reverse=True)[:limit]]

    def generate_memory_summary(self, memories: List[Dict[str, Any]]) -> str:
        if not memories:
            return ""
        lines = []
        for memory in memories[:8]:
            memory_type = memory.get("memory_type") or memory.get("type") or "memory"
            key = memory.get("key") or "unknown"
            value = memory.get("value")
            confidence = float(memory.get("confidence") or 0.7)
            prefix = "prefers" if memory.get("source") == "explicit_user_request" else "may prefer" if confidence < 0.75 else "has"
            lines.append(f"- {memory_type}.{key}: user {prefix} {truncate(value, 220)}")
        return "【User Career Memory】\n" + "\n".join(lines)

    def create_memory(self, user: User, memory: Dict[str, Any]) -> Dict[str, Any]:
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
            "status": "active",
            "visibility": memory.get("visibility", "user_visible"),
            "decision_reason": memory.get("decision_reason"),
        }
        memories.append(item)
        profile[self.MEMORY_KEY] = memories
        user.career_profile_data = json.dumps(profile, ensure_ascii=False)
        self.db.commit()
        return item

    def update_memory(self, user: User, memory_id: str, patch: Dict[str, Any]) -> Optional[Dict[str, Any]]:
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

    def archive_memory(self, user: User, memory_id: str) -> bool:
        return self._set_memory_status(user, memory_id, "archived")

    def delete_memory(self, user: User, memory_id: str) -> bool:
        return self._set_memory_status(user, memory_id, "deleted")

    def _set_memory_status(self, user: User, memory_id: str, status: str) -> bool:
        profile = safe_json_loads(user.career_profile_data, {})
        memories = profile.get(self.MEMORY_KEY) or []
        for memory in memories:
            if memory.get("memory_id") == memory_id:
                memory["status"] = status
                memory["updated_at"] = datetime.utcnow().isoformat()
                user.career_profile_data = json.dumps(profile, ensure_ascii=False)
                self.db.commit()
                return True
        return False

    def should_save_memory(self, suggestion: Dict[str, Any]) -> bool:
        return bool(suggestion.get("auto_save")) and float(suggestion.get("confidence") or 0) >= 0.82

    def persist_autosaved_memories(self, user: User, suggestions: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        written = []
        existing = self.list_user_memories(user)
        existing_keys = {
            (
                item.get("memory_type") or item.get("type"),
                item.get("key"),
                truncate(item.get("value"), 180),
            )
            for item in existing
        }
        for suggestion in suggestions:
            if not self.should_save_memory(suggestion):
                continue
            dedupe_key = (
                suggestion.get("memory_type") or suggestion.get("type"),
                suggestion.get("key"),
                truncate(suggestion.get("value"), 180),
            )
            if dedupe_key in existing_keys:
                continue
            payload = dict(suggestion)
            payload["source"] = payload.get("source") or "agent_auto_memory"
            written.append(self.create_memory(user, payload))
            existing_keys.add(dedupe_key)
        return written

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
            word in text for word in ["目标", "偏好", "短板", "不会", "薄弱", "计划", "任务", "今天", "本周", "下周", "不想", "更想"]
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

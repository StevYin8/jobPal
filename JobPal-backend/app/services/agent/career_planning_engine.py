"""Career task graph planning for Jojo."""
from datetime import datetime, timedelta
import re
from typing import Any, Dict, List, Optional

from loguru import logger
from sqlalchemy.orm import Session

from app.models.agent import AgentTask
from app.models.user import User
from app.schemas.chat import ChatRequest
from app.services.agent.utils import (
    extract_keywords,
    extract_primary_resume_text,
    extract_profile_text_from_context,
    extract_selected_job,
    listify,
)


CAREER_PLANNING_INTENTS = {
    "career_planning",
    "resume_diagnosis",
    "jd_matching",
    "interview_prep",
    "star_answer",
    "offer_analysis",
    "job_recommendation",
    "job_search",
    "task_followup",
    "memory_update",
}

TOOL_NAME_ALIASES = {
    "memory_reader": "memory.read",
    "memory_writer": "memory.candidate_create",
    "resume_parser": "resume.parse",
    "jd_parser": "jd.parse",
    "job_search": "job.search",
    "match_engine": "job.match_score",
    "resume_jd_matcher": "job.match_score",
    "skill_gap_analyzer": "skill.gap_analyze",
    "resume_optimizer": "resume.optimize_suggestions",
    "resume_rewriter": "resume.optimize_suggestions",
    "resume_version_create": "resume.version_create",
    "company_search": "company.search",
    "company_research": "company.research",
    "interview_generator": "interview.question_generate",
    "interview_question_generator": "interview.question_generate",
    "star_answer_generator": "interview.question_generate",
    "calendar_reminder": "calendar.reminder_create",
    "internal_reminder_create": "reminder.create_internal",
    "email_draft": "email.draft_create",
    "application_tracker": "application.record_create",
    "application_record_list": "application.record_list",
    "application_record_update": "application.record_update",
    "job_save": "job.save",
    "application_link_extract": "job.application_link_extract",
    "interview_record_create": "interview.record_create",
    "interview_record_update": "interview.record_update",
    "offer_analyzer": "offer.analyze",
    "rag_retriever": "rag.retrieve",
    "knowledge_retriever": "knowledge.retrieve",
    "reflection_writer": "reflection.write",
    "career_path_planner": "career.plan",
    "career_planning_engine": "career.plan",
}

TOOL_CONTRACTS = {
    "memory.read": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "memory.candidate_create": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
    "resume.parse": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "jd.parse": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "job.search": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "job.match_score": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "skill.gap_analyze": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "resume.optimize_suggestions": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "resume.version_create": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "company.search": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "company.research": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "interview.question_generate": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "career.plan": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "job.save": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
    "job.application_link_extract": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "application.record_create": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "application.record_list": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "application.record_update": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "reminder.create_internal": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
    "calendar.reminder_create": {"risk_level": "L3", "side_effect_level": "external_side_effect", "requires_approval": True},
    "email.draft_create": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "interview.record_create": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "interview.record_update": {"risk_level": "L2", "side_effect_level": "user_visible_write", "requires_approval": True},
    "task.create": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
    "task.update": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
    "offer.analyze": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "rag.retrieve": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "knowledge.retrieve": {"risk_level": "L0", "side_effect_level": "read_only", "requires_approval": False},
    "reflection.write": {"risk_level": "L1", "side_effect_level": "internal_write", "requires_approval": False},
}


class CareerPlanningEngine:
    """Build and persist Jojo's long-running career task graph."""

    VERSION = "career_task_graph_v1"

    def __init__(self, db: Optional[Session]):
        self.db = db

    @classmethod
    def should_plan(cls, intent: str, request: ChatRequest) -> bool:
        text = f"{request.scene_type or ''} {request.message or ''}".lower()
        career_terms = [
            "找工作",
            "求职",
            "职业",
            "岗位",
            "推荐",
            "简历",
            "投递",
            "面试",
            "offer",
            "下一步",
            "任务",
            "规划",
        ]
        if intent == "memory_update":
            return any(term in text for term in career_terms)
        if intent in CAREER_PLANNING_INTENTS:
            return True
        return any(term in text for term in career_terms)

    def build(
        self,
        user: User,
        request: ChatRequest,
        route: Dict[str, Any],
        context: Dict[str, Any],
        user_model: Dict[str, Any],
        memories: Optional[List[Dict[str, Any]]] = None,
        evidence: Optional[List[Dict[str, Any]]] = None,
        tool_results: Optional[List[Dict[str, Any]]] = None,
    ) -> Dict[str, Any]:
        memories = memories or []
        evidence = evidence or []
        tool_results = tool_results or []
        intent = route.get("intent") or "general_qa"

        goal = self._understand_goal(request, context, user_model, memories)
        career_state = self._career_state(context, user_model, goal, evidence, tool_results)
        nodes = self._build_nodes(career_state, goal, route, evidence, tool_results)
        current_task = self._select_current_task(nodes, career_state, route, tool_results)
        self._mark_current_task(nodes, current_task)
        phase_summary = self._phase_summary(nodes)
        task_graph = {
            "version": self.VERSION,
            "nodes": nodes,
            "edges": self._edges(nodes),
            "phase_summary": phase_summary,
        }
        execution_plan = self._execution_plan(current_task, career_state)
        replan = self._replan_summary(intent, career_state, current_task)
        try:
            persisted_task = self._sync_next_action(user, current_task, goal, career_state, task_graph, execution_plan, replan)
        except Exception as exc:
            if self.db:
                self.db.rollback()
            logger.warning(
                "[JOJO_CPE] next_action_sync_failed | user_id={} | task_id={} | err={}",
                getattr(user, "id", None),
                current_task.get("task_id"),
                exc,
            )
            persisted_task = {"status": "sync_failed", "error": str(exc)}

        return {
            "version": self.VERSION,
            "goal": goal,
            "career_state": career_state,
            "task_graph": task_graph,
            "current_task": current_task,
            "execution_plan": execution_plan,
            "replan": replan,
            "persisted_task": persisted_task,
            "generated_at": datetime.utcnow().isoformat(),
        }

    def _understand_goal(
        self,
        request: ChatRequest,
        context: Dict[str, Any],
        user_model: Dict[str, Any],
        memories: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        text = request.message or ""
        target_roles = self._target_roles(text, context, user_model, memories)
        target_cities = self._target_cities(text, user_model)
        constraints = self._constraints(text, user_model)
        timeline = self._timeline(text)
        missing = []
        if not target_roles:
            missing.append("target_role")
        if not target_cities and not constraints.get("remote_ok"):
            missing.append("target_city_or_remote")
        confidence = 0.92 if target_roles else 0.58
        if missing:
            confidence -= min(0.2, len(missing) * 0.08)
        return {
            "raw_goal": text,
            "target_roles": target_roles,
            "target_cities": target_cities,
            "constraints": constraints,
            "timeline": timeline,
            "missing_fields": missing,
            "confidence": round(max(0.35, confidence), 2),
            "source": "user_model+memory+message",
        }

    def _career_state(
        self,
        context: Dict[str, Any],
        user_model: Dict[str, Any],
        goal: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        tool_results: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        constraints = goal.get("constraints") or {}
        profile_text = extract_profile_text_from_context(context)
        resume_text = extract_primary_resume_text(context)
        resumes = context.get("resumes") or []
        user_jobs = context.get("user_jobs") or []
        interviews = context.get("interviews") or []
        saved_jobs = context.get("saved_jobs") or []
        selected_job = extract_selected_job(context)
        profile = self._merged_profile(context)

        has_readable_resume = len((resume_text or "").strip()) >= 80
        has_resume_file = any(item.get("has_file") for item in resumes if isinstance(item, dict))
        has_profile = bool(profile_text)
        resume_source = "resume_text" if any(item.get("has_content") for item in resumes if isinstance(item, dict)) else None
        if not resume_source and has_profile:
            resume_source = "career_profile"
        if not resume_source and has_resume_file:
            resume_source = "resume_file_unreadable"

        application_statuses = {"applied", "interviewing", "offered", "rejected", "accepted", "withdrawn"}
        applications = [item for item in user_jobs if item.get("status") in application_statuses]
        wishlist_jobs = [item for item in user_jobs if item.get("status") == "wishlist"]
        active_interviews = [
            item for item in interviews
            if item.get("status") in {None, "", "scheduled", "rescheduled", "completed"}
        ]
        pending_interviews = [
            item for item in interviews
            if item.get("status") in {None, "", "scheduled", "rescheduled"}
        ]
        pending_written_tests = [item for item in pending_interviews if self._is_written_assessment(item)]
        pending_non_written_interviews = [item for item in pending_interviews if item not in pending_written_tests]
        offers = [item for item in user_jobs if item.get("status") in {"offered", "accepted"}]

        matched_jobs = self._matched_jobs_from_tools(tool_results)
        jd_parsed = self._tool_succeeded(tool_results, "jd_parser")
        match_ready = self._tool_succeeded(tool_results, "resume_jd_matcher")
        skill_output = self._tool_output(tool_results, "skill_gap_analyzer")
        skill_gaps = listify(skill_output.get("skill_gaps")) if isinstance(skill_output, dict) else []
        job_evidence_count = sum(1 for item in evidence if item.get("source_type") == "job_description")
        target_jd_ready = bool(selected_job) or job_evidence_count > 0 or jd_parsed or match_ready
        target_job_ready = target_jd_ready or bool(active_interviews)
        job_pool_ready = bool(saved_jobs or wishlist_jobs or matched_jobs or job_evidence_count)
        resume_version_ready = self._tool_succeeded(tool_results, "resume_rewriter")

        profile_projects = profile.get("projects") if isinstance(profile, dict) else []
        portfolio_ready = bool(profile_projects) or ("项目" in (resume_text or "")) or ("project" in (resume_text or "").lower())
        target_roles = goal.get("target_roles") or []
        target_role_confirmed = bool(target_roles)
        resume_ready = has_readable_resume or has_profile

        career_stage = self._stage(
            target_role_confirmed=target_role_confirmed,
            resume_ready=resume_ready,
            saved_jobs_count=len(saved_jobs) + len(wishlist_jobs),
            job_evidence_count=job_evidence_count + len(matched_jobs),
            applications_count=len(applications),
            interviews_count=len(pending_non_written_interviews),
            written_tests_count=len(pending_written_tests),
            offers_count=len(offers),
        )
        workflow_state = self._workflow_state(
            target_role_confirmed=target_role_confirmed,
            resume_ready=resume_ready,
            applications_count=len(applications),
            written_tests_count=len(pending_written_tests),
            interviews_count=len(pending_non_written_interviews),
        )
        progress = self._state_progress(
            target_role_confirmed=target_role_confirmed,
            resume_ready=resume_ready,
            portfolio_ready=portfolio_ready,
            job_pool_ready=job_pool_ready,
            applications_count=len(applications),
            interviews_count=len(active_interviews),
            offers_count=len(offers),
        )

        return {
            "career_stage": career_stage,
            "workflow_state": workflow_state,
            "progress": progress,
            "target_role_confirmed": target_role_confirmed,
            "target_roles": target_roles,
            "target_cities": goal.get("target_cities") or [],
            "remote_ok": bool(constraints.get("remote_ok")),
            "resume_ready": resume_ready,
            "resume_source": resume_source,
            "resume_version_ready": resume_version_ready,
            "has_resume_file": has_resume_file,
            "has_profile": has_profile,
            "portfolio_ready": portfolio_ready,
            "saved_jobs": len(saved_jobs),
            "tracked_jobs": len(user_jobs),
            "wishlist_jobs": len(wishlist_jobs),
            "applications": len(applications),
            "interviews": len(active_interviews),
            "pending_written_tests": len(pending_written_tests),
            "pending_interviews": len(pending_non_written_interviews),
            "offers": len(offers),
            "selected_job_ready": bool(selected_job),
            "target_job_ready": target_job_ready,
            "selected_job": {
                "title": selected_job.get("title") or selected_job.get("position"),
                "company": selected_job.get("company"),
                "city": selected_job.get("city") or selected_job.get("location"),
            } if selected_job else {},
            "job_evidence_count": job_evidence_count,
            "job_pool_ready": job_pool_ready,
            "matched_jobs_count": len(matched_jobs),
            "target_jd_ready": target_jd_ready,
            "jd_parsed": jd_parsed,
            "match_ready": match_ready,
            "skill_gaps": skill_gaps[:12],
            "next_action": None,
        }

    def _build_nodes(
        self,
        state: Dict[str, Any],
        goal: Dict[str, Any],
        route: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        tool_results: List[Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        nodes = []
        for template in self._task_templates():
            node = dict(template)
            node["status"] = self._status_for_node(template, state, route, evidence, tool_results)
            node["progress"] = self._progress_for_status(node["status"])
            node["priority_score"] = self._priority_for_node(template, state, goal, route)
            node["blocked_reason"] = self._blocked_reason(template, state)
            node["missing_inputs"] = self._missing_inputs(template, state)
            node["memory_refs"] = []
            node["updated_at"] = datetime.utcnow().isoformat()
            nodes.append(node)
        return nodes

    def _select_current_task(
        self,
        nodes: List[Dict[str, Any]],
        state: Dict[str, Any],
        route: Dict[str, Any],
        tool_results: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        intent = route.get("intent") or "general_qa"
        if state.get("offers"):
            return self._with_reason(nodes, "offer.compare_options", "已经进入 offer 阶段，先比较选择和谈薪风险。")
        if intent == "offer_analysis":
            return self._with_reason(nodes, "offer.compare_options", "用户正在咨询 offer，当前任务切到 offer 决策。")
        if state.get("pending_written_tests"):
            return self._with_reason(nodes, "interview.written_assessment_prep", "当前处于待笔试/测评阶段，先准备笔试重点和限时练习。")
        if state.get("interviews"):
            return self._with_reason(nodes, "interview.jd_deep_dive", "已有面试记录，面试准备优先级最高。")
        if intent in {"interview_prep", "star_answer"}:
            return self._with_reason(nodes, "interview.project_drill", "用户正在准备面试，需要把项目经历打磨成可追问答案。")
        if not state.get("target_role_confirmed"):
            return self._with_reason(nodes, "positioning.confirm_target_role", "还没有确认主攻岗位，先定方向再改简历或投递。")
        if not state.get("resume_ready"):
            return self._with_reason(nodes, "resume.collect_source", "还没有可读取的简历或职业档案，后续匹配会失真。")
        if intent == "resume_diagnosis":
            if self._tool_succeeded(tool_results, "resume_rewriter"):
                return self._with_reason(nodes, "job_search.query_strategy", "简历版本已生成，下一步进入岗位搜索策略。")
            return self._with_reason(nodes, "resume.targeted_version", "用户正在处理简历，需要先产出目标岗位版本。")
        if intent == "jd_matching":
            if state.get("match_ready"):
                return self._with_reason(nodes, "application.prepare_materials", "当前 JD 已匹配，下一步准备投递材料。")
            return self._with_reason(nodes, "match.resume_jd_score", "用户正在判断岗位匹配，先做简历-JD 匹配。")
        if intent in {"job_search", "job_recommendation"}:
            if state.get("job_evidence_count") or state.get("matched_jobs_count"):
                return self._with_reason(nodes, "match.rank_shortlist", "已经有候选岗位，下一步排序并决定投哪些。")
            return self._with_reason(nodes, "job_search.source_scan", "用户要找岗位，先生成候选岗位池。")
        if state.get("applications") and not state.get("interviews"):
            return self._with_reason(nodes, "followup.status_review", "已有投递，下一步是跟进状态和下一批策略。")
        if state.get("saved_jobs") or state.get("wishlist_jobs") or state.get("tracked_jobs"):
            return self._with_reason(nodes, "match.rank_shortlist", "已有岗位池，下一步是排序和投递判断。")
        if intent == "task_followup":
            return self._with_reason(nodes, "resume.targeted_version", "用户在问下一步，目前最该补齐目标岗位简历版本。")
        return self._with_reason(nodes, "resume.targeted_version", "目标和简历已具备，先把简历对齐目标岗位再扩大投递。")

    def _mark_current_task(self, nodes: List[Dict[str, Any]], current_task: Dict[str, Any]) -> None:
        current_id = current_task.get("task_id")
        for node in nodes:
            if node.get("task_id") != current_id:
                continue
            if node.get("status") == "TODO":
                node["status"] = "RUNNING"
                node["progress"] = self._progress_for_status("RUNNING")
            current_task["status"] = node.get("status")
            current_task["progress"] = node.get("progress")

    def _execution_plan(self, current_task: Dict[str, Any], state: Dict[str, Any]) -> Dict[str, Any]:
        required_tools = current_task.get("required_tools") or []
        steps = []
        for index, tool in enumerate(required_tools, 1):
            canonical_tool_name = self._canonical_tool_name(tool)
            contract = TOOL_CONTRACTS.get(canonical_tool_name, {})
            steps.append({
                "step": index,
                "tool_name": tool,
                "canonical_tool_name": canonical_tool_name,
                "purpose": self._tool_purpose(tool),
                "permission": self._tool_permission(tool),
                "risk_level": contract.get("risk_level", "L0"),
                "side_effect_level": contract.get("side_effect_level", "read_only"),
                "requires_approval": bool(contract.get("requires_approval")),
            })
        user_confirmation_required = any(item["permission"] == "confirm_before_execute" for item in steps)
        if current_task.get("missing_inputs"):
            user_confirmation_required = True
        return {
            "current_task_id": current_task.get("task_id"),
            "mode": "tool_chain" if steps else "conversation",
            "steps": steps,
            "user_confirmation_required": user_confirmation_required,
            "missing_inputs": current_task.get("missing_inputs") or [],
            "autonomy_boundary": {
                "can_do_without_confirmation": [
                    "读取 Jojo 记忆和职业档案",
                    "解析简历/JD",
                    "计算匹配度和技能差距",
                    "生成草稿、计划和提醒建议",
                ],
                "must_confirm": [
                    "真实投递岗位",
                    "发送邮件或站内信",
                    "写入外部日历",
                    "保存新的长期敏感记忆",
                ],
            },
            "expected_output": current_task.get("desired_outcome"),
            "fallback": "如果工具缺输入，Jojo 只追问一个最关键问题。",
        }

    def _replan_summary(self, intent: str, state: Dict[str, Any], current_task: Dict[str, Any]) -> Dict[str, Any]:
        observed = []
        if state.get("applications"):
            observed.append("applications_detected")
        if state.get("interviews"):
            observed.append("interviews_detected")
        if state.get("offers"):
            observed.append("offers_detected")
        if state.get("match_ready"):
            observed.append("jd_match_completed")
        if current_task.get("blocked_reason"):
            observed.append("current_task_blocked")
        triggers = [
            "target_role_changed",
            "resume_updated",
            "job_saved_or_rejected",
            "job_applied",
            "interview_scheduled",
            "interview_completed",
            "offer_received",
            "negative_feedback_received",
        ]
        return {
            "should_replan": bool(observed) or intent in {"career_planning", "task_followup", "memory_update"},
            "observed_signals": observed,
            "replan_triggers": triggers,
            "next_replan_policy": "任何求职状态事件进入 memory event 后，重新计算 Career State 并 patch 当前任务图。",
        }

    def _sync_next_action(
        self,
        user: User,
        current_task: Dict[str, Any],
        goal: Dict[str, Any],
        state: Dict[str, Any],
        task_graph: Dict[str, Any],
        execution_plan: Dict[str, Any],
        replan: Dict[str, Any],
    ) -> Optional[Dict[str, Any]]:
        if not self.db or not getattr(user, "id", None) or not current_task:
            return None
        task_id = f"jojo_career_next_action_u{user.id}"
        now = datetime.utcnow()
        row = (
            self.db.query(AgentTask)
            .filter(AgentTask.user_id == user.id, AgentTask.task_id == task_id)
            .first()
        )
        if row is not None and row.status in {"done", "archived"}:
            previous_task = ((row.metadata_json or {}).get("current_task") or {}).get("task_id")
            if previous_task == current_task.get("task_id"):
                return {
                    "task_id": row.task_id,
                    "task_type": row.task_type,
                    "title": row.title,
                    "description": row.description,
                    "status": row.status,
                    "priority": row.priority,
                    "due_at": row.due_at.isoformat() if row.due_at else None,
                    "source": row.source,
                    "respected_user_completion": True,
                }
        priority = self._priority_label(current_task.get("priority_score", 0.5))
        due_at = now + (timedelta(days=1) if priority == "high" else timedelta(days=3))
        metadata = {
            "engine": self.VERSION,
            "goal": goal,
            "career_state": state,
            "current_task": current_task,
            "execution_plan": execution_plan,
            "replan": replan,
            "task_graph": task_graph,
        }
        if row is None:
            row = AgentTask(
                task_id=task_id,
                user_id=user.id,
                task_type="career_next_action",
                title=current_task.get("title") or "推进下一步求职任务",
                description=current_task.get("description") or current_task.get("desired_outcome"),
                status="open",
                priority=priority,
                due_at=due_at,
                source="jojo_career_planning_engine",
                metadata_json=metadata,
                created_at=now,
                updated_at=now,
            )
            self.db.add(row)
        else:
            row.task_type = "career_next_action"
            row.title = current_task.get("title") or row.title
            row.description = current_task.get("description") or current_task.get("desired_outcome")
            row.status = "open"
            row.priority = priority
            row.due_at = due_at
            row.source = "jojo_career_planning_engine"
            row.metadata_json = metadata
            row.updated_at = now
        self.db.commit()
        self.db.refresh(row)
        return {
            "task_id": row.task_id,
            "task_type": row.task_type,
            "title": row.title,
            "description": row.description,
            "status": row.status,
            "priority": row.priority,
            "due_at": row.due_at.isoformat() if row.due_at else None,
            "source": row.source,
        }

    def _task_templates(self) -> List[Dict[str, Any]]:
        return [
            self._template("positioning.analyze_background", None, "Career Positioning", "profile_analysis", "分析用户背景", "把教育、经历、项目、技能整理成求职画像。", ["profile_or_resume"], ["memory_reader", "resume_parser"], ["形成候选岗位族", "识别硬约束和优势证据"], "career_positioning"),
            self._template("positioning.confirm_target_role", "positioning.analyze_background", "Career Positioning", "decision", "确认主攻岗位方向", "在 1-3 个岗位方向里确认当前主攻方向。", ["target_role"], ["memory_reader"], ["用户确认目标岗位", "记录城市/远程/行业约束"], "career_positioning"),
            self._template("positioning.define_constraints", "positioning.confirm_target_role", "Career Positioning", "decision", "确认城市、薪资和硬约束", "明确哪些条件必须满足，哪些只是偏好。", ["target_city_or_remote"], ["memory_reader"], ["城市/远程条件清楚", "负向偏好清楚"], "career_positioning"),
            self._template("positioning.salary_goal", "positioning.define_constraints", "Career Positioning", "decision", "设定薪资与职级目标", "把目标岗位和用户经验映射到合理薪资/职级区间。", ["target_role"], ["company_search"], ["有目标职级区间", "有薪资底线和理想区间"], "career_positioning"),
            self._template("resume.collect_source", "positioning.confirm_target_role", "Resume", "input", "读取简历或职业档案", "确保 Jojo 有可用于诊断的简历正文或结构化职业档案。", ["resume_or_profile"], ["resume_parser"], ["简历或职业档案可读取", "知道默认简历来源"], "resume"),
            self._template("resume.ats_diagnosis", "resume.collect_source", "Resume", "diagnosis", "做 ATS 与关键词诊断", "检查目标岗位关键词、格式、职责表达和缺失信息。", ["resume_or_profile", "target_role"], ["resume_parser", "skill_gap_analyzer"], ["列出关键词缺口", "列出格式/表达问题"], "resume"),
            self._template("resume.star_projects", "resume.ats_diagnosis", "Resume", "generation", "把项目改成 STAR 表达", "把核心项目改成有场景、行动、结果的可面试版本。", ["project_experience"], ["resume_optimizer"], ["至少 3 条项目经历具备 STAR 结构", "每条包含业务结果或技术结果"], "resume"),
            self._template("resume.targeted_version", "resume.star_projects", "Resume", "generation", "生成目标岗位简历版本", "产出一版面向当前目标岗位的简历修改方案。", ["resume_or_profile", "target_role"], ["resume_optimizer", "skill_gap_analyzer"], ["简历版本对齐目标岗位", "给出可直接修改的 bullet 建议"], "resume"),
            self._template("resume.language_polish", "resume.targeted_version", "Resume", "generation", "处理中英文表达", "根据投递市场生成中文/英文/双语表达建议。", ["resume_or_profile"], ["resume_optimizer"], ["术语统一", "表达专业且可投递"], "resume"),
            self._template("skill.extract_gap", "resume.ats_diagnosis", "Skill", "diagnosis", "提取技能差距", "比较目标 JD/岗位族与用户现有技能。", ["target_role", "resume_or_profile"], ["skill_gap_analyzer", "jd_parser"], ["技能匹配和缺口清楚", "区分必须补和加分项"], "skill"),
            self._template("skill.prioritize_learning", "skill.extract_gap", "Skill", "planning", "排技能补强优先级", "按投递影响排序技能学习任务。", ["skill_gap"], ["memory_reader"], ["产出 7/30 天补强优先级", "每项有可验证产出"], "skill"),
            self._template("skill.practice_project", "skill.prioritize_learning", "Skill", "generation", "设计补强项目", "设计一个能证明目标技能的项目或作品。", ["target_role", "skill_gap"], ["interview_generator"], ["项目能体现目标技能", "能写进简历或作品集"], "skill"),
            self._template("skill.evidence_pack", "skill.practice_project", "Skill", "generation", "沉淀技能证据包", "把技能学习转成简历 bullet、面试故事和作品说明。", ["project_experience"], ["resume_optimizer", "interview_generator"], ["每个核心技能有证据", "证据可复用于简历和面试"], "skill"),
            self._template("portfolio.audit_projects", "resume.star_projects", "Portfolio", "diagnosis", "盘点作品集项目", "判断哪些项目适合展示给目标公司。", ["project_experience"], ["resume_parser"], ["选出 1-3 个主项目", "明确每个项目证明什么能力"], "portfolio"),
            self._template("portfolio.agent_project", "portfolio.audit_projects", "Portfolio", "generation", "打造 Agent/RAG 展示项目", "为 AI/Agent 方向准备一个可讲、可演示、可复盘的项目。", ["target_role", "skill_gap"], ["interview_generator"], ["项目有明确用户场景", "有技术架构和评测结果"], "portfolio"),
            self._template("portfolio.github_case", "portfolio.agent_project", "Portfolio", "generation", "整理 GitHub / Case Study", "把项目包装成招聘方能快速判断能力的材料。", ["project_artifact"], ["resume_optimizer"], ["README 清楚", "case study 有问题、方案、结果"], "portfolio"),
            self._template("job_search.query_strategy", "resume.targeted_version", "Job Search", "planning", "制定岗位搜索策略", "根据目标岗位生成关键词、公司类型和搜索渠道。", ["target_role", "target_city_or_remote"], ["job_search", "company_search"], ["有关键词组合", "有目标公司类型", "有过滤条件"], "job_search"),
            self._template("job_search.source_scan", "job_search.query_strategy", "Job Search", "tool_use", "搜索岗位池", "调用岗位库和公司库找到候选岗位。", ["search_query"], ["job_search", "company_search"], ["找到候选岗位", "岗位满足硬约束"], "job_search"),
            self._template("job_search.shortlist", "job_search.source_scan", "Job Search", "decision", "筛出短名单", "把候选岗位分成高优先级、可观察、暂不投。", ["job_pool"], ["match_engine", "job_save"], ["短名单含优先级", "每个岗位有筛选理由"], "job_search"),
            self._template("job_search.company_research", "job_search.shortlist", "Job Search", "research", "补公司信息", "补齐公司业务、团队方向、风险和招聘节奏。", ["shortlist"], ["company_research", "rag_retriever", "application_link_extract"], ["每家公司有基本判断", "识别风险标签"], "job_search"),
            self._template("match.parse_jd", "job_search.shortlist", "Match", "tool_use", "解析目标 JD", "把岗位职责、要求、隐性门槛结构化。", ["target_jd"], ["jd_parser"], ["JD 要求结构化", "识别核心技能和隐藏要求"], "match"),
            self._template("match.resume_jd_score", "match.parse_jd", "Match", "diagnosis", "计算简历-JD 匹配", "判断当前简历是否值得投、怎么改。", ["resume_or_profile", "target_jd"], ["resume_jd_matcher", "skill_gap_analyzer"], ["有匹配分", "有优势/风险/修改建议"], "match"),
            self._template("match.rank_shortlist", "match.resume_jd_score", "Match", "decision", "排序岗位短名单", "综合匹配度、用户偏好、机会成本决定投递顺序。", ["shortlist"], ["match_engine"], ["岗位分为立即投/改后投/不投", "每个岗位有下一步动作"], "match"),
            self._template("match.apply_decision", "match.rank_shortlist", "Match", "decision", "确认是否投递", "在真实投递前让用户确认投递对象和材料。", ["ranked_jobs"], ["memory_reader"], ["用户确认投递列表", "材料版本已选"], "match"),
            self._template("application.prepare_materials", "match.apply_decision", "Application", "generation", "准备投递材料", "生成简历版本、邮件/内推消息和申请备注。", ["target_job", "resume_version"], ["resume_optimizer", "resume_version_create", "email_draft"], ["材料符合岗位", "草稿可直接编辑"], "application", user_confirmation_required=True),
            self._template("application.submit_or_confirm", "application.prepare_materials", "Application", "external_action", "投递或确认投递", "执行或记录真实投递动作。", ["user_confirmation", "application_url"], ["application_link_extract", "application_tracker"], ["用户确认后才投递", "投递状态被记录"], "application", user_confirmation_required=True),
            self._template("application.record", "application.submit_or_confirm", "Application", "state_update", "记录投递状态", "把投递岗位、时间、材料版本同步到求职状态。", ["application_result"], ["application_tracker"], ["投递状态可追踪", "后续跟进日期明确"], "application"),
            self._template("application.followup_schedule", "application.record", "Application", "planning", "生成跟进提醒", "为投递后 3-7 天设置跟进建议和提醒。", ["application_record"], ["internal_reminder_create", "calendar_reminder", "email_draft"], ["提醒时间明确", "跟进话术可用"], "application", user_confirmation_required=True),
            self._template("followup.status_review", "application.record", "Follow-up", "diagnosis", "检查投递进展", "汇总已投递岗位的阶段、等待时间和风险。", ["application_records"], ["application_record_list"], ["知道每个岗位卡在哪里", "决定跟进或换批次"], "followup"),
            self._template("followup.email_draft", "followup.status_review", "Follow-up", "generation", "生成跟进邮件", "为沉默岗位生成轻量跟进邮件或内推追问。", ["application_record"], ["email_draft"], ["邮件有礼貌且具体", "发送前需用户确认"], "followup", user_confirmation_required=True),
            self._template("followup.next_batch", "followup.status_review", "Follow-up", "planning", "启动下一批投递", "根据反馈和沉默率调整下一批岗位策略。", ["application_outcomes"], ["job_search", "match_engine"], ["下一批岗位条件被更新", "避免重复低效投递"], "followup"),
            self._template("interview.jd_deep_dive", "application.record", "Interview", "diagnosis", "深挖面试 JD", "把面试岗位拆成技术点、项目点和行为题。", ["interview_job"], ["jd_parser", "interview_generator"], ["知道面试重点", "列出高频追问"], "interview"),
            self._template("interview.written_assessment_prep", "application.record", "Interview", "practice", "准备笔试 / OA", "围绕待笔试岗位整理考点、题型和限时练习计划。", ["interview_job"], ["interview_generator", "skill_gap_analyzer"], ["知道笔试重点", "完成一轮限时练习清单"], "interview"),
            self._template("interview.project_drill", "interview.jd_deep_dive", "Interview", "generation", "打磨项目讲述", "把用户项目打磨成面试可讲的主线和追问答案。", ["project_experience", "target_jd"], ["interview_generator", "star_answer_generator"], ["核心项目有 3 分钟版本", "每个项目有技术追问答案"], "interview"),
            self._template("interview.star_stories", "interview.project_drill", "Interview", "generation", "准备 STAR 行为题", "准备冲突、失败、协作、owner 意识等行为题故事。", ["experience_events"], ["star_answer_generator"], ["至少 5 个 STAR 故事", "故事和岗位能力挂钩"], "interview"),
            self._template("interview.mock_loop", "interview.star_stories", "Interview", "practice", "模拟面试", "按岗位轮次做模拟追问和复盘。", ["question_bank"], ["interview_generator"], ["完成模拟问答", "输出改进清单"], "interview"),
            self._template("interview.followup_reflection", "interview.mock_loop", "Interview", "reflection", "面试后复盘", "面试后总结命中点、卡点和下一轮策略。", ["interview_feedback"], ["reflection_writer"], ["复盘写入任务图", "更新技能差距和材料"], "interview"),
            self._template("offer.compare_options", "interview.followup_reflection", "Offer", "decision", "比较 Offer", "从薪资、成长、团队、风险和生活成本比较 offer。", ["offer_details"], ["offer_analyzer"], ["有清晰比较矩阵", "识别不可接受风险"], "offer"),
            self._template("offer.negotiation_plan", "offer.compare_options", "Offer", "generation", "制定谈薪方案", "生成谈薪底线、筹码和话术。", ["offer_details", "market_data"], ["offer_analyzer", "email_draft"], ["有谈薪目标", "话术可编辑"], "offer", user_confirmation_required=True),
            self._template("offer.decision_record", "offer.negotiation_plan", "Offer", "state_update", "记录最终选择", "把最终选择和理由沉淀为后续职业画像。", ["user_decision"], ["memory_writer"], ["选择被记录", "后续推荐目标更新"], "offer", user_confirmation_required=True),
            self._template("reflection.application_review", "followup.next_batch", "Reflection", "reflection", "复盘投递效果", "定期总结投递命中率、拒信原因和材料问题。", ["application_outcomes"], ["reflection_writer"], ["知道哪个环节损耗最大", "生成下一轮改动"], "reflection"),
            self._template("reflection.interview_review", "interview.followup_reflection", "Reflection", "reflection", "复盘面试表现", "把面试反馈转成技能、项目和表达改进。", ["interview_feedback"], ["reflection_writer"], ["形成改进任务", "更新面试题库"], "reflection"),
            self._template("reflection.memory_update", "reflection.application_review", "Reflection", "state_update", "更新 Jojo 记忆候选", "把稳定偏好、目标变化和失败模式写入候选记忆。", ["reflection"], ["memory_writer"], ["只保存值得长期记住的信息", "敏感信息按权限处理"], "reflection", user_confirmation_required=True),
            self._template("reflection.replan", "reflection.memory_update", "Reflection", "planning", "重新规划任务图", "根据复盘结果更新优先级和下一步。", ["updated_state"], ["career_planning_engine"], ["任务图被 patch", "下一步行动更新"], "reflection"),
        ]

    def _template(
        self,
        task_id: str,
        parent_task_id: Optional[str],
        phase: str,
        task_type: str,
        title: str,
        description: str,
        required_inputs: List[str],
        required_tools: List[str],
        acceptance_criteria: List[str],
        planner: str,
        user_confirmation_required: bool = False,
    ) -> Dict[str, Any]:
        return {
            "task_id": task_id,
            "parent_task_id": parent_task_id,
            "phase": phase,
            "planner": planner,
            "task_type": task_type,
            "title": title,
            "description": description,
            "desired_outcome": acceptance_criteria[0] if acceptance_criteria else description,
            "acceptance_criteria": acceptance_criteria,
            "required_inputs": required_inputs,
            "required_tools": required_tools,
            "user_confirmation_required": user_confirmation_required,
        }

    def _status_for_node(
        self,
        template: Dict[str, Any],
        state: Dict[str, Any],
        route: Dict[str, Any],
        evidence: List[Dict[str, Any]],
        tool_results: List[Dict[str, Any]],
    ) -> str:
        task_id = template["task_id"]
        if task_id == "positioning.analyze_background":
            return "DONE" if state.get("has_profile") or state.get("resume_ready") else "TODO"
        if task_id == "positioning.confirm_target_role":
            return "DONE" if state.get("target_role_confirmed") else "TODO"
        if task_id == "positioning.define_constraints":
            return "DONE" if state.get("target_cities") else "TODO"
        if task_id == "resume.collect_source":
            if state.get("resume_ready"):
                return "DONE"
            return "WAITING" if state.get("has_resume_file") else "BLOCKED"
        if task_id == "resume.ats_diagnosis":
            return "DONE" if self._tool_succeeded(tool_results, "skill_gap_analyzer") else "TODO"
        if task_id == "resume.targeted_version":
            return "DONE" if self._tool_succeeded(tool_results, "resume_rewriter") else "TODO"
        if task_id == "skill.extract_gap":
            return "DONE" if state.get("skill_gaps") else "TODO"
        if task_id.startswith("portfolio."):
            return "DONE" if state.get("portfolio_ready") and task_id == "portfolio.audit_projects" else "TODO"
        if task_id == "job_search.source_scan":
            return "DONE" if state.get("job_evidence_count") or state.get("matched_jobs_count") else "TODO"
        if task_id == "job_search.shortlist":
            return "DONE" if state.get("saved_jobs") or state.get("wishlist_jobs") else ("TODO" if state.get("job_pool_ready") else "WAITING")
        if task_id == "match.parse_jd":
            return "DONE" if state.get("jd_parsed") else ("TODO" if state.get("target_jd_ready") else "WAITING")
        if task_id == "match.resume_jd_score":
            if state.get("match_ready"):
                return "DONE"
            if not state.get("resume_ready"):
                return "BLOCKED"
            return "TODO" if state.get("target_jd_ready") else "WAITING"
        if task_id == "application.record":
            return "DONE" if state.get("applications") else "WAITING"
        if task_id.startswith("followup."):
            return "TODO" if state.get("applications") else "WAITING"
        if task_id.startswith("interview."):
            if task_id == "interview.written_assessment_prep":
                return "TODO" if state.get("pending_written_tests") else "WAITING"
            return "TODO" if state.get("interviews") else "WAITING"
        if task_id.startswith("offer."):
            return "TODO" if state.get("offers") else "WAITING"
        if task_id.startswith("reflection."):
            return "TODO" if state.get("applications") or state.get("interviews") else "WAITING"
        missing = self._missing_inputs(template, state)
        if missing:
            if any(item in {"resume_or_profile", "profile_or_resume", "target_role"} for item in missing):
                return "BLOCKED"
            return "WAITING"
        for required in template.get("required_inputs") or []:
            if required in {"resume_or_profile", "profile_or_resume"} and not state.get("resume_ready"):
                return "BLOCKED"
            if required == "target_role" and not state.get("target_role_confirmed"):
                return "BLOCKED"
        return "TODO"

    def _priority_for_node(
        self,
        template: Dict[str, Any],
        state: Dict[str, Any],
        goal: Dict[str, Any],
        route: Dict[str, Any],
    ) -> float:
        phase_weights = {
            "Career Positioning": 0.86,
            "Resume": 0.82,
            "Match": 0.78,
            "Job Search": 0.72,
            "Application": 0.7,
            "Interview": 0.92,
            "Offer": 0.95,
            "Follow-up": 0.74,
            "Skill": 0.58,
            "Portfolio": 0.55,
            "Reflection": 0.5,
        }
        score = phase_weights.get(template.get("phase"), 0.5)
        intent = route.get("intent")
        intent_phase = {
            "career_planning": {"Career Positioning", "Resume"},
            "resume_diagnosis": {"Resume"},
            "jd_matching": {"Match", "Application"},
            "job_search": {"Job Search", "Match"},
            "job_recommendation": {"Job Search", "Match"},
            "interview_prep": {"Interview"},
            "star_answer": {"Interview"},
            "offer_analysis": {"Offer"},
            "task_followup": {"Follow-up", "Reflection", "Resume"},
        }
        if template.get("phase") in intent_phase.get(intent, set()):
            score += 0.12
        if template.get("task_id") in {"positioning.confirm_target_role", "resume.collect_source"}:
            score += 0.08
        if state.get("interviews") and template.get("phase") == "Interview":
            score += 0.18
        if state.get("pending_written_tests") and template.get("task_id") == "interview.written_assessment_prep":
            score += 0.2
        if state.get("offers") and template.get("phase") == "Offer":
            score += 0.2
        if template.get("required_inputs"):
            missing = self._missing_inputs(template, state)
            score -= len(missing) * 0.07
        return round(max(0.05, min(0.99, score)), 2)

    def _missing_inputs(self, template: Dict[str, Any], state: Dict[str, Any]) -> List[str]:
        missing = []
        for required in template.get("required_inputs") or []:
            if required in {"resume_or_profile", "profile_or_resume"} and not state.get("resume_ready"):
                missing.append(required)
            elif required == "target_role" and not state.get("target_role_confirmed"):
                missing.append(required)
            elif required == "target_city_or_remote" and not (state.get("target_cities") or state.get("remote_ok")):
                missing.append(required)
            elif required == "target_jd" and not state.get("target_jd_ready"):
                missing.append(required)
            elif required in {"target_job", "interview_job"} and not state.get("target_job_ready"):
                missing.append(required)
            elif required == "resume_version" and not state.get("resume_version_ready"):
                missing.append(required)
            elif required in {"shortlist", "job_pool", "ranked_jobs"} and not (
                state.get("saved_jobs") or state.get("wishlist_jobs") or state.get("job_pool_ready")
            ):
                missing.append(required)
            elif required in {"application_record", "application_records", "application_result", "application_outcomes"} and not state.get("applications"):
                missing.append(required)
            elif required == "interview_feedback" and not state.get("interviews"):
                missing.append(required)
            elif required in {"offer_details", "market_data"} and not state.get("offers"):
                missing.append(required)
            elif required in {"project_experience", "project_artifact"} and not state.get("portfolio_ready"):
                missing.append(required)
            elif required == "skill_gap" and not state.get("skill_gaps"):
                missing.append(required)
            elif required in {"reflection", "updated_state"} and not (
                state.get("applications") or state.get("interviews") or state.get("offers")
            ):
                missing.append(required)
            elif required == "user_confirmation":
                missing.append(required)
        return missing

    def _blocked_reason(self, template: Dict[str, Any], state: Dict[str, Any]) -> Optional[str]:
        missing = self._missing_inputs(template, state)
        if not missing:
            return None
        labels = {
            "resume_or_profile": "缺少可读取的简历或职业档案",
            "profile_or_resume": "缺少用户背景材料",
            "target_role": "尚未确认目标岗位",
            "target_city_or_remote": "尚未确认城市或远程条件",
            "target_jd": "缺少目标 JD",
            "target_job": "缺少目标岗位",
            "resume_version": "还没有目标岗位简历版本",
            "shortlist": "还没有岗位短名单",
            "job_pool": "还没有候选岗位池",
            "ranked_jobs": "岗位还未排序",
            "application_record": "还没有投递记录",
            "application_records": "还没有投递记录",
            "application_result": "还没有投递结果",
            "application_outcomes": "还没有投递反馈",
            "interview_job": "还没有面试岗位",
            "interview_feedback": "还没有面试反馈",
            "offer_details": "还没有 offer 明细",
            "market_data": "还没有市场对比数据",
            "project_experience": "缺少可展示项目经历",
            "project_artifact": "还没有可展示项目材料",
            "skill_gap": "技能差距尚未提取",
            "reflection": "还没有复盘结论",
            "updated_state": "还没有新的求职状态",
            "user_confirmation": "需要用户确认后才能执行",
        }
        return "；".join(labels.get(item, item) for item in missing[:3])

    def _with_reason(self, nodes: List[Dict[str, Any]], task_id: str, reason: str) -> Dict[str, Any]:
        node = next((item for item in nodes if item.get("task_id") == task_id), None)
        if not node:
            node = nodes[0] if nodes else {}
        current = dict(node)
        current["selection_reason"] = reason
        return current

    def _phase_summary(self, nodes: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        order = []
        by_phase: Dict[str, List[Dict[str, Any]]] = {}
        for node in nodes:
            phase = node.get("phase") or "Other"
            if phase not in by_phase:
                order.append(phase)
                by_phase[phase] = []
            by_phase[phase].append(node)
        result = []
        for phase in order:
            items = by_phase[phase]
            done = sum(1 for item in items if item.get("status") == "DONE")
            blocked = sum(1 for item in items if item.get("status") in {"BLOCKED", "WAITING"})
            running = sum(1 for item in items if item.get("status") == "RUNNING")
            result.append({
                "phase": phase,
                "total": len(items),
                "done": done,
                "running": running,
                "blocked_or_waiting": blocked,
                "progress": round(done / max(1, len(items)), 2),
            })
        return result

    def _edges(self, nodes: List[Dict[str, Any]]) -> List[Dict[str, str]]:
        node_ids = {node.get("task_id") for node in nodes}
        edges = []
        for node in nodes:
            parent = node.get("parent_task_id")
            if parent and parent in node_ids:
                edges.append({"from": parent, "to": node["task_id"], "type": "depends_on"})
        return edges

    def _target_roles(
        self,
        text: str,
        context: Dict[str, Any],
        user_model: Dict[str, Any],
        memories: List[Dict[str, Any]],
    ) -> List[str]:
        roles = []
        for source in [
            user_model.get("target_roles"),
            (context.get("job_intention") or {}).get("positions"),
            (context.get("job_intention") or {}).get("target_positions"),
        ]:
            for item in listify(source):
                if item and item not in roles:
                    roles.append(item)
        for memory in memories:
            value = memory.get("value") or memory.get("summary") or ""
            if memory.get("memory_type") in {"goal", "preference", "skill"}:
                for item in self._roles_from_text(value):
                    if item not in roles:
                        roles.append(item)
        for item in self._roles_from_text(text):
            if item not in roles:
                roles.append(item)
        return roles[:5]

    def _roles_from_text(self, text: str) -> List[str]:
        text = text or ""
        role_patterns = [
            (r"AI\s*Agent\s*Engineer|Agent\s*Engineer|智能体工程师|Agent\s*工程师", "AI Agent Engineer"),
            (r"LLM\s*Engineer|大模型工程师|大模型应用工程师|LLM应用工程师", "LLM 应用工程师"),
            (r"RAG\s*工程师|检索增强", "RAG 工程师"),
            (r"AI\s*产品经理|Agent\s*产品经理|AI PM|AIPM", "AI 产品经理"),
            (r"产品经理|PM", "产品经理"),
            (r"后端|backend|java", "后端工程师"),
            (r"前端|frontend", "前端工程师"),
            (r"算法|机器学习|深度学习", "算法工程师"),
            (r"数据分析|数据科学|data", "数据分析师"),
        ]
        roles = []
        lower = text.lower()
        for pattern, label in role_patterns:
            if re.search(pattern, text, re.IGNORECASE) or re.search(pattern, lower, re.IGNORECASE):
                roles.append(label)
        if not roles and any(word in text for word in ["找工作", "求职", "岗位", "职业"]):
            keywords = extract_keywords(text, limit=4)
            if keywords:
                roles.append(" ".join(keywords[:3]))
        return roles

    def _target_cities(self, text: str, user_model: Dict[str, Any]) -> List[str]:
        cities = []
        for item in listify(user_model.get("target_cities")):
            if item not in cities:
                cities.append(item)
        known = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "苏州", "武汉", "西安", "香港", "San Francisco", "New York", "Remote"]
        for city in known:
            if city.lower() in (text or "").lower() and city not in cities:
                cities.append(city)
        if any(word in (text or "").lower() for word in ["remote", "远程", "居家"]):
            if "Remote" not in cities:
                cities.append("Remote")
        return cities[:6]

    def _constraints(self, text: str, user_model: Dict[str, Any]) -> Dict[str, Any]:
        negative = user_model.get("negative_preferences") or []
        constraints = {
            "remote_ok": any(word in (text or "").lower() for word in ["remote", "远程", "居家"]),
            "negative_preferences": negative[:6],
        }
        salary = user_model.get("salary")
        if salary:
            constraints["salary"] = salary
        if "校招" in (text or ""):
            constraints["job_type"] = "campus"
        elif "实习" in (text or ""):
            constraints["job_type"] = "internship"
        elif "社招" in (text or ""):
            constraints["job_type"] = "experienced"
        return constraints

    def _timeline(self, text: str) -> Dict[str, Any]:
        if "秋招" in (text or ""):
            return {"type": "campus_fall", "label": "秋招"}
        if "春招" in (text or ""):
            return {"type": "campus_spring", "label": "春招"}
        if "本周" in (text or ""):
            return {"type": "weekly", "label": "本周"}
        if "30天" in (text or "") or "30 天" in (text or ""):
            return {"type": "30_day", "label": "30 天"}
        return {"type": "rolling", "label": "持续求职"}

    def _stage(
        self,
        target_role_confirmed: bool,
        resume_ready: bool,
        saved_jobs_count: int,
        job_evidence_count: int,
        applications_count: int,
        interviews_count: int,
        written_tests_count: int,
        offers_count: int,
    ) -> str:
        if offers_count:
            return "Offer"
        if written_tests_count:
            return "Written Test"
        if interviews_count:
            return "Interview"
        if applications_count:
            return "Follow-up"
        if saved_jobs_count:
            return "Match"
        if job_evidence_count:
            return "Job Search"
        if not target_role_confirmed:
            return "Career Positioning"
        if not resume_ready:
            return "Resume"
        return "Resume"

    def _workflow_state(
        self,
        target_role_confirmed: bool,
        resume_ready: bool,
        applications_count: int,
        written_tests_count: int,
        interviews_count: int,
    ) -> Dict[str, Any]:
        if written_tests_count:
            state = "written_test_pending"
            label = "待笔试"
            next_gate = "prepare_written_assessment"
        elif interviews_count:
            state = "interview_pending"
            label = "待面试"
            next_gate = "prepare_interview"
        elif applications_count:
            state = "applied"
            label = "已投递"
            next_gate = "follow_up_or_prepare_assessment"
        elif resume_ready:
            state = "resume_uploaded"
            label = "已上传简历"
            next_gate = "match_resume_to_jobs"
        elif target_role_confirmed:
            state = "direction_confirmed"
            label = "已定方向"
            next_gate = "upload_or_parse_resume"
        else:
            state = "unpositioned"
            label = "未定位"
            next_gate = "confirm_target_role"
        return {
            "state": state,
            "label": label,
            "next_gate": next_gate,
            "counts": {
                "applications": applications_count,
                "pending_written_tests": written_tests_count,
                "pending_interviews": interviews_count,
            },
        }

    def _is_written_assessment(self, interview: Dict[str, Any]) -> bool:
        text = " ".join(
            str(value or "")
            for value in [
                interview.get("type"),
                interview.get("custom_type_name"),
                interview.get("location"),
                interview.get("feedback"),
                interview.get("notes"),
            ]
        ).lower()
        return any(term in text for term in ["笔试", "测评", "在线测试", "机试", "oa", "written", "assessment", "coding test"])

    def _state_progress(
        self,
        target_role_confirmed: bool,
        resume_ready: bool,
        portfolio_ready: bool,
        job_pool_ready: bool,
        applications_count: int,
        interviews_count: int,
        offers_count: int,
    ) -> float:
        checks = [
            target_role_confirmed,
            resume_ready,
            portfolio_ready,
            job_pool_ready,
            applications_count > 0,
            interviews_count > 0,
            offers_count > 0,
        ]
        return round(sum(1 for item in checks if item) / len(checks), 2)

    def _merged_profile(self, context: Dict[str, Any]) -> Dict[str, Any]:
        result = {}
        summary_profile = (context.get("context_summary") or {}).get("profile") or {}
        account_profile = context.get("account_profile") or {}
        for source in [summary_profile, account_profile]:
            if not isinstance(source, dict):
                continue
            for key, value in source.items():
                if value and not result.get(key):
                    result[key] = value
        return result

    def _matched_jobs_from_tools(self, tool_results: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        output = self._tool_output(tool_results, "job_search")
        if isinstance(output, dict):
            return output.get("matched_jobs") or []
        return []

    def _tool_output(self, tool_results: List[Dict[str, Any]], tool_name: str) -> Dict[str, Any]:
        for item in tool_results:
            if self._tool_matches(item, tool_name):
                return item.get("output") or {}
        return {}

    def _tool_succeeded(self, tool_results: List[Dict[str, Any]], tool_name: str) -> bool:
        return any(self._tool_matches(item, tool_name) and item.get("status") == "success" for item in tool_results)

    def _tool_matches(self, item: Dict[str, Any], expected_tool_name: str) -> bool:
        expected = self._canonical_tool_name(expected_tool_name)
        candidates = [
            item.get("tool_name"),
            item.get("canonical_tool_name"),
        ]
        result_payload = item.get("result") or {}
        if isinstance(result_payload, dict):
            candidates.append(result_payload.get("tool_name"))
        return any(self._canonical_tool_name(name) == expected for name in candidates if name)

    def _canonical_tool_name(self, tool_name: Optional[str]) -> str:
        if not tool_name:
            return ""
        return TOOL_NAME_ALIASES.get(tool_name, tool_name)

    def _progress_for_status(self, status: str) -> float:
        return {
            "DONE": 1.0,
            "RUNNING": 0.5,
            "WAITING": 0.15,
            "BLOCKED": 0.0,
            "FAILED": 0.0,
        }.get(status, 0.0)

    def _priority_label(self, score: float) -> str:
        if score >= 0.78:
            return "high"
        if score >= 0.55:
            return "medium"
        return "low"

    def _tool_purpose(self, tool_name: str) -> str:
        purposes = {
            "memory_reader": "读取长期目标、偏好和历史反馈",
            "memory_writer": "把稳定变化写入候选记忆",
            "resume_parser": "读取和结构化简历/职业档案",
            "jd_parser": "解析岗位职责和要求",
            "job_search": "搜索候选岗位",
            "match_engine": "对岗位短名单排序",
            "resume_jd_matcher": "计算简历与 JD 匹配",
            "skill_gap_analyzer": "分析技能匹配和缺口",
            "resume_optimizer": "生成简历修改建议",
            "resume_version_create": "保存目标岗位简历版本",
            "company_search": "补充公司和团队信息",
            "company_research": "研究公司画像、岗位和风险",
            "interview_generator": "生成面试问题和练习计划",
            "star_answer_generator": "生成 STAR 行为题答案框架",
            "calendar_reminder": "生成提醒建议",
            "internal_reminder_create": "创建 JobPal 内部提醒",
            "email_draft": "生成邮件或内推话术草稿",
            "application_tracker": "记录投递状态",
            "application_record_list": "读取投递进展",
            "application_record_update": "更新投递状态",
            "job_save": "保存岗位到短名单",
            "application_link_extract": "提取官方投递链接",
            "interview_record_create": "记录面试安排",
            "interview_record_update": "更新面试进展",
            "offer_analyzer": "比较 offer 和谈薪风险",
            "reflection_writer": "生成复盘和下一轮改进",
            "career_planning_engine": "重新计算任务图",
        }
        return purposes.get(tool_name, "执行当前任务所需工具")

    def _tool_permission(self, tool_name: str) -> str:
        canonical_name = self._canonical_tool_name(tool_name)
        contract = TOOL_CONTRACTS.get(canonical_name, {})
        confirm_tools = {
            "calendar_reminder",
            "email_draft",
            "application_tracker",
            "application_record_update",
            "resume_version_create",
            "interview_record_create",
            "interview_record_update",
            "memory_writer",
        }
        if contract.get("requires_approval") or tool_name in confirm_tools:
            return "confirm_before_execute"
        return "auto_allowed"

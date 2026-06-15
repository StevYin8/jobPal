"""Structured response composition for jojo agent."""
import json
from typing import Any, Dict, List

from app.services.agent.utils import truncate


class ResponseComposer:
    @staticmethod
    def compose(
        intent: str,
        evidence: List[Dict[str, Any]],
        tool_results: List[Dict[str, Any]],
        memory_suggestions: List[Dict[str, Any]],
        written_memories: List[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        by_name = {item.get("tool_name"): item for item in tool_results}
        actions = []
        cards = []

        match_tool = by_name.get("resume_jd_matcher") or {}
        match = ((match_tool.get("output") or {}).get("match") or {}) if match_tool.get("status") == "success" else {}
        if match:
            cards.append({
                "type": "match_summary",
                "title": "简历-JD 匹配",
                "data": {
                    "score": match.get("score"),
                    "level": match.get("level"),
                    "summary": match.get("summary"),
                    "highlights": match.get("highlights") or [],
                    "gaps": match.get("gaps") or [],
                    "suggestions_for_resume": match.get("suggestions_for_resume") or [],
                },
            })
            actions.extend(["生成针对该岗位的简历版本", "制定 7 天补强计划"])

        jd_tool = by_name.get("jd_parser") or {}
        parsed_jd = ((jd_tool.get("output") or {}).get("parsed") or {}) if jd_tool.get("status") == "success" else {}
        if parsed_jd:
            cards.append({
                "type": "jd_parse",
                "title": "岗位要求解析",
                "data": {
                    "job_title": parsed_jd.get("job_title"),
                    "company_name": parsed_jd.get("company_name"),
                    "requirements": parsed_jd.get("requirements") or [],
                    "responsibilities": parsed_jd.get("responsibilities") or [],
                    "tags": parsed_jd.get("tags") or [],
                },
            })

        skill_tool = by_name.get("skill_gap_analyzer") or {}
        skill_output = skill_tool.get("output") or {}
        if skill_output:
            cards.append({
                "type": "skill_gap",
                "title": "技能差距",
                "data": skill_output,
            })

        interview_tool = by_name.get("interview_question_generator") or {}
        if interview_tool.get("status") == "success":
            cards.append({
                "type": "interview_prep",
                "title": "面试准备",
                "data": interview_tool.get("output") or {},
            })
            actions.extend(["生成 STAR 答案", "生成 7 天面试计划"])

        career_tool = by_name.get("career_path_planner") or {}
        if career_tool.get("status") == "success":
            cards.append({
                "type": "career_plan",
                "title": "职业路径规划",
                "data": career_tool.get("output") or {},
            })
            actions.extend(["生成 30 天行动计划", "搜索推荐岗位"])

        if evidence:
            cards.append({
                "type": "evidence",
                "title": "依据",
                "data": [
                    {
                        "source_type": item.get("source_type"),
                        "source_id": item.get("source_id"),
                        "title": item.get("title"),
                        "relevance_score": item.get("relevance_score"),
                    }
                    for item in evidence[:6]
                ],
            })

        written_memories = written_memories or []
        if written_memories:
            cards.append({
                "type": "memory_updates",
                "title": "已自动更新的记忆",
                "data": [
                    {
                        "memory_type": item.get("memory_type"),
                        "key": item.get("key"),
                        "confidence": item.get("confidence"),
                        "decision_reason": item.get("decision_reason"),
                    }
                    for item in written_memories[:4]
                ],
            })

        return {
            "intent": intent,
            "summary": match.get("summary") or "已完成 Agentic RAG 分析，详见结论和依据。",
            "cards": cards,
            "suggested_next_actions": list(dict.fromkeys(actions))[:6],
        }


def render_agent_prompt_context(trace: Dict[str, Any]) -> str:
    if not trace:
        return ""
    intent = trace.get("intent") or {}
    lines = [
        "【Agentic RAG 执行上下文】",
        f"- intent={intent.get('intent')} confidence={intent.get('confidence')}",
        f"- required_context={', '.join(intent.get('required_context') or [])}",
        f"- tools={', '.join(intent.get('requires_tools') or [])}",
        "【执行计划】",
    ]
    for step in trace.get("plan") or []:
        lines.append(f"{step.get('step')}. {step.get('description')}（{step.get('status')}）")

    memory_summary = trace.get("memory_summary")
    if memory_summary:
        lines.append(memory_summary)

    user_model = trace.get("user_model") or {}
    if user_model:
        lines.append("【Career User Model】")
        lines.append(
            f"- stage={user_model.get('stage')} roles={', '.join(user_model.get('target_roles') or [])} "
            f"cities={', '.join(user_model.get('target_cities') or [])}"
        )
        skills = user_model.get("skills") or []
        if skills:
            lines.append(f"- skills={', '.join(skills[:16])}")
        negative = user_model.get("negative_preferences") or []
        if negative:
            lines.append("- negative_preferences=" + "；".join(item.get("label") or item.get("reason") or "" for item in negative[:6]))

    evidence = trace.get("evidence") or []
    if evidence:
        lines.append("【检索证据】")
        for item in evidence[:8]:
            lines.append(
                f"- [{item.get('source_type')}:{item.get('source_id')}] {item.get('title')} "
                f"score={item.get('relevance_score')} content={truncate(item.get('content'), 360)}"
            )

    tools = trace.get("tool_results") or []
    if tools:
        lines.append("【工具结果】")
        for item in tools:
            lines.append(
                f"- {item.get('tool_name')} status={item.get('status')} output="
                f"{truncate(json.dumps(item.get('output'), ensure_ascii=False), 520)}"
            )

    written_memories = trace.get("written_memories") or []
    if written_memories:
        lines.append("【系统自动更新的记忆】")
        for item in written_memories[:4]:
            lines.append(f"- {item.get('memory_type')}.{item.get('key')}: {truncate(item.get('value'), 220)}")

    structured = trace.get("structured_response") or {}
    if structured:
        lines.append("【结构化输出草案】")
        lines.append(truncate(json.dumps(structured, ensure_ascii=False), 1200))

    lines.append("【回答要求】")
    lines.append("- 基于上述证据和工具结果回答，不要编造岗位、公司或用户经历。")
    lines.append("- 输出包含：结论、关键理由、证据/依据、风险或不足、下一步行动。")
    lines.append("- 如果证据不足，明确说“不确定”，并只追问 1 个最关键问题。")
    lines.append("- 如果系统已更新记忆，可以轻描淡写提一句“我会记住这个偏好/目标”。")
    return "\n".join(lines)

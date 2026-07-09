"""Structured response composition for jojo agent."""
import json
from typing import Any, Dict, List, Optional

from app.services.agent.utils import extract_profile_text, truncate


class ResponseComposer:
    @staticmethod
    def compose(
        intent: str,
        evidence: List[Dict[str, Any]],
        tool_results: List[Dict[str, Any]],
        memory_suggestions: List[Dict[str, Any]],
        written_memories: List[Dict[str, Any]] = None,
        career_plan: Dict[str, Any] = None,
        requested_job_count: int = 3,
        job_recommendation_result: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        by_name = {item.get("tool_name"): item for item in tool_results}
        actions = []
        cards = []

        career_plan = career_plan or {}
        current_task = career_plan.get("current_task") or {}
        if current_task:
            cards.append({
                "type": "career_task_graph",
                "title": "Jojo 求职任务拆解",
                "data": {
                    "career_stage": (career_plan.get("career_state") or {}).get("career_stage"),
                    "progress": (career_plan.get("career_state") or {}).get("progress"),
                    "current_task": current_task,
                    "phase_summary": ((career_plan.get("task_graph") or {}).get("phase_summary") or [])[:12],
                    "execution_plan": career_plan.get("execution_plan") or {},
                    "replan": career_plan.get("replan") or {},
                },
            })
            if current_task.get("title"):
                actions.append(current_task["title"])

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

        job_recommendation_result = job_recommendation_result or {}
        recommendation_jobs = job_recommendation_result.get("recommendations") or []
        if recommendation_jobs:
            cards.append({
                "type": "job_recommendations",
                "title": "JobPal 职位库推荐",
                "data": {
                    "source": "jobpal_jobs",
                    "requested_count": job_recommendation_result.get("requested_count") or requested_job_count,
                    "returned_count": len(recommendation_jobs),
                    "candidate_count": job_recommendation_result.get("candidate_count"),
                    "requested_city": job_recommendation_result.get("requested_city"),
                    "ranking_status": job_recommendation_result.get("status"),
                    "validation_warnings": job_recommendation_result.get("warnings") or [],
                    "matched_jobs": [
                        {
                            "job_id": job.get("job_id") or job.get("id") or job.get("source_id"),
                            "source_id": job.get("source_id"),
                            "title": job.get("title"),
                            "company": job.get("company"),
                            "city": job.get("city") or job.get("location"),
                            "salary": job.get("salary") or job.get("salary_raw"),
                            "salary_raw": job.get("salary_raw") or job.get("salary"),
                            "salary_min": job.get("salary_min"),
                            "salary_max": job.get("salary_max"),
                            "experience_required": job.get("experience_required"),
                            "education_required": job.get("education_required"),
                            "is_remote": job.get("is_remote"),
                            "tags": job.get("tags") or [],
                            "skills": job.get("skills") or [],
                            "url": job.get("url"),
                            "application_url": job.get("application_url"),
                            "score": job.get("score"),
                            "rank": job.get("rank"),
                            "reason": job.get("reason"),
                            "risk": job.get("risk"),
                            "next_action": job.get("next_action"),
                            "evidence": job.get("evidence") or [],
                        }
                        for job in recommendation_jobs
                    ],
                },
            })
            actions.extend(["查看推荐岗位详情", "收藏高匹配岗位", "加入求职跟进清单"])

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
            "summary": (
                current_task.get("selection_reason")
                or match.get("summary")
                or "已完成 Agentic RAG 分析，详见结论和依据。"
            ),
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

    memory_plan = trace.get("memory_plan") or {}
    prompt_sections = trace.get("memory_prompt_sections") or memory_plan.get("prompt_sections") or {}
    if prompt_sections:
        lines.append("【Jojo Memory Context】")
        section_labels = {
            "working_context": "短期工作上下文",
            "confirmed_memories": "确认长期记忆",
            "candidate_memories": "候选记忆（仅作参考，不作为硬约束）",
        }
        for section_key in memory_plan.get("injection_order") or ["working_context", "confirmed_memories", "candidate_memories"]:
            content = prompt_sections.get(section_key)
            if not content:
                continue
            lines.append(f"【{section_labels.get(section_key, section_key)}】")
            lines.append(truncate(content, 1400))
        warnings = memory_plan.get("warnings") or []
        if warnings:
            lines.append("【记忆预算提示】")
            for item in warnings[:3]:
                lines.append(f"- {item.get('code')}: {truncate(item.get('message'), 220)}")
        selected_reason = memory_plan.get("selected_reason") or []
        if selected_reason:
            lines.append("【记忆选择依据】")
            for item in selected_reason[:4]:
                lines.append(
                    f"- {item.get('memory_id')} score={item.get('score')} reason={item.get('reason')}"
                )
    else:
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

    profile_text = extract_profile_text(trace.get("profile_context") or {})
    if profile_text:
        lines.append("【职业档案 / 简历档案】")
        lines.append(truncate(profile_text, 3200))

    resumes = trace.get("resume_context") or []
    if resumes:
        lines.append("【已上传简历】")
        for item in resumes[:3]:
            markers = []
            if item.get("is_default"):
                markers.append("默认")
            if item.get("has_content"):
                markers.append("已读取正文")
            elif item.get("has_file"):
                markers.append("有文件但正文读取失败")
            label = f"（{'，'.join(markers)}）" if markers else ""
            lines.append(
                f"- {item.get('name') or item.get('file_name') or item.get('id')}{label} "
                f"type={item.get('file_type') or item.get('content_type') or 'unknown'}"
            )
            content = item.get("content")
            if content:
                lines.append(f"  简历摘录：{truncate(content, 1400)}")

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

    recommendation_result = trace.get("job_recommendation_result") or {}
    if recommendation_result and (
        recommendation_result.get("candidate_count")
        or recommendation_result.get("status") in {"success", "partial", "failed"}
    ):
        lines.append("【岗位推荐排序状态】")
        lines.append(
            f"- status={recommendation_result.get('status')} requested={recommendation_result.get('requested_count')} "
            f"returned={recommendation_result.get('returned_count')} candidates={recommendation_result.get('candidate_count')} "
            f"city={recommendation_result.get('requested_city') or ''}"
        )
        warnings = recommendation_result.get("warnings") or []
        if warnings:
            lines.append("- validation_warnings=" + "；".join(str(item) for item in warnings[:6]))
        if not recommendation_result.get("recommendations"):
            lines.append("- 没有通过后端校验的推荐 JSON；正文不得自行输出具体岗位推荐，也不得从候选池改写出文字推荐。")

    career_plan = trace.get("career_plan") or {}
    if career_plan:
        state = career_plan.get("career_state") or {}
        current_task = career_plan.get("current_task") or {}
        execution_plan = career_plan.get("execution_plan") or {}
        lines.append("【Career Planning Engine】")
        lines.append(
            f"- stage={state.get('career_stage')} progress={state.get('progress')} "
            f"resume_ready={state.get('resume_ready')} applications={state.get('applications')} "
            f"interviews={state.get('interviews')} offers={state.get('offers')}"
        )
        if current_task:
            lines.append(
                f"- current_task={current_task.get('task_id')} phase={current_task.get('phase')} "
                f"status={current_task.get('status')} title={current_task.get('title')}"
            )
            if current_task.get("selection_reason"):
                lines.append(f"- selection_reason={current_task.get('selection_reason')}")
            if current_task.get("blocked_reason"):
                lines.append(f"- blocked_reason={current_task.get('blocked_reason')}")
        phase_summary = ((career_plan.get("task_graph") or {}).get("phase_summary") or [])[:12]
        if phase_summary:
            lines.append("- phase_progress=" + truncate(json.dumps(phase_summary, ensure_ascii=False), 900))
        tool_steps = execution_plan.get("steps") or []
        if tool_steps:
            lines.append("- execution_tools=" + " -> ".join(item.get("tool_name") for item in tool_steps))
        if execution_plan.get("missing_inputs"):
            lines.append("- missing_inputs=" + ", ".join(execution_plan.get("missing_inputs") or []))

    written_memories = trace.get("written_memories") or []
    if written_memories:
        lines.append("【系统自动更新的记忆】")
        for item in written_memories[:4]:
            lines.append(f"- {item.get('memory_type')}.{item.get('key')}: {truncate(item.get('value'), 220)}")

    structured = trace.get("structured_response") or {}
    if structured:
        lines.append("【结构化输出草案】")
        lines.append(truncate(json.dumps(structured, ensure_ascii=False), 1200))
        recommendation_cards = [
            card for card in (structured.get("cards") or [])
            if card.get("type") == "job_recommendations"
        ]
        for card in recommendation_cards[:1]:
            data = card.get("data") or {}
            jobs = data.get("matched_jobs") or []
            if not jobs:
                continue
            lines.append("【已校验岗位推荐 JSON】")
            lines.append(f"- 排序模型已返回并通过后端校验 {len(jobs)} 个职位；正文不能新增、替换或删除推荐对象。")
            lines.append("- reason/risk/next_action/evidence 已写入结构化卡片，Web 端会逐条渲染；正文只需要一句简短总述或必要说明。")
            lines.append("- 不要重新生成岗位列表，不要输出 JSON，不要输出 <<<ACTION:ADD_JOB>>> 或 <<<END_ACTION>>>。")

    lines.append("【回答要求】")
    lines.append("- 基于上述证据、职业档案、简历摘录和工具结果回答，不要编造岗位、公司或用户经历。")
    lines.append("- 推荐具体岗位时，只能使用工具结果或检索证据中的真实岗位；不要凭常识编写公司/岗位名称。")
    lines.append("- 如果结构化输出包含 job_recommendations，最终推荐已经由 JSON 卡片承载；正文不要逐条重复推荐理由、风险点和下一步动作。")
    lines.append("- 如果用户在要岗位推荐但结构化输出没有 job_recommendations，说明当前没有通过校验的推荐结果，不要用自然语言兜底推荐岗位。")
    lines.append("- 不要在回答中输出内部动作协议或控制标记，例如 <<<ACTION:...>>>、<<<END_ACTION>>>。")
    lines.append("- 如果已读取到职业档案或简历正文，主动引用具体经历/项目，不要要求用户重新发送简历或原始描述。")
    lines.append("- 当用户问“中科院工作能不能往 Agent 靠”这类问题时，先分析档案里已有的中科院经历和相关项目，再说明还缺哪些细节。")
    lines.append("- 如果 Career Planning Engine 提供了 current_task，回答要围绕这个下一步行动，不要把完整任务图一次性塞给用户。")
    lines.append("- 先用一句自然、温暖、有判断的回应接住用户，再给关键理由和下一步行动。")
    lines.append("- 如果证据不足，明确说“不确定”，并只追问 1 个最关键问题。")
    lines.append("- 如果系统已更新记忆，可以轻描淡写提一句“我会记住这个偏好/目标”。")
    lines.append("- 候选记忆只能作为弱线索；遇到候选与确认记忆冲突时，优先确认记忆并说明不确定。")
    return "\n".join(lines)


def _format_job_location(value: Any) -> str:
    if isinstance(value, (list, tuple, set)):
        parts = [str(item).strip() for item in value if str(item).strip()]
        return "、".join(parts)
    return str(value or "").strip()


def _job_recommendation_jobs(trace: Dict[str, Any]) -> List[Dict[str, Any]]:
    structured = (trace or {}).get("structured_response") or {}
    cards = structured.get("cards") or []
    jobs: List[Dict[str, Any]] = []
    seen = set()
    for card in cards:
        if card.get("type") != "job_recommendations":
            continue
        data = card.get("data") or {}
        matched = data.get("matched_jobs") or data.get("jobs") or []
        if not isinstance(matched, list):
            continue
        max_jobs = data.get("returned_count") or data.get("requested_count") or len(matched)
        try:
            max_jobs = int(max_jobs)
        except (TypeError, ValueError):
            max_jobs = len(matched)
        for job in matched:
            if len(jobs) >= max_jobs:
                return jobs
            if not isinstance(job, dict):
                continue
            job_id = job.get("job_id") or job.get("id") or job.get("source_id")
            if not job_id or str(job_id) in seen:
                continue
            seen.add(str(job_id))
            jobs.append(job)
    return jobs


def deterministic_job_recommendation_answer(trace: Dict[str, Any]) -> Optional[str]:
    jobs = _job_recommendation_jobs(trace)
    if not jobs:
        return None

    top = jobs[0]
    company = top.get("company") or "公司待确认"
    title = top.get("title") or "职位待确认"
    city = _format_job_location(top.get("city") or top.get("location"))
    reason = truncate(top.get("reason"), 180)
    risk = truncate(top.get("risk"), 140)

    lines = [
        f"我从 JobPal 职位库筛出 {len(jobs)} 个真实岗位，下面卡片是最终推荐清单。",
        "",
        f"首推：{company} - {title}" + (f" · {city}" if city else "") + "。",
    ]
    if reason:
        lines.append(f"理由：{reason}")
    if risk:
        lines.append(f"需要确认：{risk}")
    lines.extend([
        "",
        "你可以直接从卡片查看详情、去投递、收藏或加入跟进。",
    ])
    return "\n".join(lines)

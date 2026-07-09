"""LLM-backed job recommendation ranking for JOJO chat."""
import json
from typing import Any, Dict, List, Optional, Tuple

from loguru import logger

from app.schemas.chat import ChatRequest
from app.services.agent.utils import (
    extract_profile_text,
    listify,
    normalize_job_signature,
    requested_excluded_job_ids,
    requested_excluded_job_signatures,
    truncate,
)
from app.services.ai_service import AIService, AIServiceError
from app.services.job_quality import is_unknown_company


CITY_KEYWORDS = (
    "北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "苏州",
    "武汉", "西安", "厦门", "长沙", "郑州", "重庆", "天津", "远程",
)


class LLMJobRecommendationService:
    """Rank a real JobPal candidate pool with an LLM and validate the JSON output."""

    RECOMMENDATION_INTENTS = {
        "job_search",
        "job_recommendation",
        "career_planning",
        "jd_matching",
        "interview_prep",
    }

    def __init__(self, ai_service: Optional[AIService] = None):
        self.ai_service = ai_service or AIService()

    def recommend(
        self,
        *,
        intent: str,
        request: ChatRequest,
        tool_results: List[Dict[str, Any]],
        profile_context: Dict[str, Any],
        resume_context: List[Dict[str, Any]],
        user_model: Dict[str, Any],
        memory_plan: Dict[str, Any],
        requested_count: int,
    ) -> Dict[str, Any]:
        requested_count = max(1, min(int(requested_count or 3), 5))
        excluded_job_ids = set(requested_excluded_job_ids(request))
        excluded_job_signatures = set(requested_excluded_job_signatures(request))
        candidate_jobs = self._candidate_jobs_from_tools(
            tool_results,
            excluded_job_ids=excluded_job_ids,
            excluded_job_signatures=excluded_job_signatures,
        )
        requested_city = self._requested_city(request, user_model)

        result = {
            "status": "skipped",
            "source": "jobpal_jobs",
            "requested_count": requested_count,
            "returned_count": 0,
            "candidate_count": len(candidate_jobs),
            "requested_city": requested_city,
            "excluded_job_ids": list(excluded_job_ids),
            "excluded_job_signatures": list(excluded_job_signatures),
            "recommendations": [],
            "warnings": [],
            "usage": {},
        }
        if intent not in self.RECOMMENDATION_INTENTS:
            result["warnings"].append("intent_not_recommendation")
            return result
        if not candidate_jobs:
            result["warnings"].append("empty_candidate_pool")
            return result

        prompt_payload = self._prompt_payload(
            request=request,
            candidate_jobs=candidate_jobs,
            profile_context=profile_context,
            resume_context=resume_context,
            user_model=user_model,
            memory_plan=memory_plan,
            requested_count=requested_count,
            requested_city=requested_city,
            excluded_job_ids=excluded_job_ids,
            excluded_job_signatures=excluded_job_signatures,
        )

        try:
            parsed, usage, raw_text = self._call_ranker(prompt_payload)
        except AIServiceError as exc:
            logger.warning(f"Job recommendation ranker failed: {exc.code} - {exc.message}")
            result["status"] = "failed"
            result["warnings"].append(exc.code)
            return result
        except Exception as exc:
            logger.warning(f"Job recommendation ranker unexpected failure: {exc}")
            result["status"] = "failed"
            result["warnings"].append("RANKER_FAILED")
            return result

        recommendations, warnings = self._validate_recommendations(
            parsed=parsed,
            candidate_jobs=candidate_jobs,
            requested_count=requested_count,
            requested_city=requested_city,
            excluded_job_ids=excluded_job_ids,
            excluded_job_signatures=excluded_job_signatures,
        )
        result.update({
            "status": "success" if recommendations else "failed",
            "returned_count": len(recommendations),
            "recommendations": recommendations,
            "warnings": result["warnings"] + warnings,
            "usage": usage or {},
            "raw_model_output_preview": truncate(raw_text, 1200),
        })
        if len(recommendations) != requested_count:
            result["status"] = "partial" if recommendations else "failed"
        return result

    def _call_ranker(self, payload: Dict[str, Any]) -> Tuple[Dict[str, Any], Dict[str, int], str]:
        system_prompt = (
            "你是 JobPal 的职位推荐排序器。你的职责是从 JobPal 数据库候选职位中选择最终推荐，"
            "并只返回可解析 JSON。\n"
            "硬规则：\n"
            "1. 只能选择 candidate_jobs 里已有的 job_id，不能编造公司、岗位或链接。\n"
            "2. recommendations 长度必须等于 requested_count；如果合格候选不足，只返回合格数量并在 warnings 说明。\n"
            "3. 如果 requested_city 非空，只能选择 city_text 包含该城市的职位；requested_city=远程 时只能选择 is_remote=true 的职位。\n"
            "4. company_unknown_or_placeholder=true 的候选绝不能推荐。\n"
            "5. rank 必须从 1 开始连续递增，按推荐优先级排序。\n"
            "6. reason、risk、next_action 必须基于候选职位、用户简历/职业档案/记忆中的证据，不要泛泛而谈。\n"
            "7. evidence 是 1-3 条短证据，指出你用到的用户背景或职位要求。\n\n"
            "只返回这个 JSON 结构，不要 Markdown，不要解释：\n"
            '{"recommendations":[{"job_id":"候选 job_id","rank":1,"reason":"推荐理由","risk":"风险点","next_action":"下一步动作","evidence":["证据1"]}],"warnings":[]}'
        )
        user_prompt = json.dumps(payload, ensure_ascii=False, default=str)
        response_text, usage = self.ai_service._call_model(
            system_prompt=system_prompt,
            user_prompt=user_prompt,
            temperature=0.2,
        )
        parsed = self.ai_service._parse_json_response(response_text)
        if isinstance(parsed, list):
            parsed = {"recommendations": parsed}
        if not isinstance(parsed, dict):
            raise AIServiceError("Job recommendation ranker did not return a JSON object.", code="OUTPUT_PARSE_FAILED")
        return parsed, usage, response_text

    def _prompt_payload(
        self,
        *,
        request: ChatRequest,
        candidate_jobs: List[Dict[str, Any]],
        profile_context: Dict[str, Any],
        resume_context: List[Dict[str, Any]],
        user_model: Dict[str, Any],
        memory_plan: Dict[str, Any],
        requested_count: int,
        requested_city: Optional[str],
        excluded_job_ids: set,
        excluded_job_signatures: set,
    ) -> Dict[str, Any]:
        prompt_sections = memory_plan.get("prompt_sections") or {}
        resume_summaries = []
        for item in resume_context[:3]:
            resume_summaries.append({
                "name": item.get("name") or item.get("file_name") or item.get("id"),
                "is_default": item.get("is_default"),
                "content_preview": truncate(item.get("content"), 1800) if item.get("content") else "",
            })
        return {
            "user_request": request.message,
            "requested_count": requested_count,
            "requested_city": requested_city,
            "excluded_job_ids": sorted(excluded_job_ids),
            "excluded_job_signatures": sorted(excluded_job_signatures),
            "career_profile_text": truncate(extract_profile_text(profile_context), 3200),
            "resume_context": resume_summaries,
            "user_model": {
                "stage": user_model.get("stage"),
                "target_roles": user_model.get("target_roles") or [],
                "target_cities": user_model.get("target_cities") or [],
                "skills": (user_model.get("skills") or [])[:30],
                "negative_preferences": user_model.get("negative_preferences") or [],
            },
            "memory_context": {
                "working_context": truncate(prompt_sections.get("working_context"), 1200),
                "confirmed_memories": truncate(prompt_sections.get("confirmed_memories"), 1600),
            },
            "candidate_jobs": [self._job_for_prompt(job) for job in candidate_jobs[:12]],
        }

    def _candidate_jobs_from_tools(
        self,
        tool_results: List[Dict[str, Any]],
        excluded_job_ids: Optional[set] = None,
        excluded_job_signatures: Optional[set] = None,
    ) -> List[Dict[str, Any]]:
        jobs = []
        seen_ids = set()
        excluded_job_ids = excluded_job_ids or set()
        excluded_job_signatures = excluded_job_signatures or set()
        for result in tool_results or []:
            if result.get("tool_name") != "job_search" or result.get("status") != "success":
                continue
            for raw_job in ((result.get("output") or {}).get("matched_jobs") or []):
                job_id = self._job_id(raw_job)
                if not job_id or job_id in seen_ids or job_id in excluded_job_ids:
                    continue
                if self._job_signature(raw_job) in excluded_job_signatures:
                    continue
                if is_unknown_company(raw_job.get("company")):
                    continue
                seen_ids.add(job_id)
                jobs.append(raw_job)
        return jobs[:12]

    def _validate_recommendations(
        self,
        *,
        parsed: Dict[str, Any],
        candidate_jobs: List[Dict[str, Any]],
        requested_count: int,
        requested_city: Optional[str],
        excluded_job_ids: Optional[set] = None,
        excluded_job_signatures: Optional[set] = None,
    ) -> Tuple[List[Dict[str, Any]], List[str]]:
        warnings = []
        excluded_job_ids = excluded_job_ids or set()
        excluded_job_signatures = excluded_job_signatures or set()
        raw_items = parsed.get("recommendations")
        if not isinstance(raw_items, list):
            raw_items = []
            warnings.append("missing_recommendations_array")

        model_warnings = parsed.get("warnings") or []
        if isinstance(model_warnings, list):
            warnings.extend(str(item) for item in model_warnings[:5] if item)

        candidates_by_id = {self._job_id(job): job for job in candidate_jobs if self._job_id(job)}
        validated = []
        seen_ids = set()
        for item in raw_items:
            if not isinstance(item, dict):
                warnings.append("invalid_recommendation_item")
                continue
            job_id = str(item.get("job_id") or item.get("id") or item.get("source_id") or "").strip()
            job = candidates_by_id.get(job_id)
            if not job:
                warnings.append(f"job_id_not_in_candidate_pool:{job_id or 'empty'}")
                continue
            if job_id in seen_ids:
                warnings.append(f"duplicate_job_id:{job_id}")
                continue
            if job_id in excluded_job_ids:
                warnings.append(f"excluded_job_id:{job_id}")
                continue
            if self._job_signature(job) in excluded_job_signatures:
                warnings.append(f"excluded_job_signature:{job_id}")
                continue
            if is_unknown_company(job.get("company")):
                warnings.append(f"unknown_company:{job_id}")
                continue
            if requested_city and not self._city_matches_job(requested_city, job):
                warnings.append(f"city_mismatch:{job_id}")
                continue

            seen_ids.add(job_id)
            enriched = {
                **job,
                "job_id": job_id,
                "id": job_id,
                "rank": self._safe_rank(item.get("rank"), len(validated) + 1),
                "reason": truncate(item.get("reason"), 500),
                "risk": truncate(item.get("risk"), 360),
                "next_action": truncate(item.get("next_action"), 300),
                "evidence": [
                    truncate(evidence, 180)
                    for evidence in listify(item.get("evidence"))[:3]
                    if truncate(evidence, 180)
                ],
            }
            validated.append(enriched)

        validated.sort(key=lambda job: self._safe_rank(job.get("rank"), 999))
        if len(validated) > requested_count:
            warnings.append("too_many_recommendations_trimmed")
            validated = validated[:requested_count]
        for index, job in enumerate(validated, start=1):
            job["rank"] = index
        if len(validated) != requested_count:
            warnings.append(f"recommendation_count_mismatch:{len(validated)}/{requested_count}")
        return validated, warnings

    def _job_for_prompt(self, job: Dict[str, Any]) -> Dict[str, Any]:
        city_text = "、".join(listify(job.get("city") or job.get("location")))
        return {
            "job_id": self._job_id(job),
            "title": job.get("title"),
            "company": job.get("company"),
            "company_unknown_or_placeholder": is_unknown_company(job.get("company")),
            "city_text": city_text,
            "salary": job.get("salary") or job.get("salary_raw"),
            "experience_required": job.get("experience_required"),
            "education_required": job.get("education_required"),
            "is_remote": bool(job.get("is_remote")),
            "tags": (job.get("tags") or [])[:8],
            "skills": (job.get("skills") or [])[:12],
            "quality_score": job.get("score"),
        }

    def _job_id(self, job: Dict[str, Any]) -> str:
        value = job.get("job_id") or job.get("id") or job.get("source_id")
        return str(value).strip() if value is not None else ""

    def _job_signature(self, job: Dict[str, Any]) -> str:
        return normalize_job_signature(job.get("company"), job.get("title"))

    def _requested_city(self, request: ChatRequest, user_model: Dict[str, Any]) -> Optional[str]:
        text = str(getattr(request, "message", "") or "")
        for city in CITY_KEYWORDS:
            if city in text:
                return city
        cities = user_model.get("target_cities") or []
        return str(cities[0]).strip() if cities else None

    def _city_matches_job(self, requested_city: str, job: Dict[str, Any]) -> bool:
        if requested_city == "远程":
            return bool(job.get("is_remote"))
        city_text = "、".join(listify(job.get("city") or job.get("location")))
        return requested_city in city_text

    def _safe_rank(self, value: Any, fallback: int) -> int:
        try:
            rank = int(value)
        except (TypeError, ValueError):
            return fallback
        return rank if rank > 0 else fallback

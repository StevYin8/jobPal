"""Retrieval and rerank service for jojo agent."""
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy import String, cast, desc, or_
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.agent import AgentTask
from app.models.job import CompanyProfile, Job
from app.services.agent.knowledge_base_service import KnowledgeBaseService
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, listify, truncate
from app.services.job_quality import complete_job_filter


CITY_KEYWORDS = (
    "北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "苏州",
    "武汉", "西安", "重庆", "天津", "长沙", "郑州", "青岛", "厦门",
    "旧金山", "纽约", "伦敦", "新加坡", "香港",
)


def _city_from_query(text: str) -> Optional[str]:
    for city in CITY_KEYWORDS:
        if city in text:
            return city
    return None


class EmbeddingService:
    """DashScope embedding wrapper with deterministic local fallback."""

    def __init__(self):
        settings = get_settings()
        self.api_key = settings.dashscope_api_key
        self.model = settings.ai_embedding_model

    def embed_query(self, text: str) -> Tuple[List[float], str]:
        vectors, backend = self.embed_documents([text], text_type="query")
        return (vectors[0] if vectors else hash_embedding(text), backend)

    def embed_documents(self, texts: List[str], text_type: str = "document") -> Tuple[List[List[float]], str]:
        clean_texts = [truncate(text, 1800) for text in texts]
        if not clean_texts:
            return [], "empty"
        try:
            from dashscope import TextEmbedding

            response = TextEmbedding.call(
                model=self.model,
                input=clean_texts,
                api_key=self.api_key,
                text_type=text_type,
            )
            status_code = int(getattr(response, "status_code", 0) or 0)
            output = getattr(response, "output", None) or {}
            if status_code >= 400 or not isinstance(output, dict):
                raise ValueError(getattr(response, "message", "embedding request failed"))
            items = output.get("embeddings") or []
            vectors = [item.get("embedding") for item in items if isinstance(item, dict) and item.get("embedding")]
            if len(vectors) != len(clean_texts):
                raise ValueError("embedding response length mismatch")
            return vectors, self.model
        except Exception:
            return [hash_embedding(text) for text in clean_texts], "hash_fallback"


class RAGService:
    PRIVATE_KNOWLEDGE_TYPES = {"user_private", "memory", "task_state"}
    ALL_KNOWLEDGE_TYPES = [
        "memory",
        "user_private",
        "job",
        "company",
        "skill_knowledge",
        "resume_template",
        "interview_experience",
        "industry_knowledge",
        "recruiting_timeline",
        "task_state",
        "career_knowledge",
    ]
    TOOL_KNOWLEDGE_TYPES = [
        "all",
        "job",
        "jobs",
        "company",
        "companies",
        "career",
        "career_knowledge",
        "knowledge",
        "skill",
        "skill_knowledge",
        "resume",
        "resume_template",
        "interview_experience",
        "industry_knowledge",
        "recruiting_timeline",
        "user",
        "private",
        "user_private",
        "memory",
        "memories",
        "state",
        "task_state",
    ]
    KNOWLEDGE_TYPE_ALIASES = {
        "jobs": "job",
        "job_knowledge": "job",
        "companies": "company",
        "company_knowledge": "company",
        "career": "career_knowledge",
        "career_state": "task_state",
        "state": "task_state",
        "resume": "user_private",
        "user": "user_private",
        "private": "user_private",
        "memories": "memory",
        "knowledge": "career_knowledge",
    }
    INTENT_KNOWLEDGE_TYPES = {
        "career_planning": ["memory", "user_private", "job", "company", "skill_knowledge", "industry_knowledge", "task_state", "career_knowledge"],
        "resume_diagnosis": ["memory", "user_private", "job", "skill_knowledge", "resume_template", "career_knowledge"],
        "jd_matching": ["memory", "user_private", "job", "skill_knowledge", "career_knowledge"],
        "interview_prep": ["memory", "user_private", "job", "company", "interview_experience", "skill_knowledge"],
        "job_recommendation": ["memory", "user_private", "job", "company", "skill_knowledge"],
        "job_search": ["job", "company", "recruiting_timeline"],
        "task_followup": ["memory", "task_state", "user_private"],
        "offer_analysis": ["memory", "user_private", "company", "career_knowledge"],
        "general_qa": ["memory", "career_knowledge"],
    }
    DEFAULT_CONTEXT_BUDGET_CHARS = 6000
    SOURCE_PRIORITY = {
        "job_description": 1.0,
        "user_resume": 0.98,
        "user_profile": 0.96,
        "jojo_memory": 0.95,
        "career_task_state": 0.93,
        "company_profile": 0.9,
        "company_job_aggregate": 0.86,
        "skill_knowledge": 0.82,
        "resume_template": 0.8,
        "interview_experience": 0.8,
        "industry_knowledge": 0.78,
        "recruiting_timeline": 0.76,
        "career_knowledge": 0.74,
        "company": 0.72,
        "skill": 0.72,
    }

    def __init__(self, db: Session, embedding_service: Optional[EmbeddingService] = None):
        self.db = db
        self.embedding_service = embedding_service or EmbeddingService()

    @classmethod
    def knowledge_types_for_intent(cls, intent: str) -> List[str]:
        return list(cls.INTENT_KNOWLEDGE_TYPES.get(intent, cls.INTENT_KNOWLEDGE_TYPES["general_qa"]))

    def retrieve(
        self,
        query_text: str,
        intent: str = "general_qa",
        context: Optional[Dict[str, Any]] = None,
        user: Any = None,
        knowledge_types: Optional[List[str]] = None,
        limit: int = 8,
        context_budget_chars: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Retrieve JobPal evidence across public, internal, and private sources.

        The public API is intentionally evidence-first: callers get source typed
        chunks, citations, ACL metadata, and warnings instead of a generated answer.
        """
        context = context or {}
        private_access = self._has_private_access(user)
        normalized_types = self._normalize_knowledge_types(knowledge_types, intent)
        per_type_limit = max(2, min(8, limit))
        expanded_query = self._expanded_query(query_text, context, include_private=private_access)
        items: List[Dict[str, Any]] = []
        warnings: List[str] = []
        retrieval_plan = []

        for knowledge_type in normalized_types:
            before_count = len(items)
            if knowledge_type == "job":
                items.extend(self.retrieve_jobs(expanded_query, context, limit=per_type_limit))
            elif knowledge_type == "company":
                items.extend(self.retrieve_companies(expanded_query, limit=per_type_limit))
            elif knowledge_type in {"career", "career_knowledge", "skill", "skill_knowledge", "resume_template", "interview_experience", "industry_knowledge", "recruiting_timeline"}:
                items.extend(self.retrieve_knowledge(intent, knowledge_type=knowledge_type, query_text=expanded_query))
            elif knowledge_type == "user_private":
                if private_access:
                    items.extend(self.retrieve_user_private_context(expanded_query, context, limit=per_type_limit))
                else:
                    warnings.append("未提供 user，已跳过用户私有知识检索。")
            elif knowledge_type == "memory":
                if private_access:
                    items.extend(self.retrieve_memories(user, expanded_query, intent, limit=per_type_limit))
                else:
                    warnings.append("未提供 user，已跳过 Jojo 记忆检索。")
            elif knowledge_type == "task_state":
                if private_access:
                    items.extend(self.retrieve_task_state(user, expanded_query, limit=per_type_limit))
                else:
                    warnings.append("未提供 user，已跳过任务状态检索。")
            retrieval_plan.append({
                "knowledge_type": knowledge_type,
                "retrieved_count": len(items) - before_count,
            })

        ranked_all = self._rerank_items(expanded_query, items)
        budgeted, budget_warnings, budget_metadata = self._select_context_budget(
            ranked_all,
            limit=limit,
            context_budget_chars=context_budget_chars,
        )
        ranked = budgeted
        warnings.extend(budget_warnings)
        warnings.extend(self._source_warnings(normalized_types, retrieval_plan, ranked))
        if not ranked:
            warnings.append("没有检索到足够证据，回答时需要明确不确定性并请求补充材料。")
        return {
            "query": truncate(query_text, 500),
            "expanded_query": truncate(expanded_query, 900),
            "intent": intent,
            "knowledge_types": normalized_types,
            "retrieval_plan": retrieval_plan,
            "items": ranked,
            "citations": self._citations(ranked),
            "warnings": warnings,
            "metadata": {
                "acl": self._acl_summary(normalized_types, private_access),
                "context_budget": budget_metadata,
                "generated_at": datetime.utcnow().isoformat(),
            },
        }

    def retrieve_jobs(self, query_text: str, context: Dict[str, Any], limit: int = 6) -> List[Dict[str, Any]]:
        keywords = extract_keywords(query_text, limit=8)
        current_job = (context.get("context_summary") or {}).get("selected_job") or {}
        if current_job:
            keywords.extend(extract_keywords(
                f"{current_job.get('title')} {current_job.get('company')} {' '.join(current_job.get('tags') or [])}",
                6,
            ))

        filters = []
        for keyword in keywords[:10]:
            pattern = f"%{keyword}%"
            filters.append(Job.title.ilike(pattern))
            filters.append(Job.company.ilike(pattern))
            filters.append(Job.description.ilike(pattern))
            filters.append(Job.search_text.ilike(pattern))

        query = self.db.query(Job).filter(Job.is_active == True, complete_job_filter())
        if filters:
            query = query.filter(or_(*filters))
        city = _city_from_query(query_text or "")
        if city:
            query = query.filter(cast(Job.city, String).ilike(f"%{city}%"))
        jobs = query.order_by(desc(Job.search_quality_score), desc(Job.pub_date)).limit(max(limit * 4, limit)).all()

        job_texts = []
        for job in jobs:
            job_texts.append(" ".join([
                job.title or "",
                job.company or "",
                job.search_text or "",
                job.description or "",
                " ".join(listify(job.skills)),
            ]).lower())

        evidence = []
        keyword_set = set(keywords)
        query_vector, query_backend = self.embedding_service.embed_query(query_text)
        doc_vectors, doc_backend = self.embedding_service.embed_documents(job_texts, text_type="document")
        vector_backend = doc_backend if doc_backend == query_backend else f"{query_backend}/{doc_backend}"
        if query_backend != doc_backend:
            query_vector = hash_embedding(query_text)
            doc_vectors = [hash_embedding(text) for text in job_texts]
            vector_backend = "hash_fallback"

        for index, job in enumerate(jobs):
            haystack = job_texts[index]
            keyword_score = min(0.45, 0.06 * sum(1 for k in keyword_set if k.lower() in haystack))
            doc_vector = doc_vectors[index] if index < len(doc_vectors) else hash_embedding(haystack)
            vector_score = cosine(query_vector, doc_vector)
            quality_score = min(0.18, float(job.search_quality_score or 0) / 100 * 0.18)
            score = min(0.99, 0.34 + keyword_score + vector_score * 0.35 + quality_score)
            evidence.append({
                "content": truncate(job.description or job.job_requirements or job.search_text, 1000),
                "source_type": "job_description",
                "source_id": str(job.id),
                "title": f"{job.company} - {job.title}",
                "relevance_score": round(score, 2),
                "metadata": {
                    "company": job.company,
                    "location": job.city,
                    "job_type": job.job_type,
                    "salary": job.salary_raw,
                    "skills": job.skills or [],
                    "url": job.url,
                    "freshness": self._freshness(job),
                    "retrieval": {
                        "keyword_score": round(keyword_score, 3),
                        "vector_score": round(vector_score, 3),
                        "quality_score": round(quality_score, 3),
                        "vector_backend": vector_backend,
                    },
                },
            })
        return sorted(evidence, key=lambda item: item["relevance_score"], reverse=True)[:limit]

    def retrieve_companies(self, query_text: str, limit: int = 6) -> List[Dict[str, Any]]:
        keywords = extract_keywords(query_text, limit=8) or [query_text]
        filters = []
        for keyword in keywords[:6]:
            pattern = f"%{keyword}%"
            filters.extend([
                CompanyProfile.company_name.ilike(pattern),
                CompanyProfile.company_name_en.ilike(pattern),
                CompanyProfile.description.ilike(pattern),
                CompanyProfile.category.ilike(pattern),
            ])
        rows = []
        if filters:
            rows = (
                self.db.query(CompanyProfile)
                .filter(or_(*filters))
                .order_by(desc(CompanyProfile.fetched_at), desc(CompanyProfile.updated_at))
                .limit(limit)
                .all()
            )

        items = []
        for row in rows:
            content = " ".join(part for part in [row.title, row.description] if part)
            items.append({
                "content": truncate(content, 1000),
                "source_type": "company_profile",
                "source_id": row.company_id,
                "title": row.company_name,
                "relevance_score": 0.78,
                "metadata": {
                    "company": row.company_name,
                    "category": row.category,
                    "confidence": row.confidence,
                    "review_status": row.review_status,
                    "source_url": row.source_url,
                    "source_label": row.source_label,
                    "freshness": self._datetime_freshness(row.fetched_at or row.updated_at),
                },
            })

        if len(items) < limit:
            job_filters = []
            for keyword in keywords[:6]:
                pattern = f"%{keyword}%"
                job_filters.extend([
                    Job.company.ilike(pattern),
                    Job.company_intro.ilike(pattern),
                    Job.company_industry.ilike(pattern),
                ])
            if job_filters:
                jobs = (
                    self.db.query(Job)
                    .filter(Job.is_active == True, or_(*job_filters))
                    .order_by(desc(Job.search_quality_score), desc(Job.pub_date))
                    .limit(limit * 2)
                    .all()
                )
                seen = {item["metadata"].get("company") for item in items}
                for job in jobs:
                    if job.company in seen:
                        continue
                    seen.add(job.company)
                    items.append({
                        "content": truncate(job.company_intro or job.description or job.search_text, 900),
                        "source_type": "company_job_aggregate",
                        "source_id": str(job.id),
                        "title": f"{job.company} 公司岗位画像",
                        "relevance_score": 0.7,
                        "metadata": {
                            "company": job.company,
                            "industry": job.company_industry,
                            "sample_role": job.title,
                            "skills": job.skills or [],
                            "url": job.url,
                            "freshness": self._freshness(job),
                        },
                    })
                    if len(items) >= limit:
                        break
        return items[:limit]

    def retrieve_knowledge(
        self,
        intent: str,
        knowledge_type: str = "career_knowledge",
        query_text: str = "",
    ) -> List[Dict[str, Any]]:
        canonical_type = {
            "career": "career_knowledge",
            "skill": "skill_knowledge",
        }.get(knowledge_type, knowledge_type)
        if self.db:
            try:
                rows = KnowledgeBaseService(self.db).search(
                    query_text=query_text or intent,
                    knowledge_types=[canonical_type],
                    limit=4,
                    auto_seed=True,
                )
            except Exception:
                rows = []
            if rows:
                return [
                    {
                        "content": item["content"],
                        "source_type": item.get("knowledge_type") or canonical_type,
                        "source_id": item.get("chunk_id") or item.get("id"),
                        "title": item.get("title") or "JobPal RAG 知识库",
                        "relevance_score": item.get("relevance_score") or round(float(item.get("score") or 0.7), 2),
                        "metadata": {
                            "intent": intent,
                            "knowledge_type": canonical_type,
                            "source": "knowledge_base",
                            **(item.get("metadata") or {}),
                        },
                    }
                    for item in rows
                ]

        knowledge = self._knowledge_bank().get(knowledge_type) or self._knowledge_bank().get("career_knowledge", [])
        if intent in self._intent_knowledge():
            knowledge = self._intent_knowledge()[intent] + knowledge
        keywords = set(extract_keywords(query_text, limit=8))
        scored = []
        for index, item in enumerate(knowledge, 1):
            text = item["content"]
            hits = sum(1 for keyword in keywords if keyword.lower() in text.lower())
            scored.append((0.68 + min(0.16, hits * 0.04), index, item))
        scored.sort(key=lambda entry: entry[0], reverse=True)
        return [
            {
                "content": item["content"],
                "source_type": item.get("source_type") or knowledge_type,
                "source_id": item.get("source_id") or f"{knowledge_type}_{index}",
                "title": item.get("title") or "JobPal 求职知识库",
                "relevance_score": round(score, 2),
                "metadata": {"intent": intent, "knowledge_type": knowledge_type, **(item.get("metadata") or {})},
            }
            for score, index, item in scored[:4]
        ]

    def retrieve_user_private_context(self, query_text: str, context: Dict[str, Any], limit: int = 6) -> List[Dict[str, Any]]:
        items: List[Dict[str, Any]] = []
        profile = context.get("account_profile") or (context.get("context_summary") or {}).get("profile") or {}
        if profile:
            profile_text = self._profile_text(profile)
            if profile_text:
                items.append({
                    "content": truncate(profile_text, 1000),
                    "source_type": "user_profile",
                    "source_id": "career_profile",
                    "title": "用户职业档案",
                    "relevance_score": 0.86,
                    "metadata": {"permission": "private", "owner_scope": "current_user"},
                })
        for resume in context.get("resumes") or []:
            content = resume.get("content") or resume.get("text") or resume.get("parsed_text") or ""
            if content:
                items.append({
                    "content": truncate(content, 1200),
                    "source_type": "user_resume",
                    "source_id": str(resume.get("id") or resume.get("client_id") or "default"),
                    "title": resume.get("name") or resume.get("title") or "用户简历",
                    "relevance_score": 0.84,
                    "metadata": {"permission": "private", "owner_scope": "current_user", "is_default": resume.get("is_default")},
                })
        for application in context.get("user_jobs") or []:
            content = " ".join(str(application.get(key) or "") for key in ["company_name", "position", "status", "notes", "location"])
            if content.strip():
                items.append({
                    "content": truncate(content, 700),
                    "source_type": "user_application",
                    "source_id": str(application.get("client_id") or application.get("id") or len(items)),
                    "title": f"{application.get('company_name') or '公司'} / {application.get('position') or '岗位'}",
                    "relevance_score": 0.72,
                    "metadata": {"permission": "private", "status": application.get("status")},
                })
        for interview in context.get("interviews") or []:
            content = " ".join(str(interview.get(key) or "") for key in ["company_name", "position", "interview_type", "notes", "feedback"])
            if content.strip():
                items.append({
                    "content": truncate(content, 700),
                    "source_type": "user_interview",
                    "source_id": str(interview.get("client_id") or interview.get("id") or len(items)),
                    "title": f"{interview.get('company_name') or '公司'} 面试记录",
                    "relevance_score": 0.74,
                    "metadata": {"permission": "private"},
                })
        return self._rerank_items(query_text, items)[:limit]

    def retrieve_memories(self, user: Any, query_text: str, intent: str, limit: int = 6) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        from app.services.agent.memory_service import MemoryService

        memories = MemoryService(self.db).search_memory(user, query_text, intent, limit=limit, include_candidates=False, reinforce=False)
        return [
            {
                "content": memory.get("value") or memory.get("summary") or "",
                "source_type": "jojo_memory",
                "source_id": memory.get("memory_id"),
                "title": f"Jojo 记忆：{memory.get('key') or memory.get('memory_type') or 'note'}",
                "relevance_score": 0.82,
                "metadata": {
                    "permission": "private",
                    "memory_type": memory.get("memory_type"),
                    "confidence": memory.get("confidence"),
                    "status": memory.get("status"),
                    "scope": memory.get("scope"),
                },
            }
            for memory in memories
            if memory.get("value") or memory.get("summary")
        ]

    def retrieve_task_state(self, user: Any, query_text: str, limit: int = 6) -> List[Dict[str, Any]]:
        if not self.db:
            return []
        rows = (
            self.db.query(AgentTask)
            .filter(AgentTask.user_id == getattr(user, "id", None), AgentTask.status.in_(["open", "blocked", "in_progress"]))
            .order_by(desc(AgentTask.updated_at), desc(AgentTask.created_at))
            .limit(limit)
            .all()
        )
        items = []
        for row in rows:
            items.append({
                "content": truncate(" ".join(part for part in [row.title, row.description] if part), 700),
                "source_type": "career_task_state",
                "source_id": row.task_id,
                "title": row.title,
                "relevance_score": 0.76,
                "metadata": {
                    "permission": "private",
                    "task_type": row.task_type,
                    "status": row.status,
                    "priority": row.priority,
                    "due_at": row.due_at.isoformat() if row.due_at else None,
                },
            })
        return self._rerank_items(query_text, items)[:limit]

    def _intent_knowledge(self) -> Dict[str, List[Dict[str, Any]]]:
        return {
            "resume_diagnosis": [
                {"content": "简历项目描述优先使用 动作-技术-结果 结构，避免只写负责。", "source_id": "resume_action_tech_result"},
                {"content": "JD 匹配分析要覆盖硬技能、业务领域、经验年限、学历和项目证据。", "source_id": "resume_jd_coverage"},
            ],
            "jd_matching": [
                {"content": "匹配结论必须区分已满足、部分满足、缺失三类证据。", "source_id": "jd_match_buckets"},
                {"content": "建议投递前优先补齐 JD 中反复出现且简历没有证据的关键词。", "source_id": "jd_match_keyword_gap"},
            ],
            "interview_prep": [
                {"content": "面试准备应覆盖技术高频题、项目深挖题、行为题和反问问题。", "source_id": "interview_four_buckets"},
                {"content": "STAR 答案必须基于真实项目，不虚构经历和数字。", "source_id": "star_grounded"},
            ],
            "career_planning": [
                {"content": "职业规划需要同时比较短期成功率、中期成长性和补强成本。", "source_id": "planning_tradeoff"},
                {"content": "行动计划应拆成 7 天验证、30 天补强、90 天项目沉淀。", "source_id": "planning_7_30_90"},
            ],
        }

    def _knowledge_bank(self) -> Dict[str, List[Dict[str, Any]]]:
        return {
            "career_knowledge": [
                {"content": "求职建议必须具体、可执行，并标注不确定信息。", "source_id": "grounded_advice"},
                {"content": "岗位推荐需要同时说明匹配原因、风险、下一步动作和证据来源。", "source_id": "recommendation_explainability"},
            ],
            "skill_knowledge": [
                {"content": "AI Agent 工程师常见能力包括 LLM API、RAG、工具调用、工作流编排、评测、可观测性和后端工程化。", "source_id": "ai_agent_skill_stack", "title": "AI Agent 技能画像"},
                {"content": "技能差距建议必须落到项目证据：用户不仅要学会概念，还要能在简历中展示可验证产出。", "source_id": "skill_gap_project_evidence"},
            ],
            "skill": [
                {"content": "AI Agent 工程师常见能力包括 LLM API、RAG、工具调用、工作流编排、评测、可观测性和后端工程化。", "source_id": "ai_agent_skill_stack", "title": "AI Agent 技能画像"},
            ],
            "resume_template": [
                {"content": "技术简历模板建议保留：个人摘要、核心技能、项目经历、工作经历、教育背景。项目经历按背景、动作、技术、结果组织。", "source_id": "tech_resume_template"},
                {"content": "针对岗位定制简历时，先调整摘要和项目 bullet，再补 JD 高频关键词证据。", "source_id": "targeted_resume_template"},
            ],
            "interview_experience": [
                {"content": "面经复盘要抽取：被问技术点、项目追问、卡点、面试官关注点、下一轮准备动作。", "source_id": "interview_debrief_schema"},
                {"content": "AI 应用岗位常追问 RAG 准确率、召回策略、工具调用失败处理、成本延迟和线上评测。", "source_id": "ai_app_interview_topics"},
            ],
            "industry_knowledge": [
                {"content": "AI 应用与 Agent 岗位更重视工程落地、数据闭环、评测体系和业务场景理解。", "source_id": "ai_agent_industry_signal"},
                {"content": "校招与初级岗位通常更看重基础能力、项目完整度、学习速度和表达清晰度。", "source_id": "junior_hiring_signal"},
            ],
            "recruiting_timeline": [
                {"content": "校招时间线通常分为提前批、秋招主批、秋招补录、春招。具体公司截止日期必须以岗位源页面为准。", "source_id": "campus_timeline_general"},
                {"content": "带截止日期的岗位需要优先提醒，临近 7 天内应进入投递或放弃决策。", "source_id": "deadline_priority_rule"},
            ],
        }

    def _normalize_knowledge_types(self, knowledge_types: Optional[List[str]], intent: str) -> List[str]:
        raw_types = knowledge_types or self.knowledge_types_for_intent(intent)
        if any(item == "all" for item in raw_types):
            raw_types = self.ALL_KNOWLEDGE_TYPES
        normalized = []
        for item in raw_types:
            canonical = self.KNOWLEDGE_TYPE_ALIASES.get(str(item), str(item))
            if canonical not in normalized:
                normalized.append(canonical)
        return normalized

    def _has_private_access(self, user: Any) -> bool:
        user_id = getattr(user, "id", None)
        return bool(user_id and str(user_id) != "anonymous")

    def _expanded_query(self, query_text: str, context: Dict[str, Any], include_private: bool) -> str:
        parts = [query_text or ""]
        selected_job = (context.get("context_summary") or {}).get("selected_job") or {}
        if selected_job:
            parts.append(" ".join(str(selected_job.get(key) or "") for key in ["title", "company", "position"]))
            parts.append(" ".join(str(item) for item in listify(selected_job.get("tags"))[:6]))
        if include_private:
            profile = context.get("account_profile") or (context.get("context_summary") or {}).get("profile") or {}
            if profile:
                parts.append(str(profile.get("headline") or profile.get("summary") or ""))
                parts.append(" ".join(self._profile_list_values(profile.get("target_roles"))[:6]))
                parts.append(" ".join(self._profile_list_values(profile.get("skills"))[:12]))
                projects = []
                for project in listify(profile.get("projects"))[:3]:
                    if isinstance(project, dict):
                        projects.append(" ".join(str(project.get(key) or "") for key in ["name", "description", "tech_stack"]))
                    else:
                        projects.append(str(project))
                parts.append(" ".join(projects))
        merged = " ".join(part for part in parts if part).strip()
        return truncate(merged or query_text or "", 1600)

    def _profile_list_values(self, value: Any) -> List[str]:
        values = []
        for item in listify(value):
            if isinstance(item, dict):
                values.append(str(item.get("name") or item.get("title") or item.get("label") or item.get("value") or ""))
            else:
                values.append(str(item))
        return [item for item in values if item]

    def _rerank_items(self, query_text: str, items: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        keywords = set(extract_keywords(query_text, limit=10))
        scored = []
        seen = set()
        for item in items:
            source_key = (item.get("source_type"), item.get("source_id"), item.get("title"))
            if source_key in seen:
                continue
            seen.add(source_key)
            text = f"{item.get('title') or ''} {item.get('content') or ''}".lower()
            lexical = min(0.18, 0.03 * sum(1 for keyword in keywords if keyword.lower() in text))
            base_score = float(item.get("relevance_score") or 0.5)
            source_priority = self.SOURCE_PRIORITY.get(item.get("source_type"), 0.65)
            item = {**item, "relevance_score": round(min(0.99, base_score + lexical + source_priority * 0.04), 2)}
            scored.append(item)
        return sorted(scored, key=lambda entry: entry.get("relevance_score") or 0, reverse=True)

    def _select_context_budget(
        self,
        items: List[Dict[str, Any]],
        limit: int,
        context_budget_chars: Optional[int],
    ) -> Tuple[List[Dict[str, Any]], List[str], Dict[str, Any]]:
        budget = max(1200, min(int(context_budget_chars or self.DEFAULT_CONTEXT_BUDGET_CHARS), 20000))
        selected: List[Dict[str, Any]] = []
        used_chars = 0
        for item in items:
            if len(selected) >= limit:
                break
            content = item.get("content") or ""
            item_cost = len(content) + len(str(item.get("title") or ""))
            if selected and used_chars + item_cost > budget:
                continue
            selected.append(item)
            used_chars += item_cost
        omitted_count = max(0, len(items) - len(selected))
        warnings = []
        if omitted_count:
            warnings.append(f"RAG 结果已按上下文预算裁剪，省略 {omitted_count} 条低优先级证据。")
        return selected, warnings, {
            "budget_chars": budget,
            "used_chars": used_chars,
            "selected_count": len(selected),
            "candidate_count": len(items),
            "omitted_count": omitted_count,
        }

    def _source_warnings(
        self,
        knowledge_types: List[str],
        retrieval_plan: List[Dict[str, Any]],
        items: List[Dict[str, Any]],
    ) -> List[str]:
        warnings = []
        missing_public = [
            item["knowledge_type"]
            for item in retrieval_plan
            if item.get("retrieved_count") == 0 and item.get("knowledge_type") not in self.PRIVATE_KNOWLEDGE_TYPES
        ]
        if missing_public:
            warnings.append("以下公共知识源未召回证据：" + "、".join(missing_public))
        stale_count = 0
        for item in items:
            freshness = ((item.get("metadata") or {}).get("freshness") or {})
            if freshness.get("status") == "possibly_stale":
                stale_count += 1
        if stale_count:
            warnings.append(f"有 {stale_count} 条证据可能过期，回答时需要提示以源页面为准。")
        if any(item in self.PRIVATE_KNOWLEDGE_TYPES for item in knowledge_types):
            private_hits = [item for item in items if (item.get("metadata") or {}).get("permission") == "private"]
            if not private_hits:
                warnings.append("本次没有可用的用户私有证据，个性化判断可能偏弱。")
        return warnings

    def _citations(self, items: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
        return [
            {
                "citation_id": f"[{index}]",
                "source_type": item.get("source_type"),
                "source_id": item.get("source_id"),
                "title": item.get("title"),
                "score": item.get("relevance_score"),
                "url": (item.get("metadata") or {}).get("url") or (item.get("metadata") or {}).get("source_url"),
            }
            for index, item in enumerate(items, 1)
        ]

    def _acl_summary(self, knowledge_types: List[str], has_user: bool) -> Dict[str, Any]:
        return {
            "public_types": [item for item in knowledge_types if item not in self.PRIVATE_KNOWLEDGE_TYPES],
            "private_types": [item for item in knowledge_types if item in self.PRIVATE_KNOWLEDGE_TYPES],
            "private_scope": "current_user" if has_user else "not_available",
            "llm_direct_db_access": False,
        }

    def _profile_text(self, profile: Dict[str, Any]) -> str:
        parts = [str(profile.get("headline") or profile.get("summary") or "")]
        for key in ["skills", "experiences", "projects", "educations"]:
            for item in listify(profile.get(key)):
                if isinstance(item, dict):
                    parts.append(" ".join(str(value) for value in item.values() if value))
                else:
                    parts.append(str(item))
        return " ".join(part for part in parts if part)

    def _freshness(self, job: Job) -> Dict[str, Any]:
        source_time = job.pub_date or job.updated_at or job.created_at
        return self._datetime_freshness(source_time)

    def _datetime_freshness(self, value: Any) -> Dict[str, Any]:
        if not value:
            return {"status": "unknown", "source_time": None}
        try:
            days = max(0, (datetime.utcnow() - value.replace(tzinfo=None)).days)
        except Exception:
            return {"status": "unknown", "source_time": str(value)}
        if days <= 14:
            status = "fresh"
        elif days <= 60:
            status = "recent"
        else:
            status = "possibly_stale"
        return {"status": status, "age_days": days, "source_time": value.isoformat()}

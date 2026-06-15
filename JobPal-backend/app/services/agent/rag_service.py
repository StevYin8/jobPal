"""Retrieval and rerank service for jojo agent."""
from typing import Any, Dict, List, Optional, Tuple

from sqlalchemy import desc, or_
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.job import Job
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, listify, truncate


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
    def __init__(self, db: Session, embedding_service: Optional[EmbeddingService] = None):
        self.db = db
        self.embedding_service = embedding_service or EmbeddingService()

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

        query = self.db.query(Job).filter(Job.is_active == True)
        if filters:
            query = query.filter(or_(*filters))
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
                    "retrieval": {
                        "keyword_score": round(keyword_score, 3),
                        "vector_score": round(vector_score, 3),
                        "quality_score": round(quality_score, 3),
                        "vector_backend": vector_backend,
                    },
                },
            })
        return sorted(evidence, key=lambda item: item["relevance_score"], reverse=True)[:limit]

    def retrieve_knowledge(self, intent: str) -> List[Dict[str, Any]]:
        knowledge = {
            "resume_diagnosis": [
                "简历项目描述优先使用 动作-技术-结果 结构，避免只写负责。",
                "JD 匹配分析要覆盖硬技能、业务领域、经验年限、学历和项目证据。",
            ],
            "jd_matching": [
                "匹配结论必须区分已满足、部分满足、缺失三类证据。",
                "建议投递前优先补齐 JD 中反复出现且简历没有证据的关键词。",
            ],
            "interview_prep": [
                "面试准备应覆盖技术高频题、项目深挖题、行为题和反问问题。",
                "STAR 答案必须基于真实项目，不虚构经历和数字。",
            ],
            "career_planning": [
                "职业规划需要同时比较短期成功率、中期成长性和补强成本。",
                "行动计划应拆成 7 天验证、30 天补强、90 天项目沉淀。",
            ],
        }.get(intent, ["求职建议必须具体、可执行，并标注不确定信息。"])
        return [
            {
                "content": item,
                "source_type": "career_knowledge",
                "source_id": f"{intent}_{index}",
                "title": "JobPal 求职方法论",
                "relevance_score": 0.74,
                "metadata": {"intent": intent},
            }
            for index, item in enumerate(knowledge, 1)
        ]

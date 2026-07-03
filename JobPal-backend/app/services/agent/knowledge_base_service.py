"""Curated knowledge base service for Jojo RAG."""
from __future__ import annotations

import hashlib
import re
from datetime import datetime
from typing import Any, Dict, List, Optional, Sequence

from sqlalchemy import desc, func, inspect, or_
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.models.knowledge import KnowledgeChunk, KnowledgeDocument, KnowledgeSource
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, truncate


DEFAULT_KNOWLEDGE_SEED_VERSION = "2026-07-03.v1"
DEFAULT_KNOWLEDGE_LIBRARY: List[Dict[str, Any]] = [
    {
        "source": {
            "id": "jobpal_career_methodology_v1",
            "category": "career_methodology",
            "name": "JobPal 求职方法论文档库",
            "description": "面向校招、社招和转岗用户的求职策略、投递节奏、JD 分析和 offer 决策方法论。",
        },
        "documents": [
            {
                "id": "kb_doc_job_search_os",
                "knowledge_type": "career_knowledge",
                "document_type": "methodology",
                "title": "求职操作系统：目标、漏斗、复盘",
                "summary": "把求职拆成目标定义、岗位漏斗、简历迭代、面试复盘和每周节奏管理。",
                "chunks": [
                    {
                        "title": "求职漏斗周节奏",
                        "content": "成熟求职流程需要像运营漏斗一样管理：先定义 2-3 个目标岗位族和底线约束，再建立岗位池、投递池、面试池、offer 池。每周至少复盘一次转化率：岗位浏览到收藏、收藏到投递、投递到笔试或面试、面试到下一轮。转化率低时不要只增加投递量，要定位问题是目标过散、简历证据弱、JD 关键词缺口、还是面试表达没有证明项目深度。",
                        "metadata": {"tags": ["求职方法论", "漏斗", "复盘"]},
                    },
                    {
                        "title": "7-30-90 天行动框架",
                        "content": "Jojo 给行动计划时优先使用 7-30-90 天框架：7 天内完成目标岗位校准、简历基线版和 20 个样本 JD 拆解；30 天内围绕最高频缺口补 1 个可展示项目、完成 2 轮模拟面试、形成定制简历模板；90 天内沉淀项目文章、面经复盘、作品集和持续投递节奏。每个动作都要有可验收产出，而不是泛泛地说学习或准备。",
                        "metadata": {"tags": ["行动计划", "7-30-90"]},
                    },
                ],
            },
            {
                "id": "kb_doc_jd_analysis",
                "knowledge_type": "career_knowledge",
                "document_type": "methodology",
                "title": "JD 拆解与匹配判断",
                "summary": "把岗位描述拆成硬门槛、加分项、业务场景和简历证据。",
                "chunks": [
                    {
                        "title": "JD 四象限拆解",
                        "content": "分析 JD 时先分四类：硬门槛、核心职责、加分项、噪声描述。硬门槛包括学历、年限、地点、语言、技术栈和必须经验；核心职责决定面试追问方向；加分项可用于突出差异化；噪声描述通常是团队文化或泛化能力。匹配结论要标注证据：已满足、部分满足、缺失、需要向用户确认，不能只给一个总分。",
                        "metadata": {"tags": ["JD分析", "匹配度", "证据"]},
                    },
                    {
                        "title": "投递优先级判断",
                        "content": "投递优先级不只看匹配分，还要看机会成本。高优先级岗位通常满足：硬门槛没有明显冲突、核心职责能在简历中找到项目证据、公司或团队方向符合用户目标、截止日期近或招聘热度高。低优先级岗位即使标题匹配，也可能因为地点、年限、业务方向或薪资结构不合适而需要放弃。",
                        "metadata": {"tags": ["投递策略", "机会成本"]},
                    },
                ],
            },
            {
                "id": "kb_doc_campus_timeline",
                "knowledge_type": "recruiting_timeline",
                "document_type": "timeline",
                "title": "校招时间线与截止日期管理",
                "summary": "校招提前批、秋招、补录、春招的常见节奏与提醒规则。",
                "chunks": [
                    {
                        "title": "校招阶段节奏",
                        "content": "校招通常包含提前批、秋招主批、秋招补录和春招。提前批更看重高潜项目和基础能力，秋招主批岗位量最大但竞争集中，补录更需要快速响应和岗位定位，春招适合补充投递和转向中小厂。具体开放与截止日期必须以公司招聘官网或岗位源页面为准，RAG 回答不能编造公司日期。",
                        "metadata": {"tags": ["校招", "时间线", "截止日期"]},
                    },
                    {
                        "title": "截止日期提醒规则",
                        "content": "有明确截止日期的岗位应进入提醒队列：距离截止 7 天内，需要让用户决定投递、补材料或放弃；距离截止 72 小时内，只建议做低风险修改，不建议重写全部简历；已经过期的岗位不能继续推荐为可投递机会，除非源页面显示重新开放。",
                        "metadata": {"tags": ["提醒", "投递截止"]},
                    },
                ],
            },
            {
                "id": "kb_doc_company_research",
                "knowledge_type": "company",
                "document_type": "methodology",
                "title": "公司研究与反问准备",
                "summary": "把公司画像、岗位样本、业务线和面试反问连接起来。",
                "chunks": [
                    {
                        "title": "公司研究最小闭环",
                        "content": "面试前的公司研究至少覆盖四点：主营业务和增长逻辑、目标岗位所在团队可能服务的用户或业务、最近招聘岗位暴露的技术栈和组织方向、公司对候选人的风险信号。反问问题应基于这些信息提出，例如团队当前最重要的业务指标、项目上线节奏、工程质量要求、导师机制和跨团队协作方式。",
                        "metadata": {"tags": ["公司研究", "面试反问"]},
                    },
                ],
            },
            {
                "id": "kb_doc_offer_decision",
                "knowledge_type": "career_knowledge",
                "document_type": "methodology",
                "title": "Offer 比较与谈薪决策",
                "summary": "从现金、成长、风险和个人约束评估 offer。",
                "chunks": [
                    {
                        "title": "Offer 四维比较",
                        "content": "比较 offer 时使用四维表：总现金和稳定性、岗位成长性、组织风险、个人约束。总现金要拆基本薪资、绩效、年终、期权或股票、补贴和试用期差异；成长性看导师、项目复杂度、技术栈、晋升路径；组织风险看业务波动、团队稳定、加班强度；个人约束包括城市、通勤、身份和家庭安排。结论要说明不可确定项。",
                        "metadata": {"tags": ["offer", "谈薪", "决策"]},
                    },
                ],
            },
        ],
    },
    {
        "source": {
            "id": "jobpal_resume_templates_v1",
            "category": "resume_templates",
            "name": "JobPal 简历模板库",
            "description": "技术、AI Agent、实习和项目型简历的结构模板、bullet 模板和自检清单。",
        },
        "documents": [
            {
                "id": "kb_doc_tech_resume_template",
                "knowledge_type": "resume_template",
                "document_type": "template",
                "title": "技术简历通用模板",
                "summary": "适用于后端、算法、AI 工程和数据岗位的技术简历结构。",
                "chunks": [
                    {
                        "title": "技术简历结构",
                        "content": "技术简历建议使用：个人信息、求职意向或摘要、核心技能、项目经历、实习或工作经历、教育背景、奖项证书。摘要不要堆形容词，要写目标岗位、核心技术栈和最强项目证据。核心技能按语言、框架、数据库、云原生、AI 工具链分组。项目经历优先写 2-4 个强项目，每个项目包含背景、职责、技术动作、结果指标和可验证链接。",
                        "metadata": {"tags": ["技术简历", "结构"]},
                    },
                    {
                        "title": "技术项目 bullet 公式",
                        "content": "项目 bullet 推荐公式：动词 + 技术/方法 + 解决的问题 + 量化结果。示例模板：设计并实现基于向量检索与重排的知识库问答链路，将候选召回从 X 条压缩到 Y 条，使回答命中率提升 Z%；重构异步任务队列和失败重试策略，将工具调用失败后的恢复时间从 X 分钟降至 Y 秒。没有真实数字时应写可验证结果，不要捏造指标。",
                        "metadata": {"tags": ["bullet", "项目经历", "量化"]},
                    },
                ],
            },
            {
                "id": "kb_doc_ai_agent_resume_template",
                "knowledge_type": "resume_template",
                "document_type": "template",
                "title": "AI Agent / RAG 工程简历模板",
                "summary": "突出 RAG、工具调用、评测、可观测性和后端工程化证据。",
                "chunks": [
                    {
                        "title": "AI Agent 项目结构",
                        "content": "AI Agent 项目应展示完整工程闭环：用户意图识别、检索与上下文装配、工具路由与参数校验、权限和审批、失败重试、结果合成、评测和日志观测。简历中不要只写接入大模型 API，要说明如何控制幻觉、如何做证据引用、如何处理工具失败、如何评估准确率、延迟和成本。",
                        "metadata": {"tags": ["AI Agent", "RAG", "工程化"]},
                    },
                    {
                        "title": "RAG 简历关键词",
                        "content": "RAG 方向常见关键词包括：文档解析、chunking、embedding、向量索引、混合检索、rerank、query rewrite、metadata filter、citation、grounded answer、evaluation、latency、cost control、observability。定制简历时只补用户真实做过的关键词，并在项目描述里放证据，不要把技能列表变成没有上下文的关键词堆。",
                        "metadata": {"tags": ["RAG", "关键词", "ATS"]},
                    },
                ],
            },
            {
                "id": "kb_doc_resume_tailoring",
                "knowledge_type": "resume_template",
                "document_type": "checklist",
                "title": "岗位定制简历清单",
                "summary": "针对不同 JD 快速生成定制版简历的检查步骤。",
                "chunks": [
                    {
                        "title": "定制简历五步",
                        "content": "定制简历五步：提取 JD 高频词和硬门槛；把摘要改成目标岗位语言；重排项目顺序，让最相关项目在前；改写 3-6 条 bullet 以回应核心职责；检查关键词是否有真实证据。不要为了匹配而更改事实，不要把不熟悉技能写成精通。Jojo 生成建议时应标注哪些改动需要用户确认真实性。",
                        "metadata": {"tags": ["定制简历", "JD匹配"]},
                    },
                ],
            },
            {
                "id": "kb_doc_student_resume",
                "knowledge_type": "resume_template",
                "document_type": "template",
                "title": "校招生 / 实习生简历模板",
                "summary": "当工作经历较少时，强化课程项目、竞赛、实习和自驱项目。",
                "chunks": [
                    {
                        "title": "校招简历优先级",
                        "content": "校招生简历应把最能证明岗位能力的内容放前面：强实习优先于课程项目，完整项目优先于零散课程，竞赛获奖优先于普通社团。项目描述要写清楚个人贡献，避免团队项目中只写整体成果。基础能力可以通过算法题、操作系统、数据库、网络、工程实践和代码链接证明，但不要把所有课程都堆上去。",
                        "metadata": {"tags": ["校招简历", "实习"]},
                    },
                ],
            },
            {
                "id": "kb_doc_resume_review",
                "knowledge_type": "resume_template",
                "document_type": "checklist",
                "title": "简历自检与风险清单",
                "summary": "投递前发现空泛、造假、排版、关键词和证据问题。",
                "chunks": [
                    {
                        "title": "简历风险项",
                        "content": "投递前检查：是否有空泛词如负责、参与、熟悉但没有动作和结果；是否有无法解释的技术名词；是否存在时间线冲突；是否把团队成果写成个人成果；是否缺少项目背景和业务价值；是否排版超过两页或信息密度过低；是否隐藏联系方式或链接不可访问。风险项需要先修复再投递。",
                        "metadata": {"tags": ["简历检查", "风险"]},
                    },
                ],
            },
        ],
    },
    {
        "source": {
            "id": "jobpal_interview_bank_v1",
            "category": "interview_bank",
            "name": "JobPal 面试题库 / 面经总结",
            "description": "技术题、项目深挖、行为面试、HR 沟通和面经复盘的结构化知识。",
        },
        "documents": [
            {
                "id": "kb_doc_ai_agent_interview",
                "knowledge_type": "interview_experience",
                "document_type": "question_bank",
                "title": "AI Agent / RAG 高频面试题",
                "summary": "面向 AI 应用工程岗位的 RAG、工具调用和评测问题。",
                "chunks": [
                    {
                        "title": "RAG 高频追问",
                        "content": "AI 应用岗位常问：为什么选择这种 chunk 策略；如何处理召回不准和上下文过长；embedding 与关键词检索如何组合；rerank 放在哪一层；如何做 citation 和答案 grounding；如何衡量 RAG 准确率；如何处理文档更新；如何降低延迟和成本；如何发现模型编造。回答时要结合真实项目链路和失败案例。",
                        "metadata": {"tags": ["RAG面试", "AI应用"]},
                    },
                    {
                        "title": "工具调用与 Agent 追问",
                        "content": "Agent 工具调用常见追问：如何做工具选择和参数校验；哪些工具需要用户审批；如何保证幂等；工具超时、失败、部分成功时怎么恢复；如何避免模型直接访问数据库；如何记录 trace；如何做回放评测；如何限制敏感操作。优秀回答会讲清楚权限边界、失败路径和可观测性。",
                        "metadata": {"tags": ["工具调用", "Agent", "安全"]},
                    },
                ],
            },
            {
                "id": "kb_doc_backend_interview",
                "knowledge_type": "interview_experience",
                "document_type": "question_bank",
                "title": "后端工程面试题地图",
                "summary": "后端岗位常见基础、系统设计和工程实践问题。",
                "chunks": [
                    {
                        "title": "后端基础题地图",
                        "content": "后端面试常覆盖：HTTP 与网络、数据库索引和事务、缓存一致性、消息队列、并发控制、接口幂等、限流熔断、日志监控、部署发布和数据安全。准备时不要背散点答案，应把每类题和自己的项目连接起来，例如某个接口如何做幂等、某个缓存如何失效、某个异步任务如何重试。",
                        "metadata": {"tags": ["后端面试", "系统设计"]},
                    },
                ],
            },
            {
                "id": "kb_doc_project_deep_dive",
                "knowledge_type": "interview_experience",
                "document_type": "methodology",
                "title": "项目深挖回答框架",
                "summary": "把项目讲成背景、决策、难点、结果和复盘。",
                "chunks": [
                    {
                        "title": "项目深挖五层",
                        "content": "项目深挖可以按五层准备：业务背景和用户痛点、个人职责边界、关键技术决策、最难问题和解决过程、结果与复盘。每个项目至少准备 3 个追问：为什么这么设计、如果流量扩大十倍怎么办、哪里做得不好。回答时先给结构，再展开细节，避免一上来陷入代码实现碎片。",
                        "metadata": {"tags": ["项目深挖", "面试表达"]},
                    },
                ],
            },
            {
                "id": "kb_doc_behavioral_star",
                "knowledge_type": "interview_experience",
                "document_type": "template",
                "title": "行为面试 STAR 素材库",
                "summary": "用真实经历准备冲突、协作、失败、学习和领导力问题。",
                "chunks": [
                    {
                        "title": "STAR 答案模板",
                        "content": "行为面试使用 STAR：Situation 背景要短，Task 说明目标和约束，Action 讲自己的具体动作，Result 给结果和复盘。每个候选人至少准备五类故事：解决冲突、快速学习、失败复盘、推动协作、承担责任。STAR 必须来自真实经历，数字不确定时可以说约、接近、初步观察，不能编造。",
                        "metadata": {"tags": ["行为面试", "STAR"]},
                    },
                ],
            },
            {
                "id": "kb_doc_interview_debrief",
                "knowledge_type": "interview_experience",
                "document_type": "debrief_schema",
                "title": "面经复盘结构",
                "summary": "把面试记录转成可复用的下一轮准备材料。",
                "chunks": [
                    {
                        "title": "面经复盘字段",
                        "content": "面经复盘要记录：公司、岗位、轮次、面试官角色、题目列表、项目追问、卡住的问题、回答好的证据、回答弱的原因、面试官关注点、下一轮准备动作。复盘不要只存题目，要抽象出能力缺口和岗位信号。Jojo 可把用户面试笔记转成题库、STAR 素材和下一轮计划。",
                        "metadata": {"tags": ["面经", "复盘", "下一轮"]},
                    },
                ],
            },
            {
                "id": "kb_doc_hr_interview",
                "knowledge_type": "interview_experience",
                "document_type": "question_bank",
                "title": "HR 面与薪资沟通",
                "summary": "准备动机、稳定性、期望薪资、到岗时间和反问。",
                "chunks": [
                    {
                        "title": "HR 高频问题",
                        "content": "HR 面常问：为什么换工作或选择我们、如何看待加班、期望薪资、最快到岗时间、手上 offer、职业规划、城市选择。回答要真实且职业化，避免抱怨前雇主或学校。谈薪时先确认薪资结构、绩效、试用期、年终、补贴和社保公积金，再表达期望区间和依据。",
                        "metadata": {"tags": ["HR面", "谈薪"]},
                    },
                ],
            },
        ],
    },
    {
        "source": {
            "id": "jobpal_ai_industry_knowledge_v1",
            "category": "industry_knowledge",
            "name": "JobPal 行业与技能知识库",
            "description": "AI Agent、后端工程和求职市场信号的技能画像与行业知识。",
        },
        "documents": [
            {
                "id": "kb_doc_ai_agent_skill_map",
                "knowledge_type": "skill_knowledge",
                "document_type": "skill_map",
                "title": "AI Agent 工程师技能画像",
                "summary": "AI Agent 工程岗位的核心能力树。",
                "chunks": [
                    {
                        "title": "AI Agent 技能树",
                        "content": "AI Agent 工程师常见能力包括：LLM API 接入、prompt 与结构化输出、RAG 检索链路、工具调用、工作流编排、异步任务、权限审批、评测集建设、日志 trace、成本和延迟优化、后端服务化、数据安全。初级候选人最需要证明的是能把 demo 做成可靠服务，而不是只展示一次性对话效果。",
                        "metadata": {"tags": ["AI Agent", "技能画像"]},
                    },
                ],
            },
            {
                "id": "kb_doc_ai_industry_signal",
                "knowledge_type": "industry_knowledge",
                "document_type": "industry_note",
                "title": "AI 应用岗位招聘信号",
                "summary": "AI 应用与 Agent 岗位常见招聘偏好。",
                "chunks": [
                    {
                        "title": "AI 应用招聘偏好",
                        "content": "AI 应用岗位更重视工程落地、业务闭环和评测体系。简历和面试中高价值信号包括：真实用户场景、可观测的准确率或效率指标、失败案例复盘、权限和安全边界、成本控制、与业务系统集成。仅有模型调用或 prompt 调参经验通常不足以证明工程能力。",
                        "metadata": {"tags": ["行业知识", "AI应用"]},
                    },
                ],
            },
        ],
    },
]


class KnowledgeBaseService:
    """Create, summarize, and search Jojo's curated RAG knowledge base."""

    SEARCHABLE_REVIEW_STATUSES = {"approved", "auto"}
    SEARCHABLE_VISIBILITIES = {"public", "internal"}

    def __init__(self, db: Session):
        self.db = db

    def tables_ready(self) -> bool:
        try:
            inspector = inspect(self.db.get_bind())
            return all(
                inspector.has_table(table_name)
                for table_name in ("knowledge_sources", "knowledge_documents", "knowledge_chunks")
            )
        except Exception:
            return False

    def ensure_tables(self) -> bool:
        """Create knowledge base tables when a local/dev database has not run migrations."""
        try:
            bind = self.db.get_bind()
            KnowledgeSource.__table__.create(bind=bind, checkfirst=True)
            KnowledgeDocument.__table__.create(bind=bind, checkfirst=True)
            KnowledgeChunk.__table__.create(bind=bind, checkfirst=True)
            return self.tables_ready()
        except Exception:
            self.db.rollback()
            return False

    def ensure_default_knowledge(self) -> Dict[str, Any]:
        """Seed the default library only when the chunk table is empty."""
        if not self.tables_ready() and not self.ensure_tables():
            return {"ok": False, "tables_ready": False, "message": "knowledge base tables are not ready"}
        chunk_count = self.db.query(KnowledgeChunk).count()
        if chunk_count:
            return {"ok": True, "seeded": False, "chunk_count": int(chunk_count)}
        return self.seed_default_knowledge()

    def seed_default_knowledge(self) -> Dict[str, Any]:
        """Upsert curated JobPal knowledge into persistent tables."""
        if not self.tables_ready() and not self.ensure_tables():
            return {"ok": False, "tables_ready": False, "message": "knowledge base tables are not ready"}

        now = datetime.utcnow()
        counts = {
            "sources_created": 0,
            "sources_updated": 0,
            "documents_created": 0,
            "documents_updated": 0,
            "chunks_created": 0,
            "chunks_updated": 0,
        }
        try:
            for source_block in DEFAULT_KNOWLEDGE_LIBRARY:
                source_def = source_block["source"]
                source = self.db.query(KnowledgeSource).filter(KnowledgeSource.id == source_def["id"]).first()
                if source is None:
                    source = KnowledgeSource(id=source_def["id"], created_at=now)
                    self.db.add(source)
                    counts["sources_created"] += 1
                else:
                    counts["sources_updated"] += 1
                source.source_type = source_def.get("source_type", "curated")
                source.category = source_def["category"]
                source.name = source_def["name"]
                source.description = source_def.get("description")
                source.source_uri = source_def.get("source_uri")
                source.visibility = source_def.get("visibility", "internal")
                source.status = source_def.get("status", "active")
                source.owner = source_def.get("owner", "jobpal")
                source.metadata_json = {
                    "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                    **(source_def.get("metadata") or {}),
                }
                source.updated_at = now

                for doc_def in source_block.get("documents", []):
                    document_id = doc_def.get("id") or _stable_id("kb_doc", source.id, doc_def["title"], max_len=96)
                    chunks = doc_def.get("chunks") or []
                    document_hash = _content_hash(
                        doc_def.get("summary") or "",
                        " ".join(chunk.get("content") or "" for chunk in chunks),
                    )
                    document = self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first()
                    if document is None:
                        document = KnowledgeDocument(id=document_id, source_id=source.id, created_at=now)
                        self.db.add(document)
                        counts["documents_created"] += 1
                    else:
                        counts["documents_updated"] += 1
                    document.source_id = source.id
                    document.knowledge_type = doc_def["knowledge_type"]
                    document.document_type = doc_def.get("document_type", "guide")
                    document.title = doc_def["title"]
                    document.summary = doc_def.get("summary")
                    document.language = doc_def.get("language", "zh-CN")
                    document.version = doc_def.get("version", "v1")
                    document.visibility = doc_def.get("visibility", source.visibility)
                    document.review_status = doc_def.get("review_status", "approved")
                    document.quality_score = float(doc_def.get("quality_score", 0.86))
                    document.content_hash = document_hash
                    document.metadata_json = {
                        "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                        **(doc_def.get("metadata") or {}),
                    }
                    document.updated_at = now

                    for index, chunk_def in enumerate(chunks):
                        chunk_id = chunk_def.get("id") or _stable_id("kb_chunk", document_id, index, max_len=112)
                        content = chunk_def["content"].strip()
                        search_text = f"{doc_def['title']} {chunk_def.get('title') or ''} {content}"
                        keywords = extract_keywords(search_text, limit=24)
                        chunk = self.db.query(KnowledgeChunk).filter(KnowledgeChunk.id == chunk_id).first()
                        if chunk is None:
                            chunk = KnowledgeChunk(
                                id=chunk_id,
                                document_id=document_id,
                                source_id=source.id,
                                created_at=now,
                            )
                            self.db.add(chunk)
                            counts["chunks_created"] += 1
                        else:
                            counts["chunks_updated"] += 1
                        chunk.document_id = document_id
                        chunk.source_id = source.id
                        chunk.knowledge_type = doc_def["knowledge_type"]
                        chunk.title = chunk_def.get("title") or doc_def["title"]
                        chunk.content = content
                        chunk.chunk_index = int(chunk_def.get("chunk_index", index))
                        chunk.keywords = keywords
                        chunk.embedding = hash_embedding(search_text)
                        chunk.embedding_backend = "hash_fallback"
                        chunk.visibility = chunk_def.get("visibility", document.visibility)
                        chunk.review_status = chunk_def.get("review_status", document.review_status)
                        chunk.status = chunk_def.get("status", "active")
                        chunk.quality_score = float(chunk_def.get("quality_score", document.quality_score))
                        chunk.content_hash = _content_hash(content)
                        chunk.metadata_json = {
                            "document_title": document.title,
                            "source_name": source.name,
                            "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                            **(chunk_def.get("metadata") or {}),
                        }
                        chunk.updated_at = now

            self.db.commit()
        except Exception:
            self.db.rollback()
            raise

        summary = self.summary()
        return {
            "ok": True,
            "tables_ready": True,
            "seeded": True,
            "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
            **counts,
            "summary": summary,
        }

    def summary(self) -> Dict[str, Any]:
        if not self.tables_ready():
            return {
                "ok": False,
                "tables_ready": False,
                "sources": 0,
                "documents": 0,
                "chunks": 0,
                "by_type": {},
                "by_source": [],
            }
        try:
            active_chunk_query = self.db.query(KnowledgeChunk).filter(KnowledgeChunk.status == "active")
            by_type = {
                str(knowledge_type): int(count)
                for knowledge_type, count in (
                    active_chunk_query
                    .with_entities(KnowledgeChunk.knowledge_type, func.count(KnowledgeChunk.id))
                    .group_by(KnowledgeChunk.knowledge_type)
                    .all()
                )
            }
            source_counts = {
                str(source_id): int(count)
                for source_id, count in (
                    active_chunk_query
                    .with_entities(KnowledgeChunk.source_id, func.count(KnowledgeChunk.id))
                    .group_by(KnowledgeChunk.source_id)
                    .all()
                )
            }
            sources = self.db.query(KnowledgeSource).order_by(KnowledgeSource.category, KnowledgeSource.name).all()
            by_source = [
                {
                    "id": source.id,
                    "name": source.name,
                    "category": source.category,
                    "source_type": source.source_type,
                    "visibility": source.visibility,
                    "status": source.status,
                    "chunk_count": source_counts.get(source.id, 0),
                    "description": source.description,
                }
                for source in sources
            ]
            review_statuses = {
                str(status): int(count)
                for status, count in (
                    self.db.query(KnowledgeChunk.review_status, func.count(KnowledgeChunk.id))
                    .group_by(KnowledgeChunk.review_status)
                    .all()
                )
            }
            latest_updated_at = self.db.query(func.max(KnowledgeChunk.updated_at)).scalar()
            return {
                "ok": True,
                "tables_ready": True,
                "sources": int(self.db.query(KnowledgeSource).count()),
                "documents": int(self.db.query(KnowledgeDocument).count()),
                "chunks": int(self.db.query(KnowledgeChunk).count()),
                "active_chunks": int(active_chunk_query.count()),
                "by_type": by_type,
                "by_source": by_source,
                "review_statuses": review_statuses,
                "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                "latest_updated_at": latest_updated_at.isoformat() if latest_updated_at else None,
                "generated_at": datetime.utcnow().isoformat(),
            }
        except SQLAlchemyError as exc:
            self.db.rollback()
            return {"ok": False, "tables_ready": True, "error": str(exc)}

    def list_chunks(
        self,
        knowledge_type: Optional[str] = None,
        query_text: Optional[str] = None,
        limit: int = 50,
    ) -> Dict[str, Any]:
        if not self.tables_ready():
            return {"ok": False, "tables_ready": False, "items": [], "total": 0}
        limit = max(1, min(int(limit or 50), 200))
        query = self.db.query(KnowledgeChunk).filter(KnowledgeChunk.status == "active")
        if knowledge_type:
            query = query.filter(KnowledgeChunk.knowledge_type == knowledge_type)
        filters = self._keyword_filters(query_text)
        if filters:
            query = query.filter(or_(*filters))
        total = query.count()
        rows = query.order_by(KnowledgeChunk.knowledge_type, KnowledgeChunk.document_id, KnowledgeChunk.chunk_index).limit(limit).all()
        documents = self._documents_for(rows)
        sources = self._sources_for(rows)
        return {
            "ok": True,
            "tables_ready": True,
            "total": int(total),
            "limit": limit,
            "items": [self._chunk_dict(row, documents, sources) for row in rows],
        }

    def search(
        self,
        query_text: str,
        knowledge_types: Optional[Sequence[str]] = None,
        limit: int = 8,
        visibility: Sequence[str] = ("public", "internal"),
        auto_seed: bool = False,
    ) -> List[Dict[str, Any]]:
        if not self.tables_ready():
            return []
        if auto_seed:
            self.ensure_default_knowledge()

        limit = max(1, min(int(limit or 8), 20))
        visible = [item for item in visibility if item in self.SEARCHABLE_VISIBILITIES]
        if not visible:
            visible = list(self.SEARCHABLE_VISIBILITIES)

        query = (
            self.db.query(KnowledgeChunk)
            .filter(
                KnowledgeChunk.status == "active",
                KnowledgeChunk.review_status.in_(sorted(self.SEARCHABLE_REVIEW_STATUSES)),
                KnowledgeChunk.visibility.in_(visible),
            )
        )
        if knowledge_types:
            query = query.filter(KnowledgeChunk.knowledge_type.in_([str(item) for item in knowledge_types]))

        filters = self._keyword_filters(query_text)
        filtered_query = query.filter(or_(*filters)) if filters else query
        try:
            rows = filtered_query.order_by(desc(KnowledgeChunk.quality_score), desc(KnowledgeChunk.updated_at)).limit(max(limit * 8, 40)).all()
            if not rows and filters:
                rows = query.order_by(desc(KnowledgeChunk.quality_score), desc(KnowledgeChunk.updated_at)).limit(max(limit * 8, 40)).all()
        except SQLAlchemyError:
            self.db.rollback()
            return []

        documents = self._documents_for(rows)
        sources = self._sources_for(rows)
        query_vector = hash_embedding(query_text or " ".join(knowledge_types or []))
        keywords = set(extract_keywords(query_text, limit=16))
        scored: List[Dict[str, Any]] = []
        for row in rows:
            title = row.title or (documents.get(row.document_id).title if documents.get(row.document_id) else "")
            text = f"{title} {row.content or ''}".lower()
            lexical = min(0.34, 0.055 * sum(1 for keyword in keywords if keyword.lower() in text))
            row_vector = row.embedding if isinstance(row.embedding, list) else hash_embedding(text)
            vector_score = max(0.0, cosine(query_vector, row_vector))
            quality = min(0.18, float(row.quality_score or 0.0) * 0.18)
            score = min(0.99, 0.38 + lexical + vector_score * 0.28 + quality)
            item = self._chunk_dict(row, documents, sources)
            item["score"] = round(score, 3)
            item["relevance_score"] = round(score, 2)
            item["metadata"]["retrieval"] = {
                "keyword_hits": int(sum(1 for keyword in keywords if keyword.lower() in text)),
                "vector_score": round(vector_score, 3),
                "quality_score": round(float(row.quality_score or 0.0), 3),
                "embedding_backend": row.embedding_backend,
            }
            scored.append(item)
        scored.sort(key=lambda item: item.get("score") or 0.0, reverse=True)
        return scored[:limit]

    def _keyword_filters(self, query_text: Optional[str]) -> List[Any]:
        keywords = extract_keywords(query_text or "", limit=8)
        filters = []
        for keyword in keywords:
            pattern = f"%{keyword}%"
            filters.extend([
                KnowledgeChunk.title.ilike(pattern),
                KnowledgeChunk.content.ilike(pattern),
            ])
        return filters

    def _documents_for(self, rows: Sequence[KnowledgeChunk]) -> Dict[str, KnowledgeDocument]:
        document_ids = sorted({row.document_id for row in rows if row.document_id})
        if not document_ids:
            return {}
        return {
            row.id: row
            for row in self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id.in_(document_ids)).all()
        }

    def _sources_for(self, rows: Sequence[KnowledgeChunk]) -> Dict[str, KnowledgeSource]:
        source_ids = sorted({row.source_id for row in rows if row.source_id})
        if not source_ids:
            return {}
        return {
            row.id: row
            for row in self.db.query(KnowledgeSource).filter(KnowledgeSource.id.in_(source_ids)).all()
        }

    def _chunk_dict(
        self,
        row: KnowledgeChunk,
        documents: Dict[str, KnowledgeDocument],
        sources: Dict[str, KnowledgeSource],
    ) -> Dict[str, Any]:
        document = documents.get(row.document_id)
        source = sources.get(row.source_id)
        metadata = dict(row.metadata_json or {})
        metadata.update({
            "document_id": row.document_id,
            "document_title": document.title if document else metadata.get("document_title"),
            "source_id": row.source_id,
            "source_name": source.name if source else metadata.get("source_name"),
            "knowledge_type": row.knowledge_type,
            "visibility": row.visibility,
            "review_status": row.review_status,
            "quality_score": row.quality_score,
            "keywords": row.keywords or [],
        })
        return {
            "id": row.id,
            "chunk_id": row.id,
            "document_id": row.document_id,
            "source_id": row.source_id,
            "knowledge_type": row.knowledge_type,
            "title": row.title,
            "content": truncate(row.content, 1400),
            "chunk_index": row.chunk_index,
            "visibility": row.visibility,
            "review_status": row.review_status,
            "quality_score": row.quality_score,
            "keywords": row.keywords or [],
            "metadata": metadata,
            "updated_at": row.updated_at.isoformat() if row.updated_at else None,
        }


def _stable_id(prefix: str, *parts: Any, max_len: int = 80) -> str:
    raw = "|".join(str(part) for part in parts if part is not None)
    digest = hashlib.sha1(raw.encode("utf-8")).hexdigest()[:12]
    slug = re.sub(r"[^a-z0-9]+", "_", raw.lower()).strip("_") or "item"
    available = max(8, max_len - len(prefix) - len(digest) - 2)
    slug = slug[:available].strip("_") or "item"
    return f"{prefix}_{slug}_{digest}"[:max_len]


def _content_hash(*parts: Any) -> str:
    raw = "\n".join(str(part) for part in parts if part is not None)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()

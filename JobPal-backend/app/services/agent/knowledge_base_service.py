"""Curated knowledge base service for Jojo RAG."""
from __future__ import annotations

import hashlib
import io
import re
import zipfile
from datetime import datetime
from typing import Any, Dict, List, Optional, Sequence
from xml.etree import ElementTree

from sqlalchemy import desc, func, inspect, or_
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.models.knowledge import KnowledgeChunk, KnowledgeDocument, KnowledgeSource
from app.services.agent.utils import cosine, extract_keywords, hash_embedding, truncate


DEFAULT_KNOWLEDGE_SEED_VERSION = "2026-07-06.v2"
DEFAULT_INTERNAL_CURATED_QUALITY = 0.82
DEFAULT_RESEARCHED_QUALITY = 0.9
DEFAULT_UPLOADED_QUALITY = 0.72
DEFAULT_EDITED_QUALITY = 0.76
DEFAULT_MANUAL_SOURCE_ID = "jobpal_manual_uploads"
QUALITY_SCORE_RUBRIC = {
    "0.90": "公开可信来源整理，metadata 中保留 source_url/source_label，适合直接作为 Jojo 默认证据。",
    "0.82": "JobPal 内部方法论种子，结构化程度高，但还没有外部来源或人工评审记录。",
    "0.76": "人工编辑后的文档，内容可用但需要后续审核或效果反馈校准。",
    "0.72": "用户上传文档的初始分，先让 RAG 可读，后续可通过审核、点击反馈和回答命中率提升。",
}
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

DEFAULT_KNOWLEDGE_LIBRARY.extend([
    {
        "source": {
            "id": "jobpal_public_resume_interview_research_v1",
            "source_type": "curated_research",
            "category": "public_career_guides",
            "name": "公开求职指南整理库",
            "description": "基于高校职业中心和公共就业指导材料整理的简历、面试、投递与求职安全方法。",
            "source_uri": "https://capd.mit.edu/resources/resumes/",
            "metadata": {
                "source_accessed_at": "2026-07-06",
                "source_policy": "public sources paraphrased into JobPal guidance",
            },
        },
        "documents": [
            {
                "id": "kb_doc_mit_targeted_resume",
                "knowledge_type": "resume_template",
                "document_type": "research_summary",
                "title": "MIT 简历五步法：用 JD 选择内容",
                "summary": "把 master resume 改成针对岗位的证据页，而不是经历流水账。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://capd.mit.edu/resources/resumes/",
                    "source_label": "MIT CAPD Resumes",
                },
                "chunks": [
                    {
                        "title": "岗位描述决定简历取舍",
                        "content": "MIT CAPD 的简历指导强调，求职者可以保留一份完整 master resume，但正式投递应根据目标岗位或雇主重组内容。Jojo 做简历优化时应先抽取 JD 中的技能、职责和场景，再选择能证明这些要求的项目、实习、课程项目、竞赛或个人项目。对经验少的学生，不要只看正式工作经历，能证明能力的项目同样可以进入核心经历区。",
                        "metadata": {"tags": ["MIT", "定制简历", "JD匹配"]},
                    },
                    {
                        "title": "简历格式服务于快速扫描",
                        "content": "MIT CAPD 提醒招聘者通常只会快速扫简历，因此格式要标准、一致、易读。JobPal 模板应默认避免复杂表格和难编辑模板，保持清晰栏目、足够边距、保守字体和一页优先。Jojo 评审简历时，需要优先检查信息是否能在 10-20 秒内被定位：目标岗位、核心技能、最强项目、教育或工作背景、联系方式。",
                        "metadata": {"tags": ["MIT", "排版", "可读性"]},
                    },
                    {
                        "title": "职责不如成果",
                        "content": "MIT CAPD 区分 responsibilities 和 accomplishments。Jojo 改写 bullet 时，应把“负责某模块”转成“用什么方法解决什么问题，带来什么结果”。如果能量化，就写影响范围、人数、性能、成本、准确率、交付周期；如果不能量化，就写可验证产出，例如上线、开源、被采用、通过评审、支持某业务流程。",
                        "metadata": {"tags": ["MIT", "bullet", "成果"]},
                    },
                ],
            },
            {
                "id": "kb_doc_berkeley_resume_targeting",
                "knowledge_type": "resume_template",
                "document_type": "research_summary",
                "title": "Berkeley 简历原则：动词、简洁、回应雇主需求",
                "summary": "用强动作动词和简洁短语描述与岗位相关的能力证据。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://career.berkeley.edu/prepare-for-success/resumes/",
                    "source_label": "Berkeley Career Engagement Resumes",
                },
                "chunks": [
                    {
                        "title": "每条经历都要回应雇主需求",
                        "content": "Berkeley Career Engagement 的简历建议强调，用强动作动词和简洁短语呈现能证明相关技能的经历，并让成果面向雇主需求。Jojo 评审简历时，不能只看 bullet 写得漂亮，还要问这条经历回应了 JD 的哪个需求：技术栈、业务理解、协作、学习速度、交付质量、数据分析还是用户影响。",
                        "metadata": {"tags": ["Berkeley", "简历", "雇主需求"]},
                    },
                    {
                        "title": "弱 bullet 重写规则",
                        "content": "弱 bullet 常见问题是主语模糊、动词软、结果空、技术无上下文。Jojo 应按“动作动词 + 对象 + 方法/工具 + 结果/影响”重写，并保留事实边界。示例规则：把“参与后台开发”改成“实现订单状态同步接口，使用 Redis 缓存和异步重试降低失败重试的人工作业”。没有数据时不要虚构，用可验证事实替代。",
                        "metadata": {"tags": ["Berkeley", "bullet重写", "事实边界"]},
                    },
                ],
            },
            {
                "id": "kb_doc_yale_behavioral_interview",
                "knowledge_type": "interview_experience",
                "document_type": "research_summary",
                "title": "Yale 行为面试准备：STAR、兴趣表达与反问",
                "summary": "行为面试不仅回答经历，也展示动机、薪资沟通和提问质量。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://ocs.yale.edu/channels/the-behavioral-interview/",
                    "source_label": "Yale Office of Career Strategy Behavioral Interview",
                },
                "chunks": [
                    {
                        "title": "STAR 是结构，不是背稿",
                        "content": "Yale OCS 把 STAR 作为组织行为面试答案的清晰框架。Jojo 给面试准备时，应让用户为每个故事写出 Situation、Task、Action、Result，但回答时保持自然表达。重点是个人动作和选择依据，不是团队整体光环。每个 STAR 故事还要准备一个复盘版本：如果重来会如何优化。",
                        "metadata": {"tags": ["Yale", "STAR", "行为面试"]},
                    },
                    {
                        "title": "行为面试五件套",
                        "content": "Yale OCS 的行为面试主题覆盖 STAR、优缺点、岗位兴趣、反问和薪资预期。Jojo 为用户生成面试计划时，应准备五个素材包：3 个 STAR 故事、1 段为什么该岗位/公司、2 个真实弱点及补救、5 个反问、薪资或 offer 沟通边界。这样比只刷技术题更接近完整面试。",
                        "metadata": {"tags": ["Yale", "反问", "薪资预期"]},
                    },
                ],
            },
            {
                "id": "kb_doc_mit_star_questions",
                "knowledge_type": "interview_experience",
                "document_type": "research_summary",
                "title": "MIT STAR 题库：团队、复杂问题、失败、最骄傲项目",
                "summary": "把常见行为题映射到可复用故事资产。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://capd.mit.edu/resources/the-star-method-for-behavioral-interviews/",
                    "source_label": "MIT CAPD STAR Method for Behavioral Interviews",
                },
                "chunks": [
                    {
                        "title": "四类高频行为题",
                        "content": "MIT CAPD 的 STAR 资源列出团队合作、复杂问题、最骄傲项目、失败经历等常见题型。Jojo 可以把用户经历拆成四个故事槽：协作型、问题解决型、成就型、失败复盘型。每个故事都要能回答“你具体做了什么”“为什么这样做”“结果是什么”“学到了什么”。",
                        "metadata": {"tags": ["MIT", "行为题", "故事库"]},
                    },
                    {
                        "title": "失败题不要只讲反省",
                        "content": "失败题的强答案不是自我批评，而是暴露真实约束、承认判断偏差、说明补救动作和后续机制。Jojo 生成失败复盘时，应避免“我太追求完美”这类假弱点，优先选择真实但可控的项目问题，例如排期误判、沟通不及时、测试覆盖不足，并落到后来如何改流程。",
                        "metadata": {"tags": ["MIT", "失败复盘", "行为面试"]},
                    },
                ],
            },
            {
                "id": "kb_doc_bsu_graduate_job_search",
                "knowledge_type": "career_knowledge",
                "document_type": "research_summary",
                "title": "应届生求职基础清单：目标、渠道、人脉、面试与签约",
                "summary": "中文高校就业指导中对应届生求职全流程的通用提醒。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://jy.bsu.edu.cn/front/showContent.jspa?channelId=701&contentId=104504",
                    "source_label": "北京体育大学就业创业指导中心：应届生求职技巧及注意事项",
                },
                "chunks": [
                    {
                        "title": "应届生求职七步",
                        "content": "公开高校就业指导材料强调，应届生需要同时做好简历、目标定位、渠道拓展、人脉利用、面试准备、态度展示和优势表达。Jojo 做校招规划时，不应只推荐投递更多岗位，而要把任务拆成：明确岗位族、准备一页简历、建立企业官网/校园招聘/招聘网站/社交媒体/人才市场渠道表、请老师同学内推、做模拟面试、准备优势案例。",
                        "metadata": {"tags": ["应届生", "求职流程", "校招"]},
                    },
                    {
                        "title": "求职风险与签约检查",
                        "content": "中文就业指导材料提醒，简历和面试必须诚信，面试前要了解企业，签约前仔细阅读协议或劳动合同。Jojo 在 offer 或签约建议里需要提醒用户确认岗位名称、工作地点、试用期、薪资结构、违约条款、三方协议或劳动合同差异、社保公积金、保密和竞业条款。对不确定条款，应建议用户咨询学校就业老师或专业人士。",
                        "metadata": {"tags": ["签约", "求职风险", "诚信"]},
                    },
                ],
            },
        ],
    },
    {
        "source": {
            "id": "jobpal_public_labor_market_data_v1",
            "source_type": "curated_research",
            "category": "labor_market_data",
            "name": "公开职业数据整理库",
            "description": "基于 BLS、O*NET、NACE 等公开职业数据整理的岗位趋势、能力画像和简历证据框架。",
            "source_uri": "https://www.bls.gov/ooh/",
            "metadata": {
                "source_accessed_at": "2026-07-06",
                "source_policy": "public labor data paraphrased with source URLs",
            },
        },
        "documents": [
            {
                "id": "kb_doc_bls_software_developer_market",
                "knowledge_type": "industry_knowledge",
                "document_type": "labor_market_note",
                "title": "软件开发岗位公开市场信号：增长、薪资与能力证据",
                "summary": "BLS 2024-2034 对软件开发、QA 与测试岗位的公开就业预测。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://www.bls.gov/ooh/computer-and-information-technology/software-developers.htm",
                    "source_label": "BLS OOH Software Developers, QA Analysts, and Testers",
                    "data_period": "2024-2034 projection",
                },
                "chunks": [
                    {
                        "title": "软件开发岗位趋势信号",
                        "content": "BLS OOH 预测 2024-2034 年软件开发、QA 分析师和测试岗位整体就业增长约 15%，年均约 129,200 个 openings；软件开发者 2024 年美国中位年薪为 133,080 美元。Jojo 使用这些数据时要提醒地区和国家差异，但可以把趋势转成求职策略：软件岗位仍重视用户需求分析、系统设计、协作开发、测试质量、安全和持续维护，不只是写代码速度。",
                        "metadata": {"tags": ["BLS", "软件开发", "职业数据"]},
                    },
                    {
                        "title": "软件岗位简历证据",
                        "content": "BLS 对软件开发岗位的职责描述强调分析用户需求、设计应用或系统、规划模块协作、测试和维护。Jojo 优化技术简历时，应让项目 bullet 覆盖这些证据：需求来源、架构拆分、核心模块、测试和缺陷处理、上线后的维护或指标。只写“使用 Java/Python 开发系统”不足以回应真实岗位画像。",
                        "metadata": {"tags": ["BLS", "简历证据", "软件工程"]},
                    },
                ],
            },
            {
                "id": "kb_doc_onet_software_developer_tasks",
                "knowledge_type": "skill_knowledge",
                "document_type": "labor_market_note",
                "title": "O*NET 软件开发工作活动：把岗位能力翻译成项目证据",
                "summary": "用 O*NET 任务活动校准软件开发岗位的能力表达。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://www.onetonline.org/link/summary/15-1252.00",
                    "source_label": "O*NET Software Developers 15-1252.00",
                },
                "chunks": [
                    {
                        "title": "O*NET 任务到简历映射",
                        "content": "O*NET 对软件开发者列出的工作活动包含系统性能监控、项目数据分析、测试流程开发、IT 项目管理、性能优化等。Jojo 可以把这些活动映射成简历检查项：是否有监控和告警证据，是否分析过需求或项目数据，是否写过测试或验证流程，是否推动过项目排期和协作，是否做过性能或稳定性优化。",
                        "metadata": {"tags": ["O*NET", "软件开发", "能力映射"]},
                    },
                ],
            },
            {
                "id": "kb_doc_bls_data_scientist_market",
                "knowledge_type": "industry_knowledge",
                "document_type": "labor_market_note",
                "title": "数据科学岗位公开市场信号：高增长但需要业务落地",
                "summary": "BLS 2024-2034 对数据科学岗位的公开就业预测。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://www.bls.gov/ooh/math/data-scientists.htm",
                    "source_label": "BLS OOH Data Scientists",
                    "data_period": "2024-2034 projection",
                },
                "chunks": [
                    {
                        "title": "数据科学增长信号",
                        "content": "BLS OOH 预测 2024-2034 年数据科学家就业增长约 34%，年均约 23,400 个 openings。Jojo 引用这类数据时要说明它是美国公开劳动力预测，不等同于中国或某城市岗位数；但它能说明数据分析、机器学习、实验和业务解释能力仍是强信号。简历中要把模型、数据处理和业务决策连接起来。",
                        "metadata": {"tags": ["BLS", "数据科学", "职业趋势"]},
                    },
                ],
            },
            {
                "id": "kb_doc_bls_ai_research_market",
                "knowledge_type": "industry_knowledge",
                "document_type": "labor_market_note",
                "title": "AI/计算机研究岗位信号：研究能力、实验设计与跨团队表达",
                "summary": "BLS 对计算机与信息研究科学家的职责和增长预测。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://www.bls.gov/ooh/computer-and-information-technology/computer-and-information-research-scientists.htm",
                    "source_label": "BLS OOH Computer and Information Research Scientists",
                    "data_period": "2024-2034 projection",
                },
                "chunks": [
                    {
                        "title": "AI 研究型岗位证据",
                        "content": "BLS 对计算机与信息研究科学家的描述强调探索计算问题、建立理论或模型、与科学家和工程师协作、确定系统需求、设计实验并使用数据科学和机器学习技术测试系统。Jojo 评估 AI/算法/研究型岗位简历时，应寻找论文或实验、模型设计、指标对比、消融实验、跨团队协作和非技术表达证据。",
                        "metadata": {"tags": ["BLS", "AI岗位", "研究能力"]},
                    },
                ],
            },
            {
                "id": "kb_doc_nace_career_readiness",
                "knowledge_type": "skill_knowledge",
                "document_type": "competency_framework",
                "title": "NACE 八项职业胜任力：把软技能变成可验证证据",
                "summary": "用 NACE Career Readiness 作为校招/实习能力证据框架。",
                "quality_score": DEFAULT_RESEARCHED_QUALITY,
                "metadata": {
                    "source_url": "https://www.naceweb.org/career-readiness/competencies/career-readiness-defined/",
                    "source_label": "NACE Career Readiness Competencies",
                },
                "chunks": [
                    {
                        "title": "NACE 八项能力到求职材料",
                        "content": "NACE Career Readiness 框架包含 Career + Self-Development、Communication、Critical Thinking、Equity + Inclusion、Leadership、Professionalism、Teamwork、Technology 八项能力。Jojo 做校招生简历或面试准备时，可以把“软技能”变成证据问题：你如何学习新技术、如何清晰沟通、如何分析问题、如何领导项目、如何体现职业化、如何协作、如何使用技术提升效率。",
                        "metadata": {"tags": ["NACE", "职业胜任力", "校招"]},
                    },
                    {
                        "title": "软技能不要写成形容词",
                        "content": "NACE 框架适合把沟通、团队、领导力和职业化转成项目证据。Jojo 不应建议用户在简历中堆“沟通能力强、学习能力强”，而要写场景：跨团队同步需求、组织评审、处理冲突、按时交付、使用工具提升效率、主动寻求反馈。面试中也应准备对应 STAR 故事。",
                        "metadata": {"tags": ["NACE", "软技能", "STAR"]},
                    },
                ],
            },
        ],
    },
])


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
                self.db.flush()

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
                    document.quality_score = float(
                        doc_def.get("quality_score", _default_seed_quality(source_def, doc_def))
                    )
                    document.content_hash = document_hash
                    document.metadata_json = {
                        "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                        "quality_score_basis": _quality_score_basis(document.quality_score),
                        **(doc_def.get("metadata") or {}),
                    }
                    document.updated_at = now
                    self.db.flush()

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
                            "source_url": (doc_def.get("metadata") or {}).get("source_url") or source.source_uri,
                            "source_label": (doc_def.get("metadata") or {}).get("source_label") or source.name,
                            "seed_version": DEFAULT_KNOWLEDGE_SEED_VERSION,
                            "quality_score_basis": _quality_score_basis(chunk.quality_score),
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
                "quality_score_rubric": QUALITY_SCORE_RUBRIC,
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

    def quality_rubric(self) -> Dict[str, Any]:
        return {
            "ok": True,
            "quality_score_rubric": QUALITY_SCORE_RUBRIC,
            "recommended_defaults": {
                "curated_research": DEFAULT_RESEARCHED_QUALITY,
                "internal_curated": DEFAULT_INTERNAL_CURATED_QUALITY,
                "edited": DEFAULT_EDITED_QUALITY,
                "uploaded": DEFAULT_UPLOADED_QUALITY,
            },
        }

    def list_documents(
        self,
        knowledge_type: Optional[str] = None,
        query_text: Optional[str] = None,
        source_id: Optional[str] = None,
        limit: int = 80,
    ) -> Dict[str, Any]:
        if not self.tables_ready():
            return {"ok": False, "tables_ready": False, "items": [], "total": 0}
        limit = max(1, min(int(limit or 80), 300))
        query = self.db.query(KnowledgeDocument)
        if knowledge_type:
            query = query.filter(KnowledgeDocument.knowledge_type == knowledge_type)
        if source_id:
            query = query.filter(KnowledgeDocument.source_id == source_id)
        if query_text:
            pattern = f"%{query_text.strip()}%"
            query = query.filter(
                or_(
                    KnowledgeDocument.title.ilike(pattern),
                    KnowledgeDocument.summary.ilike(pattern),
                    KnowledgeDocument.id.ilike(pattern),
                )
            )

        total = query.count()
        rows = query.order_by(KnowledgeDocument.knowledge_type, KnowledgeDocument.title).limit(limit).all()
        document_ids = [row.id for row in rows]
        chunk_counts = {
            str(document_id): int(count)
            for document_id, count in (
                self.db.query(KnowledgeChunk.document_id, func.count(KnowledgeChunk.id))
                .filter(KnowledgeChunk.document_id.in_(document_ids))
                .group_by(KnowledgeChunk.document_id)
                .all()
            )
        } if document_ids else {}
        source_ids = sorted({row.source_id for row in rows if row.source_id})
        sources = {
            row.id: row
            for row in self.db.query(KnowledgeSource).filter(KnowledgeSource.id.in_(source_ids)).all()
        } if source_ids else {}
        return {
            "ok": True,
            "tables_ready": True,
            "total": int(total),
            "limit": limit,
            "items": [
                self._document_dict(row, sources.get(row.source_id), chunk_count=chunk_counts.get(row.id, 0))
                for row in rows
            ],
        }

    def get_document(self, document_id: str) -> Dict[str, Any]:
        if not self.tables_ready():
            return {"ok": False, "tables_ready": False, "error": "knowledge base tables are not ready"}
        document = self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first()
        if document is None:
            return {"ok": False, "tables_ready": True, "error": "document_not_found", "document_id": document_id}
        source = self.db.query(KnowledgeSource).filter(KnowledgeSource.id == document.source_id).first()
        chunks = (
            self.db.query(KnowledgeChunk)
            .filter(KnowledgeChunk.document_id == document.id)
            .order_by(KnowledgeChunk.chunk_index)
            .all()
        )
        content = "\n\n".join(chunk.content.strip() for chunk in chunks if chunk.content)
        documents = {document.id: document}
        sources = {source.id: source} if source else {}
        return {
            "ok": True,
            "tables_ready": True,
            "document": self._document_dict(document, source, chunk_count=len(chunks), content=content),
            "chunks": [self._chunk_dict(chunk, documents, sources) for chunk in chunks],
        }

    def upsert_document(self, payload: Dict[str, Any], document_id: Optional[str] = None) -> Dict[str, Any]:
        if not self.tables_ready() and not self.ensure_tables():
            return {"ok": False, "tables_ready": False, "error": "knowledge base tables are not ready"}

        payload = dict(payload or {})
        title = str(payload.get("title") or "").strip()
        if not title:
            return {"ok": False, "error": "title_required"}

        content_supplied = "content" in payload
        content = str(payload.get("content") or "").strip()
        if (not document_id or content_supplied) and not content:
            return {"ok": False, "error": "content_required"}

        now = datetime.utcnow()
        created = False
        try:
            document = None
            if document_id:
                document = self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first()
                if document is None:
                    return {"ok": False, "error": "document_not_found", "document_id": document_id}
            source = self._ensure_document_source(
                payload,
                now,
                fallback_source_id=document.source_id if document is not None else None,
            )
            version = str(payload.get("version") or (document.version if document is not None else "v1")).strip() or "v1"

            if document is None:
                document_id = str(payload.get("id") or "").strip() or _stable_id(
                    "kb_doc",
                    source.id,
                    title,
                    version,
                    max_len=96,
                )
                document = self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first()
                if document is None:
                    document = (
                        self.db.query(KnowledgeDocument)
                        .filter(
                            KnowledgeDocument.source_id == source.id,
                            KnowledgeDocument.title == title,
                            KnowledgeDocument.version == version,
                        )
                        .first()
                    )
                if document is None:
                    document = KnowledgeDocument(id=document_id, source_id=source.id, created_at=now)
                    self.db.add(document)
                    created = True

            candidate_summary = (
                str(payload.get("summary") if payload.get("summary") is not None else document.summary or "").strip()
                or None
            )
            next_content_hash = _content_hash(candidate_summary or "", content) if content_supplied else document.content_hash
            content_changed = bool(content_supplied and next_content_hash != document.content_hash)
            default_quality = (
                DEFAULT_UPLOADED_QUALITY
                if created
                else (DEFAULT_EDITED_QUALITY if content_changed else float(document.quality_score or DEFAULT_EDITED_QUALITY))
            )
            quality_score = _coerce_quality_score(payload.get("quality_score"), default_quality)
            metadata = dict(document.metadata_json or {})
            metadata.update(payload.get("metadata") or {})
            if payload.get("source_url"):
                metadata["source_url"] = str(payload["source_url"]).strip()
            if payload.get("source_label"):
                metadata["source_label"] = str(payload["source_label"]).strip()
            metadata.setdefault("managed_by", "scraper_dashboard")
            metadata["quality_score_basis"] = _quality_score_basis(quality_score)
            if content_changed:
                metadata["last_content_edit_at"] = now.isoformat()

            document.source_id = source.id
            document.knowledge_type = str(payload.get("knowledge_type") or document.knowledge_type or "career_knowledge").strip()
            document.document_type = str(payload.get("document_type") or document.document_type or "uploaded").strip()
            document.title = title
            document.summary = candidate_summary
            document.language = str(payload.get("language") or document.language or "zh-CN").strip()
            document.version = version
            document.visibility = str(payload.get("visibility") or document.visibility or source.visibility or "internal").strip()
            document.review_status = str(payload.get("review_status") or document.review_status or "approved").strip()
            document.quality_score = quality_score
            if content_supplied:
                document.content_hash = next_content_hash
            elif not document.content_hash:
                document.content_hash = _content_hash(document.summary or "", document.title)
            document.metadata_json = metadata
            document.updated_at = now
            self.db.flush()

            chunk_count = None
            if content_supplied:
                chunk_count = self._replace_document_chunks(document, source, content, now)

            self.db.commit()
            result = self.get_document(document.id)
            result.update({"created": created, "chunks_rebuilt": chunk_count})
            return result
        except Exception as exc:
            self.db.rollback()
            return {"ok": False, "error": str(exc)}

    def delete_document(self, document_id: str) -> Dict[str, Any]:
        if not self.tables_ready():
            return {"ok": False, "tables_ready": False, "error": "knowledge base tables are not ready"}
        document = self.db.query(KnowledgeDocument).filter(KnowledgeDocument.id == document_id).first()
        if document is None:
            return {"ok": False, "tables_ready": True, "error": "document_not_found", "document_id": document_id}
        try:
            deleted_chunks = (
                self.db.query(KnowledgeChunk)
                .filter(KnowledgeChunk.document_id == document.id)
                .delete(synchronize_session=False)
            )
            self.db.delete(document)
            self.db.commit()
            return {
                "ok": True,
                "deleted": True,
                "document_id": document_id,
                "chunks_deleted": int(deleted_chunks or 0),
            }
        except Exception as exc:
            self.db.rollback()
            return {"ok": False, "error": str(exc), "document_id": document_id}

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

    def _ensure_document_source(
        self,
        payload: Dict[str, Any],
        now: datetime,
        fallback_source_id: Optional[str] = None,
    ) -> KnowledgeSource:
        source_id = str(payload.get("source_id") or fallback_source_id or DEFAULT_MANUAL_SOURCE_ID).strip()
        source = self.db.query(KnowledgeSource).filter(KnowledgeSource.id == source_id).first()
        if source is None:
            source = KnowledgeSource(id=source_id, created_at=now)
            self.db.add(source)
        source.source_type = str(payload.get("source_type") or source.source_type or "uploaded").strip()
        source.category = str(payload.get("source_category") or source.category or "manual_uploads").strip()
        source.name = str(payload.get("source_name") or source.name or "JobPal 用户上传知识库").strip()
        source.description = str(
            payload.get("source_description") or source.description or "用户上传或在看板中手动维护的 RAG 文档。"
        ).strip()
        source.source_uri = str(payload.get("source_url") or source.source_uri or "").strip() or None
        source.visibility = str(payload.get("visibility") or source.visibility or "internal").strip()
        source.status = str(payload.get("source_status") or source.status or "active").strip()
        source.owner = str(payload.get("owner") or source.owner or "jobpal").strip()
        metadata = dict(source.metadata_json or {})
        if payload.get("source_url"):
            metadata["source_url"] = str(payload["source_url"]).strip()
        if payload.get("source_label"):
            metadata["source_label"] = str(payload["source_label"]).strip()
        metadata.setdefault("managed_by", "scraper_dashboard")
        source.metadata_json = metadata
        source.updated_at = now
        self.db.flush()
        return source

    def _replace_document_chunks(
        self,
        document: KnowledgeDocument,
        source: KnowledgeSource,
        content: str,
        now: datetime,
    ) -> int:
        self.db.query(KnowledgeChunk).filter(KnowledgeChunk.document_id == document.id).delete(synchronize_session=False)
        chunks = _split_document_content(content)
        source_metadata = dict(source.metadata_json or {})
        document_metadata = dict(document.metadata_json or {})
        source_url = document_metadata.get("source_url") or source_metadata.get("source_url") or source.source_uri
        source_label = document_metadata.get("source_label") or source_metadata.get("source_label") or source.name
        for index, chunk_content in enumerate(chunks):
            chunk_title = _infer_chunk_title(document.title, chunk_content, index, len(chunks))
            search_text = f"{document.title} {chunk_title} {chunk_content}"
            chunk = KnowledgeChunk(
                id=_stable_id("kb_chunk", document.id, index, _content_hash(chunk_content)[:12], max_len=112),
                document_id=document.id,
                source_id=source.id,
                knowledge_type=document.knowledge_type,
                title=chunk_title,
                content=chunk_content,
                chunk_index=index,
                keywords=extract_keywords(search_text, limit=24),
                embedding=hash_embedding(search_text),
                embedding_backend="hash_fallback",
                visibility=document.visibility,
                review_status=document.review_status,
                status="active",
                quality_score=float(document.quality_score or DEFAULT_EDITED_QUALITY),
                content_hash=_content_hash(chunk_content),
                metadata_json={
                    "document_title": document.title,
                    "source_name": source.name,
                    "source_url": source_url,
                    "source_label": source_label,
                    "managed_by": "scraper_dashboard",
                    "quality_score_basis": _quality_score_basis(document.quality_score),
                },
                created_at=now,
                updated_at=now,
            )
            self.db.add(chunk)
        return len(chunks)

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

    def _document_dict(
        self,
        document: KnowledgeDocument,
        source: Optional[KnowledgeSource],
        chunk_count: int = 0,
        content: Optional[str] = None,
    ) -> Dict[str, Any]:
        metadata = dict(document.metadata_json or {})
        source_metadata = dict(source.metadata_json or {}) if source else {}
        source_url = metadata.get("source_url") or source_metadata.get("source_url") or (source.source_uri if source else None)
        source_label = metadata.get("source_label") or source_metadata.get("source_label") or (source.name if source else None)
        return {
            "id": document.id,
            "document_id": document.id,
            "source_id": document.source_id,
            "knowledge_type": document.knowledge_type,
            "document_type": document.document_type,
            "title": document.title,
            "summary": document.summary,
            "language": document.language,
            "version": document.version,
            "visibility": document.visibility,
            "review_status": document.review_status,
            "quality_score": document.quality_score,
            "quality_score_basis": metadata.get("quality_score_basis") or _quality_score_basis(document.quality_score),
            "content_hash": document.content_hash,
            "chunk_count": int(chunk_count or 0),
            "source": {
                "id": source.id if source else document.source_id,
                "name": source.name if source else None,
                "category": source.category if source else None,
                "source_type": source.source_type if source else None,
                "source_uri": source.source_uri if source else None,
                "source_url": source_url,
                "source_label": source_label,
                "visibility": source.visibility if source else None,
                "status": source.status if source else None,
            },
            "source_url": source_url,
            "source_label": source_label,
            "metadata": metadata,
            "content": content,
            "updated_at": document.updated_at.isoformat() if document.updated_at else None,
            "created_at": document.created_at.isoformat() if document.created_at else None,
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
            "source_url": metadata.get("source_url") or (source.source_uri if source else None),
            "source_label": metadata.get("source_label") or (source.name if source else None),
            "knowledge_type": row.knowledge_type,
            "visibility": row.visibility,
            "review_status": row.review_status,
            "quality_score": row.quality_score,
            "quality_score_basis": metadata.get("quality_score_basis") or _quality_score_basis(row.quality_score),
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


def extract_uploaded_knowledge_text(filename: str, data: bytes) -> str:
    """Extract plain text from the upload formats the local dashboard can manage."""
    filename_lower = str(filename or "").lower()
    if filename_lower.endswith(".docx"):
        return _extract_docx_text(data)
    if filename_lower.endswith(".pdf"):
        return _extract_pdf_text(data)
    return _decode_text_bytes(data)


def _extract_docx_text(data: bytes) -> str:
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            parts: List[str] = []
            for xml_name in ("word/document.xml", "word/footnotes.xml", "word/endnotes.xml"):
                if xml_name not in archive.namelist():
                    continue
                root = ElementTree.fromstring(archive.read(xml_name))
                for node in root.iter():
                    if str(node.tag).endswith("}t") and node.text:
                        parts.append(node.text)
                    elif str(node.tag).endswith("}p"):
                        parts.append("\n")
            return _normalize_plain_text(" ".join(parts))
    except Exception:
        return ""


def _extract_pdf_text(data: bytes) -> str:
    reader_cls = None
    try:
        from pypdf import PdfReader  # type: ignore

        reader_cls = PdfReader
    except Exception:
        try:
            from PyPDF2 import PdfReader  # type: ignore

            reader_cls = PdfReader
        except Exception:
            reader_cls = None
    if reader_cls is None:
        return ""
    try:
        reader = reader_cls(io.BytesIO(data))
        return _normalize_plain_text("\n\n".join((page.extract_text() or "") for page in reader.pages))
    except Exception:
        return ""


def _decode_text_bytes(data: bytes) -> str:
    for encoding in ("utf-8-sig", "utf-8", "gb18030", "big5", "latin-1"):
        try:
            return _normalize_plain_text(data.decode(encoding))
        except UnicodeDecodeError:
            continue
    return ""


def _normalize_plain_text(text: str) -> str:
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    text = re.sub(r"[ \t]+\n", "\n", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def _split_document_content(content: str, max_chars: int = 900) -> List[str]:
    content = _normalize_plain_text(content)
    if not content:
        return []
    paragraphs = [part.strip() for part in re.split(r"\n{2,}", content) if part.strip()]
    chunks: List[str] = []
    buffer: List[str] = []
    buffer_len = 0

    def flush() -> None:
        nonlocal buffer, buffer_len
        if buffer:
            chunks.append("\n\n".join(buffer).strip())
            buffer = []
            buffer_len = 0

    for paragraph in paragraphs:
        if len(paragraph) > max_chars:
            flush()
            chunks.extend(_split_long_paragraph(paragraph, max_chars=max_chars))
            continue
        next_len = buffer_len + len(paragraph) + (2 if buffer else 0)
        if next_len > max_chars:
            flush()
        buffer.append(paragraph)
        buffer_len += len(paragraph) + (2 if len(buffer) > 1 else 0)
    flush()
    return chunks or [content[:max_chars]]


def _split_long_paragraph(paragraph: str, max_chars: int = 900) -> List[str]:
    sentences = [item.strip() for item in re.split(r"(?<=[。！？.!?])\s*", paragraph) if item.strip()]
    if len(sentences) <= 1:
        return [paragraph[index:index + max_chars].strip() for index in range(0, len(paragraph), max_chars)]
    chunks: List[str] = []
    current = ""
    for sentence in sentences:
        if current and len(current) + len(sentence) + 1 > max_chars:
            chunks.append(current.strip())
            current = sentence
        else:
            current = f"{current} {sentence}".strip()
    if current:
        chunks.append(current.strip())
    return chunks


def _infer_chunk_title(document_title: str, content: str, index: int, total: int) -> str:
    first_line = (content.splitlines()[0] if content.splitlines() else "").strip()
    first_line = re.sub(r"^#+\s*", "", first_line).strip()
    if 4 <= len(first_line) <= 64:
        return first_line
    if total <= 1:
        return document_title
    return f"{document_title} #{index + 1}"


def _default_seed_quality(source_def: Dict[str, Any], doc_def: Dict[str, Any]) -> float:
    metadata = {
        **(source_def.get("metadata") or {}),
        **(doc_def.get("metadata") or {}),
    }
    if source_def.get("source_type") == "curated_research" or metadata.get("source_url"):
        return DEFAULT_RESEARCHED_QUALITY
    return DEFAULT_INTERNAL_CURATED_QUALITY


def _coerce_quality_score(value: Any, default: float) -> float:
    try:
        score = float(value)
    except (TypeError, ValueError):
        score = float(default)
    return max(0.0, min(1.0, score))


def _quality_score_basis(score: Any) -> str:
    value = _coerce_quality_score(score, DEFAULT_INTERNAL_CURATED_QUALITY)
    if value >= 0.89:
        return QUALITY_SCORE_RUBRIC["0.90"]
    if value >= 0.81:
        return QUALITY_SCORE_RUBRIC["0.82"]
    if value >= 0.75:
        return QUALITY_SCORE_RUBRIC["0.76"]
    if value >= 0.70:
        return QUALITY_SCORE_RUBRIC["0.72"]
    return "自定义低置信质量分：可检索但不建议作为 Jojo 高置信默认依据。"

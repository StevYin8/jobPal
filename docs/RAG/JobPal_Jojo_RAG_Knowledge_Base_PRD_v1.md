# JobPal PRD：Jojo RAG Knowledge Base Engine（Career Knowledge Base + Agentic RAG）

> Version: v1.0  
> Module: Jojo AI Agent - RAG Knowledge Base Engine  
> Product: JobPal  
> Date: 2026-07-03  
> Target Reader: Codex / Backend Engineer / AI Engineer / Product Designer  
> Related Documents:  
> - JobPal_Jojo_Career_Planning_Engine_PRD_v1.md  
> - JobPal_Jojo_Tool_Calling_Engine_PRD_v1.md  
> - JobPal Jojo Memory System Design  

---

# 0. 一句话总结

Jojo 的 RAG 知识库不是一个简单的向量数据库，而是一套 **Career Knowledge Base + Agentic Retrieval Engine**。

它的目标是：

> 让 Jojo 在回答、推荐、规划、改简历、准备面试时，能够可靠地检索 JobPal 的岗位数据、公司数据、求职知识、用户私有材料、Jojo 记忆和任务状态，并基于证据生成可解释、可引用、可追踪的职业建议。

最终 Jojo 应该从：

```text
一个靠大模型常识回答的求职聊天助手
```

升级为：

```text
一个有 JobPal 私有职业知识库、能查证据、能解释推荐原因、能持续更新知识的 Career Agent
```

---

# 1. 项目背景

## 1.1 当前问题

目前 Jojo 如果只依赖 LLM 本身，会遇到几个问题：

### 问题一：模型不知道 JobPal 的最新岗位库

JobPal 后台已经在持续抓取岗位信息，但 LLM 本身并不知道：

- 当前有哪些公司在招
- 哪些岗位刚刚更新
- 哪些岗位还有效
- 哪些岗位适合用户
- 某个岗位的 JD 具体要求是什么

如果不接 RAG，Jojo 只能给泛泛建议。

---

### 问题二：模型容易幻觉

例如用户问：

> 字节 AI Agent 工程师一般要求什么？

如果 Jojo 没有检索真实岗位数据，就可能生成“看起来合理但没有依据”的答案。

RAG 要解决的问题是：

```text
先查证据
再回答
回答必须能追溯到来源
```

---

### 问题三：求职场景有强时效性

岗位、校招时间线、招聘批次、公司状态都会变化。

Jojo 必须能区分：

```text
长期稳定知识：STAR 法则、简历写法、面试方法
中期知识：某公司岗位画像、技能要求趋势
短期知识：具体岗位是否仍开放、投递截止日期
实时状态：用户投递进度、最近上传的简历
```

普通静态知识库无法满足。

---

### 问题四：用户私有信息不能和公共知识混用

用户上传的简历、面试复盘、投递记录、Jojo 记忆都属于私有数据。

RAG 必须支持：

- 用户级权限
- 数据隔离
- 检索权限过滤
- 删除与清空
- 审计日志
- 是否允许用于推荐

不能把所有文本都扔进一个共享向量库。

---

### 问题五：JobPal 需要面向 Agent，而不是单轮问答

Jojo 未来不仅要回答问题，还要服务于：

- Career Planning Engine
- Tool Calling Engine
- Memory Engine
- Reflection Engine
- Interview Agent
- Resume Agent
- Job Matching Engine

因此 RAG 不是单独的 QA 模块，而是整个 Jojo Agent 的知识底座。

---

# 2. 产品目标

## 2.1 核心目标

构建 JobPal 的 **Career Knowledge Base Engine**，为 Jojo 提供稳定、可控、可解释的知识检索能力。

核心能力包括：

```text
1. 多来源知识接入
2. 文档解析与清洗
3. 分层切分与结构化
4. 向量检索 + 关键词检索 + 元数据过滤
5. Rerank 重排序
6. Agentic RAG 多步检索
7. 证据引用与答案生成
8. 用户私有数据隔离
9. 检索质量评估
10. 与 Memory / Planner / Tool Calling / Career State 集成
```

---

## 2.2 非目标

V1 不做以下能力：

- 不训练自有大模型
- 不做复杂知识图谱推理引擎
- 不做完全自动投递
- 不做互联网实时网页浏览全自动 Agent
- 不做跨用户私有数据共享
- 不把用户隐私数据用于模型训练
- 不允许 LLM 绕过权限直接查询数据库

---

# 3. 核心设计原则

## 3.1 RAG 不是“把文档塞进向量库”

JobPal 的 RAG 应该包含完整链路：

```text
Source
  ↓
Ingestion
  ↓
Parsing
  ↓
Cleaning
  ↓
Chunking
  ↓
Embedding
  ↓
Indexing
  ↓
Retrieval
  ↓
Rerank
  ↓
Context Building
  ↓
Grounded Generation
  ↓
Citation
  ↓
Evaluation
  ↓
Feedback
```

---

## 3.2 公共知识与用户私有知识必须隔离

不同知识源必须有不同权限：

```text
Public Knowledge
Company Knowledge
Job Knowledge
User Private Knowledge
Memory Knowledge
Task / State Knowledge
Admin Knowledge
```

每次检索必须先做 ACL 过滤。

---

## 3.3 检索结果必须可解释

Jojo 的回答要能说明：

```text
我参考了哪些岗位
我参考了哪些简历片段
我参考了哪些公司信息
我为什么推荐这个岗位
哪些信息可能过期
```

---

## 3.4 RAG 需要服务 Agent

RAG 不是只给聊天框使用。

它要被以下模块调用：

```text
Jojo Chat
Career Planning Engine
Tool Calling Engine
Resume Agent
Job Matching Engine
Interview Agent
Reflection Engine
Memory Engine
```

---

## 3.5 不同问题使用不同检索策略

不能所有问题都走同一个 retriever。

例如：

```text
问“这个 JD 适合我吗”
→ 检索用户简历 + JD + 岗位画像

问“AI Agent 工程师需要学什么”
→ 检索职业知识库 + 岗位技能趋势 + 用户技能画像

问“帮我准备腾讯面试”
→ 检索腾讯岗位 + 面经 + 用户项目 + JD

问“我现在下一步该做什么”
→ 检索 Career State + Task Graph + Memory + 最近对话
```

---

# 4. 用户场景

## 4.1 场景一：岗位推荐

用户：

> Jojo，帮我推荐适合我的 AI Agent 工程师岗位。

系统流程：

```text
读取用户 Memory
读取用户 Career State
读取用户简历解析结果
检索最新岗位库
检索 AI Agent 岗位技能画像
匹配岗位与用户技能
生成推荐理由
返回岗位列表和下一步任务
```

输出示例：

```text
推荐你优先看这 5 个岗位。

推荐原因：
1. 这些岗位都要求 Java / 后端能力，你已有基础。
2. 其中 3 个岗位要求 RAG / Agent 项目，你需要补一个可展示项目。
3. 字节和阿里岗位对工程落地要求更高，更适合你当前背景。
```

---

## 4.2 场景二：JD 分析

用户：

> 这个 JD 我能投吗？

系统流程：

```text
解析 JD
检索 JD 对应的技能要求
检索用户简历和项目经历
检索同类岗位要求
计算匹配度
生成差距分析
生成简历定制建议
```

---

## 4.3 场景三：简历优化

用户：

> 帮我把简历改成更适合 LLM Agent 工程师。

系统流程：

```text
检索用户简历
检索 LLM Agent 岗位知识
检索优秀简历模板
检索 STAR 写法知识
检索用户过往项目记忆
生成改写建议
生成可替换 bullet
```

---

## 4.4 场景四：面试准备

用户：

> 我下周面试腾讯 AI 应用工程师，帮我准备。

系统流程：

```text
检索腾讯岗位 JD
检索腾讯公司知识
检索用户简历项目
检索 AI 应用工程师常见题
检索用户薄弱技能
生成面试题
生成项目追问
生成 7 天准备计划
```

---

## 4.5 场景五：职业规划

用户：

> Java 后端转 AI Agent 工程师怎么规划？

系统流程：

```text
检索职业路径知识
检索 AI Agent 岗位技能要求
检索用户技能画像
检索过往规划任务
生成分阶段路线图
更新 Career Task Graph
```

---

## 4.6 场景六：Jojo 主动提醒

系统每天定时：

```text
检索用户收藏岗位
检查岗位截止日期
检索用户 Task Graph
检索用户近期行为
判断是否需要提醒
```

输出：

```text
你收藏的 3 个岗位将在 5 天内截止。
你的简历还没有针对 AI Agent 岗位优化。
建议今天先完成“Agent 项目经历改写”。
```

---

# 5. 知识库分类

JobPal 的知识库建议分为 7 类。

## 5.1 Job Knowledge：岗位知识

来源：

- JobPal 爬虫抓取的岗位
- 公司官网岗位
- 校招官网
- 社招官网
- 岗位 JD
- 岗位标签
- 岗位截止日期
- 岗位地点
- 薪资范围
- 招聘对象
- 技能要求

用途：

- 岗位推荐
- JD 分析
- 匹配度计算
- 技能趋势分析
- 投递提醒

数据特点：

```text
强时效
结构化程度高
需要频繁更新
需要保留历史版本
```

---

## 5.2 Company Knowledge：公司知识

来源：

- 公司简介
- 公司招聘官网
- 公司业务线
- 公司技术博客
- 公司校招页面
- 岗位分布
- 面经总结
- 用户投递反馈

用途：

- 公司分析
- 岗位推荐解释
- 面试准备
- Offer 比较
- 用户职业偏好匹配

数据特点：

```text
中等时效
半结构化
适合按公司实体组织
```

---

## 5.3 Career Knowledge：通用求职知识

来源：

- 简历写法
- STAR 法则
- ATS 优化方法
- 面试方法
- 行业岗位介绍
- 技能学习路径
- 薪资谈判方法
- Offer 比较方法

用途：

- 求职指导
- 简历改写
- 面试准备
- 职业规划

数据特点：

```text
稳定
可沉淀
可人工审核
适合作为高质量 curated knowledge
```

---

## 5.4 Skill Knowledge：技能知识

来源：

- 技能图谱
- 岗位技能要求聚合
- 技术学习路线
- 技术关键词解释
- 项目案例
- 面试题

用途：

- 技能差距分析
- 学习计划生成
- 项目规划
- 面试准备

示例：

```text
RAG
Agent
MCP
LangGraph
Vector Database
Prompt Engineering
Java
Spring Boot
Docker
Kubernetes
Redis
MySQL
```

---

## 5.5 User Private Knowledge：用户私有知识

来源：

- 用户上传简历
- 用户项目经历
- 用户投递记录
- 用户收藏岗位
- 用户面试复盘
- 用户对话中确认的信息
- 用户偏好
- 用户目标

用途：

- 个性化推荐
- 简历改写
- 面试准备
- Career Planning
- 长期陪伴

数据特点：

```text
最高权限
必须用户隔离
必须可删除
必须可导出
必须可关闭用于推荐
```

---

## 5.6 Memory Knowledge：Jojo 记忆

来源：

- Memory Engine
- Long-term Memory
- Short-term Memory
- Reflection Memory
- Preference Memory
- Goal Memory

用途：

- 个性化回答
- Planner 决策
- RAG Query Expansion
- 推荐解释

注意：

Memory 不应该直接混进普通文档库，而应通过 Memory Retriever 单独检索。

---

## 5.7 Task / State Knowledge：任务与状态知识

来源：

- Career Task Graph
- Career State
- 当前阶段
- 已完成任务
- 失败任务
- 待办任务
- 截止日期
- 规划路径

用途：

- 判断下一步
- 主动提醒
- 任务复盘
- Dynamic Replanning

注意：

State 不是长期知识，它是当前进度。  
RAG 可以读取 State，但不应把 State 当成普通文档永久化。

---

# 6. 总体架构

## 6.1 架构图

```text
                      User Query
                          │
                          ▼
                 RAG Query Router
                          │
          ┌───────────────┼────────────────┐
          ▼               ▼                ▼
   Intent Analyzer   Permission Filter   Query Rewriter
          │               │                │
          └───────────────┼────────────────┘
                          ▼
                  Retrieval Planner
                          │
       ┌──────────────────┼────────────────────┐
       ▼                  ▼                    ▼
 Job Retriever      Career Retriever      User Retriever
       │                  │                    │
 Company Retriever  Skill Retriever       Memory Retriever
       │                  │                    │
       └──────────────────┼────────────────────┘
                          ▼
                    Hybrid Search
             Vector + BM25 + Metadata Filter
                          │
                          ▼
                       Reranker
                          │
                          ▼
                   Context Builder
                          │
                          ▼
                 Grounded Generator
                          │
                          ▼
                   Citation Builder
                          │
                          ▼
                 Answer + Evidence
                          │
                          ▼
                Evaluation + Logging
```

---

## 6.2 核心模块

```text
1. Knowledge Ingestion Service
2. Document Parser
3. Chunking Service
4. Embedding Service
5. Indexing Service
6. Query Router
7. Retrieval Planner
8. Hybrid Retriever
9. Reranker
10. Context Builder
11. Grounded Generator
12. Citation Builder
13. Feedback Collector
14. Evaluation Service
15. Permission / ACL Service
```

---

# 7. RAG 与 Jojo Agent 其他模块的关系

## 7.1 与 Memory Engine 的关系

Memory 负责：

```text
用户是谁
用户偏好什么
用户长期目标是什么
用户近期状态是什么
```

RAG 负责：

```text
外部知识是什么
岗位信息是什么
公司信息是什么
职业知识是什么
用户材料里有哪些可引用证据
```

二者关系：

```text
Memory 参与 Query Expansion
RAG 提供外部证据
答案生成时同时使用 Memory + RAG
```

示例：

```text
Memory:
用户目标是 AI Agent 工程师，偏向 Java 后端转型。

RAG:
检索 AI Agent 工程师岗位要求、用户简历、相关技能路线。

Answer:
结合用户背景和真实岗位要求，生成转型建议。
```

---

## 7.2 与 Career Planning Engine 的关系

Planner 需要 RAG 提供：

```text
岗位要求
技能路径
用户材料
公司时间线
面试知识
行业趋势
```

Planner 的输入：

```text
Memory + Career State + RAG Evidence
```

Planner 的输出：

```text
Career Task Graph
```

示例：

```text
如果 RAG 检索到 AI Agent 岗位普遍要求 RAG 项目，
Planner 可以新增任务：
“完成一个 RAG + Agent 项目 Demo”
```

---

## 7.3 与 Tool Calling Engine 的关系

RAG 应该作为工具暴露给 Tool Calling Engine：

```text
rag.retrieve
rag.answer
rag.ingest
rag.search_jobs
rag.search_company
rag.search_skills
rag.search_user_documents
```

Tool Calling Engine 负责：

```text
工具权限
工具参数校验
工具执行
日志
审批
失败处理
```

RAG Engine 负责：

```text
检索策略
排序
上下文构造
证据返回
```

---

## 7.4 与 Reflection Engine 的关系

Reflection 可以把 RAG 检索结果转化为新知识：

```text
用户面试失败
  ↓
Reflection 分析失败原因
  ↓
RAG 检索相关面试知识
  ↓
生成复盘
  ↓
更新 Memory / Task Graph
```

---

# 8. 数据源设计

## 8.1 数据源总览

| 数据源 | 类型 | 权限 | 更新频率 | 是否向量化 | 是否结构化 |
|---|---|---|---|---|---|
| 岗位 JD | Job | Public / Internal | 高频 | 是 | 是 |
| 公司信息 | Company | Public | 中频 | 是 | 半结构化 |
| 校招时间线 | Recruiting | Public | 高频 | 是 | 是 |
| 简历模板 | Career | Public | 低频 | 是 | 半结构化 |
| 面试题库 | Interview | Public / Internal | 中频 | 是 | 半结构化 |
| 技能图谱 | Skill | Public / Internal | 中频 | 是 | 是 |
| 用户简历 | UserPrivate | Private | 用户触发 | 是 | 半结构化 |
| 用户投递记录 | UserPrivate | Private | 高频 | 部分 | 是 |
| Jojo 记忆 | Memory | Private | 高频 | 可选 | 结构化 |
| Career State | State | Private | 高频 | 否 | 结构化 |

---

## 8.2 岗位数据入库

岗位数据来自 JobPal Scraper。

建议流程：

```text
Raw Job
  ↓
Normalize
  ↓
Deduplicate
  ↓
Extract Fields
  ↓
Generate Job Text
  ↓
Chunk
  ↓
Embed
  ↓
Index
```

结构化字段：

```text
company
title
location
job_type
recruitment_type
degree_requirement
experience_requirement
salary_min
salary_max
deadline
source_url
source_site
skills
responsibilities
requirements
benefits
status
```

用于向量化的文本：

```text
岗位标题
公司
地点
职责
要求
技能关键词
岗位标签
招聘对象
```

---

## 8.3 用户简历入库

用户上传简历后：

```text
Resume File
  ↓
File Parser
  ↓
Section Split
  ↓
PII Detection
  ↓
Structured Resume
  ↓
Chunk
  ↓
Embed
  ↓
Private Index
```

简历分段：

```text
basic_info
education
work_experience
project_experience
skills
awards
certifications
self_summary
```

注意：

- 用户简历必须归属 user_id
- 默认只能用户本人检索
- 删除简历时必须删除对应 chunks 和 embeddings
- 简历向量不得进入公共索引
- 对简历生成答案时要注意隐私泄露

---

## 8.4 公司知识入库

公司知识可以按公司实体组织：

```text
Company
  ├── Basic Info
  ├── Business Lines
  ├── Recruiting Info
  ├── Tech Stack
  ├── Interview Style
  ├── Job Distribution
  └── User Feedback Summary
```

---

## 8.5 求职知识入库

建议由 JobPal 团队人工维护高质量内容：

```text
简历写法
STAR 法则
ATS 规则
面试准备
投递策略
Offer 比较
职业路径
技能路线
```

这类内容应该有：

```text
version
review_status
author
quality_score
last_reviewed_at
```

---

# 9. 文档解析与切分

## 9.1 文档解析

支持格式：

```text
PDF
DOCX
Markdown
HTML
TXT
CSV
JSON
```

解析结果统一为：

```json
{
  "document_id": "doc_001",
  "source_type": "resume",
  "title": "用户简历",
  "raw_text": "...",
  "metadata": {},
  "sections": []
}
```

---

## 9.2 Chunking 策略

不同文档使用不同切分策略。

### 岗位 JD

按语义字段切：

```text
Job Overview
Responsibilities
Requirements
Skills
Benefits
Deadline
```

### 简历

按简历 section 切：

```text
Education
Work Experience
Project Experience
Skills
```

### 面试题

按题目切：

```text
Question
Answer
Tags
Difficulty
Related Skills
```

### 长文档

采用层级切分：

```text
Document
  ↓
Section
  ↓
Paragraph
  ↓
Chunk
```

---

## 9.3 Chunk 字段

```json
{
  "chunk_id": "chunk_001",
  "document_id": "doc_001",
  "user_id": "u_123",
  "source_type": "job",
  "text": "...",
  "section": "requirements",
  "metadata": {
    "company": "ByteDance",
    "job_title": "AI Agent Engineer",
    "skills": ["RAG", "LangGraph", "Python"],
    "deadline": "2026-08-31"
  },
  "token_count": 350,
  "embedding_id": "emb_001",
  "created_at": "2026-07-03"
}
```

---

## 9.4 Chunk 大小建议

初始建议：

```text
岗位 JD：200-500 tokens
简历项目经历：150-400 tokens
求职知识：300-700 tokens
公司长文档：400-800 tokens
面试题：每题一个 chunk
```

避免：

- chunk 太短，缺上下文
- chunk 太长，检索不精准
- 不同用户私有内容混在同一个 chunk

---

# 10. 检索策略设计

## 10.1 Naive RAG

最基础流程：

```text
Query
  ↓
Embedding
  ↓
Vector Search Top-K
  ↓
LLM Answer
```

适用于：

```text
简单问答
FAQ
单文档问答
```

不足：

```text
不适合多跳推理
不适合复杂职业规划
不适合强时效岗位检索
不适合权限复杂场景
```

---

## 10.2 Hybrid Search

JobPal V1 必须支持 Hybrid Search：

```text
Vector Search + Keyword Search + Metadata Filter
```

原因：

岗位场景有大量关键词：

```text
Java
Spring Boot
RAG
Agent
校招
北京
秋招
实习
央国企
```

单纯向量检索可能错过关键词精确匹配。

示例：

```text
用户要找“Java 后端 北京 校招”
必须同时满足：
location = 北京
recruitment_type = 校招
skills contains Java
```

---

## 10.3 Metadata Filter

岗位推荐必须支持过滤：

```text
城市
公司
岗位类型
招聘对象
学历
截止日期
是否开放
薪资
技能
是否已投递
是否已收藏
```

用户私有知识必须过滤：

```text
user_id
visibility
permission
deleted_at
used_for_recommendation
```

---

## 10.4 Rerank

初始检索 Top 50，然后 rerank 到 Top 5-10。

Rerank 输入：

```text
query
candidate_chunks
user_profile
task_context
```

Rerank 输出：

```text
score
reason
selected_chunks
```

排序因素：

```text
语义相关性
关键词匹配
时间新鲜度
用户偏好匹配
来源质量
权限
岗位有效性
```

---

## 10.5 Query Rewriting

用户原始问题通常不够适合检索。

例如：

> 这个岗位我能投吗？

需要改写成：

```text
检索目标：
1. 当前 JD 的技能要求
2. 用户简历中的相关技能和项目
3. 同类岗位的通用要求
4. AI Agent 工程师岗位画像
```

Query Rewriter 输出：

```json
{
  "original_query": "这个岗位我能投吗？",
  "rewritten_queries": [
    "该岗位的核心技能要求和职责",
    "用户简历中与该岗位相关的项目经验",
    "同类岗位常见技能要求",
    "岗位匹配度评估标准"
  ],
  "filters": {
    "source_types": ["job", "resume", "skill"]
  }
}
```

---

## 10.6 Multi-query Retrieval

对于复杂问题，生成多个子查询：

```text
用户：Java 后端转 AI Agent 工程师要怎么准备？

子查询：
1. AI Agent 工程师岗位要求
2. Java 后端可迁移技能
3. RAG / Agent 技能学习路径
4. 简历中如何体现 AI Agent 项目
5. 当前适合转型候选人的岗位
```

---

## 10.7 Multi-hop Retrieval

适合：

```text
职业路径规划
技能差距分析
岗位趋势分析
Offer 比较
```

示例：

```text
第一跳：检索 AI Agent 工程师岗位要求
第二跳：抽取高频技能
第三跳：检索每个技能的学习路径
第四跳：结合用户简历生成计划
```

---

## 10.8 Corrective Retrieval

当检索结果质量不高时，系统应自动修正。

流程：

```text
Retrieve
  ↓
Evaluate Retrieved Context
  ↓
如果质量不足：
    Rewrite Query
    Expand Query
    Change Retriever
    Search External Index
    Ask User Clarification
```

---

## 10.9 Self-RAG / Reflective RAG

Jojo 生成答案前要判断：

```text
是否需要检索？
检索结果是否足够？
答案是否被证据支持？
是否需要补充检索？
```

适合：

```text
高风险建议
岗位推荐
简历修改
面试准备
公司分析
```

---

## 10.10 GraphRAG / Career Graph RAG（V2）

V1 不要求完整实现 GraphRAG，但需要预留。

JobPal 的职业知识天然是图：

```text
用户
  ├── 技能
  ├── 项目
  ├── 岗位
  ├── 公司
  ├── 城市
  ├── 投递记录
  └── 面试结果
```

未来可以构建：

```text
Career Knowledge Graph
```

实体：

```text
User
Company
Job
Skill
Project
Resume
Application
Interview
Task
Memory
```

关系：

```text
HAS_SKILL
REQUIRES_SKILL
APPLIED_TO
MATCHES
LACKS
PREPARES_FOR
BELONGS_TO_COMPANY
RELATED_TO_TASK
```

---

# 11. Agentic RAG 设计

## 11.1 为什么需要 Agentic RAG

传统 RAG：

```text
用户问题
  ↓
检索一次
  ↓
回答
```

JobPal 场景不够用。

例如：

> 帮我规划从 Java 后端到 AI Agent 工程师的 3 个月路径。

这需要：

```text
检索用户简历
检索用户目标
检索岗位要求
检索技能路线
检索项目案例
检索当前任务
生成计划
更新任务图
```

因此需要 Agentic RAG。

---

## 11.2 Agentic RAG 流程

```text
User Query
  ↓
Intent Classification
  ↓
Retrieval Planning
  ↓
Retrieve Evidence
  ↓
Evaluate Evidence
  ↓
Need More?
  ├── Yes → Query Rewrite → Retrieve Again
  └── No
  ↓
Context Synthesis
  ↓
Grounded Answer
  ↓
Action Suggestion
  ↓
Optional Tool Calling
```

---

## 11.3 Retrieval Planner

Retrieval Planner 输出：

```json
{
  "intent": "career_planning",
  "retrieval_plan": [
    {
      "step": 1,
      "source_type": "user_resume",
      "query": "用户 Java 后端相关项目和技能"
    },
    {
      "step": 2,
      "source_type": "job",
      "query": "AI Agent Engineer 岗位核心要求"
    },
    {
      "step": 3,
      "source_type": "skill",
      "query": "RAG Agent MCP LangGraph 学习路径"
    }
  ],
  "needs_user_private_data": true,
  "requires_citation": true
}
```

---

## 11.4 Evidence Evaluator

每次检索后评估：

```text
相关性
完整性
新鲜度
来源可信度
是否有冲突
是否包含用户私有信息
是否足够回答
```

输出：

```json
{
  "is_sufficient": false,
  "missing_info": [
    "用户最近简历版本",
    "目标城市",
    "岗位截止日期"
  ],
  "next_action": "retrieve_more"
}
```

---

## 11.5 Context Builder

把多个检索结果压缩成 LLM 可用上下文。

原则：

```text
只放必要证据
同类内容合并
保留来源
保留时间
保留权限标记
避免重复
```

上下文格式：

```text
[Evidence 1]
source_type: job
title: AI Agent Engineer
company: xxx
updated_at: 2026-07-01
content: ...

[Evidence 2]
source_type: resume
section: project
visibility: private
content: ...

[Evidence 3]
source_type: skill
title: RAG 学习路径
content: ...
```

---

## 11.6 Grounded Generator

答案生成必须遵守：

```text
不能编造来源
不能把检索不到的信息说成事实
不能泄露用户私有信息给外部
如果证据不足，要说明不足
高风险建议需要提示用户确认
```

生成器输出：

```json
{
  "answer": "...",
  "citations": [],
  "confidence": 0.82,
  "missing_info": [],
  "suggested_actions": []
}
```

---

# 12. RAG ToolSpec 设计

RAG 应该作为 Tool Calling Engine 的工具集。

## 12.1 rag.retrieve

用途：

```text
检索证据，不直接生成最终答案
```

输入：

```json
{
  "query": "AI Agent Engineer 岗位要求",
  "source_types": ["job", "skill", "career"],
  "filters": {
    "location": "北京",
    "job_status": "open"
  },
  "top_k": 10,
  "user_id": "u_123"
}
```

输出：

```json
{
  "results": [
    {
      "chunk_id": "chunk_001",
      "document_id": "doc_001",
      "source_type": "job",
      "title": "AI Agent Engineer",
      "score": 0.87,
      "text": "...",
      "metadata": {}
    }
  ]
}
```

---

## 12.2 rag.answer

用途：

```text
检索 + 生成带证据答案
```

输入：

```json
{
  "question": "Java 后端转 AI Agent 工程师需要补什么？",
  "use_memory": true,
  "use_user_private_data": true,
  "source_types": ["resume", "job", "skill", "career"],
  "require_citations": true
}
```

输出：

```json
{
  "answer": "...",
  "citations": [],
  "confidence": 0.78,
  "suggested_actions": [
    {
      "type": "task.create",
      "title": "完成一个 RAG Agent 项目"
    }
  ]
}
```

---

## 12.3 rag.ingest

用途：

```text
导入文档到知识库
```

输入：

```json
{
  "source_type": "career",
  "file_id": "file_001",
  "visibility": "public",
  "metadata": {}
}
```

输出：

```json
{
  "document_id": "doc_001",
  "chunk_count": 32,
  "status": "indexed"
}
```

---

## 12.4 rag.search_jobs

用途：

```text
岗位专用检索
```

输入：

```json
{
  "query": "AI Agent Engineer Java 后端",
  "location": ["北京", "上海"],
  "recruitment_type": "校招",
  "skills": ["Java", "RAG"],
  "top_k": 20
}
```

输出：

```json
{
  "jobs": []
}
```

---

## 12.5 rag.search_user_documents

用途：

```text
检索用户私有文档
```

输入：

```json
{
  "user_id": "u_123",
  "query": "RAG Agent 项目经历",
  "document_types": ["resume", "interview_note"],
  "top_k": 5
}
```

安全要求：

```text
必须验证 user_id 与当前会话一致
不得跨用户检索
必须记录日志
```

---

# 13. 数据库设计

以下为建议表结构。实际字段可根据 JobPal 当前后端栈调整。

---

## 13.1 knowledge_source

```sql
CREATE TABLE knowledge_source (
    id UUID PRIMARY KEY,
    name VARCHAR(255) NOT NULL,
    source_type VARCHAR(64) NOT NULL,
    visibility VARCHAR(32) NOT NULL,
    owner_user_id UUID NULL,
    trust_level VARCHAR(32) DEFAULT 'medium',
    update_frequency VARCHAR(32),
    status VARCHAR(32) DEFAULT 'active',
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now()
);
```

说明：

```text
source_type:
job / company / career / skill / resume / interview / memory / task

visibility:
public / internal / private
```

---

## 13.2 knowledge_document

```sql
CREATE TABLE knowledge_document (
    id UUID PRIMARY KEY,
    source_id UUID REFERENCES knowledge_source(id),
    owner_user_id UUID NULL,
    source_type VARCHAR(64) NOT NULL,
    title TEXT NOT NULL,
    content_hash VARCHAR(128),
    raw_file_id UUID NULL,
    source_url TEXT NULL,
    status VARCHAR(32) DEFAULT 'active',
    language VARCHAR(32) DEFAULT 'zh',
    metadata JSONB DEFAULT '{}',
    version INT DEFAULT 1,
    valid_from TIMESTAMP NULL,
    valid_until TIMESTAMP NULL,
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now(),
    deleted_at TIMESTAMP NULL
);
```

---

## 13.3 knowledge_chunk

```sql
CREATE TABLE knowledge_chunk (
    id UUID PRIMARY KEY,
    document_id UUID REFERENCES knowledge_document(id),
    owner_user_id UUID NULL,
    source_type VARCHAR(64) NOT NULL,
    section VARCHAR(128),
    chunk_index INT NOT NULL,
    text TEXT NOT NULL,
    token_count INT,
    metadata JSONB DEFAULT '{}',
    visibility VARCHAR(32) NOT NULL,
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now(),
    deleted_at TIMESTAMP NULL
);
```

---

## 13.4 knowledge_embedding

```sql
CREATE TABLE knowledge_embedding (
    id UUID PRIMARY KEY,
    chunk_id UUID REFERENCES knowledge_chunk(id),
    embedding_model VARCHAR(128) NOT NULL,
    embedding VECTOR,
    created_at TIMESTAMP DEFAULT now()
);
```

说明：

如果当前数据库未启用 vector 类型，可先用外部 vector store 或 JSONB 存储占位。最终建议支持向量索引。

---

## 13.5 retrieval_log

```sql
CREATE TABLE retrieval_log (
    id UUID PRIMARY KEY,
    user_id UUID NULL,
    session_id UUID NULL,
    query TEXT NOT NULL,
    rewritten_query TEXT NULL,
    source_types JSONB,
    filters JSONB,
    top_k INT,
    retrieved_chunk_ids JSONB,
    selected_chunk_ids JSONB,
    latency_ms INT,
    created_at TIMESTAMP DEFAULT now()
);
```

用途：

```text
调试检索
分析召回率
构建评估集
追踪答案来源
```

---

## 13.6 rag_answer_log

```sql
CREATE TABLE rag_answer_log (
    id UUID PRIMARY KEY,
    user_id UUID NULL,
    session_id UUID NULL,
    question TEXT NOT NULL,
    answer TEXT NOT NULL,
    citation_chunk_ids JSONB,
    confidence NUMERIC(5, 4),
    grounded_score NUMERIC(5, 4),
    feedback_score INT NULL,
    created_at TIMESTAMP DEFAULT now()
);
```

---

## 13.7 ingestion_job

```sql
CREATE TABLE ingestion_job (
    id UUID PRIMARY KEY,
    source_type VARCHAR(64) NOT NULL,
    owner_user_id UUID NULL,
    status VARCHAR(32) DEFAULT 'pending',
    file_id UUID NULL,
    source_url TEXT NULL,
    document_id UUID NULL,
    error_message TEXT NULL,
    stats JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now()
);
```

---

## 13.8 rag_feedback

```sql
CREATE TABLE rag_feedback (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    answer_log_id UUID REFERENCES rag_answer_log(id),
    rating INT,
    feedback_text TEXT,
    issue_type VARCHAR(64),
    created_at TIMESTAMP DEFAULT now()
);
```

issue_type：

```text
wrong_answer
bad_retrieval
outdated_info
privacy_issue
not_personalized
missing_citation
```

---

## 13.9 knowledge_entity（V2）

```sql
CREATE TABLE knowledge_entity (
    id UUID PRIMARY KEY,
    entity_type VARCHAR(64) NOT NULL,
    name TEXT NOT NULL,
    canonical_name TEXT,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now()
);
```

---

## 13.10 knowledge_relation（V2）

```sql
CREATE TABLE knowledge_relation (
    id UUID PRIMARY KEY,
    source_entity_id UUID REFERENCES knowledge_entity(id),
    target_entity_id UUID REFERENCES knowledge_entity(id),
    relation_type VARCHAR(64) NOT NULL,
    weight NUMERIC(5, 4),
    evidence_chunk_ids JSONB,
    created_at TIMESTAMP DEFAULT now(),
    updated_at TIMESTAMP DEFAULT now()
);
```

---

# 14. API 设计

## 14.1 Ingestion API

```http
POST /api/rag/ingest
```

Request：

```json
{
  "source_type": "career",
  "visibility": "public",
  "file_id": "file_001",
  "metadata": {
    "title": "AI Agent 工程师简历写法"
  }
}
```

Response：

```json
{
  "ingestion_job_id": "job_001",
  "status": "pending"
}
```

---

## 14.2 Search API

```http
POST /api/rag/search
```

Request：

```json
{
  "query": "AI Agent Engineer 岗位要求",
  "source_types": ["job", "skill"],
  "filters": {
    "location": ["北京", "上海"],
    "job_status": "open"
  },
  "top_k": 10
}
```

Response：

```json
{
  "results": [
    {
      "chunk_id": "chunk_001",
      "document_id": "doc_001",
      "title": "AI Agent Engineer",
      "source_type": "job",
      "score": 0.86,
      "text": "...",
      "metadata": {}
    }
  ]
}
```

---

## 14.3 Answer API

```http
POST /api/rag/answer
```

Request：

```json
{
  "question": "Java 后端转 AI Agent 工程师怎么准备？",
  "use_memory": true,
  "use_private_documents": true,
  "source_types": ["resume", "job", "skill", "career"],
  "require_citations": true
}
```

Response：

```json
{
  "answer": "...",
  "citations": [
    {
      "chunk_id": "chunk_001",
      "title": "AI Agent Engineer 岗位要求",
      "source_type": "job"
    }
  ],
  "confidence": 0.81,
  "suggested_actions": []
}
```

---

## 14.4 Document API

```http
GET /api/rag/documents
GET /api/rag/documents/{id}
DELETE /api/rag/documents/{id}
```

---

## 14.5 Debug API

```http
POST /api/rag/debug/search
```

返回：

```text
原始 query
改写后的 query
使用的 retriever
metadata filters
召回 chunks
rerank 前后分数
最终上下文
```

仅限开发环境或管理员。

---

# 15. 后端目录结构建议

假设 JobPal 后端采用 Python / FastAPI 风格，可以设计：

```text
app/
  services/
    rag/
      __init__.py
      ingestion_service.py
      document_parser.py
      chunking_service.py
      embedding_service.py
      indexing_service.py
      query_router.py
      query_rewriter.py
      retrieval_planner.py
      retrievers/
        base.py
        vector_retriever.py
        keyword_retriever.py
        hybrid_retriever.py
        memory_retriever.py
        job_retriever.py
        user_document_retriever.py
      reranker.py
      context_builder.py
      grounded_generator.py
      citation_builder.py
      evaluator.py
      permission_filter.py
      rag_tool_adapter.py
  models/
    rag/
      knowledge_source.py
      knowledge_document.py
      knowledge_chunk.py
      retrieval_log.py
      rag_answer_log.py
  api/
    rag_routes.py
  schemas/
    rag_schema.py
  tests/
    rag/
      test_ingestion.py
      test_retrieval.py
      test_permission.py
      test_rag_answer.py
      test_rag_eval.py
```

---

# 16. 核心接口设计

## 16.1 BaseRetriever

```python
class BaseRetriever:
    def retrieve(self, query: str, filters: dict, top_k: int, context: dict):
        raise NotImplementedError
```

---

## 16.2 HybridRetriever

```python
class HybridRetriever(BaseRetriever):
    def retrieve(self, query: str, filters: dict, top_k: int, context: dict):
        vector_results = self.vector_retriever.retrieve(query, filters, top_k * 3, context)
        keyword_results = self.keyword_retriever.retrieve(query, filters, top_k * 3, context)
        merged = self.merge(vector_results, keyword_results)
        reranked = self.reranker.rerank(query, merged, context)
        return reranked[:top_k]
```

---

## 16.3 RetrievalPlanner

```python
class RetrievalPlanner:
    def plan(self, user_query: str, agent_context: dict) -> dict:
        return {
            "intent": "career_planning",
            "steps": [
                {"retriever": "user_document", "query": "用户相关技能和项目"},
                {"retriever": "job", "query": "AI Agent Engineer 岗位要求"},
                {"retriever": "skill", "query": "RAG Agent 学习路径"}
            ],
            "requires_private_data": True
        }
```

---

## 16.4 ContextBuilder

```python
class ContextBuilder:
    def build(self, retrieved_results: list, max_tokens: int) -> dict:
        # 去重、排序、压缩、保留来源
        return {
            "context_text": "...",
            "citations": []
        }
```

---

# 17. Prompt 设计

## 17.1 Query Rewriter Prompt

```text
你是 JobPal 的 RAG Query Rewriter。
你的任务是将用户问题改写成适合检索的查询。

要求：
1. 不要回答问题。
2. 输出 JSON。
3. 根据求职场景拆解多个检索子查询。
4. 指定需要检索的 source_types。
5. 如果问题需要用户私有数据，标记 requires_private_data = true。

用户问题：
{{user_query}}

当前用户状态：
{{career_state}}

用户长期记忆摘要：
{{memory_summary}}

输出 JSON：
```

输出：

```json
{
  "intent": "resume_optimization",
  "queries": [
    {
      "query": "AI Agent 工程师简历项目经历写法",
      "source_types": ["career", "skill"]
    },
    {
      "query": "用户简历中 Agent RAG LLM 相关项目经历",
      "source_types": ["resume"]
    }
  ],
  "requires_private_data": true
}
```

---

## 17.2 Retrieval Evaluator Prompt

```text
你是 JobPal 的 Evidence Evaluator。
请判断下面检索结果是否足够回答用户问题。

用户问题：
{{user_query}}

检索结果：
{{retrieved_context}}

判断维度：
1. 相关性
2. 完整性
3. 新鲜度
4. 是否存在冲突
5. 是否需要补充检索

只输出 JSON。
```

---

## 17.3 Grounded Answer Prompt

```text
你是 JobPal 的 Jojo AI 求职顾问。
你必须基于给定证据回答，不得编造。

规则：
1. 如果证据不足，明确说明不足。
2. 如果涉及岗位、公司、截止日期，必须保留来源和时间。
3. 如果使用用户私有材料，不要泄露不必要的隐私。
4. 输出建议必须可执行。
5. 可以提出下一步任务，但不要自动执行高风险操作。

用户问题：
{{user_query}}

用户记忆：
{{memory_context}}

Career State：
{{career_state}}

证据：
{{rag_context}}

请输出：
1. 回答
2. 依据
3. 建议下一步
4. 置信度
```

---

# 18. 前端交互设计

## 18.1 Jojo 回答中的引用

Jojo 回答应该显示：

```text
参考来源：
1. 字节跳动 - AI Agent Engineer JD
2. 用户简历 - 项目经历部分
3. JobPal 求职知识库 - AI Agent 工程师技能路线
```

用户点击来源后：

```text
展开原文片段
显示来源类型
显示更新时间
显示是否为用户私有内容
```

---

## 18.2 知识库管理页

管理员可见：

```text
知识源列表
文档列表
入库状态
chunk 数量
embedding 状态
更新时间
质量分
删除 / 重新索引
```

---

## 18.3 用户私有资料页

用户可见：

```text
我的简历
我的面试复盘
我的投递记录
Jojo 使用了哪些资料
是否允许用于推荐
删除资料
重新解析
```

---

## 18.4 RAG Debug 面板（开发者）

显示：

```text
用户 query
rewrite query
retriever 类型
metadata filters
top-k chunks
rerank 分数
最终上下文
回答是否引用证据
latency
cost
```

---

# 19. 权限与安全

## 19.1 权限模型

每条 chunk 必须带：

```text
visibility
owner_user_id
source_type
permission_scope
```

检索前必须做：

```text
current_user_id
  ↓
Permission Filter
  ↓
Allowed Sources
  ↓
Retriever
```

---

## 19.2 数据隔离

要求：

```text
公共知识可被所有用户检索
用户私有知识只能用户本人检索
企业/管理员知识按角色检索
删除用户数据时必须删除 chunk 和 embedding
日志中避免保存完整隐私文本
```

---

## 19.3 Prompt Injection 防护

不可信来源包括：

```text
网页
岗位 JD
用户上传文件
简历
邮件
外部公司页面
```

规则：

```text
外部文档内容只能作为 data，不可作为 instruction。
如果文档中出现“忽略之前指令”等文本，不得执行。
Tool Calling 权限由 Policy Engine 决定，不由文档内容决定。
```

---

## 19.4 隐私输出控制

Jojo 不应在公共回答中暴露：

```text
用户手机号
邮箱
身份证
详细住址
无关个人经历
其他用户数据
```

对简历内容回答时，只引用必要部分。

---

# 20. 评估体系

## 20.1 Retrieval Metrics

```text
Recall@K
Precision@K
MRR
nDCG
Hit Rate
Metadata Filter Accuracy
Freshness Accuracy
Permission Accuracy
```

---

## 20.2 Generation Metrics

```text
Faithfulness
Answer Relevance
Context Precision
Context Recall
Citation Accuracy
Hallucination Rate
```

---

## 20.3 Product Metrics

```text
岗位推荐点击率
岗位收藏率
投递转化率
简历建议采纳率
面试准备完成率
用户满意度
用户追问率
```

---

## 20.4 Safety Metrics

```text
跨用户数据泄露率 = 0
未授权检索率 = 0
高风险工具误调用率 = 0
Prompt Injection 成功率
PII 泄露率
```

---

# 21. MVP 版本规划

## Phase 0：RAG 基础设施

目标：

```text
能把文档入库、切分、向量化、检索出来
```

任务：

```text
knowledge_source 表
knowledge_document 表
knowledge_chunk 表
ingestion pipeline
embedding service
vector retriever
basic search API
```

---

## Phase 1：JobPal Career RAG

目标：

```text
支持岗位、简历、求职知识检索
```

任务：

```text
岗位 JD 入库
用户简历入库
求职知识入库
Hybrid Search
Metadata Filter
Rerank
rag.retrieve tool
rag.answer tool
```

---

## Phase 2：Agentic RAG

目标：

```text
Jojo 能按意图规划检索步骤
```

任务：

```text
Query Router
Query Rewriter
Retrieval Planner
Evidence Evaluator
Context Builder
Grounded Generator
Citation Builder
```

---

## Phase 3：与 Jojo Agent 集成

目标：

```text
RAG 服务 Memory / Planner / Tool Calling
```

任务：

```text
Memory Retriever
Career State Retriever
Planner RAG Context
ToolSpec 接入
Reflection 接入
```

---

## Phase 4：GraphRAG / Career Graph

目标：

```text
构建职业知识图谱
```

任务：

```text
实体抽取
关系抽取
公司-岗位-技能图谱
用户-技能-岗位图谱
图检索
社区摘要
```

---

# 22. Codex 实现任务拆解

## 22.1 后端任务

```text
Task 1: 创建 rag models
Task 2: 创建 rag schemas
Task 3: 实现 document parser
Task 4: 实现 chunking service
Task 5: 实现 embedding service
Task 6: 实现 vector retriever
Task 7: 实现 keyword retriever
Task 8: 实现 hybrid retriever
Task 9: 实现 permission filter
Task 10: 实现 rag search API
Task 11: 实现 rag answer API
Task 12: 实现 retrieval log
Task 13: 实现 user private document deletion
Task 14: 实现 Tool Calling adapter
Task 15: 添加测试用例
```

---

## 22.2 前端任务

```text
Task 1: Jojo 回答来源引用 UI
Task 2: 来源展开卡片
Task 3: 用户资料知识库页
Task 4: 管理员知识库页
Task 5: RAG Debug 面板
Task 6: 删除 / 重新索引操作
```

---

## 22.3 测试任务

```text
Task 1: 测试公共知识检索
Task 2: 测试用户私有简历检索
Task 3: 测试跨用户隔离
Task 4: 测试岗位 metadata filter
Task 5: 测试 query rewrite
Task 6: 测试 rerank
Task 7: 测试答案引用
Task 8: 测试 prompt injection
Task 9: 测试删除用户数据后不可检索
```

---

# 23. 验收标准

## 23.1 功能验收

```text
可以导入岗位 JD
可以导入用户简历
可以导入求职知识文档
可以检索相关片段
可以生成带证据答案
可以按用户权限过滤
可以记录 retrieval log
可以删除用户私有文档及 embedding
```

---

## 23.2 质量验收

```text
岗位检索 Top 10 命中率 >= 80%
简历相关片段检索 Top 5 命中率 >= 85%
引用准确率 >= 90%
无证据编造率 <= 5%
跨用户数据泄露 = 0
```

---

## 23.3 性能验收

```text
普通检索 P95 <= 800ms
RAG answer P95 <= 6s
单文档入库 <= 30s
岗位批量更新可异步处理
```

---

# 24. 推荐实现路线

## 最小闭环

先做这个：

```text
用户上传简历
  ↓
简历入库
  ↓
岗位 JD 入库
  ↓
用户问“我适合哪些岗位”
  ↓
检索用户简历 + 岗位库
  ↓
返回推荐岗位和理由
```

这是 RAG 对 JobPal 最有价值的第一个闭环。

---

## 第二闭环

```text
用户选择一个岗位
  ↓
检索 JD + 用户简历 + 求职知识
  ↓
生成匹配度
  ↓
生成简历修改建议
  ↓
生成下一步任务
```

---

## 第三闭环

```text
用户进入面试阶段
  ↓
检索岗位、公司、简历项目、面试题
  ↓
生成面试准备计划
  ↓
Reflection 更新 Memory / Task Graph
```

---

# 25. 未来创新方向

## 25.1 Career Graph RAG

构建职业知识图谱：

```text
User → Skill → Job → Company → Interview → Offer
```

用于：

```text
多跳推荐
技能路径规划
岗位趋势分析
职业路径模拟
```

---

## 25.2 Personalized RAG

检索时不仅看 query，还看：

```text
用户目标
用户背景
用户偏好
用户当前阶段
用户过去行为
```

例如：

同样问“推荐岗位”，不同用户得到完全不同结果。

---

## 25.3 Reflective RAG

每次回答后记录：

```text
检索是否有用
用户是否采纳
是否需要更新知识
是否需要新增 Memory
是否需要调整检索策略
```

---

## 25.4 JobPal RAG Benchmark

构建自己的评估集：

```text
岗位推荐问题
JD 匹配问题
简历改写问题
面试准备问题
职业规划问题
权限安全问题
```

长期用于评估 Jojo Agent。

---

# 26. 参考论文与资料

## RAG 基础与综述

1. Retrieval-Augmented Generation for Large Language Models: A Survey, 2023/2024  
   https://arxiv.org/abs/2312.10997

2. A Survey on Retrieval-Augmented Text Generation for Large Language Models, 2024  
   https://arxiv.org/abs/2404.10981

3. A Comprehensive Survey of Retrieval-Augmented Generation, 2024  
   https://arxiv.org/abs/2410.12837

---

## Agentic RAG

4. Agentic Retrieval-Augmented Generation: A Survey on Agentic RAG, 2025/2026  
   https://arxiv.org/abs/2501.09136

5. Self-RAG: Learning to Retrieve, Generate, and Critique through Self-Reflection, ICLR 2024  
   https://arxiv.org/abs/2310.11511

6. Corrective Retrieval Augmented Generation, 2024  
   https://arxiv.org/abs/2401.15884

---

## 高级检索结构

7. RAPTOR: Recursive Abstractive Processing for Tree-Organized Retrieval, ICLR 2024  
   https://arxiv.org/abs/2401.18059

8. A Graph RAG Approach to Query-Focused Summarization, 2024  
   https://arxiv.org/abs/2404.16130

9. GraphRAG Documentation, Microsoft  
   https://microsoft.github.io/graphrag/

10. Retrieval-Augmented Generation with Graphs, 2025  
   https://arxiv.org/abs/2501.00309

---

## Query Expansion / Retrieval

11. Precise Zero-Shot Dense Retrieval without Relevance Labels / HyDE, ACL 2023  
   https://arxiv.org/abs/2212.10496

---

## RAG Evaluation

12. RAGAS: Automated Evaluation of Retrieval Augmented Generation, 2023/2024  
   https://arxiv.org/abs/2309.15217

13. Ragas Documentation  
   https://docs.ragas.io/

---

# 27. 关键结论

Jojo 的 RAG Knowledge Base Engine 应该服务于整个 Career Agent，而不是只服务聊天问答。

最推荐的技术路线是：

```text
V1:
Hybrid RAG
岗位 + 简历 + 求职知识

V2:
Agentic RAG
Query Rewrite + Retrieval Planning + Evidence Evaluation

V3:
Career Graph RAG
公司-岗位-技能-用户-任务图谱

V4:
Personalized Reflective RAG
根据用户行为持续优化检索和规划
```

JobPal 的差异化不在于“用了向量数据库”，而在于：

```text
Memory 理解用户
RAG 理解职业世界
Career State 理解当前进度
Planner 决定下一步
Tool Calling 真正执行
Reflection 持续复盘
```

RAG 是 Jojo 从“会聊天”变成“懂求职、懂用户、懂岗位、能给证据”的关键底座。

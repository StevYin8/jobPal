# Jojo 记忆机制技术说明

本文档说明 JobPal / Jojo 当前记忆系统的技术设计、数据模型、端到端流程、更新条件、检索策略、治理策略，以及 iOS / Web / Backend 的职责边界。

相关实现入口：

- Backend 记忆模型：[JobPal-backend/app/models/agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:22)
- Backend 记忆服务：[JobPal-backend/app/services/agent/memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:506)
- Memory API：[JobPal-backend/app/api/routes/agent_memory.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/agent_memory.py:99)
- Chat 接入：[JobPal-backend/app/api/routes/chat.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/chat.py)
- Web 事件采集：[JobPal-backend/app/web/jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:8915)
- iOS 事件采集：[JobPal-Ios/JobPal/Services/AIChatService.swift](/Users/stev/Projects/jobPal/JobPal-Ios/JobPal/Services/AIChatService.swift:642)
- iOS 收藏事件：[JobPal-Ios/JobPal/Services/SavedJobsService.swift](/Users/stev/Projects/jobPal/JobPal-Ios/JobPal/Services/SavedJobsService.swift:233)
- iOS 投递点击事件：[JobPal-Ios/JobPal/Services/JobListingService.swift](/Users/stev/Projects/jobPal/JobPal-Ios/JobPal/Services/JobListingService.swift:193)

## 1. 一句话架构

Jojo 的记忆系统不是“保存聊天记录”，而是一个后端权威的 agent memory pipeline：

```mermaid
flowchart TD
    A["iOS / Web / Backend 行为"] --> B["AgentMemoryEvent 原始事件"]
    B --> C["AgentMemoryEpisode 求职片段"]
    C --> D["MemoryExtractor 抽取候选记忆"]
    D --> E["MemoryPolicy 判断 active / candidate / block"]
    E --> F["AgentMemory 长期记忆 note"]
    F --> G["AgentMemoryLink 关系演化"]
    F --> H["Vector / Lexical / Graph Retrieval"]
    H --> I["plan_memory_context 给 Jojo 注入上下文"]
    I --> J["Jojo answer"]
    J --> K["citation trace 强化被真实使用的记忆"]
    F --> L["CareerPortrait 长期职业画像"]
    M["AgentMemoryJob 异步队列"] --> C
    M --> G
    M --> L
```

核心思想是：行为先变成证据，证据聚合成 episode，episode 和对话再抽取成 memory note，memory note 之间建立演化关系，检索时按预算注入上下文，回答后只强化真正被引用的记忆。

## 2. 记忆分层

Jojo 的记忆可以分为四层。

### 2.1 Working context：临时上下文

Working context 服务当前这轮对话或当前页面，不一定持久化。它可能包含当前 route、当前职位、当前用户问题、最近检索到的 memory，以及本轮回答前构建的 context plan。

它的作用是让 Jojo 当前回答更准确，但不代表系统会长期记住这些内容。

### 2.2 Event memory：原始行为证据

`AgentMemoryEvent` 是用户行为流水账，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:78)。

典型事件包括：

- 搜索职位：`job_search`
- 查看职位：`job_viewed`
- 收藏职位：`job_saved`
- 忽略 / 不感兴趣：`job_not_interested`
- 点击投递：`job_apply_clicked`
- 真实申请：`job_applied`
- 简历相关行为
- 面试相关行为
- 用户反馈
- Jojo 对话中明确表达的偏好或限制

Event 是证据，不是结论。一次搜索 “AI PM” 不等于长期记忆“用户永远只想做 AI PM”。

### 2.3 Episodic memory：求职片段

`AgentMemoryEpisode` 把同一个 session、同一天、同一条 job-search-thread 的行为聚合成一个求职片段，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:115)。

Episode 要回答：

- 用户这次目标是什么？
- 搜索条件是什么？
- 看过哪些职位？
- 收藏了哪些职位？
- 忽略了哪些职位？
- 负反馈原因是什么？
- 有没有投递或下一步意图？

例如：

> 用户本次集中搜索 AI Product Manager，地点偏向 San Francisco / remote；查看和收藏 AI agent/platform 方向职位；忽略 sales-heavy PM，因为职责不匹配；下一步可能需要比较收藏岗位和调整简历。

### 2.4 Semantic long-term memory：长期语义记忆

`AgentMemory` 是长期 memory note，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:22)。

长期记忆不是原始事件，而是被抽取、归纳、验证或用户明确表达后的结论。

例如：

- 用户偏好 AI 产品经理岗位。
- 用户近期重点看 remote / San Francisco 岗位。
- 用户不想看 sales-heavy PM。
- 用户正在从 exploration 阶段进入 active applying 阶段。

## 3. 核心数据模型

### 3.1 AgentMemoryEvent

用途：记录原始行为证据。

关键字段：

- `event_type`：行为类型。
- `subject_type` / `subject_id`：事件对象，例如 job / resume / interview。
- `session_id`：会话归属，用于 episode 聚合。
- `correlation_id`：跨系统关联。
- `payload_json`：职位快照、搜索条件、反馈原因等。
- `privacy_level`：隐私级别。
- `importance`：事件重要度。
- `embedding`：事件语义表示。
- `occurred_at`：事件发生时间。

### 3.2 AgentMemoryEpisode

用途：把多条 event 聚合成一个求职 episode。

关键字段：

- `event_ids`：episode 包含哪些原始事件。
- `subject_ids`：涉及哪些职位或对象。
- `signals_json`：聚合后的行为信号，例如搜索次数、查看职位、收藏职位、忽略原因。
- `summary`：episode summary。
- `title`：episode 标题。
- `status`：open / closed / archived。
- `importance` / `strength`：重要度和强度。
- `start_at` / `end_at`：episode 时间范围。

### 3.3 AgentMemory

用途：长期可检索、可编辑、可解释的 memory note。

关键字段：

- `memory_type`：profile / preference / goal / skill / task / explicit 等。
- `value`：记忆正文。
- `summary`：短摘要。
- `keywords` / `tags`：检索辅助。
- `confidence`：置信度。
- `importance`：重要性。
- `memory_strength`：强度，用于衰减和强化。
- `status`：active / candidate / archived / blocked。
- `source_refs`：来自哪些 event / episode / conversation。
- `metadata.contextual_description`：上下文解释。
- `embedding`：语义检索向量。

### 3.4 AgentMemoryLink

用途：记录 memory note 之间的关系，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:149)。

支持的关系类型：

- `supports`：新记忆支持旧记忆。
- `contradicts`：新旧记忆冲突。
- `updates`：新记忆更新旧记忆。
- `supersedes`：新记忆替代旧记忆。
- `caused_by`：某记忆由某事件或 episode 导致。
- `same_thread`：属于同一求职主题。

### 3.5 AgentMemoryJob

用途：异步处理高成本 AI 任务，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:171)。

典型任务：

- LLM episode refinement
- memory contextual description refinement
- LLM relation judge
- career portrait canonicalization
- vector reindex

队列支持 retry、backoff、dead-letter，避免搜索、点击、收藏这类高频接口同步等待 LLM。

### 3.6 AgentMemoryVectorIndex

用途：记忆检索索引，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:207)。

它为 memory note 提供独立索引。Postgres 环境可走 pgvector / ANN；否则走受限 JSON embedding scan。

### 3.7 AgentMemoryAuditLog

用途：记录用户确认、编辑、删除、系统晋升、系统衰减等操作，模型定义在 [agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:236)。

Audit log 支撑“为什么 Jojo 记住了这个”和治理追踪。

## 4. 事件采集流程

事件入口是 `POST /agent/memory/events`，payload 定义在 [agent_memory.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/agent_memory.py:99)，route 在 [agent_memory.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/agent_memory.py:207)。

事件采集流程：

1. iOS / Web / Backend 产生行为。
2. 客户端生成 `client_event_id`。
3. 请求携带 `session_id`、`subject_id`、`event_type`、`payload`。
4. Backend 做 event alias 规范化。
5. Backend 做敏感信息 redaction / block。
6. Backend 写入 `AgentMemoryEvent`。
7. Backend 将 event attach 到 episode。
8. Backend 根据事件类型触发候选记忆提取或异步 job。

幂等策略：

- 如果客户端传了 `client_event_id`，后端按该 ID 去重。
- 如果没有传，系统尽量不粗暴去重，因为重复行为本身可能是偏好证据。
- 重复搜索、重复查看、重复收藏应该进入 episode 聚合，而不是被完全吞掉。

Web 端事件采集入口在 [jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:8915)。  
iOS 通用事件采集入口在 [AIChatService.swift](/Users/stev/Projects/jobPal/JobPal-Ios/JobPal/Services/AIChatService.swift:642)。  
后端投递点击兜底在 [job.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/job.py:421)。

## 5. Episode 构建流程

Episode 的目标是把散点行为变成求职故事。

系统会按以下维度聚合：

- `session_id`
- day bucket
- job-search-thread
- subject 类型和 subject ID
- 行为序列
- 搜索条件和职位快照

Episode summary 应覆盖：

- 用户目标
- 搜索条件
- 看过职位
- 收藏职位
- 投递或投递点击
- 忽略职位
- 负反馈原因
- 下一步意图

当前实现允许 deterministic fallback，也支持通过 `AgentMemoryJob` 异步调用 LLM episode builder。这样行为接口不会被 LLM 调用拖慢。

## 6. 记忆抽取与晋升

记忆抽取逻辑来自事件和对话。

对话抽取入口在 [extract_memory_from_conversation](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:4311)。  
事件处理入口在 [record_event](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:897)。  
创建长期记忆入口在 [create_memory](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1788)。

晋升规则：

- 用户明确要求 Jojo 记住：直接 active。
- 用户明确表达限制或负偏好：通常 active 或高置信 candidate。
- 重复行为信号：candidate。
- 单次低价值行为：只保留 event / episode，不晋升。
- 敏感内容：block / redact。
- 与旧记忆冲突：创建 link，并可能 updates / supersedes 旧记忆。

典型例子：

| 输入 | 处理 |
| --- | --- |
| “记住，我只想看 AI PM” | active memory |
| 连续多次搜索 AI PM | candidate memory |
| 多次忽略 Sales PM，原因是“不想做销售” | negative preference |
| 单次查看某职位 | event evidence |
| 敏感身份、健康、家庭隐私 | block / redact |

## 7. 记忆关系与演化

新记忆创建后，系统会寻找相似旧记忆并建立 relation link。

第一阶段：启发式快速建 link。  
第二阶段：`AgentMemoryJob` 异步触发 LLM relation judge refinement。

LLM refinement 逻辑入口在 [_refine_memory_links_with_llm](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2862)。

关键点：

- LLM judge 不只是新增 link，也可以修正已有 heuristic link。
- link 会记录 `relation_type`、`reason`、`weight`、`judge_source`。
- 当新偏好明显替代旧偏好时，旧记忆会被降权、归档或 superseded。

例如：

旧记忆：用户想找纽约 onsite PM。  
新记忆：用户现在只看 remote AI PM。  
关系：`updates` 或 `supersedes`。  
检索时：新记忆优先，旧记忆作为历史背景或被省略。

## 8. 检索与上下文规划

Jojo 回答前不会把所有记忆都塞进 prompt，而是调用 `plan_memory_context`，入口在 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1328)。

检索流程：

1. Lexical matching：关键词、标签、正文匹配。
2. Vector retrieval：embedding / vector index 语义召回。
3. Graph expansion：沿着 memory link 找相关记忆。
4. Rerank：综合 intent、scope、importance、confidence、strength、recency、status。
5. Token budget packing：按预算选择注入上下文。

返回结果包含：

- `budget_tokens`
- `selected_reason`
- `warnings`
- `omitted_count`
- `next_page_cursor`
- active memories
- candidate memories
- working context

读接口默认不强化记忆，避免 UI 预览污染 use_count。

## 9. 回答后强化机制

记忆强化不再依赖泛词命中。

过去如果回答里出现 “AI”、“岗位”、“产品”，容易误强化一批相关记忆。现在系统更偏向 citation trace：

1. Jojo 回答时产生 hidden trace。
2. trace 包含 `used_memory_ids`、使用原因、answer span。
3. 后端只强化真正被引用的 memory。
4. 未被引用的候选记忆不强化。

相关入口在 [infer_memory_citation_trace](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1673)。

## 10. 衰减、过期与维护

维护入口在 [run_maintenance](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:3179)，异步任务处理入口在 [process_memory_jobs](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:3321)。

衰减策略接近 Ebbinghaus / heat model：

- 明确长期偏好：更稳定，不轻易衰减。
- 用户确认过的记忆：增强。
- 被 Jojo 真实引用过的记忆：增强。
- 推荐命中过的记忆：增强。
- 行为推断 candidate：快速过期。
- 长期未使用、低置信、低强度记忆：归档或过期。
- 被 supersede 的旧记忆：降权或归档。

维护任务还负责：

- deferred LLM episode builder
- deferred contextual description
- deferred relation judge
- career portrait consolidation
- vector index sync
- hard purge reference cleanup

## 11. Career Portrait

Career Portrait 是从 episodes 和 memory notes 生成的长期职业画像，入口在 [consolidate_career_portrait](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:3735)。

画像字段：

- `target_roles`
- `target_cities`
- `hard_constraints`
- `soft_preferences`
- `negative_constraints`
- `current_stage`
- `evidence_count`
- `source_refs`
- `last_verified_at`
- `material_hash`

画像不是单条记忆，而是长期汇总。系统会做 canonicalization，例如把 “AI PM / AI 产品经理 / Agent 产品经理” 合并成统一 role family，避免画像分裂。

## 12. iOS / Web / Backend 边界

长期权威记忆在 backend。

iOS 和 Web 的职责：

- 采集行为事件。
- 传 `client_event_id`。
- 传 `session_id`。
- 传 `job_snapshot`。
- 展示 memory center。
- 展示 active / candidate / archived。
- 支持用户确认、编辑、删除。

Backend 的职责：

- 统一 event schema。
- 统一隐私策略。
- 统一记忆抽取。
- 统一 memory evolution。
- 统一 retrieval。
- 统一 career portrait。
- 统一 audit / purge。

iOS 本地 memory manager 更适合保留 session cache / short-term cache，不再负责长期画像演化。

## 13. 用户可控记忆中心

记忆中心需要让用户知道：

- Jojo 记住了什么。
- 为什么记住。
- 来自哪些行为或对话。
- 当前状态是 active / candidate / archived。
- 是否被 Jojo 使用过。
- 用户能否确认、编辑、删除。

删除策略：

- 普通删除：soft delete / archive。
- 隐私删除：hard purge。
- hard purge 需要清理 memory、link、event、episode、audit、portrait 中的引用。

Hard purge 入口在 [purge_memory](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2056)。

## 14. 评估体系

Memory eval 不能修改真实记忆，因此 eval 检索默认不强化。

评估维度应该覆盖：

- 跨会话召回。
- 时间顺序理解。
- 偏好更新。
- 冲突处理。
- 隐私拦截。
- 推荐命中。
- 用户编辑后是否生效。
- 删除后不可召回。
- 同义 role canonicalization。
- 噪声事件抗干扰。

## 15. 最终心智模型

可以用这一组映射理解 Jojo memory：

| 概念 | 含义 |
| --- | --- |
| Event | 证据 |
| Episode | 求职故事 |
| Memory Note | 结论 |
| Memory Link | 结论之间的演化关系 |
| Career Portrait | 长期职业画像 |
| Retrieval Plan | 当前回答应该用哪些记忆 |
| Citation Trace | 回答实际用了哪些记忆 |
| Maintenance | 衰减、强化、清理、画像更新 |

Jojo 不是看到什么都记住，而是：

1. 先记录行为。
2. 再聚合上下文。
3. 再判断是否值得记。
4. 再建立演化关系。
5. 最后在回答时按预算、证据和当前任务选择性使用。




# Jojo 记忆系统流水线

`Event 证据 -> Episode 故事 -> Memory Note 结论 -> Link 演化关系 -> Portrait 长期画像 -> Retrieval 给 Jojo 使用`

**核心关系**

Event 是事实来源：用户搜索、查看、收藏、投递、简历、面试、反馈都会先写成事件。它回答“发生了什么”。

Episode 是把多个 Event 串成故事：同一 session、同一求职线程、同一天附近的行为会聚合成一个 episode。它回答“这段时间用户在做什么”。

Memory Note 是从 Event/Episode 中抽出的结论：比如“用户近期多次搜索 AI 产品经理”，“用户排除外包”，“用户目标城市偏北京/上海”。它回答“Jojo 应该记住什么”。

Link 是 Memory Note 之间的关系：比如新偏好支持旧偏好、更新旧偏好、与旧偏好冲突、替代旧偏好。它回答“记忆之间如何演化”。

Portrait 是长期画像：从 active notes 和 episodes 合并出稳定职业画像，例如目标岗位、目标城市、硬约束、软偏好、负向约束、当前求职阶段、证据强度。它回答“长期来看，这个用户是谁，正在找什么”。

**1. Event：证据层**

表是 `agent_memory_events`，字段包括 `event_type / subject_type / subject_id / session_id / correlation_id / payload / privacy_level / importance / episode_id`，见 [models/agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:78)。

入口是 `/agent/memory/events`，Web 和 iOS 都调用它，见 [agent_memory.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/agent_memory.py:206)。

后端实现是 `record_event()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:897)。它会做几件事：

1. `normalize_event()` 统一 iOS/Web/backend 事件格式。
2. 用 `client_event_id/idempotency_key` 做幂等，避免同一个客户端事件重复写。
3. 检查敏感内容，敏感事件会 redacted，不进入长期记忆。
4. 写入 `AgentMemoryEvent`。
5. 立刻尝试挂到 Episode。
6. 如果 `promote=True`，再尝试抽取 Memory Note。

Web 端事件统一由 `recordAgentMemoryEvent()` 发出，带 `client_event_id` 和 `session_id`，见 [jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:10273)。搜索、查看、投递分别在 [jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:17204)、[jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:17243)、[jobs.html](/Users/stev/Projects/jobPal/JobPal-backend/app/web/jobs.html:17301)。

iOS 也走同一接口，见 [AIChatService.swift](/Users/stev/Projects/jobPal/JobPal-Ios/JobPal/Services/AIChatService.swift:642)。

**2. Episode：故事层**

表是 `agent_memory_episodes`，保存 `episode_type / event_ids / subject_ids / signals_json / summary / status / start_at / end_at`，见 [models/agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:115)。

Event 写入后会调用 `_attach_event_to_episode()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:406)。

聚合规则是：

- 职位相关事件 -> `job_search_thread`
- 简历事件 -> `resume_work`
- 面试事件 -> `interview_pipeline`
- Jojo 对话 -> `jojo_conversation`
- 记忆反馈 -> `memory_governance`

查找 episode 时优先按 `session_id`，其次 `correlation_id`，再 fallback 到 6 小时内的 open episode。然后把事件累加进 `event_ids`、`subject_ids`、`signals_json`。

Episode summary 当前有两层：

- 同步 fallback：规则生成，包含用户目标、搜索条件、查看/收藏/申请/忽略、负反馈、下一步意图。
- 异步 LLM refine：如果开启外部 AI 且 `defer_external_ai=True`，会进 `agent_memory_jobs` 队列，后续用 LLM 重写 summary。

LLM episode builder 在 `_llm_episode_builder()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:797)。

**3. Memory Note：结论层**

Memory Note 存在 `agent_memories`，它不是原始行为，而是系统认为“有必要记住”的结论。

从 Event 抽取结论的入口是 `extract_memory_from_event()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1012)。

现在的规则大概是：

- 多次搜索同类 query，可能生成 `target_job.repeated_search_target`
- 多次筛选同一城市，可能生成 `preference.target_city_signal`
- 多次远程筛选，可能生成 `remote_preference_signal`
- 多次负反馈，例如外包、薪资低、不相关，生成负向偏好
- 多次收藏/点击投递/申请相似职位，生成正向岗位目标
- 简历上传/优化，生成 `resume_version`
- 面试安排/完成，生成 `interview_history`

但抽出来不等于直接保存。`persist_memory_decisions()` 会调用策略判断，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2309)。

策略是：

- `save`：用户明确表达、高置信、求职相关 -> active
- `candidate`：系统从行为推断、有价值但需要确认 -> candidate
- `block`：敏感、低置信、非求职范围 -> 不保存

创建 note 时，`create_memory()` 会调用 `_prepare_memory_payload()`，生成：

- `summary`
- `keywords`
- `tags`
- `scope`
- `memory_level`
- `lifecycle_state`
- `contextual_description`
- `applies_when / does_not_apply_when`
- embedding / vector index

用户编辑记忆后，会走 `_refresh_memory_semantics()` 重新刷新 contextual description 和 embedding，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2528)。

**4. Link：演化关系层**

Link 存在 `agent_memory_links`，只连接 Memory Note，不直接连接 Event，见 [models/agent.py](/Users/stev/Projects/jobPal/JobPal-backend/app/models/agent.py:149)。

每次新建或激活 Memory Note 后，都会调用 `_link_and_evolve_memory()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2737)。

流程是：

1. 找候选旧记忆：同 canonical field、共享 source event、最近的 active/candidate/superseded notes。
2. 用 embedding cosine + keyword overlap 算第一阶段召回分。
3. 进入关系判断：LLM 可用时用 `_llm_memory_relation_judge()`，否则 heuristic。
4. 写入 relation：`supports / contradicts / updates / supersedes / caused_by / same_thread`。
5. 如果是支持类关系，旧记忆会增强 strength、合并关键词。
6. 如果是冲突/更新/替代，会把 evolution history 写进旧记忆 metadata。

异步 LLM refine 会更新已有 heuristic link，不是只新增 link，见 `_refine_memory_links_with_llm()`： [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:2862)。

**5. Portrait：长期画像层**

Portrait 本质上也是一条 active Memory Note，`key=career_portrait`，只是它的 value 是结构化 JSON。

生成入口是 `consolidate_career_portrait()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:3735)。

它读取：

- active memory notes
- 最近 episodes

然后 `_build_career_portrait_payload()` 汇总出：

- `target_roles`
- `target_cities`
- `hard_constraints`
- `soft_preferences`
- `negative_constraints`
- `current_stage`
- `facts`
- `positive_signals / negative_signals`
- `evidence_count / evidence_strength`
- `field_evidence`
- `source_refs / source_event_ids`

实现见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:3833)。

Portrait 有 `portrait_material_hash`，如果输入材料没变，就不重复更新，避免画像 churn。LLM canonicalizer 会异步把 “AI PM / AI 产品经理 / Agent 产品经理” 这类同义 role 合并。

**6. Jojo 回答时怎么使用这些记忆**

Jojo 不是直接把所有记忆塞进 prompt。它走 `plan_memory_context()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1290)。

这个函数会组合三层上下文：

- working context：最近 events、open episodes、career portrait
- confirmed memories：检索出来的 active notes
- candidate memories：候选记忆，只作为弱提示

检索排序在 `_rank_memories()`，见 [memory_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_service.py:1087)。排序信号包括 intent type、scope、lexical、vector、confidence、importance、memory_strength、priority、是否 recently used。

同时它有 token budget、分页、warning，避免一次塞太多记忆。`/agent/memory/context` 和 `/agent/memory/sync` 默认 `reinforce=False`，只读不强化，见 [agent_memory.py](/Users/stev/Projects/jobPal/JobPal-backend/app/api/routes/agent_memory.py:273)。

**一句话总结**

Event 保留“证据”，Episode 把证据串成“故事”，Memory Note 从故事和证据里抽出“可使用的结论”，Link 记录结论之间如何互相支持/冲突/替代，Portrait 再把稳定结论和故事压缩成“长期职业画像”。Jojo 回答时不会盲目读取全部数据，而是按 intent、scope、token budget 和 graph link 检索最相关的部分。



![[JobPal Jojo Memory Flow.png]]
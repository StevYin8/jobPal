# JobPal Jojo AI 任务拆解流程与技术实现说明

版本：v1.0  
日期：2026-07-02  
范围：当前 JobPal AI 系统中的 Jojo Career Task Decomposition / Career Planning Engine

## 1. 一句话结论

当前 Jojo AI 的任务拆解不是一个孤立的待办列表，而是一个运行在 Jojo agent 编排层里的“求职任务图引擎”。它会读取用户记忆、职业档案、简历、岗位、投递、面试和工具结果，把“帮我找工作 / 下一步做什么 / 这个岗位值不值得投”拆成可追踪的阶段、任务节点、当前下一步、工具执行计划和重新规划策略。

这层实现不会直接替换现有的简历 AI 优化、生成简历、岗位搜索或页面搜索能力。它使用这些能力的输出作为状态信号，并在 Jojo agent 的回复中补充任务图、当前任务和下一步执行计划。

## 2. 当前业务流程

### 2.1 用户视角

用户可以用自然语言表达一个很大的目标，例如：

- “帮我找工作”
- “我现在下一步该干什么”
- “这几个岗位我该投哪些”
- “帮我优化简历，准备投 AI Agent 岗”
- “我有面试了，怎么准备”
- “这个 offer 接不接”

Jojo 会把这些请求统一映射到职业推进流程：

```mermaid
flowchart LR
    A["用户表达求职目标"] --> B["识别意图"]
    B --> C["读取记忆、档案、简历、岗位和投递状态"]
    C --> D["运行相关工具：岗位搜索、JD 解析、简历匹配、技能差距等"]
    D --> E["生成 Career State"]
    E --> F["构建求职任务图"]
    F --> G["选择当前最该做的一步"]
    G --> H["输出结构化卡片和建议行动"]
    H --> I["同步 agent_tasks 里的下一步任务"]
    I --> J["用户继续推进或状态变化后重新规划"]
```

### 2.2 标准求职业务阶段

当前任务拆解覆盖 11 个阶段：

| 阶段 | 业务目标 | 典型问题 |
| --- | --- | --- |
| Career Positioning | 确认用户背景、目标岗位、城市、薪资和约束 | “我到底投什么方向？” |
| Resume | 读取简历或职业档案，完成 ATS 诊断和目标岗位版本 | “简历能不能投？” |
| Skill | 从岗位/JD 中提取技能差距，排补强优先级 | “我缺什么？” |
| Portfolio | 盘点项目和作品集，准备可展示材料 | “我拿什么证明能力？” |
| Job Search | 制定搜索策略，生成候选岗位池 | “去哪里找、用什么关键词？” |
| Match | 解析 JD，计算简历-JD 匹配，排序岗位短名单 | “这个岗位值不值得投？” |
| Application | 准备材料、确认投递、记录投递 | “怎么投、投完怎么记？” |
| Follow-up | 检查投递进展，生成跟进策略 | “投了没回应怎么办？” |
| Interview | 按 JD 深挖、项目追问、STAR 行为题和模拟面试 | “面试怎么准备？” |
| Offer | 比较 offer、谈薪、记录最终选择 | “接不接、怎么谈？” |
| Reflection | 投递/面试/offer 后复盘，并触发重新规划 | “哪里出了问题，下次怎么改？” |

### 2.3 “帮我找工作”会被拆成什么

当用户说“帮我找工作”时，Jojo 不会直接跳到投递，而是根据当前资料完整度选择路径：

1. 如果没有确认目标岗位，先进入“确认主攻岗位方向”。
2. 如果没有可读取简历或职业档案，先进入“读取简历或职业档案”。
3. 如果目标和简历已具备，进入“生成目标岗位简历版本”。
4. 简历版本完成后，进入“制定岗位搜索策略”。
5. 有候选岗位后，进入“排序岗位短名单”。
6. 有目标 JD 后，进入“计算简历-JD 匹配”。
7. 匹配通过后，进入“准备投递材料”。
8. 真实投递、发送邮件、写日历、保存敏感长期记忆前，必须让用户确认。
9. 投递后进入跟进、面试准备、offer 分析和复盘。

## 3. 后端技术链路

### 3.1 入口与编排

当前任务拆解入口在 Jojo agent 的 orchestrator 中：

- `JobPal-backend/app/services/agent/orchestrator.py`
- `JobPal-backend/app/services/agent/career_planning_engine.py`
- `JobPal-backend/app/services/agent/response_composer.py`

运行顺序如下：

```mermaid
sequenceDiagram
    participant User as User
    participant Router as IntentRouter
    participant Context as AgentContextLoader
    participant Memory as MemoryService
    participant RAG as RAGService
    participant Tools as ToolService
    participant CPE as CareerPlanningEngine
    participant Composer as ResponseComposer
    participant DB as agent_tasks

    User->>Router: ChatRequest(message, scene_type)
    Router->>Context: required_context
    Context-->>Router: resumes/jobs/interviews/profile
    Router->>Memory: plan_memory_context
    Memory-->>Router: retrieved_memories
    Router->>RAG: retrieve_jobs / retrieve_knowledge
    RAG-->>Tools: evidence
    Router->>Tools: run_tools(intent, context, evidence)
    Tools-->>CPE: tool_results
    Router->>CPE: build(user, request, route, context, user_model, memories, evidence, tool_results)
    CPE->>CPE: understand_goal
    CPE->>CPE: derive_career_state
    CPE->>CPE: build_task_graph
    CPE->>CPE: select_current_task
    CPE->>CPE: build_execution_plan
    CPE->>DB: sync_next_action(best effort)
    CPE-->>Composer: career_plan
    Composer-->>User: structured_response + prompt context
```

### 3.2 触发条件

任务拆解由 `CareerPlanningEngine.should_plan(intent, request)` 判断是否启动。

会触发的 intent：

- `career_planning`
- `resume_diagnosis`
- `jd_matching`
- `interview_prep`
- `star_answer`
- `offer_analysis`
- `job_recommendation`
- `job_search`
- `task_followup`
- `memory_update`

其中 `memory_update` 只有在消息包含求职相关词时才触发，例如找工作、求职、职业、岗位、推荐、简历、投递、面试、offer、下一步、任务、规划。

### 3.3 意图路由

`IntentRouter` 目前是 rule-first 低延迟路由。与任务拆解相关的关键规则：

| 用户表达 | intent |
| --- | --- |
| “下一步 / 待办 / 任务 / 进度 / 卡在哪 / 继续推进” | `task_followup` |
| “offer / 录用 / 薪资包 / 总包 / 谈薪 / 接不接” | `offer_analysis` |
| “面试 / STAR / 行为题 / 追问” | `interview_prep` 或 `star_answer` |
| “匹配 / 适不适合 / JD / 这个岗位 / 值得投” | `jd_matching` |
| “简历 / 改写 / 优化 / 诊断” | `resume_diagnosis` |
| “规划 / 方向 / 职业 / 转 AI / 秋招方向 / 主攻 / 找工作 / 求职” | `career_planning` |
| “推荐岗位 / 找岗位 / 搜索 / 投哪些 / 有哪些岗位 / 投递哪些” | `job_recommendation` |

## 4. CareerPlanningEngine 的核心算法

### 4.1 build 主流程

`CareerPlanningEngine.build(...)` 当前产出完整的 `career_plan`：

```mermaid
flowchart TD
    A["understand_goal"] --> B["career_state"]
    B --> C["build_nodes"]
    C --> D["select_current_task"]
    D --> E["mark_current_task"]
    E --> F["phase_summary"]
    F --> G["edges"]
    G --> H["execution_plan"]
    H --> I["replan_summary"]
    I --> J["sync_next_action"]
    J --> K["return career_plan"]
```

最终返回字段：

| 字段 | 含义 |
| --- | --- |
| `version` | 当前任务图版本，现为 `career_task_graph_v1` |
| `goal` | 用户目标理解结果 |
| `career_state` | 从上下文和工具结果推导出的求职状态 |
| `task_graph` | 任务节点、边和阶段汇总 |
| `current_task` | 当前最该推进的一步 |
| `execution_plan` | 当前任务需要调用哪些工具、哪些需要确认 |
| `replan` | 重新规划信号和触发条件 |
| `persisted_task` | 同步到 `agent_tasks` 的结果 |
| `generated_at` | 生成时间 |

### 4.2 Goal 理解

`_understand_goal` 会从用户消息、上下文、用户画像和记忆中抽取：

| 字段 | 示例 |
| --- | --- |
| `raw_goal` | 用户原始消息 |
| `target_roles` | AI Agent 工程师、后端开发、LLM 应用工程师 |
| `target_cities` | 上海、杭州、北京、远程 |
| `constraints` | 远程偏好、负向偏好、行业限制 |
| `timeline` | 7 天、30 天、90 天、秋招等 |
| `missing_fields` | `target_role`、`target_city_or_remote` |
| `confidence` | 根据目标信息完整度估算 |
| `source` | `user_model+memory+message` |

### 4.3 Career State 推导

`_career_state` 是任务拆解最关键的中间层。它把多源上下文变成统一状态：

| 输入来源 | 进入状态的内容 |
| --- | --- |
| 结构化职业档案 | 技能、项目、经历、教育、所在地、工作年限 |
| 简历库 / 默认简历 | 是否有可读简历、简历来源、是否有文件但不可读 |
| 用户岗位表 | 收藏岗位、wishlist、已投递、interviewing、offered、accepted |
| 面试记录 | 当前是否有面试，面试优先级 |
| RAG evidence | 是否有岗位 JD 证据，候选岗位数量 |
| 工具结果 | JD 是否解析成功、匹配是否完成、技能差距、简历版本是否生成 |

核心状态字段包括：

- `career_stage`
- `progress`
- `target_role_confirmed`
- `resume_ready`
- `resume_source`
- `portfolio_ready`
- `job_pool_ready`
- `target_jd_ready`
- `match_ready`
- `applications`
- `interviews`
- `offers`
- `skill_gaps`
- `next_action`

### 4.4 Task Graph 节点结构

每个任务节点包含固定元数据和运行时状态。

| 字段 | 说明 |
| --- | --- |
| `task_id` | 稳定任务 ID，例如 `resume.targeted_version` |
| `parent_task_id` | 上游依赖任务 |
| `phase` | 所属业务阶段 |
| `planner` | 任务域，例如 `resume`、`match` |
| `task_type` | `decision`、`diagnosis`、`generation`、`tool_use` 等 |
| `title` | 面向用户的任务标题 |
| `description` | 任务说明 |
| `desired_outcome` | 任务完成后的目标结果 |
| `acceptance_criteria` | 验收标准 |
| `required_inputs` | 必要输入，例如 `resume_or_profile`、`target_jd` |
| `required_tools` | 所需工具，例如 `resume_optimizer`、`job_search` |
| `user_confirmation_required` | 是否强制用户确认 |
| `status` | `DONE`、`RUNNING`、`TODO`、`WAITING`、`BLOCKED` |
| `progress` | 状态映射后的数值进度 |
| `priority_score` | 当前优先级分数 |
| `blocked_reason` | 阻塞原因 |
| `missing_inputs` | 缺少的输入 |
| `memory_refs` | 预留的记忆引用 |
| `updated_at` | 计算时间 |

### 4.5 当前任务图节点

当前已实现 40+ 个求职任务节点：

| 阶段 | 任务节点 |
| --- | --- |
| Career Positioning | 分析用户背景、确认主攻岗位方向、确认城市/薪资/硬约束、设定薪资与职级目标 |
| Resume | 读取简历或职业档案、ATS 与关键词诊断、STAR 项目表达、生成目标岗位简历版本、中英文表达处理 |
| Skill | 提取技能差距、排技能补强优先级、设计补强项目、沉淀技能证据包 |
| Portfolio | 盘点作品集项目、打造 Agent/RAG 展示项目、整理 GitHub / Case Study |
| Job Search | 制定岗位搜索策略、搜索岗位池、筛出短名单、补公司信息 |
| Match | 解析目标 JD、计算简历-JD 匹配、排序岗位短名单、确认是否投递 |
| Application | 准备投递材料、投递或确认投递、记录投递状态、生成跟进提醒 |
| Follow-up | 检查投递进展、生成跟进邮件、启动下一批投递 |
| Interview | 深挖面试 JD、打磨项目讲述、准备 STAR 行为题、模拟面试、面试后复盘 |
| Offer | 比较 Offer、制定谈薪方案、记录最终选择 |
| Reflection | 复盘投递效果、复盘面试表现、更新 Jojo 记忆候选、重新规划任务图 |

## 5. 当前任务选择策略

`_select_current_task` 会用业务优先级选择一个“当前最该做的一步”。规则从高到低大致如下：

| 条件 | 当前任务 | 选择原因 |
| --- | --- | --- |
| 已有 offer | `offer.compare_options` | offer 决策时间敏感，优先比较和识别风险 |
| 当前 intent 是 offer 分析 | `offer.compare_options` | 用户正在问 offer |
| 已有面试 | `interview.jd_deep_dive` | 面试准备优先级最高 |
| 当前 intent 是面试准备或 STAR | `interview.project_drill` | 需要把项目打磨成可追问答案 |
| 没确认目标岗位 | `positioning.confirm_target_role` | 方向不清时不能盲目改简历或投递 |
| 没有可读简历/职业档案 | `resume.collect_source` | 缺少基础材料，匹配会失真 |
| 当前 intent 是简历诊断 | `resume.targeted_version` | 先产出目标岗位简历版本 |
| 简历改写已成功 | `job_search.query_strategy` | 简历版本已具备，进入岗位搜索 |
| 当前 intent 是 JD 匹配 | `match.resume_jd_score` 或 `application.prepare_materials` | 先匹配，匹配完成后准备材料 |
| 当前 intent 是岗位搜索/推荐 | `job_search.source_scan` 或 `match.rank_shortlist` | 有岗位池则排序，无岗位池则搜索 |
| 已投递但无面试 | `followup.status_review` | 检查沉默、拒信和下一批策略 |
| 已有收藏/wishlist/tracked jobs | `match.rank_shortlist` | 先排序和判断投递优先级 |
| 兜底 | `resume.targeted_version` | 目标和简历具备时，先对齐目标岗位 |

## 6. 工具调用与权限边界

任务拆解本身不会直接替代工具，它为当前任务生成 `execution_plan`，告诉 Jojo 该使用哪些工具，以及是否需要确认。

### 6.1 可自动执行的工具/能力

这些能力可以在不额外确认的情况下用于分析和生成草稿：

| 工具 | 用途 |
| --- | --- |
| `memory_reader` | 读取 Jojo 记忆和职业画像 |
| `resume_parser` | 解析简历或职业档案 |
| `jd_parser` | 解析 JD |
| `job_search` | 搜索岗位候选池 |
| `company_search` | 补公司和岗位背景 |
| `match_engine` | 岗位短名单排序 |
| `resume_jd_matcher` | 简历-JD 匹配 |
| `skill_gap_analyzer` | 技能差距分析 |
| `resume_optimizer` | 生成简历修改建议或草稿 |
| `interview_generator` | 生成面试问题和准备计划 |
| `star_answer_generator` | 生成 STAR 行为题答案草稿 |
| `offer_analyzer` | offer 维度分析 |
| `reflection_writer` | 生成复盘草稿 |
| `career_planning_engine` | 重新计算任务图 |

### 6.2 必须用户确认的动作

这些动作会被标记为 `confirm_before_execute`：

| 工具/动作 | 必须确认的原因 |
| --- | --- |
| `application_tracker` | 涉及真实投递或投递状态写入 |
| `email_draft` | 可能用于发送邮件或站内信，发送前必须确认 |
| `calendar_reminder` | 涉及外部日历写入 |
| `memory_writer` | 涉及长期记忆，尤其是偏好、失败模式、offer 决策等敏感信息 |

`execution_plan.autonomy_boundary` 当前明确区分：

- 可以无需确认：读取记忆和职业档案、解析简历/JD、计算匹配度、生成草稿/计划/提醒建议。
- 必须确认：真实投递、发送邮件或站内信、写入外部日历、保存新的长期敏感记忆。

## 7. 状态持久化

当前任务拆解会把“当前下一步”同步到已有的 `agent_tasks` 表，不需要新的数据库迁移。

实现策略：

- 固定任务 ID：`jojo_career_next_action_u{user.id}`
- `task_type`：`career_next_action`
- `source`：`jojo_career_planning_engine`
- `metadata_json` 保存完整 `goal`、`career_state`、`current_task`、`execution_plan`、`replan`、`task_graph`
- 根据 `priority_score` 映射 `high / medium / low`
- 高优先级默认 1 天到期，其他默认 3 天到期
- 同步失败时只记录 `sync_failed`，不会中断 Jojo 回复
- 如果用户已把同一个任务标记为 `done` 或 `archived`，引擎不会重新打开同一任务

这保证了两个目标：

1. Jojo 能记住“现在卡在哪一步”。
2. 不会因为任务拆解失败影响正常对话、简历优化、岗位搜索等现有功能。

## 8. 前端/响应输出

`ResponseComposer.compose(...)` 会把 `career_plan` 转成结构化卡片：

```json
{
  "type": "career_task_graph",
  "title": "Jojo 求职任务拆解",
  "data": {
    "career_stage": "Resume",
    "progress": 0.32,
    "current_task": {},
    "phase_summary": [],
    "execution_plan": {},
    "replan": {}
  }
}
```

同时，LLM prompt context 中会追加 `Career Planning Engine` 区块，约束模型围绕当前任务回答，而不是把完整任务图全部倒给用户。

这意味着用户最终看到的不是“系统内部图谱”，而是：

- 当前处于哪个求职阶段
- 现在最该做哪一步
- 为什么是这一步
- 这一步需要哪些输入
- Jojo 可以自动做什么
- 哪些动作必须先问用户

## 9. 与现有功能的关系

任务拆解层和已有能力的边界如下：

| 已有能力 | 任务拆解如何使用 | 是否改变原功能 |
| --- | --- | --- |
| 简历 AI 优化 | 作为 `resume_optimizer` 工具结果和下一步建议来源 | 不改变 |
| 生成简历 | 作为 Resume 阶段的可执行任务或输出结果 | 不改变 |
| 页面/岗位搜索 | 作为 `job_search`、RAG evidence 和岗位池来源 | 不改变 |
| JD 解析 | 作为 Match 阶段工具结果 | 不改变 |
| 简历-JD 匹配 | 作为 `match_ready` 和投递决策输入 | 不改变 |
| 记忆系统 | 作为目标、偏好、负向偏好和复盘的上下文 | 增强使用 |
| agent_tasks | 只写入一个 Jojo career next action | 复用已有表 |

因此，当前任务拆解属于 Jojo AI 的编排与状态层，不是简历模块、岗位搜索模块或页面搜索模块的替代实现。

## 10. 重新规划与复盘

`_replan_summary` 会在以下信号出现时建议重新规划：

| 观测信号 | 含义 |
| --- | --- |
| `applications_detected` | 已有投递记录 |
| `interviews_detected` | 已有面试记录 |
| `offers_detected` | 已有 offer |
| `jd_match_completed` | 简历-JD 匹配完成 |
| `current_task_blocked` | 当前任务缺输入或被阻塞 |

当前预设的 replan triggers：

- `target_role_changed`
- `resume_updated`
- `job_saved_or_rejected`
- `job_applied`
- `interview_scheduled`
- `interview_completed`
- `offer_received`
- `negative_feedback_received`

重新规划策略是：任何求职状态事件进入 memory event 后，重新计算 Career State，并 patch 当前任务图。

## 11. 测试覆盖

当前已有单元测试覆盖关键行为：

| 测试重点 | 覆盖内容 |
| --- | --- |
| 触发判断 | `memory_update` 只有求职相关时才启动任务拆解 |
| 任务图生成 | 能从职业档案 fallback 生成完整任务图并同步下一步 |
| 缺简历阻塞 | 没有简历/档案时阻塞在 `resume.collect_source` |
| JD evidence | 检索到岗位 JD 时可进入 JD 匹配 |
| 面试优先级 | 有面试记录时切到面试准备 |
| 用户完成保护 | 用户已完成/归档同一任务时不重新打开 |
| 持久化失败 | `agent_tasks` 同步失败不影响 Jojo 回复 |
| 推荐任务隔离 | `jojo_career_planning_engine` 来源的任务不阻塞推荐服务 |

相关测试文件：

- `JobPal-backend/tests/unit/test_career_planning_engine.py`
- `JobPal-backend/tests/unit/test_agentic_rag.py`

## 12. 当前设计的优势

1. 与现有能力解耦：任务拆解是 agent 编排层，不侵入简历优化、岗位搜索等核心功能。
2. 具备长期状态：通过 `agent_tasks` 和 `career_state` 记录当前卡点。
3. 具备权限边界：分析和草稿可以自动化，外部动作必须确认。
4. 具备复盘闭环：投递、面试、offer 后能触发重新规划。
5. 具备可解释性：每个当前任务都有选择原因、缺失输入和验收标准。
6. 具备降级能力：即使持久化失败，也能继续回答用户。

## 13. 目前还可以继续优化的方向

当前实现已经超过 MVP，但还有几个后续可增强点：

| 方向 | 建议 |
| --- | --- |
| 多任务并行 | 现在持久化的是一个 deterministic next action，后续可扩展为一组并行任务 |
| 任务图 patch | 当前每次重算任务图，后续可记录 diff 和变化原因 |
| 前端可视化 | `career_task_graph` 已有结构化数据，后续可做阶段进度条、阻塞提示和任务详情 |
| 工具执行编排 | 当前生成 execution plan，后续可接入真正的 tool chain executor |
| 评估系统 | 接入推荐采纳率、简历版本使用率、投递转化率、面试命中率 |
| 权限策略 UI | 把 `confirm_before_execute` 显示成用户可配置的自动化权限 |
| RAG 增强 | 接入更完整的公司库、岗位库、面经、校招时间线和行业知识 |
| 复盘沉淀 | 把失败模式、面试反馈和 offer 偏好更系统地进入 memory candidate |

## 14. 关键代码索引

| 模块 | 文件 |
| --- | --- |
| 任务拆解核心 | `JobPal-backend/app/services/agent/career_planning_engine.py` |
| Agent 编排入口 | `JobPal-backend/app/services/agent/orchestrator.py` |
| 意图路由 | `JobPal-backend/app/services/agent/intent_router.py` |
| 高层执行计划 | `JobPal-backend/app/services/agent/planner.py` |
| 工具执行 | `JobPal-backend/app/services/agent/tool_service.py` |
| 结构化响应 | `JobPal-backend/app/services/agent/response_composer.py` |
| 简历/职业档案 fallback | `JobPal-backend/app/services/agent/utils.py` |
| 任务拆解测试 | `JobPal-backend/tests/unit/test_career_planning_engine.py` |
| Agentic RAG 测试 | `JobPal-backend/tests/unit/test_agentic_rag.py` |


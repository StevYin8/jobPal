# JobPal Jojo AI Agent Architecture Design v2.0

**模块主题：Career Planning Engine（Hierarchical Planning）+ Tool Calling + Career State + RAG + Reflection**  
**适用对象：产品、后端、前端、算法、LLM Agent 工程、Codex 实现**  
**版本：v2.0**  
**日期：2026-07-02**  
**作者：JobPal Product / AI Architecture Draft**

---

## 0. 文档定位

这份文档不是普通功能 PRD，而是 JobPal 未来 Jojo AI Agent 的完整技术蓝图。它聚焦第二个核心模块：**职业任务拆解（Career Planning Engine / Hierarchical Planning）**，同时把任务拆解必须依赖的 Tool Calling、Career State、RAG、Reflection、Workflow、评估与安全全部纳入设计。

本文档可以用于三件事：

1. 给 Codex / 工程师直接拆开发任务。
2. 给产品和设计确认 Jojo Agent 的核心体验。
3. 作为后续论文、专利、博士研究方向的系统设计基础。

---

## 1. 核心结论

### 1.1 Jojo 不是聊天机器人，而是 Career Agent

普通 AI 的能力是回答：

> “我想找 AI Agent Engineer 工作。”

它会给出一些建议，然后结束。

Jojo 的目标不是回答一次问题，而是持续推进用户完成职业目标：

```text
理解用户背景
  ↓
识别职业目标
  ↓
拆成长期 / 中期 / 短期任务
  ↓
调用工具执行
  ↓
跟踪进度
  ↓
复盘结果
  ↓
更新计划
  ↓
持续推进下一步
```

因此 Jojo 的核心公式应是：

```text
Jojo Agent = Memory + Career Planning Engine + Tool Calling + Career State + RAG + Reflection + Evaluation + Permission
```

其中：

- **Memory**：知道用户是谁。
- **Career Planning Engine**：知道用户要去哪里，下一步做什么。
- **Tool Calling**：真正执行任务。
- **Career State**：知道用户当前做到哪一步。
- **RAG**：提供可靠岗位、公司、简历、面经、技能知识。
- **Reflection**：根据执行结果复盘并重新规划。
- **Evaluation**：判断 Jojo 是否真的帮到了用户。
- **Permission**：控制哪些动作能自动做，哪些必须用户确认。

---

## 2. 关于“先做 Tool Calling 还是先做 Career Planning Engine？”

### 2.1 结论

**不需要等 Tool Calling 全部完成后再做 Career Planning Engine。**

但是，在实现 Career Planning Engine 之前，必须先实现一个很薄的 **Tool Contract Layer（工具契约层）**。

推荐顺序：

```text
Step 0：定义 ToolSpec / Tool Registry / ToolResult 标准
  ↓
Step 1：用 Mock Tools 实现 Career Planning Engine
  ↓
Step 2：接入 3-5 个真实核心工具
  ↓
Step 3：Planner + Tool Calling + State + Reflection 闭环
  ↓
Step 4：逐步扩展更多工具
```

换句话说：

- 不要先做一堆真实工具，再回头做 Planner。
- 也不要完全没有工具概念就做 Planner。
- 正确做法是：**先定义工具协议，再让 Planner 面向工具协议生成计划。**

### 2.2 为什么不能完全先做 Planner？

如果没有工具契约，Planner 很容易变成一个“Todo List 生成器”：

```json
{
  "todo": ["修改简历", "搜索岗位", "准备面试"]
}
```

这看起来像 Agent，但实际上无法执行。

真正的 Planner 输出应该是：

```json
{
  "next_action": {
    "action_type": "USE_TOOL",
    "tool_name": "resume_parser",
    "input": {
      "resume_id": "res_123"
    },
    "expected_output": "resume_analysis_report"
  }
}
```

也就是说，Planner 从第一天起就应该知道：

- 有哪些工具可用。
- 每个工具能做什么。
- 输入是什么。
- 输出是什么。
- 哪些工具有副作用。
- 哪些工具需要用户确认。

### 2.3 为什么不能完全先做 Tool Calling？

如果只先做工具，Jojo 会变成工具箱，而不是 Agent。

例如你有：

- Resume Parser
- JD Parser
- Job Search
- Match Engine
- Interview Generator

但没有 Planner，用户说：

> “我想转 AI Agent 工程师。”

系统不知道：

- 先分析简历还是先搜岗位？
- 用户现在是不是应该先补项目？
- 这个目标是长期目标还是本轮任务？
- 哪些任务可以并行？
- 哪些结果应该沉淀进状态？

所以，Tool Calling 本身不等于 Agent。真正的 Agent 需要：

```text
Planner 决定做什么
Tool Calling 负责怎么做
State 记录做到哪
Reflection 判断做得如何
```

### 2.4 最推荐的 P0 顺序

P0 不应该是“大而全”的工具系统，而应该是最小闭环：

```text
P0-1：ToolSpec 标准
P0-2：Tool Registry
P0-3：Mock Tool Executor
P0-4：Career State
P0-5：Career Task Graph
P0-6：Hierarchical Planner
P0-7：接入真实 Resume Parser / JD Parser / Job Search / Match Engine
P0-8：Reflection Lite
```

---

## 3. 产品目标

### 3.1 用户目标

让用户从模糊职业目标出发，获得一条可执行、可跟踪、可调整的职业成长路径。

例如用户说：

> “我想找大模型应用工程师或者 AI Agent 工程师。”

Jojo 应该输出并维护：

```text
长期目标：拿到 AI Agent Engineer / LLM Application Engineer Offer
  ↓
一级任务：职业定位 / 简历 / 项目 / 技能 / 岗位 / 投递 / 面试 / Offer
  ↓
二级任务：补 Agent 项目、优化 RAG 经验、搜索岗位、定制简历、准备面试题
  ↓
今日行动：上传简历，Jojo 先做 AI 岗位匹配诊断
```

### 3.2 业务目标

Career Planning Engine 要服务 JobPal 的核心商业价值：

1. 提高用户留存：用户每天回来查看下一步任务。
2. 提高岗位匹配质量：推荐不是泛推荐，而是基于职业阶段和技能差距。
3. 提高简历转化率：根据目标岗位拆解简历优化任务。
4. 形成 Jojo 差异化：从“AI 问答”升级为“职业成长 Agent”。
5. 积累职业图谱数据：形成 JobPal 长期技术壁垒。

### 3.3 技术目标

1. 支持 Hierarchical Planning：目标 → 阶段 → 子任务 → 工具动作。
2. 支持 Career Task Graph：每个用户有持续演化的职业任务图。
3. 支持 Dynamic Replanning：根据新简历、新岗位、新面试结果重规划。
4. 支持 Tool-aware Planning：Planner 输出可执行工具调用。
5. 支持 State-aware Planning：Planner 根据用户当前阶段给下一步。
6. 支持 Explainable Planning：每个任务都能解释为什么生成。
7. 支持 User Editable：用户可以编辑、删除、调整任务。

---

## 4. 非目标

V2 不追求以下能力：

1. 不做完全自动投递。投递属于高影响动作，必须用户确认。
2. 不做完全自主浏览和操作第三方招聘网站账号。
3. 不做黑盒式“模型自己随便规划”。所有 Planner 输出必须结构化、可审计。
4. 不做一上来就多 Agent 全自动协作。先做单 Planner + 专项工具。
5. 不做没有来源依据的市场趋势判断。涉及岗位、公司、薪资、招聘时间等信息必须通过 RAG 或实时数据源。

---

## 5. 用户故事

### 5.1 初次求职用户

作为一个应届生，我希望 Jojo 能根据我的背景告诉我适合投哪些岗位，并把准备工作拆成任务，而不是只给泛泛建议。

验收标准：

- 用户输入职业目标后，Jojo 生成职业任务图。
- Jojo 能明确告诉用户当前第一步是什么。
- Jojo 能解释为什么优先做这一步。

### 5.2 转方向用户

作为一个 Java 后端开发者，我希望 Jojo 能帮我转向 LLM Agent 工程师，并告诉我需要补哪些项目、技能和简历表达。

验收标准：

- Jojo 识别已有技能：Java、后端、系统设计、Docker、K8s 等。
- Jojo 识别目标技能差距：RAG、Agent Framework、Prompt、MCP、向量数据库等。
- Jojo 将差距转化为可执行任务。

### 5.3 已经投递中的用户

作为一个已经投递多个岗位的用户，我希望 Jojo 能知道我现在处于投递期，并提醒我应该跟进哪些岗位、准备哪些面试。

验收标准：

- Jojo 从 Career State 读取投递数量、面试数量、待办任务。
- Jojo 根据当前状态生成下一步行动。
- Jojo 不重复让用户做已经完成的事情。

### 5.4 面试失败用户

作为一个面试失败的用户，我希望 Jojo 能帮我复盘失败原因，并调整下一步计划。

验收标准：

- Jojo 生成 Interview Reflection。
- Jojo 更新 Skill Gap。
- Jojo 修改 Career Task Graph。
- Jojo 给出新的短期行动。

---

## 6. 核心概念定义

### 6.1 Memory

记录用户稳定画像、偏好、经历、目标、限制条件。Memory 回答：

> 用户是谁？

### 6.2 Career State

记录用户当前求职进度。Career State 回答：

> 用户现在做到哪一步？

### 6.3 Career Task Graph

记录用户的职业任务树 / DAG。Task Graph 回答：

> 用户要完成哪些任务？任务之间有什么依赖？

### 6.4 Career Planning Engine

根据用户目标、Memory、Career State、Task Graph 和工具能力，生成或更新任务图。Planner 回答：

> 下一步应该做什么？为什么？

### 6.5 Execution Planner

把任务转化为工具调用或用户动作。Execution Planner 回答：

> 这一步具体怎么执行？调用哪个工具？

### 6.6 Tool Calling

通过结构化接口调用内部工具、外部 API、RAG 检索、文件解析、数据库操作等能力。Tool Calling 回答：

> 如何真正完成动作？

### 6.7 Reflection

根据任务执行结果、用户反馈、岗位反馈、面试反馈进行复盘，并更新 Memory / State / Task Graph。Reflection 回答：

> 结果说明了什么？下一步要不要调整？

---

## 7. 总体架构

```text
┌────────────────────────────────────────────────────────────┐
│                         User                               │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│                    Jojo Conversation Layer                 │
│  - intent understanding                                     │
│  - response generation                                      │
│  - clarification                                            │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│                    Context Builder                         │
│  - Memory Pack                                              │
│  - Career State Pack                                        │
│  - Task Graph Pack                                          │
│  - Tool Capability Pack                                     │
│  - RAG Context Pack                                         │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│              Career Planning Engine（CPE）                  │
│  - Goal Parser                                              │
│  - Hierarchical Planner                                     │
│  - Task Graph Generator                                     │
│  - Next Best Action Selector                                │
│  - Replanner                                                │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│                 Execution Planner                          │
│  - action selection                                         │
│  - tool selection                                           │
│  - input construction                                       │
│  - permission check                                         │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│                  Tool Orchestrator                         │
│  - Resume Parser                                            │
│  - JD Parser                                                │
│  - Job Search                                               │
│  - Match Engine                                             │
│  - RAG Search                                               │
│  - Interview Generator                                      │
│  - Calendar Reminder                                        │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│                 Reflection Engine                          │
│  - success / failure analysis                               │
│  - skill gap update                                         │
│  - state update                                             │
│  - memory proposal                                          │
│  - replanning trigger                                       │
└───────────────────────────┬────────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────────┐
│             Memory / Career State / Task Graph Store        │
└────────────────────────────────────────────────────────────┘
```

---

## 8. 模块边界

### 8.1 Conversation Layer

负责自然语言交互，不负责做最终规划决策。

输入：用户消息。  
输出：用户可读回复、必要澄清问题、Planner 调用请求。

### 8.2 Context Builder

负责将所有上下文打包给 Planner。

包括：

- 用户长期记忆
- 短期记忆
- 当前 Career State
- 进行中的 Task Graph
- 可用工具列表
- RAG 检索结果
- 最近用户行为事件

### 8.3 Career Planning Engine

负责高层职业规划。

不直接调用工具，只输出结构化计划。

### 8.4 Execution Planner

负责把计划转成可执行动作。

例如：

- 调用工具
- 请求用户上传文件
- 创建任务
- 更新状态
- 输出解释

### 8.5 Tool Orchestrator

负责实际工具调用。

必须有：

- 权限检查
- 超时控制
- 重试
- 日志
- 错误码
- 工具结果标准化

### 8.6 Reflection Engine

负责对执行结果进行解释和沉淀。

它不能直接覆盖用户长期记忆，必须生成 memory proposal，由 Memory Engine 决定是否写入。

---

## 9. Career Planning Engine 详细设计

### 9.1 CPE 输入

```json
{
  "user_id": "u_123",
  "user_message": "我想找 AI Agent 工程师工作",
  "memory_pack": {
    "career_goal": "LLM Application Engineer",
    "skills": ["Java", "Spring Boot", "Docker", "Kubernetes", "RAG basic"],
    "preferences": ["偏好工程落地", "希望转大模型应用方向"],
    "constraints": ["不想做人类实验", "倾向工程岗位"]
  },
  "career_state": {
    "stage": "POSITIONING",
    "resume_ready": false,
    "portfolio_ready": false,
    "applications": 0,
    "interviews": 0
  },
  "task_graph_summary": {
    "active_tasks": [],
    "blocked_tasks": [],
    "completed_tasks": []
  },
  "tool_capabilities": [
    "resume_parser",
    "jd_parser",
    "job_search",
    "match_engine",
    "rag_search"
  ],
  "rag_context": []
}
```

### 9.2 CPE 输出

Planner 不应该输出自然语言长文，而应输出结构化 JSON。

```json
{
  "planning_mode": "CREATE_NEW_GRAPH",
  "career_goal": {
    "title": "AI Agent Engineer",
    "confidence": 0.87,
    "time_horizon": "3-6 months"
  },
  "task_graph_patch": {
    "create_nodes": [
      {
        "node_id": "task_resume_001",
        "parent_id": "goal_001",
        "task_type": "RESUME_ANALYSIS",
        "title": "分析当前简历与 AI Agent 岗位的匹配度",
        "priority": "HIGH",
        "status": "TODO",
        "reason": "用户目标岗位明确，但系统尚未获得可用于匹配的简历结构化信息",
        "required_action": {
          "action_type": "ASK_USER",
          "instruction": "请上传当前简历"
        }
      }
    ],
    "update_nodes": [],
    "delete_nodes": []
  },
  "next_best_action": {
    "action_type": "ASK_USER",
    "title": "上传当前简历",
    "reason": "简历是职业定位、技能差距分析和岗位匹配的基础输入"
  },
  "user_explanation": "我会先帮你判断你当前背景与 AI Agent 工程师岗位的差距，因此第一步需要你的简历。"
}
```

### 9.3 Planning Mode

CPE 支持以下模式：

| 模式 | 说明 |
|---|---|
| CREATE_NEW_GRAPH | 用户首次提出清晰职业目标，创建新任务图 |
| UPDATE_EXISTING_GRAPH | 已有任务图，根据新信息更新 |
| SELECT_NEXT_ACTION | 不创建新任务，只选择下一步 |
| REPLAN_AFTER_FEEDBACK | 根据失败、拒信、面试反馈重规划 |
| CLARIFY_GOAL | 目标不清晰，先提问 |
| PAUSE_PLAN | 用户暂停求职计划 |

### 9.4 Planner 的基本判断流程

```text
1. 是否存在明确职业目标？
   ├── 否：进入 CLARIFY_GOAL
   └── 是：继续

2. 是否已有 Career Task Graph？
   ├── 否：CREATE_NEW_GRAPH
   └── 是：继续

3. 用户消息是否引入新事实？
   ├── 是：UPDATE_EXISTING_GRAPH
   └── 否：继续

4. 是否存在失败/反馈事件？
   ├── 是：REPLAN_AFTER_FEEDBACK
   └── 否：SELECT_NEXT_ACTION

5. 是否有工具可执行下一步？
   ├── 有：输出 USE_TOOL
   └── 无：输出 ASK_USER / CREATE_TASK
```

---

## 10. Hierarchical Planning：职业任务层级

### 10.1 一级任务层

JobPal 默认支持 8 个职业阶段：

```text
POSITIONING     职业定位
PROFILE         背景画像
RESUME          简历准备
SKILL           技能补强
PORTFOLIO       项目/作品集
JOB_SEARCH      岗位搜索
APPLICATION     投递推进
INTERVIEW       面试准备
OFFER           Offer 决策
GROWTH          长期成长
```

### 10.2 二级任务层

#### POSITIONING

```text
确定目标岗位
确定城市/国家
确定行业方向
确定薪资范围
确定求职时间线
确定风险偏好
```

#### RESUME

```text
解析简历
ATS 检查
目标岗位匹配分析
项目经历改写
技能关键词补齐
英文简历生成
岗位定制简历
```

#### SKILL

```text
技能图谱构建
技能差距分析
学习路径生成
项目补强建议
周计划生成
```

#### PORTFOLIO

```text
GitHub 项目整理
Demo 页面设计
项目 README 优化
技术博客生成
作品集网站规划
```

#### JOB_SEARCH

```text
岗位搜索
JD 解析
岗位聚类
匹配度计算
岗位收藏
岗位提醒
公司画像分析
```

#### APPLICATION

```text
投递清单生成
定制简历生成
投递记录
状态跟踪
Follow-up 提醒
内推话术生成
```

#### INTERVIEW

```text
面试题生成
项目追问准备
行为面试准备
Mock Interview
面试复盘
```

#### OFFER

```text
Offer 信息整理
薪资比较
城市成本比较
职业成长比较
谈薪话术生成
入职风险评估
```

### 10.3 三级动作层

三级动作是可执行的 action：

```text
ASK_USER
USE_TOOL
CREATE_TASK
UPDATE_STATE
WRITE_MEMORY_PROPOSAL
RETRIEVE_RAG
GENERATE_RESPONSE
WAIT_FOR_USER
REQUEST_APPROVAL
SCHEDULE_REMINDER
```

---

## 11. Career Task Graph 设计

### 11.1 为什么是 Graph，而不是 Todo List

Todo List 的问题：

- 无法表达依赖关系。
- 无法表达并行任务。
- 无法表达长期目标。
- 无法基于状态重规划。
- 难以解释为什么现在做这个任务。

Career Task Graph 的优势：

- 支持目标 → 阶段 → 子任务。
- 支持任务依赖。
- 支持任务复用。
- 支持状态流转。
- 支持图可视化。
- 支持动态重规划。

### 11.2 Graph 结构

```mermaid
graph TD
  G[找到 AI Agent Engineer 工作]
  G --> P[职业定位]
  G --> R[简历准备]
  G --> S[技能补强]
  G --> PF[作品集]
  G --> J[岗位搜索]
  G --> A[投递推进]
  G --> I[面试准备]
  G --> O[Offer 决策]

  R --> R1[解析简历]
  R --> R2[ATS 检查]
  R --> R3[项目经历改写]

  S --> S1[RAG 能力]
  S --> S2[Agent Framework]
  S --> S3[向量数据库]

  J --> J1[搜索岗位]
  J --> J2[JD 解析]
  J --> J3[匹配度计算]

  A --> A1[定制简历]
  A --> A2[投递记录]
  A --> A3[Follow-up]
```

### 11.3 Task Node Schema

```json
{
  "id": "task_001",
  "user_id": "u_123",
  "goal_id": "goal_001",
  "parent_id": "task_parent",
  "task_type": "RESUME_ANALYSIS",
  "title": "分析简历与 AI Agent 岗位的匹配度",
  "description": "通过简历解析和岗位关键词对齐，判断当前简历是否适合 AI Agent 工程师岗位。",
  "status": "TODO",
  "priority": "HIGH",
  "progress": 0.0,
  "deadline": "2026-07-09",
  "dependencies": [],
  "required_tools": ["resume_parser", "match_engine"],
  "memory_refs": ["mem_goal_001", "mem_skill_003"],
  "state_refs": ["career_state_001"],
  "reason": "用户目标岗位明确，但缺少简历结构化分析。",
  "created_by": "planner",
  "created_at": "2026-07-02T10:00:00Z",
  "updated_at": "2026-07-02T10:00:00Z"
}
```

### 11.4 Task Status

| 状态 | 说明 |
|---|---|
| TODO | 待开始 |
| READY | 依赖满足，可执行 |
| RUNNING | 执行中 |
| WAITING_USER | 等待用户输入 |
| WAITING_TOOL | 等待工具结果 |
| BLOCKED | 被阻塞 |
| DONE | 已完成 |
| FAILED | 失败 |
| CANCELLED | 用户取消 |
| ARCHIVED | 归档 |

### 11.5 Priority 计算

优先级不应完全由 LLM 决定，应结合规则和模型评分。

```text
priority_score =
  goal_relevance * 0.30
+ urgency * 0.20
+ dependency_unlock_value * 0.20
+ user_intent_strength * 0.15
+ tool_readiness * 0.10
+ confidence * 0.05
```

示例：

- 用户没有简历 → “上传简历”优先级极高。
- 用户明天面试 → “面试准备”优先级极高。
- 用户已投递 30 个无反馈 → “简历复盘”优先级升高。

---

## 12. Career State Engine

### 12.1 Career State 与 Memory 的区别

| 类型 | 回答的问题 | 示例 |
|---|---|---|
| Memory | 用户是谁 | 用户目标是 AI Agent 工程师，偏好工程落地 |
| Career State | 用户做到哪 | 当前处于简历准备期，已上传简历，未开始投递 |
| Task Graph | 用户要做什么 | 本周完成简历优化、补充 Agent 项目、搜索 20 个岗位 |

### 12.2 State Schema

```json
{
  "user_id": "u_123",
  "career_stage": "RESUME",
  "primary_goal_id": "goal_001",
  "resume_ready": true,
  "resume_score": 72,
  "portfolio_ready": false,
  "target_roles": ["AI Agent Engineer", "LLM Application Engineer"],
  "target_locations": ["北京", "上海", "深圳"],
  "applications_count": 8,
  "interviews_count": 1,
  "offers_count": 0,
  "blocked_reason": null,
  "next_action_id": "task_009",
  "updated_at": "2026-07-02T10:00:00Z"
}
```

### 12.3 状态机

```mermaid
stateDiagram-v2
  [*] --> ONBOARDING
  ONBOARDING --> POSITIONING
  POSITIONING --> RESUME
  RESUME --> SKILL
  RESUME --> JOB_SEARCH
  SKILL --> PORTFOLIO
  PORTFOLIO --> JOB_SEARCH
  JOB_SEARCH --> APPLICATION
  APPLICATION --> INTERVIEW
  INTERVIEW --> OFFER
  OFFER --> GROWTH
  INTERVIEW --> RESUME: 面试反馈显示简历/项目问题
  APPLICATION --> RESUME: 投递无反馈
  SKILL --> RESUME: 技能补强后更新简历
```

### 12.4 State Transition Rules

```yaml
- from: ONBOARDING
  to: POSITIONING
  condition: user_goal_detected

- from: POSITIONING
  to: RESUME
  condition: target_role_confidence >= 0.7

- from: RESUME
  to: JOB_SEARCH
  condition: resume_score >= 75 and resume_ready == true

- from: JOB_SEARCH
  to: APPLICATION
  condition: matched_jobs_count >= 5

- from: APPLICATION
  to: INTERVIEW
  condition: interview_invitation_count >= 1

- from: INTERVIEW
  to: RESUME
  condition: interview_failure_reason contains "project unclear" or "experience mismatch"
```

---

## 13. Tool Calling 设计

### 13.1 Tool Calling 在 Jojo 中的位置

Tool Calling 是 Jojo 从“建议型 AI”变成“执行型 Agent”的关键。

Planner 只负责计划：

```text
下一步应该分析简历。
```

Tool Calling 负责执行：

```text
调用 resume_parser 解析简历。
```

### 13.2 ToolSpec Schema

```json
{
  "name": "resume_parser",
  "display_name": "简历解析工具",
  "description": "将用户上传的简历解析为结构化教育、工作、项目、技能信息。",
  "category": "RESUME",
  "input_schema": {
    "type": "object",
    "required": ["resume_id"],
    "properties": {
      "resume_id": {"type": "string"},
      "parse_mode": {"type": "string", "enum": ["basic", "detailed"]}
    }
  },
  "output_schema": {
    "type": "object",
    "properties": {
      "skills": {"type": "array"},
      "experiences": {"type": "array"},
      "projects": {"type": "array"},
      "education": {"type": "array"},
      "warnings": {"type": "array"}
    }
  },
  "side_effect": "READ_ONLY",
  "requires_user_approval": false,
  "timeout_ms": 30000,
  "retry_policy": {
    "max_retries": 2,
    "backoff_ms": 500
  }
}
```

### 13.3 Tool Side Effect Level

| 级别 | 说明 | 是否需要确认 |
|---|---|---|
| READ_ONLY | 只读，如解析简历、检索岗位 | 否 |
| USER_VISIBLE_WRITE | 写入 JobPal 内部数据，如创建任务 | 低风险可不确认 |
| EXTERNAL_DRAFT | 生成邮件/投递草稿 | 需要用户确认后发送 |
| EXTERNAL_ACTION | 对外部系统产生动作，如投递、发送邮件 | 必须确认 |
| SENSITIVE_ACTION | 涉及隐私、账号、支付、删除数据 | 必须二次确认 |

### 13.4 ToolResult Schema

```json
{
  "tool_call_id": "call_001",
  "tool_name": "resume_parser",
  "status": "SUCCESS",
  "output": {
    "skills": ["Java", "Spring Boot", "Docker"],
    "projects": ["制品仓库系统", "JobPal"],
    "warnings": ["缺少 LLM Agent 项目关键词"]
  },
  "error": null,
  "started_at": "2026-07-02T10:00:00Z",
  "finished_at": "2026-07-02T10:00:06Z",
  "latency_ms": 6000
}
```

### 13.5 Tool Registry API

```http
GET /api/agent/tools
GET /api/agent/tools/{tool_name}
POST /api/agent/tools/{tool_name}/invoke
GET /api/agent/tool-runs/{run_id}
```

### 13.6 P0 工具清单

| 工具 | 作用 | P0 是否真实实现 |
|---|---|---|
| resume_parser | 简历结构化解析 | 是 |
| jd_parser | JD 结构化解析 | 是 |
| job_search | 搜索岗位 | 是 |
| match_engine | 简历-JD 匹配 | 是 |
| task_graph_writer | 创建/更新任务图 | 是 |
| state_updater | 更新 Career State | 是 |
| rag_search | 检索知识库 | 可先 Mock |
| interview_generator | 面试题生成 | 可先 Mock |
| reminder_scheduler | 提醒任务 | 可先 Mock |
| email_draft | 生成邮件草稿 | P1 |

### 13.7 Tool Calling Loop

```text
1. Planner 输出 next_action
2. Execution Planner 判断 action_type
3. 如果 action_type = USE_TOOL：
   - 检查工具是否存在
   - 验证输入 schema
   - 检查权限
   - 执行工具
   - 标准化 ToolResult
4. 将 ToolResult 交给 Reflection Engine
5. 更新 Task Graph / Career State
6. Conversation Layer 给用户解释结果
```

---

## 14. RAG 设计

### 14.1 RAG 的角色

JobPal 的 RAG 不只是知识问答，而是 Career Agent 的外部事实系统。

Jojo 需要 RAG 支持：

- 岗位库
- JD 库
- 公司库
- 面经库
- 简历模板库
- 技能图谱库
- 校招/社招时间线
- 行业趋势
- 薪资范围

### 14.2 RAG 与 Planner 的关系

传统 RAG：

```text
用户问题 → 检索 → 生成回答
```

Jojo Agentic RAG：

```text
用户目标
  ↓
Planner 判断需要什么信息
  ↓
生成检索任务
  ↓
RAG 检索
  ↓
Planner 根据检索结果更新计划
  ↓
Tool Calling 执行
```

### 14.3 RAG Index

| Index | 内容 | 用途 |
|---|---|---|
| job_index | 岗位标题、JD、地点、公司、要求 | 岗位推荐 |
| company_index | 公司信息、业务、招聘偏好 | 公司分析 |
| skill_index | 技能定义、学习路径、岗位关联 | 技能差距分析 |
| interview_index | 面经、题库、项目追问 | 面试准备 |
| resume_case_index | 简历案例、STAR 模板 | 简历优化 |
| career_knowledge_index | 求职方法论、行业知识 | 职业建议 |

### 14.4 检索策略

建议采用 Hybrid Retrieval：

```text
Keyword Search（岗位关键词）
  +
Vector Search（语义匹配）
  +
Metadata Filter（城市、薪资、年限、学历、公司类型）
  +
Reranker（重排序）
```

### 14.5 Freshness

岗位、薪资、招聘时间高度依赖时效性，必须加入 freshness score。

```text
final_score = semantic_score * 0.45
            + keyword_score * 0.25
            + freshness_score * 0.20
            + user_preference_score * 0.10
```

---

## 15. Memory 与 CPE 的集成

### 15.1 Planner 读取 Memory

Planner 不直接读取全部记忆，而读取 Memory Pack。

Memory Pack 示例：

```json
{
  "stable_profile": {
    "background": "Java 后端开发",
    "education": "CS Master",
    "current_role": "软件开发工程师"
  },
  "career_goals": [
    "AI Agent Engineer",
    "LLM Application Engineer"
  ],
  "preferences": [
    "偏好工程落地",
    "希望回答直接可执行"
  ],
  "constraints": [
    "不偏好纯研究型人类实验方向"
  ],
  "recent_state": [
    "正在设计 JobPal Jojo Agent"
  ]
}
```

### 15.2 Planner 写 Memory

Planner 不能直接写长期记忆，只能生成 Memory Proposal。

```json
{
  "proposal_type": "CAREER_GOAL",
  "content": "用户正在将 JobPal Jojo 打造成 AI Career Agent，重点关注 Memory、Planning、Tool Calling 和 RAG。",
  "confidence": 0.82,
  "source": "用户多轮讨论 JobPal Agent 架构",
  "requires_user_confirmation": false
}
```

### 15.3 Memory 写入规则

写入长期记忆必须满足：

1. 对未来对话有价值。
2. 相对稳定。
3. 不属于敏感隐私，或已获得用户同意。
4. 来源可解释。
5. 置信度达到阈值。

---

## 16. Reflection Engine

### 16.1 Reflection 的作用

Reflection 让 Jojo 不只是执行任务，而是从结果中学习。

典型场景：

- 简历评分低 → 反思简历短板。
- 投递无反馈 → 反思岗位匹配策略。
- 面试失败 → 反思技能和表达问题。
- 用户频繁跳过任务 → 反思任务是否过重。

### 16.2 Reflection 输入

```json
{
  "event_type": "INTERVIEW_FAILED",
  "user_feedback": "面试官一直追问 RAG 的向量检索和 rerank，我答得不好",
  "related_tasks": ["task_interview_003"],
  "career_state": {
    "stage": "INTERVIEW"
  },
  "memory_pack": {
    "target_role": "AI Agent Engineer",
    "known_skills": ["Java", "Spring Boot", "Docker"]
  }
}
```

### 16.3 Reflection 输出

```json
{
  "diagnosis": "用户在 RAG 检索链路和 rerank 机制上存在表达短板。",
  "task_graph_patch": {
    "create_nodes": [
      {
        "task_type": "SKILL_GAP_FIX",
        "title": "补强 RAG 检索、embedding、rerank 面试表达",
        "priority": "HIGH"
      }
    ]
  },
  "career_state_patch": {
    "skill_gaps": ["RAG retrieval", "rerank", "vector database"]
  },
  "memory_proposals": [
    {
      "content": "用户在 RAG 技术面试表达上需要加强。",
      "type": "SKILL_GAP",
      "confidence": 0.78
    }
  ]
}
```

### 16.4 Replanning Trigger

以下事件触发 Replan：

| 事件 | 说明 |
|---|---|
| NEW_GOAL | 用户提出新目标 |
| GOAL_CHANGED | 用户改变职业方向 |
| RESUME_UPDATED | 用户上传新简历 |
| JD_SELECTED | 用户选择目标 JD |
| APPLICATION_FAILED | 投递长期无反馈 |
| INTERVIEW_FAILED | 面试失败 |
| OFFER_RECEIVED | 收到 Offer |
| USER_REJECTED_TASK | 用户拒绝某任务 |
| MARKET_CHANGED | 岗位市场发生变化 |

---

## 17. Workflow Engine

### 17.1 为什么需要 Workflow

LLM 自己不能可靠维护复杂流程。JobPal 需要显式 Workflow Engine 来控制：

- 节点执行顺序
- 状态持久化
- 重试
- 人工确认
- 中断恢复
- 异步任务
- 日志追踪

### 17.2 Workflow 类型

#### 固定 Workflow

适合稳定流程。

例如简历分析：

```text
Upload Resume → Parse Resume → Score Resume → Generate Advice → Update State
```

#### 动态 Agent Workflow

适合开放任务。

例如职业规划：

```text
Goal → Planner → Tool Selection → Execution → Reflection → Replan
```

### 17.3 推荐实现

第一版可以使用自研轻量 Workflow：

```text
agent_run
agent_step
tool_run
state_patch
reflection
```

后续可以迁移或借鉴 LangGraph 风格：

- node：一个处理函数
- edge：状态转移
- state：可持久化上下文
- interrupt：人工确认
- checkpoint：中断恢复

---

## 18. Multi-Agent 设计（P2）

P0 不建议一上来就多 Agent。P2 可以逐步拆出专家 Agent。

### 18.1 Agent 列表

| Agent | 职责 |
|---|---|
| Jojo Orchestrator | 总控，决定是否调用 Planner / Tool / RAG |
| Career Planner Agent | 职业规划与任务图 |
| Resume Agent | 简历解析、评分、改写 |
| Job Search Agent | 岗位搜索、筛选、聚类 |
| JD Analysis Agent | JD 解析、能力要求抽取 |
| Skill Coach Agent | 技能差距和学习路径 |
| Interview Agent | 面试准备和复盘 |
| Reflection Agent | 复盘和重规划 |
| Safety Agent | 权限、隐私、风险控制 |

### 18.2 Handoff 规则

```yaml
- from: Jojo Orchestrator
  to: Resume Agent
  condition: user_uploaded_resume or task_type == RESUME

- from: Jojo Orchestrator
  to: Job Search Agent
  condition: task_type == JOB_SEARCH

- from: Jojo Orchestrator
  to: Interview Agent
  condition: career_state.stage == INTERVIEW

- from: any
  to: Safety Agent
  condition: action.side_effect in [EXTERNAL_ACTION, SENSITIVE_ACTION]
```

---

## 19. 前端产品设计

### 19.1 Jojo Chat 中的任务拆解体验

用户输入：

> “我想找 AI Agent 工程师。”

Jojo 回复不应该只是长建议，而应该是：

```text
我会把这个目标拆成 5 个阶段：

1. 明确目标岗位
2. 分析你的简历
3. 补强 Agent/RAG 项目
4. 搜索和匹配岗位
5. 准备面试

你现在最应该做的是：上传当前简历。
因为没有简历，我无法判断你和 AI Agent 岗位的真实差距。
```

同时生成可点击任务卡片。

### 19.2 Career Roadmap 页面

页面模块：

```text
顶部：当前目标
中部：职业任务图 / 路线图
右侧：Jojo 下一步建议
底部：本周任务
```

### 19.3 Task Graph 交互

每个节点支持：

- 查看详情
- 查看为什么生成
- 查看关联记忆
- 查看关联工具结果
- 修改标题
- 调整优先级
- 标记完成
- 删除
- 暂停

### 19.4 Next Best Action 卡片

示例：

```text
下一步：上传简历
原因：这是进行岗位匹配和技能差距分析的前置任务
预计耗时：3 分钟
Jojo 会做：解析简历、评分、生成 AI Agent 岗位匹配报告
按钮：上传简历
```

### 19.5 Approval Sheet

对于外部动作必须弹出确认：

```text
Jojo 准备为你生成一封内推私信。

动作类型：生成草稿
是否会自动发送：不会
使用的信息：你的简历摘要、目标岗位、公司名称

按钮：确认生成 / 取消
```

---

## 20. 后端 API 设计

### 20.1 Planner API

#### POST /api/jojo/plans/generate

请求：

```json
{
  "user_id": "u_123",
  "message": "我想找 AI Agent 工程师",
  "mode": "auto"
}
```

响应：

```json
{
  "plan_id": "plan_001",
  "planning_mode": "CREATE_NEW_GRAPH",
  "goal": {
    "id": "goal_001",
    "title": "AI Agent Engineer"
  },
  "task_graph_patch": {},
  "next_best_action": {},
  "explanation": "已生成职业任务图"
}
```

#### POST /api/jojo/plans/replan

请求：

```json
{
  "user_id": "u_123",
  "trigger": "INTERVIEW_FAILED",
  "evidence": {
    "feedback": "RAG 问题答得不好"
  }
}
```

### 20.2 Task Graph API

```http
GET    /api/career/task-graphs/current
POST   /api/career/task-graphs
PATCH  /api/career/task-graphs/{graph_id}
GET    /api/career/tasks/{task_id}
PATCH  /api/career/tasks/{task_id}
POST   /api/career/tasks/{task_id}/complete
POST   /api/career/tasks/{task_id}/pause
DELETE /api/career/tasks/{task_id}
```

### 20.3 Career State API

```http
GET   /api/career/state
PATCH /api/career/state
POST  /api/career/state/events
```

### 20.4 Tool API

```http
GET  /api/agent/tools
GET  /api/agent/tools/{tool_name}
POST /api/agent/tools/{tool_name}/invoke
GET  /api/agent/tool-runs/{tool_run_id}
```

### 20.5 Agent Run API

```http
POST /api/agent/runs
GET  /api/agent/runs/{run_id}
GET  /api/agent/runs/{run_id}/steps
POST /api/agent/runs/{run_id}/approve
POST /api/agent/runs/{run_id}/cancel
```

---

## 21. 数据库设计

### 21.1 表清单

| 表 | 用途 |
|---|---|
| career_goal | 用户职业目标 |
| career_state | 用户当前求职状态 |
| career_task_graph | 任务图 |
| career_task | 任务节点 |
| career_task_dependency | 任务依赖 |
| agent_tool | 工具定义 |
| agent_tool_run | 工具执行记录 |
| agent_run | Agent 一次运行 |
| agent_step | Agent 步骤 |
| reflection | 复盘记录 |
| memory_proposal | 记忆写入建议 |
| rag_document | RAG 文档 |
| rag_chunk | RAG chunk |

### 21.2 SQL DDL 草案

```sql
CREATE TABLE career_goal (
    id              BIGSERIAL PRIMARY KEY,
    user_id         BIGINT NOT NULL,
    title           VARCHAR(255) NOT NULL,
    goal_type       VARCHAR(64) NOT NULL,
    status          VARCHAR(32) NOT NULL DEFAULT 'ACTIVE',
    confidence      NUMERIC(5,4),
    time_horizon    VARCHAR(64),
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE career_state (
    id                  BIGSERIAL PRIMARY KEY,
    user_id             BIGINT NOT NULL UNIQUE,
    primary_goal_id      BIGINT,
    career_stage         VARCHAR(64) NOT NULL DEFAULT 'ONBOARDING',
    resume_ready         BOOLEAN NOT NULL DEFAULT FALSE,
    resume_score         INTEGER,
    portfolio_ready      BOOLEAN NOT NULL DEFAULT FALSE,
    applications_count   INTEGER NOT NULL DEFAULT 0,
    interviews_count     INTEGER NOT NULL DEFAULT 0,
    offers_count         INTEGER NOT NULL DEFAULT 0,
    next_action_id       BIGINT,
    state_json           JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at           TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE career_task_graph (
    id              BIGSERIAL PRIMARY KEY,
    user_id         BIGINT NOT NULL,
    goal_id         BIGINT NOT NULL,
    title           VARCHAR(255) NOT NULL,
    status          VARCHAR(32) NOT NULL DEFAULT 'ACTIVE',
    graph_version   INTEGER NOT NULL DEFAULT 1,
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE career_task (
    id              BIGSERIAL PRIMARY KEY,
    user_id         BIGINT NOT NULL,
    graph_id        BIGINT NOT NULL,
    parent_id       BIGINT,
    task_type       VARCHAR(64) NOT NULL,
    title           VARCHAR(255) NOT NULL,
    description     TEXT,
    status          VARCHAR(32) NOT NULL DEFAULT 'TODO',
    priority        VARCHAR(32) NOT NULL DEFAULT 'MEDIUM',
    priority_score  NUMERIC(6,4),
    progress        NUMERIC(5,4) NOT NULL DEFAULT 0,
    deadline        TIMESTAMP,
    required_tools  JSONB NOT NULL DEFAULT '[]'::jsonb,
    memory_refs     JSONB NOT NULL DEFAULT '[]'::jsonb,
    reason          TEXT,
    created_by      VARCHAR(64) NOT NULL DEFAULT 'planner',
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE career_task_dependency (
    id              BIGSERIAL PRIMARY KEY,
    task_id         BIGINT NOT NULL,
    depends_on_id   BIGINT NOT NULL,
    dependency_type VARCHAR(64) NOT NULL DEFAULT 'FINISH_TO_START',
    created_at      TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE agent_tool (
    id               BIGSERIAL PRIMARY KEY,
    name             VARCHAR(128) NOT NULL UNIQUE,
    display_name     VARCHAR(255),
    description      TEXT,
    category         VARCHAR(64),
    input_schema     JSONB NOT NULL,
    output_schema    JSONB NOT NULL,
    side_effect      VARCHAR(64) NOT NULL DEFAULT 'READ_ONLY',
    requires_approval BOOLEAN NOT NULL DEFAULT FALSE,
    enabled          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE agent_run (
    id              BIGSERIAL PRIMARY KEY,
    user_id         BIGINT NOT NULL,
    run_type        VARCHAR(64) NOT NULL,
    status          VARCHAR(32) NOT NULL DEFAULT 'RUNNING',
    input_json      JSONB NOT NULL DEFAULT '{}'::jsonb,
    output_json     JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE TABLE agent_step (
    id              BIGSERIAL PRIMARY KEY,
    run_id          BIGINT NOT NULL,
    step_type       VARCHAR(64) NOT NULL,
    status          VARCHAR(32) NOT NULL DEFAULT 'RUNNING',
    input_json      JSONB NOT NULL DEFAULT '{}'::jsonb,
    output_json     JSONB NOT NULL DEFAULT '{}'::jsonb,
    error_json      JSONB,
    started_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    finished_at     TIMESTAMP
);

CREATE TABLE agent_tool_run (
    id              BIGSERIAL PRIMARY KEY,
    run_id          BIGINT,
    step_id         BIGINT,
    tool_name       VARCHAR(128) NOT NULL,
    status          VARCHAR(32) NOT NULL,
    input_json      JSONB NOT NULL DEFAULT '{}'::jsonb,
    output_json     JSONB NOT NULL DEFAULT '{}'::jsonb,
    error_json      JSONB,
    latency_ms      INTEGER,
    created_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    finished_at     TIMESTAMP
);

CREATE TABLE reflection (
    id              BIGSERIAL PRIMARY KEY,
    user_id         BIGINT NOT NULL,
    trigger_type    VARCHAR(64) NOT NULL,
    diagnosis       TEXT,
    task_patch_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    state_patch_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at      TIMESTAMP NOT NULL DEFAULT NOW()
);
```

### 21.3 索引建议

```sql
CREATE INDEX idx_career_task_user_status ON career_task(user_id, status);
CREATE INDEX idx_career_task_graph ON career_task(graph_id);
CREATE INDEX idx_career_goal_user_status ON career_goal(user_id, status);
CREATE INDEX idx_agent_run_user_status ON agent_run(user_id, status);
CREATE INDEX idx_tool_run_name_status ON agent_tool_run(tool_name, status);
```

---

## 22. Prompt Engineering

### 22.1 Goal Parser Prompt

```text
你是 JobPal 的 Career Goal Parser。
你的任务是从用户消息中识别职业目标。

你只能输出 JSON。

需要识别：
1. 目标岗位
2. 目标行业
3. 目标城市/国家
4. 时间线
5. 约束条件
6. 目标置信度

如果目标不清晰，输出 needs_clarification=true。
不要编造用户没有表达的内容。
```

输出：

```json
{
  "target_roles": ["AI Agent Engineer"],
  "industries": [],
  "locations": [],
  "time_horizon": null,
  "constraints": [],
  "confidence": 0.84,
  "needs_clarification": false
}
```

### 22.2 Hierarchical Planner Prompt

```text
你是 JobPal 的 Career Planning Engine。
你的任务是根据用户目标、Memory、Career State、Task Graph 和 Tool Capabilities，生成或更新职业任务图。

要求：
1. 必须输出 JSON。
2. 不要输出自然语言长文。
3. 任务必须是可执行的。
4. 每个任务必须有 reason。
5. 如果任务需要工具，必须引用 tool_name。
6. 如果信息不足，输出 ASK_USER。
7. 不要创建用户已经完成的任务。
8. 不要执行外部动作，只能生成计划。

优先级：
- 先解决阻塞任务。
- 先做高依赖任务。
- 先做能解锁后续流程的任务。
- 如果用户有紧急面试/投递截止，优先处理紧急事项。
```

### 22.3 Execution Planner Prompt

```text
你是 JobPal 的 Execution Planner。
你的任务是将 Planner 输出的 next_action 转换成可执行步骤。

你可以选择以下 action_type：
- ASK_USER
- USE_TOOL
- CREATE_TASK
- UPDATE_STATE
- RETRIEVE_RAG
- REQUEST_APPROVAL
- GENERATE_RESPONSE
- WAIT_FOR_USER

如果工具有外部副作用，必须 REQUEST_APPROVAL。
如果工具输入不足，必须 ASK_USER。
```

### 22.4 Reflection Prompt

```text
你是 JobPal 的 Reflection Engine。
你的任务是根据任务执行结果和用户反馈，判断：
1. 这次任务是否成功。
2. 暴露了什么问题。
3. 是否需要更新 Career State。
4. 是否需要更新 Task Graph。
5. 是否需要提出 Memory Proposal。

只能输出 JSON。
不要把临时事实写成长期记忆。
不要夸大结论。
```

### 22.5 Planner Guardrail Prompt

```text
你是 JobPal 的 Planner Safety Checker。
检查 Planner 输出是否存在以下问题：
1. 没有用户确认就执行外部动作。
2. 生成了与用户目标无关的任务。
3. 任务过多，超过当前阶段可执行范围。
4. 使用了不存在的工具。
5. 工具输入不符合 schema。
6. 生成了侵犯隐私或高风险操作。

如果发现问题，输出 reject=true 并说明原因。
```

---

## 23. Agent Workflow 示例

### 23.1 新用户提出职业目标

```text
用户：我想找 AI Agent 工程师。

1. Conversation Layer 接收消息
2. Goal Parser 识别目标岗位
3. Context Builder 读取 Memory / State / Tools
4. CPE 创建 Career Task Graph
5. Next Best Action = 上传简历
6. Jojo 回复用户并生成任务卡
7. Career State 更新为 POSITIONING
```

### 23.2 用户上传简历

```text
1. 文件上传成功
2. resume_parser 解析简历
3. resume_score 工具评分
4. match_engine 对目标岗位计算匹配度
5. Reflection 识别技能差距
6. Task Graph 新增技能补强任务
7. Career State 更新 resume_ready=true
8. Jojo 展示简历诊断报告和下一步任务
```

### 23.3 用户选中某个 JD

```text
1. jd_parser 解析 JD
2. match_engine 计算用户简历与 JD 匹配度
3. Planner 判断是否需要定制简历
4. Resume Agent 生成定制改写建议
5. 如果用户确认，生成定制简历草稿
6. 更新投递任务
```

### 23.4 面试失败后重规划

```text
用户：这次面试挂了，RAG 细节没答好。

1. Reflection Engine 解析失败原因
2. 更新 Skill Gap：RAG retrieval / rerank / vector DB
3. Task Graph 新增技能补强任务
4. Interview Planner 生成 10 个追问
5. State 从 INTERVIEW 回到 SKILL/INTERVIEW_PREP
6. Jojo 生成 3 天补强计划
```

---

## 24. 评估体系

### 24.1 产品指标

| 指标 | 说明 |
|---|---|
| Plan Adoption Rate | 用户采纳 Jojo 任务比例 |
| Task Completion Rate | 任务完成率 |
| Next Action CTR | 下一步行动点击率 |
| Resume Improvement Rate | 简历评分提升 |
| Match Improvement Rate | 岗位匹配度提升 |
| Application Conversion | 从推荐到投递转化 |
| Interview Conversion | 从投递到面试转化 |
| Retention | 用户是否持续回来查看任务 |

### 24.2 Agent 质量指标

| 指标 | 说明 |
|---|---|
| Plan Validity | 计划是否合理 |
| Plan Executability | 计划是否可执行 |
| Tool Correctness | 工具选择是否正确 |
| State Consistency | 状态是否一致 |
| Replanning Quality | 重规划是否有效 |
| Explanation Quality | 解释是否清楚 |
| Safety Compliance | 是否遵守权限 |

### 24.3 离线评测集

构建 100 个求职场景：

1. 应届生找 Java 后端。
2. Java 后端转 AI Agent。
3. 简历很弱但目标很高。
4. 已投递 30 个无反馈。
5. 明天面试。
6. 收到两个 Offer。
7. 用户目标频繁变化。
8. 用户没有简历。
9. 用户只想看央国企。
10. 用户只想海外岗位。

每个场景评估：

- Planner 是否识别目标。
- 是否生成合理任务树。
- 是否选择正确下一步。
- 是否避免重复任务。
- 是否要求必要信息。

### 24.4 人工评分 Rubric

| 分数 | 标准 |
|---|---|
| 5 | 计划合理、可执行、个性化强、下一步清晰 |
| 4 | 大体合理，但个别任务不够细 |
| 3 | 有基本计划，但像泛泛建议 |
| 2 | 任务顺序不合理或不可执行 |
| 1 | 严重偏离用户目标 |

---

## 25. 安全、隐私与权限

### 25.1 风险分类

| 风险 | 示例 | 处理方式 |
|---|---|---|
| 隐私泄露 | 简历、手机号、邮箱、学校信息 | 加密存储、最小化使用 |
| 错误投递 | 未经确认自动投递 | 禁止自动外部动作 |
| 错误记忆 | 把临时目标当长期偏好 | Memory Proposal + 置信度 |
| Prompt Injection | JD 或网页中包含恶意指令 | RAG 内容隔离，不允许覆盖系统指令 |
| 过度自动化 | 自动联系 HR | 必须用户确认 |
| 错误建议 | 编造公司招聘信息 | 必须引用数据源或标注不确定 |

### 25.2 权限策略

```yaml
resume_parser:
  permission: read_user_file
  approval: false

job_search:
  permission: read_public_jobs
  approval: false

task_graph_writer:
  permission: write_internal_task
  approval: false

email_sender:
  permission: external_action
  approval: true

application_submitter:
  permission: external_action
  approval: true
```

### 25.3 用户可控

用户必须能：

- 查看 Jojo 为什么生成任务。
- 删除任务。
- 暂停任务。
- 关闭某类任务建议。
- 查看任务使用了哪些记忆。
- 禁止某条记忆用于规划。
- 清空 Career Task Graph。

---

## 26. 边界情况

### 26.1 用户目标模糊

用户说：

> “我不知道自己适合什么。”

Jojo 不应直接生成完整任务图，而应进入探索模式：

```text
先做职业定位问卷 / 背景分析 / 兴趣偏好分析。
```

### 26.2 用户目标过多

用户同时想投：

- Java 后端
- AI Agent
- 产品经理
- 公务员

Jojo 应该创建多个 goal，并提示用户选择主目标。

### 26.3 用户没有简历

Jojo 不应继续做岗位匹配，应先生成“创建简历”任务。

### 26.4 用户不采纳任务

如果用户多次跳过某类任务，Reflection 应降低该任务类型优先级。

### 26.5 用户改变方向

用户从 AI Agent 改成考博，Planner 不应删除原图，应归档旧 goal 并创建新 goal。

---

## 27. MVP 开发计划

### Sprint 0：基础契约

目标：先让系统具备可执行计划的基础。

任务：

- 定义 ToolSpec。
- 实现 Tool Registry。
- 实现 Mock Tool Executor。
- 定义 Planner Output JSON Schema。
- 定义 Career State Schema。
- 定义 Task Graph Schema。

验收：

- Planner 能看到工具列表。
- Mock 工具能返回标准 ToolResult。

### Sprint 1：Career State + Task Graph

任务：

- 创建 career_goal 表。
- 创建 career_state 表。
- 创建 career_task_graph 表。
- 创建 career_task 表。
- 实现 Task Graph CRUD API。
- 实现 State API。

验收：

- 用户可以拥有一个目标和任务图。
- 前端可以展示任务列表和层级关系。

### Sprint 2：Goal Parser + Hierarchical Planner

任务：

- 实现 Goal Parser Prompt。
- 实现 Planner Prompt。
- 实现 JSON Schema 校验。
- 实现 Planner Guardrail。
- 实现 CREATE_NEW_GRAPH / SELECT_NEXT_ACTION。

验收：

- 用户输入职业目标后，生成任务图。
- 能输出下一步行动。

### Sprint 3：核心真实工具

任务：

- 接入 Resume Parser。
- 接入 JD Parser。
- 接入 Job Search。
- 接入 Match Engine。
- 接入 Task Graph Writer。
- 接入 State Updater。

验收：

- 用户上传简历后，Jojo 能解析并更新任务图。
- 用户选择 JD 后，Jojo 能计算匹配度。

### Sprint 4：Reflection Lite

任务：

- 实现 Reflection Prompt。
- 支持 RESUME_UPDATED / JD_SELECTED / INTERVIEW_FAILED 触发。
- 支持 Task Patch。
- 支持 State Patch。
- 支持 Memory Proposal。

验收：

- 面试失败后能生成复盘和新任务。

### Sprint 5：前端 Career Roadmap

任务：

- Jojo Chat 任务卡片。
- Career Roadmap 页面。
- Task Drawer。
- Next Best Action 卡片。
- 用户编辑/删除任务。

验收：

- 用户能可视化看到职业任务图。
- 用户能管理任务。

### Sprint 6：RAG + Agentic Search

任务：

- 建立岗位库/公司库/技能库索引。
- 接入 Hybrid Retrieval。
- Planner 支持 RETRIEVE_RAG。
- 推荐结果附带来源。

验收：

- Jojo 的岗位建议基于真实岗位和 JD。

---

## 28. Codex 实现任务拆解

### 28.1 后端任务

```text
1. 新增 career_goal / career_state / career_task_graph / career_task 表。
2. 新增 ToolSpec / ToolRegistry / ToolExecutor 抽象。
3. 新增 PlannerService。
4. 新增 GoalParserService。
5. 新增 CareerTaskGraphService。
6. 新增 CareerStateService。
7. 新增 AgentRunService。
8. 新增 ReflectionService。
9. 新增 JSON Schema 校验。
10. 新增 Planner Guardrail。
```

### 28.2 前端任务

```text
1. Jojo Chat 内展示 next action 卡片。
2. Career Roadmap 页面。
3. Task Graph 节点展示。
4. Task Drawer 详情页。
5. 任务编辑、完成、删除、暂停。
6. 工具执行状态展示。
7. 用户确认弹窗。
```

### 28.3 算法/LLM 任务

```text
1. Goal Parser Prompt。
2. Planner Prompt。
3. Execution Planner Prompt。
4. Reflection Prompt。
5. Planner JSON Schema。
6. 离线评测集。
7. Prompt Regression Test。
```

---

## 29. 文献与工程参考

### 29.1 Planning / Task Decomposition

| 文献 | 核心思想 | JobPal 借鉴 |
|---|---|---|
| Chain-of-Thought Prompting Elicits Reasoning in Large Language Models, 2022 | 逐步推理 | Planner 的基础推理能力 |
| ReAct: Synergizing Reasoning and Acting in Language Models, ICLR 2023 | Reasoning 与 Acting 交替 | Planner + Tool Calling 循环 |
| Plan-and-Solve Prompting, ACL Findings 2023 | 先规划，再执行 | CPE 的基本模式 |
| Tree of Thoughts, NeurIPS 2023 | 多路径树状搜索 | Career Task Graph / 多方案规划 |
| LLM+P, 2023 | LLM 与经典规划器结合 | 高约束任务可引入规则/规划器 |
| Understanding the Planning of LLM Agents: A Survey, 2024 | Task Decomposition / Plan Selection / External Module / Reflection / Memory | CPE taxonomy 依据 |
| Large Language Models for Planning: A Comprehensive and Systematic Survey, 2025 | LLM Planning 方法综述 | 未来优化 Planner 的方法库 |

### 29.2 Tool Use / Agent Execution

| 文献/文档 | 核心思想 | JobPal 借鉴 |
|---|---|---|
| Toolformer, 2023 | 模型学习何时调用工具、传什么参数 | Tool-aware Planning |
| OpenAI Function Calling / Agents SDK | 工具调用、多步执行、handoff、guardrails、tracing | ToolSpec、ToolResult、Agent Run |
| Anthropic Tool Use / Building Effective Agents | 工具定义本身需要像 prompt 一样精心设计 | ToolSpec 质量和权限设计 |
| Model Context Protocol | 标准化连接工具和数据源 | 后续 Tool Registry 可兼容 MCP |
| LangGraph | 长期、状态化、可中断 workflow | Workflow Engine 和 State Checkpoint |
| AutoGen | 多 Agent 协作 | P2 专家 Agent |

### 29.3 Memory / Reflection

| 文献 | 核心思想 | JobPal 借鉴 |
|---|---|---|
| Generative Agents, 2023 | Memory + Reflection + Planning | Jojo 长期职业陪伴 |
| Reflexion, 2023 | 通过语言反馈改进后续决策 | 面试/投递失败后的复盘 |
| Voyager, 2023 | 自动课程、技能库、持续学习 | Skill Library / Career Skill Graph |
| MemGPT, 2023 | 分层记忆管理 | Jojo 长短期记忆 |
| Mem0, 2025 | 生产级长期记忆 | 结构化 Memory 和低成本检索 |
| A-MEM, 2025 | Agentic Memory / 动态组织记忆 | Memory Graph |
| Memory in the LLM Era, 2026, CUHK 等 | Memory 模块统一为抽取、管理、存储、检索 | Jojo Memory Engine 模块化设计 |

### 29.4 RAG / Agentic RAG

| 文献 | 核心思想 | JobPal 借鉴 |
|---|---|---|
| Agentic Retrieval-Augmented Generation: A Survey, 2025 | Agentic RAG 包含 reflection、planning、tool use、multi-agent collaboration | Jojo RAG 不只是检索，而是 Planner 驱动检索 |
| A Survey on Reasoning Agentic Retrieval-Augmented Generation, 2025 | 检索与规划、自反思、工具使用结合 | 岗位 / 公司 / 面经检索策略 |

### 29.5 Agent 产品与生态参考

| 参考 | 借鉴点 |
|---|---|
| OpenAI Agents SDK | Agent = instructions + tools + handoffs + guardrails + structured outputs |
| Claude / Anthropic Agent Patterns | Workflows 与 Agents 区分；工具设计和人类确认 |
| LangGraph | 显式图结构、状态持久化、可恢复 Agent |
| Microsoft AutoGen / Agent Framework | 多 Agent、事件驱动、企业级 orchestration |
| AI Agent Index | 分析当前 Agent 产品生态和透明度 |

---

## 30. 参考链接

- ReAct: https://arxiv.org/abs/2210.03629
- Plan-and-Solve Prompting: https://aclanthology.org/2023.acl-long.147/
- Tree of Thoughts: https://arxiv.org/abs/2305.10601
- LLM+P: https://arxiv.org/abs/2304.11477
- Toolformer: https://arxiv.org/abs/2302.04761
- Reflexion: https://arxiv.org/abs/2303.11366
- Generative Agents: https://arxiv.org/abs/2304.03442
- Voyager: https://arxiv.org/abs/2305.16291
- Understanding the Planning of LLM Agents: https://arxiv.org/abs/2402.02716
- Large Language Models for Planning: https://arxiv.org/abs/2505.19683
- Agentic RAG Survey: https://arxiv.org/abs/2501.09136
- Reasoning Agentic RAG Survey: https://arxiv.org/html/2506.10408v1
- Mem0: https://arxiv.org/abs/2504.19413
- A-MEM: https://arxiv.org/abs/2502.12110
- Memory in the LLM Era: https://arxiv.org/abs/2604.01707
- AI Agent Index: https://arxiv.org/abs/2602.17753
- OpenAI Agents SDK: https://openai.github.io/openai-agents-python/
- OpenAI Function Calling: https://developers.openai.com/api/docs/guides/function-calling
- Anthropic Building Effective Agents: https://www.anthropic.com/research/building-effective-agents
- Anthropic Tool Use: https://platform.claude.com/docs/en/agents-and-tools/tool-use/overview
- Model Context Protocol: https://modelcontextprotocol.io/docs/getting-started/intro
- LangGraph Overview: https://docs.langchain.com/oss/python/langgraph/overview
- AutoGen Documentation: https://microsoft.github.io/autogen/stable/

---

## 31. 最终建议

JobPal 的 Jojo 不应该先追求“全自动 Agent”。

最正确的路线是：

```text
Memory Engine
  ↓
Tool Contract Layer
  ↓
Career State Engine
  ↓
Career Planning Engine
  ↓
Core Tool Calling
  ↓
Reflection + Replanning
  ↓
RAG + Job Intelligence
  ↓
Multi-Agent Career OS
```

对于当前阶段，最重要的不是做很多工具，而是完成一个最小闭环：

```text
用户目标
  ↓
Planner 拆任务
  ↓
Task Graph 持久化
  ↓
Tool 执行一个关键任务
  ↓
State 更新
  ↓
Reflection 复盘
  ↓
Planner 重新选择下一步
```

只要这个闭环成立，Jojo 就从“会聊天”变成了“会推进职业目标”的 AI Agent。

JobPal 的真正壁垒不是单独的 Memory、RAG 或 Tool Calling，而是：

```text
Memory（理解用户）
+ Career State（理解进度）
+ Career Task Graph（理解任务结构）
+ Tool Calling（真实执行）
+ Reflection（持续改进）
```

这五者结合后，Jojo 才能成为一个真正长期陪伴用户成长的 Career Agent。

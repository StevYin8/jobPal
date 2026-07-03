# JobPal PRD：Jojo Career Planning Engine（Hierarchical Planning）

> Version: v1.0\
> Module: Jojo AI Agent - Career Planning Engine (CPE)

------------------------------------------------------------------------

# 1. 背景

## 问题

现有
AI（ChatGPT、Claude、Gemini）能够回答职业问题，但不会长期推进用户完成职业目标。

例如：

用户："我想找到 AI Agent Engineer 工作。"

ChatGPT： - 给出建议 - 对话结束

真正的职业导师会持续：

-   判断当前阶段
-   拆解目标
-   安排下一步
-   持续跟踪
-   动态调整计划

因此 JobPal 需要构建 Career Planning Engine（CPE）。

------------------------------------------------------------------------

# 2. 产品目标

将一句自然语言目标转换为可执行、可持续更新的职业任务图（Career Task
Graph）。

输入：

-   用户目标
-   用户长期记忆
-   Career State
-   当前市场数据

输出：

-   Hierarchical Task Graph
-   下一步行动
-   Tool Calling
-   Reflection

------------------------------------------------------------------------

# 3. 总体架构

``` text
User Goal
    │
Goal Understanding
    │
Career Planning Engine
    │
Career Task Graph
    │
├── Resume Planner
├── Skill Planner
├── Job Planner
├── Interview Planner
└── Offer Planner
    │
Execution Planner
    │
Tool Calling
    │
Reflection
    │
Career State Update
```

------------------------------------------------------------------------

# 4. Hierarchical Planning

一级任务：

-   Career Positioning
-   Resume
-   Skill
-   Portfolio
-   Job Search
-   Application
-   Interview
-   Offer

示例：

``` text
AI Agent Engineer
│
├── Career Positioning
│   ├── Analyze Background
│   ├── Analyze Skills
│   ├── Target Company
│   └── Salary Goal
│
├── Resume
│   ├── ATS
│   ├── STAR
│   ├── Project
│   └── English
│
├── Skill
│   ├── Agent
│   ├── RAG
│   ├── MCP
│   ├── LangGraph
│   └── Prompt Engineering
│
├── Job Search
│   ├── Search
│   ├── Match
│   ├── Favorite
│   └── Apply
│
└── Interview
```

------------------------------------------------------------------------

# 5. Career Task Graph

每个 Task 包含：

-   task_id
-   parent_task_id
-   planner
-   priority
-   status
-   progress
-   deadline
-   required_tools
-   related_memories
-   created_at
-   updated_at

状态：

-   TODO
-   RUNNING
-   WAITING
-   BLOCKED
-   DONE
-   FAILED

------------------------------------------------------------------------

# 6. Career State

Career State 与 Memory 分离。

示例：

``` json
{
  "career_stage":"Resume",
  "progress":0.35,
  "resume_ready":true,
  "portfolio_ready":false,
  "applications":8,
  "interviews":1,
  "offers":0,
  "next_action":"Improve Agent Project"
}
```

------------------------------------------------------------------------

# 7. Planner 流程

1.  读取 Memory
2.  读取 Career State
3.  Goal Understanding
4.  生成 Hierarchical Task Graph
5.  选择当前 Task
6.  Execution Planner
7.  Tool Calling
8.  更新 Career State
9.  Reflection
10. 必要时 Replan

------------------------------------------------------------------------

# 8. Execution Planner

Planner 负责决定：

做什么。

Execution Planner 负责决定：

如何做。

例如：

Resume ↓

Resume Parser

↓

ATS Checker

↓

Resume Optimizer

↓

生成修改建议

------------------------------------------------------------------------

# 9. Reflection

每个阶段结束：

执行：

-   Success Evaluation
-   Failure Analysis
-   Skill Gap Analysis
-   Memory Update
-   Career State Update
-   Task Graph Update

------------------------------------------------------------------------

# 10. Tool Calling

第一版建议支持：

-   Resume Parser
-   JD Parser
-   Job Search
-   Match Engine
-   Resume Optimizer
-   Company Search
-   Interview Generator
-   Calendar Reminder
-   Email Draft

------------------------------------------------------------------------

# 11. 数据库

## career_task

  字段          描述
  ------------- ------------
  id            主键
  parent_id     父任务
  user_id       用户
  planner       Planner
  task_type     类型
  title         标题
  description   描述
  status        状态
  priority      优先级
  progress      进度
  deadline      截止时间
  tool          Tool
  memory_refs   Memory引用

------------------------------------------------------------------------

# 12. MVP

Phase 1：

-   Goal Parser
-   Career State
-   Hierarchical Planner
-   Resume Planner
-   Job Planner
-   Task Graph
-   Tool Calling

Phase 2：

-   Reflection
-   Dynamic Replanning
-   Skill Planner
-   Interview Planner

Phase 3：

-   Multi-Agent
-   Learning Planner
-   Offer Planner
-   Career Growth Planner

------------------------------------------------------------------------

# 13. 推荐论文

## 核心

1.  Chain-of-Thought Prompting (2022)
2.  ReAct (ICLR 2023)
3.  Plan-and-Solve Prompting (ACL Findings 2023)
4.  Tree of Thoughts (NeurIPS 2023)
5.  LLM+P (2023)

## Agent

6.  AutoGen (Microsoft)
7.  LangGraph
8.  Agent Lightning (2025)

## Memory（配套）

9.  MemGPT
10. Mem0
11. Memory in the LLM Era (CUHK, 2026)

------------------------------------------------------------------------

# 14. 核心创新点

JobPal 不采用传统 Todo List，而采用 Career Task Graph。

核心公式：

Goal

↓

Hierarchical Planning

↓

Career Task Graph

↓

Execution Planner

↓

Tool Calling

↓

Reflection

↓

Career State Update

↓

Replanning

这是一个持续演化的职业规划闭环，而不是一次性的任务执行流程。

# Volume 3, Chapter 4: Planning, Tools, and Recommendation Research

## Overview

Career agents need three capabilities beyond conversation:

- Planning: decide what should happen next.
- Tools: execute or prepare concrete actions.
- Recommendation: choose opportunities worth attention.

JobPal implements early versions of all three.

## Current Implementation

Planning:

- `CareerPlanningEngine` builds career task graphs from goals, user state, templates, and tools.
- It syncs tasks into `AgentTask`.
- It distinguishes autonomous actions from actions requiring confirmation.

Tools:

- `ToolSpec`, registry, policy, approvals, executor, cache, idempotency, traces.

Recommendation:

- `RecommendationService` blends personalized score and base ranking.
- `LLMJobRecommendationService` validates real-candidate LLM recommendations.

## Research Limitation

Planning is template-driven. Tool selection is rule-driven. Recommendation uses deterministic and LLM ranking, but not yet a learned policy from long-term outcomes.

## Possible Innovation

Unified Career Decision Policy:

```text
state = career user model + memory graph + market evidence
action = ask / retrieve / recommend / plan / tool / wait
reward = user action + task completion + interview outcome + satisfaction
```

This connects planning, tools, and recommendation into one decision problem.

## Architecture

```mermaid
flowchart TD
    State["Career state and memory"] --> Planner["Hierarchical planner"]
    Planner --> TaskGraph["Career task graph"]
    TaskGraph --> ToolPolicy["Tool policy"]
    ToolPolicy --> ToolCall["Tool execution or approval"]
    State --> Recommender["Job recommender"]
    Recommender --> Cards["Job cards"]
    Cards --> Feedback["User feedback"]
    ToolCall --> Outcome["Task outcome"]
    Feedback --> State
    Outcome --> State
```

## Workflow

```mermaid
sequenceDiagram
    participant Agent
    participant Planner
    participant Tools
    participant Rec
    participant User
    participant Memory

    Agent->>Planner: build/update career plan
    Planner->>Tools: request safe tool actions
    Tools-->>Planner: structured results
    Planner->>Rec: request job opportunities
    Rec-->>Agent: grounded cards
    Agent-->>User: plan, actions, recommendations
    User-->>Memory: feedback/events
```

## Algorithms

Hierarchical planning:

```text
goal -> stage -> task templates -> node/edge graph -> current task -> execution plan
```

Tool governance:

```text
tool request -> schema validation -> risk/side-effect policy -> approval or execution -> trace
```

Recommendation:

```text
candidate recall -> personalized scoring -> LLM rerank if requested -> validation -> feedback
```

## Baselines

Planning:

- No plan.
- One-shot checklist.
- Template plan without memory.
- Memory-aware plan.
- Learned replanning.

Tools:

- No tools.
- Ungoverned tools.
- Approval-all tools.
- Risk-tiered tools.

Recommendation:

- Freshness sort.
- Keyword ranking.
- Content-based ranking.
- Collaborative filtering.
- Learning-to-rank.
- LLM reranking.
- Graph recommendation.

## Metrics

Planning:

- Task completion.
- Plan edit rate.
- Replan usefulness.
- Next-action acceptance.

Tools:

- Tool success rate.
- Approval acceptance.
- Harmful action rate.
- Idempotency failures.

Recommendation:

- Recall@k.
- nDCG@k.
- Save/apply-click rate.
- Negative feedback rate.
- Diversity.
- Explanation faithfulness.

## Trade-offs

Planning helps users move, but over-planning can feel heavy. Tools increase agency, but unsafe tools can damage trust. Recommendations save attention, but biased ranking can narrow opportunities.

JobPal must optimize for agency with consent.

## Security

High-impact career actions include applications, emails, calendar changes, resume version creation, and memory updates. They should remain governed by risk level, approval, and audit.

## Future Work

- Learn replanning triggers.
- Learn tool selection from traces.
- Add counterfactual recommendation evaluation.
- Add graph-enhanced recall.
- Use task outcomes as recommendation labels.

## Related Papers

- ReAct.
- Toolformer.
- Reflexion.
- AutoGen.
- Neural Collaborative Filtering.
- Sequential recommendation literature.

## Industrial Comparison

OpenAI Agents SDK, LangGraph, and AutoGen provide agent orchestration patterns. JobPal's value is mapping those patterns to career-specific objects and outcomes.

## Research Opportunities

- When should a career agent ask a question instead of recommending?
- What is the right autonomy level for job applications?
- Can tool traces improve planning?
- Can career task completion predict job recommendation success?

## Interview Questions

Easy: Why does planning need tools?

Expected answer: A plan without tools is just advice; tools let the agent parse, search, match, create tasks, and record progress.

Medium: Why use risk-tiered approvals?

Expected answer: Different actions have different consequences; asking for every action is slow, but automatic high-risk action is unsafe.

Hard: How would you publish this as a NeurIPS paper?

Excellent answer: Define a decision-making benchmark for personalized career agents, compare memory-aware planning and recommendation policies against strong baselines, and evaluate task completion, recommendation quality, safety, and user trust.

## Summary

Planning, tools, and recommendation are not separate features. They are one career decision loop.


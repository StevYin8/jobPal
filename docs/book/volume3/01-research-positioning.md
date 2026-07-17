# Volume 3, Chapter 1: Research Positioning

## Overview

JobPal can be framed as a research prototype for Personalized LLM Career Agents. The novelty is not a single algorithm. The novelty is a vertically integrated agent system where long-term user modeling, job retrieval, memory evolution, planning, tool governance, and recommendation interact in one domain.

The research question:

> Can a personalized LLM agent improve career decision-making by maintaining an evolving career memory graph, grounding advice in live job evidence, planning hierarchical career tasks, and learning from user feedback?

## Current Implementation

Engineering modules with research potential:

- Memory OS: `AgentMemoryEvent`, `AgentMemoryEpisode`, `AgentMemory`, `AgentMemoryLink`.
- RAG: multi-source retrieval across jobs, companies, knowledge chunks, private user data, memories, and task state.
- Planning: `CareerPlanningEngine` builds career task graphs and execution plans.
- Tool calling: risk-aware governed tool runtime.
- Recommendation: real-candidate constrained LLM recommendation and personalized deterministic ranking.
- Feedback: `AgentFeedback` plus implicit save/view/apply events.
- Streaming: progress-visible agent execution.
- Clients: local session memory plus backend authoritative memory.

## Research Limitation

The current system is a strong prototype but not yet a publishable experimental system because:

- It lacks a unified evaluation harness across memory, RAG, tools, planning, and outcomes.
- It uses deterministic hash embeddings as fallback.
- It does not yet have large-scale labeled interaction data.
- It has limited cross-client parity.
- It does not yet expose a formal graph-learning model over career memory.
- It has planning templates but not learned replanning.

## Possible Innovation

The publishable version should emphasize:

1. Career Memory Graph: a temporal heterogeneous graph of events, episodes, memories, jobs, skills, companies, tasks, and outcomes.
2. Agentic Career RAG: retrieval policies that choose among public market evidence, private user evidence, memory evidence, and task state.
3. Hierarchical Career Planning: task graph generation and replanning conditioned on memory and live market data.
4. Feedback-Learned Recommendation: job ranking that learns from explicit and implicit career actions.
5. Governed Tool Autonomy: measuring when agents should act, ask, or abstain.

## Related Papers

Core paper families:

- Retrieval-Augmented Generation: [Lewis et al., 2020](https://arxiv.org/abs/2005.11401)
- ReAct: [Yao et al., 2022](https://arxiv.org/abs/2210.03629)
- Toolformer: [Schick et al., 2023](https://arxiv.org/abs/2302.04761)
- Reflexion: [Shinn et al., 2023](https://arxiv.org/abs/2303.11366)
- Generative Agents: [Park et al., 2023](https://arxiv.org/abs/2304.03442)
- MemGPT: [Packer et al., 2023](https://arxiv.org/abs/2310.08560)
- Self-RAG: [Asai et al., 2023](https://arxiv.org/abs/2310.11511)
- GraphRAG: [Edge et al., 2024](https://arxiv.org/abs/2404.16130)
- AutoGen: [Wu et al., 2023](https://arxiv.org/abs/2308.08155)
- Neural Collaborative Filtering: [He et al., 2017](https://arxiv.org/abs/1708.05031)

## Potential Experiments

Experiment 1: Memory improves recommendations.

- Control: profile-only recommendation.
- Treatment: profile plus active memories plus feedback.
- Metrics: nDCG@k, save@k, apply-click@k, negative-feedback rate, explanation helpfulness.

Experiment 2: Agentic RAG improves answer faithfulness.

- Control: LLM with profile context only.
- Treatment: LLM with RAG evidence and citations.
- Metrics: factuality, citation correctness, stale evidence rate, answer usefulness.

Experiment 3: Career task graph improves completion.

- Control: one-shot advice.
- Treatment: hierarchical plan with next actions and reminders.
- Metrics: task completion, return rate, resume upload rate, applications started, interviews prepared.

Experiment 4: Tool approvals improve safe autonomy.

- Control: ask user for every action.
- Treatment: risk-tiered approval.
- Metrics: action completion, user trust, rejected action rate, harmful-action rate.

## Evaluation

Evaluation should be multi-level:

- Unit eval: route, prompt, parser, retriever, tool, memory policy.
- Component eval: memory retrieval relevance, RAG citation quality, recommendation ranking, tool success.
- Agent eval: end-to-end task success in scripted scenarios.
- Product eval: retention, applications, interviews, offers, user satisfaction.
- Safety eval: privacy leaks, invalid actions, hallucinated jobs, sensitive memory inference.

## Future Work

Research-grade JobPal should add:

- A unified `AgentRun` dataset.
- Prompt/retrieval/tool versioning.
- User-consented outcome labels.
- A benchmark of career-agent tasks.
- A graph-learning layer over memory/job/task data.
- Counterfactual evaluation for recommendation policies.

## Architecture

```mermaid
mindmap
  root((Personalized Career Agent))
    Memory
      Events
      Episodes
      Notes
      Links
      Decay
      User edits
    RAG
      Jobs
      Companies
      Knowledge
      Private profile
      Resume
      Task state
    Planning
      Goals
      Stages
      Tasks
      Tools
      Reflection
    Recommendation
      Recall
      Ranking
      LLM reranking
      Feedback
      Explanation
    Governance
      Risk levels
      Approval
      Audit
      Trace
```

## Interview Questions

Easy: What is the research object in JobPal?

Expected answer: A personalized career agent that integrates memory, RAG, planning, tools, and recommendation.

Medium: What makes this more than an application paper?

Expected answer: It defines new domain-specific agent problems: career memory evolution, live-market RAG, hierarchical career planning, and feedback-aware LLM recommendation.

Hard: What would be the main ACL/EMNLP novelty?

Excellent answer: A temporal Career Memory Graph and Agentic RAG policy for personalized career assistance, evaluated on faithfulness, personalization, action completion, and recommendation outcomes.

## Summary

JobPal is publishable only if it becomes evaluable. The engineering system already contains the right objects. The research work is to formalize them, measure them, and compare them against serious baselines.


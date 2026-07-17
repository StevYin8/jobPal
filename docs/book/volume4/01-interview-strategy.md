# Volume 4, Chapter 1: Interview Strategy

## Overview

JobPal can be explained at four depths:

1. Product depth: a career assistant that tracks jobs, resumes, interviews, and recommendations.
2. Engineering depth: a FastAPI modular monolith with native clients, scrapers, sync, payments, AI services, and agent subsystems.
3. Agent depth: Jojo orchestrates memory, RAG, tools, planning, recommendation, and streaming.
4. Research depth: a personalized career agent with a Career Memory Graph, Agentic RAG, hierarchical planning, and feedback learning.

In interviews, do not start with implementation details. Start with the system thesis.

## Core Pitch

JobPal is a personalized career agent platform. The backend maintains job data, user career state, memory, RAG evidence, tools, and recommendations. The mobile clients provide local-first tracking and rich agent UX. Jojo is not a single prompt; it is an orchestrated pipeline that routes intent, loads context, retrieves memory and evidence, executes governed tools, builds career plans, recommends real jobs, and streams structured responses.

## Architecture Diagram

```mermaid
flowchart TD
    Client["iOS/Harmony/Web"] --> Backend["FastAPI Backend"]
    Backend --> Agent["Jojo Orchestrator"]
    Agent --> Memory["Memory OS"]
    Agent --> RAG["Agentic RAG"]
    Agent --> Tools["Tool Runtime"]
    Agent --> Planner["Career Planning Engine"]
    Agent --> Rec["Recommendation"]
    Backend --> Jobs["Job Ingestion and Ranking"]
    Jobs --> Scraper["Scraper Scheduler"]
    Backend --> DB[("SQL DB")]
```

## How to Explain Trade-offs

When asked "why", answer in this order:

1. User need.
2. System constraint.
3. Chosen design.
4. Alternative design.
5. Trade-off.
6. Future evolution.

Example:

Question: Why not let the LLM recommend jobs directly?

Excellent answer: Users need real jobs, not plausible jobs. The system first recalls a real candidate pool through `job.search`, then lets the LLM rank only those IDs, and then validates output. The alternative is LLM-only generation, which is flexible but hallucinates. The trade-off is extra retrieval and validation latency, but trust is more important.

## Common Mistakes

- Describing JobPal as "a ChatGPT wrapper."
- Forgetting that backend `Job` and iOS `Job` mean different things.
- Claiming Harmony has full parity with iOS.
- Mixing PRD future work with current implementation.
- Not mentioning privacy and approval boundaries.
- Overclaiming research novelty without evaluation.

## Easy Questions

Q: What is JobPal?

Expected answer: A career management app with a personalized AI agent that helps users track jobs, optimize resumes, prepare interviews, and receive grounded recommendations.

Excellent answer: JobPal is a personalized career agent platform. It combines local-first application tracking, live job data, long-term memory, RAG, governed tool calling, career planning, and job recommendation.

Q: What is Jojo?

Expected answer: Jojo is JobPal's AI career agent.

Excellent answer: Jojo is an orchestrated agent pipeline, not a single model prompt. It routes intent, loads user context, retrieves memory and evidence, calls tools, builds career plans, recommends real jobs, and returns structured responses.

## Medium Questions

Q: Why is the backend authoritative for memory?

Expected answer: Backend memory supports cross-client consistency, retrieval, audit, privacy, and deletion.

Excellent answer: iOS can cache session context, but durable memory must be governed centrally because it affects recommendation, RAG, planning, and user trust across devices.

Q: Why keep local-first client state?

Expected answer: It improves responsiveness and supports guest/offline-ish use.

Excellent answer: Career tracking is personal and frequent; users need instant edits. Backend sync and authoritative memory then turn local actions into cross-device state and agent evidence.

## Hard Questions

Q: What is the hardest architectural problem in JobPal?

Excellent answer: State consistency across local client state, backend sync state, agent memory, saved public jobs, and recommendation feedback. The same user action can be a UI update, sync record, memory event, recommendation signal, and future RAG evidence.

Q: What would you redesign first?

Excellent answer: I would add a unified `AgentRun` trace model and prompt/tool/RAG versioning. That would make debugging, evaluation, and research claims much stronger without changing the product surface.

## Research-level Questions

Q: What is the publishable research contribution?

Excellent answer: A personalized career agent architecture using a temporal Career Memory Graph, Agentic RAG over public/private career evidence, hierarchical career planning, and feedback-aware grounded recommendation. The contribution becomes publishable only with strong baselines, ablations, and safety evaluation.

Q: What conference would fit?

Excellent answer: ACL/EMNLP/NAACL for memory/RAG and agent language interaction, SIGIR/KDD/WWW for recommendation and user modeling, ICLR/NeurIPS if the work includes new learning algorithms or benchmarks.

## System Design Questions

Q: Design JobPal from scratch.

Excellent answer outline:

- Clients: local-first job/resume/interview tracking.
- Backend: auth, sync, jobs, AI, payments, agent.
- Data: public jobs separate from private user jobs.
- Agent: intent, context, memory, RAG, tools, planning, recommendation.
- Governance: approvals, audit, privacy, rate limits.
- Workers: scraper and memory maintenance.
- Evaluation: traces and offline/online metrics.

## Coding Questions

Possible coding prompts:

- Implement a memory ranking function.
- Deduplicate jobs by normalized URL and company/title.
- Parse an SSE stream.
- Validate a JSON tool call against a simple schema.
- Implement rate limit check with monthly quota.

## Follow-up Questions

- How would you scale job search?
- How would you prevent prompt injection from resumes?
- How would you delete all user memory?
- How would you test recommendation explanations?
- How would you migrate from hash embeddings to pgvector?

## Summary

The interview strategy is to be precise: current system, limitation, future evolution. JobPal is impressive when explained as an integrated agent architecture, not as a list of features.


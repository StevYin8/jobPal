# Volume 1, Chapter 1: Introduction

## Overview

JobPal is a career operating system built around a personalized agent named Jojo. Its implementation is not one feature. It is a stack:

- A FastAPI backend that owns authentication, AI tasks, job data, payments, sync, agent memory, RAG, tool calling, recommendation, scraping, and public web pages.
- An iOS SwiftUI client that owns local job tracking, chat UX, card actions, local session memory, StoreKit, CloudKit, backend sync, and resume/profile workflows.
- A Harmony ArkTS client that mirrors core product surfaces: local tracking, AI calls, Huawei payment, job explore, profile, and sync.
- A static web experience mounted by the backend for public job search and login.
- A scraper and scheduler subsystem that turns external job sources into normalized, ranked, link-checked JobPal listings.
- A research-facing agent substrate: memory events, episodes, long-term memory notes, vector indexes, task graphs, RAG, tool calls, approvals, traces, and feedback.

This book is written from the source code upward. It does not treat Jojo as a generic LLM wrapper. It treats JobPal as a concrete case study in building a personalized career agent.

## Current Implementation

The system starts in `JobPal-backend/app/main.py`. The backend creates a `FastAPI` app, wires middleware, mounts static assets, includes API routers, and starts optional schedulers inside a lifespan hook. The service surface is wide:

- `auth.py`, `payment.py`, `redeem_code.py` for accounts and monetization.
- `resume.py`, `jd.py`, `interview.py`, `stream.py`, `chat.py` for AI workflows.
- `agent.py`, `agent_memory.py`, `jojo_tools.py` for Jojo agent capability.
- `job.py`, `public_job.py`, `saved_jobs.py` for job search and saved jobs.
- `sync.py`, `resume_library.py`, `career_profile.py` for user data portability.
- `admin.py` for knowledge base and scraper operations.

The agent core is implemented in `JobPal-backend/app/services/agent/orchestrator.py`. `AgentOrchestrator.run` routes intent, loads user context, records memory events, retrieves memory and RAG evidence, runs tools, optionally builds a career plan, generates memory suggestions, ranks real job candidates, and composes structured cards.

The memory core is implemented in `JobPal-backend/app/services/agent/memory_service.py` and the ORM tables in `JobPal-backend/app/models/agent.py`. Jojo memory is not simply chat history. It is an event-to-episode-to-memory pipeline with audit logs, vector index rows, memory jobs, memory links, status transitions, privacy checks, and retrieval planning.

The RAG core is implemented in `JobPal-backend/app/services/rag_service.py` and `JobPal-backend/app/services/knowledge_base_service.py`. It retrieves across public job/company/knowledge sources and private user/profile/resume/application/memory/task sources with ACL metadata and budgeted context selection.

The tool runtime is implemented in `JobPal-backend/app/services/tool_calling`. It includes `ToolSpec`, `ToolRegistry`, JSON schema validation, policy decisions, approval records, caching, execution, idempotency replay, and trace persistence.

The job system is implemented in `JobPal-backend/app/services/job_service.py`, `job_ranking_service.py`, `job_quality.py`, `job_link_health_service.py`, and `JobPal-backend/app/scraper`. It ingests jobs, normalizes search fields, enforces completeness, ranks by relevance and personalization, validates links, and records scrape/search logs.

## System Position

JobPal sits between four familiar categories, but is not exactly any of them:

1. Applicant tracking system: it tracks applications, interviews, resumes, and status.
2. Job board: it scrapes and exposes live job listings.
3. AI career coach: it answers career, resume, JD, and interview questions.
4. Personalized LLM agent: it stores memory, retrieves evidence, calls tools, plans tasks, and adapts to feedback.

The distinct engineering challenge is that all four categories share data. A saved job is both a user action, a recommendation signal, a memory event, a RAG source, a possible task input, and a future interview preparation anchor.

## Architecture

```mermaid
flowchart TD
    User["User"] --> IOS["iOS SwiftUI Client"]
    User --> Harmony["Harmony ArkTS Client"]
    User --> Web["Backend-mounted Web Pages"]

    IOS --> API["FastAPI Backend"]
    Harmony --> API
    Web --> API

    API --> Auth["Auth and Membership"]
    API --> AI["AI Runtime and Streaming"]
    API --> Agent["Jojo Agent Orchestrator"]
    API --> Jobs["Job Search and Ranking"]
    API --> Sync["User Sync and Resume Library"]
    API --> Admin["Admin and Ops"]

    Agent --> Memory["Memory OS"]
    Agent --> RAG["RAG Service and Knowledge Base"]
    Agent --> Tools["Tool Calling Runtime"]
    Agent --> Planner["Career Planning Engine"]
    Agent --> Recs["Recommendation and Job Intelligence"]

    Jobs --> Scraper["Scraper Pipeline"]
    Scraper --> Scheduler["APScheduler Worker"]
    Scheduler --> External["Company Career Sites and Job Sources"]

    API --> DB[("SQL Database")]
    API --> Redis[("Redis or In-memory Guard")]
    API --> OSS[("Resume/Object Storage")]
    AI --> DashScope["DashScope Qwen-compatible API"]
```

## Why This Architecture Exists

The backend is intentionally the authority for private memory, tools, recommendation, payments, and sync because those domains need consistency, auditability, and abuse protection. The clients remain local-first for personal tracking because JobPal must feel fast and usable even before cloud sync is enabled.

The alternative would be a pure LLM-client architecture where the mobile app sends all local data to a model and receives prose. JobPal rejects that because career workflows need durable state, privacy boundaries, repeatable tool execution, and real job grounding.

The opposite alternative would be a traditional CRUD app with a chatbot bolted on. JobPal also rejects that. The source code shows that Jojo is increasingly wired into memory events, RAG evidence, job actions, saved jobs, planning, and recommendation. The agent is becoming a cross-cutting runtime, not a single route.

## Research Position

As a research prototype, JobPal is best described as a Personalized Career Agent with five research objects:

- Career Memory Graph: evolving memory notes, events, episodes, and memory links.
- Agentic RAG: retrieval across jobs, companies, knowledge, user private data, memory, and task state.
- Hierarchical Career Planning: goal to stage to task to tool action.
- LLM Recommendation: grounded job recommendation from a real candidate pool with validation and feedback.
- Tool Governance: risk levels, approvals, idempotency, caching, and traces for career actions.

The research novelty does not come from inventing a new transformer. It comes from the integration: long-term user modeling, retrieval, planning, tools, and recommendation in a single high-stakes vertical domain.

## Current Limitations

The current implementation has real technical debt:

- `JobPal-backend/app/config.py` and environment files contain production-looking defaults and secrets. The book does not reproduce those values. They should move to secret management with fail-closed startup checks.
- `Base.metadata.create_all(bind=engine)` runs in `main.py` even though Alembic migrations exist. This is convenient for development but weakens production schema governance.
- `JobPal-backend/alembic/env.py` imports only a subset of models, while later migrations create many more tables. Migration ownership needs tightening.
- iOS and Harmony hard-code backend URLs in multiple service files. Harmony also has `AppConfig.API_BASE_URL` pointing to a different host than service constants.
- iOS contains rich deterministic agent shortcuts, while Harmony mostly calls backend AI APIs. Cross-client agent parity is incomplete.
- Harmony `CloudSyncService.mergeCloudData` is not a finished merge strategy.
- The embedding fallback is deterministic hash vectors. It is useful for local tests but not a research-grade semantic embedding baseline.
- Memory, RAG, planner, tool calling, and recommendation each have evaluation hooks, but a unified agent evaluation pipeline is not yet complete.

## Summary

JobPal is already more than a career app with AI features. The codebase contains the beginnings of a serious personalized agent architecture: memory, RAG, tools, planning, recommendation, feedback, and cross-client state. The rest of this book turns that implementation into a maintainable engineering handbook, a research prototype proposal, and an interview preparation system.


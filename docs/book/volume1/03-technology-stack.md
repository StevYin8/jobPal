# Volume 1, Chapter 3: Technology Stack and System Boundaries

## Overview

This chapter names the actual technologies in JobPal and explains the boundaries between them. A new engineer should understand which layer owns which responsibility before editing code.

## Backend Stack

Current implementation:

- Python 3.11 runtime in `JobPal-backend/Dockerfile`.
- FastAPI app assembly in `JobPal-backend/app/main.py`.
- SQLAlchemy ORM and sessions in `JobPal-backend/app/database.py`.
- Alembic migrations in `JobPal-backend/alembic/versions`.
- Pydantic settings in `JobPal-backend/app/config.py`.
- Loguru logging with request ID context in `main.py` and `middleware/request_id.py`.
- APScheduler for scraper and memory maintenance schedulers.
- DashScope Qwen-compatible OpenAI-style chat API in `qwen_compatible_client.py`.
- Optional Redis for public API guardrails in `redis_store.py`; in-memory fallback exists.
- Optional object storage for resumes, with local storage fallback.
- Optional OpenObserve logging handler.

Why FastAPI:

FastAPI fits JobPal because the backend is route-heavy, async-friendly, and schema-oriented. The codebase benefits from explicit routers and Pydantic models for AI tasks, sync, memory, jobs, payments, and admin workflows.

Why not a pure async framework:

The current code depends heavily on SQLAlchemy sessions and synchronous database operations. A full async migration would be expensive and should be driven by measured bottlenecks rather than style preference.

## Native Client Stack

iOS:

- SwiftUI views and view models.
- `ObservableObject` services for stateful app services.
- `UserDefaults` for local data, sessions, memory mirrors, and auth state.
- StoreKit 2 for Apple purchases in `StoreKitManager.swift`.
- CloudKit sync in `CloudKitSyncManager` and backend sync in `DatabaseSyncManager.swift`.
- SSE parsing for chat in `AIChatService.swift`.

Harmony:

- ArkTS pages, models, and services.
- `preferences` for local storage.
- `@kit.NetworkKit` HTTP calls.
- Huawei IAP via `@kit.IAPKit`.
- Local data manager in `DataManager.ets`.

Why local-first:

JobPal tracks personal job applications. Users need fast local edits and a usable app even before login, while the backend should become authoritative for memories, purchases, account profile, saved public jobs, and shared sync.

## AI Stack

Current implementation:

- `AIService` in `ai_service.py` handles resume optimization, JD matching, JD parsing, and interview parsing.
- `QwenCompatibleClient` streams and calls DashScope compatible chat completions.
- `RateLimiter` enforces monthly call/cost limits, logs `AILog`, and updates `AIUsageMonthly`.
- `chat.py` streams Jojo responses with SSE.
- `prompts.py` defines persona prompts and task prompts.

Core design:

```mermaid
flowchart TD
    Route["AI route"] --> Guard["input sanitization and prompt-injection guard"]
    Guard --> Rate["rate limit and model selection"]
    Rate --> Prompt["prompt template and context"]
    Prompt --> Model["Qwen-compatible client"]
    Model --> Parse["JSON parse or SSE chunk parse"]
    Parse --> Validate["schema validation and fallback"]
    Validate --> Log["usage and cost log"]
```

Why not direct model calls from clients:

Client-side direct model calls would expose keys, bypass quota, bypass memory governance, and weaken auditability. JobPal routes model calls through backend services.

## Agent Stack

Current implementation:

- Intent routing: `intent_router.py`.
- Context loading: `context_loader.py`.
- User modeling: `user_model_service.py`.
- Memory: `memory_service.py`.
- RAG: `rag_service.py`.
- Tool service: `agent/tool_service.py` plus `services/tool_calling`.
- Planning: `career_planning_engine.py`.
- Recommendation: `llm_job_recommendation_service.py` and `recommendation_service.py`.
- Composition: `response_composer.py`.

Architecture:

```mermaid
flowchart TD
    Intent --> Context
    Context --> UserModel
    Context --> Memory
    Context --> RAG
    Context --> Tools
    Memory --> Planner
    RAG --> Planner
    Tools --> Planner
    Planner --> Recommendation
    Recommendation --> Composer
    Composer --> Chat
```

Why not LangGraph yet:

The current implementation is a service pipeline rather than a formal graph runtime. That makes it easy to inspect and test with normal Python services. A future LangGraph-style state graph would improve durable checkpoints and branchable workflows, but it should preserve the current typed service contracts.

## Data Stack

The database contains:

- Product account data.
- Public job listing data.
- Private user job/interview/resume/chat sync data.
- Agent memory and tasks.
- RAG knowledge documents and chunks.
- Tool calling runtime records.
- Payment and membership ledgers.
- AI usage and logs.

The naming collision to remember:

- Backend `Job` in `app/models/job.py` is a public scraped job listing.
- iOS `Job` in `JobPal-Ios/JobPal/Models/Job.swift` is a private application-tracking record.
- Backend `UserJob` in `app/models/user_sync.py` is the server-side synced version of the private application record.

## Deployment Stack

Current deployment files show three operational surfaces:

- API server: Docker image running `uvicorn app.main:app`.
- Public edge: nginx example exposing only web pages and narrow public APIs.
- Scraper worker: systemd example running `app.worker.scraper_worker`, separate from the web app, with CPU/memory constraints.

Why split scraper worker:

Scraping has different latency, CPU, memory, retry, and failure characteristics than user-facing API requests. The code supports running the scraper in the web process for development, but deployment files prefer a separate worker.

## Configuration Boundaries

`Settings` currently owns too much, but the intended boundary is visible:

- Backend service configuration belongs on the server.
- Client environment configuration should be centralized per platform.
- Secrets should never live in source defaults.
- Runtime feature flags should be explicit and observable.
- Scraper source selection should be externally controllable.

## Industrial Comparison

OpenAI Agents SDK, Anthropic tool use, LangGraph, and Microsoft AutoGen all push toward explicit tools, structured state, and traceability. JobPal is aligned in principle:

- OpenAI Agents SDK emphasizes tools, handoffs, guardrails, tracing, and agent runs. See [OpenAI Agents SDK docs](https://openai.github.io/openai-agents-python/).
- Anthropic tool use exposes tools through structured schemas and lets Claude request tool execution while the application controls execution. See [Anthropic tool use docs](https://docs.anthropic.com/en/docs/agents-and-tools/tool-use/overview).
- LangGraph focuses on stateful agent workflows, persistence, and controllable graphs. See [LangGraph documentation](https://langchain-ai.github.io/langgraph/).
- Microsoft AutoGen focuses on multi-agent applications, tool execution, and conversation orchestration. See [AutoGen documentation](https://microsoft.github.io/autogen/).

The difference is domain specificity. JobPal has user career state, job data, memories, resumes, interviews, payments, and recommendation feedback. A generic agent framework can host those ideas, but it cannot invent the domain model.

## Summary

JobPal's stack is pragmatic: FastAPI, SQLAlchemy, SwiftUI, ArkTS, DashScope-compatible models, APScheduler, and custom agent services. Its long-term challenge is to preserve this pragmatism while adopting more formal agent runtime ideas: durable state graphs, systematic evaluation, typed tool contracts, explicit privacy controls, and reproducible traces.


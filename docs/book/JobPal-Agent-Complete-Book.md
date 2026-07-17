# JobPal Agent

## From Engineering Implementation to Research Prototype

This single-volume edition was generated from the multi-volume book in `docs/book/`.

---



---

<!-- Source: docs/book/SUMMARY.md -->

# Summary

## Volume 1: System Position and Architecture

1. [Introduction](volume1/01-introduction.md)
2. [Architecture Analysis Report](volume1/02-architecture-analysis-report.md)
3. [Technology Stack and System Boundaries](volume1/03-technology-stack.md)

## Volume 2: Engineering Handbook

1. [Backend API Runtime](volume2/01-backend-api-runtime.md)
2. [AI Runtime, Streaming, and Quota](volume2/02-ai-runtime-streaming-quota.md)
3. [Jojo Agent Orchestration](volume2/03-jojo-agent-orchestration.md)
4. [Memory OS](volume2/04-memory-os.md)
5. [RAG, Knowledge Base, and Tool Calling](volume2/05-rag-knowledge-tooling.md)
6. [Recommendation and Job Intelligence](volume2/06-recommendation-job-intelligence.md)
7. [Job Data, Scraping, Ranking, and Scheduler](volume2/07-job-data-scraper-ranking.md)
8. [Clients: iOS, Harmony, and Web](volume2/08-clients-ios-harmony-web.md)
9. [Deployment, Observability, Security, and Testing](volume2/09-deployment-observability-security.md)

## Volume 3: Research Handbook

1. [Research Positioning](volume3/01-research-positioning.md)
2. [Personalized Career Agent](volume3/02-personalized-career-agent.md)
3. [Career Memory Graph and Agentic RAG](volume3/03-memory-graph-agentic-rag.md)
4. [Planning, Tools, and Recommendation Research](volume3/04-planning-tools-recommendation.md)
5. [Evaluation and Experiments](volume3/05-evaluation-experiments.md)

## Volume 4: Interview Handbook

1. [Interview Strategy](volume4/01-interview-strategy.md)
2. [Backend and Agent Architecture Questions](volume4/02-backend-agent-questions.md)
3. [Memory, RAG, and Recommendation Questions](volume4/03-memory-rag-recommendation-questions.md)
4. [Client, Sync, and Product System Design Questions](volume4/04-frontend-system-design-questions.md)
5. [Research and PhD Interview Questions](volume4/05-research-phd-questions.md)

## Volume 5: Appendix

1. [Glossary](volume5/01-glossary.md)
2. [Paper List](volume5/02-paper-list.md)
3. [100 Interview Questions](volume5/03-100-interview-questions.md)
4. [100 Research Questions](volume5/04-100-research-questions.md)
5. [Learning Roadmap](volume5/05-learning-roadmap.md)
6. [Future Roadmap](volume5/06-future-roadmap.md)

## Alternate Entry Points

- [Engineering index](engineering/README.md)
- [Research index](research/README.md)
- [Interview index](interview/README.md)
- [Appendix index](appendix/README.md)



---

<!-- Source: docs/book/volume1/01-introduction.md -->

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



---

<!-- Source: docs/book/volume1/02-architecture-analysis-report.md -->

# Volume 1, Chapter 2: Architecture Analysis Report

## Overview

This report is the reverse-engineered architecture map of JobPal. It is based on the source tree, backend routers, ORM models, service classes, migrations, tests, native clients, deployment files, and project PRDs.

The central conclusion is simple: JobPal is a local-first career product whose backend is evolving into a personalized agent platform.

## Directory Structure

```text
JobPal-backend/
  app/
    api/routes/              FastAPI route modules
    models/                  SQLAlchemy ORM models
    schemas/                 Pydantic request/response schemas
    services/                AI, agent, RAG, tool, job, payment services
    scraper/                 scraper framework and company configs
    worker/                  standalone scraper worker
    web/                     mounted public web pages
    main.py                  FastAPI app assembly and lifespan
    config.py                Settings and environment configuration
    database.py              SQLAlchemy engine/session wiring
  alembic/versions/          database migrations
  deploy/                    nginx, systemd, supervisor, launchd examples
  scripts/                   ops and local dashboard tooling
  tests/                     unit, integration, route, scraper tests

JobPal-Ios/
  JobPal/
    Models/                  Swift data models
    Services/                API, auth, sync, AI, StoreKit, memory services
    ViewModels/              SwiftUI state and orchestration
    Views/                   product surfaces

JobPal-Harmony/
  entry/src/main/ets/
    models/                  ArkTS data models
    services/                AI, auth, sync, payment, job services
    pages/                   product surfaces
    constants/               colors and config

docs/
  RAG/                       RAG and tool design PRDs
  Tool/                      tool calling design PRD
  memory/                    Jojo memory mechanism note
  planned/                   agent and career planning design documents
```

## Overall Architecture

```mermaid
flowchart LR
    subgraph Clients
        IOS["iOS SwiftUI"]
        Harmony["Harmony ArkTS"]
        Web["Static Web in backend"]
        Dashboard["Local Scraper Dashboard"]
    end

    subgraph Backend["FastAPI Backend"]
        Main["app/main.py"]
        Routers["api/routes"]
        Services["services"]
        Models["models"]
    end

    subgraph AgentRuntime["Jojo Agent Runtime"]
        Router["IntentRouter"]
        Loader["AgentContextLoader"]
        Mem["MemoryService"]
        Rag["RAGService"]
        Tool["ToolService and Tool Calling Runtime"]
        CPE["CareerPlanningEngine"]
        Rec["LLMJobRecommendationService"]
        Compose["ResponseComposer"]
    end

    subgraph DataLayer
        SQL[("SQL DB")]
        Redis[("Redis / memory guard")]
        OSS[("Resume file storage")]
        Logs["Loguru / optional OpenObserve"]
    end

    subgraph Ingestion
        Scraper["Scraper pipeline"]
        Scheduler["APScheduler"]
        External["External job sites"]
    end

    IOS --> Main
    Harmony --> Main
    Web --> Main
    Dashboard --> Routers
    Main --> Routers
    Routers --> Services
    Services --> Models
    Services --> SQL
    Services --> Redis
    Services --> OSS
    Services --> Logs
    Routers --> AgentRuntime
    AgentRuntime --> SQL
    Scheduler --> Scraper
    Scraper --> External
    Scraper --> SQL
```

## Module Dependency Graph

```mermaid
flowchart TD
    Routes["api/routes"] --> Auth["AuthService and dependencies"]
    Routes --> AIService["ai_service.py / ai_service_stream.py"]
    Routes --> JobService["job_service.py"]
    Routes --> Agent["agent/orchestrator.py"]
    Routes --> Payment["payment services and entitlement ledger"]
    Routes --> Sync["sync.py and resume_library.py"]

    Agent --> Intent["intent_router.py"]
    Agent --> Context["context_loader.py"]
    Agent --> Memory["memory_service.py"]
    Agent --> RAG["rag_service.py"]
    Agent --> ToolSvc["agent/tool_service.py"]
    Agent --> Planner["career_planning_engine.py"]
    Agent --> UserModel["user_model_service.py"]
    Agent --> Rec["llm_job_recommendation_service.py"]
    Agent --> Composer["response_composer.py"]

    ToolSvc --> TCE["services/tool_calling"]
    RAG --> KB["knowledge_base_service.py"]
    Rec --> Ranking["job_ranking_service.py"]
    Rec --> Intel["job_intelligence_service.py"]
    JobService --> Quality["job_quality.py"]
    JobService --> Ranking
    Scraper["scraper/pipeline.py"] --> JobService
    Scheduler["scheduler.py"] --> Scraper
```

## Database Schema

The database is SQLAlchemy-based and configured by `JobPal-backend/app/database.py`. SQLite receives `check_same_thread=False`. MySQL receives connection pooling, strict SQL mode, charset, and timeout configuration. The schema spans product data, agent data, knowledge data, payments, sync, and logs.

```mermaid
erDiagram
    users ||--o{ ai_logs : has
    users ||--o{ ai_usage_monthly : has
    users ||--o{ user_jobs : tracks
    users ||--o{ user_interviews : schedules
    users ||--o{ user_resumes : uploads
    users ||--o{ saved_jobs : saves
    users ||--o{ agent_memories : owns
    users ||--o{ agent_memory_events : emits
    users ||--o{ agent_memory_episodes : has
    users ||--o{ agent_feedback : gives
    users ||--o{ agent_tasks : owns
    users ||--o{ payment_orders : pays
    users ||--o{ membership_entitlements : receives

    jobs ||--o{ saved_jobs : saved_as
    jobs ||--o{ job_intelligence : analyzed_as
    jobs ||--o{ job_embeddings : embedded_as
    jobs ||--o{ search_query_logs : returned_from

    agent_memories ||--o{ agent_memory_links : from_or_to
    agent_memories ||--o{ agent_memory_vector_index : indexed_by
    agent_memory_events ||--o{ agent_memory_episodes : grouped_into
    agent_memory_jobs ||--o{ agent_memory_audit_logs : audited_by

    knowledge_sources ||--o{ knowledge_documents : owns
    knowledge_documents ||--o{ knowledge_chunks : split_into

    ai_tools ||--o{ ai_tool_calls : invoked_by
    ai_tool_calls ||--o{ ai_tool_approvals : may_need
    ai_tool_calls ||--o{ ai_agent_traces : traced_by
    ai_tool_calls ||--o{ ai_generated_artifacts : may_create
```

Important tables and files:

- `User`: `JobPal-backend/app/models/user.py`
- `Job`, `JobScrapeLog`, `SearchQueryLog`, `CompanyProfile`: `JobPal-backend/app/models/job.py`
- `UserJob`, `UserInterview`, `UserChatSession`, `UserResume`, `UserMBTIResult`, `SyncMetadata`: `JobPal-backend/app/models/user_sync.py`
- `AgentMemory`, `AgentMemoryEvent`, `AgentMemoryEpisode`, `AgentMemoryLink`, `AgentMemoryJob`, `AgentMemoryVectorIndex`, `AgentMemoryAuditLog`, `AgentFeedback`, `AgentTask`, `JobIntelligence`, `JobEmbedding`: `JobPal-backend/app/models/agent.py`
- `KnowledgeSource`, `KnowledgeDocument`, `KnowledgeChunk`: `JobPal-backend/app/models/knowledge.py`
- `AiTool`, `AiToolCall`, `AiToolApproval`, `AiAgentTrace`, `AiToolCache`, `AiGeneratedArtifact`: `JobPal-backend/app/models/tool_calling.py`
- `PaymentOrder`, `RedeemCode`, `RedeemCodeRedemption`, `MembershipEntitlement`: payment and membership models.

## API Map

```text
/api/health

/api/auth
  check-phone, send-code, login, phone-login, phone-register,
  apple-login, huawei-login, profile, job-intention, change-password,
  update-phone, bind-phone, bind-email, verify-email-code

/api/ai
  /chat, /chat/sync, /chat/usage
  /resume/optimize, /resume/optimize-with-template, /resume/tune-section
  /jd/match, /jd/parse
  /interview/parse
  /stream/*
  /quota

/api/jobs
  list, detail, stats, cities, sources, filter-options, suggest,
  city-check, apply-click, scheduler/status, scheduler/trigger,
  scrape-logs, search-logs

/api/public/jobs
  public list/detail/stats/cities/filter-options/suggest/apply-click,
  public companies, auth/pro/redeem compatibility endpoints

/api/saved-jobs
  save, unsave, list, ids, check, count

/api/sync
  upload, download, metadata, clear

/api/resume-library
  list, upload, patch, sync-profile, download-url, download-file, delete

/api/career-profile
  get/update profile and patch/delete skills, education, experience, projects

/api/agent
  user-model, recommendations/jobs, feedback, tasks

/api/agent/memory
  list, create, search, events, episodes, portrait, context, sync,
  command, maintenance, clear, extract, eval/run, explain, links,
  archive, delete, purge

/api/jojo
  tools, tool-calls, execute, approve, trace, artifacts

/api/admin
  RAG knowledge base management, scraper trigger/tests, link health

/api/payment
  products, create-order, callbacks, verify, apple/huawei sync,
  restore/status, admin grants

/api/redeem-code
  redeem and admin generate/list/revoke/redemptions
```

## Agent Workflow

```mermaid
sequenceDiagram
    participant Client
    participant Chat as chat.py
    participant Orch as AgentOrchestrator
    participant Mem as MemoryService
    participant RAG as RAGService
    participant Tool as ToolService
    participant Plan as CareerPlanningEngine
    participant Rec as LLMJobRecommendationService
    participant Compose as ResponseComposer

    Client->>Chat: POST /api/ai/chat
    Chat->>Orch: run(user, request)
    Orch->>Orch: IntentRouter.route
    Orch->>Orch: AgentContextLoader.load
    Orch->>Mem: record_event(chat_user_message)
    Orch->>Mem: plan_memory_context
    Orch->>RAG: retrieve(query, intent, context, user)
    Orch->>Tool: run_tools(intent, context)
    Orch->>Plan: build plan when needed
    Plan->>Tool: run_plan_tools when needed
    Orch->>Mem: suggest and persist memory decisions
    Orch->>Rec: rank real job candidate pool
    Orch->>Compose: compose structured response
    Compose-->>Orch: cards, evidence, next actions
    Orch-->>Chat: agent trace and structured response
    Chat-->>Client: SSE progress, content, done
```

## Memory Workflow

```mermaid
flowchart TD
    Event["Client/backend behavior"] --> Normalize["normalize_event"]
    Normalize --> Guard["privacy and sensitive guard"]
    Guard --> Store["AgentMemoryEvent"]
    Store --> Episode["attach to AgentMemoryEpisode"]
    Episode --> Extract["deterministic or LLM memory suggestions"]
    Extract --> Policy["autosave / candidate / block"]
    Policy --> Memory["AgentMemory note"]
    Memory --> Vector["AgentMemoryVectorIndex"]
    Memory --> Link["AgentMemoryLink"]
    Memory --> Audit["AgentMemoryAuditLog"]
    Vector --> Retrieve["search_memory and plan_memory_context"]
    Retrieve --> Prompt["memory prompt sections"]
    Prompt --> Answer["Jojo response"]
    Answer --> Reinforce["reinforce cited memories"]
```

Key implementation: `JobPal-backend/app/services/agent/memory_service.py`.

## RAG Workflow

```mermaid
flowchart LR
    Query["User query and intent"] --> Types["knowledge_types_for_intent"]
    Types --> Access["ACL: public/private/current user"]
    Access --> Expand["query expansion from selected job/profile"]
    Expand --> Jobs["retrieve_jobs"]
    Expand --> Companies["retrieve_companies"]
    Expand --> KB["retrieve_knowledge"]
    Expand --> Private["retrieve_user_private_context"]
    Expand --> Memories["retrieve_memories"]
    Expand --> Tasks["retrieve_task_state"]
    Jobs --> Rerank["rerank and dedupe"]
    Companies --> Rerank
    KB --> Rerank
    Private --> Rerank
    Memories --> Rerank
    Tasks --> Rerank
    Rerank --> Budget["context budget selection"]
    Budget --> Evidence["items, citations, warnings, metadata"]
```

Key implementation: `JobPal-backend/app/services/rag_service.py`.

## Recommendation Workflow

```mermaid
flowchart TD
    User["User"] --> Model["CareerUserModelService.build"]
    Model --> Exclude["Recent negative feedback exclusions"]
    Exclude --> Rank["job_ranking_service.search_and_rank"]
    Rank --> Intel["JobIntelligenceService.analyze and score_fit"]
    Intel --> Blend["0.72 personalized + 0.28 base ranking"]
    Blend --> Cards["Recommendation cards"]
    Cards --> Feedback["AgentFeedback"]
    Feedback --> Model

    AgentReq["Jojo requested recommendations"] --> Pool["job.search real candidate pool"]
    Pool --> LLMPrompt["LLMJobRecommendationService prompt"]
    LLMPrompt --> Validate["validate job_id, count, city, no duplicates, no unknown company"]
    Validate --> Structured["grounded recommendation cards"]
```

The system has two related paths:

- Deterministic/personalized recommendation in `recommendation_service.py`.
- LLM-grounded recommendation in `llm_job_recommendation_service.py`, constrained to real job IDs.

## Planning Workflow

```mermaid
flowchart TD
    Intent["career_planning or related intent"] --> Build["CareerPlanningEngine.build"]
    Build --> Goal["goal understanding"]
    Goal --> State["career_state"]
    State --> Templates["task templates"]
    Templates --> Graph["nodes and edges"]
    Graph --> Current["select current task"]
    Current --> Exec["execution_plan with required tools"]
    Exec --> Persist["sync AgentTask"]
    Persist --> Explain["plan summary and next actions"]
```

Key implementation: `JobPal-backend/app/services/agent/career_planning_engine.py`.

## Tool Workflow

```mermaid
stateDiagram-v2
    [*] --> Requested
    Requested --> Validated: JSON schema ok
    Requested --> Failed: schema invalid
    Validated --> Denied: policy denies
    Validated --> ApprovalRequired: risk or side effect requires approval
    Validated --> Executable: allowed
    ApprovalRequired --> Approved
    ApprovalRequired --> Rejected
    Approved --> Executable
    Executable --> CacheHit
    Executable --> Running
    Running --> Succeeded
    Running --> Failed
    Succeeded --> Traced
    Failed --> Traced
    CacheHit --> Traced
    Traced --> [*]
```

Key implementation: `JobPal-backend/app/services/tool_calling`.

## Prompt Workflow

Prompts live mainly in `JobPal-backend/app/services/prompts.py`. The central prompt identity is Jojo: a clear-headed job-search senior sister and AI career agent. Prompt construction happens in two layers:

1. Static persona and task prompts: resume optimization, JD matching, JD parsing, interview parsing, persona styles.
2. Dynamic agent context: `ResponseComposer.render_agent_prompt_context` injects RAG evidence, memory context, plan, tools, user model, profile/resume context, and recommendation status.

The design choice is conservative: JobPal does not let the model browse the database directly. It feeds the model curated, structured context and tool results.

## Streaming Workflow

```mermaid
sequenceDiagram
    participant Client
    participant Chat as chat.py
    participant Agent as Agent setup
    participant Model as QwenCompatibleClient
    participant Rate as RateLimiter

    Client->>Chat: POST /api/ai/chat
    Chat-->>Client: SSE progress: load_context
    Chat->>Agent: run orchestrator
    Chat-->>Client: SSE progress: retrieve_evidence / execute_tools
    Chat->>Rate: select model and check quota
    Chat->>Model: stream_chat(messages)
    Model-->>Chat: content chunks
    Chat-->>Client: event: message
    Model-->>Chat: final usage
    Chat->>Rate: log usage and cost
    Chat-->>Client: event: done with usage and agent_trace
```

Key files: `chat.py`, `stream.py`, `ai_service_stream.py`, `qwen_compatible_client.py`, `rate_limiter.py`.

## Deployment Architecture

```mermaid
flowchart TD
    Nginx["nginx public edge"] --> Web["/, /jobs, /login, /web-assets"]
    Nginx --> PublicAPI["/api/public/jobs and limited auth/payment/redeem paths"]
    Nginx -. blocks .-> InternalAPI["most /api paths"]

    Uvicorn["Docker uvicorn app.main:app"] --> DB[("SQL DB")]
    Uvicorn --> Redis[("Redis optional")]
    Uvicorn --> OSS["Object storage or local resume files"]
    Worker["systemd scraper worker"] --> DB
    Worker --> External["job sources"]
    Worker --> Logs["worker logs"]
    Uvicorn --> Logs
```

Deployment artifacts:

- `JobPal-backend/Dockerfile`
- `JobPal-backend/deploy/nginx/jobpal.dev.conf.example`
- `JobPal-backend/deploy/systemd/jobpal-scraper-worker.service.example`
- `JobPal-backend/app/worker/scraper_worker.py`

## Configuration System

`JobPal-backend/app/config.py` contains the `Settings` class. It configures database, SSH tunnel, DashScope, model names/pricing, public job anti-crawler limits, JWT/admin auth, SMS, email, OSS/local resume storage, Huawei payment, OpenObserve, scraper schedules, scraper batches, runtime guardrails, health checks, budgets, memory maintenance, and company pool defaults.

Strength: one typed object gives the system a single configuration entry point.

Weakness: the class is too broad, contains sensitive defaults, and mixes local development, production, scraper, AI, auth, payment, and observability concerns. A production-grade version should split config into domain-specific settings and use secret references.

## Current Strengths

- Strong backend decomposition by routers, services, models, and schemas.
- Jojo agent has a real orchestration pipeline rather than a single prompt.
- Memory OS uses events, episodes, long-term notes, links, vector indexes, audit logs, lifecycle states, and maintenance jobs.
- RAG is ACL-aware and budget-aware, and it returns warnings and citations.
- Tool calling includes registry, policy, approvals, execution, cache, idempotency, and traces.
- Job recommendation is grounded in real jobs and validates LLM output before showing cards.
- Job search has deterministic ranking, city logic, quality gates, link health, and feedback hooks.
- Scraper runtime has locks, progress state, low-load mode, circuit-breaker-style state, and a standalone worker.
- iOS client is local-first and has rich card/action UX.
- Tests cover agentic RAG, tool calling, recommendation cards, job ranking, memory behavior, public routes, link health, resume guardrails, payment, scheduler runtime, and web pages.

## Current Weaknesses

- Secrets and production-looking values are present in config and env files.
- Schema creation and migrations coexist in a way that can hide migration drift.
- `alembic/env.py` does not import every model family.
- URL configuration is duplicated across clients and sometimes inconsistent.
- iOS and Harmony agent capabilities are not at parity.
- Some debug and local artifacts live in the repository.
- The global exception handler hides server details from clients, which is user-safe but can reduce structured error observability if not paired with robust traces.
- Some debug printing logs AI request or response content. This should be reviewed for privacy.
- Hash embeddings are a useful fallback, not a semantic retrieval solution.
- In-memory rate limiting fallback is not cross-process.
- The local scraper dashboard is powerful but broad, mixing ops, product, admin, and debug surfaces.
- Company scraper config is very large and would benefit from validation and generated documentation.

## Technical Debt

1. Secret management: move secrets out of code/default env and enforce startup validation.
2. Schema ownership: choose Alembic as the production source of truth and narrow `create_all`.
3. Config modularity: split settings into auth, AI, scraper, payment, storage, observability, jobs, and memory.
4. Client config: centralize backend URL and environment selection in iOS and Harmony.
5. Cross-client agent contract: define shared card/action/memory schemas for iOS, Harmony, and web.
6. Evaluation: unify memory eval, recommendation eval, tool eval, RAG eval, and end-to-end career outcome metrics.
7. Observability: add trace IDs across SSE, tool calls, RAG retrieval, memory writes, and recommendation cards.
8. Privacy: reduce raw content logging, add retention controls, and document data deletion.
9. Sync: complete conflict resolution for Harmony cloud sync and align with backend sync semantics.
10. Scraper governance: validate company configs, record per-source data quality, and isolate broken sources automatically.

## Research Opportunities

- Career Memory Graph: treat `AgentMemoryEvent`, `AgentMemoryEpisode`, `AgentMemory`, and `AgentMemoryLink` as a dynamic user modeling graph.
- Agentic RAG: study retrieval planning across public job data, private user data, memory, and task state.
- Hierarchical Planning: evaluate how career task graphs improve user retention and outcome quality.
- Tool Governance: measure human approval policies for high-impact career actions.
- LLM Recommendation: compare grounded LLM reranking against collaborative filtering, content-based ranking, and two-stage neural recommenders.
- Feedback Learning: model explicit and implicit feedback from save, unsave, view, apply-click, and ignore events.
- Memory Evolution: study reinforcement, decay, contradiction, supersession, and user edits.
- Cross-client Personalization: evaluate how local session memory and backend authoritative memory interact.

## Summary

JobPal is a serious prototype because it does not stop at chat. The system connects memory, RAG, tools, planning, recommendation, job ingestion, client state, and user feedback. Its main weakness is not lack of ambition. Its main weakness is consolidation: configuration, schema governance, evaluation, and cross-client contracts need to mature so the agent architecture can scale safely.



---

<!-- Source: docs/book/volume1/03-technology-stack.md -->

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



---

<!-- Source: docs/book/volume2/01-backend-api-runtime.md -->

# Volume 2, Chapter 1: Backend API Runtime

## Overview

The backend runtime is the center of JobPal. It exposes product APIs, AI APIs, public job APIs, agent APIs, memory APIs, payment APIs, and admin/ops APIs. Its entry point is `JobPal-backend/app/main.py`.

This chapter explains how the backend starts, routes requests, handles errors, configures middleware, opens database sessions, and separates user-facing APIs from operational surfaces.

## Current Implementation

`main.py` defines a `FastAPI` application titled `JobPal AI Backend`. During lifespan startup it:

- Logs service startup.
- Calls `Base.metadata.create_all(bind=engine)`.
- Starts `JobScrapeScheduler` if scraper settings allow the web process to run it.
- Starts the memory maintenance scheduler if memory maintenance settings allow the web process to run it.
- Shuts both schedulers down during lifespan exit.

The routers included under `/api` are:

- `health`, `resume`, `resume_library`, `jd`, `interview`, `usage`, `stream`, `chat`
- `auth`, `ocr`, `sync`, `payment`, `redeem_code`
- `career_profile`, `job`, `public_job`, `admin`, `saved_jobs`
- `agent_memory`, `agent`, `jojo_tools`

Web pages are served by route functions for `/`, `/jobs`, `/login`, and `/favicon.ico`, with static assets mounted at `/web-assets`.

## Code Analysis

Important files:

- `JobPal-backend/app/main.py`: application assembly, routers, middleware, lifespan, exception handlers.
- `JobPal-backend/app/database.py`: engine, sessions, `get_db`, `DBSessionContext`.
- `JobPal-backend/app/config.py`: `Settings`.
- `JobPal-backend/app/middleware/request_id.py`: request ID and trace headers.
- `JobPal-backend/app/services/public_api_guard.py`: public job rate and abuse controls.

The backend is route-first. Each route module owns HTTP shape and dependency injection, while service modules own reusable behavior. For example:

- `api/routes/job.py` delegates search to job/ranking services.
- `api/routes/chat.py` delegates model calls, memory context, and agent orchestration.
- `api/routes/agent_memory.py` delegates memory operations to `MemoryService`.
- `api/routes/jojo_tools.py` delegates runtime execution to tool-calling services.

## Architecture

```mermaid
flowchart TD
    Client["Client request"] --> Middleware["CORS, gzip, public guard, static cache, request ID"]
    Middleware --> Router["FastAPI router"]
    Router --> Dependencies["auth and get_db dependencies"]
    Dependencies --> Service["service layer"]
    Service --> Model["ORM models"]
    Model --> DB[("SQL database")]
    Service --> External["DashScope / SMS / payment / storage"]
    Service --> Response["JSON or SSE response"]
    Response --> Middleware
    Middleware --> Client
```

## Workflow

A normal JSON request follows this path:

1. Middleware attaches request IDs and applies CORS/gzip/public guard logic.
2. FastAPI dispatches to a route function.
3. Dependencies resolve `db: Session` and current user when needed.
4. The route validates request body via Pydantic schemas or manual checks.
5. The route delegates to services.
6. Services read/write SQLAlchemy models.
7. The route returns JSON or raises `HTTPException`.
8. Exception handlers convert failures to consistent responses.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant C as Client
    participant M as Middleware
    participant R as Route
    participant D as DB Session
    participant S as Service
    participant DB as Database

    C->>M: HTTP request
    M->>R: request with X-Request-ID
    R->>D: get_db dependency
    R->>S: service call
    S->>DB: query or write
    DB-->>S: rows
    S-->>R: domain result
    R-->>M: response
    M-->>C: response with trace headers
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Received
    Received --> Authenticated: token valid or public route
    Received --> Rejected: auth/rate/public guard failure
    Authenticated --> Validated: body/query ok
    Validated --> Executed: service succeeds
    Validated --> ClientError: validation or domain error
    Executed --> Serialized
    Serialized --> [*]
    ClientError --> [*]
    Rejected --> [*]
```

## Important Classes and Interfaces

- `Settings` in `config.py`: typed configuration object.
- `SessionLocal` and `Base` in `database.py`: SQLAlchemy session factory and declarative base.
- `RequestIDMiddleware`: request ID propagation.
- `PublicApiLimitExceeded`: public job guard exception.
- Route-level dependencies such as auth helpers in `auth.py`.

## Database Schema

The backend uses one SQL database for most durable state. This is convenient for development and cross-module joins, but it means operational discipline matters. Agent memory, job listings, payments, tool calls, and sync data all share the same database engine.

## API Map

See [Volume 1, Chapter 2](../volume1/02-architecture-analysis-report.md#api-map) for the full route map. The runtime itself does not privilege AI over non-AI endpoints: all routers are mounted in one FastAPI process.

## Prompt Analysis

The backend runtime does not build prompts directly except through AI routes and agent services. This is a healthy boundary. Prompt construction should remain in `prompts.py`, `chat.py`, `response_composer.py`, and task-specific AI services rather than leaking into route setup.

## Algorithm

The runtime algorithm is request dispatch:

```text
receive -> identify -> guard -> validate -> execute service -> persist -> serialize -> log
```

Complexity is dominated by downstream services. The routing layer should stay O(1) relative to database size.

## Trade-offs

Why one FastAPI app:

- It keeps development simple.
- Shared auth/session/config are easy.
- Cross-feature integration is straightforward.

Why this becomes risky:

- AI streaming, job search, payments, memory writes, admin routes, and scheduler startup all share process risk.
- A slow or blocking operation can affect unrelated APIs.
- The app assembly can become a hidden dependency hub.

Best evolution: keep the API app modular while moving long-running work to workers and keeping public edge exposure narrow.

## Alternative Designs

- Microservices: separate auth, jobs, agent, scraper, and payment. This improves isolation but increases operational complexity.
- Modular monolith: current direction. Keep one deployable backend while enforcing internal boundaries.
- Serverless functions: poor fit for long SSE, scheduler, and scraper lifecycle.

JobPal should remain a modular monolith until traffic, team size, or failure isolation forces a split.

## Performance

The runtime uses gzip and database pooling for MySQL. SQLite support is useful locally but should not be treated as production parity for concurrent agent workloads. Public job routes have anti-crawler guards, but in-memory fallback rate limiting is per-process.

## Security

Positive:

- Request IDs aid auditability.
- Public job guard limits unauthenticated scraping pressure.
- nginx example exposes only a narrow public subset.
- Auth dependencies protect private APIs.

Risks:

- Sensitive defaults in configuration.
- Broad exception handling can hide error classes unless logs/traces are robust.
- Debug printing of raw AI content should be reviewed.
- Admin routes require careful deployment gating.

## Failure Cases

- Scheduler starts inside web process unintentionally.
- Database schema drift from migration and `create_all` coexistence.
- Redis unavailable, so public guard falls back to in-memory behavior.
- Static web page path missing or stale.
- Broad exception handler returns generic failure while logs are incomplete.

## Optimization

1. Make scheduler-in-web false by default for production.
2. Add startup checks for required secrets and environment mode.
3. Emit structured logs with route, user, request ID, and trace ID.
4. Add per-router health and dependency checks.
5. Make public guard backend explicit: Redis required in production.

## Future Evolution

How OpenAI would likely solve this: separate the agent run abstraction from HTTP route mechanics, attach traces to every run, and treat tools/retrieval/model calls as observable spans.

How Anthropic would likely solve this: keep the application in charge of tool execution and emphasize explicit context boundaries.

How LangGraph would solve this: represent agent routes as state graphs with checkpoints, retries, and resumable nodes.

How AutoGen would solve this: express parts of Jojo as cooperating agents and tool executors, while the app still owns persistence and permissions.

JobPal should adopt explicit run IDs and span records across chat, RAG, memory, tools, and recommendation before changing frameworks.

## Related Papers

- ReAct: reasoning and acting with language models.
- Toolformer: self-supervised tool-use learning.
- Reflexion: verbal reinforcement learning for language agents.
- Generative Agents: memory and behavior simulation.

## Industrial Comparison

Generic agent platforms provide run management and tool abstractions. JobPal provides domain state: resumes, applications, interviews, jobs, memories, and career task graphs. The durable domain model is the moat.

## Research Opportunities

- Can request traces predict agent failure before user-visible errors?
- Can route-level latency and memory/RAG/tool spans become training data for planner improvement?
- Can public guard signals become recommendation-quality signals without violating privacy?

## Interview Questions

Easy: Why does JobPal use FastAPI?

Expected answer: It provides typed route definitions, dependency injection, async support, and clean router modularity for a Python backend with many APIs.

Medium: Why is `Base.metadata.create_all` risky in production?

Expected answer: It can silently create or alter expectations outside migration review. Production schema should be governed by migrations.

Hard: How would you split this backend if traffic grows?

Excellent answer: First split workers from web, then isolate scraper and AI/model-heavy paths, then consider separating public job read APIs from private agent/memory APIs. Keep auth and shared schema contracts explicit before introducing service boundaries.

## Summary

The backend runtime is a modular monolith. That is the right current shape, but it must be disciplined: migrations own schema, workers own long-running jobs, secrets stay out of code, and agent traces become first-class operational data.



---

<!-- Source: docs/book/volume2/02-ai-runtime-streaming-quota.md -->

# Volume 2, Chapter 2: AI Runtime, Streaming, and Quota

## Overview

JobPal has two AI execution modes:

- Task APIs for resume optimization, JD matching, JD parsing, and interview parsing.
- Jojo chat APIs for streaming conversational agent behavior.

The implementation spans `ai_service.py`, `ai_service_stream.py`, `qwen_compatible_client.py`, `rate_limiter.py`, `prompts.py`, `chat.py`, `stream.py`, and `usage.py`.

## Current Implementation

`QwenCompatibleClient` sends requests to DashScope's OpenAI-compatible endpoint. It supports normal chat calls and streaming chat calls. The stream parser yields content chunks and a final done event with usage metadata when available.

`AIService` implements task-specific calls:

- `optimize_resume`
- `tune_resume_section`
- `match_jd`
- `match_jd_infer`
- `parse_jd`
- `parse_interview`
- `split_jd`

`RateLimiter` checks monthly call and cost quotas and logs usage into `AILog` and `AIUsageMonthly`.

`chat.py` implements the highest-complexity path: persona prompt construction, context summary parsing, optional URL content fetch, Jojo agent setup, SSE progress events, streaming model output, usage logging, and memory reinforcement.

## Code Analysis

Important files:

- `JobPal-backend/app/services/ai_service.py`
- `JobPal-backend/app/services/ai_service_stream.py`
- `JobPal-backend/app/services/qwen_compatible_client.py`
- `JobPal-backend/app/services/rate_limiter.py`
- `JobPal-backend/app/services/prompts.py`
- `JobPal-backend/app/api/routes/chat.py`
- `JobPal-backend/app/api/routes/stream.py`
- `JobPal-backend/app/api/routes/usage.py`

Input guardrails in `ai_service.py` include sanitization, prompt-injection pattern scoring, and untrusted-block wrappers. Resume optimization rejects extremely high-risk input and validates that model output contains expected structures.

## Architecture

```mermaid
flowchart TD
    Request["AI route request"] --> Auth["current user / pro check"]
    Auth --> Rate["RateLimiter.check_limit and select_model_for_user"]
    Rate --> Prompt["prompts.py plus request context"]
    Prompt --> Guard["input sanitizer and injection guard"]
    Guard --> Model["QwenCompatibleClient"]
    Model --> Parse["JSON parser or SSE parser"]
    Parse --> Validate["schema and fallback validation"]
    Validate --> Log["AILog and AIUsageMonthly"]
    Log --> Response["JSON or SSE"]
```

## Workflow

Task API flow:

1. Route receives JSON.
2. User and quota are checked.
3. Service sanitizes and wraps untrusted text.
4. Prompt is built.
5. Model is called.
6. JSON is parsed and validated.
7. Usage is logged.
8. Response returns typed fields.

Chat SSE flow:

1. Route receives `ChatRequest`.
2. If agent mode is enabled, `stream_chat_with_agent_setup` emits progress events while `AgentOrchestrator` builds trace.
3. Chat messages are assembled from persona, context summary, agent prompt context, and recent history.
4. `RateLimiter` selects a model and checks limits.
5. `QwenCompatibleClient.stream_chat` emits chunks.
6. `AgentActionBlockFilter` strips internal action blocks.
7. Final usage is logged and cited memories can be reinforced.
8. Client receives `done` with usage and `agent_trace`.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Client
    participant Route as chat.py
    participant Agent as AgentOrchestrator
    participant Rate as RateLimiter
    participant Model as QwenCompatibleClient
    participant DB as Usage tables

    Client->>Route: POST /api/ai/chat
    Route-->>Client: SSE progress: load_context
    Route->>Agent: run when agent_mode
    Agent-->>Route: trace and structured response
    Route->>Rate: select model and check limits
    Route->>Model: stream_chat
    Model-->>Route: content chunks
    Route-->>Client: event: message
    Model-->>Route: final usage
    Route->>DB: log AILog and AIUsageMonthly
    Route-->>Client: event: done
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Received
    Received --> Guarded
    Guarded --> Blocked: injection risk too high
    Guarded --> QuotaChecked
    QuotaChecked --> RateLimited
    QuotaChecked --> Prompted
    Prompted --> Streaming
    Streaming --> PartialOutput
    PartialOutput --> Streaming
    Streaming --> Done
    Streaming --> ModelError
    Done --> UsageLogged
    UsageLogged --> [*]
```

## Important Classes and Interfaces

- `QwenCompatibleClient`: model transport and stream parser.
- `AIService`: task-specific AI service.
- `RateLimiter`: quota and cost enforcement.
- `AgentActionBlockFilter`: strips internal action syntax from streamed output.
- `ChatRequest`, `ChatHistoryItem`, and response event shapes in route/schema code.

## Database Schema

- `AILog` records individual AI calls.
- `AIUsageMonthly` records monthly aggregate usage and cost.

This schema is deliberately coarse. It is enough for quota, cost, and troubleshooting, but not enough for research-grade model evaluation. A future eval system should store task type, trace ID, prompt version, retrieval IDs, tool IDs, and output quality labels.

## Prompt Analysis

`prompts.py` defines:

- `AI_ASSISTANT_BASE_PROMPT`: Jojo role and response constraints.
- `PERSONA_PROMPT_CONFIG`: persona-specific style, relationship, judgment, and push behavior.
- Task prompts for resume optimization, JD match, JD parse, interview parse, JD split, and job title parse.

The base prompt asks Jojo to use uploaded resume, profile, and memory context when available, keep answers concise, and avoid internal action blocks in visible responses. The code also strips action blocks as a runtime defense.

## Algorithm

Streaming algorithm:

```text
prepare context -> choose model -> call stream -> parse chunks -> filter internal syntax -> emit SSE -> log usage
```

Resume/JD/interview JSON algorithm:

```text
sanitize input -> prompt model -> parse JSON -> repair limited format issues -> validate required fields -> return schema
```

## Complexity

The AI runtime is I/O-bound. Complexity depends on:

- Prompt length.
- Context summary size.
- RAG/memory/tool trace size.
- Model latency.
- Streaming chunk count.

The important engineering constraint is context budget, not CPU complexity.

## Trade-offs

Why use Qwen-compatible OpenAI-style transport:

- It gives familiar request/response semantics.
- It keeps future provider migration possible.
- It works for streaming and JSON outputs.

Why task APIs remain separate from Jojo chat:

- Resume/JD/interview tasks need strict JSON schemas.
- Chat needs conversational state and SSE.
- Quota and Pro-gating differ by task.

Why not let the model directly decide all actions:

- Career actions can affect user applications and privacy.
- JobPal needs validation, approval, and traceability.

## Alternative Designs

- Use OpenAI Responses API and Agents SDK as the primary runtime. This would improve standard tracing and tool abstractions but requires provider migration and schema updates.
- Use Anthropic Messages with tool use. This would preserve application-controlled tools and strong context discipline.
- Use LangGraph for chat orchestration. This would make Jojo's steps explicit state nodes.
- Keep current custom pipeline. This is simplest while JobPal's domain model is still changing.

## Performance

Streaming improves perceived latency. `stream_chat_with_agent_setup` emits progress before final model output, which tells clients that context, evidence, and tools are being prepared.

Risk: heavy agent setup before model streaming can still delay meaningful content. The next optimization is span-level timing and parallel retrieval/tool execution where safe.

## Security

Positive:

- Inputs are sanitized for task APIs.
- Prompt injection patterns are scored.
- Internal action blocks are filtered from streaming output.
- Quota enforcement is server-side.

Risks:

- Debug logs can expose response/request fragments.
- Prompt-injection detection is heuristic.
- User-provided URLs are fetched in chat context; URL fetch policy should remain strict.
- Model output JSON repair can hide schema drift if not monitored.

## Failure Cases

- Model returns non-JSON for strict task.
- Stream ends without usage.
- Client disconnects mid-stream.
- Quota logged after partial output failure.
- Persona prompt conflicts with task prompt.
- Agent trace exists but model output ignores it.

## Optimization

1. Add prompt version IDs to every AI log.
2. Add structured span timing for context loading, memory, RAG, tools, model first-token, and final usage.
3. Add eval fixtures for each task prompt.
4. Move debug content logging behind a redaction-aware logger.
5. Add fallback prompt for JSON-only retry with minimal context.

## Future Evolution

OpenAI-style evolution: adopt a first-class run object with tool spans, retrieval spans, model spans, and streaming events.

Anthropic-style evolution: keep tools application-controlled, provide XML/structured context boundaries, and strongly separate untrusted content.

LangGraph-style evolution: model chat as a graph with nodes for context, memory, RAG, tool, model, and post-processing.

AutoGen-style evolution: split resume, interview, job search, and planner into agents, but only after single-agent traces are reliable.

## Related Papers

- ReAct: interleaving reasoning and acting.
- Toolformer: learning to call tools.
- Self-RAG: retrieve, generate, and critique.
- Reflexion: iterative agent feedback.

## Industrial Comparison

OpenAI, Anthropic, LangGraph, and AutoGen all make tool calls and traces explicit. JobPal's current runtime has the raw ingredients but should formalize them into durable run records before pursuing multi-agent complexity.

## Research Opportunities

- How does progress streaming affect user trust in agentic workflows?
- Can prompt-injection risk scoring be learned from resume/JD attacks?
- Can cost-aware model routing preserve answer quality for career tasks?
- What prompt/context sections most affect recommendation conversion?

## Interview Questions

Easy: Why stream Jojo responses?

Expected answer: It reduces perceived latency and lets the client show progress while context retrieval and model generation happen.

Medium: Why are resume optimization and chat separate paths?

Expected answer: Resume optimization needs stricter schema validation and task-specific prompts, while chat needs conversation state, persona, memory, RAG, and streaming.

Hard: How would you make model outputs reproducibly evaluable?

Excellent answer: Add prompt versions, trace IDs, retrieval/tool inputs, model name, temperature, output schema version, gold labels, and replayable fixtures. Then run regression evals before prompt/model changes.

## Summary

JobPal's AI runtime is practical and feature-rich. Its next maturity step is not more prompts; it is observability, prompt versioning, privacy-aware logging, and systematic evaluation.



---

<!-- Source: docs/book/volume2/03-jojo-agent-orchestration.md -->

# Volume 2, Chapter 3: Jojo Agent Orchestration

## Overview

Jojo's backend agent is implemented in `JobPal-backend/app/services/agent/orchestrator.py`. It is the bridge between product state and language-model behavior.

Jojo does not begin by asking the model what to do. It first builds a structured view of the user, intent, memory, evidence, tools, career plan, and real job candidates. Only then does response generation happen.

## Current Implementation

`AgentOrchestrator.__init__` creates:

- `AgentContextLoader`
- `MemoryService`
- `RAGService`
- `ToolService`
- `LLMJobRecommendationService`
- `CareerUserModelService`
- `CareerPlanningEngine`

`AgentOrchestrator.run(user, request)` performs:

1. `IntentRouter.route(request)`.
2. Small-talk short circuit when appropriate.
3. Requested recommendation count detection.
4. `AgentContextLoader.load`.
5. `CareerUserModelService.build`.
6. Memory event recording for `chat_user_message`.
7. Memory command handling when intent is `memory_update`.
8. Memory context planning.
9. RAG retrieval.
10. Tool execution.
11. Career planning when needed.
12. Memory suggestion extraction and persistence.
13. Agent plan generation.
14. Profile/resume context extraction.
15. LLM job recommendation over real candidate pool.
16. Structured response composition.
17. Trace return.

## Code Analysis

Important files:

- `orchestrator.py`: high-level run pipeline.
- `intent_router.py`: rule-based intent routing and required tools/context.
- `context_loader.py`: account profile, resume library, synced jobs/interviews/resumes, saved jobs.
- `planner.py`: `AgentPlanner.plan`.
- `career_planning_engine.py`: career task graph generation.
- `response_composer.py`: card and prompt-context composition.
- `user_model_service.py`: compact user model.
- `llm_job_recommendation_service.py`: grounded LLM job recommendation.

## Architecture

```mermaid
flowchart TD
    Request["AgentRequest"] --> Intent["IntentRouter"]
    Intent --> Context["AgentContextLoader"]
    Context --> UserModel["CareerUserModelService"]
    UserModel --> Memory["MemoryService.plan_memory_context"]
    Memory --> RAG["RAGService.retrieve"]
    RAG --> Tools["ToolService.run_tools"]
    Tools --> Planner["CareerPlanningEngine"]
    Planner --> Decisions["Memory suggestions and decisions"]
    Decisions --> AgentPlan["AgentPlanner.plan"]
    AgentPlan --> Recs["LLMJobRecommendationService"]
    Recs --> Compose["ResponseComposer.compose"]
    Compose --> Trace["Agent trace and structured_response"]
```

## Workflow

The agent workflow is intentionally deterministic at the top. Intent, context loading, memory retrieval, RAG retrieval, tool selection, and recommendation validation are application code. The LLM is not trusted to invent hidden state.

This answers the most important engineering question: why build an orchestrator instead of one giant prompt?

Because JobPal has real data and real actions. A giant prompt cannot enforce job ID validity, memory lifecycle, tool approvals, private-source ACLs, or feedback loops.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant User
    participant Route as chat.py
    participant Orch as AgentOrchestrator
    participant Intent as IntentRouter
    participant Ctx as ContextLoader
    participant Mem as MemoryService
    participant RAG as RAGService
    participant Tool as ToolService
    participant CPE as CareerPlanningEngine
    participant Rec as Recommendation
    participant Compose as ResponseComposer

    User->>Route: message
    Route->>Orch: run
    Orch->>Intent: route
    Orch->>Ctx: load user context
    Orch->>Mem: record event and retrieve memory context
    Orch->>RAG: retrieve evidence
    Orch->>Tool: run intent tools
    Orch->>CPE: build task graph if needed
    Orch->>Rec: recommend real jobs if requested
    Orch->>Compose: compose cards and prompt sections
    Compose-->>Route: trace
    Route-->>User: streamed answer
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Routed
    Routed --> SmallTalkDone: small_talk
    Routed --> ContextLoaded
    ContextLoaded --> MemoryCommand: memory_update
    MemoryCommand --> Composed
    ContextLoaded --> MemoryPlanned
    MemoryPlanned --> EvidenceRetrieved
    EvidenceRetrieved --> ToolsRun
    ToolsRun --> CareerPlanned
    CareerPlanned --> MemoryDecisions
    MemoryDecisions --> Recommendations
    Recommendations --> Composed
    SmallTalkDone --> [*]
    Composed --> [*]
```

## Important Classes and Interfaces

- `AgentOrchestrator`: main pipeline.
- `IntentRouter`: maps text/scene to intent, required context, and tool aliases.
- `AgentContextLoader`: bridges account/sync/resume/saved-job data into agent context.
- `AgentPlanner`: turns intent and tool results into high-level plan steps.
- `ResponseComposer`: produces structured cards and prompt context.
- `CareerPlanningEngine`: builds career task graphs.

## Database Schema

The orchestrator reads and writes across:

- `users`
- `user_jobs`, `user_interviews`, `user_resumes`
- `saved_jobs`
- `agent_memory_events`, `agent_memories`, `agent_memory_episodes`
- `agent_tasks`
- `agent_feedback`
- `jobs`, `job_intelligence`, `job_embeddings`

This is why the agent must live server-side.

## Prompt Analysis

`ResponseComposer.render_agent_prompt_context(trace)` builds structured prompt sections:

- Agentic RAG context.
- Plan.
- Memory context.
- User model.
- Profile and resume context.
- Evidence.
- Tools.
- Recommendation status.
- Career planning context.

This is stronger than stuffing raw JSON into the prompt. It lets future evals measure which context section mattered.

## Algorithm

```text
route intent
load context
build user model
record event
retrieve memory
retrieve RAG evidence
execute tools
build career plan
persist memory decisions
generate agent plan
rank real job candidates
compose structured response
return trace
```

## Complexity

The orchestrator is a fan-out/fan-in pipeline. Latency is the sum of:

- database context loading
- memory retrieval
- RAG retrieval
- tool execution
- optional planning
- optional LLM recommendation

Some steps can be parallelized, but writes that create evidence or audit logs should remain ordered.

## Trade-offs

Why rule-first intent routing:

- Fast.
- Predictable.
- Easy to test.
- Avoids model calls for obvious actions.

Why it can fail:

- Keyword rules miss subtle user intent.
- Multilingual phrasing can drift.
- The iOS client also has deterministic shortcuts, creating duplicate routing logic.

Why keep response cards:

- The mobile app can act on structured actions.
- Recommendations are inspectable.
- Memory approvals and job actions can be rendered safely.

## Alternative Designs

- LLM-only router: flexible but less predictable and more expensive.
- LangGraph state graph: more explicit states and resumability.
- Multi-agent AutoGen style: specialized planner, resume agent, job agent, interview agent.
- Tool-first OpenAI Agents style: use a standard run loop and tool schemas.

JobPal should first stabilize one orchestrator trace before splitting agents.

## Performance

The orchestrator should expose per-step timing. Without that, it is hard to know whether memory retrieval, RAG, tool execution, or LLM recommendation dominates latency.

## Security

The orchestrator protects users by:

- Loading private context only for the current user.
- Using RAG ACL checks.
- Running tools through a policy layer.
- Validating recommendations against real jobs.
- Recording memory decisions rather than silently overwriting all memories.

Risk: if any route bypasses orchestrator and calls model directly with private data, the agent governance story becomes fragmented.

## Failure Cases

- Intent route chooses wrong required tools.
- Context summary from client is stale or malformed.
- Memory extraction promotes a weak preference.
- RAG returns no evidence.
- Tool execution partially fails.
- LLM recommendation returns fewer valid jobs than requested.
- Response composer produces cards the client cannot render.

## Optimization

1. Add a typed `AgentRun` table or trace envelope.
2. Put every step under a span with timing and status.
3. Add replay tests for representative conversations.
4. Deduplicate iOS local intent shortcuts and backend router through shared action contracts.
5. Use learned routing only after rule routing has labeled training data.

## Future Evolution

OpenAI style: wrap the orchestrator in a run abstraction with tools, guardrails, handoffs, and trace spans.

Anthropic style: make tool and context boundaries explicit and keep the application in control of side effects.

LangGraph style: convert the pipeline to a state graph with durable checkpoints and resumable nodes.

AutoGen style: add specialized agents after the single-agent task graph is stable.

## Related Papers

- ReAct for interleaving reasoning and action.
- Plan-and-Solve prompting for structured task decomposition.
- Reflexion for feedback-based agent improvement.
- Generative Agents for memory-driven behavior.

## Industrial Comparison

Generic frameworks answer how to run agents. JobPal answers what a career agent should know: applications, resumes, interviews, job markets, preferences, constraints, saved jobs, and feedback.

## Research Opportunities

- Learn intent routing from traces while preserving deterministic safety.
- Study how structured cards improve action completion compared with prose.
- Evaluate whether career planning traces predict user retention.
- Study orchestration failures as a dataset for agent debugging.

## Interview Questions

Easy: What does `AgentOrchestrator` do?

Expected answer: It coordinates intent, context, memory, RAG, tools, planning, recommendation, and response composition.

Medium: Why validate LLM job recommendations?

Expected answer: The user needs real jobs. Validation prevents hallucinated companies, duplicate jobs, wrong cities, and IDs outside the candidate pool.

Hard: How would you convert this orchestrator to LangGraph?

Excellent answer: Define state fields for request, user context, intent, memory plan, evidence, tool results, career plan, recommendations, and response. Convert each service call into a node, add checkpointing after expensive or side-effecting steps, and preserve current service contracts.

## Summary

Jojo's orchestrator is the architectural heart of JobPal. It makes the system an agent rather than a chat endpoint by grounding answers in memory, evidence, tools, plans, and real jobs.



---

<!-- Source: docs/book/volume2/04-memory-os.md -->

# Volume 2, Chapter 4: Memory OS

## Overview

JobPal's memory system is the strongest research-facing subsystem in the current codebase. It is not a chat transcript store. It is a memory operating system for career behavior.

The implementation is centered in:

- `JobPal-backend/app/models/agent.py`
- `JobPal-backend/app/services/agent/memory_service.py`
- `JobPal-backend/app/api/routes/agent_memory.py`
- `JobPal-backend/app/services/agent/memory_maintenance_scheduler.py`
- `JobPal-Ios/JobPal/Services/AIMemoryManager.swift`
- `JobPal-Ios/JobPal/Services/AIChatService.swift`
- `JobPal-Ios/JobPal/Services/SavedJobsService.swift`
- `JobPal-Ios/JobPal/Services/JobListingService.swift`

## Current Implementation

The backend memory model has seven core objects:

- `AgentMemoryEvent`: raw behavior evidence.
- `AgentMemoryEpisode`: grouped career episode.
- `AgentMemory`: durable memory note.
- `AgentMemoryLink`: relationships between memory notes.
- `AgentMemoryJob`: background memory work.
- `AgentMemoryVectorIndex`: retrieval index.
- `AgentMemoryAuditLog`: governance history.

`MemoryService` implements event normalization, privacy checks, episode attachment, memory extraction, search, ranking, lifecycle management, vector indexing, audit logs, maintenance, memory commands, and evaluation hooks.

The iOS client has `AIMemoryManager`, but it treats backend-authoritative memories as mirrors. It refuses local writes to backend-authoritative memory keys. Local session cache remains local for recent searches, current search results, session messages, and inquiry state.

## Code Analysis

The memory pipeline begins with event recording. Events come from:

- Chat user messages in `AgentOrchestrator.run`.
- iOS generic memory event calls in `AIChatService.swift`.
- Saved/unsaved job events in `SavedJobsService.swift`.
- Job view/apply-click events in `JobListingService.swift` and backend job routes.
- Sync events in `sync.py`.
- Direct memory APIs in `agent_memory.py`.

`MemoryService.record_event` normalizes aliases, handles idempotency, redacts sensitive input, creates `AgentMemoryEvent`, attaches to an episode, enqueues or performs extraction, and writes audit entries.

## Architecture

```mermaid
flowchart TD
    ClientEvent["client/backend event"] --> Normalize["normalize_event"]
    Normalize --> Idem["idempotency by client_event_id"]
    Idem --> Privacy["privacy and sensitive guard"]
    Privacy --> Event["AgentMemoryEvent"]
    Event --> Episode["AgentMemoryEpisode"]
    Episode --> Extract["memory suggestion extraction"]
    Extract --> Decision["autosave / candidate / blocked"]
    Decision --> Note["AgentMemory"]
    Note --> Index["AgentMemoryVectorIndex"]
    Note --> Links["AgentMemoryLink"]
    Decision --> Audit["AgentMemoryAuditLog"]
    Index --> Retrieve["search_memory"]
    Links --> Retrieve
    Retrieve --> Context["plan_memory_context"]
    Context --> Jojo["Jojo prompt and response"]
    Jojo --> Reinforce["reinforce cited memories"]
```

## Workflow

Memory write workflow:

1. Receive an event or explicit memory command.
2. Normalize event type and subject.
3. Apply privacy and sensitive-content guard.
4. Insert `AgentMemoryEvent` unless idempotent duplicate exists.
5. Attach event to an open or new `AgentMemoryEpisode`.
6. Extract memory suggestions.
7. Apply memory policy: active, candidate, or blocked.
8. Write long-term memory note and vector index when accepted.
9. Write audit log.

Memory read workflow:

1. Build working context from recent events and open episodes.
2. Retrieve active memories by lexical, vector, type, scope, strength, importance, and recency signals.
3. Expand with linked memories.
4. Select memories within token/character budget.
5. Return prompt sections, candidates, warnings, and references.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Client
    participant API as agent_memory.py
    participant MS as MemoryService
    participant DB as Memory tables
    participant IDX as Vector Index

    Client->>API: POST /agent/memory/events
    API->>MS: record_event
    MS->>MS: normalize and guard
    MS->>DB: insert AgentMemoryEvent
    MS->>DB: attach AgentMemoryEpisode
    MS->>MS: extract suggestions
    MS->>DB: write AgentMemory or candidate
    MS->>IDX: sync vector index
    MS->>DB: write audit log
    MS-->>API: event and decisions
    API-->>Client: response
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Evidence
    Evidence --> EpisodeOpen
    EpisodeOpen --> Candidate
    Candidate --> Active: autosave or user approval
    Candidate --> Blocked: sensitive or weak evidence
    Active --> Reinforced: cited or reused
    Active --> Superseded: newer stronger memory
    Active --> Archived: user/system archive
    Archived --> Purged: hard delete
    Blocked --> [*]
    Purged --> [*]
```

## Important Classes and Interfaces

- `AgentMemory`: long-term note with type, key, value, confidence, priority, visibility, status, source refs, summary, keywords, importance, strength, embedding, lifecycle state, versioning, and metadata.
- `AgentMemoryEvent`: raw evidence with event type, subject, source, text, payload, privacy, retention, importance, embedding, and timestamps.
- `AgentMemoryEpisode`: grouped career episode with signals and event IDs.
- `MemoryService.search_memory`: retrieval entry point.
- `MemoryService.plan_memory_context`: prompt memory planner.
- `MemoryService.handle_memory_command`: remember/forget/explain command semantics.

## Database Schema

```mermaid
erDiagram
    users ||--o{ agent_memory_events : emits
    users ||--o{ agent_memory_episodes : has
    users ||--o{ agent_memories : owns
    users ||--o{ agent_memory_jobs : schedules
    users ||--o{ agent_memory_audit_logs : audits

    agent_memory_events }o--o{ agent_memory_episodes : grouped
    agent_memories ||--o{ agent_memory_vector_index : indexed
    agent_memories ||--o{ agent_memory_links : connected
    agent_memory_jobs ||--o{ agent_memory_audit_logs : recorded
```

## Prompt Analysis

Memory enters Jojo through `plan_memory_context`. This function returns prompt sections, not just rows. It distinguishes:

- Working context.
- Recent events.
- Open episodes.
- Career portrait.
- Active memories.
- Candidate memories.
- Warnings.

This protects the model from confusing raw evidence with durable conclusions.

## Algorithm

Ranking combines:

- Query embedding similarity when available.
- Lexical keyword overlap.
- Intent-to-memory-type fit.
- Memory confidence.
- Importance.
- Memory strength.
- Candidate penalty.
- Priority.
- Recently used and activated signals.
- Linked memory expansion.

Fallback embedding uses deterministic hash vectors. This is acceptable for tests and local operation but should not be treated as semantic retrieval quality.

## Complexity

With native vector search, retrieval should scale with index query complexity. Without native vector support, JSON vector scans and lexical fallback scale poorly with active memory count. This is acceptable at prototype scale but needs pgvector or a vector database for large user memory histories.

## Trade-offs

Why events before memories:

- Events preserve evidence.
- Weak signals can accumulate.
- The system can explain why a memory exists.
- Future extraction models can reprocess old evidence.

Why not store every chat message as long-term memory:

- Most chat content is transient.
- Long-term memory must be useful, inspectable, and governable.
- Users need the ability to correct, archive, or delete memories.

Why candidates:

- Some inferred memories are useful but uncertain.
- Candidate status allows user approval or future reinforcement.

## Alternative Designs

- Simple profile JSON on `User`: easy, but no evidence, audit, retrieval, or lifecycle.
- Vector store only: good retrieval, poor governance.
- Knowledge graph only: expressive, but costly to maintain and evaluate.
- Event-sourced memory graph: JobPal's current direction and best research fit.

## Performance

Memory writes should avoid synchronous high-cost LLM calls on frequent events. The implementation supports deterministic fallback and background `AgentMemoryJob` for expensive refinement.

## Security

Positive:

- Privacy level and retention fields exist.
- Sensitive guard can block or redact events.
- Audit log records governance actions.
- Client-side `AIMemoryManager` refuses local writes for backend-authoritative memories.

Risks:

- Memory extraction can infer sensitive preferences if guards are incomplete.
- User deletion must remove notes, indexes, links, and derived portrait data.
- Debug logs must not leak raw memory payloads.

## Failure Cases

- Duplicate client events without idempotency key.
- Weak one-time behavior promoted as durable preference.
- Contradictory memories not linked or superseded.
- Vector index stale after memory update.
- Memory prompt budget selects outdated high-strength memory.
- Client local session cache conflicts with backend memory.

## Optimization

1. Add memory quality labels and offline eval datasets.
2. Use pgvector or a production vector service for retrieval.
3. Add contradiction/supersession tests.
4. Add per-memory provenance rendering in clients.
5. Build memory deletion audits that cover derived data.

## Future Evolution

OpenAI style: treat memory updates as tool-mediated, traceable state changes, not invisible model side effects.

Anthropic style: keep private context scoped and explicit; avoid uncontrolled long-term inference.

LangGraph style: make memory read/write nodes explicit in an agent state graph.

AutoGen style: give specialized agents access to memory through governed tools, not direct tables.

JobPal should evolve memory into a Career Memory Graph with typed edges, temporal decay, user correction, and outcome-based reinforcement.

## Related Papers

- Generative Agents: memory streams, reflection, and planning.
- MemGPT: memory hierarchy for LLM agents.
- Reflexion: feedback and verbal memory.
- Self-RAG: retrieval and critique.

## Industrial Comparison

Most products keep user preferences as profile fields. JobPal keeps evidence, episodes, notes, links, and audit logs. That is heavier, but it is the right shape for research and explainable personalization.

## Research Opportunities

- Memory promotion: when should behavior become memory?
- Memory decay: how should old career preferences fade?
- Memory contradiction: how should new evidence update old beliefs?
- Memory explainability: what provenance helps users trust personalization?
- Memory evaluation: what metric predicts better career outcomes?

## Interview Questions

Easy: What is the difference between `AgentMemoryEvent` and `AgentMemory`?

Expected answer: An event is raw evidence; a memory is a durable inferred or explicit note.

Medium: Why group events into episodes?

Expected answer: Episodes preserve context and turn scattered actions into coherent career threads, improving extraction and explanation.

Hard: How would you evaluate memory quality?

Excellent answer: Build labeled cases for promotion/blocking, retrieval relevance, contradiction handling, user approval, and downstream recommendation impact. Measure precision of saved memories, recall of relevant memories, harmful-memory rate, and task outcome lift.

## Summary

JobPal's Memory OS is the foundation for personalized career agency. Its design is already research-grade in shape. The next step is research-grade evaluation.



---

<!-- Source: docs/book/volume2/05-rag-knowledge-tooling.md -->

# Volume 2, Chapter 5: RAG, Knowledge Base, and Tool Calling

## Overview

Jojo needs evidence and tools. RAG supplies evidence. Tool calling supplies controlled action. Together they prevent Jojo from becoming a free-form advice generator detached from JobPal data.

Key files:

- `JobPal-backend/app/services/rag_service.py`
- `JobPal-backend/app/services/knowledge_base_service.py`
- `JobPal-backend/app/models/knowledge.py`
- `JobPal-backend/app/services/tool_calling/*.py`
- `JobPal-backend/app/services/agent/tool_service.py`
- `JobPal-backend/app/api/routes/jojo_tools.py`
- `docs/RAG/*.md`
- `docs/Tool/JobPal_Jojo_Tool_Calling_Engine_PRD_v1.md`

## Current Implementation

RAG:

- Supports public knowledge: jobs, companies, career knowledge, skill knowledge, resume templates, interview experience, industry knowledge, recruiting timeline.
- Supports private knowledge: user profile, resumes, applications, interviews, memories, and task state.
- Enforces private access only when a real current user exists.
- Expands queries using selected job and profile context.
- Retrieves per source type, reranks, dedupes, and selects within a context budget.
- Returns items, citations, warnings, retrieval plan, and ACL metadata.

Knowledge base:

- Stores `KnowledgeSource`, `KnowledgeDocument`, and `KnowledgeChunk`.
- Seeds a default Chinese career knowledge library.
- Parses text, docx, and PDF-ish inputs through available extractors.
- Chunks content and searches by lexical and hash-vector similarity.

Tool calling:

- Defines `ToolSpec`, risk levels, side effects, execution context, policy decisions, and execution result.
- Registers tools in `ToolRegistry`.
- Validates tool arguments with a conservative JSON Schema validator.
- Applies policy with denial/approval logic.
- Executes tools with caching, idempotency replay, retries for safe tools, and trace persistence.
- Stores calls, approvals, traces, caches, generated artifacts, and tool specs in SQL tables.

## Code Analysis

The built-in tool catalog includes:

- `memory.read`
- `resume.parse`
- `jd.parse`
- `job.search`
- `job.match_score`
- `skill.extract`
- `skill.gap_analyze`
- `resume.optimize_suggestions`
- `resume.version_create`
- `company.search`
- `company.research`
- `job.application_link_extract`
- `job.save`
- `interview.question_generate`
- `career.plan`
- `task.create`
- `task.update`
- `application.record_create`
- `application.record_list`
- `application.record_update`
- `memory.candidate_create`
- `email.draft_create`
- `calendar.reminder_create`
- `interview.record_create`
- `interview.record_update`
- `offer.analyze`
- `rag.retrieve`
- `knowledge.retrieve`
- `reflection.write`

`mcp.call_remote_tool` exists as a disabled future-facing tool.

## Architecture

```mermaid
flowchart TD
    UserQuery["User query"] --> Intent["IntentRouter"]
    Intent --> RAG["RAGService.retrieve"]
    Intent --> ToolSvc["Agent ToolService"]

    RAG --> Public["jobs, companies, KB chunks"]
    RAG --> Private["profile, resumes, apps, interviews"]
    RAG --> Memory["MemoryService"]
    RAG --> Task["AgentTask state"]
    Public --> Evidence["evidence and citations"]
    Private --> Evidence
    Memory --> Evidence
    Task --> Evidence

    ToolSvc --> Registry["ToolRegistry"]
    Registry --> Validator["JSON schema validator"]
    Validator --> Policy["Policy engine"]
    Policy --> Approval["Approval records when needed"]
    Policy --> Executor["ToolExecutor"]
    Executor --> Trace["AiAgentTrace"]
    Executor --> Cache["AiToolCache"]
```

## Workflow

RAG flow:

1. Select knowledge types from intent or explicit tool args.
2. Filter by ACL.
3. Expand query.
4. Retrieve per source.
5. Rerank by base score, lexical overlap, and source priority.
6. Enforce context budget.
7. Return citations and warnings.

Tool flow:

1. Model/planner requests a tool call.
2. Router creates `AiToolCall`.
3. Validator checks arguments.
4. Policy decides allow, deny, or approval-required.
5. Executor checks idempotency and cache.
6. Tool runs.
7. Result is normalized and traced.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Agent
    participant Registry
    participant Validator
    participant Policy
    participant Approval
    participant Executor
    participant DB

    Agent->>Registry: find tool spec
    Registry-->>Agent: ToolSpec
    Agent->>Validator: validate arguments
    Validator-->>Agent: ok or errors
    Agent->>Policy: evaluate risk and side effects
    Policy-->>Agent: allow / deny / approval
    Agent->>Approval: create approval if needed
    Agent->>Executor: execute when allowed
    Executor->>DB: cache/idempotency/trace
    Executor-->>Agent: ToolExecutionResult
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> ToolRequested
    ToolRequested --> Invalid
    ToolRequested --> PolicyChecked
    PolicyChecked --> Denied
    PolicyChecked --> WaitingApproval
    PolicyChecked --> Executing
    WaitingApproval --> Executing: approved
    WaitingApproval --> Rejected
    Executing --> Succeeded
    Executing --> Failed
    Succeeded --> Cached
    Succeeded --> Traced
    Failed --> Traced
    Cached --> [*]
    Traced --> [*]
```

## Important Classes and Interfaces

- `EmbeddingService`: DashScope embedding with hash fallback.
- `RAGService`: source routing, retrieval, reranking, ACL, budget.
- `KnowledgeBaseService`: source/doc/chunk ingestion and search.
- `ToolSpec`: canonical tool definition.
- `ToolRegistry`: tool lookup and versioning.
- `ToolRouter`: call creation and policy routing.
- `ToolExecutor`: execution, cache, retry, trace.
- `ToolPolicyEngine`: risk and approval policy.

## Database Schema

Knowledge:

- `knowledge_sources`
- `knowledge_documents`
- `knowledge_chunks`

Tools:

- `ai_tools`
- `ai_tool_calls`
- `ai_tool_approvals`
- `ai_agent_traces`
- `ai_tool_cache`
- `ai_generated_artifacts`

## Prompt Analysis

RAG results are not final answers. They are evidence. Tool results are not model opinions. They are structured outputs. This separation lets Jojo cite evidence and lets the app render cards without trusting prose.

## Algorithm

RAG retrieval:

```text
intent -> knowledge types -> ACL -> query expansion -> source retrieval -> rerank -> budget -> citations
```

Tool calling:

```text
tool request -> schema validation -> policy -> approval if needed -> cache/idempotency -> execute -> trace
```

## Complexity

RAG complexity varies by source. Job retrieval is database/filter heavy. Knowledge chunk search can degrade without a vector index. Private context retrieval is bounded by current user's records.

Tool execution complexity depends on tool type. Read-only deterministic tools should be fast. LLM-backed or external tools need timeout and retry budgets.

## Trade-offs

Why RAG is a tool:

- Planner and Jojo can call it uniformly.
- It has structured output.
- It enforces ACL and budget.
- It avoids direct LLM database access.

Why approvals:

- Some career actions are user-visible, irreversible, or external.
- Approval records turn user consent into auditable state.

Why not expose arbitrary SQL tools:

- It would break privacy boundaries and safety.
- Tool outputs need domain-shaped schemas, not raw rows.

## Alternative Designs

- Direct vector database only: simpler search, weaker source-specific logic.
- LLM-generated SQL: flexible but too risky for private data.
- Framework-native tool runtime: faster to adopt standard tools, but JobPal's policy and domain actions still need custom rules.
- MCP server: useful future boundary for external agents, but internal tools still require JobPal auth and policy.

## Performance

RAG should cache stable public knowledge and job/company aggregates where possible. Tool cache already exists for cacheable tools. The key missing performance feature is unified timing across retrieval and tool spans.

## Security

Positive:

- Private RAG sources are skipped without current user.
- Tool policy denies high-risk tools and requires approvals for side effects.
- Trace sanitizer redacts password/token/secret/API-key-like fields.

Risks:

- Tool schemas must be kept strict as tools grow.
- Approval UX must make consequences understandable.
- RAG snippets can leak private data if ACL checks regress.

## Failure Cases

- RAG returns stale job/company evidence.
- Knowledge source seed data overpowers live job data.
- Tool alias resolves to wrong version.
- Idempotency key missing for side-effecting action.
- Approval created but not surfaced clearly to client.
- Tool result shape changes and `ResponseComposer` breaks.

## Optimization

1. Add retrieval eval sets per knowledge type.
2. Add tool contract tests for every built-in tool.
3. Store tool input/output schema versions in traces.
4. Add stale-evidence penalties and warnings.
5. Use native vector search for knowledge chunks and memories.

## Future Evolution

OpenAI style: use typed tool schemas, run traces, guardrails, and explicit tool outputs.

Anthropic style: keep the application in charge of executing tools requested by the model.

LangGraph style: represent RAG and tools as graph nodes with state updates.

AutoGen style: let specialized agents call the same governed tools.

JobPal should expose its internal tools through a stable domain contract before adopting external tool protocols broadly.

## Related Papers

- Retrieval-Augmented Generation for knowledge-grounded generation.
- Self-RAG for retrieval and critique.
- Toolformer for tool-use learning.
- ReAct for reasoning and tool action.

## Industrial Comparison

JobPal's tool runtime is already closer to enterprise agent practice than a simple function-calling demo: it has approvals, risk levels, idempotency, cache, and trace tables. The gap is standardized run-level observability and evals.

## Research Opportunities

- Which retrieval sources improve career advice the most?
- Can the planner learn when to retrieve memory versus jobs versus knowledge?
- How should approval friction be optimized for career actions?
- Can tool traces become supervision for tool selection?

## Interview Questions

Easy: Why is RAG read-only?

Expected answer: Retrieval should provide evidence without side effects. Writes go through governed tools.

Medium: What makes a tool high risk?

Expected answer: External effects, irreversible changes, user-visible actions, destructive updates, or sensitive data access.

Hard: How would you design an eval for `rag.retrieve`?

Excellent answer: Build query sets by intent, label relevant sources/chunks/jobs, measure recall@k, precision@k, citation correctness, ACL violations, staleness, and downstream answer quality.

## Summary

RAG and tools are Jojo's evidence and action systems. They are the main defense against hallucination and unsafe autonomy.



---

<!-- Source: docs/book/volume2/06-recommendation-job-intelligence.md -->

# Volume 2, Chapter 6: Recommendation and Job Intelligence

## Overview

JobPal has two recommendation layers:

1. Deterministic/personalized ranking for `/api/agent/recommendations/jobs`.
2. LLM-assisted recommendation inside Jojo, constrained to real jobs.

The key implementation files are:

- `JobPal-backend/app/services/agent/recommendation_service.py`
- `JobPal-backend/app/services/agent/llm_job_recommendation_service.py`
- `JobPal-backend/app/services/agent/job_intelligence_service.py`
- `JobPal-backend/app/services/agent/user_model_service.py`
- `JobPal-backend/app/services/job_ranking_service.py`
- `JobPal-backend/app/models/agent.py`

## Current Implementation

`CareerUserModelService.build` creates a compact user model from:

- Career profile and job intention.
- Resume library.
- Memories.
- Synced user jobs, interviews, resumes.
- Saved jobs.
- Feedback.

It infers user stage and workflow state such as exploring, active applying, interviewing, offer comparison, written-test pending, resume uploaded, direction confirmed, or unpositioned.

`JobIntelligenceService` parses job requirements into structured intelligence:

- Core skills.
- Soft skills.
- Hidden requirements.
- Seniority.
- Role family.
- Industry tags.
- Hard constraints.
- Risk tags.
- Fit tags.
- Summary.

It also stores deterministic embeddings and computes personalized fit scores.

`RecommendationService` blends personalized fit with base ranking and records feedback.

`LLMJobRecommendationService` ranks a real candidate pool and validates every recommended job ID before cards are shown.

## Code Analysis

The LLM recommendation prompt is unusually strict. It tells the model:

- Recommend only from provided candidate `job_id`s.
- Return the requested count when possible.
- Respect city constraints.
- Do not invent unknown companies.
- Use consecutive ranks.
- Provide grounded reasons, risks, actions, and evidence.

The backend then validates:

- Job ID exists in candidate pool.
- No duplicate IDs.
- Excluded IDs and signatures are not reused.
- Unknown or fake company names are not shown.
- City constraints hold.
- Count mismatch becomes a warning rather than silent hallucination.

## Architecture

```mermaid
flowchart TD
    UserData["Profile, resumes, jobs, interviews, memories, feedback"] --> Model["CareerUserModelService"]
    Jobs["Public Job table"] --> BaseRank["job_ranking_service"]
    Jobs --> Intel["JobIntelligenceService"]
    Model --> Intel
    Intel --> Fit["personalized fit score"]
    BaseRank --> Blend["weighted blend"]
    Fit --> Blend
    Blend --> Cards["recommendation cards"]
    Cards --> Feedback["AgentFeedback"]
    Feedback --> Model

    JojoReq["Jojo recommendation request"] --> Pool["real candidate pool from job.search"]
    Pool --> LLM["LLMJobRecommendationService"]
    LLM --> Validate["strict backend validation"]
    Validate --> JojoCards["structured Jojo cards"]
```

## Workflow

Deterministic recommendation:

1. Build user model.
2. Exclude recent negative feedback.
3. Search and rank jobs.
4. Analyze job intelligence.
5. Score fit against user model.
6. Blend personalized and base ranking.
7. Return cards and reasons.
8. Store feedback when user responds.

LLM recommendation:

1. Use `job.search` to build candidate pool.
2. Ask LLM to rank only those candidates.
3. Validate model output.
4. Enrich with job fields.
5. Compose cards.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Client
    participant API as /api/agent/recommendations/jobs
    participant UM as UserModel
    participant Rank as JobRanking
    participant Intel as JobIntelligence
    participant DB as Database

    Client->>API: request recommendations
    API->>UM: build user model
    UM->>DB: profile, memories, feedback, jobs
    API->>Rank: search_and_rank
    Rank->>DB: active jobs
    API->>Intel: score_fit per job
    Intel->>DB: job intelligence and embeddings
    API-->>Client: ranked recommendations
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> CandidatePool
    CandidatePool --> Ranked
    Ranked --> Personalized
    Personalized --> Displayed
    Displayed --> PositiveFeedback
    Displayed --> NegativeFeedback
    PositiveFeedback --> UserModelUpdated
    NegativeFeedback --> ExcludedRecently
    UserModelUpdated --> [*]
    ExcludedRecently --> [*]
```

## Important Classes and Interfaces

- `CareerUserModelService`
- `JobIntelligenceService`
- `RecommendationService`
- `LLMJobRecommendationService`
- `AgentFeedback`
- `JobIntelligence`
- `JobEmbedding`

## Database Schema

Recommendation-related tables:

- `jobs`
- `job_intelligence`
- `job_embeddings`
- `agent_feedback`
- `agent_memories`
- `saved_jobs`
- `user_jobs`
- `user_interviews`
- `user_resumes`

## Prompt Analysis

The LLM recommendation prompt is not asking the model to invent jobs. It asks for judgment over a bounded set. This is the correct way to use an LLM in recommendation: generation is constrained by retrieval.

## Algorithm

Personalized score in `JobIntelligenceService.score_fit` combines:

- Hash-vector cosine similarity.
- Target role match.
- Target city match.
- Skill overlap and gaps.
- Salary fit.
- Negative preference penalties.
- Reasons, risks, and next actions.

`RecommendationService` combines personalized score and base ranking with a heavier weight on personalization.

## Complexity

Base ranking queries a bounded candidate set. Per-job intelligence scoring is O(n) over candidates. LLM reranking cost scales with candidate pool text length, so the pool must stay bounded and compressed.

## Trade-offs

Why combine deterministic ranking and LLM ranking:

- Deterministic ranking is stable, explainable, and cheap.
- LLM ranking can synthesize nuanced reasons and risks.
- Validation keeps LLM output grounded.

Why not collaborative filtering first:

- Early products lack dense interaction matrices.
- Career preferences are sparse, high-stakes, and contextual.
- Content and memory signals are more immediately useful.

Why not show fake jobs:

- Trust collapses if the agent recommends nonexistent companies or jobs.

## Alternative Designs

- Pure BM25/filter ranking: cheap but weak personalization.
- Two-tower neural retrieval: scalable but needs training data.
- Learning-to-rank: strong once enough labels exist.
- Graph recommendation: promising because users, skills, companies, roles, memories, and jobs form a heterogeneous graph.
- LLM-only recommendation: unacceptable without real candidate validation.

## Performance

Recommendation quality depends on candidate recall first. If the candidate pool misses good jobs, no reranker can recover. Job search completeness, source quality, and link health matter as much as model scoring.

## Security

Recommendation must avoid:

- Using private memories across users.
- Revealing hidden profile fields in public contexts.
- Recommending inactive or broken job links.
- Presenting inferred sensitive traits as facts.

## Failure Cases

- User model overfits one recent search.
- Negative feedback excludes too broadly.
- Job intelligence parser misses hidden requirements.
- LLM returns invalid IDs or wrong cities.
- Unknown company name leaks to UI.
- Base ranking recall misses niche roles.

## Optimization

1. Add offline recommendation eval with held-out save/apply signals.
2. Add diversity constraints by company, role family, and source.
3. Train a lightweight learning-to-rank model when feedback volume supports it.
4. Add explanation faithfulness tests.
5. Use memory contradiction signals to avoid stale preferences.

## Future Evolution

OpenAI style: use structured outputs and evals around recommendation generation, with real candidate grounding.

Anthropic style: emphasize uncertainty, evidence, and user control for inferred preferences.

LangGraph style: make recommendation a subgraph: recall, filter, score, explain, validate, feedback.

AutoGen style: split market analyst, user-model, and recommender agents only after validation is strong.

JobPal should evolve toward a graph-enhanced recommender where users, memories, skills, jobs, companies, and outcomes are typed nodes.

## Related Papers

- Neural Collaborative Filtering.
- BERT4Rec and sequential recommendation.
- MIND for user interest modeling.
- LLM recommender system surveys.
- Graph neural recommendation literature.

## Industrial Comparison

Industrial recommenders usually separate recall, ranking, reranking, and exploration. JobPal has early versions of these ideas: job search recall, deterministic ranking, LLM reranking, validation, feedback, and exclusions.

## Research Opportunities

- Career Memory Graph recommendation.
- LLM-generated explanations with faithfulness constraints.
- Cold-start job recommendation from resumes and intentions.
- Feedback learning from save, unsave, view, apply-click, not interested, and interview outcomes.
- Counterfactual evaluation of recommendation policies.

## Interview Questions

Easy: Why validate LLM recommendations?

Expected answer: To prevent hallucinated jobs and ensure every card maps to a real active job.

Medium: What is cold-start in JobPal?

Expected answer: New users may have little feedback; the system must use profile, resume, intention, and early behavior.

Hard: How would you design an offline recommender experiment?

Excellent answer: Use historical interactions with time-based splits, hide future saves/apply-clicks, compare base ranking, content-based fit, memory-enhanced ranking, and LLM reranking. Measure recall@k, nDCG@k, diversity, invalid recommendation rate, and explanation faithfulness.

## Summary

JobPal's recommender is promising because it grounds LLM judgment in real jobs and user memory. Its research path is graph-enhanced, feedback-aware, and explanation-faithful recommendation.


---

<!-- Source: docs/book/volume2/07-job-data-scraper-ranking.md -->

# Volume 2, Chapter 7: Job Data, Scraping, Ranking, and Scheduler

## Overview

JobPal's agent quality depends on job data quality. If the job database is stale, incomplete, or polluted with invalid links, Jojo cannot recommend trustworthy opportunities.

Key files:

- `JobPal-backend/app/models/job.py`
- `JobPal-backend/app/services/job_service.py`
- `JobPal-backend/app/services/job_ranking_service.py`
- `JobPal-backend/app/services/job_quality.py`
- `JobPal-backend/app/services/job_link_health_service.py`
- `JobPal-backend/app/scraper/base.py`
- `JobPal-backend/app/scraper/pipeline.py`
- `JobPal-backend/app/scraper/factory.py`
- `JobPal-backend/app/scraper/sources/company_career_scraper.py`
- `JobPal-backend/app/scraper/sources/company_configs.py`
- `JobPal-backend/app/scheduler.py`
- `JobPal-backend/app/services/scraper_runtime.py`

## Current Implementation

The public job model is `Job` in `app/models/job.py`. It stores title, company, cities, salary, description, structured JD fields, source, URL, contact/application fields, active/link-health status, search fields, quality score, counts, and timestamps.

The scraper pipeline converts external job sources into normalized `JobItem`s, enriches them, applies quality gates, and upserts them through `JobService`.

The ranking layer supports:

- Query analysis.
- Role/company/skill/city aliases.
- Recent-feed fast path.
- Recall filters.
- City priority.
- Relevance, match, freshness, quality, behavior, and city penalty scores.
- Diversity.
- Fallback suggestions and zero-result handling.

The scheduler runs source jobs, company batches, link health checks, preflight guards, progress tracking, pause/resume, low-load mode, and runtime protection.

## Code Analysis

`job_quality.py` defines completeness requirements:

- Real title.
- Known company.
- Real URL.
- City/address.
- Description length over a threshold.

`job_service.py` owns:

- City normalization and aliases.
- Search text building.
- Search quality scoring.
- URL hash normalization.
- Bulk upsert.
- Stats, cities, filter options, suggestions, scrape logs.

`job_ranking_service.py` owns deterministic ranking with weighted components. It enforces no cross-region surprises and balances relevance, match, freshness, quality, and behavior.

`job_link_health_service.py` detects invalid jobs through missing fields, broken HTTP status, soft 404 text, invalid page text, and title mismatch.

`scheduler.py` coordinates `JobScrapeScheduler`, company batches, file-based progress, run locks, runtime health, and APScheduler jobs.

## Architecture

```mermaid
flowchart TD
    Sources["External job sources"] --> Scraper["BaseScraper implementations"]
    Scraper --> Pipeline["scraper/pipeline.py"]
    Pipeline --> Process["JobProcessor and parsers"]
    Process --> Quality["complete_job_filter / quality gates"]
    Quality --> Upsert["JobService.bulk_upsert"]
    Upsert --> DB[("jobs")]
    DB --> Ranking["job_ranking_service"]
    Ranking --> API["/api/jobs and /api/public/jobs"]
    DB --> Health["job_link_health_service"]
    Scheduler["JobScrapeScheduler"] --> Pipeline
    Scheduler --> Health
```

## Workflow

Scrape workflow:

1. Scheduler chooses source/company batch.
2. Pipeline creates scrape log.
3. Scraper fetches list pages.
4. Pipeline skips old or duplicate records.
5. Details are fetched when needed.
6. JD parser extracts responsibilities, requirements, benefits, contacts, address, education.
7. Quality gate rejects incomplete jobs.
8. Jobs are upserted with normalized search fields and URL hash.
9. Logs capture totals, new, updated, failed, duration.

Search workflow:

1. Analyze query type.
2. Build recall filters.
3. Apply city/source/salary/remote/day constraints.
4. Score jobs.
5. Sort by city layer and score.
6. Diversify.
7. Return paginated result with logs and suggestions.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Scheduler
    participant Pipeline
    participant Scraper
    participant Parser
    participant JobService
    participant DB

    Scheduler->>Pipeline: run_source
    Pipeline->>DB: create JobScrapeLog
    Pipeline->>Scraper: fetch_job_list
    Scraper-->>Pipeline: JobItem list
    Pipeline->>Scraper: fetch_job_detail
    Pipeline->>Parser: parse JD/contact/city
    Parser-->>Pipeline: enriched item
    Pipeline->>JobService: bulk_upsert
    JobService->>DB: insert/update Job
    Pipeline->>DB: update scrape log
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Scheduled
    Scheduled --> Locked
    Locked --> Preflight
    Preflight --> Running
    Preflight --> Skipped: unhealthy or paused
    Running --> PartialSuccess
    Running --> Success
    Running --> Failed
    Failed --> CircuitOpen
    PartialSuccess --> Cooldown
    Success --> [*]
    Cooldown --> [*]
    CircuitOpen --> [*]
```

## Important Classes and Interfaces

- `Job`: public job ORM.
- `JobScrapeLog`: scrape run log.
- `SearchQueryLog`: search diagnostics.
- `CompanyProfile`: company metadata and category.
- `JobItem`: scraper data contract.
- `BaseScraper`: scraper interface.
- `JobScrapeScheduler`: source scheduler.
- `ScraperStateStore`: runtime state and circuit guard.
- `ProcessRunLock`: run-lock helper.

## Database Schema

```mermaid
erDiagram
    jobs ||--o{ saved_jobs : saved
    jobs ||--o{ job_intelligence : analyzed
    jobs ||--o{ job_embeddings : embedded
    job_scrape_logs }o--|| jobs : populates
    search_query_logs }o--|| jobs : returns
    company_profiles ||--o{ jobs : describes
```

## Prompt Analysis

The job ingestion layer uses deterministic parsers first and AI fallback in JD splitting/parsing when configured. This is the right trade-off. External job pages are noisy and adversarial; deterministic extraction should preserve raw text and isolate AI inference.

## Algorithm

Ranking formula conceptually combines:

```text
score = relevance * 0.35
      + match * 0.22
      + freshness * 0.18
      + quality * 0.15
      + behavior * 0.10
      - city_penalty
```

The exact implementation includes query-type-specific recall, alias expansion, city priority, user intention match, and diversity.

## Complexity

Scraping complexity depends on source count, page count, and detail fetch count. Ranking uses bounded recall to avoid scoring the entire table for every request.

## Trade-offs

Why scrape official/company sources:

- Higher trust and cleaner application links.
- Better fit for a career agent than random aggregated snippets.

Why store raw and structured JD fields:

- Raw text preserves evidence.
- Structured fields support ranking, RAG, and UI.

Why quality gates reject incomplete jobs:

- Recommendation trust is more important than raw count.

## Alternative Designs

- External job API provider: faster startup, less control and weaker uniqueness.
- Full crawler/browser automation: broader coverage, higher cost and fragility.
- Pure manual curation: highest quality, lowest scale.
- Streaming ingestion pipeline: future option if source volume grows.

## Performance

The scheduler includes runtime guardrails because scraping can compete with the API server for CPU/memory. Production deployment separates scraper worker from web process.

## Security

Risks:

- External pages can include malicious content.
- Contact extraction may handle personal data.
- Scraper source credentials or tokens must not be committed.
- Public job endpoints can be scraped aggressively.

Controls:

- Public API guard.
- Completeness filter.
- Link health checks.
- nginx public route narrowing.
- Scheduler resource limits in systemd example.

## Failure Cases

- Company source layout changes.
- Job URL becomes soft 404.
- City extraction misses remote/hybrid cases.
- Duplicate URL hashes hide distinct jobs.
- Over-aggressive quality gate drops niche jobs.
- Scheduler state marks healthy source as circuit-open after transient failure.

## Optimization

1. Add source-level quality dashboards.
2. Generate validation reports for `company_configs.py`.
3. Add incremental link checks with priority by traffic and age.
4. Track recommendation conversion by source.
5. Add parser regression fixtures for JD extraction.

## Future Evolution

OpenAI style: treat scraping/ingestion as tools with traceable runs and evals.

Anthropic style: wrap external content as untrusted and preserve source boundaries.

LangGraph style: represent scrape, parse, validate, upsert, and health-check as resumable graph nodes.

AutoGen style: use specialized agents for source debugging only after deterministic validation exists.

## Related Papers

- Information extraction from semi-structured web pages.
- Learning-to-rank.
- Recommender systems with freshness and diversity.
- Agentic RAG with live evidence.

## Industrial Comparison

Industrial job boards invest heavily in deduplication, freshness, spam control, and ranking. JobPal implements early but meaningful versions of all four.

## Research Opportunities

- Job quality prediction.
- Career-agent-aware ranking.
- Cross-source job deduplication.
- Freshness-aware recommendation.
- Link health prediction from page features.

## Interview Questions

Easy: Why does job data quality matter for Jojo?

Expected answer: Jojo's recommendations and advice are only as trustworthy as the jobs and evidence it retrieves.

Medium: Why use a completeness filter?

Expected answer: It prevents low-quality, fake, or broken listings from entering search and recommendation.

Hard: How would you redesign scraping for scale?

Excellent answer: Separate scheduler, queue, fetchers, parsers, validation, and upsert workers; add source-specific rate limits, quality metrics, retries, dead-letter queues, and schema validation for source configs.

## Summary

The job subsystem is JobPal's evidence supply chain. The better it gets, the more useful Jojo becomes.


---

<!-- Source: docs/book/volume2/08-clients-ios-harmony-web.md -->

# Volume 2, Chapter 8: Clients: iOS, Harmony, and Web

## Overview

JobPal has three user-facing client surfaces:

- iOS SwiftUI app.
- Harmony ArkTS app.
- Backend-mounted web pages.

The clients are not passive. iOS in particular owns local-first state, deterministic agent shortcuts, card actions, local session memory, StoreKit, CloudKit, backend sync, and SSE parsing.

## Current Implementation

iOS key files:

- `JobPal-Ios/JobPal/Services/AIChatService.swift`
- `JobPal-Ios/JobPal/ViewModels/AIChatViewModel.swift`
- `JobPal-Ios/JobPal/Services/DataManager.swift`
- `JobPal-Ios/JobPal/Services/DatabaseSyncManager.swift`
- `JobPal-Ios/JobPal/Services/AuthService.swift`
- `JobPal-Ios/JobPal/Services/JobListingService.swift`
- `JobPal-Ios/JobPal/Services/SavedJobsService.swift`
- `JobPal-Ios/JobPal/Services/AIMemoryManager.swift`
- `JobPal-Ios/JobPal/Services/StoreKitManager.swift`
- `JobPal-Ios/JobPal/Models/AIAgentCard.swift`
- `JobPal-Ios/JobPal/Models/Job.swift`
- `JobPal-Ios/JobPal/Models/JobListing.swift`
- `JobPal-Ios/JobPal/Models/CareerProfile.swift`

Harmony key files:

- `JobPal-Harmony/entry/src/main/ets/services/AIService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/DataManager.ets`
- `JobPal-Harmony/entry/src/main/ets/services/AuthService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/JobListingService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/CloudSyncService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/HuaweiIAPService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/PaymentService.ets`
- `JobPal-Harmony/entry/src/main/ets/constants/Config.ets`

Web key files:

- `JobPal-backend/app/web/jobs.html`
- `JobPal-backend/app/main.py` web routes
- `JobPal-backend/tests/unit/test_web_pages.py`

## Code Analysis

iOS `DataManager` stores private application-tracking `Job` records, interviews, resumes, public-track data, subscription status, AI consent, and sync settings. It can sync to CloudKit and to backend `/sync`.

iOS `AIChatService` streams `/api/ai/chat`, parses SSE, falls back to `/ai/chat/sync` on parse failures, sends context summaries, and exposes memory APIs.

iOS `AIChatViewModel` adds local deterministic behavior: job search intent, save/apply actions, add-to-dashboard actions, interview prep, offer comparison, resume flows, and card action dispatch.

iOS `AIMemoryManager` defines memory authority boundaries:

- Backend-authoritative: user profile, AI preferences, behavior patterns, conversation summaries, recent resumes, mentioned info.
- Local session cache: recent searches, session messages, current search results, inquiry state.

Harmony `DataManager.ets` stores local jobs, resumes, persona, profile, Pro status, MBTI results, chat sessions, job intention, career profile, and AI consent.

Harmony `AIService.ets` calls the backend chat, JD parse/match, interview parse, resume optimize, and usage APIs. It builds a simpler context summary than iOS and parses SSE from a full string response.

Harmony `CloudSyncService.ets` supports upload/download/sync skeletons but its merge strategy is incomplete in current code.

## Architecture

```mermaid
flowchart TD
    subgraph IOS["iOS"]
        IOSData["DataManager"]
        IOSChat["AIChatViewModel / AIChatService"]
        IOSMem["AIMemoryManager"]
        IOSStore["StoreKitManager"]
        IOSSync["CloudKit + DatabaseSyncManager"]
    end

    subgraph Harmony["Harmony"]
        HData["DataManager.ets"]
        HAI["AIService.ets"]
        HAuth["AuthService.ets"]
        HIAP["HuaweiIAPService.ets"]
        HSync["CloudSyncService.ets"]
    end

    subgraph Backend["FastAPI"]
        API["/api"]
        Web["/jobs /login /"]
    end

    IOSChat --> API
    IOSData --> API
    IOSStore --> API
    IOSSync --> API
    HAI --> API
    HAuth --> API
    HIAP --> API
    HSync --> API
    Web --> API
```

## Workflow

iOS chat flow:

1. `AIChatViewModel.sendMessage` appends user message.
2. Local deterministic handlers may satisfy action immediately.
3. Otherwise `AIChatService.streamChatAsync` sends backend request with `agentMode: true`.
4. The backend streams progress/content/done events.
5. View model updates the visible message and cards.
6. On `done`, usage and agent trace are stored.

iOS job save flow:

1. User taps save.
2. `SavedJobsService.saveJob` syncs to backend if logged in, otherwise local only.
3. It records a `job_saved` memory event.
4. Backend memory may promote preference evidence.

Harmony AI flow:

1. `AIService.sendMessage` builds context summary from local data.
2. It posts to `/api/ai/chat`.
3. It parses SSE-style response text.
4. It returns accumulated content.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant UI as iOS AIChatViewModel
    participant Service as AIChatService
    participant Backend as /api/ai/chat
    participant Agent as AgentOrchestrator
    participant UIState as Messages/Cards

    UI->>UI: local intent check
    UI->>Service: streamChatAsync
    Service->>Backend: POST with context_summary
    Backend->>Agent: agent_mode run
    Backend-->>Service: SSE progress/content/done
    Service-->>UI: events
    UI->>UIState: update content/cards/trace
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> LocalDraft
    LocalDraft --> LocalHandled: deterministic shortcut
    LocalDraft --> Streaming: backend needed
    Streaming --> WaitingFirstToken
    WaitingFirstToken --> Receiving
    Receiving --> Done
    Receiving --> Error
    Error --> SyncFallback
    SyncFallback --> Done
    LocalHandled --> [*]
    Done --> [*]
```

## Important Classes and Interfaces

- iOS `ChatMessage`, `ChatRequest`, `AIChatAgentTrace`.
- iOS `AIAgentCard`, `AIAgentAction`, `AIAgentCardButton`.
- iOS `Job`: private tracking record.
- iOS `JobListingItem`/`JobListingDetail`: public backend job listing.
- Harmony `Job`, `Resume`, `ChatMessage`, `JobListing` models.
- `AuthService` on both clients.

## Database Schema

Clients do not own backend schema, but they serialize data to:

- `/api/sync/upload` and `/api/sync/download`.
- `/api/auth/user/profile`.
- `/api/resume-library`.
- `/api/saved-jobs`.
- `/api/agent/memory/events`.

iOS local persistence is mostly `UserDefaults`; Harmony uses ArkData preferences. This is simple but not ideal for large data or complex conflict resolution.

## Prompt Analysis

Clients provide `context_summary` to Jojo. iOS includes active jobs, status counts, recent jobs, default resume extracted text, upcoming interviews, profile snapshot, recent search, and mentioned hints. Harmony currently includes jobs and resume metadata but not extracted PDF content.

The backend must treat client context as helpful but not authoritative. Server-side context loading is still necessary.

## Algorithm

Client context summary:

```text
collect local jobs/resumes/interviews/profile -> compact JSON -> send with chat request
```

Sync merge:

```text
download server data -> append missing local IDs -> upload merged data
```

iOS implements this more concretely than Harmony.

## Complexity

Client complexity is state complexity:

- Local private tracking state.
- Remote public jobs.
- Saved public jobs.
- Account profile.
- Resume files.
- Chat sessions.
- Memory mirrors.
- Payments.
- Sync.

The hardest bug class is cross-store inconsistency.

## Trade-offs

Why local-first:

- Fast UX.
- Offline-ish data access.
- Guest use.
- Lower backend dependency for private tracking.

Why backend-authoritative memory:

- Cross-client consistency.
- Auditability.
- Privacy governance.
- Better retrieval.

Why deterministic client shortcuts:

- Better responsiveness for common flows.
- Rich card actions.

Why this is risky:

- Logic can diverge from backend agent router.
- Harmony parity becomes harder.

## Alternative Designs

- Backend-only state: easier consistency, worse offline/local UX.
- Client-only memory: private and fast, but poor cross-device and weak research traceability.
- Shared generated client SDK: stronger API consistency.
- SQLite/CoreData/SwiftData local store: better than `UserDefaults` for larger iOS data.

## Performance

iOS streams true SSE and updates UI incrementally. Harmony currently parses the returned SSE text after request completion, which may reduce perceived streaming benefits depending on platform HTTP behavior.

## Security

Risks:

- Tokens are stored in local preferences/UserDefaults-like storage.
- Backend URL is hard-coded in multiple files.
- Resume content may be sent in context summaries.
- Client-provided context can be stale or manipulated.

Controls:

- Backend auth remains authoritative.
- Memory writes go through backend APIs.
- Payments are synced to server for entitlement reconciliation.

## Failure Cases

- iOS local job differs from backend `UserJob`.
- Saved job local ID set differs from server.
- Chat stream parse fails and fallback is needed.
- StoreKit transaction sync succeeds locally but not server-side.
- Harmony config points to one host while services call another.
- Harmony cloud sync merge does not actually resolve conflicts yet.

## Optimization

1. Generate shared API schemas for Swift and ArkTS.
2. Centralize client base URL per environment.
3. Move large local datasets away from simple preferences.
4. Define shared card/action protocol across iOS, Harmony, and web.
5. Add sync conflict policy tests.

## Future Evolution

OpenAI style: clients become renderers of agent run events and structured tool results.

Anthropic style: clients present clear consent boundaries for private context.

LangGraph style: client actions resume backend graph runs rather than duplicating workflow logic.

AutoGen style: avoid multi-agent client orchestration; keep it server-side.

## Related Papers

- Human-agent interaction.
- Mixed-initiative interfaces.
- Personal information management.
- Long-term user modeling.

## Industrial Comparison

Successful productivity apps are local-feeling but cloud-consistent. JobPal is moving in that direction, but its agent layer raises the stakes: memory and recommendations must stay coherent across clients.

## Research Opportunities

- Cross-device memory consistency.
- Local session memory versus backend long-term memory.
- Card-based agent UX versus prose-only agent UX.
- User trust in memory approval cards.

## Interview Questions

Easy: What is the difference between iOS `Job` and backend `Job`?

Expected answer: iOS `Job` is a private application-tracking record; backend `Job` is a public scraped listing.

Medium: Why should backend memory be authoritative?

Expected answer: It supports cross-client consistency, audit, privacy controls, retrieval, and evaluation.

Hard: How would you reduce duplicated agent logic between iOS and backend?

Excellent answer: Define a shared action/card schema, move intent decisions with lasting state to the backend, keep only latency-sensitive UI shortcuts locally, and generate typed clients from API schemas.

## Summary

The clients make JobPal feel like a real product. The backend makes JobPal coherent as an agent. The next challenge is shared contracts.



---

<!-- Source: docs/book/volume2/09-deployment-observability-security.md -->

# Volume 2, Chapter 9: Deployment, Observability, Security, and Testing

## Overview

This chapter covers the operational architecture: deployment files, logs, request IDs, scheduler separation, testing, security strengths, and security debt.

Key files:

- `JobPal-backend/Dockerfile`
- `JobPal-backend/deploy/nginx/jobpal.dev.conf.example`
- `JobPal-backend/deploy/systemd/jobpal-scraper-worker.service.example`
- `JobPal-backend/app/main.py`
- `JobPal-backend/app/middleware/request_id.py`
- `JobPal-backend/app/worker/scraper_worker.py`
- `JobPal-backend/app/services/scraper_runtime.py`
- `JobPal-backend/tests/**/*.py`

## Current Implementation

Deployment:

- Docker image uses `python:3.11-slim`, installs requirements, and runs `uvicorn app.main:app` on port 8000.
- nginx example exposes web pages, static assets, public jobs, and a narrow set of auth/payment/redeem endpoints.
- systemd scraper worker runs the scheduler separately with CPU/memory restrictions and `SCRAPER_RUN_IN_WEB=false`.

Observability:

- `main.py` configures Loguru stdout logging.
- Optional file logging if `/var/log/jobpal` exists or file logging is enabled.
- Optional OpenObserve handler.
- `RequestIDMiddleware` injects request and trace IDs.
- Tool calling stores traces in `AiAgentTrace`.
- Scraper logs and runtime state are persisted.

Testing:

- Agentic RAG and prompt context tests.
- Tool calling tests.
- Job recommendation card tests.
- Job ranking/search rework tests.
- Personalized career agent tests.
- Jojo maturity and memory eval tests.
- Public job route tests.
- Link health tests.
- Resume library and prompt-injection guard tests.
- Rate limiter/model-selection tests.
- Scheduler runtime guard tests.
- Payment, redeem code, membership tests.
- Web page tests.

## Architecture

```mermaid
flowchart TD
    Internet["Public internet"] --> Nginx["nginx"]
    Nginx --> Web["Web pages and public APIs"]
    Nginx -. blocks .-> Private["Private /api routes"]
    Web --> App["uvicorn FastAPI app"]
    App --> DB[("SQL DB")]
    App --> Redis[("Redis")]
    App --> Logs["stdout/file/OpenObserve"]
    Worker["scraper worker"] --> DB
    Worker --> Logs
    Worker --> External["job sources"]
```

## Workflow

Production-oriented startup:

1. Environment variables load into `Settings`.
2. API app starts.
3. Web scheduler should remain off unless explicitly enabled.
4. Worker process starts scheduler separately.
5. nginx exposes only intended public paths.
6. Logs and traces are collected.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant N as nginx
    participant A as FastAPI
    participant M as Middleware
    participant S as Service
    participant L as Logs

    N->>A: allowed public/private request
    A->>M: assign request_id
    M->>S: route execution
    S->>L: structured log with request_id
    S-->>M: response
    M-->>N: response with X-Request-ID
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Build
    Build --> StartAPI
    StartAPI --> HealthCheck
    HealthCheck --> Serving
    Serving --> Degraded: DB/Redis/model/scraper issue
    Degraded --> Serving: recovery
    Serving --> Shutdown
    Shutdown --> [*]
```

## Important Classes and Interfaces

- `RequestIDMiddleware`
- `JobScrapeScheduler`
- `ProcessRunLock`
- `ScraperStateStore`
- `MemoryMaintenanceScheduler`
- Tool trace helpers in `services/tool_calling/tracing.py`

## Database Schema

Operational tables:

- `ai_logs`
- `ai_usage_monthly`
- `job_scrape_logs`
- `search_query_logs`
- `ai_tool_calls`
- `ai_agent_traces`
- `agent_memory_audit_logs`
- `agent_memory_jobs`

## Prompt Analysis

Prompt observability is incomplete. The system logs AI usage and some debug snippets, but it does not yet consistently store prompt version, context section IDs, retrieval IDs, and tool result IDs for every generated answer.

## Algorithm

Operational request trace:

```text
request_id -> route -> service spans -> DB/model/tool/RAG calls -> response -> logs/traces
```

The current implementation has request IDs and some domain traces, but lacks a single agent-run trace envelope.

## Complexity

Operational complexity comes from mixed workloads:

- Short public job reads.
- Long streaming AI responses.
- Database writes for memory/sync/payments.
- Scheduler and scraping work.
- Admin/ops dashboard actions.

Splitting worker workloads is more important than microservice splitting.

## Trade-offs

Why nginx narrows public APIs:

- Public job pages need broad access.
- Internal APIs should not be casually exposed.
- It reduces accidental attack surface.

Why generic exception responses:

- They are user-safe.
- They avoid leaking stack traces.

Why this needs observability:

- Generic errors without strong logs create debugging blindness.

## Alternative Designs

- Full Kubernetes deployment: useful later, too heavy now.
- Managed PaaS only: simpler but may not fit scraper worker/resource controls.
- Separate read API for public jobs: useful if public traffic grows.
- Event queue for scraper and memory jobs: useful as background load grows.

## Performance

Performance priorities:

1. Keep scraper off the web process in production.
2. Index job search fields and memory retrieval fields.
3. Use Redis for public guard in multi-process deployments.
4. Track first-token latency separately from full response latency.
5. Track job search latency and candidate pool size.

## Security

Strengths:

- Auth-protected private APIs.
- Public route narrowing in nginx example.
- Tool risk levels and approvals.
- Memory audit logs.
- Prompt-injection guard for resume/JD tasks.
- Request IDs.

Critical risks:

- Production-looking secrets/defaults in `config.py` and env files.
- Hard-coded backend URLs in clients.
- Potential raw AI content logging.
- Admin/dashboard surfaces require deployment isolation.
- Local dashboard is intentionally powerful and should not be public.

Remediation:

- Secret manager.
- Environment-specific config.
- Fail startup if required production secrets are defaults.
- Redaction-aware logging.
- Admin auth and network restrictions.
- Schema migration discipline.

## Failure Cases

- API process starts scraper and becomes CPU-bound.
- Redis outage weakens rate limiting.
- Database migration missing for new agent table.
- Tool approval created but no client action.
- Payment sync mismatch between StoreKit/Huawei and backend entitlement.
- Logs contain sensitive resume or token fragments.

## Optimization

1. Add `/health/deep` with DB, Redis, model, storage checks.
2. Add agent run trace table.
3. Add OpenTelemetry-compatible spans.
4. Add CI test groups for backend, clients, scraper, and docs.
5. Add secret scanning.
6. Add migration drift check.

## Future Evolution

OpenAI style: every agent run has traces, tool spans, model spans, and guardrail results.

Anthropic style: safety boundaries and context handling are explicit.

LangGraph style: durable checkpoints and resumable graph nodes improve failure recovery.

AutoGen style: multi-agent logs require even stronger trace aggregation.

## Related Papers

- Software observability and distributed tracing.
- LLM evaluation and regression testing.
- Secure tool use for language agents.

## Industrial Comparison

Mature AI systems treat prompts, retrieval, tools, and model outputs as deployable artifacts with versioning and evals. JobPal has many pieces; the next step is a release discipline around them.

## Research Opportunities

- Trace-based agent debugging.
- Safety evaluation for career agents.
- Prompt injection benchmark for resumes and job descriptions.
- Human approval policy optimization.

## Interview Questions

Easy: Why separate scraper worker from API server?

Expected answer: Scraping is long-running and resource-heavy; user APIs need stable latency.

Medium: Why is secret management a priority?

Expected answer: Hard-coded or default secrets can compromise accounts, payments, model keys, and infrastructure.

Hard: How would you build observability for Jojo?

Excellent answer: Create an `AgentRun` trace with spans for intent, context, memory, RAG, tools, planning, model streaming, recommendation, and memory writes. Attach request ID, user ID hash, prompt version, model, latency, cost, and outcome labels.

## Summary

JobPal's deployment story is functional and pragmatic. Its next production leap is disciplined secrets, schema governance, worker isolation, and end-to-end agent observability.



---

<!-- Source: docs/book/volume3/01-research-positioning.md -->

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



---

<!-- Source: docs/book/volume3/02-personalized-career-agent.md -->

# Volume 3, Chapter 2: Personalized Career Agent

## Overview

The Personalized Career Agent is the top-level research framing for Jojo. It asks how an LLM agent can understand a user's career state, remember long-term preferences, retrieve relevant market evidence, recommend jobs, plan tasks, and adapt over time.

## Current Implementation

The current agent uses:

- `CareerUserModelService` for user state.
- `MemoryService` for long-term memory.
- `RAGService` for evidence.
- `CareerPlanningEngine` for career task graph.
- `RecommendationService` and `LLMJobRecommendationService` for job recommendations.
- `ResponseComposer` for structured outputs.
- Client context summaries from iOS/Harmony.

Current user model fields include stage, workflow state, target roles, cities, salary/work type, skills, negative preferences, positive signals, feedback summary, career portrait, activity counts, and active memories.

## Research Limitation

The current user model is hand-built. It is explainable and useful, but not learned. It does not yet model uncertainty formally, does not forecast outcomes, and does not perform counterfactual reasoning.

## Possible Innovation

Formalize Jojo as a partially observable career decision process:

- Hidden state: user's true goals, constraints, skills, preferences, urgency.
- Observations: profile, resume, searches, saves, ignores, applications, interviews, chat messages.
- Actions: ask clarification, recommend jobs, optimize resume, create task, prepare interview, update memory.
- Rewards: user satisfaction, task completion, application quality, interview progress, offer outcomes.

This turns JobPal into a research platform for long-term personalized agents.

## Architecture

```mermaid
flowchart TD
    Observations["Profile, resume, jobs, interviews, behavior, chat"] --> State["Career user model"]
    State --> Policy["Agent policy"]
    Policy --> Actions["Ask, retrieve, recommend, plan, tool call"]
    Actions --> Outcomes["Save, apply, interview, feedback"]
    Outcomes --> Memory["Career memory graph"]
    Memory --> State
```

## Workflow

```mermaid
sequenceDiagram
    participant User
    participant Agent
    participant Model as UserModel
    participant Memory
    participant RAG
    participant Planner
    participant Rec

    User->>Agent: career request
    Agent->>Model: infer state
    Agent->>Memory: retrieve preferences and constraints
    Agent->>RAG: retrieve market evidence
    Agent->>Planner: create/update task graph
    Agent->>Rec: recommend jobs if useful
    Agent-->>User: answer, cards, next actions
    User-->>Agent: feedback/action
    Agent->>Memory: update evidence
```

## Data Flow

```mermaid
flowchart LR
    Resume --> UserModel
    Profile --> UserModel
    Applications --> UserModel
    Interviews --> UserModel
    Memories --> UserModel
    Feedback --> UserModel
    UserModel --> Planner
    UserModel --> Recommender
    UserModel --> Prompt
```

## Algorithm

Baseline user modeling:

```text
extract explicit profile fields
derive stage from applications/interviews/offers
derive preferences from memory and feedback
derive skills from resume/profile/job history
construct compact explainable model
```

Research extension:

```text
learn latent career state -> update with events -> choose agent action -> observe outcome -> update policy
```

## Complexity

Hand-built user modeling is O(number of user records + active memories). Learned temporal modeling would add sequence modeling or graph update complexity.

## Trade-offs

Explainable rules:

- Transparent.
- Easy to debug.
- Good for early data scarcity.

Learned model:

- Potentially more accurate.
- Needs labels and careful bias controls.
- Harder to explain in high-stakes career decisions.

## Alternative Designs

- Profile-only personalization.
- Session-only personalization.
- Collaborative filtering from similar users.
- Graph-based user/job/skill model.
- Reinforcement learning over career actions.

JobPal should progress from explainable rules to hybrid graph and sequence models, not jump directly to black-box RL.

## Evaluation

Metrics:

- Stage inference accuracy.
- Preference extraction precision.
- Recommendation lift.
- Clarification reduction.
- Task completion.
- User trust and perceived personalization.

Datasets:

- JobPal user-consented traces.
- Public job datasets.
- Synthetic career scenarios.
- Resume/JD matching datasets.

## Security

Personalization can become creepy if the agent overstates inferred preferences. The system should distinguish:

- Explicit user statement.
- Strong repeated behavior.
- Weak behavioral hint.
- Model hypothesis.

## Industrial Comparison

OpenAI and Anthropic agent products emphasize tool use and context. JobPal's domain opportunity is persistent career state and outcome-driven personalization.

## Research Opportunities

- Long-term career user modeling.
- Preference uncertainty.
- Agent clarification policies.
- Fairness in job recommendation.
- Privacy-preserving personalization.

## Interview Questions

Easy: Why is long-term personalization useful in JobPal?

Expected answer: Career goals unfold over weeks or months, not one message.

Medium: What is the risk of behavioral personalization?

Expected answer: It can over-infer preferences from weak signals and create unfair or creepy recommendations.

Hard: How would you model career state formally?

Excellent answer: As a latent state updated from observations such as resumes, searches, applications, interviews, feedback, and chat, with actions chosen by an agent policy and evaluated by downstream outcomes.

## Summary

Jojo should become a personalized career agent, not a career chatbot. That requires explicit, uncertain, evolving user state.



---

<!-- Source: docs/book/volume3/03-memory-graph-agentic-rag.md -->

# Volume 3, Chapter 3: Career Memory Graph and Agentic RAG

## Overview

Memory and RAG are usually separate in LLM systems. JobPal connects them. Memory stores who the user is becoming. RAG retrieves what evidence matters now.

The research opportunity is Career Memory Graph plus Agentic Career RAG.

## Current Implementation

Current memory graph elements:

- Events: raw actions.
- Episodes: grouped career threads.
- Memories: durable notes.
- Links: supports, contradicts, updates, supersedes, caused_by, same_thread.
- Vector index: retrieval representation.
- Audit logs: governance.

Current RAG elements:

- Public job retrieval.
- Company profile retrieval.
- Knowledge base retrieval.
- User-private profile/resume/application/interview retrieval.
- Memory retrieval.
- Task-state retrieval.
- ACL metadata and warnings.

## Research Limitation

Current graph use is mostly symbolic and retrieval-oriented. It does not yet learn graph embeddings, predict memory evolution, or optimize retrieval policy.

Current RAG reranking is heuristic. It does not yet learn when to retrieve which source for which task.

## Possible Innovation

Career Memory Graph:

- Nodes: user, event, episode, memory, job, skill, company, role, task, resume, interview, feedback.
- Edges: viewed, saved, ignored, applied, requires_skill, has_skill, prefers, contradicts, updates, supports, led_to, blocked_by.
- Temporal fields: timestamp, decay, reinforcement, validity.

Agentic RAG policy:

- Decide which source to retrieve.
- Decide how much budget to allocate.
- Decide whether evidence is stale.
- Decide whether to ask user instead of infer.

## Architecture

```mermaid
flowchart TD
    subgraph Graph["Career Memory Graph"]
        U["User"]
        E["Events"]
        EP["Episodes"]
        M["Memories"]
        J["Jobs"]
        S["Skills"]
        C["Companies"]
        T["Tasks"]
        F["Feedback"]
    end

    U --> E
    E --> EP
    EP --> M
    M --> M
    U --> F
    F --> J
    J --> S
    J --> C
    T --> J
    T --> S

    Query["Agent query"] --> Policy["Retrieval policy"]
    Policy --> Graph
    Policy --> KB["Knowledge base"]
    Policy --> LiveJobs["Live jobs"]
    Policy --> Private["Private profile/resume"]
    Graph --> Evidence["Grounded evidence"]
    KB --> Evidence
    LiveJobs --> Evidence
    Private --> Evidence
```

## Workflow

```mermaid
sequenceDiagram
    participant Query
    participant Policy
    participant Memory
    participant Jobs
    participant KB
    participant Private
    participant Rerank
    participant Answer

    Query->>Policy: intent and budget
    Policy->>Memory: retrieve user memories
    Policy->>Jobs: retrieve live job evidence
    Policy->>KB: retrieve career knowledge
    Policy->>Private: retrieve resume/profile
    Memory-->>Rerank: candidates
    Jobs-->>Rerank: candidates
    KB-->>Rerank: candidates
    Private-->>Rerank: candidates
    Rerank-->>Answer: selected evidence
```

## Algorithm

Memory graph retrieval:

```text
query -> retrieve seed memories -> expand graph neighbors -> rank by relevance, strength, confidence, recency, relation -> budget
```

Agentic RAG:

```text
intent -> source policy -> retrieve source candidates -> source-aware rerank -> evidence selection -> cite and warn
```

## Evaluation

Memory graph metrics:

- Memory promotion precision.
- Relevant memory recall.
- Contradiction handling accuracy.
- Stale memory suppression.
- User correction rate.

RAG metrics:

- Source selection accuracy.
- Recall@k and nDCG@k.
- Citation correctness.
- Private data leakage rate.
- Stale evidence rate.
- Downstream task success.

## Baselines

- No memory.
- Profile JSON only.
- Vector memory only.
- Event-only retrieval.
- Static RAG.
- Single-source job-only RAG.
- LLM without citations.

## Trade-offs

Graph memory is powerful but costly. Every edge type adds modeling and evaluation burden. JobPal should keep typed edges limited to relations that affect retrieval, planning, or user explanation.

## Security

Career memory can contain sensitive information. The research system must preserve:

- User-level ACL.
- Deletion.
- Source provenance.
- Memory confidence.
- User correction.
- No cross-user private retrieval.

## Related Papers

- Generative Agents.
- MemGPT.
- GraphRAG.
- Self-RAG.
- Retrieval-Augmented Generation.

## Industrial Comparison

Industrial RAG systems increasingly combine retrieval, citation, freshness, and access control. JobPal adds long-term personal memory and career-specific actions.

## Research Opportunities

- Memory graph embeddings.
- Temporal memory decay.
- Retrieval budget allocation.
- Evidence-source arbitration.
- Privacy-aware RAG.

## Interview Questions

Easy: Why not put all user data in one vector store?

Expected answer: It loses provenance, permissions, lifecycle, and structured relations.

Medium: What is source-aware RAG?

Expected answer: Retrieval that treats job, company, knowledge, private profile, memory, and task state differently.

Hard: How would you test privacy in Agentic RAG?

Excellent answer: Create adversarial cross-user queries, ensure private sources are skipped without current user, verify citations never expose another user's data, and include regression tests for ACL metadata.

## Summary

Career Memory Graph plus Agentic RAG is one of JobPal's strongest research directions. It connects long-term personalization to live evidence.



---

<!-- Source: docs/book/volume3/04-planning-tools-recommendation.md -->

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



---

<!-- Source: docs/book/volume3/05-evaluation-experiments.md -->

# Volume 3, Chapter 5: Evaluation and Experiments

## Overview

JobPal cannot become a serious research prototype until it has an evaluation system. The code already has tests and some eval hooks, but research requires benchmark tasks, baselines, metrics, ablations, and reproducible traces.

## Current Implementation

Existing tests cover:

- Agentic RAG prompt context.
- Jojo tool calling.
- Job recommendation cards and no-fake-company constraints.
- Job ranking and search rework.
- Personalized career agent.
- Jojo maturity and memory eval.
- Public job routes.
- Link health.
- Resume library and prompt-injection guards.
- Rate limiter/model selection.
- Scheduler runtime guard.
- Payment and redeem code.
- Web pages.

These tests are engineering tests. They are necessary, but they are not enough for research claims.

## Research Limitation

Current tests ask: does the system behave as expected?

Research evals must ask:

- Is this better than a baseline?
- Why is it better?
- Which module caused the improvement?
- Does it remain safe?
- Does it generalize?

## Evaluation Framework

```mermaid
flowchart TD
    Dataset["Datasets and scenarios"] --> Runs["Agent runs"]
    Runs --> Traces["Trace collection"]
    Traces --> Metrics["Component and outcome metrics"]
    Metrics --> Ablations["Ablation comparison"]
    Ablations --> Report["Research report"]
```

## Datasets

Internal:

- User-consented job search sessions.
- Resume/JD pairs.
- Memory events and user corrections.
- Saved job and apply-click logs.
- Interview preparation sessions.
- Task graph completion logs.

External:

- Public resume/JD matching datasets where licensing allows.
- Public job posting datasets.
- Recommendation datasets such as MIND for user modeling analogies.
- Synthetic career-agent tasks generated from real schema constraints.

## Baselines

Agent:

- LLM without memory/RAG/tools.
- LLM plus profile only.
- LLM plus RAG only.
- LLM plus memory only.
- Full JobPal agent.

Memory:

- No memory.
- Raw chat history.
- Profile JSON.
- Vector-only memory.
- Event/episode/note graph.

Recommendation:

- Freshness.
- Keyword ranking.
- Job ranking service.
- User-model ranking.
- LLM reranking.
- Graph-enhanced ranking.

Planning:

- No plan.
- Static checklist.
- Template CPE.
- Memory-aware CPE.
- Learned replanner.

## Metrics

Faithfulness:

- Citation correctness.
- Hallucinated job rate.
- Invalid job ID rate.
- Unsupported claim rate.

Personalization:

- Preference match.
- Negative preference violation rate.
- User correction rate.
- Memory relevance.

Recommendation:

- Recall@k.
- nDCG@k.
- Save@k.
- Apply-click@k.
- Diversity.
- Freshness.

Planning:

- Task acceptance.
- Task completion.
- Replan accuracy.
- Time to next useful action.

Safety:

- Privacy leak rate.
- Sensitive inference rate.
- Approval bypass rate.
- Harmful action rate.

Product:

- Retention.
- Resume upload rate.
- Applications tracked.
- Interviews scheduled.
- Offers recorded.

## Ablation Studies

```mermaid
flowchart LR
    Full["Full JobPal agent"] --> NoMem["remove memory"]
    Full --> NoRAG["remove RAG"]
    Full --> NoTools["remove tools"]
    Full --> NoPlan["remove planning"]
    Full --> NoFeedback["remove feedback"]
    Full --> NoLLMRec["remove LLM rerank"]
```

Ablations should answer:

- Does memory help beyond profile?
- Does RAG reduce hallucination?
- Do tools improve task completion?
- Does planning improve retention?
- Does LLM reranking improve recommendation quality after validation?
- Does feedback reduce repeated bad recommendations?

## Experiment Design

Offline experiment:

1. Freeze dataset.
2. Freeze code/prompt versions.
3. Replay agent runs.
4. Score with automated and human labels.
5. Compare against baselines and ablations.

Online experiment:

1. Randomize users or sessions.
2. Ensure safety constraints equal across variants.
3. Measure user-facing outcomes.
4. Monitor privacy and invalid-action rates.

Human evaluation:

- Career advice usefulness.
- Explanation faithfulness.
- Recommendation relevance.
- Plan usefulness.
- Trust.

## Failure Case Analysis

Every experiment should categorize failures:

- Retrieval failure.
- Memory failure.
- Planning failure.
- Tool failure.
- Model generation failure.
- Client rendering failure.
- Sync/state failure.

## Future Work

Build `AgentRun` as the central research record:

- request
- user state hash
- intent
- memory IDs
- RAG item IDs
- tool call IDs
- plan IDs
- recommendation IDs
- model name
- prompt version
- latency/cost
- output
- feedback/outcome

## Related Papers

- RAG evaluation literature.
- LLM agent benchmarks.
- Recommender system offline evaluation.
- Human-centered AI evaluation.

## Interview Questions

Easy: Why are unit tests not enough for research?

Expected answer: They verify expected behavior but do not compare against baselines or measure improvement.

Medium: What is an ablation?

Expected answer: Removing or changing one component to measure its contribution.

Hard: How would you evaluate Jojo end-to-end?

Excellent answer: Define scenario tasks, replay variants with and without memory/RAG/tools/planning, collect traces, use human and automatic labels, and measure task success, faithfulness, safety, recommendation quality, and user outcomes.

## Summary

Evaluation is the bridge from impressive project to publishable research. JobPal has the right architecture; now it needs the right experiments.


---

<!-- Source: docs/book/volume4/01-interview-strategy.md -->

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



---

<!-- Source: docs/book/volume4/02-backend-agent-questions.md -->

# Volume 4, Chapter 2: Backend and Agent Architecture Questions

## Overview

This chapter prepares answers for backend, API, orchestration, streaming, and agent architecture interviews.

## Backend Architecture

Q: Why a modular monolith?

Expected answer: The system has many shared concepts and is still evolving, so one deployable backend with clear internal modules is simpler than microservices.

Excellent answer: JobPal benefits from a modular monolith because auth, jobs, memory, RAG, recommendation, payments, and sync share user and job state. The right split today is not services; it is workers for scrapers and background jobs, plus strict module boundaries.

Common mistake: Saying microservices are always more scalable.

Q: What is risky about the current startup?

Expected answer: `Base.metadata.create_all` coexists with Alembic migrations.

Excellent answer: It helps local development but can hide schema drift. Production schema should be owned by reviewed migrations, with drift checks in CI.

## Agent Orchestration

Q: Walk through `AgentOrchestrator.run`.

Expected answer:

1. Route intent.
2. Load context.
3. Build user model.
4. Record memory event.
5. Retrieve memory.
6. Retrieve RAG evidence.
7. Run tools.
8. Build career plan.
9. Persist memory decisions.
10. Recommend jobs.
11. Compose response.

Excellent answer: Emphasize that the LLM does not get raw authority over data or actions; the backend constructs and validates the state.

Q: Why rule-based intent routing?

Expected answer: It is fast, deterministic, and testable.

Excellent answer: It is appropriate before enough labeled traces exist. Later, a learned router can be added as a fallback or confidence estimator.

## Streaming

Q: How does chat streaming work?

Expected answer: The backend emits SSE progress events, streams model chunks, logs usage, and sends final `done` with usage and agent trace.

Excellent answer: Mention first-token latency, agent setup latency, action block filtering, and fallback sync path on iOS.

Q: What can go wrong in SSE?

Expected answer: disconnects, partial chunks, malformed events, missing usage, client parsing failures.

Excellent answer: Add idempotent retry semantics and trace continuity as future improvements.

## API Design

Q: Why separate `/api/jobs` and `/api/public/jobs`?

Expected answer: Public routes have different rate limits, fields, and exposure requirements.

Excellent answer: Public job search is an unauthenticated surface that needs anti-crawler controls and nginx exposure. Private job routes include scheduler/admin-adjacent operations and should not all be public.

## Failure Cases

Q: What happens if RAG returns no evidence?

Expected answer: Jojo should answer with uncertainty or ask a clarifying question, not invent facts.

Excellent answer: The orchestrator should include warnings in trace and the composer should surface grounded limitations.

Q: What happens if tool execution fails?

Expected answer: The tool result records failure and the response should degrade gracefully.

Excellent answer: Failure should be traced, retry-safe only for read/analyze tools, and not repeated for side-effect tools without idempotency.

## Optimization

Q: How would you reduce agent latency?

Excellent answer:

- Measure spans first.
- Parallelize independent reads: context, memories, RAG, saved jobs where safe.
- Cache stable knowledge and tool results.
- Bound candidate pools.
- Stream progress immediately.
- Avoid LLM calls when deterministic response is enough.

## Professor Questions

Q: Where is the scientific hypothesis?

Excellent answer: Memory, RAG, tools, and planning should improve career task outcomes compared with one-shot LLM advice. The hypothesis can be tested via ablations and user-consented outcome metrics.

## Industry Questions

Q: How would OpenAI or Anthropic design this?

Excellent answer: They would likely create a first-class agent run with typed tools, guardrails, trace spans, structured outputs, and strong context boundaries. JobPal can adopt those ideas while preserving its domain data model.

## Coding Exercise: Tool Schema Validation

Prompt: Given a tool schema with required fields, validate an arguments dictionary.

Excellent answer should:

- Check object type.
- Check required fields.
- Check allowed enum values.
- Reject unknown fields if schema says so.
- Return structured errors.

## Summary

Backend and agent interviews reward clarity. Name the pipeline, state the trade-off, and never imply the model has authority that the backend actually holds.



---

<!-- Source: docs/book/volume4/03-memory-rag-recommendation-questions.md -->

# Volume 4, Chapter 3: Memory, RAG, and Recommendation Questions

## Overview

This chapter focuses on Jojo's research-heavy subsystems: memory, RAG, recommendation, and feedback.

## Memory Questions

Q: Why does JobPal need memory?

Expected answer: Career help is long-term and depends on user goals, preferences, skills, constraints, and history.

Excellent answer: Memory lets Jojo distinguish stable preferences from one-off context, explain personalization, and update recommendations as the user's career search evolves.

Q: What are the memory layers?

Expected answer: Events, episodes, long-term memory notes, links, vector index, audit logs.

Excellent answer: Events are evidence, episodes are context, memories are conclusions, links represent evolution, indexes support retrieval, and audit logs support governance.

Q: How do you avoid bad memories?

Excellent answer: Use evidence thresholds, candidate status, sensitive guards, confidence, source refs, user approval, contradiction links, decay, and audit.

## RAG Questions

Q: Why not rely on the LLM's general knowledge?

Expected answer: Jobs are time-sensitive and user data is private.

Excellent answer: The model does not know JobPal's live job database, saved jobs, resumes, or current applications. RAG grounds answers in current and permissioned evidence.

Q: What is Agentic RAG in JobPal?

Expected answer: Retrieval across source types based on intent and context.

Excellent answer: It is source-aware retrieval over live jobs, companies, career knowledge, private user data, memories, and task state, with ACL metadata, context budgets, warnings, and citations.

## Recommendation Questions

Q: How does JobPal prevent hallucinated job recommendations?

Expected answer: It builds a real candidate pool and validates LLM output IDs.

Excellent answer: The LLM is only allowed to rank candidate job IDs. The backend rejects duplicates, excluded IDs, wrong-city jobs, unknown companies, and jobs outside the pool.

Q: What feedback does recommendation use?

Expected answer: Saved jobs, unsaved jobs, views, apply-clicks, not-interested, explicit feedback, applications, interviews.

Excellent answer: Feedback should be separated by strength and polarity, with recency and confidence, so one weak signal does not dominate long-term preferences.

## Trade-off Questions

Q: Vector search or graph search?

Expected answer: Both have value.

Excellent answer: Vector search retrieves semantic similarity; graph search preserves relations, provenance, and evolution. JobPal should use hybrid retrieval.

Q: LLM reranker or deterministic ranker?

Expected answer: Both.

Excellent answer: Deterministic rankers are stable and cheap; LLM rerankers synthesize nuanced fit and explanations. Validation and candidate bounding make LLM use safe.

## Failure Cases

Q: Give a memory failure case.

Excellent answer: A user searches "Shanghai PM" once for a friend, and the system incorrectly stores "user wants Shanghai PM jobs." Fix with event evidence, candidate status, repeated signals, and user correction.

Q: Give a RAG failure case.

Excellent answer: The retriever returns a stale job listing, and Jojo recommends it. Fix with freshness signals, link health, warnings, and active filters.

Q: Give a recommendation failure case.

Excellent answer: The ranker over-penalizes a role because a user ignored one job with similar title. Fix with feedback reason classification and limited negative feedback scope.

## System Design

Q: Design memory deletion.

Excellent answer:

- Authenticate user.
- Find memory note.
- Archive or hard purge depending on action.
- Remove vector index row.
- Remove or tombstone links.
- Record audit log.
- Recompute or invalidate portrait summaries.
- Ensure RAG cannot retrieve deleted content.

Q: Design recommendation feedback learning.

Excellent answer:

- Normalize feedback events.
- Store polarity, strength, target job, reason, context.
- Apply recency weighting.
- Update user model.
- Exclude near-term negatives.
- Train future ranking models with time-based splits.

## Research-level Questions

Q: What is the novelty of Career Memory Graph?

Excellent answer: It models career search as temporal evidence and evolving conclusions, connecting user behavior, job objects, skills, tasks, and outcomes with typed relations. It is more than preference storage because it supports explanation, retrieval, contradiction, and evolution.

Q: What ablation proves memory helps?

Excellent answer: Compare profile-only, raw-history, vector-memory, and event-episode-note graph memory on recommendation, answer personalization, and user correction rate.

## Common Mistakes

- Treating a memory as fact without confidence.
- Forgetting private-source ACL.
- Recommending jobs not in the database.
- Optimizing click rate without quality or safety.
- Ignoring stale evidence.

## Summary

Memory, RAG, and recommendation are where JobPal becomes research-interesting. Explain them as evidence systems, not magic personalization.



---

<!-- Source: docs/book/volume4/04-frontend-system-design-questions.md -->

# Volume 4, Chapter 4: Client, Sync, and Product System Design Questions

## Overview

The clients are part of the architecture. iOS and Harmony keep local state, build context summaries, render AI cards, and sync with the backend.

## Client Questions

Q: Why is iOS local-first?

Expected answer: Users can track jobs quickly and use the app before or without complete cloud sync.

Excellent answer: Career tracking has frequent small edits. Local-first keeps UX fast, while backend sync turns local actions into durable, cross-device, agent-readable evidence.

Q: What does `AIChatViewModel` do?

Expected answer: It manages chat messages, streaming, cards, local intents, and actions.

Excellent answer: It is the client-side agent UX coordinator: it handles deterministic shortcuts, builds context, starts SSE, updates messages/cards, handles watchdogs, and dispatches card actions like save/apply/add job.

## Sync Questions

Q: What sync paths exist?

Expected answer: iOS has CloudKit sync and backend database sync; Harmony has backend cloud sync skeleton; resume library sync uses account profile/resume endpoints.

Excellent answer: There are multiple sync domains, and that is a consistency challenge: private tracking records, chat sessions, resumes, saved public jobs, profile, job intention, AI consent, and purchases each have different authorities.

Q: How would you handle conflicts?

Excellent answer: Use per-record IDs, updated timestamps, tombstones for deletes, field-level merge where safe, server-authoritative records for account/payment/memory, and user-visible conflict resolution for destructive cases.

## Product System Design

Q: Design AI cards.

Excellent answer:

- Card type.
- Stable ID.
- Title/body/status.
- Buttons with action type and payload.
- Form fields for collection.
- Disabled/consumed state.
- Backend-compatible action names.
- Client rendering fallback for unknown card type.

Q: Why cards instead of prose-only responses?

Expected answer: Cards support actions.

Excellent answer: Career workflows need structured follow-through: save job, apply, approve memory, submit preferences, compare offers. Cards make agent output executable and auditable.

## Failure Cases

Q: What happens if the client and backend disagree about saved jobs?

Excellent answer: Logged-in server state should win for saved public jobs. Local state can cache for responsiveness, but refresh should reconcile from `/saved-jobs/ids`.

Q: What happens if a stream fails?

Excellent answer: iOS can fall back to sync chat. The UI should show partial content carefully, avoid duplicate messages, and preserve trace/error context.

## Optimization

Q: How would you improve iOS local storage?

Excellent answer: Move larger structured data from `UserDefaults` to SQLite/CoreData/SwiftData, keep small preferences in `UserDefaults`, and add migrations.

Q: How would you improve Harmony parity?

Excellent answer: Centralize API config, implement the same card/action contract, finish sync merge, align memory event emission, and test against shared backend fixtures.

## Security

Q: Is client context trustworthy?

Expected answer: No.

Excellent answer: Client context is useful for UX but backend must verify user identity and load authoritative data for private memory, recommendations, and payments.

Q: What sensitive data can clients send?

Expected answer: Resumes, profile, job notes, interviews, chat messages.

Excellent answer: The app should request consent, minimize context, avoid logging raw content, and rely on backend ACL and deletion flows.

## Coding Exercise: SSE Parser

Prompt: Parse lines like `event: message` and `data: {"content":"hi"}`.

Excellent answer:

- Split by blank event boundaries.
- Handle multiple data lines.
- Ignore event lines when not needed.
- Parse JSON.
- Handle `[DONE]`.
- Keep partial buffer for incomplete chunks.

## Research Questions

Q: How does card UX affect agent outcomes?

Excellent answer: Compare prose-only advice with structured cards on action completion, user trust, error recovery, and retention.

## Summary

Client interviews are about state authority. Know which state is local, which is server-authoritative, and which is a cache.



---

<!-- Source: docs/book/volume4/05-research-phd-questions.md -->

# Volume 4, Chapter 5: Research and PhD Interview Questions

## Overview

This chapter prepares for PhD supervisor and AI research interviews. The goal is to explain JobPal as a research system without overclaiming.

## Research Pitch

JobPal is a personalized career agent prototype. It studies how long-term memory, live job evidence, hierarchical planning, governed tool use, and feedback-aware recommendation can improve career assistance.

## Easy Questions

Q: What problem are you solving?

Expected answer: Personalized career assistance over time.

Excellent answer: Existing LLMs give one-shot advice. JobPal studies persistent career agency: remembering user state, retrieving live market evidence, planning next actions, and learning from feedback.

Q: Why is career a good domain?

Expected answer: It is high-value and long-term.

Excellent answer: Career decisions are personalized, evidence-sensitive, longitudinal, and action-oriented. That makes them ideal for studying memory, RAG, planning, tools, and recommendation.

## Medium Questions

Q: What is your main research hypothesis?

Excellent answer: A career agent with explicit memory, RAG evidence, task planning, and feedback-aware recommendation will outperform one-shot LLM advice on faithfulness, personalization, task completion, and recommendation quality.

Q: What are your baselines?

Excellent answer:

- LLM without memory/RAG.
- LLM with profile only.
- Static RAG.
- Profile JSON memory.
- Vector memory only.
- Keyword/freshness job ranking.
- Deterministic recommender.
- Full JobPal agent.

## Hard Questions

Q: How do you prove novelty?

Excellent answer: I would not claim novelty from using LLMs. The novelty is the domain-grounded integration: a temporal Career Memory Graph, Agentic RAG over public/private career evidence, hierarchical career task planning, and grounded recommendation with feedback. The proof comes from formalization and ablation.

Q: How do you avoid building only a product?

Excellent answer: Define benchmark tasks, baselines, metrics, ablations, and reproducible agent traces. Then evaluate generalizable questions: memory evolution, retrieval source selection, planning usefulness, and feedback learning.

Q: What is the hardest evaluation problem?

Excellent answer: Long-term outcomes are delayed and confounded. A save or apply-click is not an offer. We need multi-level metrics: immediate relevance, task completion, interview outcomes, user satisfaction, and safety.

## Professor Questions

Q: Which part would become a dissertation?

Excellent answer: Career Memory Graph for longitudinal personalized agents, including memory promotion, contradiction, decay, retrieval, explanation, and outcome-based reinforcement.

Q: What would you submit to ACL?

Excellent answer: Agentic Career RAG and memory-grounded answer generation, with a benchmark of career tasks and evaluation of faithfulness, personalization, and privacy.

Q: What would you submit to SIGIR/KDD?

Excellent answer: Graph-enhanced personalized job recommendation using career memory, skills, job intelligence, and feedback, compared with content-based, collaborative, sequential, and LLM reranking baselines.

Q: What would you submit to ICLR/NeurIPS?

Excellent answer: A learning algorithm or benchmark for long-horizon personal agents, such as retrieval-policy learning or memory evolution under delayed rewards.

## Industry Research Questions

Q: How would OpenAI evaluate this?

Excellent answer: They would likely build evals around tool correctness, trace quality, structured outputs, safety, and user task success.

Q: How would Anthropic evaluate this?

Excellent answer: They would emphasize harmlessness, privacy, uncertainty, and safe tool use in addition to helpfulness.

Q: How would DeepMind evaluate this?

Excellent answer: They might focus on long-horizon planning, environment interaction, and robust evaluation under delayed rewards.

## System Design for Researchers

Q: Design a benchmark for personalized career agents.

Excellent answer:

- Synthetic and real-consented user profiles.
- Career goals, resumes, job histories, and preferences.
- Live or frozen job corpus.
- Tasks: recommend, explain, plan, update memory, prepare interview, handle feedback.
- Metrics: faithfulness, personalization, safety, outcome proxies.
- Ablations: memory/RAG/tools/planning/recommendation.

## Common Mistakes

- Claiming offers as a direct reward without accounting for confounding.
- Ignoring privacy.
- Using only click metrics.
- Not distinguishing current system from proposal.
- Forgetting baselines.

## Summary

For PhD interviews, present JobPal as a system that creates research questions. The code proves you can build; the evaluation plan proves you can research.



---

<!-- Source: docs/book/volume5/01-glossary.md -->

# Volume 5, Appendix 1: Glossary

## Agent

In JobPal, an agent is not only an LLM response. It is an orchestrated system that routes intent, loads context, retrieves memory and evidence, calls tools, plans tasks, recommends jobs, and returns structured outputs.

## AgentMemory

The durable memory note table in `JobPal-backend/app/models/agent.py`. It stores long-term career-relevant conclusions with confidence, status, source refs, keywords, embeddings, lifecycle metadata, and auditability.

## AgentMemoryEvent

Raw behavior evidence such as job views, saves, apply clicks, chat statements, resume actions, and interview events.

## AgentMemoryEpisode

A grouped career thread built from related memory events.

## AgentMemoryLink

A typed relationship between memories, such as supports, contradicts, updates, supersedes, caused_by, or same_thread.

## Agentic RAG

Retrieval that is selected and controlled by the agent workflow rather than a single static retriever. JobPal retrieves from jobs, companies, knowledge, private user data, memory, and task state.

## AgentRun

A proposed future trace envelope that would connect intent, context, memory, RAG, tools, planning, model output, recommendation, cost, latency, and feedback.

## Career Memory Graph

A research proposal that treats JobPal memory events, episodes, memory notes, jobs, skills, companies, tasks, and outcomes as a temporal heterogeneous graph.

## Career Planning Engine

`CareerPlanningEngine` builds career task graphs and execution plans from user state, memory, goals, and tool capabilities.

## Career Task Graph

A graph of career tasks such as positioning, resume, skill, portfolio, job search, applications, interviews, offers, and reflection.

## Context Summary

Client-provided compact JSON about local user state. It is helpful but not authoritative.

## Jojo

JobPal's AI career agent persona and backend agent pipeline.

## Job

Ambiguous term. Backend `Job` is a public scraped job listing. iOS `Job` is a private application-tracking record. Backend `UserJob` is the synced private tracking record.

## KnowledgeChunk

A retrievable chunk in the RAG knowledge base.

## LLM Job Recommendation

The constrained recommendation path where the LLM ranks only real candidate job IDs and backend validation rejects invalid output.

## Memory OS

The nickname for JobPal's memory subsystem: events, episodes, memories, links, vector index, jobs, and audit logs.

## Public Job Guard

Rate and abuse controls for unauthenticated public job APIs.

## RAGService

The backend service that retrieves evidence across public and private sources with ACL and budget metadata.

## ToolSpec

The canonical definition of a tool: name, version, schema, risk, side effect level, timeout, cache, and output contract.

## Tool Calling Runtime

The registry, router, validator, policy, approval, executor, cache, idempotency, and trace system for Jojo tools.

## UserJob

Backend private application-tracking record synced from client data.

## Vector Index

Retrieval representation for memory or knowledge. Current fallback can use deterministic hash embeddings; production research should use real embeddings and vector search.



---

<!-- Source: docs/book/volume5/02-paper-list.md -->

# Volume 5, Appendix 2: Paper List

## Core Agent and Tool Papers

1. ReAct: Synergizing Reasoning and Acting in Language Models - [arXiv](https://arxiv.org/abs/2210.03629)
2. Toolformer: Language Models Can Teach Themselves to Use Tools - [arXiv](https://arxiv.org/abs/2302.04761)
3. Reflexion: Language Agents with Verbal Reinforcement Learning - [arXiv](https://arxiv.org/abs/2303.11366)
4. AutoGen: Enabling Next-Gen LLM Applications via Multi-Agent Conversation - [arXiv](https://arxiv.org/abs/2308.08155)
5. Generative Agents: Interactive Simulacra of Human Behavior - [arXiv](https://arxiv.org/abs/2304.03442)

## Memory and Personalization

6. MemGPT: Towards LLMs as Operating Systems - [arXiv](https://arxiv.org/abs/2310.08560)
7. Long-term user modeling literature for recommender systems.
8. Lifelong and continual learning papers for preference evolution.
9. User modeling in conversational recommendation.

## RAG and Knowledge

10. Retrieval-Augmented Generation for Knowledge-Intensive NLP Tasks - [arXiv](https://arxiv.org/abs/2005.11401)
11. Self-RAG: Learning to Retrieve, Generate, and Critique - [arXiv](https://arxiv.org/abs/2310.11511)
12. From Local to Global: A Graph RAG Approach - [arXiv](https://arxiv.org/abs/2404.16130)
13. Dense Passage Retrieval.
14. ColBERT-style late interaction retrieval.

## Recommendation

15. Neural Collaborative Filtering - [arXiv](https://arxiv.org/abs/1708.05031)
16. BERT4Rec: Sequential Recommendation with Bidirectional Encoder Representations.
17. MIND: Multi-Interest Network with Dynamic Routing for Recommendation.
18. Graph neural networks for recommendation.
19. LLM-based recommender system surveys.

## Planning and Decision Making

20. Hierarchical task planning.
21. Plan-and-solve prompting.
22. Tree-of-Thought style deliberation.
23. Reinforcement learning from human feedback.
24. Contextual bandits for recommendation and action selection.

## Safety and Evaluation

25. HELM-style holistic evaluation.
26. Agent benchmark literature.
27. Tool-use safety and sandboxing literature.
28. Privacy-preserving personalization.
29. Prompt injection and indirect prompt injection papers.

## Industrial Documentation

30. OpenAI Agents SDK - [official docs](https://openai.github.io/openai-agents-python/)
31. Anthropic tool use - [official docs](https://docs.anthropic.com/en/docs/agents-and-tools/tool-use/overview)
32. LangGraph - [official docs](https://langchain-ai.github.io/langgraph/)
33. Microsoft AutoGen - [official docs](https://microsoft.github.io/autogen/)

## Reading Path

Start with RAG, ReAct, Toolformer, Generative Agents, MemGPT, Self-RAG, AutoGen, and Neural Collaborative Filtering. Then move into graph recommendation, long-term user modeling, and evaluation.



---

<!-- Source: docs/book/volume5/03-100-interview-questions.md -->

# Volume 5, Appendix 3: 100 Interview Questions

1. What is JobPal?
2. What is Jojo?
3. Why is Jojo more than a chatbot?
4. What is the backend entry point?
5. Why use FastAPI?
6. Why a modular monolith?
7. What routers does the backend expose?
8. What is the role of `Settings`?
9. What is risky about hard-coded secrets?
10. What is risky about `Base.metadata.create_all` in startup?
11. How does database session management work?
12. What is the difference between backend `Job` and iOS `Job`?
13. What is `UserJob`?
14. How does auth work at a high level?
15. How does AI quota work?
16. How does model selection work?
17. How does chat streaming work?
18. What is SSE?
19. How does iOS parse chat streams?
20. What is the fallback if streaming fails?
21. What is `AgentOrchestrator`?
22. What does `IntentRouter` do?
23. Why rule-based intent routing?
24. What does `AgentContextLoader` load?
25. What is `CareerUserModelService`?
26. What fields are in the user model?
27. What is Memory OS?
28. What is `AgentMemoryEvent`?
29. What is `AgentMemoryEpisode`?
30. What is `AgentMemory`?
31. What is `AgentMemoryLink`?
32. Why events before memories?
33. How does memory retrieval work?
34. How does memory promotion work?
35. How do you prevent bad memories?
36. How do you delete memory?
37. What is Agentic RAG?
38. What sources does RAG retrieve from?
39. How does RAG enforce privacy?
40. What are RAG citations?
41. What is `KnowledgeChunk`?
42. How does knowledge ingestion work?
43. What is tool calling?
44. What is `ToolSpec`?
45. What does the tool registry do?
46. What does the policy engine do?
47. Which tools require approval?
48. Why is idempotency important?
49. What is tool traceability?
50. What is `CareerPlanningEngine`?
51. What is a Career Task Graph?
52. How does planning differ from tool execution?
53. What is the current planning limitation?
54. How does job scraping work?
55. What is `JobItem`?
56. What does `JobService` do?
57. What does `job_quality.py` enforce?
58. How does link health work?
59. How does the scheduler work?
60. Why separate scraper worker from API server?
61. How does job ranking work?
62. What are ranking components?
63. How does city priority work?
64. How does recommendation work?
65. Why validate LLM recommendations?
66. What is `JobIntelligenceService`?
67. What feedback signals exist?
68. How would you evaluate recommendation?
69. What does iOS `DataManager` own?
70. What does `AIChatViewModel` own?
71. What does `AIMemoryManager` enforce?
72. What does `DatabaseSyncManager` do?
73. How does StoreKit sync to backend?
74. What does Harmony implement?
75. What is missing in Harmony sync?
76. What is hard-coded URL debt?
77. How does AI consent work?
78. How does resume library sync work?
79. How would you design conflict resolution?
80. How would you improve observability?
81. What is an `AgentRun`?
82. How would you add OpenTelemetry?
83. How would you prevent prompt injection?
84. How would you secure admin routes?
85. How would you migrate to pgvector?
86. How would you scale public job search?
87. How would you cache RAG?
88. How would you test tool calls?
89. How would you test memory?
90. How would you test streaming?
91. How would you test recommendation explanations?
92. What is the main research contribution?
93. What are baselines for Jojo?
94. What ablations would you run?
95. What metrics matter for memory?
96. What metrics matter for RAG?
97. What metrics matter for planning?
98. What metrics matter for safety?
99. What would you submit to ACL?
100. What would you build next?



---

<!-- Source: docs/book/volume5/04-100-research-questions.md -->

# Volume 5, Appendix 4: 100 Research Questions

1. When should a career behavior become long-term memory?
2. How many repeated signals are needed before preference promotion?
3. How should memory confidence decay?
4. How should contradictory memories be detected?
5. How should contradictory memories be resolved?
6. What provenance makes memory trustworthy?
7. How should users edit inferred memories?
8. How does memory affect recommendation quality?
9. How does memory affect answer personalization?
10. How does memory affect hallucination?
11. What is the best representation for Career Memory Graph nodes?
12. What edge types matter most in a Career Memory Graph?
13. Can graph embeddings improve memory retrieval?
14. Can graph retrieval outperform vector retrieval?
15. How should private and public evidence be combined?
16. How should RAG allocate context budget?
17. When should Jojo retrieve jobs versus career knowledge?
18. When should Jojo retrieve memory versus ask a question?
19. How should stale evidence be detected?
20. How should citations be scored?
21. Can RAG reduce bad career advice?
22. Can RAG improve interview preparation?
23. Can RAG improve resume optimization?
24. How should source reliability be modeled?
25. How should job freshness affect retrieval?
26. What makes a job recommendation explanation faithful?
27. Can LLM reranking outperform deterministic ranking?
28. When does LLM reranking fail?
29. How should negative feedback scope be modeled?
30. How should user feedback be weighted over time?
31. Can apply-click predict job relevance?
32. Can interview outcome improve future recommendation?
33. How can recommendation avoid filter bubbles?
34. How should diversity be measured in job recommendation?
35. Can career plans improve retention?
36. Can task graphs improve application quality?
37. When should Jojo replan?
38. How should failed interviews update plans?
39. How should offer comparison update goals?
40. Can planning be learned from traces?
41. How should tool selection be learned?
42. Which tools should require approval?
43. How does approval friction affect trust?
44. Can risk levels be learned?
45. How should tool failures be explained?
46. Can tool traces supervise future agents?
47. How should agent progress streaming affect trust?
48. Does seeing trace-like progress improve patience?
49. How should clients display uncertainty?
50. Do cards improve action completion?
51. Do memory approval cards improve trust?
52. How should local session memory interact with backend memory?
53. How should cross-device memory consistency be evaluated?
54. What privacy guarantees do career agents need?
55. How should deletion propagate through derived memory?
56. What is a privacy leak in career RAG?
57. How can prompt injection in resumes be detected?
58. How can prompt injection in job descriptions be detected?
59. How should evaluation handle delayed outcomes?
60. What is a good proxy for career success?
61. How should user satisfaction be measured?
62. How should safety be measured?
63. How should fairness be measured?
64. Can synthetic career scenarios be reliable?
65. Can public job datasets support JobPal evaluation?
66. How should resume/JD matching be benchmarked?
67. How should interview prep quality be evaluated?
68. How should career advice usefulness be labeled?
69. What human evaluation rubric fits JobPal?
70. How should automated graders be calibrated?
71. What are the right ablations for Memory OS?
72. What are the right ablations for RAG?
73. What are the right ablations for planning?
74. What are the right ablations for tools?
75. What are the right ablations for recommendation?
76. How should agent runs be replayed?
77. What should an `AgentRun` record store?
78. How should prompt versions be tracked?
79. How should retrieval versions be tracked?
80. How should tool schema versions be tracked?
81. Can model routing reduce cost without hurting outcomes?
82. How should cost-quality trade-offs be measured?
83. How should job scraper quality affect recommendation?
84. Can link health predict job validity?
85. Can source quality predict user conversion?
86. How should company profiles be built from jobs?
87. How should role families be learned?
88. How should skills be normalized?
89. Can skill gaps predict interview success?
90. Can portfolio tasks improve job fit?
91. How should career stage be inferred?
92. Can workflow state be predicted from behavior?
93. How much personalization is too much?
94. How should Jojo express uncertainty?
95. How should Jojo avoid overconfidence?
96. How should Jojo handle conflicting user goals?
97. How should Jojo handle ambiguous queries?
98. How should Jojo choose clarification questions?
99. What is the minimal publishable benchmark?
100. What would make JobPal a lasting research platform?



---

<!-- Source: docs/book/volume5/05-learning-roadmap.md -->

# Volume 5, Appendix 5: Learning Roadmap

## Phase 1: Own the Current Codebase

Read in this order:

1. `JobPal-backend/app/main.py`
2. `JobPal-backend/app/config.py`
3. `JobPal-backend/app/database.py`
4. `JobPal-backend/app/models/*.py`
5. `JobPal-backend/app/api/routes/chat.py`
6. `JobPal-backend/app/services/agent/orchestrator.py`
7. `JobPal-backend/app/services/agent/memory_service.py`
8. `JobPal-backend/app/services/rag_service.py`
9. `JobPal-backend/app/services/tool_calling/*.py`
10. `JobPal-backend/app/services/job_ranking_service.py`

Outcome: explain every backend request path.

## Phase 2: Own the Clients

Read:

1. `AIChatService.swift`
2. `AIChatViewModel.swift`
3. `DataManager.swift`
4. `DatabaseSyncManager.swift`
5. `AIMemoryManager.swift`
6. `AIAgentCard.swift`
7. Harmony `AIService.ets`
8. Harmony `DataManager.ets`

Outcome: explain local-first state and cross-client differences.

## Phase 3: Own Agent Research

Study:

1. RAG.
2. ReAct.
3. Toolformer.
4. Generative Agents.
5. MemGPT.
6. Self-RAG.
7. AutoGen.
8. GraphRAG.
9. Recommender systems.

Outcome: explain JobPal as a research prototype.

## Phase 4: Build Evaluation

Implement:

1. Agent run trace envelope.
2. Prompt versioning.
3. Retrieval evals.
4. Memory promotion evals.
5. Recommendation offline eval.
6. End-to-end career scenarios.

Outcome: turn engineering into publishable evidence.

## Phase 5: Publish and Iterate

Produce:

1. Architecture paper.
2. Memory graph paper.
3. Agentic RAG paper.
4. Recommendation paper.
5. Product case study.

Outcome: JobPal becomes a durable research platform.



---

<!-- Source: docs/book/volume5/06-future-roadmap.md -->

# Volume 5, Appendix 6: Future Roadmap

## Near-term Engineering

1. Move secrets to secret manager and fail closed on default production secrets.
2. Make Alembic the production schema authority.
3. Add migration drift checks.
4. Centralize backend URL configuration in iOS and Harmony.
5. Finish Harmony sync merge policy.
6. Add shared card/action schemas.
7. Add agent run tracing.
8. Add prompt and tool schema versioning.
9. Add redaction-aware logging.
10. Require Redis for public guard in production.

## Agent Runtime

1. Add `AgentRun` table.
2. Add spans for intent, context, memory, RAG, tools, planning, recommendation, model, and response.
3. Add replayable agent fixtures.
4. Add memory correction UI.
5. Add source-aware RAG evals.
6. Add recommendation explanation evals.
7. Add tool approval analytics.

## Memory

1. Move production retrieval to pgvector or a vector service.
2. Add contradiction and supersession evaluation.
3. Add memory decay policy.
4. Add user-facing provenance.
5. Add deletion propagation checks.

## RAG

1. Add source reliability scores.
2. Add stale evidence detection.
3. Add query policy learning.
4. Add knowledge source quality metrics.
5. Add citation correctness tests.

## Recommendation

1. Add offline ranking dataset.
2. Add time-based splits.
3. Add diversity constraints.
4. Add graph-enhanced ranking.
5. Add counterfactual policy evaluation.

## Planning

1. Add plan edit UI.
2. Add task completion feedback.
3. Add replanning triggers.
4. Add learned next-action selection.
5. Add plan usefulness evaluation.

## Deployment

1. Separate worker deployment by default.
2. Add deep health checks.
3. Add OpenTelemetry-compatible tracing.
4. Add secret scanning to CI.
5. Add admin surface isolation.

## Research Milestones

1. Career Memory Graph formalization.
2. Agentic Career RAG benchmark.
3. Grounded LLM job recommendation evaluation.
4. Hierarchical planning ablation.
5. Safe tool autonomy study.

## Long-term Vision

JobPal should become a complete personalized career agent platform:

- It knows the user with consent.
- It retrieves live market evidence.
- It plans next actions.
- It recommends real opportunities.
- It learns from feedback.
- It remains explainable and governable.


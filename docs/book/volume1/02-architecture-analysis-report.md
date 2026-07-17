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


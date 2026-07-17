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


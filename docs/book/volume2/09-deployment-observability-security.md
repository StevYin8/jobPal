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


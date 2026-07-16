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

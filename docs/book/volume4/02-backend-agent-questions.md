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


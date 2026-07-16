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


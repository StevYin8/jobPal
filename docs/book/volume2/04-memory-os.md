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


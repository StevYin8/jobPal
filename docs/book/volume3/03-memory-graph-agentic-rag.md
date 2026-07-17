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


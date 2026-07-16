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


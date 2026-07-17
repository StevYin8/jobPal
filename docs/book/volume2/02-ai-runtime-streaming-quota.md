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


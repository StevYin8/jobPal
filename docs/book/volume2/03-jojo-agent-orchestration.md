# Volume 2, Chapter 3: Jojo Agent Orchestration

## Overview

Jojo's backend agent is implemented in `JobPal-backend/app/services/agent/orchestrator.py`. It is the bridge between product state and language-model behavior.

Jojo does not begin by asking the model what to do. It first builds a structured view of the user, intent, memory, evidence, tools, career plan, and real job candidates. Only then does response generation happen.

## Current Implementation

`AgentOrchestrator.__init__` creates:

- `AgentContextLoader`
- `MemoryService`
- `RAGService`
- `ToolService`
- `LLMJobRecommendationService`
- `CareerUserModelService`
- `CareerPlanningEngine`

`AgentOrchestrator.run(user, request)` performs:

1. `IntentRouter.route(request)`.
2. Small-talk short circuit when appropriate.
3. Requested recommendation count detection.
4. `AgentContextLoader.load`.
5. `CareerUserModelService.build`.
6. Memory event recording for `chat_user_message`.
7. Memory command handling when intent is `memory_update`.
8. Memory context planning.
9. RAG retrieval.
10. Tool execution.
11. Career planning when needed.
12. Memory suggestion extraction and persistence.
13. Agent plan generation.
14. Profile/resume context extraction.
15. LLM job recommendation over real candidate pool.
16. Structured response composition.
17. Trace return.

## Code Analysis

Important files:

- `orchestrator.py`: high-level run pipeline.
- `intent_router.py`: rule-based intent routing and required tools/context.
- `context_loader.py`: account profile, resume library, synced jobs/interviews/resumes, saved jobs.
- `planner.py`: `AgentPlanner.plan`.
- `career_planning_engine.py`: career task graph generation.
- `response_composer.py`: card and prompt-context composition.
- `user_model_service.py`: compact user model.
- `llm_job_recommendation_service.py`: grounded LLM job recommendation.

## Architecture

```mermaid
flowchart TD
    Request["AgentRequest"] --> Intent["IntentRouter"]
    Intent --> Context["AgentContextLoader"]
    Context --> UserModel["CareerUserModelService"]
    UserModel --> Memory["MemoryService.plan_memory_context"]
    Memory --> RAG["RAGService.retrieve"]
    RAG --> Tools["ToolService.run_tools"]
    Tools --> Planner["CareerPlanningEngine"]
    Planner --> Decisions["Memory suggestions and decisions"]
    Decisions --> AgentPlan["AgentPlanner.plan"]
    AgentPlan --> Recs["LLMJobRecommendationService"]
    Recs --> Compose["ResponseComposer.compose"]
    Compose --> Trace["Agent trace and structured_response"]
```

## Workflow

The agent workflow is intentionally deterministic at the top. Intent, context loading, memory retrieval, RAG retrieval, tool selection, and recommendation validation are application code. The LLM is not trusted to invent hidden state.

This answers the most important engineering question: why build an orchestrator instead of one giant prompt?

Because JobPal has real data and real actions. A giant prompt cannot enforce job ID validity, memory lifecycle, tool approvals, private-source ACLs, or feedback loops.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant User
    participant Route as chat.py
    participant Orch as AgentOrchestrator
    participant Intent as IntentRouter
    participant Ctx as ContextLoader
    participant Mem as MemoryService
    participant RAG as RAGService
    participant Tool as ToolService
    participant CPE as CareerPlanningEngine
    participant Rec as Recommendation
    participant Compose as ResponseComposer

    User->>Route: message
    Route->>Orch: run
    Orch->>Intent: route
    Orch->>Ctx: load user context
    Orch->>Mem: record event and retrieve memory context
    Orch->>RAG: retrieve evidence
    Orch->>Tool: run intent tools
    Orch->>CPE: build task graph if needed
    Orch->>Rec: recommend real jobs if requested
    Orch->>Compose: compose cards and prompt sections
    Compose-->>Route: trace
    Route-->>User: streamed answer
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> Routed
    Routed --> SmallTalkDone: small_talk
    Routed --> ContextLoaded
    ContextLoaded --> MemoryCommand: memory_update
    MemoryCommand --> Composed
    ContextLoaded --> MemoryPlanned
    MemoryPlanned --> EvidenceRetrieved
    EvidenceRetrieved --> ToolsRun
    ToolsRun --> CareerPlanned
    CareerPlanned --> MemoryDecisions
    MemoryDecisions --> Recommendations
    Recommendations --> Composed
    SmallTalkDone --> [*]
    Composed --> [*]
```

## Important Classes and Interfaces

- `AgentOrchestrator`: main pipeline.
- `IntentRouter`: maps text/scene to intent, required context, and tool aliases.
- `AgentContextLoader`: bridges account/sync/resume/saved-job data into agent context.
- `AgentPlanner`: turns intent and tool results into high-level plan steps.
- `ResponseComposer`: produces structured cards and prompt context.
- `CareerPlanningEngine`: builds career task graphs.

## Database Schema

The orchestrator reads and writes across:

- `users`
- `user_jobs`, `user_interviews`, `user_resumes`
- `saved_jobs`
- `agent_memory_events`, `agent_memories`, `agent_memory_episodes`
- `agent_tasks`
- `agent_feedback`
- `jobs`, `job_intelligence`, `job_embeddings`

This is why the agent must live server-side.

## Prompt Analysis

`ResponseComposer.render_agent_prompt_context(trace)` builds structured prompt sections:

- Agentic RAG context.
- Plan.
- Memory context.
- User model.
- Profile and resume context.
- Evidence.
- Tools.
- Recommendation status.
- Career planning context.

This is stronger than stuffing raw JSON into the prompt. It lets future evals measure which context section mattered.

## Algorithm

```text
route intent
load context
build user model
record event
retrieve memory
retrieve RAG evidence
execute tools
build career plan
persist memory decisions
generate agent plan
rank real job candidates
compose structured response
return trace
```

## Complexity

The orchestrator is a fan-out/fan-in pipeline. Latency is the sum of:

- database context loading
- memory retrieval
- RAG retrieval
- tool execution
- optional planning
- optional LLM recommendation

Some steps can be parallelized, but writes that create evidence or audit logs should remain ordered.

## Trade-offs

Why rule-first intent routing:

- Fast.
- Predictable.
- Easy to test.
- Avoids model calls for obvious actions.

Why it can fail:

- Keyword rules miss subtle user intent.
- Multilingual phrasing can drift.
- The iOS client also has deterministic shortcuts, creating duplicate routing logic.

Why keep response cards:

- The mobile app can act on structured actions.
- Recommendations are inspectable.
- Memory approvals and job actions can be rendered safely.

## Alternative Designs

- LLM-only router: flexible but less predictable and more expensive.
- LangGraph state graph: more explicit states and resumability.
- Multi-agent AutoGen style: specialized planner, resume agent, job agent, interview agent.
- Tool-first OpenAI Agents style: use a standard run loop and tool schemas.

JobPal should first stabilize one orchestrator trace before splitting agents.

## Performance

The orchestrator should expose per-step timing. Without that, it is hard to know whether memory retrieval, RAG, tool execution, or LLM recommendation dominates latency.

## Security

The orchestrator protects users by:

- Loading private context only for the current user.
- Using RAG ACL checks.
- Running tools through a policy layer.
- Validating recommendations against real jobs.
- Recording memory decisions rather than silently overwriting all memories.

Risk: if any route bypasses orchestrator and calls model directly with private data, the agent governance story becomes fragmented.

## Failure Cases

- Intent route chooses wrong required tools.
- Context summary from client is stale or malformed.
- Memory extraction promotes a weak preference.
- RAG returns no evidence.
- Tool execution partially fails.
- LLM recommendation returns fewer valid jobs than requested.
- Response composer produces cards the client cannot render.

## Optimization

1. Add a typed `AgentRun` table or trace envelope.
2. Put every step under a span with timing and status.
3. Add replay tests for representative conversations.
4. Deduplicate iOS local intent shortcuts and backend router through shared action contracts.
5. Use learned routing only after rule routing has labeled training data.

## Future Evolution

OpenAI style: wrap the orchestrator in a run abstraction with tools, guardrails, handoffs, and trace spans.

Anthropic style: make tool and context boundaries explicit and keep the application in control of side effects.

LangGraph style: convert the pipeline to a state graph with durable checkpoints and resumable nodes.

AutoGen style: add specialized agents after the single-agent task graph is stable.

## Related Papers

- ReAct for interleaving reasoning and action.
- Plan-and-Solve prompting for structured task decomposition.
- Reflexion for feedback-based agent improvement.
- Generative Agents for memory-driven behavior.

## Industrial Comparison

Generic frameworks answer how to run agents. JobPal answers what a career agent should know: applications, resumes, interviews, job markets, preferences, constraints, saved jobs, and feedback.

## Research Opportunities

- Learn intent routing from traces while preserving deterministic safety.
- Study how structured cards improve action completion compared with prose.
- Evaluate whether career planning traces predict user retention.
- Study orchestration failures as a dataset for agent debugging.

## Interview Questions

Easy: What does `AgentOrchestrator` do?

Expected answer: It coordinates intent, context, memory, RAG, tools, planning, recommendation, and response composition.

Medium: Why validate LLM job recommendations?

Expected answer: The user needs real jobs. Validation prevents hallucinated companies, duplicate jobs, wrong cities, and IDs outside the candidate pool.

Hard: How would you convert this orchestrator to LangGraph?

Excellent answer: Define state fields for request, user context, intent, memory plan, evidence, tool results, career plan, recommendations, and response. Convert each service call into a node, add checkpointing after expensive or side-effecting steps, and preserve current service contracts.

## Summary

Jojo's orchestrator is the architectural heart of JobPal. It makes the system an agent rather than a chat endpoint by grounding answers in memory, evidence, tools, plans, and real jobs.


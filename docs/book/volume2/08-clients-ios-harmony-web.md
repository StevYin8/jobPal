# Volume 2, Chapter 8: Clients: iOS, Harmony, and Web

## Overview

JobPal has three user-facing client surfaces:

- iOS SwiftUI app.
- Harmony ArkTS app.
- Backend-mounted web pages.

The clients are not passive. iOS in particular owns local-first state, deterministic agent shortcuts, card actions, local session memory, StoreKit, CloudKit, backend sync, and SSE parsing.

## Current Implementation

iOS key files:

- `JobPal-Ios/JobPal/Services/AIChatService.swift`
- `JobPal-Ios/JobPal/ViewModels/AIChatViewModel.swift`
- `JobPal-Ios/JobPal/Services/DataManager.swift`
- `JobPal-Ios/JobPal/Services/DatabaseSyncManager.swift`
- `JobPal-Ios/JobPal/Services/AuthService.swift`
- `JobPal-Ios/JobPal/Services/JobListingService.swift`
- `JobPal-Ios/JobPal/Services/SavedJobsService.swift`
- `JobPal-Ios/JobPal/Services/AIMemoryManager.swift`
- `JobPal-Ios/JobPal/Services/StoreKitManager.swift`
- `JobPal-Ios/JobPal/Models/AIAgentCard.swift`
- `JobPal-Ios/JobPal/Models/Job.swift`
- `JobPal-Ios/JobPal/Models/JobListing.swift`
- `JobPal-Ios/JobPal/Models/CareerProfile.swift`

Harmony key files:

- `JobPal-Harmony/entry/src/main/ets/services/AIService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/DataManager.ets`
- `JobPal-Harmony/entry/src/main/ets/services/AuthService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/JobListingService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/CloudSyncService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/HuaweiIAPService.ets`
- `JobPal-Harmony/entry/src/main/ets/services/PaymentService.ets`
- `JobPal-Harmony/entry/src/main/ets/constants/Config.ets`

Web key files:

- `JobPal-backend/app/web/jobs.html`
- `JobPal-backend/app/main.py` web routes
- `JobPal-backend/tests/unit/test_web_pages.py`

## Code Analysis

iOS `DataManager` stores private application-tracking `Job` records, interviews, resumes, public-track data, subscription status, AI consent, and sync settings. It can sync to CloudKit and to backend `/sync`.

iOS `AIChatService` streams `/api/ai/chat`, parses SSE, falls back to `/ai/chat/sync` on parse failures, sends context summaries, and exposes memory APIs.

iOS `AIChatViewModel` adds local deterministic behavior: job search intent, save/apply actions, add-to-dashboard actions, interview prep, offer comparison, resume flows, and card action dispatch.

iOS `AIMemoryManager` defines memory authority boundaries:

- Backend-authoritative: user profile, AI preferences, behavior patterns, conversation summaries, recent resumes, mentioned info.
- Local session cache: recent searches, session messages, current search results, inquiry state.

Harmony `DataManager.ets` stores local jobs, resumes, persona, profile, Pro status, MBTI results, chat sessions, job intention, career profile, and AI consent.

Harmony `AIService.ets` calls the backend chat, JD parse/match, interview parse, resume optimize, and usage APIs. It builds a simpler context summary than iOS and parses SSE from a full string response.

Harmony `CloudSyncService.ets` supports upload/download/sync skeletons but its merge strategy is incomplete in current code.

## Architecture

```mermaid
flowchart TD
    subgraph IOS["iOS"]
        IOSData["DataManager"]
        IOSChat["AIChatViewModel / AIChatService"]
        IOSMem["AIMemoryManager"]
        IOSStore["StoreKitManager"]
        IOSSync["CloudKit + DatabaseSyncManager"]
    end

    subgraph Harmony["Harmony"]
        HData["DataManager.ets"]
        HAI["AIService.ets"]
        HAuth["AuthService.ets"]
        HIAP["HuaweiIAPService.ets"]
        HSync["CloudSyncService.ets"]
    end

    subgraph Backend["FastAPI"]
        API["/api"]
        Web["/jobs /login /"]
    end

    IOSChat --> API
    IOSData --> API
    IOSStore --> API
    IOSSync --> API
    HAI --> API
    HAuth --> API
    HIAP --> API
    HSync --> API
    Web --> API
```

## Workflow

iOS chat flow:

1. `AIChatViewModel.sendMessage` appends user message.
2. Local deterministic handlers may satisfy action immediately.
3. Otherwise `AIChatService.streamChatAsync` sends backend request with `agentMode: true`.
4. The backend streams progress/content/done events.
5. View model updates the visible message and cards.
6. On `done`, usage and agent trace are stored.

iOS job save flow:

1. User taps save.
2. `SavedJobsService.saveJob` syncs to backend if logged in, otherwise local only.
3. It records a `job_saved` memory event.
4. Backend memory may promote preference evidence.

Harmony AI flow:

1. `AIService.sendMessage` builds context summary from local data.
2. It posts to `/api/ai/chat`.
3. It parses SSE-style response text.
4. It returns accumulated content.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant UI as iOS AIChatViewModel
    participant Service as AIChatService
    participant Backend as /api/ai/chat
    participant Agent as AgentOrchestrator
    participant UIState as Messages/Cards

    UI->>UI: local intent check
    UI->>Service: streamChatAsync
    Service->>Backend: POST with context_summary
    Backend->>Agent: agent_mode run
    Backend-->>Service: SSE progress/content/done
    Service-->>UI: events
    UI->>UIState: update content/cards/trace
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> LocalDraft
    LocalDraft --> LocalHandled: deterministic shortcut
    LocalDraft --> Streaming: backend needed
    Streaming --> WaitingFirstToken
    WaitingFirstToken --> Receiving
    Receiving --> Done
    Receiving --> Error
    Error --> SyncFallback
    SyncFallback --> Done
    LocalHandled --> [*]
    Done --> [*]
```

## Important Classes and Interfaces

- iOS `ChatMessage`, `ChatRequest`, `AIChatAgentTrace`.
- iOS `AIAgentCard`, `AIAgentAction`, `AIAgentCardButton`.
- iOS `Job`: private tracking record.
- iOS `JobListingItem`/`JobListingDetail`: public backend job listing.
- Harmony `Job`, `Resume`, `ChatMessage`, `JobListing` models.
- `AuthService` on both clients.

## Database Schema

Clients do not own backend schema, but they serialize data to:

- `/api/sync/upload` and `/api/sync/download`.
- `/api/auth/user/profile`.
- `/api/resume-library`.
- `/api/saved-jobs`.
- `/api/agent/memory/events`.

iOS local persistence is mostly `UserDefaults`; Harmony uses ArkData preferences. This is simple but not ideal for large data or complex conflict resolution.

## Prompt Analysis

Clients provide `context_summary` to Jojo. iOS includes active jobs, status counts, recent jobs, default resume extracted text, upcoming interviews, profile snapshot, recent search, and mentioned hints. Harmony currently includes jobs and resume metadata but not extracted PDF content.

The backend must treat client context as helpful but not authoritative. Server-side context loading is still necessary.

## Algorithm

Client context summary:

```text
collect local jobs/resumes/interviews/profile -> compact JSON -> send with chat request
```

Sync merge:

```text
download server data -> append missing local IDs -> upload merged data
```

iOS implements this more concretely than Harmony.

## Complexity

Client complexity is state complexity:

- Local private tracking state.
- Remote public jobs.
- Saved public jobs.
- Account profile.
- Resume files.
- Chat sessions.
- Memory mirrors.
- Payments.
- Sync.

The hardest bug class is cross-store inconsistency.

## Trade-offs

Why local-first:

- Fast UX.
- Offline-ish data access.
- Guest use.
- Lower backend dependency for private tracking.

Why backend-authoritative memory:

- Cross-client consistency.
- Auditability.
- Privacy governance.
- Better retrieval.

Why deterministic client shortcuts:

- Better responsiveness for common flows.
- Rich card actions.

Why this is risky:

- Logic can diverge from backend agent router.
- Harmony parity becomes harder.

## Alternative Designs

- Backend-only state: easier consistency, worse offline/local UX.
- Client-only memory: private and fast, but poor cross-device and weak research traceability.
- Shared generated client SDK: stronger API consistency.
- SQLite/CoreData/SwiftData local store: better than `UserDefaults` for larger iOS data.

## Performance

iOS streams true SSE and updates UI incrementally. Harmony currently parses the returned SSE text after request completion, which may reduce perceived streaming benefits depending on platform HTTP behavior.

## Security

Risks:

- Tokens are stored in local preferences/UserDefaults-like storage.
- Backend URL is hard-coded in multiple files.
- Resume content may be sent in context summaries.
- Client-provided context can be stale or manipulated.

Controls:

- Backend auth remains authoritative.
- Memory writes go through backend APIs.
- Payments are synced to server for entitlement reconciliation.

## Failure Cases

- iOS local job differs from backend `UserJob`.
- Saved job local ID set differs from server.
- Chat stream parse fails and fallback is needed.
- StoreKit transaction sync succeeds locally but not server-side.
- Harmony config points to one host while services call another.
- Harmony cloud sync merge does not actually resolve conflicts yet.

## Optimization

1. Generate shared API schemas for Swift and ArkTS.
2. Centralize client base URL per environment.
3. Move large local datasets away from simple preferences.
4. Define shared card/action protocol across iOS, Harmony, and web.
5. Add sync conflict policy tests.

## Future Evolution

OpenAI style: clients become renderers of agent run events and structured tool results.

Anthropic style: clients present clear consent boundaries for private context.

LangGraph style: client actions resume backend graph runs rather than duplicating workflow logic.

AutoGen style: avoid multi-agent client orchestration; keep it server-side.

## Related Papers

- Human-agent interaction.
- Mixed-initiative interfaces.
- Personal information management.
- Long-term user modeling.

## Industrial Comparison

Successful productivity apps are local-feeling but cloud-consistent. JobPal is moving in that direction, but its agent layer raises the stakes: memory and recommendations must stay coherent across clients.

## Research Opportunities

- Cross-device memory consistency.
- Local session memory versus backend long-term memory.
- Card-based agent UX versus prose-only agent UX.
- User trust in memory approval cards.

## Interview Questions

Easy: What is the difference between iOS `Job` and backend `Job`?

Expected answer: iOS `Job` is a private application-tracking record; backend `Job` is a public scraped listing.

Medium: Why should backend memory be authoritative?

Expected answer: It supports cross-client consistency, audit, privacy controls, retrieval, and evaluation.

Hard: How would you reduce duplicated agent logic between iOS and backend?

Excellent answer: Define a shared action/card schema, move intent decisions with lasting state to the backend, keep only latency-sensitive UI shortcuts locally, and generate typed clients from API schemas.

## Summary

The clients make JobPal feel like a real product. The backend makes JobPal coherent as an agent. The next challenge is shared contracts.


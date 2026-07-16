# Volume 4, Chapter 4: Client, Sync, and Product System Design Questions

## Overview

The clients are part of the architecture. iOS and Harmony keep local state, build context summaries, render AI cards, and sync with the backend.

## Client Questions

Q: Why is iOS local-first?

Expected answer: Users can track jobs quickly and use the app before or without complete cloud sync.

Excellent answer: Career tracking has frequent small edits. Local-first keeps UX fast, while backend sync turns local actions into durable, cross-device, agent-readable evidence.

Q: What does `AIChatViewModel` do?

Expected answer: It manages chat messages, streaming, cards, local intents, and actions.

Excellent answer: It is the client-side agent UX coordinator: it handles deterministic shortcuts, builds context, starts SSE, updates messages/cards, handles watchdogs, and dispatches card actions like save/apply/add job.

## Sync Questions

Q: What sync paths exist?

Expected answer: iOS has CloudKit sync and backend database sync; Harmony has backend cloud sync skeleton; resume library sync uses account profile/resume endpoints.

Excellent answer: There are multiple sync domains, and that is a consistency challenge: private tracking records, chat sessions, resumes, saved public jobs, profile, job intention, AI consent, and purchases each have different authorities.

Q: How would you handle conflicts?

Excellent answer: Use per-record IDs, updated timestamps, tombstones for deletes, field-level merge where safe, server-authoritative records for account/payment/memory, and user-visible conflict resolution for destructive cases.

## Product System Design

Q: Design AI cards.

Excellent answer:

- Card type.
- Stable ID.
- Title/body/status.
- Buttons with action type and payload.
- Form fields for collection.
- Disabled/consumed state.
- Backend-compatible action names.
- Client rendering fallback for unknown card type.

Q: Why cards instead of prose-only responses?

Expected answer: Cards support actions.

Excellent answer: Career workflows need structured follow-through: save job, apply, approve memory, submit preferences, compare offers. Cards make agent output executable and auditable.

## Failure Cases

Q: What happens if the client and backend disagree about saved jobs?

Excellent answer: Logged-in server state should win for saved public jobs. Local state can cache for responsiveness, but refresh should reconcile from `/saved-jobs/ids`.

Q: What happens if a stream fails?

Excellent answer: iOS can fall back to sync chat. The UI should show partial content carefully, avoid duplicate messages, and preserve trace/error context.

## Optimization

Q: How would you improve iOS local storage?

Excellent answer: Move larger structured data from `UserDefaults` to SQLite/CoreData/SwiftData, keep small preferences in `UserDefaults`, and add migrations.

Q: How would you improve Harmony parity?

Excellent answer: Centralize API config, implement the same card/action contract, finish sync merge, align memory event emission, and test against shared backend fixtures.

## Security

Q: Is client context trustworthy?

Expected answer: No.

Excellent answer: Client context is useful for UX but backend must verify user identity and load authoritative data for private memory, recommendations, and payments.

Q: What sensitive data can clients send?

Expected answer: Resumes, profile, job notes, interviews, chat messages.

Excellent answer: The app should request consent, minimize context, avoid logging raw content, and rely on backend ACL and deletion flows.

## Coding Exercise: SSE Parser

Prompt: Parse lines like `event: message` and `data: {"content":"hi"}`.

Excellent answer:

- Split by blank event boundaries.
- Handle multiple data lines.
- Ignore event lines when not needed.
- Parse JSON.
- Handle `[DONE]`.
- Keep partial buffer for incomplete chunks.

## Research Questions

Q: How does card UX affect agent outcomes?

Excellent answer: Compare prose-only advice with structured cards on action completion, user trust, error recovery, and retention.

## Summary

Client interviews are about state authority. Know which state is local, which is server-authoritative, and which is a cache.


# Volume 5, Appendix 1: Glossary

## Agent

In JobPal, an agent is not only an LLM response. It is an orchestrated system that routes intent, loads context, retrieves memory and evidence, calls tools, plans tasks, recommends jobs, and returns structured outputs.

## AgentMemory

The durable memory note table in `JobPal-backend/app/models/agent.py`. It stores long-term career-relevant conclusions with confidence, status, source refs, keywords, embeddings, lifecycle metadata, and auditability.

## AgentMemoryEvent

Raw behavior evidence such as job views, saves, apply clicks, chat statements, resume actions, and interview events.

## AgentMemoryEpisode

A grouped career thread built from related memory events.

## AgentMemoryLink

A typed relationship between memories, such as supports, contradicts, updates, supersedes, caused_by, or same_thread.

## Agentic RAG

Retrieval that is selected and controlled by the agent workflow rather than a single static retriever. JobPal retrieves from jobs, companies, knowledge, private user data, memory, and task state.

## AgentRun

A proposed future trace envelope that would connect intent, context, memory, RAG, tools, planning, model output, recommendation, cost, latency, and feedback.

## Career Memory Graph

A research proposal that treats JobPal memory events, episodes, memory notes, jobs, skills, companies, tasks, and outcomes as a temporal heterogeneous graph.

## Career Planning Engine

`CareerPlanningEngine` builds career task graphs and execution plans from user state, memory, goals, and tool capabilities.

## Career Task Graph

A graph of career tasks such as positioning, resume, skill, portfolio, job search, applications, interviews, offers, and reflection.

## Context Summary

Client-provided compact JSON about local user state. It is helpful but not authoritative.

## Jojo

JobPal's AI career agent persona and backend agent pipeline.

## Job

Ambiguous term. Backend `Job` is a public scraped job listing. iOS `Job` is a private application-tracking record. Backend `UserJob` is the synced private tracking record.

## KnowledgeChunk

A retrievable chunk in the RAG knowledge base.

## LLM Job Recommendation

The constrained recommendation path where the LLM ranks only real candidate job IDs and backend validation rejects invalid output.

## Memory OS

The nickname for JobPal's memory subsystem: events, episodes, memories, links, vector index, jobs, and audit logs.

## Public Job Guard

Rate and abuse controls for unauthenticated public job APIs.

## RAGService

The backend service that retrieves evidence across public and private sources with ACL and budget metadata.

## ToolSpec

The canonical definition of a tool: name, version, schema, risk, side effect level, timeout, cache, and output contract.

## Tool Calling Runtime

The registry, router, validator, policy, approval, executor, cache, idempotency, and trace system for Jojo tools.

## UserJob

Backend private application-tracking record synced from client data.

## Vector Index

Retrieval representation for memory or knowledge. Current fallback can use deterministic hash embeddings; production research should use real embeddings and vector search.


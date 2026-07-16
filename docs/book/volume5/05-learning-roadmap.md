# Volume 5, Appendix 5: Learning Roadmap

## Phase 1: Own the Current Codebase

Read in this order:

1. `JobPal-backend/app/main.py`
2. `JobPal-backend/app/config.py`
3. `JobPal-backend/app/database.py`
4. `JobPal-backend/app/models/*.py`
5. `JobPal-backend/app/api/routes/chat.py`
6. `JobPal-backend/app/services/agent/orchestrator.py`
7. `JobPal-backend/app/services/agent/memory_service.py`
8. `JobPal-backend/app/services/rag_service.py`
9. `JobPal-backend/app/services/tool_calling/*.py`
10. `JobPal-backend/app/services/job_ranking_service.py`

Outcome: explain every backend request path.

## Phase 2: Own the Clients

Read:

1. `AIChatService.swift`
2. `AIChatViewModel.swift`
3. `DataManager.swift`
4. `DatabaseSyncManager.swift`
5. `AIMemoryManager.swift`
6. `AIAgentCard.swift`
7. Harmony `AIService.ets`
8. Harmony `DataManager.ets`

Outcome: explain local-first state and cross-client differences.

## Phase 3: Own Agent Research

Study:

1. RAG.
2. ReAct.
3. Toolformer.
4. Generative Agents.
5. MemGPT.
6. Self-RAG.
7. AutoGen.
8. GraphRAG.
9. Recommender systems.

Outcome: explain JobPal as a research prototype.

## Phase 4: Build Evaluation

Implement:

1. Agent run trace envelope.
2. Prompt versioning.
3. Retrieval evals.
4. Memory promotion evals.
5. Recommendation offline eval.
6. End-to-end career scenarios.

Outcome: turn engineering into publishable evidence.

## Phase 5: Publish and Iterate

Produce:

1. Architecture paper.
2. Memory graph paper.
3. Agentic RAG paper.
4. Recommendation paper.
5. Product case study.

Outcome: JobPal becomes a durable research platform.


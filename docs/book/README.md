# JobPal Agent

## From Engineering Implementation to Research Prototype

This is the official technical book of JobPal. It treats JobPal as both a production engineering system and a concrete research prototype for personalized LLM agents.

The book is grounded in the repository as inspected on 2026-07-16. When a capability is present in source code, it is described as the current system. When a capability appears only in PRDs, papers, or architectural comparison, it is explicitly marked as a future proposal or research direction.

Start with [SUMMARY.md](SUMMARY.md) for the full table of contents. The most important foundation chapter is [Volume 1, Chapter 2: Architecture Analysis Report](volume1/02-architecture-analysis-report.md).

## Volumes

- [Volume 1: System Position and Architecture](volume1/01-introduction.md)
- [Volume 2: Engineering Handbook](volume2/01-backend-api-runtime.md)
- [Volume 3: Research Handbook](volume3/01-research-positioning.md)
- [Volume 4: Interview Handbook](volume4/01-interview-strategy.md)
- [Volume 5: Appendix](volume5/01-glossary.md)

## Source Grounding

Primary implementation anchors:

- `JobPal-backend/app/main.py`
- `JobPal-backend/app/config.py`
- `JobPal-backend/app/models/*.py`
- `JobPal-backend/app/api/routes/*.py`
- `JobPal-backend/app/services/agent/*.py`
- `JobPal-backend/app/services/tool_calling/*.py`
- `JobPal-backend/app/services/rag_service.py`
- `JobPal-backend/app/services/job_ranking_service.py`
- `JobPal-backend/app/scraper/*.py`
- `JobPal-Ios/JobPal/Services/*.swift`
- `JobPal-Ios/JobPal/Models/*.swift`
- `JobPal-Harmony/entry/src/main/ets/services/*.ets`
- `JobPal-backend/tests/**/*.py`
- `docs/RAG/*.md`, `docs/Tool/*.md`, `docs/memory/*.md`, `docs/planned/*.md`


# JobPal Jojo RAG Tool Calling Design v1

Date: 2026-07-03
Scope: Jojo Tool Calling Engine + RAG Knowledge Base Engine

## Goal

Jojo should use RAG as a first-class read-only tool before giving career advice. The tool returns evidence, citations, ACL metadata, freshness hints, and warnings. It does not generate final answers and does not let the LLM query databases directly.

## Tool Contract

Canonical tool:

```text
rag.retrieve
```

Compatibility tool:

```text
knowledge.retrieve
```

`knowledge.retrieve` remains available for older planner/tool names and delegates to the same RAG service when a database session is present.

Input:

```json
{
  "query": "AI Agent RAG 岗位怎么准备",
  "intent": "career_planning",
  "knowledge_types": ["job", "company", "skill_knowledge", "user_private", "memory"],
  "limit": 8,
  "context_budget_chars": 6000
}
```

Output:

```json
{
  "items": [],
  "citations": [],
  "retrieval_plan": [],
  "warnings": [],
  "metadata": {
    "acl": {
      "public_types": [],
      "private_types": [],
      "private_scope": "current_user",
      "llm_direct_db_access": false
    },
    "context_budget": {
      "budget_chars": 6000,
      "used_chars": 4200,
      "selected_count": 8,
      "candidate_count": 14,
      "omitted_count": 6
    }
  }
}
```

## Knowledge Types

- `job`: live JobPal job listings and JD evidence.
- `company`: company profiles plus job-derived company aggregates.
- `career_knowledge`: general JobPal job-search methodology.
- `skill_knowledge`: skill stack and gap-analysis guidance.
- `resume_template`: curated resume structure and rewrite patterns.
- `interview_experience`: interview prep and debrief patterns.
- `industry_knowledge`: industry and role-family signals.
- `recruiting_timeline`: campus and deadline guidance.
- `user_private`: current user's profile, resumes, applications, and interviews from loaded context.
- `memory`: Jojo Memory Engine retrieval for the current user.
- `task_state`: open Career Task Graph state for the current user.

## Execution Flow

```text
User message
  -> IntentRouter
  -> AgentOrchestrator
  -> RAGService.retrieve(...)
  -> evidence + citations
  -> ToolService runs rag.retrieve and intent-specific tools
  -> CareerPlanningEngine may request more tools through canonical ToolSpec
  -> ResponseComposer receives grounded evidence
```

## Design Rules

1. Public and private sources stay source-typed and ACL tagged.
2. RAG is read-only: `risk_level=L0`, `side_effect_level=read_only`.
3. Tool results are structured JSON so Planner, Memory, and Response Composer can reuse them.
4. Existing tools stay intact. `job.search`, `company.search`, `memory.read`, `resume.parse`, `jd.parse`, and other tools continue to work.
5. Citations are built from source metadata; final answers should cite evidence instead of inventing job/company facts.

## Optimization Pass

The implementation keeps the retrieval strategy centralized in `RAGService`:

- Intent presets live in one place through `RAGService.knowledge_types_for_intent(...)`.
- Tool schema `knowledge_types` uses the same canonical enum/aliases as the retriever.
- Private sources are skipped unless a real current user is present.
- Query expansion can use selected job and current user's career profile when private access is available.
- Rerank combines base retriever score, lexical overlap, and source priority.
- Context selection enforces `context_budget_chars` and reports omitted evidence.
- Warnings are emitted for skipped private sources, missing public source hits, stale evidence, and budget truncation.

# Volume 2, Chapter 6: Recommendation and Job Intelligence

## Overview

JobPal has two recommendation layers:

1. Deterministic/personalized ranking for `/api/agent/recommendations/jobs`.
2. LLM-assisted recommendation inside Jojo, constrained to real jobs.

The key implementation files are:

- `JobPal-backend/app/services/agent/recommendation_service.py`
- `JobPal-backend/app/services/agent/llm_job_recommendation_service.py`
- `JobPal-backend/app/services/agent/job_intelligence_service.py`
- `JobPal-backend/app/services/agent/user_model_service.py`
- `JobPal-backend/app/services/job_ranking_service.py`
- `JobPal-backend/app/models/agent.py`

## Current Implementation

`CareerUserModelService.build` creates a compact user model from:

- Career profile and job intention.
- Resume library.
- Memories.
- Synced user jobs, interviews, resumes.
- Saved jobs.
- Feedback.

It infers user stage and workflow state such as exploring, active applying, interviewing, offer comparison, written-test pending, resume uploaded, direction confirmed, or unpositioned.

`JobIntelligenceService` parses job requirements into structured intelligence:

- Core skills.
- Soft skills.
- Hidden requirements.
- Seniority.
- Role family.
- Industry tags.
- Hard constraints.
- Risk tags.
- Fit tags.
- Summary.

It also stores deterministic embeddings and computes personalized fit scores.

`RecommendationService` blends personalized fit with base ranking and records feedback.

`LLMJobRecommendationService` ranks a real candidate pool and validates every recommended job ID before cards are shown.

## Code Analysis

The LLM recommendation prompt is unusually strict. It tells the model:

- Recommend only from provided candidate `job_id`s.
- Return the requested count when possible.
- Respect city constraints.
- Do not invent unknown companies.
- Use consecutive ranks.
- Provide grounded reasons, risks, actions, and evidence.

The backend then validates:

- Job ID exists in candidate pool.
- No duplicate IDs.
- Excluded IDs and signatures are not reused.
- Unknown or fake company names are not shown.
- City constraints hold.
- Count mismatch becomes a warning rather than silent hallucination.

## Architecture

```mermaid
flowchart TD
    UserData["Profile, resumes, jobs, interviews, memories, feedback"] --> Model["CareerUserModelService"]
    Jobs["Public Job table"] --> BaseRank["job_ranking_service"]
    Jobs --> Intel["JobIntelligenceService"]
    Model --> Intel
    Intel --> Fit["personalized fit score"]
    BaseRank --> Blend["weighted blend"]
    Fit --> Blend
    Blend --> Cards["recommendation cards"]
    Cards --> Feedback["AgentFeedback"]
    Feedback --> Model

    JojoReq["Jojo recommendation request"] --> Pool["real candidate pool from job.search"]
    Pool --> LLM["LLMJobRecommendationService"]
    LLM --> Validate["strict backend validation"]
    Validate --> JojoCards["structured Jojo cards"]
```

## Workflow

Deterministic recommendation:

1. Build user model.
2. Exclude recent negative feedback.
3. Search and rank jobs.
4. Analyze job intelligence.
5. Score fit against user model.
6. Blend personalized and base ranking.
7. Return cards and reasons.
8. Store feedback when user responds.

LLM recommendation:

1. Use `job.search` to build candidate pool.
2. Ask LLM to rank only those candidates.
3. Validate model output.
4. Enrich with job fields.
5. Compose cards.

## Sequence Diagram

```mermaid
sequenceDiagram
    participant Client
    participant API as /api/agent/recommendations/jobs
    participant UM as UserModel
    participant Rank as JobRanking
    participant Intel as JobIntelligence
    participant DB as Database

    Client->>API: request recommendations
    API->>UM: build user model
    UM->>DB: profile, memories, feedback, jobs
    API->>Rank: search_and_rank
    Rank->>DB: active jobs
    API->>Intel: score_fit per job
    Intel->>DB: job intelligence and embeddings
    API-->>Client: ranked recommendations
```

## State Machine

```mermaid
stateDiagram-v2
    [*] --> CandidatePool
    CandidatePool --> Ranked
    Ranked --> Personalized
    Personalized --> Displayed
    Displayed --> PositiveFeedback
    Displayed --> NegativeFeedback
    PositiveFeedback --> UserModelUpdated
    NegativeFeedback --> ExcludedRecently
    UserModelUpdated --> [*]
    ExcludedRecently --> [*]
```

## Important Classes and Interfaces

- `CareerUserModelService`
- `JobIntelligenceService`
- `RecommendationService`
- `LLMJobRecommendationService`
- `AgentFeedback`
- `JobIntelligence`
- `JobEmbedding`

## Database Schema

Recommendation-related tables:

- `jobs`
- `job_intelligence`
- `job_embeddings`
- `agent_feedback`
- `agent_memories`
- `saved_jobs`
- `user_jobs`
- `user_interviews`
- `user_resumes`

## Prompt Analysis

The LLM recommendation prompt is not asking the model to invent jobs. It asks for judgment over a bounded set. This is the correct way to use an LLM in recommendation: generation is constrained by retrieval.

## Algorithm

Personalized score in `JobIntelligenceService.score_fit` combines:

- Hash-vector cosine similarity.
- Target role match.
- Target city match.
- Skill overlap and gaps.
- Salary fit.
- Negative preference penalties.
- Reasons, risks, and next actions.

`RecommendationService` combines personalized score and base ranking with a heavier weight on personalization.

## Complexity

Base ranking queries a bounded candidate set. Per-job intelligence scoring is O(n) over candidates. LLM reranking cost scales with candidate pool text length, so the pool must stay bounded and compressed.

## Trade-offs

Why combine deterministic ranking and LLM ranking:

- Deterministic ranking is stable, explainable, and cheap.
- LLM ranking can synthesize nuanced reasons and risks.
- Validation keeps LLM output grounded.

Why not collaborative filtering first:

- Early products lack dense interaction matrices.
- Career preferences are sparse, high-stakes, and contextual.
- Content and memory signals are more immediately useful.

Why not show fake jobs:

- Trust collapses if the agent recommends nonexistent companies or jobs.

## Alternative Designs

- Pure BM25/filter ranking: cheap but weak personalization.
- Two-tower neural retrieval: scalable but needs training data.
- Learning-to-rank: strong once enough labels exist.
- Graph recommendation: promising because users, skills, companies, roles, memories, and jobs form a heterogeneous graph.
- LLM-only recommendation: unacceptable without real candidate validation.

## Performance

Recommendation quality depends on candidate recall first. If the candidate pool misses good jobs, no reranker can recover. Job search completeness, source quality, and link health matter as much as model scoring.

## Security

Recommendation must avoid:

- Using private memories across users.
- Revealing hidden profile fields in public contexts.
- Recommending inactive or broken job links.
- Presenting inferred sensitive traits as facts.

## Failure Cases

- User model overfits one recent search.
- Negative feedback excludes too broadly.
- Job intelligence parser misses hidden requirements.
- LLM returns invalid IDs or wrong cities.
- Unknown company name leaks to UI.
- Base ranking recall misses niche roles.

## Optimization

1. Add offline recommendation eval with held-out save/apply signals.
2. Add diversity constraints by company, role family, and source.
3. Train a lightweight learning-to-rank model when feedback volume supports it.
4. Add explanation faithfulness tests.
5. Use memory contradiction signals to avoid stale preferences.

## Future Evolution

OpenAI style: use structured outputs and evals around recommendation generation, with real candidate grounding.

Anthropic style: emphasize uncertainty, evidence, and user control for inferred preferences.

LangGraph style: make recommendation a subgraph: recall, filter, score, explain, validate, feedback.

AutoGen style: split market analyst, user-model, and recommender agents only after validation is strong.

JobPal should evolve toward a graph-enhanced recommender where users, memories, skills, jobs, companies, and outcomes are typed nodes.

## Related Papers

- Neural Collaborative Filtering.
- BERT4Rec and sequential recommendation.
- MIND for user interest modeling.
- LLM recommender system surveys.
- Graph neural recommendation literature.

## Industrial Comparison

Industrial recommenders usually separate recall, ranking, reranking, and exploration. JobPal has early versions of these ideas: job search recall, deterministic ranking, LLM reranking, validation, feedback, and exclusions.

## Research Opportunities

- Career Memory Graph recommendation.
- LLM-generated explanations with faithfulness constraints.
- Cold-start job recommendation from resumes and intentions.
- Feedback learning from save, unsave, view, apply-click, not interested, and interview outcomes.
- Counterfactual evaluation of recommendation policies.

## Interview Questions

Easy: Why validate LLM recommendations?

Expected answer: To prevent hallucinated jobs and ensure every card maps to a real active job.

Medium: What is cold-start in JobPal?

Expected answer: New users may have little feedback; the system must use profile, resume, intention, and early behavior.

Hard: How would you design an offline recommender experiment?

Excellent answer: Use historical interactions with time-based splits, hide future saves/apply-clicks, compare base ranking, content-based fit, memory-enhanced ranking, and LLM reranking. Measure recall@k, nDCG@k, diversity, invalid recommendation rate, and explanation faithfulness.

## Summary

JobPal's recommender is promising because it grounds LLM judgment in real jobs and user memory. Its research path is graph-enhanced, feedback-aware, and explanation-faithful recommendation.

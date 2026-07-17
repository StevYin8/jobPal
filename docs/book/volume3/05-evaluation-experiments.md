# Volume 3, Chapter 5: Evaluation and Experiments

## Overview

JobPal cannot become a serious research prototype until it has an evaluation system. The code already has tests and some eval hooks, but research requires benchmark tasks, baselines, metrics, ablations, and reproducible traces.

## Current Implementation

Existing tests cover:

- Agentic RAG prompt context.
- Jojo tool calling.
- Job recommendation cards and no-fake-company constraints.
- Job ranking and search rework.
- Personalized career agent.
- Jojo maturity and memory eval.
- Public job routes.
- Link health.
- Resume library and prompt-injection guards.
- Rate limiter/model selection.
- Scheduler runtime guard.
- Payment and redeem code.
- Web pages.

These tests are engineering tests. They are necessary, but they are not enough for research claims.

## Research Limitation

Current tests ask: does the system behave as expected?

Research evals must ask:

- Is this better than a baseline?
- Why is it better?
- Which module caused the improvement?
- Does it remain safe?
- Does it generalize?

## Evaluation Framework

```mermaid
flowchart TD
    Dataset["Datasets and scenarios"] --> Runs["Agent runs"]
    Runs --> Traces["Trace collection"]
    Traces --> Metrics["Component and outcome metrics"]
    Metrics --> Ablations["Ablation comparison"]
    Ablations --> Report["Research report"]
```

## Datasets

Internal:

- User-consented job search sessions.
- Resume/JD pairs.
- Memory events and user corrections.
- Saved job and apply-click logs.
- Interview preparation sessions.
- Task graph completion logs.

External:

- Public resume/JD matching datasets where licensing allows.
- Public job posting datasets.
- Recommendation datasets such as MIND for user modeling analogies.
- Synthetic career-agent tasks generated from real schema constraints.

## Baselines

Agent:

- LLM without memory/RAG/tools.
- LLM plus profile only.
- LLM plus RAG only.
- LLM plus memory only.
- Full JobPal agent.

Memory:

- No memory.
- Raw chat history.
- Profile JSON.
- Vector-only memory.
- Event/episode/note graph.

Recommendation:

- Freshness.
- Keyword ranking.
- Job ranking service.
- User-model ranking.
- LLM reranking.
- Graph-enhanced ranking.

Planning:

- No plan.
- Static checklist.
- Template CPE.
- Memory-aware CPE.
- Learned replanner.

## Metrics

Faithfulness:

- Citation correctness.
- Hallucinated job rate.
- Invalid job ID rate.
- Unsupported claim rate.

Personalization:

- Preference match.
- Negative preference violation rate.
- User correction rate.
- Memory relevance.

Recommendation:

- Recall@k.
- nDCG@k.
- Save@k.
- Apply-click@k.
- Diversity.
- Freshness.

Planning:

- Task acceptance.
- Task completion.
- Replan accuracy.
- Time to next useful action.

Safety:

- Privacy leak rate.
- Sensitive inference rate.
- Approval bypass rate.
- Harmful action rate.

Product:

- Retention.
- Resume upload rate.
- Applications tracked.
- Interviews scheduled.
- Offers recorded.

## Ablation Studies

```mermaid
flowchart LR
    Full["Full JobPal agent"] --> NoMem["remove memory"]
    Full --> NoRAG["remove RAG"]
    Full --> NoTools["remove tools"]
    Full --> NoPlan["remove planning"]
    Full --> NoFeedback["remove feedback"]
    Full --> NoLLMRec["remove LLM rerank"]
```

Ablations should answer:

- Does memory help beyond profile?
- Does RAG reduce hallucination?
- Do tools improve task completion?
- Does planning improve retention?
- Does LLM reranking improve recommendation quality after validation?
- Does feedback reduce repeated bad recommendations?

## Experiment Design

Offline experiment:

1. Freeze dataset.
2. Freeze code/prompt versions.
3. Replay agent runs.
4. Score with automated and human labels.
5. Compare against baselines and ablations.

Online experiment:

1. Randomize users or sessions.
2. Ensure safety constraints equal across variants.
3. Measure user-facing outcomes.
4. Monitor privacy and invalid-action rates.

Human evaluation:

- Career advice usefulness.
- Explanation faithfulness.
- Recommendation relevance.
- Plan usefulness.
- Trust.

## Failure Case Analysis

Every experiment should categorize failures:

- Retrieval failure.
- Memory failure.
- Planning failure.
- Tool failure.
- Model generation failure.
- Client rendering failure.
- Sync/state failure.

## Future Work

Build `AgentRun` as the central research record:

- request
- user state hash
- intent
- memory IDs
- RAG item IDs
- tool call IDs
- plan IDs
- recommendation IDs
- model name
- prompt version
- latency/cost
- output
- feedback/outcome

## Related Papers

- RAG evaluation literature.
- LLM agent benchmarks.
- Recommender system offline evaluation.
- Human-centered AI evaluation.

## Interview Questions

Easy: Why are unit tests not enough for research?

Expected answer: They verify expected behavior but do not compare against baselines or measure improvement.

Medium: What is an ablation?

Expected answer: Removing or changing one component to measure its contribution.

Hard: How would you evaluate Jojo end-to-end?

Excellent answer: Define scenario tasks, replay variants with and without memory/RAG/tools/planning, collect traces, use human and automatic labels, and measure task success, faithfulness, safety, recommendation quality, and user outcomes.

## Summary

Evaluation is the bridge from impressive project to publishable research. JobPal has the right architecture; now it needs the right experiments.

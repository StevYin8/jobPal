# Volume 5, Appendix 6: Future Roadmap

## Near-term Engineering

1. Move secrets to secret manager and fail closed on default production secrets.
2. Make Alembic the production schema authority.
3. Add migration drift checks.
4. Centralize backend URL configuration in iOS and Harmony.
5. Finish Harmony sync merge policy.
6. Add shared card/action schemas.
7. Add agent run tracing.
8. Add prompt and tool schema versioning.
9. Add redaction-aware logging.
10. Require Redis for public guard in production.

## Agent Runtime

1. Add `AgentRun` table.
2. Add spans for intent, context, memory, RAG, tools, planning, recommendation, model, and response.
3. Add replayable agent fixtures.
4. Add memory correction UI.
5. Add source-aware RAG evals.
6. Add recommendation explanation evals.
7. Add tool approval analytics.

## Memory

1. Move production retrieval to pgvector or a vector service.
2. Add contradiction and supersession evaluation.
3. Add memory decay policy.
4. Add user-facing provenance.
5. Add deletion propagation checks.

## RAG

1. Add source reliability scores.
2. Add stale evidence detection.
3. Add query policy learning.
4. Add knowledge source quality metrics.
5. Add citation correctness tests.

## Recommendation

1. Add offline ranking dataset.
2. Add time-based splits.
3. Add diversity constraints.
4. Add graph-enhanced ranking.
5. Add counterfactual policy evaluation.

## Planning

1. Add plan edit UI.
2. Add task completion feedback.
3. Add replanning triggers.
4. Add learned next-action selection.
5. Add plan usefulness evaluation.

## Deployment

1. Separate worker deployment by default.
2. Add deep health checks.
3. Add OpenTelemetry-compatible tracing.
4. Add secret scanning to CI.
5. Add admin surface isolation.

## Research Milestones

1. Career Memory Graph formalization.
2. Agentic Career RAG benchmark.
3. Grounded LLM job recommendation evaluation.
4. Hierarchical planning ablation.
5. Safe tool autonomy study.

## Long-term Vision

JobPal should become a complete personalized career agent platform:

- It knows the user with consent.
- It retrieves live market evidence.
- It plans next actions.
- It recommends real opportunities.
- It learns from feedback.
- It remains explainable and governable.


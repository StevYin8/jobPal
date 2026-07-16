# Volume 3, Chapter 2: Personalized Career Agent

## Overview

The Personalized Career Agent is the top-level research framing for Jojo. It asks how an LLM agent can understand a user's career state, remember long-term preferences, retrieve relevant market evidence, recommend jobs, plan tasks, and adapt over time.

## Current Implementation

The current agent uses:

- `CareerUserModelService` for user state.
- `MemoryService` for long-term memory.
- `RAGService` for evidence.
- `CareerPlanningEngine` for career task graph.
- `RecommendationService` and `LLMJobRecommendationService` for job recommendations.
- `ResponseComposer` for structured outputs.
- Client context summaries from iOS/Harmony.

Current user model fields include stage, workflow state, target roles, cities, salary/work type, skills, negative preferences, positive signals, feedback summary, career portrait, activity counts, and active memories.

## Research Limitation

The current user model is hand-built. It is explainable and useful, but not learned. It does not yet model uncertainty formally, does not forecast outcomes, and does not perform counterfactual reasoning.

## Possible Innovation

Formalize Jojo as a partially observable career decision process:

- Hidden state: user's true goals, constraints, skills, preferences, urgency.
- Observations: profile, resume, searches, saves, ignores, applications, interviews, chat messages.
- Actions: ask clarification, recommend jobs, optimize resume, create task, prepare interview, update memory.
- Rewards: user satisfaction, task completion, application quality, interview progress, offer outcomes.

This turns JobPal into a research platform for long-term personalized agents.

## Architecture

```mermaid
flowchart TD
    Observations["Profile, resume, jobs, interviews, behavior, chat"] --> State["Career user model"]
    State --> Policy["Agent policy"]
    Policy --> Actions["Ask, retrieve, recommend, plan, tool call"]
    Actions --> Outcomes["Save, apply, interview, feedback"]
    Outcomes --> Memory["Career memory graph"]
    Memory --> State
```

## Workflow

```mermaid
sequenceDiagram
    participant User
    participant Agent
    participant Model as UserModel
    participant Memory
    participant RAG
    participant Planner
    participant Rec

    User->>Agent: career request
    Agent->>Model: infer state
    Agent->>Memory: retrieve preferences and constraints
    Agent->>RAG: retrieve market evidence
    Agent->>Planner: create/update task graph
    Agent->>Rec: recommend jobs if useful
    Agent-->>User: answer, cards, next actions
    User-->>Agent: feedback/action
    Agent->>Memory: update evidence
```

## Data Flow

```mermaid
flowchart LR
    Resume --> UserModel
    Profile --> UserModel
    Applications --> UserModel
    Interviews --> UserModel
    Memories --> UserModel
    Feedback --> UserModel
    UserModel --> Planner
    UserModel --> Recommender
    UserModel --> Prompt
```

## Algorithm

Baseline user modeling:

```text
extract explicit profile fields
derive stage from applications/interviews/offers
derive preferences from memory and feedback
derive skills from resume/profile/job history
construct compact explainable model
```

Research extension:

```text
learn latent career state -> update with events -> choose agent action -> observe outcome -> update policy
```

## Complexity

Hand-built user modeling is O(number of user records + active memories). Learned temporal modeling would add sequence modeling or graph update complexity.

## Trade-offs

Explainable rules:

- Transparent.
- Easy to debug.
- Good for early data scarcity.

Learned model:

- Potentially more accurate.
- Needs labels and careful bias controls.
- Harder to explain in high-stakes career decisions.

## Alternative Designs

- Profile-only personalization.
- Session-only personalization.
- Collaborative filtering from similar users.
- Graph-based user/job/skill model.
- Reinforcement learning over career actions.

JobPal should progress from explainable rules to hybrid graph and sequence models, not jump directly to black-box RL.

## Evaluation

Metrics:

- Stage inference accuracy.
- Preference extraction precision.
- Recommendation lift.
- Clarification reduction.
- Task completion.
- User trust and perceived personalization.

Datasets:

- JobPal user-consented traces.
- Public job datasets.
- Synthetic career scenarios.
- Resume/JD matching datasets.

## Security

Personalization can become creepy if the agent overstates inferred preferences. The system should distinguish:

- Explicit user statement.
- Strong repeated behavior.
- Weak behavioral hint.
- Model hypothesis.

## Industrial Comparison

OpenAI and Anthropic agent products emphasize tool use and context. JobPal's domain opportunity is persistent career state and outcome-driven personalization.

## Research Opportunities

- Long-term career user modeling.
- Preference uncertainty.
- Agent clarification policies.
- Fairness in job recommendation.
- Privacy-preserving personalization.

## Interview Questions

Easy: Why is long-term personalization useful in JobPal?

Expected answer: Career goals unfold over weeks or months, not one message.

Medium: What is the risk of behavioral personalization?

Expected answer: It can over-infer preferences from weak signals and create unfair or creepy recommendations.

Hard: How would you model career state formally?

Excellent answer: As a latent state updated from observations such as resumes, searches, applications, interviews, feedback, and chat, with actions chosen by an agent policy and evaluated by downstream outcomes.

## Summary

Jojo should become a personalized career agent, not a career chatbot. That requires explicit, uncertain, evolving user state.


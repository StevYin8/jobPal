# Volume 4, Chapter 5: Research and PhD Interview Questions

## Overview

This chapter prepares for PhD supervisor and AI research interviews. The goal is to explain JobPal as a research system without overclaiming.

## Research Pitch

JobPal is a personalized career agent prototype. It studies how long-term memory, live job evidence, hierarchical planning, governed tool use, and feedback-aware recommendation can improve career assistance.

## Easy Questions

Q: What problem are you solving?

Expected answer: Personalized career assistance over time.

Excellent answer: Existing LLMs give one-shot advice. JobPal studies persistent career agency: remembering user state, retrieving live market evidence, planning next actions, and learning from feedback.

Q: Why is career a good domain?

Expected answer: It is high-value and long-term.

Excellent answer: Career decisions are personalized, evidence-sensitive, longitudinal, and action-oriented. That makes them ideal for studying memory, RAG, planning, tools, and recommendation.

## Medium Questions

Q: What is your main research hypothesis?

Excellent answer: A career agent with explicit memory, RAG evidence, task planning, and feedback-aware recommendation will outperform one-shot LLM advice on faithfulness, personalization, task completion, and recommendation quality.

Q: What are your baselines?

Excellent answer:

- LLM without memory/RAG.
- LLM with profile only.
- Static RAG.
- Profile JSON memory.
- Vector memory only.
- Keyword/freshness job ranking.
- Deterministic recommender.
- Full JobPal agent.

## Hard Questions

Q: How do you prove novelty?

Excellent answer: I would not claim novelty from using LLMs. The novelty is the domain-grounded integration: a temporal Career Memory Graph, Agentic RAG over public/private career evidence, hierarchical career task planning, and grounded recommendation with feedback. The proof comes from formalization and ablation.

Q: How do you avoid building only a product?

Excellent answer: Define benchmark tasks, baselines, metrics, ablations, and reproducible agent traces. Then evaluate generalizable questions: memory evolution, retrieval source selection, planning usefulness, and feedback learning.

Q: What is the hardest evaluation problem?

Excellent answer: Long-term outcomes are delayed and confounded. A save or apply-click is not an offer. We need multi-level metrics: immediate relevance, task completion, interview outcomes, user satisfaction, and safety.

## Professor Questions

Q: Which part would become a dissertation?

Excellent answer: Career Memory Graph for longitudinal personalized agents, including memory promotion, contradiction, decay, retrieval, explanation, and outcome-based reinforcement.

Q: What would you submit to ACL?

Excellent answer: Agentic Career RAG and memory-grounded answer generation, with a benchmark of career tasks and evaluation of faithfulness, personalization, and privacy.

Q: What would you submit to SIGIR/KDD?

Excellent answer: Graph-enhanced personalized job recommendation using career memory, skills, job intelligence, and feedback, compared with content-based, collaborative, sequential, and LLM reranking baselines.

Q: What would you submit to ICLR/NeurIPS?

Excellent answer: A learning algorithm or benchmark for long-horizon personal agents, such as retrieval-policy learning or memory evolution under delayed rewards.

## Industry Research Questions

Q: How would OpenAI evaluate this?

Excellent answer: They would likely build evals around tool correctness, trace quality, structured outputs, safety, and user task success.

Q: How would Anthropic evaluate this?

Excellent answer: They would emphasize harmlessness, privacy, uncertainty, and safe tool use in addition to helpfulness.

Q: How would DeepMind evaluate this?

Excellent answer: They might focus on long-horizon planning, environment interaction, and robust evaluation under delayed rewards.

## System Design for Researchers

Q: Design a benchmark for personalized career agents.

Excellent answer:

- Synthetic and real-consented user profiles.
- Career goals, resumes, job histories, and preferences.
- Live or frozen job corpus.
- Tasks: recommend, explain, plan, update memory, prepare interview, handle feedback.
- Metrics: faithfulness, personalization, safety, outcome proxies.
- Ablations: memory/RAG/tools/planning/recommendation.

## Common Mistakes

- Claiming offers as a direct reward without accounting for confounding.
- Ignoring privacy.
- Using only click metrics.
- Not distinguishing current system from proposal.
- Forgetting baselines.

## Summary

For PhD interviews, present JobPal as a system that creates research questions. The code proves you can build; the evaluation plan proves you can research.


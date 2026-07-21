# JobPal 记忆系统 LongMemEval 测试设计

## 目标

用 LongMemEval 的评测形状测试 Jojo 记忆系统的长期记忆能力，重点不是“聊天记录能塞多长”，而是验证：

- 多会话历史被写成可检索的 JobPal memory evidence。
- 当前问题能召回正确 evidence session。
- 多 session 问题能同时召回多个证据。
- knowledge update 场景优先使用新记忆，而不是旧偏好。
- abstention 场景不会强行编造记忆。
- 后续可以接 LongMemEval 官方 QA judge，输出 `question_id + hypothesis` 的 jsonl。

官方 LongMemEval 数据集说明见：

- GitHub: https://github.com/xiaowu0162/longmemeval
- cleaned dataset: https://huggingface.co/datasets/xiaowu0162/longmemeval-cleaned

官方 schema 包含 `question_id`、`question_type`、`question`、`answer`、`question_date`、`haystack_session_ids`、`haystack_dates`、`haystack_sessions`、`answer_session_ids`。其中 `haystack_sessions` 里的 turn 可带 `has_answer: true`，用于 turn-level recall；`answer_session_ids` 用于 session-level recall。

## 当前落地

本次先落地 CI 可跑的 deterministic slice：

- fixture: [longmemeval_jobpal_cases.json](/Users/stev/Projects/jobPal/JobPal-backend/tests/fixtures/memory_benchmark/longmemeval_jobpal_cases.json)
- runner: [memory_eval_service.py](/Users/stev/Projects/jobPal/JobPal-backend/app/services/agent/memory_eval_service.py)
- test: [test_jojo_agent_maturity.py](/Users/stev/Projects/jobPal/JobPal-backend/tests/unit/test_jojo_agent_maturity.py)

`MemoryEvalService` 会扫描 `tests/fixtures/memory_benchmark/*.json` 中 `task == "longmemeval_retrieval_qa"` 的 case。每个 case 单独创建隔离的 in-memory SQLite，不写真实用户数据。runner 把每个 `haystack_session` seed 成一条 `conversation_summary` memory，然后通过 `plan_memory_context()` 检索。

## 指标

当前指标：

- `longmemeval_session_recall_at_5`: `answer_session_ids` 中有多少被 top-5 memory context 召回。
- `longmemeval_answerability_at_5`: top-5 context 是否包含期望答案关键词。
- `longmemeval_abstention_accuracy`: `_abs` 或无 `answer_session_ids` 的问题是否没有召回 evidence session。
- `longmemeval_knowledge_update_accuracy`: `knowledge-update` 问题的 top session 是否是最新证据 session。

这些指标不会替代官方 QA accuracy，但能先把 JobPal memory retriever 的关键失败模式纳入回归测试。

## 为什么先不直接跑官方全量 QA

官方 LongMemEval 的最终 QA 分数需要：

1. 把每条样本的历史喂给被测系统。
2. 生成回答并保存为 jsonl：`{"question_id": "...", "hypothesis": "..."}`。
3. 用官方 `evaluate_qa.py` 加 LLM judge 评分。

这会引入外部模型成本、API key、网络稳定性和非确定性，不适合作为普通单元测试。JobPal 先把检索证据做成稳定 CI，再单独加 nightly/offline eval 跑完整 QA。

## 后续完整版本

建议分三层：

1. CI smoke eval：现在这套 synthetic JobPal cases，必须稳定、快速、无外部 API。
2. Offline official eval：下载 `longmemeval_oracle.json` / `longmemeval_s_cleaned.json`，跑前 N 条或全量，生成 `outputs/longmemeval/jobpal_hypotheses.jsonl`。
3. Product-domain eval：把官方 schema 用在真实求职任务上，增加职位推荐、简历版本、面试准备、投递复盘等 JobPal 专属长记忆问题。

完整 runner 应增加：

- `scripts/eval/run_longmemeval_jobpal.py`
- 输入：LongMemEval JSON、case limit、model、memory mode。
- 输出：hypothesis jsonl、retrieval trace jsonl、metrics json。
- 可选：调用官方 `evaluate_qa.py` 或兼容 judge。

## 接入官方数据的注意点

官方 LongMemEval 是通用聊天助手数据，不是求职垂直场景。直接把所有 turn 写成 JobPal career memory 会污染语义边界。推荐先用两种模式：

- `oracle_raw_session`: 每个 evidence session 作为 raw conversation memory，主要测检索和回答。
- `jobpal_extracted_memory`: 只保存 JobPal policy 允许的 durable memory，主要测 Jojo 产品真实行为。

两者分开报分。否则会把“通用聊天助手长期记忆能力”和“JobPal 后端权威职业记忆策略”混在一起，分数难解释。

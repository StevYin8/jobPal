# Jojo durable runtime（仅后端）

本次实现提供首个有界任务：`resume_targeted_revision`。它通过新 API 完成材料选择、模型决策、候选生成、事实确认、差异预览、批准保存及最终验收。Web、iOS、Harmony 和 `app/web/` 未改动，旧 Chat 不自动启用此路径。

## 运行前提

- 使用 `requirements.txt` 中的依赖；开发测试可使用有这些依赖的隔离 Python 环境。
- 先审阅 `alembic/versions/20261113_000001_jojo_durable_runs.py`。它在 `20260703_000002` 分支上增加 Run/Event 表、活跃任务唯一槽位，以及既有调用/产物的运行与逻辑操作标识。
- **部署新后端前应用兼容迁移**。关闭功能开关并不能代替数据库迁移，因为既有模型新增了可空列。本次开发未执行生产迁移。
- 明确配置目标数据库和模型服务。测试仅使用临时 SQLite 和假模型，不使用项目默认数据库或真实用户材料。

现有仓库有多个 Alembic 分支，不要未经审查合并其他分支或直接把 `upgrade head` 当作此次部署步骤。目标分支确认后，迁移目标为 `20261113_000001`。

## 开关与 Worker

`JOJO_RUNS_ENABLED` 默认 `false`；此时新建任务接口返回 503。查询、取消和产物读取仍可使用，方便回退收尾。此开关不改变现有会员配额或客户端入口。

在明确配置并迁移的环境中启用开关后，分别启动现有 API 服务和独立 Worker：

```bash
python -m app.services.agent.runtime.worker
```

只处理一次就绪任务可加 `--once`。任务保存在数据库中，不依赖 HTTP 连接或 Web 进程内存。Worker 使用 30 秒租约、独立心跳和短事务；数据库不可用时不能继续提交新的任务结果。

主要预算配置：

| 配置 | 默认值 |
| --- | --- |
| JOJO_RUN_MAX_DECISIONS | 12 |
| JOJO_RUN_MAX_TOOLS | 12 |
| JOJO_RUN_MAX_MODEL_CALLS | 16 |
| JOJO_RUN_MAX_TOKENS | 80000 |
| JOJO_RUN_MAX_COST | 1.0 元 |
| JOJO_RUN_ACTIVE_SECONDS | 180 |
| JOJO_RUN_WAIT_DAYS | 7 |

这些是保守试点上限，实际模型调用还受既有用户月度额度与费用限制。模型请求显式设置输出上限和 45 秒请求超时；输入或批准等待不占持续执行资源。

## API 使用顺序

新 Run API 需要登录 Bearer Token；设备匿名标识不能创建或查询任务。沿用 APIResponse 的成功响应；冲突等失败使用 HTTP 状态及 `detail.code/message`。

1. `POST /api/jojo/runs` 提交目标。

```json
{
  "client_request_id": "resume-goal-001",
  "conversation_id": "conversation-001",
  "task_type": "resume_targeted_revision",
  "goal": {"instruction": "突出与目标岗位相关的既有项目，展示差异后确认保存"},
  "input_refs": {"resume_id": "当前账号的简历ID", "job_id": 1001}
}
```

`job_id` 和 `jd_text` 二选一。简历正文必须可读取，材料当前上限各 12000 字符；超限会明确返回等待项，不默默截断。可先不提供材料，再按等待项补充。

2. 读取 `GET /api/jojo/runs/{run_id}`。使用响应中的 `state_version`、`waiting`、`verification` 和 `artifact_refs` 进行后续动作。`GET /api/jojo/runs` 支持本人任务分页。
3. `GET /api/jojo/runs/{run_id}/events?after_seq=0` 补读事件；增加 `stream=true` 获取有限时长 SSE，再以最后的 seq 重连。事件序号去重；410 表示需重新读取快照。断开 SSE 不会取消任务。
4. 若为 `WAITING_INPUT`，调用 `/inputs`，携带 `request_id`、`expected_version` 和当前 `waiting_id`。可补充 `input_refs`、回答 `answer`，或明确确认事实。
5. 事实核验采取保守策略：无法从原简历直接核实的改写不会被模型自行证明。`verification.gaps` 提供待确认行；查看候选后，可通过 `candidate_id` 和对应的 `confirmed_claim_ids` 明确确认，也可用 `/steering` 重新生成。
6. `WAITING_APPROVAL` 时，`waiting` 包含候选 ID、差异、`preview_hash`、批准 ID 和有效期。通过 `POST /runs/{run_id}/approvals/{approval_id}` 批准或拒绝。

```json
{
  "request_id": "save-approval-001",
  "expected_version": 12,
  "decision": "approve",
  "preview_hash": "从当前waiting读取的64位摘要"
}
```

示例版本号和摘要仅说明字段；必须使用当前快照值，不能直接复用示例。重复同一个请求沿用相同 request_id 和载荷；改变载荷需新请求标识。409 时先刷新快照。

7. Worker 保存后重新读取产物，通过验收才进入 `COMPLETED`。`GET /api/jojo/artifacts/{id}` 查看产物，`GET /api/jojo/artifacts/{id}/download` 下载 Markdown。

保存的是 **Jojo 版本**，不会覆盖原简历、加入正式简历库、设为默认简历、同步职业档案或真实投递。候选正文按版本不可变，批准后不再次调用模型改写。

`POST /runs/{id}/steering` 接受新的 instruction；旧候选批准失效。`POST /runs/{id}/cancel` 接受 request_id 与 expected_version；已经发生的保存结果仍保留。终态任务不能复活，继续修改应创建新目标。

## 一致性与边界

- 新建任务受用户行锁和数据库活跃槽位唯一约束保护，每用户一个非终态 Run。
- Run 状态与事件同事务提交，事件不是独立权威来源。
- 每次认领有新 lease_token；过期实例无法续租、提交模型结果或保存。
- 保存事务同时更新候选保存状态、操作身份、调用成功结果和事件；回执丢失后从数据库恢复，不能重写第二份产物。
- 保存前重新检查来源、计划、批准摘要、有效期和策略；事务中锁定来源记录。私有简历对象必须通过现有版本化上传流程更新，不能绕过元数据覆盖同一对象的字节。
- 旧工具 API 拒绝直接执行或批准属于 Run 的调用，防止绕过任务门禁。
- `resume.version_create@2.0.0` 是运行目录中的服务端操作，不注册为全局最新版本。旧工具仍固定既有契约，正文缺失将明确失败，不再回退保存原文。
- 通用产物列表排除 internal_draft/review_ready，历史 draft 兼容；任务拥有者可以通过产物 ID 查看自己的候选。
- SQL 参数诊断已隐藏，模型内部推理不入事件；任务材料只保存在私有运行状态/产物中。

## 用量与对账

每次真实模型调用先保留任务预算，返回后与现有 AILog / AIUsageMonthly 在同一结算事务内记录；批准、查询、下载、重连和确定性验收不调用模型。恢复或结算重试不会重复累计。

模型响应丢失、未返回有效用量或 Worker 在模型调用中断时，用量保留为 `UNKNOWN`。任务停止，预算不会自动被当作免费释放。工作人员核实供应商记录后，可执行以下**明确写入数据库的运维命令**，不对普通用户开放此能力：

```bash
python -m app.services.agent.runtime.worker \
  --reconcile-run RUN_ID --call-id CALL_ID \
  --input-tokens ACTUAL_INPUT --output-tokens ACTUAL_OUTPUT \
  --reference VERIFIED_BILLING_REFERENCE
```

必须替换为已核实的实际值。确认为未执行时输入/输出均为 0，释放保留量且不增加用户调用次数。重复相同结算不重复扣量；不允许覆盖已有不同结算。只保存对账依据的摘要。

当前新 Run 之间的准入会计入保留量；旧 Chat 的并发准入尚未改成同一原子预留协议，因此**不承诺所有旧、新入口之间有严格的全局费用硬上限**。保留既有旧入口额度检查，新任务另受自身预算约束。

## 验证与后续范围

测试入口：`tests/unit/test_jojo_runtime.py`，包含完整认证 API 链路、假模型执行、审批/事实确认、源版本变化、候选变化、租约过期、重复请求、保存前回滚、保存后恢复、用量结算与迁移往返。

可复现的离线回归入口为 `python tests/run_jojo_offline.py`，自动选择内存 SQLite 并禁止外部 TCP 连接，运行新执行器和相关旧功能的 10 组测试。本轮结果为 100 项通过；这不是全仓所有测试的结果。

本次已实现等待超时收尾；自动清理私有材料与事件的保留期任务尚未启用，不把设计中的 7/30 天保留建议当作已实现的数据删除承诺。

暂未加入岗位筛选/面试准备 TaskSpec、正式简历库导入、客户端接入和真实供应商自动对账。新增任务类型应有各自的输入、允许工具和验收器，不能直接让现有模型调用任意工具。

所有已运行测试使用本地临时数据库与假模型；MySQL 行锁、多实例生产负载、真实模型质量及现网迁移需要在配置明确的验证环境进一步验收。未运行这些验证前，开关保持默认关闭。

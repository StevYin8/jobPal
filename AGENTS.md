# JobPal 项目指令

## 进度收尾

开发任务实际交付、明确阶段结束或因阻塞交还用户时，使用本机 `progress-sync` Skill，先将实际完成、验证结果、未完成内容、阻塞、下一步与来源证据写入本地队列。普通回复、问答、计划和中间状态不触发收尾。

Skill：`/Users/stev/.codex/skills/progress-sync/SKILL.md`。
程序：`/Volumes/T7/Code/codex data sync/progress_sync.py`。
先本地入队，后续再同步 Notion；失败不得声称同步成功。不得记录源代码、密钥、完整日志或会话。不得覆盖既有用户修改。

准备实际收尾且能取得真实 session_id 时，先用 `begin` 登记收尾检查；立即执行 `record`。无法取得会话 ID 时直接入队。Stop Hook 只提醒一次未补记的登记，不推断完成、不自动运行模型、不发送网络请求。

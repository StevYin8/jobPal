# 搜索清除修复后的完整回归刷新

编译源码02aa1d695d7c937f75f9208462e96ecb9a8149a8，305份主工程输入。搜索默认字号的44pt区域边缘点击缺陷已由相同脚本1/1→2/0验证，实际产品变更仅Dashboard与中英字符串；见`../accessibility-followup-2026-11-21/REPORT.md`。

本目录为新的刷新轮次：独立Derived Data，`build-v1`原生build-for-testing退出0，App包48份文件；常规屏`regular-full-v1`已经启动完整普通Regression，**尚未取得终态**。没有选择/跳过/重试CLI过滤，未把运行中日志写成209通过。SE四格须在常规完整轮次终态后，用同一编译产物另行执行，当前尚未运行。

source-build-v1-sha256、build-v1-started/exit及app-build-v1-sha256绑定实际输入和编译产物；regular-full-v1-started绑定真实命令、来源和启动前QA数量。原始日志、xcresult、偏好和Documents哈希留在`.local/search-clear-regression-2026-11-21`。不修改本轮冻结项目输入，不覆盖此前8c的结果包或48份产物。

8c来源的旧完整209/0/0、原8项8/8与八格8/8继续按历史来源保留，不能直接当作02aa新修复的结论。批准Logo6保持，原checkout与原始备份不动，无reset/stash/pull、worker/queue/app-server、merge/release。StoreKit、通知直达目标页及原生审计等尚未通过，整体目标不标记完成。

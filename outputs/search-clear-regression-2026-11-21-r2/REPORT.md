# 通知授权刷新与搜索定位修正后的回归

冻结源码d4761f4cfb60cf84b1685cffe98aa1861aa3165c，305份主工程输入。相对02aa仅一份App源码（行动编辑页前台刷新实际通知授权）和一份既有UI测试helper（搜索清除明确标识及清空完成断言）变化。权限专项同字节测试0/1→1/0及异步数据核验见../permission-return-validation-2026-11-21；此前02aa完整普通包207/2/0及四格4/4保留于../search-clear-regression-2026-11-21，不当作本源码终态。

本轮独立DerivedData重新build-for-testing，随后按串行顺序执行两项复盘专项、完整209项普通Regression、同编译产物SE四格。原生build-for-testing已退出0，App包48份文件；两项复盘专项已串行启动，尚无测试终态，完整普通包与SE四格均未运行，不声明全过。每个阶段单独原生命令与xcresult，不选择重试凑数；完整包无额外CLI选择/跳过/重试过滤。不得覆盖旧运行。

批准Logo6与既有工作树约束持续有效。专项及历史结果不混加；StoreKit和通知直达目标页严格失败仍单列，整体目标不标记完成，无worker/queue/app-server、merge/release。

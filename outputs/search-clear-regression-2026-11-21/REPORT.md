# 搜索清除修复后的完整回归刷新

编译源码02aa1d695d7c937f75f9208462e96ecb9a8149a8，305份主工程输入；原生build-for-testing退出0。搜索清除的真实点击区域及名称修复，同字节原生专项1/1→2/0，见`../accessibility-followup-2026-11-21/REPORT.md`。

完整普通Regression已取得真实终态：**207通过、2失败、0跳过，209个唯一用例，退出65**，用例集合与此前209项完全相同。没有选择/跳过/重试CLI过滤，原8项在同轮全部通过，常规屏浅/深色×默认/最大字号四格全部通过。已导出146张原生PNG；实际人工查看4张不同原生整屏，范围和保留发现见regular-full-v1-manual-review.json，未称146张全查。SE四格未运行，不声称本来源八格通过。

两项失败为`testReviewPeriodsDrillThroughAtMaximumText`和`testReviewPeriodsDrillThroughRealDatedAndArchivedRecords`，均在LocalTrackerFlowUITests.swift:1011的精确查询断言停止。产品清除按钮已改为明确标识`tracker.search.clear`，测试helper仍查旧图标名`xmark.circle.fill`；原生日志显示没有执行清除点击，随后的新公司名插入旧查询。定位证据见search-locator-failure-observation.json。需更新测试定位并验证清空完成，保留精确查询及业务断言，再复测两项和完整普通包/SE。此失败包保留，不改写为通过。

source-build-v1-sha256、build-v1-started/exit及app-build-v1-sha256绑定305份真实输入和48份App文件；regular-full-v1-binding绑定命令、209唯一用例、原8项、四格和原生终态。运行前后主工程305份输入、48份App文件及批准Logo6均无差异。已有87份Documents哈希全部保持，新增3份为实际测试流程产物；QA记录4→4，包含真实测试增删，不声称记录或偏好字节完全不变。原始日志、xcresult、偏好及Documents哈希留在`.local/search-clear-regression-2026-11-21`。

此前8c完整209/0/0与八格8/8按历史来源保留，不当作02aa结论。仅续指定工作树与PR117 draft；原checkout、原始备份不动，无reset/stash/pull、worker/queue/app-server、merge/release。StoreKit及系统权限等尚未完成的边界单列，整体目标不标记完成。

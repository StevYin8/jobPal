原始结果位于 .local/membership-feedback-2026-11-20/；结构化摘要和测试树保存在本目录。

- models-v1.xcresult：163 passed / 0 failed / 0 skipped。
- ui-regular-v1.xcresult：1 passed / 0 failed / 0 skipped；iPhone 17 Pro / iOS 26.5。
- ui-se-v1.xcresult：1 passed / 0 failed / 0 skipped；iPhone SE 3 / iOS 26.5，AXXXL。
- build-v2.xcresult：TEST BUILD SUCCEEDED，涵盖 source-sha256.json 的最终源文件。
- CODE_SIGNING_ALLOWED=NO；未更改全局 Xcode 选择，未卸载主 App。
- 页面测试只操作正常会员入口、商品选择、可用时的加载重试与关闭；没有触发真实购买、恢复或账户授权。

参考：Apple Product.displayPrice、Product.PurchaseResult.userCancelled、SKTestSession(configurationFileNamed:) 官方文档。当前显示的价格属于测试环境中的 SDK 商品；不是线上价格承诺。

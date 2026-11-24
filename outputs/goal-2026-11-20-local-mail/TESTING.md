# 可复现验证

源码提交：`e74734b753b4801aa897616e7da0b66e6f5738a3`。全量及核心SE矩阵使用该提交的编译包，`tested-source-sha256.json`对应当时15个源码/测试/夹具文件。SE最大字号邮件补测仅更新了UITest滚动及本次邮件定位，另见 `targeted-test-source-sha256.json`；生产源码与该提交完全一致。源码在指定 worktree，原 checkout 不修改。构建/结果均位于该 worktree 的 `.local`；只使用两个 JobPal117 专用模拟器。

```sh
export DEVELOPER_DIR=/Volumes/Extra/Applications/Xcode.app/Contents/Developer
xcodebuild -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug \
  -destination 'platform=iOS Simulator,id=37366ADF-00EC-4F7A-962E-562CAB8E00D5' \
  -derivedDataPath .local/4efa-visible/DerivedData \
  -resultBundlePath .local/goal-local-mail-2026-11-20/full-v2.xcresult \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test

xcodebuild -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug \
  -destination 'platform=iOS Simulator,id=F51A9406-86A2-4346-BADC-9B32E94480FD' \
  -derivedDataPath .local/4efa-visible/DerivedData \
  -resultBundlePath .local/goal-local-mail-2026-11-20/se-matrix-v2.xcresult \
  -parallel-testing-enabled NO \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testVisualMatrixLightDefault \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testVisualMatrixDarkDefault \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testVisualMatrixLightMaximumText \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testVisualMatrixDarkMaximumText \
  CODE_SIGNING_ALLOWED=NO test-without-building
```

上述为实际执行命令；结果目录必须取新名称，不能覆盖既有 xcresult。完整最终结果见 REPORT 及 summary/tests JSON；运行中和中断结果不能计作通过。

Xcode26.6（17F113），iOS26.5（23F77）。不修改全局 xcode-select。常规机 iPhone17Pro；SE为第三代 iPhone SE。UI测试仅设置中文、地区与系统文字大小，通过实际表单/文件/照片入口输入合成QA数据，不注入账户、Pro或假后端。

新邮件UI使用 `Fixtures/JoJoQA-LocalMail.eml`。通过模拟器自己的 LocalStorage 文件提供器载入该合成夹具，再实际点击系统文件面板。所有用户文件均为只读；模型另验证读取前后字节一致。RFC822夹具保留CRLF，Swift/strings执行 `git diff --check`，模型另测LF规范化、中文UTF-8、MIME/附件过滤及5MB限制。

`LocalMailImportTests`新增14项模型测试，使用独立临时目录的真实 ProtectedMailStore 和实际 JSON 写入；在存储接口边界使某一步抛出写入失败，验证重启与重试，不模拟生产邮箱服务或制造UI账号。

失败历史见 TEST-HISTORY.md。原始包和日志不会因复测而删除。截图从真实 XCTest 附件导出；可选 simctl 即时截图因服务写入权限失败，不作为任何验收证据，也不改变文件系统/TCC权限。

完整 VoiceOver 手势、真机与真实服务商账号未在本阶段验收；独立QA未自我批准。

最终新增UI复测：`mail-default-v6.xcresult` 3/0/0，`se-mail-max-v6.xcresult` 3/0/0，均使用 `MaxDerivedData` 的同一编译包。后者通过 simctl 为该专用SE临时设置 `accessibility-extra-extra-extra-large` 和 light；结束后已恢复 large/light，原始/恢复状态JSON已保留。前者执行 test-without-building，仅选上述三个 testLocalMail 方法。

全量177与核心SE矩阵的测试辅助代码版本为e74734b；其后只更新邮件UITest的滚动、按主题定位及待确认数量不变断言，生产代码、模型测试及夹具均未变。最新辅助代码通过上述两组三项复测，未重复运行全部177项来验证测试辅助代码的改动。

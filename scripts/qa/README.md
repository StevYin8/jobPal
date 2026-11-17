# JD 系统 UI 矩阵

`prepare_jd_matrix.py` 仅生成红 A / 绿 B / 蓝 C 三张合成 PNG 与坏 PNG，
复制到显式指定的 QA 模拟器系统 Files LocalStorage 目录。
脚本校验容器 metadata，不写 JobPal Documents/UserDefaults，不注入业务状态；
不同内容的同名文件会被拒绝覆盖。不要重置模拟器或修改会员配额。

```sh
python3 scripts/qa/prepare_jd_matrix.py \
  --output /Volumes/Extra/your-qa-delivery/fixtures \
  --file-provider-root '/Users/your-user/Library/Developer/CoreSimulator/Devices/DEVICE/data/Containers/Shared/AppGroup/GROUP/File Provider Storage'
```

通过读取该 AppGroup 的 `.com.apple.mobile_container_manager.metadata.plist`，
确认 `MCMMetadataIdentifier=group.com.apple.FileProvider.LocalStorage`。
不要把 PhotosFileProvider/iCloudDrive 容器当作“我的 iPhone”。

所有 Xcode / xcrun 命令均须设置：

```sh
DEVELOPER_DIR=/Volumes/Extra/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project JobPal-Ios/JobPal.xcodeproj -scheme JobPal -configuration Debug \
  -destination 'platform=iOS Simulator,id=YOUR-QA-DEVICE' \
  -derivedDataPath /tmp/jobpal-a40b318-build \
  -resultBundlePath /Volumes/Extra/your-qa-delivery/UNIQUE.xcresult \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testJDMultipleSystemFilesReorderRemoveAndRelaunch \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testJDBadSystemFileErrorDismissAndReimport \
  -only-testing:JobPalUITests/LocalTrackerFlowUITests/testJDWorkflowAndDateEditingPersist test
```

SE 分别运行 `testJDSELightDefault`、`testJDSEDarkDefault`、
`testJDSELightAccessibilityMaximum`、`testJDSEDarkAccessibilityMaximum`。
后两项通过启动参数使用 `UICTContentSizeCategoryAccessibilityXXXL`，
外观通过 App 真实设置页切换。每项填写表单、JD 文字、真实文件导入、预览、
备注和联系人，保存后重启，再检查详情与编辑页。

多选顺序以系统回调实际返回为起点，不假设 Files 会按点选顺序返回。
测试从真实预览截图的中心像素辨认每张合成图，确认三色均出现、首次重启顺序一致、
上下移再删除后的相对顺序，以及第二次重启后的结果。
系统文件多选后会切换底部工具栏，helper 不继续查询已消失的浏览栏。
新测试及原 JD/照片测试在通过后用真实删除 UI 清理各自的合成记录，避免累积占满免费名额。
失败产生的测试记录须按日志中的精确名称通过 UI 清理，不能删除其他来源的记录。

每次使用新的结果包，导出 `xcresulttool get test-results summary` 和
`xcresulttool export attachments`，保留 manifest 的测试名、设备与截图映射。
不要同时编译并复用同一 derivedData 的旧测试会话；若发现方法未发现或旧实现仍执行，
先结束本轮会话，只重装 `.xctrunner` 测试容器再复核，不卸载 JobPal。

本轮完整记录位于 `deliverables/a40b318df585`，最终状态以 REPORT/UI-MATRIX 和
结果包为准。模拟器证据不等于真机或独立 QA 通过。

Xcode 26.6 (17F113)，iOS Simulator 26.5 (23F77)。只安装了 iOS 26.5 运行时。

运行均逐命令设置 DEVELOPER_DIR=/Volumes/Extra/Applications/Xcode.app/Contents/Developer；未更改系统 Xcode 选择。CODE_SIGNING_ALLOWED=NO，测试串行。仅使用任务专用模拟器。

本地 SDK 配置失败的直接证据是 host-v4 中 SKTestSession 的 Code=3 与商品价格核验失败；这是本机实际结果。Apple 论坛相同问题讨论包含不同版本的反馈，不能据其认定升级一定可解决：https://developer.apple.com/forums/thread/826971 。

官方环境说明：https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode 。测试配置数据不代表线上商品价格；本轮未执行任何真实交易。

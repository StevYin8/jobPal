# StoreKit运行时的官方线索与实际可用性

Apple的[iOS 26.6发布说明](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-26_6-release-notes)把模拟器中SKTestSession无法正确连接测试环境列为已修复问题（174738526 / FB22500243）。Apple论坛中DTS曾确认[相关配置保存失败FB22237318](https://developer.apple.com/forums/thread/826971)，并后续表示Xcode26.6 RC已修复；同一讨论仍有开发者报告26.5运行时下继续失败。这是新调查线索，不证明本机Code3必定是同一根因。

本机只读simctl结果：26.4（23E244）与26.5（23F77）可用。实际进入当前Xcode的Settings→Components→Add Platforms查看：内置平台为iOS26.5.1及26.5模拟器，可选目录最高26.5，并有26.4.1、26.3.1、26.2、26.1等旧版本；目录没有26.6。没有点击Download & Install，没有下载或安装新组件。

Apple的[Xcode26.6说明](https://developer.apple.com/documentation/xcode-release-notes/xcode-26_6-release-notes)列出的内置iOS SDK为26.5，与本机观察相符，不能仅看到Xcode26.6版本号就声称运行时修复已具备。相关[组件管理流程](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components)也区分下载和导入安装；本阶段未做系统组件变更，未改变xcode-select。

下一步应在实际可获得的不同环境先运行已归档的独立最小宿主配置读回，再运行JobPal交易；不能把发布说明、目录查看或旧环境重复失败当作交易验证。现有三个IDE对照和独立最小宿主失败继续有效，未购买、未改Pro或主StoreKit配置。

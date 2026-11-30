# JobPal iOS 产品范围

以工作区中当前的 iOS 代码为准。四个根入口和当前功能开关来自 [MainTabView.swift](/Volumes/Extra/Projects/jobPal/JobPal-Ios/JobPal/Views/MainTabView.swift) 和 [TrackerFeatureFlags.swift](/Volumes/Extra/Projects/jobPal/JobPal-Ios/JobPal/Services/TrackerFeatureFlags.swift)。

- 本地求职记录可以免登录使用。首次使用与分享导入从 [JobPalApp.swift](/Volumes/Extra/Projects/jobPal/JobPal-Ios/JobPal/JobPalApp.swift) 进入。
- 求职包含记录、进度、关联面试、简历和下一步行动。邮件变更保留核对步骤。日程、回顾及个人工具沿用现有入口。
- 探索、AI 聊天、公开招考、职业档案、MBTI、云同步在当前版本的功能开关中关闭。
- Apple 将 Liquid Glass 用于控制与导航层。JobPal 以此定义浮动底栏和内容面的关系。 [Apple Human Interface Guidelines · Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars)

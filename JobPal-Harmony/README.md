# JobPal · 求职记 · HarmonyOS NEXT

在 DevEco Studio 打开本目录。工程采用 Stage、ArkTS 1.0 和 ArkUI，包含一个 `entry` HAP 模块。正式包名为 `com.stev.dev.JobPal`，版本为 `1.5.3 (1000004)`。

## 工具版本

| 工具 | 工程目标 |
| --- | --- |
| DevEco Studio | 26.0.1 |
| HarmonyOS SDK | 最低 API 12，目标 API 15 |
| Hvigor / hvigorw | 使用 DevEco 随附工具和 `@ohos/hvigor-ohos-plugin` |
| OHPM | 工程与模块均无第三方包 |
| 设备 | HarmonyOS NEXT API 12 或以上，手机、平板 |

版本组合见 [DevEco Studio 5.0.0 发行说明](https://developer.huawei.com/consumer/en/doc/harmonyos-releases-V5/deveco-studio-new-features-V5)。

## 安装依赖、构建与运行

1. 用 DevEco Studio 打开 `harmony/`。同步项目，确认选中 `default` 产品及 `entry` 模块，SDK 来自配套 DevEco 安装。
2. 若用命令行，将配套 DevEco Command Line Tools 的 `bin` 加入 PATH，并按工具包说明设置 `DEVECO_SDK_HOME`。CLI 使用配套 JDK 17 和 Node.js。版本核对与命令见 [Hvigor 命令行](https://developer.huawei.com/consumer/en/doc/harmonyos-guides-V5/ide-hvigor-commandline-V5/)。
3. 在工程根目录执行以下命令。构建产物通常在 `entry/build/default/outputs/default/`。

```sh
mkdir -p .local/tmp
export TMPDIR="$PWD/.local/tmp" TMP="$PWD/.local/tmp" TEMP="$PWD/.local/tmp"
ohpm -v
hvigorw -v
ohpm install
(cd entry && ohpm install)
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```

4. 运行时在 DevEco 选择符合 API 和机型的测试设备，使用本机的调试签名，在 `entry` 运行配置中启动。也可对已签名的 HAP 使用 `hdc`，用实际 HAP 路径替换示例文件名。

```sh
hdc list targets
hdc -t '<设备标识>' install entry/build/default/outputs/default/entry-default-signed.hap
hdc -t '<设备标识>' shell aa start -a EntryAbility -b com.stev.dev.JobPal
```

签名由开发者在本机 DevEco 配置。共享工程的 `signingConfigs` 为空。保管好本机签名配置以及 DevEco 自动写回的个人配置，交付副本只保留未签名工程。构建 App Pack 时，先在本机设置 Release 签名，再按需运行以下命令。此命令只打包。 [华为签名与打包文档](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-hmos-publish-app/)

```sh
hvigorw assembleApp --mode project -p product=default -p buildMode=release --no-daemon
```

## 工程与本地数据

- `AppScope` 保存应用标识、版本、标签和启动图标。`entry/src/main` 保存 Stage 入口、页面、业务模型和中英资源。
- 启动标记、语言和外观使用 Preferences。职位、面试、简历索引、资料、事件和邮件使用应用私有目录中的带版本快照。通过同目录临时文件写入、同步、替换，附件保存到独立生成的文件名。恢复模式先保留损坏原文件，再允许显式替换。
- 备份为带附件的 JSON 2.2。读取入口兼容 2.0、2.1、2.2 和可迁移的早期职位数组。单张 JD 图片和单份简历上限 25 MiB，备份文件上限 160 MiB。iOS 与 HarmonyOS 双向附件、旧历史和自定义流程恢复仍需用实际备份验收。
- 系统文件与照片选择器负责显式授权的导入和导出。图片在沙箱解码，PDF 用 PDF Kit，TXT 支持 UTF-8 和带 BOM 的 UTF-16。系统相机由 Camera Picker 调用。日历使用 Calendar Kit 的系统编辑页，并提供 `.ics`。分享接收使用 Share Kit，待导入队列保存在沙箱。
- 图标和六个品牌 / JoJo PNG 取自封存基线的对应资源集，其余界面图标为工程内矢量路径。封存项目和参考截图仅供对照。逐屏范围见 [迁移差异](PARITY.md)。
- 终身会员通过华为应用内支付查询非消耗型商品 `com.jobpal.new.lifetime.pro`。仅使用华为返回的本地价格。进入「我的」或会员页时按需恢复权益。启动首页不查询订单。新购和恢复均核验签名、证书链、应用、商品、环境及撤销状态。

## 验证状态

已做工程配置、资源引用、素材原字节对照，以及基于 OpenHarmony 5.0.0 公开声明的静态类型兼容检查。静态检查把 ArkUI 构建 DSL 转为等价的 TypeScript 调用进行类型比对，Share Kit 和 PDF Kit 签名按 HarmonyOS 5.0 文档核对。

DevEco Studio 26.0.1 已编译调试 HAP 和 Release App Pack。上传前需完成华为云签名并核对包名、版本与构建。运行检查与限制见[设备验收记录](qa/ACCEPTANCE.md)。

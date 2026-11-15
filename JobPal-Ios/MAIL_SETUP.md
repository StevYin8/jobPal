# 真实邮箱接入

QQ / 163 使用本机 TLS IMAP（993），无需 JobPal 后端代理。用户需先在邮箱网页开启 IMAP 并生成客户端授权码；应用不接受网页登录密码。连接成功须通过真实登录和只读 EXAMINE，凭据保存在钥匙串，正文仅在本机解析。

Gmail / Microsoft 使用系统浏览器 OAuth + PKCE。界面按实际配置判断可用性，缺少配置会明确显示发布配置未完成。

## OAuth 发布配置

在 Xcode 的 JobPal target → Build Settings → User-Defined 中，为 Debug/Release 分别填入以下配置。Client ID 是公开应用标识，iOS 不应存放 Client Secret。

| Build Setting | 值 |
| --- | --- |
| JOBPAL_GOOGLE_CLIENT_ID | Google Cloud 中绑定 `com.stev.dev.JobPal` 的 iOS OAuth client ID |
| JOBPAL_GOOGLE_CALLBACK_SCHEME | iOS client ID 的反向域名，例如 com.googleusercontent.apps.… |
| JOBPAL_GOOGLE_REDIRECT_URI | 与 Google 原生应用配置一致的回调，例如上述 scheme 加 `:/oauthredirect` |
| JOBPAL_MICROSOFT_CLIENT_ID | Microsoft Entra 应用 Application (client) ID |
| JOBPAL_MICROSOFT_CALLBACK_SCHEME | Entra 登记的原生应用回调 scheme |
| JOBPAL_MICROSOFT_REDIRECT_URI | 与 Entra 完全一致的原生应用回调 URI |

Google：启用 Gmail API，配置 OAuth 同意屏幕及 gmail.readonly。测试状态下仅允许测试用户，面向所有用户发布需要完成 Google 要求的验证。
Microsoft：选择组织及个人 Microsoft 账号受众，登记移动/桌面应用重定向 URI，启用 public client flow，委派权限 User.Read / Mail.Read / offline_access；组织策略可能要求管理员许可。

官方依据：[Google 原生应用 OAuth](https://developers.google.com/identity/protocols/oauth2/native-app)、[Microsoft 移动应用注册](https://learn.microsoft.com/en-us/entra/identity-platform/scenario-mobile-app-registration)。

## 验证

可在仅安装 Swift 工具链的环境执行 MIME 回归：

```sh
swiftc "JobPal-Ios/JobPal/Services/MailMIME.swift" "JobPal-Ios/scripts/test-mail-mime.swift" -o /tmp/jobpal-mail-mime-tests
/tmp/jobpal-mail-mime-tests
```

发布前仍需在 Xcode 完整构建并在真机对四家账号逐一验证：首次连接、授权取消、错误授权码、30 天预览、Pro 二次增量同步、暂停/恢复、断网超时、断开连接，以及 Google/Microsoft 令牌刷新。当前本地自动检查不等同于这些账号联调。

## QQ / 163 本轮验证结果（2026-11-04）

- 已验证两家实际 IMAPS 端点可达，证书校验通过，返回 IMAP OK 欢迎响应；未发送用户凭据。
- IMAP 会话代码抽取后通过 macOS Swift 类型检查；搜索末尾 UID 和中文文件夹编码回归通过。
- MIME 回归通过。Xcode 单元测试中已加入对应回归用例，但本机缺少完整 Xcode，未执行完整 iOS 测试套件。
- 设备内完成真实账号验收：邮箱连接 → QQ/163 → 输入完整邮箱地址和客户端授权码 → 确认独立授权码 → 连接。成功后显示已连接邮箱及首次同步结果；免费版首次预览完成后暂停属于产品规则。
- Gmail / Outlook 暂未注册 OAuth 应用，仍显示缺少发布配置。

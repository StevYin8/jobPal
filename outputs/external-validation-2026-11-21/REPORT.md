# 外部入口原生专项

2026-11-21，专用2484E5A9模拟器，实际产品文件214份及project.pbxproj与完整普通Regression已测源码a4f50eba逐字节一致。本阶段新增测试，不修改产品或批准Logo。

| 结果包 | 结果与范围 |
| --- | --- |
| external-links-v1 | 1/0/0；默认字号下三个协议入口分别打开实际网页正文，并返回升级页、关闭 |
| external-links-v2 | 3/0/0；默认及最大App字号三个协议入口，另核对关于页开发者联系入口的原生浏览器地址及返回 |

协议正文严格要求Safari实际出现对应的“订阅服务协议”“用户服务协议”“隐私政策”标题，不能仅以浏览器前台代替。开发者联系严格核对浏览器地址中的xiaohongshu.com主机和既有公开profile路径；不推断登录后资料或第三方服务端验收。未登录、购买、发送邮件或创建账户。

v2有16张原生PNG，实际人工打开查看其中6张，逐图SHA与有限观察见external-links-v2-visual-review.json。最大字号仅作用于App，未更改Safari全局字号；流程标题和摘要仍有省略号，长内容需要滚动。本结果不是全网站、法律内容或完整VoiceOver验收。

两轮已有职位、简历、面试、流程及文档字节均保留，详见data-verification。原始xcresult、AX及日志位于本worktree的.local/recovery-validation-2026-11-20；只提交可移植摘要和原生PNG。

编译清单边界：v21最初清单遗漏非源码扩展文件，完整302份输入在执行前补齐并绑定v1的compiled-source；v22完整302份输入用于v2。原始清单及说明保留，没有把最初282份说成完整项目。

显式计划LocalExternalLinks需要测试runner的LOCAL_FIXTURE_CONFIRMED=OWNED_DEVICE，以及可联网、无Pro的专用QA设备；测试通过真实免费流程入口打开升级页，不写会员状态。此类外部依赖测试从普通Regression明确独立，3项专项不混加为新的普通209项总数。

PR117保持draft，不合并发布；无worker/queue/app-server，原checkout和原始备份未修改。

# JobPal 兑换码会员功能 PRD（文本可重复 + 库存单次核销）

## 文档信息
- 文档名称：JobPal 兑换码会员功能 PRD
- 版本：v1.0
- 更新时间：2026-04-10 17:22（Asia/Shanghai）
- 适用范围：JobPal iOS + JobPal-backend
- 文档目标：定义一套贴合 JobPal 现有会员链路的兑换码能力，支持月度 / 季度 / 年度 / 终身会员兑换，并满足“兑换码文本不唯一，但每条库存实例只能使用一次”的业务模型。

---

## 一、背景

当前 JobPal 已具备完整的会员购买能力，会员权益覆盖：
- 月度会员
- 季度会员
- 年度会员
- 终身会员

现有后端 `payment.py` 已定义：
- 内部产品语义：`monthly` / `quarterly` / `yearly` / `lifetime`
- iOS Product ID 映射：
  - `com.jobpal.monthly.pro`
  - `com.jobpal.quarterly.pro`
  - `com.jobpal.yearly.pro`
  - `com.jobpal.lifetime.pro`
- 用户会员真相字段已存在于 `users`：
  - `is_pro`
  - `pro_type`
  - `pro_expire_at`

同时，iOS 当前会员态是双来源聚合：
- 后端登录 / 资料接口返回的 `is_pro`
- `StoreKitManager.hasAnyProSubscription`
- `DataManager.isSubscriptionActive` 作为兜底

这说明 JobPal 已具备兑换码接入的基础能力，但当前缺少一种**不依赖支付订单、又能与现有会员态共存**的权益发放机制。

---

## 二、核心业务定义

本期兑换码采用以下业务模型：

> **兑换码文本不唯一；用户输入兑换码文本后，系统自动从该文本对应的未使用库存中领取并消耗一条；每条库存实例只能成功核销一次。**

这意味着：
- 用户看到的兑换码字符串可以重复
- 后端数据库里允许多条库存拥有相同 `code_text`
- 真正“一次性”的不是 `code_text` 字符串，而是某一条库存实例
- 用户输入同一个文本时，系统不是识别“哪一个字符串唯一”，而是从这批库存中原子领取一条未使用实例并核销

本质上，这是一种：

> **共享兑换文本 + 库存池单次消耗** 模型

适用于：
- 渠道活动码
- 运营批量发码
- KOL 合作码
- 海报 / 落地页统一口令码
- 人工配置一批“同文本、但库存可控”的赠送资格

---

## 三、为什么不做“code 唯一表”

若将兑换码建模为：
- 一条 `code = ABC123`
- 一个 `used` 字段

则会与本期需求直接冲突：
- 兑换码文本不唯一
- 同一个文本需要对应多份库存
- 每份库存只能被核销一次

因此本期必须把：
- **展示文本**
- **库存实例**
- **核销流水**

拆开建模。

---

## 四、目标

### 4.1 产品目标
1. 支持通过兑换码发放月度 / 季度 / 年度 / 终身会员
2. 支持兑换码文本重复
3. 每条库存实例只能核销一次
4. 用户输入文本后自动消耗一条库存，无需感知库存实例 ID
5. 与现有 StoreKit 会员体系共存，不伪造 Apple 交易
6. 支持后台创建兑换批次、查看库存、查看核销记录、停用批次

### 4.2 技术目标
1. 不污染 `payment_orders` 的支付订单语义
2. 复用现有 `users.is_pro / pro_type / pro_expire_at` 会员字段
3. 通过事务 + 行锁保证库存不会被并发重复核销
4. 支持幂等、防刷、审计
5. iOS 改动尽量贴合现有 `SubscriptionUpgradeView` / `AuthService` / `DataManager`

---

## 五、非目标

1. 本期不实现复杂的渠道分账逻辑
2. 本期不实现优惠券、折扣券、现金抵扣券
3. 本期不实现兑换码转赠
4. 本期不实现运营可视化 BI 大盘
5. 本期不伪造或模拟 App Store 交易记录
6. 本期不把兑换码混入 `payment_orders`

---

## 六、现有系统基线（基于真实代码）

### 6.1 后端现状
文件：`JobPal-backend/app/api/routes/payment.py`

已确认：
- `payment_orders` 仅用于支付交易记录
- `update_user_pro_status(user, product_id, subscription_end)` 已承担统一会员写入职责
- 会员产品定义已存在：`monthly` / `quarterly` / `yearly` / `lifetime`
- `lifetime` 通过超大时间（如 9999 年）表示长期权益

### 6.2 用户模型现状
文件：`JobPal-backend/app/models/user.py`

已确认已有关键字段：
- `is_pro`
- `pro_type`
- `pro_expire_at`

说明兑换码无需另造一套会员真相字段。

### 6.3 iOS 现状
关键文件：
- `JobPal-Ios/JobPal/Services/AuthService.swift`
- `JobPal-Ios/JobPal/Services/StoreKitManager.swift`
- `JobPal-Ios/JobPal/Services/DataManager.swift`
- `JobPal-Ios/JobPal/Views/Profile/SubscriptionUpgradeView.swift`
- `JobPal-Ios/JobPal/ViewModels/AIChatViewModel.swift`

已确认：
- `SubscriptionUpgradeView` 已是会员管理主入口，适合加“兑换码”入口
- `LoginResult` / `UserInfoResponse` 当前稳定返回 `is_pro`
- iOS 端对会员的判断并非只依赖 StoreKit，而是后端态 + StoreKit 态并存
- 因此兑换码最合理的接入方式是：**后端授予会员权益，iOS 刷新后端 profile，同步 UI**

---

## 七、核心方案

### 7.1 方案总览

本期采用三层模型：

1. **兑换批次表**：定义一批共享文本对应什么权益
2. **兑换库存表**：记录每一份可被消耗的一次性库存实例
3. **兑换流水表**：记录每次成功 / 失败 / 拒绝的兑换请求

### 7.2 关键原则

#### 原则 1：`code_text` 允许重复
数据库不以 `code_text` 作为唯一键。

#### 原则 2：库存实例一次性
每条库存实例只允许从 `unused -> redeemed` 一次。

#### 原则 3：核销时自动分配库存
用户提交 `code_text` 后，系统自动从同文本库存池中领取一条未使用库存。

#### 原则 4：会员真相仍在 `users`
兑换成功最终仍然更新：
- `users.is_pro`
- `users.pro_type`
- `users.pro_expire_at`

#### 原则 5：StoreKit 与兑换码并行
兑换码不是支付，不进入 Apple 订单同步链路。

---

## 八、数据模型设计

### 8.1 表一：兑换批次表 `redeem_code_batches`

用于描述某一批共享兑换文本的业务规则。

建议字段：

- `id`
- `name`：批次名称，如“春招渠道月卡批次”
- `code_text`：用户输入的兑换码文本，如 `JOBPALVIP`
- `reward_type`：`monthly | quarterly | yearly | lifetime`
- `quantity`：本批次总库存数
- `redeemed_count`：已核销数量
- `per_user_limit`：每用户可兑换次数，默认 1
- `status`：`draft | active | paused | sold_out | expired | revoked`
- `start_at`
- `end_at`
- `remark`
- `created_by`
- `created_at`
- `updated_at`

说明：
- 同一个 `code_text` 允许存在多个批次，但同一时间建议只启用一个 active 批次，避免运营歧义
- 若确实允许多个 active 批次复用相同文本，则需定义批次优先级规则

### 8.2 表二：兑换库存表 `redeem_code_items`

用于承载“每条库存只能核销一次”的一次性实体。

建议字段：

- `id`
- `batch_id`
- `code_text_snapshot`
- `status`：`unused | locked | redeemed | expired | revoked`
- `redeemed_by_user_id`
- `redeemed_at`
- `expires_at`
- `locked_at`
- `lock_request_id`
- `meta_json`
- `created_at`
- `updated_at`

说明：
- 每条 item 才是一张真正的一次性兑换资格
- `code_text_snapshot` 主要用于审计和容灾，不作为唯一键
- 核销阶段允许短暂 `locked` 状态，避免并发抢同一条库存

### 8.3 表三：兑换流水表 `redeem_code_redemptions`

用于记录每次兑换请求与结果。

建议字段：

- `id`
- `batch_id`
- `item_id`
- `user_id`
- `input_code_text`
- `reward_type`
- `membership_before_type`
- `membership_before_expire_at`
- `membership_after_type`
- `membership_after_expire_at`
- `device_id`
- `ip_address`
- `platform`
- `idempotency_key`
- `result_status`：`success | duplicate | rejected | sold_out | expired | failed`
- `failure_reason`
- `created_at`

说明：
- 失败请求也建议落表，便于风控与审计
- `idempotency_key` 用于抵抗重复点击和客户端重试

---

## 九、核销流程设计

### 9.1 用户侧流程
1. 用户在 iOS 输入兑换码文本
2. 客户端调用兑换接口
3. 后端校验兑换文本与批次状态
4. 后端从可用库存中原子锁定一条 `unused` item
5. 后端更新该 item 为 `redeemed`
6. 后端给用户发放会员权益
7. 后端写兑换流水
8. 接口返回新的会员状态
9. iOS 刷新 profile / 本地会员态
10. 用户看到兑换成功提示与权益结果

### 9.2 后端事务流程
建议在一个数据库事务内完成：

1. 校验批次是否存在且有效
2. 校验用户是否达到 `per_user_limit`
3. `SELECT ... FOR UPDATE SKIP LOCKED` 获取一条 `unused` item
4. 若无库存，返回 `sold_out`
5. 调用统一会员授予逻辑
6. 更新 item 状态为 `redeemed`
7. 写入 redemption 记录
8. 提交事务

### 9.3 并发原则
必须避免两个请求核销同一条库存，因此：
- 必须使用数据库行锁
- 必须在同一事务内完成库存领取与会员发放
- 不允许先查库存后在事务外单独更新

---

## 十、会员权益写入规则

### 10.1 权益映射
兑换码与现有产品语义直接对齐：
- 月度会员 → `monthly`
- 季度会员 → `quarterly`
- 年度会员 → `yearly`
- 终身会员 → `lifetime`

### 10.2 写入字段
兑换成功后必须更新：
- `is_pro`
- `pro_type`
- `pro_expire_at`

不建议只更新 `is_pro`。

### 10.3 叠加规则
建议与现有 `update_user_pro_status` 逻辑保持一致：

#### 1. 月 / 季 / 年卡
- 若用户当前仍在有效期内，则在当前到期时间上叠加时长
- 若用户已过期，则从当前时间开始计算

#### 2. 终身卡
- 直接将 `pro_type = lifetime`
- `pro_expire_at = 9999-12-31 23:59:59`
- `is_pro = true`

#### 3. 已有终身再兑换时效卡
建议默认拒绝，返回明确提示：
- “当前账号已是终身会员，无需重复兑换”

#### 4. 已有时效卡再兑换终身卡
直接升级为终身

---

## 十一、与 StoreKit 共存策略

### 11.1 定位
- StoreKit：支付来源与 Apple 交易凭证
- 兑换码：业务授予来源

两者都是会员来源，但语义不同。

### 11.2 原则
1. 兑换码不生成假 Apple 订单
2. 兑换码不写入 `payment_orders`
3. 兑换码直接更新用户会员权益
4. iOS 继续允许“后端态 + StoreKit 态”并行判断会员

### 11.3 后端建议优化
虽然当前很多逻辑以 `users.is_pro` 为判断入口，但随着兑换码接入，建议逐步统一为：
- 若 `pro_type == lifetime`，则长期有效
- 若 `pro_expire_at > now`，则有效
- 否则视为非会员

避免出现：
- `is_pro = true`
- `pro_expire_at` 已经过期
仍被错误当作有效会员。

---

## 十二、后端接口设计

### 12.1 兑换接口
`POST /redeem-code/redeem`

请求参数：
```json
{
  "code": "JOBPALVIP",
  "platform": "ios",
  "device_id": "device_xxx",
  "idempotency_key": "uuid"
}
```

成功返回：
```json
{
  "success": true,
  "message": "兑换成功",
  "reward_type": "yearly",
  "is_pro": true,
  "pro_type": "yearly",
  "pro_expire_at": "2027-04-10T09:22:00Z"
}
```

失败返回示例：
```json
{
  "success": false,
  "message": "兑换码已领完"
}
```

### 12.2 预览接口（可选）
`POST /redeem-code/preview`

用途：
- 输入文本后提示当前兑换码对应的权益类型
- 是否过期
- 是否库存耗尽
- 是否自己已达兑换上限

本期可选，不作为首发强依赖。

### 12.3 后台接口
建议新增 admin 能力：
- 创建兑换批次
- 批量生成库存
- 查询批次详情
- 查询库存状态
- 查询兑换流水
- 暂停 / 作废批次

---

## 十三、iOS 端设计

### 13.1 入口位置
优先放在：
- `JobPal-Ios/JobPal/Views/Profile/SubscriptionUpgradeView.swift`

原因：
- 当前本就是会员升级与管理主页面
- 用户心智最一致
- 不需要新增复杂导航路径

### 13.2 页面设计
建议新增：
- `RedeemCodeView.swift`

页面元素：
- 标题：兑换码兑换
- 输入框：请输入兑换码
- 兑换按钮
- 规则说明：
  - 一个兑换码仅能成功核销一次库存
  - 兑换成功后自动生效
  - 终身会员不可重复兑换时效权益
- 成功态弹窗 / Toast
- 失败态错误提示

### 13.3 Service 设计
建议新增兑换逻辑到 `AuthService` 或独立 `RedeemCodeService`。

推荐优先方案：
- 放入 `AuthService`，因为兑换成功后要直接刷新用户状态

建议新增方法：
- `redeemCode(code: String, deviceId: String?, idempotencyKey: String) async throws -> RedeemCodeResult`
- `refreshUserProfile() async`

### 13.4 本地状态刷新
兑换成功后建议执行：
1. 接口返回最新会员状态
2. 更新 `AuthService.shared.isPro`
3. 新增并更新：
   - `proType`
   - `proExpireAt`
4. 同步 `DataManager.isSubscriptionActive`
5. 主动调用 `/auth/profile` 再做一次兜底刷新

### 13.5 当前 iOS 缺口
当前 `LoginResult` / `UserInfoResponse` 仅稳定承载：
- `is_pro`

建议本期补充：
- `pro_type`
- `pro_expire_at`

否则兑换成功后，客户端只能知道“我是会员”，但不能准确知道：
- 会员类型
- 到期时间
- 是否为终身

---

## 十四、错误码与文案建议

建议覆盖以下场景：
- 兑换码不存在
- 兑换码未生效
- 兑换码已过期
- 兑换码库存已用完
- 你已兑换过该活动
- 当前账号已是终身会员，无需重复兑换
- 请求过于频繁，请稍后再试
- 系统繁忙，请稍后重试

---

## 十五、风控与安全要求

### 15.1 幂等
客户端必须传 `idempotency_key`。
服务端对以下维度做幂等保护：
- `user_id + code_text + idempotency_key`

### 15.2 用户维度限兑
建议默认：
- 每个用户每个批次仅允许兑换 1 次

### 15.3 设备与 IP 风控
建议记录并限制：
- `device_id`
- `ip`
- `user_id`
- 单位时间内失败频次

### 15.4 库存耗尽保护
若无可用 item：
- 返回“库存已用完”
- 不得回退为自动补库存

### 15.5 审计
每次兑换请求都应可追踪：
- 谁
- 何时
- 用了什么文本
- 命中了哪个批次
- 消耗了哪条库存
- 最终发放了什么权益

---

## 十六、管理后台需求

后台至少需要支持：

### 16.1 批次创建
可配置：
- 批次名称
- 兑换文本
- 权益类型
- 库存数量
- 生效时间
- 结束时间
- 每用户兑换上限
- 备注

### 16.2 批量生成库存
创建批次时自动生成 `quantity` 条 item。

### 16.3 批次管理
可查看：
- 总库存
- 已用库存
- 剩余库存
- 状态
- 兑换率

### 16.4 核销记录查询
支持按以下维度筛选：
- 批次
- 用户
- 兑换文本
- 结果状态
- 时间范围

### 16.5 风险处置
支持：
- 暂停批次
- 作废剩余库存
- 标记异常兑换

---

## 十七、技术实现建议

### 17.1 后端代码组织建议
建议新增模块：
- `app/api/routes/redeem_code.py`
- `app/services/redeem_code_service.py`

建议抽公共会员逻辑：
- 将 `payment.py` 中的会员发放逻辑抽到公共 service，如 `membership_service.py`
- Apple / WeChat / Alipay / redeem code 共用该服务

### 17.2 数据库迁移建议
新增 alembic migration：
- 创建 `redeem_code_batches`
- 创建 `redeem_code_items`
- 创建 `redeem_code_redemptions`
- 为 `redeem_code_items(status, batch_id)` 建立索引
- 为 `redeem_code_redemptions(user_id, batch_id)` 建立索引

### 17.3 测试建议
必须覆盖：
1. 同文本多库存时可逐次成功兑换
2. 同一库存只能成功一次
3. 并发兑换不会消耗同一库存两次
4. 库存耗尽时返回正确错误
5. 已有终身会员兑换时效卡被拒绝
6. 月卡 / 季卡 / 年卡叠加逻辑正确
7. 兑换成功后 `users.is_pro / pro_type / pro_expire_at` 正确更新
8. iOS 兑换成功后 UI 能刷新为会员态

---

## 十八、验收标准

### FR
- [ ] FR-1：支持创建文本可重复的兑换批次
- [ ] FR-2：支持为批次生成多条一次性库存 item
- [ ] FR-3：用户输入兑换码文本后，系统自动从同文本库存池中消耗一条未使用库存
- [ ] FR-4：每条库存实例只能被成功核销一次
- [ ] FR-5：支持兑换月度 / 季度 / 年度 / 终身会员
- [ ] FR-6：兑换成功后正确更新 `is_pro / pro_type / pro_expire_at`
- [ ] FR-7：兑换码库存耗尽时返回明确错误
- [ ] FR-8：同一用户达到限制后不可重复兑换
- [ ] FR-9：已是终身会员用户不可重复兑换时效卡
- [ ] FR-10：iOS 订阅页支持兑换入口与兑换结果展示

### TECH
- [ ] TECH-1：库存核销必须在事务内完成
- [ ] TECH-2：并发请求不能核销同一条库存两次
- [ ] TECH-3：兑换码模块不写入 `payment_orders`
- [ ] TECH-4：兑换与支付共用统一会员写入逻辑
- [ ] TECH-5：服务端支持幂等键防重复提交

### UX
- [ ] UX-1：用户能在会员页快速找到兑换入口
- [ ] UX-2：兑换失败文案明确可理解
- [ ] UX-3：兑换成功后可直接看到获得的会员类型与有效期

### TEST
- [ ] TEST-1：后端单测覆盖库存分配、并发锁、权益写入、错误分支
- [ ] TEST-2：iOS 至少完成兑换成功 / 库存耗尽 / 非法兑换码 3 条主流程验证

---

## 十九、里程碑建议

### Phase 1：后端能力落地
- 表结构
- redeem API
- 后台批次管理最小能力
- 会员发放逻辑抽离

### Phase 2：iOS 接入
- SubscriptionUpgradeView 加入口
- RedeemCodeView
- AuthService / DataManager 状态刷新
- 错误态与成功态展示

### Phase 3：风控与体验完善
- preview 接口
- 更细的风控规则
- 更完整的后台统计

---

## 二十、最终结论

本期 JobPal 兑换码能力的最合理定义是：

> **兑换码文本可以重复，但每条库存实例只能被成功核销一次。用户输入兑换码后，系统自动从该文本对应的未使用库存池中原子领取并消耗一条，再按现有会员模型发放月度 / 季度 / 年度 / 终身权益。**

这套方案的优点是：
- 满足“文本不唯一”的业务要求
- 满足“每条库存只能用一次”的控制要求
- 与现有 `users.is_pro / pro_type / pro_expire_at` 完整兼容
- 不污染支付订单语义
- iOS 改动可控，且路径清晰

这也是当前 JobPal 代码现状下，最稳、最合理、最容易落地的一版设计。

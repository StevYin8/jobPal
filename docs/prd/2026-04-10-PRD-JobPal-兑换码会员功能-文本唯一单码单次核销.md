# JobPal 兑换码会员功能 PRD（文本唯一 + 单码单次核销）

## 文档信息
- 文档名称：JobPal 兑换码会员功能 PRD
- 版本：v1.0
- 更新时间：2026-04-10 17:27（Asia/Shanghai）
- 适用范围：JobPal iOS + JobPal-backend
- 文档目标：定义一套贴合 JobPal 现有会员链路的兑换码能力，支持月度 / 季度 / 年度 / 终身会员兑换，并满足“兑换码文本唯一、每个兑换码仅可核销一次”的业务模型。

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

> **每个兑换码文本唯一；用户输入兑换码后，系统核销该兑换码对应的一次性库存；每个兑换码仅能成功核销一次。**

这意味着：
- 每条兑换码字符串在数据库中唯一
- 一个兑换码字符串对应一份一次性可消耗资格
- 用户输入文本后，系统直接按该文本定位唯一兑换码并核销
- 真正的一次性控制直接建立在兑换码本身上，不需要“同文本库存池分配”逻辑

本质上，这是一种：

> **唯一兑换码 + 单码单次核销** 模型

适用于：
- 定向赠送
- 批量发码
- 客服补偿码
- 运营渠道单码发放
- 用户领取唯一兑换资格

---

## 三、为什么本期应采用“文本唯一”

相较于“文本重复 + 库存池消耗”模型，文本唯一模型有明显优势：

1. **业务直觉更强**
   - 用户输入的兑换码就是唯一兑换凭证
   - 不存在“同样一串码背后还有很多库存”的理解成本

2. **实现更简单**
   - 直接按 `code_text` 查找并核销
   - 无需库存池分配
   - 无需同文本下的并发选取策略

3. **风控更清晰**
   - 每个码天然可审计
   - 每个码的来源、去向、核销人都能精确追踪

4. **后台管理更简单**
   - 一个码一条记录
   - 导出、作废、查询都更直接

因此本期推荐：

> **一条兑换码记录 = 一份会员权益资格 = 一次核销机会**

---

## 四、目标

### 4.1 产品目标
1. 支持通过兑换码发放月度 / 季度 / 年度 / 终身会员
2. 每个兑换码文本唯一
3. 每个兑换码仅能成功核销一次
4. 与现有 StoreKit 会员体系共存，不伪造 Apple 交易
5. 支持后台创建兑换码、批量生成兑换码、查看核销记录、停用兑换码

### 4.2 技术目标
1. 不污染 `payment_orders` 的支付订单语义
2. 复用现有 `users.is_pro / pro_type / pro_expire_at` 会员字段
3. 通过事务保证兑换码不会被并发重复核销
4. 支持幂等、防刷、审计
5. iOS 改动尽量贴合现有 `SubscriptionUpgradeView` / `AuthService` / `DataManager`

---

## 五、非目标

1. 本期不实现复杂渠道分账
2. 本期不实现折扣券 / 现金券
3. 本期不实现兑换码转赠
4. 本期不实现共享口令码库存池模型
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

本期采用两层业务模型：

1. **兑换码表**：每条记录就是一张唯一兑换码
2. **兑换流水表**：记录每次兑换请求与结果

### 7.2 关键原则

#### 原则 1：`code_text` 全局唯一
数据库对 `code_text` 建立唯一约束。

#### 原则 2：一条兑换码只能核销一次
每条兑换码只允许从 `unused -> redeemed` 一次。

#### 原则 3：会员真相仍在 `users`
兑换成功最终仍然更新：
- `users.is_pro`
- `users.pro_type`
- `users.pro_expire_at`

#### 原则 4：StoreKit 与兑换码并行
兑换码不是支付，不进入 Apple 订单同步链路。

---

## 八、数据模型设计

### 8.1 表一：兑换码表 `redeem_codes`

用于记录每一张可被核销一次的唯一兑换码。

建议字段：
- `id`
- `code_text`：兑换码文本，唯一
- `reward_type`：`monthly | quarterly | yearly | lifetime`
- `status`：`unused | redeemed | expired | revoked`
- `batch_no`：批次号，便于运营管理
- `channel`：渠道来源
- `assigned_user_id`：可选，若该码只给指定用户
- `redeemed_by_user_id`
- `redeemed_at`
- `expires_at`
- `remark`
- `meta_json`
- `created_by`
- `created_at`
- `updated_at`

说明：
- `code_text` 必须唯一
- `batch_no` 用于实现“批量生成唯一兑换码”
- 一个 batch 下可以有很多唯一兑换码

### 8.2 表二：兑换流水表 `redeem_code_redemptions`

用于记录每次兑换请求与结果。

建议字段：
- `id`
- `redeem_code_id`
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
- `result_status`：`success | duplicate | rejected | expired | invalid | failed`
- `failure_reason`
- `created_at`

说明：
- 成功 / 失败都建议记录
- 支持后续风控与后台查询

---

## 九、核销流程设计

### 9.1 用户侧流程
1. 用户在 iOS 输入兑换码文本
2. 客户端调用兑换接口
3. 后端按 `code_text` 查找兑换码
4. 校验兑换码状态是否可用
5. 校验用户是否满足兑换条件
6. 将该兑换码状态改为 `redeemed`
7. 给用户发放会员权益
8. 写兑换流水
9. 返回新的会员状态
10. iOS 刷新 profile / 本地会员态

### 9.2 后端事务流程
建议在一个数据库事务内完成：
1. 根据 `code_text` 查询兑换码并加锁
2. 校验状态：必须是 `unused`
3. 校验是否过期 / 是否被作废
4. 校验 `assigned_user_id`（若有）是否匹配当前用户
5. 调用统一会员授予逻辑
6. 更新兑换码为 `redeemed`
7. 写入 redemption 记录
8. 提交事务

### 9.3 并发原则
必须避免两个请求同时核销同一张兑换码，因此：
- 必须使用数据库事务
- 必须对该兑换码记录加锁
- 不允许事务外先查后改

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
建议逐步统一有效会员判断：
- 若 `pro_type == lifetime`，则长期有效
- 若 `pro_expire_at > now`，则有效
- 否则视为非会员

避免只看 `is_pro` 造成过期状态脏数据。

---

## 十二、后端接口设计

### 12.1 兑换码生成规则
本期明确采用：

> **方案 B：统一短码**

建议格式：
- 统一前缀：`JP`
- 后缀：8~10 位大写字母 + 数字随机串
- 示例：
  - `JP8X2KQ9L1`
  - `JP5N7D3P2R`
  - `JP9M4L8T2W`

生成建议：
- 仅使用大写字母 + 数字，避免大小写混淆
- 建议排除易混淆字符：`0` / `O`、`1` / `I` / `L`
- 后端生成后必须检查唯一性，若冲突则重试生成
- 批量生成时建议一次性在事务内写入，并对冲突做自动重试

采用统一短码的原因：
- 用户输入更短，更适合手输
- 视觉更简洁
- 不暴露月卡 / 年卡 / 终身等权益类型，避免码面被直接识别
- 更适合通过 Postman、后台、运营工具统一生成

### 12.2 管理端生成接口
`POST /admin/redeem-codes/generate`

用途：
- 后台批量生成唯一兑换码
- 供运营、客服、管理员通过 Postman 或后台系统直接生成

鉴权要求：
- 必须为 admin 接口
- 仅允许后台管理员调用
- 普通用户不可访问

请求头建议：
```http
Authorization: Bearer <admin_token>
Content-Type: application/json
```

请求参数：
```json
{
  "reward_type": "yearly",
  "quantity": 100,
  "batch_no": "2026Q2-KOL-001",
  "channel": "kol",
  "expires_at": "2026-12-31T23:59:59Z",
  "remark": "KOL合作年度会员码"
}
```

字段说明：
- `reward_type`：必填，支持 `monthly` / `quarterly` / `yearly` / `lifetime`
- `quantity`：必填，生成数量，建议限制单次最大 1000
- `batch_no`：可选，批次号；为空时后端可自动生成
- `channel`：可选，渠道来源，如 `manual` / `kol` / `customer_service`
- `expires_at`：可选，过期时间；为空表示不过期（不建议默认永久）
- `remark`：可选，备注

成功返回：
```json
{
  "success": true,
  "batch_no": "2026Q2-KOL-001",
  "reward_type": "yearly",
  "quantity": 100,
  "codes": [
    {
      "id": 1,
      "code_text": "JP8X2KQ9L1",
      "status": "unused",
      "expires_at": "2026-12-31T23:59:59Z"
    },
    {
      "id": 2,
      "code_text": "JP5N7D3P2R",
      "status": "unused",
      "expires_at": "2026-12-31T23:59:59Z"
    }
  ]
}
```

失败返回示例：
```json
{
  "success": false,
  "message": "quantity 超出允许范围"
}
```

错误场景：
- `reward_type` 非法
- `quantity <= 0`
- `quantity` 超出单次最大限制
- `expires_at` 早于当前时间
- admin 鉴权失败

### 12.3 管理端查询接口
`GET /admin/redeem-codes`

用途：
- 查询兑换码列表
- 供后台或 Postman 查看某批码的状态

鉴权要求：
- admin 接口

Query 参数建议：
- `batch_no`：按批次筛选
- `status`：按状态筛选，支持 `unused` / `redeemed` / `expired` / `revoked`
- `reward_type`：按权益类型筛选
- `channel`：按渠道筛选
- `keyword`：按 `code_text` 模糊搜索
- `page`：页码
- `page_size`：分页大小，默认 20，最大 100

请求示例：
```http
GET /admin/redeem-codes?batch_no=2026Q2-KOL-001&status=unused&page=1&page_size=20
```

成功返回：
```json
{
  "success": true,
  "page": 1,
  "page_size": 20,
  "total": 100,
  "items": [
    {
      "id": 1,
      "code_text": "JP8X2KQ9L1",
      "reward_type": "yearly",
      "status": "unused",
      "batch_no": "2026Q2-KOL-001",
      "channel": "kol",
      "redeemed_by_user_id": null,
      "redeemed_at": null,
      "expires_at": "2026-12-31T23:59:59Z",
      "created_at": "2026-04-10T09:45:00Z"
    }
  ]
}
```

### 12.4 管理端作废接口
`POST /admin/redeem-codes/revoke`

用途：
- 作废未使用兑换码
- 避免个别码继续被兑换

鉴权要求：
- admin 接口

请求参数：
```json
{
  "code_text": "JP8X2KQ9L1",
  "reason": "测试码失效"
}
```

成功返回：
```json
{
  "success": true,
  "message": "兑换码已作废"
}
```

失败场景：
- 兑换码不存在
- 兑换码已被使用，不能再作废
- 当前状态已是 revoked

### 12.5 用户端兑换接口
`POST /redeem-code/redeem`

用途：
- 用户输入兑换码后完成会员权益兑换

鉴权要求：
- 必须登录
- 通过当前用户 token 识别 `user_id`

请求头建议：
```http
Authorization: Bearer <user_token>
Content-Type: application/json
```

请求参数：
```json
{
  "code": "JP8X2KQ9L1",
  "platform": "ios",
  "device_id": "device_xxx",
  "idempotency_key": "uuid"
}
```

字段说明：
- `code`：必填，唯一兑换码文本
- `platform`：可选，建议传 `ios`
- `device_id`：可选但建议传，用于风控
- `idempotency_key`：必填，避免重复点击重复核销

成功返回：
```json
{
  "success": true,
  "message": "兑换成功",
  "reward_type": "yearly",
  "is_pro": true,
  "pro_type": "yearly",
  "pro_expire_at": "2027-04-10T09:27:00Z"
}
```

失败返回示例：
```json
{
  "success": false,
  "message": "兑换码已使用"
}
```

建议错误文案：
- `兑换码不存在`
- `兑换码已使用`
- `兑换码已过期`
- `兑换码已作废`
- `该兑换码仅限指定账号使用`
- `当前账号已是终身会员，无需重复兑换`
- `请求过于频繁，请稍后再试`

### 12.6 管理端兑换流水接口
`GET /admin/redeem-codes/redemptions`

用途：
- 查询兑换流水
- 查看谁在什么时候兑换了什么码

鉴权要求：
- admin 接口

Query 参数建议：
- `batch_no`
- `user_id`
- `code_text`
- `result_status`
- `start_time`
- `end_time`
- `page`
- `page_size`

成功返回：
```json
{
  "success": true,
  "page": 1,
  "page_size": 20,
  "total": 1,
  "items": [
    {
      "id": 101,
      "code_text": "JP8X2KQ9L1",
      "user_id": 9527,
      "reward_type": "yearly",
      "result_status": "success",
      "membership_after_type": "yearly",
      "membership_after_expire_at": "2027-04-10T09:27:00Z",
      "device_id": "device_xxx",
      "platform": "ios",
      "created_at": "2026-04-10T09:50:00Z"
    }
  ]
}
```

### 12.7 Postman 使用建议

建议至少准备两套环境：
- `admin`：用于生成 / 查询 / 作废兑换码
- `user`：用于模拟用户核销兑换码

推荐 Postman 调用顺序：
1. 先调 `POST /admin/redeem-codes/generate` 生成一批码
2. 用 `GET /admin/redeem-codes` 查看生成结果
3. 复制其中一个 `code_text`
4. 用用户 token 调 `POST /redeem-code/redeem` 完成兑换
5. 再用 `GET /admin/redeem-codes/redemptions` 查看兑换流水
6. 如有需要，用 `POST /admin/redeem-codes/revoke` 作废未使用码

### 12.8 后台接口清单
本期建议最小可用接口集：
- `POST /admin/redeem-codes/generate`
- `GET /admin/redeem-codes`
- `POST /admin/redeem-codes/revoke`
- `GET /admin/redeem-codes/redemptions`
- `POST /redeem-code/redeem`

---

## 十三、iOS 端设计

### 13.1 入口位置
优先放在：
- `JobPal-Ios/JobPal/Views/Profile/SubscriptionUpgradeView.swift`

### 13.2 页面设计
建议新增：
- `RedeemCodeView.swift`

页面元素：
- 标题：兑换码兑换
- 输入框：请输入兑换码
- 兑换按钮
- 规则说明：
  - 每个兑换码只能兑换一次
  - 兑换成功后自动生效
  - 终身会员不可重复兑换时效权益
- 成功态弹窗 / Toast
- 失败态错误提示

### 13.3 Service 设计
建议将兑换逻辑放入 `AuthService` 或单独 `RedeemCodeService`。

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

---

## 十四、错误码与文案建议

建议覆盖以下场景：
- 兑换码不存在
- 兑换码已使用
- 兑换码未生效
- 兑换码已过期
- 兑换码已作废
- 该兑换码仅限指定账号使用
- 当前账号已是终身会员，无需重复兑换
- 请求过于频繁，请稍后再试
- 系统繁忙，请稍后重试

---

## 十五、风控与安全要求

### 15.1 幂等
客户端必须传 `idempotency_key`。
服务端对以下维度做幂等保护：
- `user_id + code_text + idempotency_key`

### 15.2 用户维度限制
支持扩展规则：
- 同一账号短时间内兑换失败次数限制
- 指定兑换码仅限特定用户兑换

### 15.3 设备与 IP 风控
建议记录并限制：
- `device_id`
- `ip`
- `user_id`
- 单位时间内失败频次

### 15.4 审计
每次兑换请求都应可追踪：
- 谁
- 何时
- 输入了什么码
- 命中了哪一张兑换码
- 最终发放了什么权益

---

## 十六、管理后台需求

后台至少需要支持：

### 16.1 批量生成兑换码
可配置：
- 批次号
- 权益类型
- 数量
- 生效时间
- 结束时间
- 渠道来源
- 是否绑定指定用户
- 备注

系统自动生成唯一兑换码字符串。

### 16.2 兑换码管理
可查看：
- 兑换码文本
- 状态
- 权益类型
- 所属批次
- 是否过期
- 是否已兑换
- 兑换用户
- 兑换时间

### 16.3 核销记录查询
支持按以下维度筛选：
- 批次号
- 用户
- 兑换码文本
- 结果状态
- 时间范围

### 16.4 风险处置
支持：
- 作废未使用兑换码
- 标记异常兑换
- 导出兑换码列表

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
- 创建 `redeem_codes`
- 创建 `redeem_code_redemptions`
- 为 `redeem_codes(code_text)` 建唯一索引
- 为 `redeem_codes(status, expires_at)` 建索引
- 为 `redeem_code_redemptions(user_id, created_at)` 建索引

### 17.3 测试建议
必须覆盖：
1. 同一兑换码首次兑换成功
2. 同一兑换码第二次兑换失败
3. 并发请求不能重复核销同一兑换码
4. 已过期兑换码返回正确错误
5. 已作废兑换码返回正确错误
6. 已有终身会员兑换时效卡被拒绝
7. 月卡 / 季卡 / 年卡叠加逻辑正确
8. 兑换成功后 `users.is_pro / pro_type / pro_expire_at` 正确更新
9. iOS 兑换成功后 UI 能刷新为会员态

---

## 十八、验收标准

### FR
- [ ] FR-1：支持生成唯一兑换码
- [ ] FR-2：每个兑换码文本唯一
- [ ] FR-3：每个兑换码仅能成功核销一次
- [ ] FR-4：支持兑换月度 / 季度 / 年度 / 终身会员
- [ ] FR-5：兑换成功后正确更新 `is_pro / pro_type / pro_expire_at`
- [ ] FR-6：兑换码已使用时返回明确错误
- [ ] FR-7：兑换码不存在 / 过期 / 作废时返回明确错误
- [ ] FR-8：已是终身会员用户不可重复兑换时效卡
- [ ] FR-9：iOS 订阅页支持兑换入口与兑换结果展示

### TECH
- [ ] TECH-1：兑换核销必须在事务内完成
- [ ] TECH-2：并发请求不能核销同一兑换码两次
- [ ] TECH-3：兑换码模块不写入 `payment_orders`
- [ ] TECH-4：兑换与支付共用统一会员写入逻辑
- [ ] TECH-5：服务端支持幂等键防重复提交

### UX
- [ ] UX-1：用户能在会员页快速找到兑换入口
- [ ] UX-2：兑换失败文案明确可理解
- [ ] UX-3：兑换成功后可直接看到获得的会员类型与有效期

### TEST
- [ ] TEST-1：后端单测覆盖唯一兑换码核销、并发锁、权益写入、错误分支
- [ ] TEST-2：iOS 至少完成兑换成功 / 已使用 / 非法兑换码 3 条主流程验证

---

## 十九、里程碑建议

### Phase 1：后端能力落地
- 表结构
- redeem API
- 后台批量生成码能力
- 会员发放逻辑抽离

### Phase 2：iOS 接入
- SubscriptionUpgradeView 加入口
- RedeemCodeView
- AuthService / DataManager 状态刷新
- 错误态与成功态展示

### Phase 3：风控与体验完善
- 指定用户兑换码
- 更细风控规则
- 更完整后台统计

---

## 二十、最终结论

本期 JobPal 兑换码能力的最合理定义是：

> **每个兑换码文本唯一，每个兑换码只允许成功核销一次。用户输入兑换码后，系统按该唯一兑换码完成原子核销，再按现有会员模型发放月度 / 季度 / 年度 / 终身权益。**

这套方案的优点是：
- 业务语义清晰
- 实现难度更低
- 审计与风控更简单
- 与现有 `users.is_pro / pro_type / pro_expire_at` 完整兼容
- 不污染支付订单语义
- iOS 接入路径清晰

这也是当前 JobPal 代码现状下，更稳、更直接、更适合先落地的一版设计。

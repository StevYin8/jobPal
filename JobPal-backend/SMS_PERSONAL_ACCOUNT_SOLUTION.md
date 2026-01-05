# 短信认证服务配置指南

## 服务说明

我们使用的是**阿里云短信认证服务**（不是普通短信服务），调用的是 `SendSmsVerifyCode` API。

## 推荐配置：使用赠送签名和模板

### 配置信息

```bash
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001
```

### 模板内容

```
您的验证码为${code}。尊敬的客户，以上验证码${min}分钟内有效，请注意保密，切勿告知他人。
```

### 特点

- ✅ 个人账号可用
- ✅ 免费（有配额）
- ✅ 无需审核
- ✅ 立即生效
- ✅ 专门为验证码设计
- ⚠️ 必须使用赠送的签名和模板

## 可用的赠送模板

| 模板CODE | 场景 | 模板内容 |
|---------|------|---------|
| 100001 | 登录/注册 | 您的验证码为${code}。尊敬的客户，以上验证码${min}分钟内有效... |
| 100002 | 修改绑定手机号 | 尊敬的客户，您正在进行修改手机号操作，您的验证码为${code}... |
| 100003 | 重置密码 | 尊敬的客户，您正在进行重置密码操作，您的验证码为${code}... |
| 100004 | 绑定新手机号 | 尊敬的客户，您正在进行绑定手机号操作，您的验证码为${code}... |
| 100005 | 验证绑定手机号 | 尊敬的客户，您正在验证绑定手机号操作，您的验证码为${code}... |

**推荐使用 100001**，适用于登录和注册场景。

## 部署步骤

### 方法1: 使用 Git 部署（推荐）

```bash
# SSH 到服务器
ssh user@120.55.96.42

# 进入项目目录
cd /path/to/JobPal-backend

# 拉取最新代码
git pull

# 编辑 .env
nano .env

# 修改以下两行：
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001

# 保存并退出 (Ctrl+O, Enter, Ctrl+X)

# 重启应用
sudo systemctl restart jobpal-backend
```

### 方法2: 仅修改配置（如果代码已是最新）

```bash
# SSH 到服务器
ssh user@120.55.96.42

# 进入项目目录
cd /path/to/JobPal-backend

# 编辑 .env
nano .env

# 修改以下两行：
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001

# 保存并退出 (Ctrl+O, Enter, Ctrl+X)

# 重启应用
sudo systemctl restart jobpal-backend
```

## 其他方案

### 方案A: 开发模式（不发送真实短信）

适合本地开发和测试：

```bash
# .env
DEBUG=true
```

**效果**:
- 验证码固定为 `123456`
- 不会调用阿里云API
- 不会发送真实短信
- 验证码会打印在日志中

### 方案B: 自定义模板（需要审核）

如果赠送模板不满足需求，可以申请自定义模板：

#### 步骤1: 在阿里云控制台申请模板
1. 访问：https://dypns.console.aliyun.com/
2. 进入"短信认证"->"模板管理"
3. 点击"添加模板"
4. 填写模板内容并提交审核

#### 步骤2: 等待审核通过（1-2个工作日）

#### 步骤3: 使用自定义模板
```bash
ALIYUN_SMS_SIGN_NAME=你的签名
ALIYUN_SMS_TEMPLATE_CODE=你的模板CODE
```

**注意**：个人账号可能无法使用自定义模板，建议先使用赠送模板。

## 配额说明

### 赠送模板配额
- 个人账号：每天有一定配额（具体以阿里云控制台显示为准）
- 超过配额后会失败

### 自定义模板配额
- 需要充值购买
- 约 0.045元/条
- 无每日限制

## 当前推荐配置

### 开发/测试环境
```bash
# 使用赠送模板（推荐）
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001

# 或使用开发模式
DEBUG=true
```

### 生产环境
```bash
# 使用赠送模板（个人账号）
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001
DEBUG=false

# 或使用自定义模板（需要审核通过）
ALIYUN_SMS_SIGN_NAME=你的签名
ALIYUN_SMS_TEMPLATE_CODE=你的模板CODE
DEBUG=false
```

## 验证配置

```bash
# 检查配置
python check_sms_config.py

# 测试发送
curl -X POST http://120.55.96.42:8000/api/auth/send-code \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000"}'

# 查看日志
tail -f logs/app.log | grep SMS
```

## 常见问题

### Q1: 赠送模板可以用于生产环境吗？
**A**: 可以。赠送模板虽然有配额限制，但个人账号可以正常使用。如果配额不够，可以充值购买。

### Q2: 个人账号可以申请自定义模板吗？
**A**: 可以尝试申请，但可能会被拒绝。建议先使用赠送模板。

### Q3: 如何查看剩余配额？
**A**: 登录阿里云控制台，进入短信认证服务，查看"用量统计"。

### Q4: 超过配额怎么办？
**A**: 
- 测试环境：使用开发模式（DEBUG=true）
- 生产环境：充值购买短信服务

### Q5: 开发模式安全吗？
**A**: 开发模式使用固定验证码，仅适合开发测试，**生产环境必须关闭**。

### Q6: SendSmsVerifyCode 和 SendSms 有什么区别？
**A**: 
- `SendSmsVerifyCode`: 短信认证服务，专门用于验证码，由阿里云生成验证码
- `SendSms`: 普通短信服务，需要自己生成验证码

我们使用的是 `SendSmsVerifyCode`。

## 总结

**当前最佳方案**：使用阿里云短信认证服务赠送模板

```bash
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001
```

这个配置：
- ✅ 个人账号可用
- ✅ 立即生效
- ✅ 免费（有配额）
- ✅ 可以真实发送短信
- ✅ 专门为验证码设计
- ✅ 适合开发测试和生产环境

## 相关链接

- 阿里云短信认证服务：https://dypns.console.aliyun.com/
- 短信认证服务文档：https://help.aliyun.com/document_detail/China

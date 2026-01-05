# 验证码发送失败排查指南

## 可能的原因

### 1. 网络连接问题
**症状**: 提示"网络错误，请检查网络连接"
**原因**: 
- 设备未连接网络
- 无法访问后端服务器
- 防火墙阻止连接

**排查方法**:
```bash
# 在电脑上测试后端是否可访问
curl http://120.55.96.42:8000/api/auth/send-code \
  -X POST \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000"}'
```

### 2. 后端服务未启动
**症状**: 提示"发送失败，请稍后重试"
**原因**: 后端服务器未运行

**排查方法**:
```bash
# 检查后端服务状态
curl http://120.55.96.42:8000/health
# 或
curl http://120.55.96.42:8000/api/health
```

### 3. 阿里云短信服务配置问题
**症状**: 后端返回错误，但网络正常
**原因**: 
- 阿里云 AccessKey 未配置
- 短信模板未审核通过
- 短信签名未审核通过
- 账户余额不足

**排查方法**:
查看后端日志：
```bash
# 查看后端日志
tail -f logs/app.log
# 或查看控制台输出
```

### 4. 手机号格式错误
**症状**: 提示"请输入正确的手机号"
**原因**: 手机号不符合格式要求

**正确格式**: 
- 必须是11位数字
- 必须以1开头
- 第二位必须是3-9

**示例**:
- ✅ 13800138000
- ✅ 15912345678
- ❌ 12345678901 (第二位是2)
- ❌ 1380013800 (只有10位)

### 5. 频率限制
**症状**: 提示"请求过于频繁"
**原因**: 60秒内重复请求

**解决方法**: 等待倒计时结束后再试

### 6. CORS 跨域问题
**症状**: 浏览器控制台显示 CORS 错误
**原因**: 后端未配置 CORS

**解决方法**: 
后端已配置 CORS，如果仍有问题，检查后端配置：
```python
# app/main.py
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
```

## 调试步骤

### 步骤1: 检查网络连接
1. 确保设备已连接网络
2. 尝试访问其他网站确认网络正常
3. 检查是否使用了代理或VPN

### 步骤2: 测试后端接口
使用 curl 或 Postman 测试：
```bash
curl -X POST http://120.55.96.42:8000/api/auth/send-code \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000"}' \
  -v
```

预期响应：
```json
{
  "success": true,
  "message": "验证码已发送",
  "expires_in": 300
}
```

### 步骤3: 查看前端日志
在 DevEco Studio 中查看日志：
1. 打开 Log 窗口
2. 筛选 "SMS" 或 "验证码"
3. 查看错误信息

### 步骤4: 查看后端日志
```bash
# SSH 到服务器
ssh user@120.55.96.42

# 查看应用日志
tail -f /path/to/logs/app.log

# 或使用 journalctl（如果使用 systemd）
journalctl -u jobpal-backend -f
```

### 步骤5: 检查阿里云配置
1. 登录阿里云控制台
2. 进入短信服务
3. 检查：
   - AccessKey 是否正确
   - 短信签名状态（必须是"审核通过"）
   - 短信模板状态（必须是"审核通过"）
   - 账户余额是否充足

## 常见错误代码

| 错误代码 | 说明 | 解决方法 |
|---------|------|---------|
| 200 | 成功 | - |
| 400 | 请求参数错误 | 检查手机号格式 |
| 429 | 请求过于频繁 | 等待60秒后重试 |
| 500 | 服务器内部错误 | 查看后端日志 |
| 网络错误 | 无法连接服务器 | 检查网络和服务器状态 |

## 前端代码位置

**文件**: `AccountSettingsPage.ets`
**方法**: `sendVerificationCode()`
**行数**: 约595-645行

```typescript
async sendVerificationCode(): Promise<void> {
  // 验证手机号格式
  const phoneRegex = /^1[3-9]\d{9}$/;
  if (!this.phoneInput || !phoneRegex.test(this.phoneInput)) {
    this.errorMessage = '请输入正确的手机号';
    return;
  }

  // 发送请求
  const httpRequest = http.createHttp();
  const response = await httpRequest.request(
    `${this.API_BASE}/auth/send-code`,
    {
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json' },
      extraData: JSON.stringify({ phone: this.phoneInput }),
      connectTimeout: 10000,
      readTimeout: 10000
    }
  );
  
  // 处理响应...
}
```

## 后端代码位置

**文件**: `JobPal-backend/app/api/routes/auth.py`
**方法**: `send_sms_code()`
**路由**: `POST /api/auth/send-code`

## 临时解决方案

如果短信服务暂时无法使用，可以：

### 方案1: 使用固定验证码（仅开发环境）
修改后端代码，添加测试手机号：
```python
# 在 send_sms_code 方法中添加
if request.phone == "13800138000":
    # 测试手机号，直接返回成功
    sms_service.save_code(request.phone, "123456")
    return SendSmsCodeResponse(
        success=True,
        message="验证码已发送（测试）",
        expires_in=300
    )
```

### 方案2: 使用密码登录
如果已经注册过，可以直接使用密码登录：
1. 点击"使用密码登录"
2. 输入手机号和密码
3. 点击"登录"

## 联系支持

如果以上方法都无法解决问题，请提供以下信息：
1. 错误提示的完整内容
2. 使用的手机号（脱敏）
3. 前端日志截图
4. 后端日志（如果可以访问）
5. 网络环境（WiFi/4G/5G）

## 快速测试命令

```bash
# 测试后端健康状态
curl http://120.55.96.42:8000/health

# 测试发送验证码接口
curl -X POST http://120.55.96.42:8000/api/auth/send-code \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000"}'

# 测试验证码登录接口
curl -X POST http://120.55.96.42:8000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000","code":"123456","platform":"harmony"}'
```

## 配置检查清单

- [ ] 后端服务正常运行
- [ ] 网络连接正常
- [ ] 阿里云 AccessKey 已配置
- [ ] 短信签名已审核通过
- [ ] 短信模板已审核通过
- [ ] 账户余额充足
- [ ] 手机号格式正确
- [ ] 未触发频率限制
- [ ] 防火墙未阻止连接

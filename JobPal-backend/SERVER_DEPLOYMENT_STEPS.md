# 服务器部署步骤

## 需要修复的问题

1. ✅ 短信模板配置（使用阿里云测试模板）
2. ✅ 数据库缺少 `career_profile_data` 字段

## 快速修复步骤

### 1. SSH 登录服务器

```bash
ssh user@120.55.96.42
```

### 2. 进入项目目录

```bash
cd /path/to/JobPal-backend
```

### 3. 修改 .env 配置（修复短信问题）

```bash
nano .env
```

找到这两行并修改为：

```bash
ALIYUN_SMS_SIGN_NAME=速通互联验证码
ALIYUN_SMS_TEMPLATE_CODE=100001
```

保存并退出：`Ctrl+O` → `Enter` → `Ctrl+X`

### 4. 运行数据库迁移（修复数据库问题）

```bash
# 查看当前数据库版本
alembic current

# 执行迁移
alembic upgrade head

# 确认迁移成功
alembic current
```

应该看到：`20260104_000001 (head)`

### 5. 重启应用

```bash
# 如果使用 systemd
sudo systemctl restart jobpal-backend

# 或者如果使用 pm2
pm2 restart jobpal-backend

# 或者如果使用 supervisor
sudo supervisorctl restart jobpal-backend
```

### 6. 测试验证码发送

```bash
curl -X POST http://120.55.96.42:8000/api/auth/send-code \
  -H "Content-Type: application/json" \
  -d '{"phone":"13800138000"}'
```

应该返回：

```json
{"message":"验证码已发送"}
```

### 7. 查看日志确认

```bash
# 查看最新日志
tail -f logs/app.log | grep SMS

# 或者
journalctl -u jobpal-backend -f | grep SMS
```

应该看到类似：

```
[SMS] 发送成功 | phone=138****8000 | code=123456
```

## 如果数据库迁移失败

可以手动执行 SQL：

```bash
mysql -h rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com \
      -u stevyin8 \
      -p \
      jobpal-backend
```

输入密码后执行：

```sql
ALTER TABLE users ADD COLUMN career_profile_data TEXT NULL;
```

## 验证修复成功

### 测试1: 发送验证码

```bash
curl -X POST http://120.55.96.42:8000/api/auth/send-code \
  -H "Content-Type: application/json" \
  -d '{"phone":"19812341299"}'
```

### 测试2: 验证码登录

```bash
curl -X POST http://120.55.96.42:8000/api/auth/phone-login \
  -H "Content-Type: application/json" \
  -d '{"phone":"19812341299","code":"收到的验证码"}'
```

### 测试3: 密码登录

```bash
curl -X POST http://120.55.96.42:8000/api/auth/phone-login \
  -H "Content-Type: application/json" \
  -d '{"phone":"19812341299","password":"你的密码"}'
```

## 关于测试模板的说明

- ✅ 个人账号可用
- ✅ 免费（每天100条配额）
- ✅ 立即生效
- ⚠️ 短信内容包含"阿里云短信测试"字样
- ⚠️ 仅用于开发测试

## 生产环境建议

如果要正式上线，需要：

1. 进行企业认证
2. 申请正式的短信签名和模板
3. 充值购买短信服务（约0.045元/条）

详见：`SMS_PERSONAL_ACCOUNT_SOLUTION.md`

## 常见问题

### Q: 如何查看应用是否在运行？

```bash
# systemd
sudo systemctl status jobpal-backend

# pm2
pm2 list

# supervisor
sudo supervisorctl status
```

### Q: 如何查看错误日志？

```bash
# 应用日志
tail -100 logs/app.log

# 系统日志
journalctl -u jobpal-backend -n 100
```

### Q: 测试模板配额用完了怎么办？

临时方案：启用开发模式

```bash
# 在 .env 中添加
DEBUG=true
```

这样验证码固定为 `123456`，不会真实发送短信。

**注意**：生产环境必须关闭 DEBUG 模式！

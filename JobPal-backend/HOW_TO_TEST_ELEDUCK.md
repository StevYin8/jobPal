# 如何测试电鸭爬虫（已集成 CapSolver）

## ✅ 更新说明

电鸭爬虫 (`eleduck_playwright.py`) 已经集成 CapSolver 支持！

现在会自动：
1. 检测 Cloudflare 验证
2. 如果配置了 `CAPSOLVER_API_KEY`，自动调用 CapSolver 解决
3. 如果没有配置，提示用户手动获取 cookies

## 🚀 测试步骤

### 方法 1: 使用 CapSolver（推荐）

#### 1. 获取 API Key
- 访问 https://www.capsolver.com/
- 注册并充值 $5
- 复制 API Key

#### 2. 配置环境变量

**本地测试：**
```bash
# 编辑 .env 文件
echo "CAPSOLVER_API_KEY=CAP-your-api-key" >> JobPal-backend/.env
```

**线上环境：**
```bash
# SSH 登录服务器
ssh root@your-server-ip

# 配置 API Key
cd /var/www/jobpal-backend
bash setup_capsolver_production.sh
# 按提示输入 API Key

# 重启服务
supervisorctl restart jobpal
```

#### 3. 运行测试

**本地测试：**
```bash
cd JobPal-backend
python3 test_eleduck_with_capsolver.py
```

**线上测试（使用 test_scheduled_tasks.py）：**
```bash
# SSH 登录服务器
ssh root@your-server-ip
cd /var/www/jobpal-backend
source venv/bin/activate

# 运行测试
python3 tests/scraper/test_scheduled_tasks.py
# 选择选项 2: 测试电鸭定时任务
```

### 方法 2: 手动获取 Cookies（免费）

如果不想使用 CapSolver：

```bash
# 本地运行
cd JobPal-backend
python3 get_cookies_now.py
# 手动完成验证后，cookies 会自动保存

# 如果是线上环境，上传 cookies
scp eleduck_cookies.json root@your-server:/var/www/jobpal-backend/
```

## 📊 预期结果

### 成功（有 CapSolver）

```
✅ CapSolver enabled with API key: CAP-xxxxx...
📡 Navigating to https://eleduck.com/jobs-channel...
⚠️  Cloudflare challenge detected (attempt 1/3)
🔍 Detected Cloudflare challenge, calling CapSolver...
📝 Found sitekey: 0x4AAAAAAA...
🚀 Calling CapSolver API...
✅ Got solution token: 03AGdBq27...
✅ Cloudflare challenge solved successfully!
✅ Saved cookies to eleduck_cookies.json
Found 20 posts on page 1
✅ Extracted 20 new jobs from Eleduck
```

### 成功（有 Cookies）

```
✅ Cookies loaded from eleduck_cookies.json
📡 Navigating to https://eleduck.com/jobs-channel...
Found 20 posts on page 1
✅ Extracted 20 new jobs from Eleduck
```

### 失败（无 CapSolver 且无 Cookies）

```
⚠️  CapSolver not configured (CAPSOLVER_API_KEY not set)
📡 Navigating to https://eleduck.com/jobs-channel...
⚠️  Cloudflare challenge detected (attempt 1/3)
⚠️  CapSolver not enabled, cannot solve Cloudflare challenge
❌ Failed to solve Cloudflare challenge after max retries
💡 解决方案：
💡 1. 配置 CapSolver: 在 .env 中添加 CAPSOLVER_API_KEY
💡 2. 或运行: python3 get_cookies_now.py 手动获取 cookies
```

## 🔧 故障排除

### 问题 1: CapSolver 未启用

**症状：**
```
⚠️  CapSolver not configured (CAPSOLVER_API_KEY not set)
```

**解决：**
1. 检查 `.env` 文件是否包含 `CAPSOLVER_API_KEY`
2. 确保 API Key 格式正确（`CAP-xxxxxxxx...`）
3. 重启服务（线上环境）

### 问题 2: capsolver-python 未安装

**症状：**
```
⚠️  capsolver-python not installed, Cloudflare solving disabled
```

**解决：**
```bash
pip install capsolver-python
```

### 问题 3: CapSolver 解决失败

**症状：**
```
❌ CapSolver failed to solve challenge
```

**可能原因：**
1. API Key 错误
2. 余额不足
3. 网络问题

**解决：**
1. 登录 CapSolver Dashboard 检查余额
2. 检查 API Key 是否正确
3. 查看详细错误日志

### 问题 4: 仍然超时

**症状：**
```
Timeout 60000ms exceeded
```

**解决：**
1. 检查网络连接
2. 尝试增加超时时间
3. 使用手动 cookies 方案

## 📝 测试命令速查

```bash
# 本地测试（快速）
cd JobPal-backend
python3 test_eleduck_with_capsolver.py

# 本地测试（完整）
cd JobPal-backend
python3 tests/scraper/test_scheduled_tasks.py
# 选择 2

# 线上测试
ssh root@your-server-ip
cd /var/www/jobpal-backend
source venv/bin/activate
python3 tests/scraper/test_scheduled_tasks.py
# 选择 2

# 查看日志
tail -f /var/log/jobpal/jobpal.log

# 检查配置
python3 -c "import os; from dotenv import load_dotenv; load_dotenv(); print(os.getenv('CAPSOLVER_API_KEY', 'Not found')[:15])"
```

## 💡 提示

1. **首次测试建议使用可见模式**（`headless=False`），方便观察验证过程
2. **Cookies 有效期通常 1-7 天**，过期后会自动重新验证
3. **CapSolver 成本很低**，每天抓取 3 次约 $0.09/月
4. **建议配置 CapSolver**，完全自动化，无需人工干预

## 📚 相关文档

- **快速开始**: `CAPSOLVER_QUICKSTART.md`
- **线上配置**: `CAPSOLVER_PRODUCTION_SETUP.md`
- **命令参考**: `CAPSOLVER_COMMANDS.md`
- **方案对比**: `ELEDUCK_CLOUDFLARE_SOLUTION.md`

---

**现在就试试吧！** 🚀

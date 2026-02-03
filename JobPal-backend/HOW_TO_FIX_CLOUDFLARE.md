# 如何解决 Eleduck Cloudflare 验证问题

## 当前状态

✅ **已完成的工作：**
1. CapSolver API Key 已配置到 `.env` 文件
2. `capsolver-python` 已安装到 requirements.txt
3. Eleduck 爬虫已集成 CapSolver 自动验证功能
4. 增强了 Cloudflare 检测逻辑（6种检测方法）
5. 添加了自动页面刷新和重试机制
6. 添加了动态等待 sitekey 的功能（等待最多10秒）

⚠️ **当前问题：**
- CapSolver 成功检测到 Cloudflare，但**找不到 Turnstile sitekey**
- 这表明 Eleduck 可能使用的是**旧版 Cloudflare 验证**（不是 Turnstile）

## 下一步：诊断问题

### 步骤 1: 运行测试生成调试文件

运行以下命令来测试并生成调试文件：

```bash
cd JobPal-backend
./quick_test_cloudflare.sh
```

或者直接运行 Python 测试：

```bash
cd JobPal-backend
python3 tests/scraper/test_scheduled_tasks.py eleduck
```

### 步骤 2: 检查生成的调试文件

测试会生成以下文件（如果检测到 Cloudflare）：

1. **cloudflare_page_debug.html** - 页面完整 HTML 源码
2. **cloudflare_page_debug.png** - 页面截图
3. **cloudflare_challenge_page.html** - 如果是旧版验证

### 步骤 3: 分析 HTML 文件

打开 `cloudflare_page_debug.html`，查找以下内容：

#### 情况 A: Turnstile 验证（现代）
如果看到：
```html
<div data-sitekey="0x4AAAAAAA...">
<!-- 或 -->
<iframe src="https://challenges.cloudflare.com/...sitekey=0x4AAAAAAA...">
```

**解决方案：** sitekey 存在，但可能加载很慢
- 代码已更新为等待最多10秒
- 重新测试应该能找到 sitekey

#### 情况 B: 旧版验证（Legacy）
如果看到：
```html
<form class="challenge-form" id="challenge-form">
<input type="hidden" name="jschl-answer">
<input type="hidden" name="cf_challenge">
```

**解决方案：** 需要使用 cookies 方式
1. 运行手动获取 cookies：
   ```bash
   python3 get_cookies_now.py
   ```
2. 按提示手动完成验证
3. Cookies 会保存到 `eleduck_cookies.json`
4. 爬虫会自动加载这些 cookies

#### 情况 C: 没有验证
如果 HTML 看起来正常，没有 Cloudflare 特征：

**解决方案：** 可能是误检测
- 检查页面是否正常加载
- 可能需要调整检测逻辑

## 解决方案

### 方案 1: 等待更长时间（已实现）

代码已更新为：
- 页面加载后等待 3 秒
- 动态搜索 sitekey 最多 10 秒
- 每秒重试一次

**测试：** 重新运行测试看是否能找到 sitekey

### 方案 2: 使用 Cookies 方式（推荐备用）

如果自动验证失败，使用手动 cookies：

```bash
# 1. 运行 cookies 获取工具
python3 get_cookies_now.py

# 2. 浏览器会打开，手动完成验证

# 3. Cookies 自动保存到 eleduck_cookies.json

# 4. 重新运行爬虫（会自动加载 cookies）
python3 tests/scraper/test_scheduled_tasks.py eleduck
```

**优点：**
- 100% 成功率
- Cookies 通常有效 24-48 小时
- 不需要 CapSolver 余额

**缺点：**
- 需要手动操作一次
- Cookies 过期后需要重新获取

### 方案 3: 尝试不同的 CapSolver 任务类型

如果是旧版验证，可以尝试：

编辑 `eleduck_playwright.py`，找到 CapSolver 调用部分，改为：

```python
solution = capsolver.solve({
    "type": "AntiCloudflareTask",  # 改为通用 Cloudflare 任务
    "websiteURL": page_url,
    "websiteKey": sitekey,  # 如果有的话
})
```

### 方案 4: 使用代理

Cloudflare 对某些 IP 更严格：

```python
scraper = EleduckPlaywrightScraper(
    proxy_url="http://your-proxy:port",
    headless=True
)
```

## 测试命令总结

```bash
# 快速测试（生成调试文件）
./quick_test_cloudflare.sh

# 完整测试（包含数据库保存）
python3 tests/scraper/test_scheduled_tasks.py eleduck

# 手动获取 cookies（备用方案）
python3 get_cookies_now.py

# 检查 CapSolver 余额
# 访问: https://dashboard.capsolver.com/
```

## 预期结果

### 成功的日志应该是：
```
✅ CapSolver enabled with API key: CAP-A87BB74D8C01...
🔍 Detected Cloudflare challenge, calling CapSolver...
⏳ Waiting up to 10s for sitekey to appear...
✅ Found sitekey from iframe (attempt 3): 0x4AAAAAAA...
🚀 Calling CapSolver API...
✅ Got solution token: eyJ0eXAiOiJKV1QiLCJhbGc...
✅ Cloudflare challenge solved successfully!
✅ No Cloudflare challenge detected, proceeding...
```

### 如果失败：
```
⚠️  Cloudflare challenge detected
⏳ Waiting up to 10s for sitekey to appear...
⚠️  No sitekey found after 10s
❌ Could not find Cloudflare Turnstile sitekey
💡 Possible reasons:
💡   1. Old-style Cloudflare challenge (not Turnstile)
💡   2. Challenge loads very slowly
💡   3. Different challenge type
💡 Fallback solution: Run 'python3 get_cookies_now.py' to manually solve
💾 Saved page HTML to cloudflare_page_debug.html
📸 Saved screenshot to cloudflare_page_debug.png
```

## 需要帮助？

1. **查看调试文件：** `cloudflare_page_debug.html` 和 `.png`
2. **检查 CapSolver 余额：** https://dashboard.capsolver.com/
3. **使用 cookies 备用方案：** `python3 get_cookies_now.py`
4. **查看完整日志：** 运行测试时的控制台输出

## 代码改进

已添加的功能：
- ✅ 动态等待 sitekey（最多10秒）
- ✅ 自动保存调试文件（HTML + 截图）
- ✅ 更详细的错误提示
- ✅ 自动检测旧版验证
- ✅ 页面刷新重试机制

下一步可能的改进：
- 尝试不同的 CapSolver 任务类型
- 添加代理支持
- 实现 cookies 自动刷新
- 添加更多验证类型检测

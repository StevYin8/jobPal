# CapSolver 集成指南 - 解决电鸭 Cloudflare 验证

## 问题描述
电鸭网站使用 Cloudflare 保护，需要真人验证才能访问。这导致 Playwright 爬虫无法正常工作。

## 解决方案：CapSolver

CapSolver 是一个自动验证码解决服务，支持 Cloudflare Turnstile 验证。

### 步骤 1: 注册 CapSolver 账号

1. 访问 https://www.capsolver.com/
2. 注册账号并充值（最低 $1 起）
3. 获取 API Key（在 Dashboard 中）

### 步骤 2: 安装依赖

```bash
cd JobPal-backend
pip install capsolver-python
```

### 步骤 3: 配置环境变量

在 `.env` 文件中添加：

```bash
# CapSolver API Key
CAPSOLVER_API_KEY=CAP-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

### 步骤 4: 使用方法

#### 方法 A: 使用 CapSolver 浏览器扩展（推荐，最简单）

1. 安装 CapSolver 浏览器扩展：
   - Chrome: https://chrome.google.com/webstore/detail/capsolver/
   - Firefox: https://addons.mozilla.org/firefox/addon/capsolver/

2. 在扩展中配置你的 API Key

3. 运行爬虫时使用非 headless 模式：
   ```python
   scraper = EleduckPlaywrightScraper(headless=False)
   ```

4. CapSolver 扩展会自动检测并解决 Cloudflare 验证

#### 方法 B: 使用 CapSolver Python SDK（编程方式）

我已经创建了一个集成脚本，运行：

```bash
python3 JobPal-backend/eleduck_with_capsolver.py
```

这个脚本会：
1. 使用 Playwright 打开电鸭网站
2. 检测 Cloudflare 验证
3. 调用 CapSolver API 自动解决
4. 保存 cookies 供后续使用

### 步骤 5: 测试

```bash
# 测试电鸭爬虫（使用 CapSolver）
cd JobPal-backend
python3 tests/scraper/test_eleduck_playwright.py
```

## 价格

CapSolver 按次收费：
- Cloudflare Turnstile: $0.0005 - $0.002 per solve
- 充值 $1 可以解决 500-2000 次验证

## 替代方案

如果不想使用 CapSolver，还有以下选择：

### 1. 手动获取 Cookies（免费）

运行我提供的脚本：
```bash
python3 JobPal-backend/get_cookies_now.py
```

这会打开浏览器，你手动完成验证后，脚本会保存 cookies。

### 2. 使用代理 + Stealth 模式

某些代理服务提供已经通过验证的 IP。

### 3. 使用 undetected-chromedriver

这是一个绕过检测的 Chrome 驱动，但成功率不如 CapSolver。

## 常见问题

### Q: CapSolver 解决验证需要多久？
A: 通常 5-30 秒

### Q: 解决失败怎么办？
A: CapSolver 有重试机制，如果多次失败会退款

### Q: 可以用于生产环境吗？
A: 可以，但建议：
  1. 设置合理的速率限制
  2. 缓存 cookies 减少验证次数
  3. 监控 API 使用量

## 技术支持

- CapSolver 文档: https://docs.capsolver.com/
- CapSolver Discord: https://discord.gg/capsolver

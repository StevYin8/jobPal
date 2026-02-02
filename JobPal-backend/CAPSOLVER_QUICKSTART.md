# CapSolver 快速开始 - 5分钟解决电鸭验证问题

## 问题
电鸭网站有 Cloudflare 真人验证，导致爬虫失败：
```
❌ Failed to load job posts: Timeout 60000ms exceeded.
💡 Cloudflare 验证失败！
```

## 解决方案：CapSolver（推荐）

CapSolver 是一个自动验证码解决服务，可以自动通过 Cloudflare 验证。

### 🚀 快速开始（3步）

#### 步骤 1: 注册并获取 API Key

1. 访问 https://www.capsolver.com/
2. 注册账号
3. 充值（最低 $1，可解决 500-2000 次验证）
4. 在 Dashboard 复制你的 API Key（格式：`CAP-xxxxxxxx...`）

#### 步骤 2: 安装依赖

```bash
cd JobPal-backend
pip3 install capsolver-python
```

#### 步骤 3: 配置 API Key

编辑 `.env` 文件，添加：

```bash
CAPSOLVER_API_KEY=CAP-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

### ✅ 测试

运行测试脚本：

```bash
python3 JobPal-backend/eleduck_capsolver_integration.py
```

你会看到：
1. 浏览器打开电鸭网站
2. 检测到 Cloudflare 验证
3. 自动调用 CapSolver API 解决
4. 成功抓取职位列表

### 💰 价格

- Cloudflare Turnstile: $0.0005 - $0.002 per solve
- $1 可以解决 500-2000 次验证
- 失败会自动退款

### 🔧 集成到现有爬虫

我已经创建了集成脚本 `eleduck_capsolver_integration.py`，你可以：

1. **直接使用**：
   ```bash
   python3 eleduck_capsolver_integration.py
   ```

2. **集成到现有代码**：
   参考 `eleduck_capsolver_integration.py` 中的 `_solve_cloudflare_with_capsolver()` 方法

### 📝 工作原理

```python
# 1. 检测 Cloudflare 验证
if await self._detect_cloudflare_challenge(page):
    # 2. 提取 sitekey
    sitekey = "0x4AAAAAAA..."
    
    # 3. 调用 CapSolver API
    solution = capsolver.solve({
        "type": "AntiTurnstileTaskProxyLess",
        "websiteURL": page_url,
        "websiteKey": sitekey,
    })
    
    # 4. 注入 token 到页面
    token = solution['token']
    await page.evaluate(f"document.querySelector('[name=\"cf-turnstile-response\"]').value = '{token}'")
    
    # 5. 提交表单
    await page.evaluate("document.querySelector('form').submit()")
```

### 🎯 替代方案

如果不想使用 CapSolver，还有以下选择：

#### 方案 A: 手动获取 Cookies（免费）

```bash
python3 JobPal-backend/get_cookies_now.py
```

这会打开浏览器，你手动完成验证后，脚本会保存 cookies 供后续使用。

**优点**：免费  
**缺点**：需要手动操作，cookies 会过期

#### 方案 B: 使用 CapSolver 浏览器扩展

1. 安装 CapSolver Chrome 扩展
2. 配置 API Key
3. 运行爬虫（非 headless 模式）
4. 扩展会自动解决验证

**优点**：简单，无需编程  
**缺点**：需要可见浏览器

#### 方案 C: 使用代理服务

某些代理服务提供已通过验证的 IP。

**优点**：无需验证码服务  
**缺点**：代理费用可能更高

### ❓ 常见问题

**Q: 解决验证需要多久？**  
A: 通常 5-30 秒

**Q: 解决失败怎么办？**  
A: CapSolver 有重试机制，多次失败会自动退款

**Q: 可以用于生产环境吗？**  
A: 可以，但建议：
- 设置合理的速率限制
- 缓存 cookies 减少验证次数
- 监控 API 使用量

**Q: 如何查看使用量？**  
A: 登录 CapSolver Dashboard 查看

### 📚 更多资源

- CapSolver 文档: https://docs.capsolver.com/
- CapSolver Discord: https://discord.gg/capsolver
- Cloudflare Turnstile 文档: https://developers.cloudflare.com/turnstile/

### 🆘 需要帮助？

如果遇到问题：
1. 检查 API Key 是否正确
2. 检查账户余额是否充足
3. 查看日志输出
4. 联系 CapSolver 支持

---

**提示**：首次使用建议用非 headless 模式（`headless=False`），方便观察验证过程。

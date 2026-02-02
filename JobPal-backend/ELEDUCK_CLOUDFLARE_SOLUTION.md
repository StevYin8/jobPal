# 电鸭 Cloudflare 验证解决方案

## 问题描述

电鸭网站（eleduck.com）使用 Cloudflare 保护，访问时需要通过真人验证：

```
请等待下验证完成
[Cloudflare 验证框]
```

这导致 Playwright 爬虫无法正常工作：

```
2026-02-02 15:45:01.641 | ERROR | Timeout 60000ms exceeded.
💡 Cloudflare 验证失败！
```

## 解决方案对比

| 方案 | 成本 | 难度 | 自动化程度 | 推荐度 |
|------|------|------|-----------|--------|
| **CapSolver API** | $1/500-2000次 | ⭐ | 100% | ⭐⭐⭐⭐⭐ |
| CapSolver 扩展 | $1/500-2000次 | ⭐ | 90% | ⭐⭐⭐⭐ |
| 手动获取 Cookies | 免费 | ⭐⭐ | 50% | ⭐⭐⭐ |
| 代理服务 | $5-50/月 | ⭐⭐⭐ | 80% | ⭐⭐ |
| Undetected ChromeDriver | 免费 | ⭐⭐⭐⭐ | 30% | ⭐ |

## 推荐方案：CapSolver API

### 为什么选择 CapSolver？

1. **完全自动化**：无需人工干预
2. **成功率高**：95%+ 成功率
3. **价格合理**：$1 可解决 500-2000 次
4. **易于集成**：几行代码即可
5. **失败退款**：解决失败自动退款

### 快速开始

#### 1. 注册并获取 API Key

访问 https://www.capsolver.com/
- 注册账号
- 充值 $1（推荐 $5-10）
- 复制 API Key

#### 2. 安装依赖

```bash
cd JobPal-backend
pip3 install capsolver-python
```

#### 3. 配置环境变量

编辑 `.env` 文件：

```bash
CAPSOLVER_API_KEY=CAP-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

#### 4. 测试

```bash
python3 eleduck_capsolver_integration.py
```

### 集成到现有代码

我已经创建了完整的集成示例：`eleduck_capsolver_integration.py`

核心代码：

```python
import capsolver

# 配置 API Key
capsolver.api_key = os.getenv("CAPSOLVER_API_KEY")

# 检测 Cloudflare 验证
if await self._detect_cloudflare_challenge(page):
    # 提取 sitekey
    sitekey = await self._extract_sitekey(page)
    
    # 调用 CapSolver
    solution = capsolver.solve({
        "type": "AntiTurnstileTaskProxyLess",
        "websiteURL": page.url,
        "websiteKey": sitekey,
    })
    
    # 注入 token
    token = solution['token']
    await page.evaluate(f"""
        document.querySelector('[name="cf-turnstile-response"]').value = '{token}';
        document.querySelector('form').submit();
    """)
    
    # 等待跳转
    await page.wait_for_load_state('networkidle')
    
    # 保存 cookies 供后续使用
    await self._save_cookies()
```

### 工作流程

```
1. 访问电鸭网站
   ↓
2. 检测到 Cloudflare 验证
   ↓
3. 提取 sitekey
   ↓
4. 调用 CapSolver API
   ↓ (5-30秒)
5. 获取 token
   ↓
6. 注入 token 并提交
   ↓
7. 验证通过，保存 cookies
   ↓
8. 后续请求使用 cookies（无需再次验证）
```

### 成本估算

假设每天抓取 3 次，每次需要验证：

- 每月验证次数：3 × 30 = 90 次
- 每次成本：$0.001（平均）
- 每月成本：90 × $0.001 = $0.09
- **每年成本：约 $1**

实际成本会更低，因为：
1. Cookies 可以复用（通常有效期 1-7 天）
2. 不是每次都需要验证
3. 失败会退款

## 替代方案

### 方案 A: 手动获取 Cookies（免费）

适合：偶尔使用、预算有限

```bash
python3 get_cookies_now.py
```

**优点**：
- 完全免费
- 简单直接

**缺点**：
- 需要手动操作
- Cookies 会过期（1-7天）
- 不适合频繁使用

### 方案 B: CapSolver 浏览器扩展

适合：需要可见浏览器、不想写代码

1. 安装 Chrome 扩展
2. 配置 API Key
3. 运行爬虫（`headless=False`）

**优点**：
- 无需编程
- 自动解决

**缺点**：
- 需要可见浏览器
- 不适合服务器部署

### 方案 C: 使用代理服务

适合：需要大量抓取、预算充足

某些代理服务提供已通过验证的 IP。

**优点**：
- 无需验证码服务
- 可能更稳定

**缺点**：
- 费用较高（$5-50/月）
- 需要找到可靠的代理

### 方案 D: Undetected ChromeDriver

适合：技术能力强、愿意折腾

使用绕过检测的 Chrome 驱动。

**优点**：
- 免费
- 可能绕过验证

**缺点**：
- 成功率低（<30%）
- 需要频繁更新
- 不稳定

## 最佳实践

### 1. 缓存 Cookies

```python
# 首次访问：使用 CapSolver 解决验证
# 保存 cookies
await self._save_cookies()

# 后续访问：加载 cookies
await self._load_cookies()
# 如果 cookies 有效，无需再次验证
```

### 2. 设置速率限制

```python
# 避免触发更严格的验证
await asyncio.sleep(3)  # 每次请求间隔 3 秒
```

### 3. 监控使用量

定期检查 CapSolver Dashboard：
- 查看使用量
- 检查成功率
- 及时充值

### 4. 错误处理

```python
try:
    solution = capsolver.solve(...)
except Exception as e:
    logger.error(f"CapSolver failed: {e}")
    # 回退到手动 cookies 或其他方案
```

### 5. 生产环境配置

```python
# 使用环境变量
CAPSOLVER_API_KEY = os.getenv("CAPSOLVER_API_KEY")

# 设置超时
solution = capsolver.solve({
    ...
    "timeout": 60,  # 60 秒超时
})

# 记录日志
logger.info(f"CapSolver cost: ${cost}")
```

## 常见问题

### Q: 为什么选择 CapSolver 而不是 2Captcha？

A: 
- CapSolver 专注于 Cloudflare Turnstile
- 成功率更高（95% vs 80%）
- 速度更快（5-30秒 vs 30-60秒）
- 价格相近

### Q: 解决失败怎么办？

A:
1. 检查 API Key 是否正确
2. 检查账户余额
3. 查看错误日志
4. CapSolver 会自动重试
5. 多次失败会退款

### Q: Cookies 多久过期？

A: 通常 1-7 天，取决于：
- 访问频率
- IP 地址变化
- Cloudflare 策略

### Q: 可以在服务器上使用吗？

A: 可以，但建议：
- 使用 headless 模式
- 配置好环境（Chrome/Chromium）
- 设置合理的超时

### Q: 如何降低成本？

A:
1. 缓存 cookies（最重要）
2. 减少访问频率
3. 使用代理轮换
4. 批量处理请求

## 文件说明

| 文件 | 说明 |
|------|------|
| `CAPSOLVER_QUICKSTART.md` | 快速开始指南 |
| `CAPSOLVER_SETUP.md` | 详细设置说明 |
| `eleduck_capsolver_integration.py` | 完整集成示例 |
| `setup_capsolver.sh` | 自动安装脚本 |
| `get_cookies_now.py` | 手动获取 cookies |

## 总结

**推荐使用 CapSolver API**，因为：

✅ 完全自动化  
✅ 成功率高  
✅ 价格合理（$1/年）  
✅ 易于集成  
✅ 适合生产环境  

如果预算有限，可以先用手动 cookies 方案，但长期来看 CapSolver 更省时省力。

---

**需要帮助？** 查看 `CAPSOLVER_QUICKSTART.md` 或联系技术支持。

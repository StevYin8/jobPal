# 快速修复 - Eleduck Cloudflare 问题

## 问题诊断

根据错误日志，有两个问题：

1. **提取到错误的 sitekey**：`rc-menu-uuid-38099-1-home` 不是 Cloudflare Turnstile 的 sitekey
2. **CapSolver API 调用失败**：`module 'capsolver_python' has no attribute 'solve'`

**根本原因**：Cloudflare 检测到 Playwright 自动化工具，**没有加载 Turnstile widget**，所以找不到真正的 sitekey。

## 解决方案

### 方案 1：清除 Python 缓存并重新运行（推荐）

```bash
# 1. 清除 Python 缓存
find JobPal-backend -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
find JobPal-backend -name "*.pyc" -delete 2>/dev/null || true

# 2. 重新运行测试
cd JobPal-backend
python3 tests/scraper/test_scheduled_tasks.py eleduck
```

**说明**：
- 代码已经更新为在非 headless 模式下等待 Cloudflare 自动通过
- 不再调用 CapSolver（因为 Cloudflare 会自动通过）
- Chrome 浏览器会可见打开，等待 5-15 秒后 Cloudflare 自动验证通过

### 方案 2：手动获取 Cookies（备用）

如果方案 1 仍然失败，使用 cookies 方法：

```bash
cd JobPal-backend
python3 get_cookies_now.py
```

然后重新运行测试。

## 预期结果

运行测试后，你应该看到：

```
✅ CapSolver enabled with API key: CAP-A87BB74D8C0...
📡 Step 1: Visiting homepage...
📡 Step 2: Visiting jobs page (attempt 1/3)...
⏳ Non-headless mode: waiting for Cloudflare to auto-solve...
💡 Cloudflare should pass automatically in 5-15 seconds
⏳ Still waiting... (10s remaining)
⏳ Still waiting... (5s remaining)
✅ Cloudflare auto-solved!
✅ No Cloudflare challenge detected, proceeding...
Found 20 posts on page 1
```

## 技术说明

### 为什么非 headless 模式有效？

1. **Headless 模式**：Cloudflare 检测到自动化 → 不加载 Turnstile widget → 无法提取 sitekey → CapSolver 无法工作
2. **非 Headless 模式**：Cloudflare 看到真实浏览器 → 自动通过验证（5-15秒）→ 无需 CapSolver

### 代码更新说明

最新代码（`eleduck_playwright.py` 第 817-830 行）：

```python
if not self.headless:
    # 非 headless 模式：Cloudflare 通常会自动通过
    logger.info("⏳ Non-headless mode: waiting for Cloudflare to auto-solve...")
    logger.info("💡 Cloudflare should pass automatically in 5-15 seconds")
    
    # 等待 15 秒让 Cloudflare 自动通过
    for i in range(15, 0, -5):
        await asyncio.sleep(5)
        
        # 检查是否通过
        is_cloudflare = await self._detect_cloudflare_challenge(page_obj)
        if not is_cloudflare:
            logger.info("✅ Cloudflare auto-solved!")
            break
```

## 如果还是失败

如果清除缓存后还是看到调用 CapSolver 的日志，请：

1. 确认 Python 环境：
```bash
which python3
python3 --version
```

2. 重启 PyCharm 并重新运行

3. 或者直接在终端运行（不通过 PyCharm）：
```bash
cd /Users/stev/PyCharmMiscProject
source .venv/bin/activate
cd ~/path/to/JobPal/JobPal-backend
python3 tests/scraper/test_scheduled_tasks.py eleduck
```

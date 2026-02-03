# Cloudflare Turnstile iframe 加载问题

## 问题诊断

从日志看到关键信息：
```
Found 0 iframes on page:
```

**问题**：Turnstile widget 的 iframe 在代码检测时还没有加载！

## 原因分析

Cloudflare Turnstile 的加载过程：
1. **页面加载** (0-2秒)
2. **Cloudflare 脚本执行** (2-5秒)
3. **Turnstile widget 初始化** (5-10秒)
4. **iframe 创建并加载** (10-15秒)
5. **sitekey 可提取** (15-20秒)

之前的代码只等待了 5 秒就开始查找 sitekey，这时 iframe 可能还没有创建！

## 解决方案

### 修改 1：等待 iframe 出现

```python
# 等待 Turnstile iframe 出现（最多等待 30 秒）
try:
    logger.info("⏳ Waiting for Turnstile iframe to appear...")
    await page.wait_for_selector('iframe[src*="challenges.cloudflare.com"]', timeout=30000)
    logger.info("✅ Turnstile iframe detected!")
    # 额外等待 3 秒确保 iframe 完全加载
    await asyncio.sleep(3)
except Exception as e:
    logger.warning(f"⚠️  Timeout waiting for Turnstile iframe: {e}")
```

### 修改 2：增加调试信息

在 `_wait_for_sitekey` 方法中，每 5 秒打印 iframe 数量：
```python
iframe_count = await page.locator('iframe').count()
if attempt == 0 or attempt % 5 == 0:
    logger.info(f"🔍 Attempt {attempt + 1}/{max_wait}: Found {iframe_count} iframes on page")
```

## 调试工具

运行这个脚本来观察 iframe 何时加载：

```bash
cd JobPal-backend
python3 debug_cloudflare_timing.py
```

这个脚本会：
1. 打开浏览器（可见）
2. 访问电鸭招聘页
3. 每秒检查 iframe 数量
4. 记录 iframe 和 sitekey 出现的时间
5. 给出等待时间建议

**预期输出**：
```
[0s] iframes: 0, CF iframes: 0
[5s] iframes: 0, CF iframes: 0
[10s] iframes: 2, CF iframes: 1, sitekey: (loading...)
   ⭐ Cloudflare iframe 首次出现在第 10 秒!
[12s] iframes: 2, CF iframes: 1, sitekey: 0x4AAAAAAA...
   ⭐ Sitekey 首次出现在第 12 秒!

总结:
✅ Cloudflare iframe 出现时间: 第 10 秒
✅ Sitekey 可提取时间: 第 12 秒
⏱️  从 iframe 出现到 sitekey 可提取: 2 秒

💡 建议:
   - 在调用 CapSolver 前，至少等待 13 秒
   - 或者使用 wait_for_selector 等待 iframe 出现，然后再等待 2 秒
```

## 现在测试

```bash
cd JobPal-backend
python3 tests/scraper/test_scheduled_tasks.py eleduck
```

**预期日志**：
```
⚠️  Cloudflare challenge detected (attempt 1/3)
🔑 CapSolver is enabled, attempting automatic solve...
🔍 Detected Cloudflare challenge, calling CapSolver...
⏳ Waiting for Turnstile widget to fully load...
⏳ Waiting for Turnstile iframe to appear...
✅ Turnstile iframe detected!
⏳ Waiting up to 15s for sitekey to appear...
🔍 Attempt 1/15: Found 2 iframes on page
✅ Found sitekey from iframe URL (attempt 1): 0x4AAAAAAA...
📝 Found sitekey: 0x4AAAAAAA...
🚀 Calling CapSolver API...
📝 Task created: abc123...
⏳ Waiting for CapSolver to solve... (0s)
✅ Got solution token: 0.abc123...
✅ Cloudflare challenge solved successfully!
✅ CapSolver successfully solved the challenge!
```

## 为什么之前找不到 iframe？

1. **检测太早**：页面刚加载完就开始查找，iframe 还没创建
2. **等待不够**：只等待了 5 秒，但 iframe 可能需要 10-15 秒才出现
3. **没有主动等待**：没有使用 `wait_for_selector` 等待 iframe 出现

## 新的等待策略

1. **主动等待 iframe**：使用 `wait_for_selector` 等待最多 30 秒
2. **确认加载完成**：iframe 出现后再等待 3 秒
3. **重试机制**：如果还是找不到，在 `_wait_for_sitekey` 中重试 15 次

总等待时间：最多 30 + 3 + 15 = 48 秒

这应该足够让 Turnstile 完全加载了！

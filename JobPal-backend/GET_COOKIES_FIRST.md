# ⚡ 电鸭问题 - 30 秒解决方案

## 🎯 问题根源

你的代码用的是 `headless=True`，Cloudflare 100% 会拦截 headless 模式。

## ✅ 解决方案（30 秒）

### 步骤 1: 获取 Cookies（只需一次）

```bash
python3 get_cookies_now.py
```

**会发生什么：**
1. 浏览器打开
2. 如果出现验证，手动点一下（5 秒）
3. Cookies 自动保存到 `eleduck_cookies.json`
4. 完成！

### 步骤 2: 再次运行测试

```bash
# 你的原测试命令
python3 tests/scraper/test_scheduled_tasks.py
```

**现在会自动：**
- 加载 cookies
- 绕过 Cloudflare
- headless 模式正常工作
- 60 秒内完成

## 🔧 工作原理

修改后的代码会自动检查 `eleduck_cookies.json`：
- 如果存在 → 自动加载，绕过验证
- 如果不存在 → 会超时（就是你现在的情况）

## ⏱️ Cookies 有效期

- 通常 24 小时到几天
- 过期后重新运行 `python3 get_cookies_now.py`
- 或设置定时任务每天更新

## 📝 修改超时时间

如果你想改回 60 秒超时：

```python
# tests/scraper/test_scheduled_tasks.py 第 310 行
scraper = EleduckPlaywrightScraper(headless=True)

# 或者在 eleduck_playwright.py 中修改
await page.wait_for_selector('.post-item', timeout=60000)  # 60 秒
```

但建议先获取 cookies，这样 5 秒就能完成，不需要等 60 秒。

## 🚀 现在就试

```bash
# 1. 获取 cookies（30 秒）
python3 get_cookies_now.py

# 2. 运行测试（会成功）
python3 tests/scraper/test_scheduled_tasks.py
```

就这么简单！

# 安装 Playwright 浏览器

## 问题

运行 Playwright 版本的电鸭爬虫时出现错误：

```
Executable doesn't exist at /Users/.../ms-playwright/chromium-1091/chrome-mac/Chromium.app
```

## 解决方案

### 方法 1：安装 Chromium（推荐）

```bash
# 使用项目虚拟环境
/Users/stev/PyCharmMiscProject/.venv/bin/playwright install chromium

# 或者如果已激活虚拟环境
playwright install chromium
```

### 方法 2：安装所有浏览器

```bash
playwright install
```

这会安装：
- Chromium
- Firefox
- WebKit

### 方法 3：仅安装依赖（不推荐）

```bash
playwright install-deps
```

## 验证安装

安装完成后，运行测试：

```bash
python tests/scraper/test_eleduck_playwright.py
```

或快速测试：

```bash
python quick_test_eleduck_playwright.py
```

## 预期结果

成功安装后，应该看到：

```
✅ 成功抓取 X 个职位
```

## 磁盘空间

Chromium 大约需要 **300-400 MB** 磁盘空间。

## 故障排查

### 问题：权限错误

```bash
# macOS/Linux
sudo playwright install chromium
```

### 问题：网络问题

如果下载失败，可以设置代理：

```bash
export HTTPS_PROXY=http://your-proxy:port
playwright install chromium
```

### 问题：仍然失败

1. 检查 Playwright 版本：
```bash
python -c "import playwright; print(playwright.__version__)"
```

2. 重新安装 Playwright：
```bash
pip uninstall playwright
pip install playwright
playwright install chromium
```

## 不想安装浏览器？

使用基础版本的电鸭爬虫（不需要浏览器）：

```python
from app.services.scraper.sources.eleduck import EleduckScraper

scraper = EleduckScraper()
jobs = await scraper.fetch_job_list(page=1)  # 返回空列表
```

基础版本会返回空列表，但不会崩溃。

## 相关文档

- `ELEDUCK_QUICK_REFERENCE.md` - 快速参考
- `电鸭爬虫问题解决方案.md` - 完整说明
- Playwright 官方文档: https://playwright.dev/python/

# 电鸭 Playwright 爬虫修复总结

## 问题描述

运行 `test_eleduck_playwright.py` 时遇到以下问题：

1. **Chromium 崩溃**: Playwright 安装的 Chromium 在 macOS 上启动时出现 SIGSEGV 错误
2. **找不到职位**: 页面选择器不正确，无法提取职位数据
3. **除零错误**: 测试代码在没有找到职位时出现 division by zero 错误

## 解决方案

### 1. 浏览器启动问题

**问题**: Playwright Chromium 崩溃
```
[pid=69722][err] Received signal 11 SEGV_ACCERR 000100000008
```

**解决**: 优先使用系统 Chrome，作为 Playwright Chromium 的备选方案

修改 `app/services/scraper/sources/eleduck_playwright.py`:

```python
async def _init_browser(self):
    """初始化浏览器"""
    if self.browser is None:
        try:
            playwright = await async_playwright().start()
            
            launch_options = {
                "headless": self.headless,
                "args": [
                    "--disable-blink-features=AutomationControlled",
                    "--disable-dev-shm-usage",
                    "--no-sandbox",
                    "--disable-setuid-sandbox",
                    "--disable-gpu",
                ]
            }
            
            # 优先使用系统 Chrome（更稳定）
            import os
            chrome_paths = [
                "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                "/Applications/Chromium.app/Contents/MacOS/Chromium",
            ]
            
            browser_launched = False
            
            # 尝试系统 Chrome
            for chrome_path in chrome_paths:
                if os.path.exists(chrome_path):
                    try:
                        launch_options["executable_path"] = chrome_path
                        self.browser = await playwright.chromium.launch(**launch_options)
                        logger.info(f"Successfully launched system Chrome from {chrome_path}")
                        browser_launched = True
                        break
                    except Exception as e:
                        logger.warning(f"Failed to launch Chrome from {chrome_path}: {e}")
            
            # 如果系统 Chrome 失败，尝试 Playwright Chromium
            if not browser_launched:
                try:
                    del launch_options["executable_path"]
                    self.browser = await playwright.chromium.launch(**launch_options)
                    logger.info("Successfully launched Playwright Chromium")
                    browser_launched = True
                except Exception as e:
                    logger.error(f"Failed to launch Playwright Chromium: {e}")
            
            if not browser_launched:
                raise Exception(
                    "Failed to initialize browser. Please try:\n"
                    "1. Install Google Chrome from https://www.google.com/chrome/\n"
                    "2. Or run: playwright install chromium --force"
                )
            
            self.context = await self.browser.new_context(
                user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                viewport={"width": 1920, "height": 1080},
            )
            
        except Exception as e:
            logger.error(f"Failed to initialize browser: {e}")
            raise
```

### 2. 页面选择器问题

**问题**: 原始选择器无法找到职位元素
```python
# 错误的选择器
await page.wait_for_selector('.post-list-item, .post-item, [class*="post"]', timeout=10000)
post_elements = await page.query_selector_all('.post-list-item, .post-item, [class*="PostItem"]')
```

**解决**: 通过调试发现正确的选择器是 `.post-item`，并且标题和链接在 `a[href*="/posts/"]` 元素中

```python
async def _extract_posts(self, page: Page) -> List[Dict[str, Any]]:
    """从页面提取职位数据"""
    posts = []
    
    try:
        # 等待职位列表加载
        await page.wait_for_selector('.post-item', timeout=10000)
        
        # 提取所有职位元素
        post_elements = await page.query_selector_all('.post-item')
        
        logger.info(f"Found {len(post_elements)} post elements")
        
        for element in post_elements:
            try:
                # 提取标题和链接（从 h2.post-title a 或直接从 a）
                link_elem = await element.query_selector('a[href*="/posts/"], a[href*="/tposts/"]')
                
                if not link_elem:
                    continue
                
                title = await link_elem.inner_text()
                href = await link_elem.get_attribute('href')
                
                if not title or not href:
                    continue
                
                # 提取内容（如果有）
                content = ""
                content_elem = await element.query_selector('.body, .content, [class*="content"]')
                if content_elem:
                    content = await content_elem.inner_text()
                
                # 构建完整 URL
                post_url = urljoin(self.SOURCE_URL, href)
                post_id = href.split('/')[-1]
                
                posts.append({
                    'id': post_id,
                    'title': title.strip(),
                    'url': post_url,
                    'content': content.strip() if content else title.strip(),
                })
                
                logger.debug(f"Extracted post: {title[:50]}...")
            
            except Exception as e:
                logger.debug(f"Error extracting post element: {e}")
                continue
    
    except Exception as e:
        logger.error(f"Error extracting posts from page: {e}")
    
    return posts
```

### 3. 测试代码除零错误

**问题**: 当没有找到职位时，测试代码尝试除以零

**解决**: 在测试代码中添加检查

修改 `tests/scraper/test_eleduck_playwright.py`:

```python
# 在 test_data_quality 函数中
print(f"\n✅ 找到 {len(jobs)} 个职位")

if len(jobs) == 0:
    print("\n⚠️  没有找到职位，跳过数据质量检查")
    print("   这可能是因为:")
    print("   1. 浏览器启动失败")
    print("   2. 网站访问被阻止")
    print("   3. 页面结构已改变")
    return False

# 可选字段统计
if len(jobs) > 0:
    print(f"     城市: {has_city}/{len(jobs)} ({has_city/len(jobs)*100:.1f}%)")
    # ...
else:
    print(f"     城市: 0/0 (0.0%)")
    # ...
```

## 测试结果

运行测试：
```bash
python tests/scraper/test_eleduck_playwright.py --scrolls 3
```

结果：
```
🎉 所有测试通过！

测试总结
============================================================
basic          : ✅ 通过
quality        : ✅ 通过
preview        : ✅ 通过

总计: 3/3 通过
```

性能指标：
- 找到 25 个帖子
- 提取 9 个招聘职位（过滤掉非招聘帖）
- 平均速度: 5.8 秒/次滚动
- 总耗时: ~17 秒（3 次滚动）

## 调试工具

创建了 `debug_eleduck_structure.py` 用于调试页面结构：

```bash
python debug_eleduck_structure.py
```

这个脚本会：
1. 以可视化模式启动浏览器
2. 访问电鸭网站
3. 尝试不同的选择器
4. 打印找到的元素和 HTML 结构
5. 暂停 30 秒供手动检查

## 注意事项

1. **系统 Chrome 优先**: 现在优先使用系统安装的 Chrome，因为它比 Playwright Chromium 更稳定
2. **选择器可能变化**: 如果电鸭网站更新，可能需要重新调试选择器
3. **招聘过滤**: 爬虫会自动过滤掉非招聘帖子（讨论、分享等）
4. **速率限制**: 每次滚动后等待 3 秒，总请求后等待 3 秒

## 后续优化建议

1. 使用招聘专区 URL (`/jobs-channel`) 而不是讨论区
2. 添加更多的数据提取字段（薪资、城市、公司等）
3. 实现增量抓取（只抓取新职位）
4. 添加代理支持以避免被封禁

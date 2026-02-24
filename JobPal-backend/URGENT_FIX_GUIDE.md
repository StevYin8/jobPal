# 爬虫卡死问题紧急修复指南

## 问题根源

从日志分析，系统卡死的核心原因是：

1. **Playwright浏览器超时但未清理** - 每个爬虫等待180秒超时，但超时后浏览器进程未正确关闭
2. **拼多多爬虫运行27小时** - 从06:16到次日09:32，一直卡在浏览器初始化
3. **累积的僵尸进程** - 11个爬虫串行执行，每个都可能留下僵尸进程，最终CPU 100%

## 立即生效的解决方案

### 方案1: 临时禁用问题爬虫（最快）

修改 `app/services/scheduler.py` 第509行附近：

```python
# 修改前
ENABLED_COMPANIES = [
    "alibaba", "tencent", "bytedance", "meituan", "baidu",
    "pinduoduo", "didi", "kuaishou", "xiaomi", "bilibili", "xiaohongshu",
]

# 修改后 - 只保留稳定的爬虫
ENABLED_COMPANIES = [
    # "alibaba",     # 暂时禁用
    # "tencent",     # 暂时禁用
    # "bytedance",   # 暂时禁用
    # "meituan",     # 暂时禁用
    # "baidu",       # 暂时禁用
    # "pinduoduo",   # 暂时禁用 - 主要问题源
    # "didi",        # 暂时禁用
    # "kuaishou",    # 暂时禁用
    # "xiaomi",      # 暂时禁用
    # "bilibili",    # 暂时禁用
    # "xiaohongshu", # 暂时禁用
]
```

这样只运行Eleduck和GuoPin，它们相对稳定。

### 方案2: 减少浏览器初始化超时（推荐）

修改各爬虫文件中的超时时间：

#### 2.1 修改 `app/services/scraper/sources/guopin.py`

找到第108行附近的 `_init_browser` 方法，添加超时控制：

```python
async def _init_browser(self):
    if self._browser is not None:
        return

    try:
        from playwright.async_api import async_playwright

        # 添加超时控制
        self._playwright = await asyncio.wait_for(
            async_playwright().start(),
            timeout=30  # 30秒超时
        )

        # ... 其余代码保持不变
```

#### 2.2 修改 `app/services/scraper/sources/eleduck_playwright.py`

找到第725行附近的 `_init_playwright_browser` 方法，添加超时：

```python
async def _init_playwright_browser(self):
    """使用 Playwright Chromium 初始化（备用方案）"""
    logger.info("🌐 Initializing Playwright Chromium browser...")
    
    # 添加超时控制
    playwright = await asyncio.wait_for(
        async_playwright().start(),
        timeout=30  # 30秒超时
    )
    
    # ... 其余代码保持不变
```

#### 2.3 修改页面加载超时

在所有爬虫文件中，将 `timeout=15000` 改为 `timeout=5000`：

```bash
# 批量替换
cd JobPal-backend
find app/services/scraper -name "*.py" -exec sed -i '' 's/timeout=15000/timeout=5000/g' {} \;
find app/services/scraper -name "*.py" -exec sed -i '' 's/timeout=180000/timeout=30000/g' {} \;
```

### 方案3: 添加任务级超时（最彻底）

修改 `app/services/scheduler.py` 的 `_run_daily_scrape` 方法，为每个爬虫任务添加超时：

在第256行 Eleduck 爬虫部分：

```python
# 修改前
try:
    from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
    
    eleduck_log = ScrapeLogService.create_log(db, source="eleduck")
    scraper_eleduck = EleduckPlaywrightScraper(proxy_url=self.proxy_url, headless=True)
    
    # ... 爬取逻辑

# 修改后 - 添加10分钟超时
try:
    from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
    
    eleduck_log = ScrapeLogService.create_log(db, source="eleduck")
    scraper_eleduck = EleduckPlaywrightScraper(proxy_url=self.proxy_url, headless=True)
    
    # 包装爬取逻辑在超时控制中
    async def run_eleduck():
        all_eleduck_jobs = []
        max_eleduck_pages = 10
        
        for page_num in range(1, max_eleduck_pages + 1):
            logger.info(f"Fetching Eleduck page {page_num}/{max_eleduck_pages}")
            
            try:
                page_jobs = await scraper_eleduck.fetch_job_list(
                    page=page_num,
                    fetch_detail=True,
                    check_duplicate=True,
                    save_batch_size=0,
                )
                
                if not page_jobs:
                    logger.info(f"No more new jobs on Eleduck page {page_num}, stopping")
                    break
                
                all_eleduck_jobs.extend(page_jobs)
                await asyncio.sleep(2)
                
            except Exception as e:
                logger.error(f"Error fetching Eleduck page {page_num}: {e}")
                break
        
        saved_count = 0
        if all_eleduck_jobs:
            saved_count = await scraper_eleduck.save_jobs_to_db(all_eleduck_jobs)
        
        return all_eleduck_jobs, saved_count
    
    # 执行，带10分钟超时
    all_eleduck_jobs, saved_count = await asyncio.wait_for(
        run_eleduck(),
        timeout=600  # 10分钟
    )
    
    await scraper_eleduck.close()
    
    # ... 其余代码

except asyncio.TimeoutError:
    logger.error("Eleduck scraper TIMEOUT after 10 minutes")
    results["eleduck"] = {"error": "timeout", "total_found": 0, "saved": 0}
    if eleduck_log:
        ScrapeLogService.update_log(
            db, eleduck_log.id, status="failed", error_message="Timeout after 600s"
        )
    # 强制清理
    try:
        await scraper_eleduck.close()
    except:
        pass
```

对GuoPin和公司爬虫做类似修改。

### 方案4: 添加进程监控和自动清理

创建一个监控脚本 `cleanup_zombie_browsers.sh`：

```bash
#!/bin/bash
# 每5分钟运行一次，清理僵尸浏览器进程

while true; do
    # 查找运行超过30分钟的Chrome/Chromium进程
    ps aux | grep -E 'chrome|chromium' | grep -v grep | awk '{if($10 > 30) print $2}' | xargs -r kill -9
    
    # 查找孤儿Chrome进程（父进程已死）
    for pid in $(pgrep -f 'chrome|chromium'); do
        ppid=$(ps -o ppid= -p $pid 2>/dev/null | tr -d ' ')
        if [ -z "$ppid" ] || ! ps -p $ppid > /dev/null 2>&1; then
            echo "Killing orphan browser process: $pid"
            kill -9 $pid 2>/dev/null
        fi
    done
    
    sleep 300  # 5分钟
done
```

在后台运行：

```bash
chmod +x cleanup_zombie_browsers.sh
nohup ./cleanup_zombie_browsers.sh > /dev/null 2>&1 &
```

## 推荐实施顺序

1. **立即执行** - 方案1：禁用所有公司爬虫，只保留Eleduck和GuoPin
2. **今天完成** - 方案2：减少超时时间
3. **本周完成** - 方案3：添加任务级超时
4. **持续运行** - 方案4：启动监控脚本

## 验证修复

修改后，观察以下指标：

```bash
# 1. 查看爬虫任务执行时间
tail -f /var/log/jobpal/jobpal.log | grep "completed\|failed\|TIMEOUT"

# 2. 监控浏览器进程数量
watch -n 5 'ps aux | grep -E "chrome|chromium" | grep -v grep | wc -l'

# 3. 监控CPU使用率
top -p $(pgrep -f "python.*jobpal" | head -1)

# 4. 查看任务是否在合理时间内完成
# 预期：Eleduck 10分钟，GuoPin 15分钟，总计不超过30分钟
```

## 回滚方案

如果修复后仍有问题：

```bash
# 1. 停止调度器
systemctl stop jobpal

# 2. 杀死所有浏览器进程
pkill -9 chrome
pkill -9 chromium

# 3. 清理日志
echo "" > /var/log/jobpal/jobpal.log

# 4. 重启服务
systemctl start jobpal
```

## 长期优化建议

1. 使用Celery将爬虫任务改为异步队列
2. 每个爬虫独立容器运行，资源隔离
3. 添加Prometheus监控和告警
4. 实施熔断机制，连续失败自动跳过
5. 考虑使用无头浏览器服务（如Browserless）

# 爬虫超时和资源耗尽问题修复方案

## 问题分析

### 1. 核心问题
- **Playwright浏览器超时**: 每个爬虫等待180秒超时，但页面加载失败后没有正确清理
- **串行执行无总体超时**: 11个爬虫串行执行，单个卡死会阻塞整个流程
- **浏览器实例泄漏**: 超时后浏览器进程未正确关闭，累积消耗CPU和内存
- **拼多多爬虫运行27小时**: 从日志看06:16开始到次日09:32重启，期间一直卡死

### 2. 资源消耗路径
```
01:00 Eleduck启动 → 浏览器超时但未清理 → 僵尸进程1
02:19 GuoPin启动 → 浏览器超时但未清理 → 僵尸进程2
02:34 阿里巴巴启动 → 浏览器超时但未清理 → 僵尸进程3
...
06:16 拼多多启动 → 卡死27小时 → CPU 100%
```

## 解决方案

### 方案1: 添加任务级超时控制（推荐）

为每个爬虫任务添加总体超时限制，防止单个任务无限期运行。

```python
import asyncio
from functools import wraps

def with_timeout(timeout_seconds: int):
    """装饰器：为异步函数添加超时控制"""
    def decorator(func):
        @wraps(func)
        async def wrapper(*args, **kwargs):
            try:
                return await asyncio.wait_for(
                    func(*args, **kwargs),
                    timeout=timeout_seconds
                )
            except asyncio.TimeoutError:
                logger.error(f"{func.__name__} exceeded timeout of {timeout_seconds}s")
                raise
        return wrapper
    return decorator
```

### 方案2: 改进浏览器资源管理

确保浏览器实例在任何情况下都能正确关闭。

```python
class BrowserContextManager:
    """浏览器上下文管理器，确保资源正确释放"""
    
    async def __aenter__(self):
        await self._init_browser()
        return self
    
    async def __aexit__(self, exc_type, exc_val, exc_tb):
        await self._force_cleanup()
    
    async def _force_cleanup(self):
        """强制清理所有浏览器资源"""
        try:
            if self.context:
                await self.context.close()
        except:
            pass
        
        try:
            if self.browser:
                await self.browser.close()
        except:
            pass
        
        try:
            if self._playwright:
                await self._playwright.stop()
        except:
            pass
        
        # 强制杀死可能残留的进程
        self._kill_zombie_processes()
```

### 方案3: 并行执行 + 独立超时

将串行改为并行执行，每个任务独立超时，互不影响。

```python
async def _run_daily_scrape_parallel(self):
    """并行执行所有爬虫任务"""
    
    tasks = []
    
    # Eleduck任务（10分钟超时）
    tasks.append(self._run_eleduck_with_timeout(timeout=600))
    
    # GuoPin任务（15分钟超时）
    tasks.append(self._run_guopin_with_timeout(timeout=900))
    
    # 公司爬虫任务（每个5分钟超时）
    for company_id in ENABLED_COMPANIES:
        tasks.append(self._run_company_with_timeout(company_id, timeout=300))
    
    # 并行执行，互不阻塞
    results = await asyncio.gather(*tasks, return_exceptions=True)
    
    return results
```

### 方案4: 减少页面加载超时时间

当前15秒超时太长，建议改为5-8秒。

```python
# 修改前
await page.goto(url, timeout=15000, wait_until="domcontentloaded")

# 修改后
await page.goto(url, timeout=5000, wait_until="domcontentloaded")
```

### 方案5: 添加健康检查和熔断机制

```python
class CircuitBreaker:
    """熔断器：连续失败后自动跳过"""
    
    def __init__(self, failure_threshold=3):
        self.failure_count = 0
        self.failure_threshold = failure_threshold
        self.is_open = False
    
    def record_failure(self):
        self.failure_count += 1
        if self.failure_count >= self.failure_threshold:
            self.is_open = True
            logger.warning(f"Circuit breaker opened after {self.failure_count} failures")
    
    def should_skip(self):
        return self.is_open
```

## 实施优先级

### 立即实施（P0）
1. ✅ 为每个爬虫任务添加总体超时（5-10分钟）
2. ✅ 改进浏览器cleanup逻辑，确保资源释放
3. ✅ 减少页面加载超时时间（15s → 5s）

### 短期实施（P1）
4. ✅ 添加进程监控和强制清理
5. ✅ 实施熔断机制，连续失败自动跳过

### 中期优化（P2）
6. 改为并行执行（需要测试资源消耗）
7. 添加分布式任务队列（Celery/RQ）

## 监控指标

添加以下监控：
- 每个爬虫任务的执行时间
- 浏览器进程数量
- 内存和CPU使用率
- 超时和失败次数

## 回滚计划

如果修复后仍有问题：
1. 禁用问题爬虫（如拼多多）
2. 减少并发数量
3. 增加任务间隔时间

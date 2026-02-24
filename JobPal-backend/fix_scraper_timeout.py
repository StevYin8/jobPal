#!/usr/bin/env python3
"""
爬虫超时和资源泄漏修复脚本

主要修复:
1. 为每个爬虫任务添加总体超时控制
2. 改进浏览器资源清理逻辑
3. 减少页面加载超时时间
4. 添加进程监控和强制清理
5. 实施熔断机制

使用方式:
    python fix_scraper_timeout.py
"""

import asyncio
import signal
import psutil
import os
from functools import wraps
from typing import Callable, Any, Optional
from loguru import logger


class ScraperTimeoutManager:
    """爬虫超时管理器"""
    
    # 超时配置（秒）
    TIMEOUTS = {
        "eleduck": 600,      # 10分钟
        "guopin": 900,       # 15分钟
        "alibaba": 300,      # 5分钟
        "tencent": 300,      # 5分钟
        "bytedance": 300,    # 5分钟
        "meituan": 300,      # 5分钟
        "baidu": 300,        # 5分钟
        "pinduoduo": 300,    # 5分钟
        "didi": 300,         # 5分钟
        "kuaishou": 300,     # 5分钟
        "xiaomi": 300,       # 5分钟
        "bilibili": 300,     # 5分钟
        "xiaohongshu": 300,  # 5分钟
    }
    
    # 页面加载超时（毫秒）
    PAGE_LOAD_TIMEOUT = 5000  # 5秒（原15秒）
    
    # 熔断器配置
    CIRCUIT_BREAKER_THRESHOLD = 3  # 连续失败3次后跳过
    
    def __init__(self):
        self.circuit_breakers = {}
        self.browser_pids = set()
    
    def with_timeout(self, scraper_name: str):
        """装饰器：为爬虫任务添加超时控制"""
        timeout = self.TIMEOUTS.get(scraper_name, 300)
        
        def decorator(func: Callable) -> Callable:
            @wraps(func)
            async def wrapper(*args, **kwargs) -> Any:
                # 检查熔断器
                if self._should_skip(scraper_name):
                    logger.warning(f"[{scraper_name}] Circuit breaker is open, skipping")
                    return {"error": "circuit_breaker_open", "total_found": 0, "saved": 0}
                
                try:
                    logger.info(f"[{scraper_name}] Starting with {timeout}s timeout")
                    result = await asyncio.wait_for(
                        func(*args, **kwargs),
                        timeout=timeout
                    )
                    self._record_success(scraper_name)
                    return result
                    
                except asyncio.TimeoutError:
                    logger.error(f"[{scraper_name}] TIMEOUT after {timeout}s")
                    self._record_failure(scraper_name)
                    await self._cleanup_resources(scraper_name)
                    return {"error": "timeout", "total_found": 0, "saved": 0}
                    
                except Exception as e:
                    logger.error(f"[{scraper_name}] Error: {e}")
                    self._record_failure(scraper_name)
                    await self._cleanup_resources(scraper_name)
                    return {"error": str(e), "total_found": 0, "saved": 0}
            
            return wrapper
        return decorator
    
    def _should_skip(self, scraper_name: str) -> bool:
        """检查是否应该跳过（熔断器打开）"""
        breaker = self.circuit_breakers.get(scraper_name, {"failures": 0, "is_open": False})
        return breaker["is_open"]
    
    def _record_success(self, scraper_name: str):
        """记录成功，重置熔断器"""
        if scraper_name in self.circuit_breakers:
            self.circuit_breakers[scraper_name] = {"failures": 0, "is_open": False}
            logger.info(f"[{scraper_name}] Circuit breaker reset")
    
    def _record_failure(self, scraper_name: str):
        """记录失败，可能触发熔断器"""
        if scraper_name not in self.circuit_breakers:
            self.circuit_breakers[scraper_name] = {"failures": 0, "is_open": False}
        
        breaker = self.circuit_breakers[scraper_name]
        breaker["failures"] += 1
        
        if breaker["failures"] >= self.CIRCUIT_BREAKER_THRESHOLD:
            breaker["is_open"] = True
            logger.warning(
                f"[{scraper_name}] Circuit breaker OPENED after "
                f"{breaker['failures']} consecutive failures"
            )
    
    async def _cleanup_resources(self, scraper_name: str):
        """清理资源：关闭浏览器进程"""
        logger.info(f"[{scraper_name}] Cleaning up resources...")
        
        # 查找并杀死相关的浏览器进程
        killed_count = 0
        for proc in psutil.process_iter(['pid', 'name', 'cmdline']):
            try:
                cmdline = proc.info.get('cmdline', [])
                if not cmdline:
                    continue
                
                cmdline_str = ' '.join(cmdline).lower()
                
                # 检查是否是浏览器进程
                if any(browser in cmdline_str for browser in ['chrome', 'chromium', 'playwright']):
                    logger.warning(f"Killing browser process: PID={proc.pid}, name={proc.info['name']}")
                    proc.kill()
                    killed_count += 1
                    
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
        
        if killed_count > 0:
            logger.info(f"[{scraper_name}] Killed {killed_count} browser processes")
        
        # 等待进程清理
        await asyncio.sleep(2)


class BrowserResourceManager:
    """浏览器资源管理器 - 确保资源正确释放"""
    
    def __init__(self, scraper_instance):
        self.scraper = scraper_instance
        self.browser = None
        self.context = None
        self.playwright = None
    
    async def __aenter__(self):
        """进入上下文：初始化浏览器"""
        # 调用爬虫的初始化方法
        if hasattr(self.scraper, '_init_browser'):
            await self.scraper._init_browser()
        elif hasattr(self.scraper, '_init_playwright_browser'):
            await self.scraper._init_playwright_browser()
        
        # 保存引用
        self.browser = getattr(self.scraper, 'browser', None) or getattr(self.scraper, '_browser', None)
        self.context = getattr(self.scraper, 'context', None) or getattr(self.scraper, '_context', None)
        self.playwright = getattr(self.scraper, '_playwright', None)
        
        return self.scraper
    
    async def __aexit__(self, exc_type, exc_val, exc_tb):
        """退出上下文：强制清理资源"""
        await self._force_cleanup()
        
        # 如果有异常，记录但不抛出
        if exc_type:
            logger.error(f"Browser context exited with error: {exc_val}")
        
        return False  # 不抑制异常
    
    async def _force_cleanup(self):
        """强制清理所有浏览器资源"""
        logger.info("Force cleaning up browser resources...")
        
        # 1. 关闭 context
        if self.context:
            try:
                await asyncio.wait_for(self.context.close(), timeout=5)
                logger.info("✓ Context closed")
            except Exception as e:
                logger.warning(f"Failed to close context: {e}")
        
        # 2. 关闭 browser
        if self.browser:
            try:
                await asyncio.wait_for(self.browser.close(), timeout=5)
                logger.info("✓ Browser closed")
            except Exception as e:
                logger.warning(f"Failed to close browser: {e}")
        
        # 3. 停止 playwright
        if self.playwright:
            try:
                await asyncio.wait_for(self.playwright.stop(), timeout=5)
                logger.info("✓ Playwright stopped")
            except Exception as e:
                logger.warning(f"Failed to stop playwright: {e}")
        
        # 4. 调用爬虫的 close 方法
        if hasattr(self.scraper, 'close'):
            try:
                await asyncio.wait_for(self.scraper.close(), timeout=5)
                logger.info("✓ Scraper closed")
            except Exception as e:
                logger.warning(f"Failed to close scraper: {e}")
        
        # 5. 强制杀死可能残留的进程
        await self._kill_zombie_processes()
    
    async def _kill_zombie_processes(self):
        """杀死僵尸浏览器进程"""
        killed = 0
        for proc in psutil.process_iter(['pid', 'name', 'cmdline']):
            try:
                cmdline = proc.info.get('cmdline', [])
                if not cmdline:
                    continue
                
                cmdline_str = ' '.join(cmdline).lower()
                
                # 检查是否是僵尸浏览器进程
                if 'chrome' in cmdline_str or 'chromium' in cmdline_str:
                    # 检查是否是孤儿进程（父进程已死）
                    try:
                        parent = proc.parent()
                        if parent is None or not parent.is_running():
                            logger.warning(f"Killing zombie browser: PID={proc.pid}")
                            proc.kill()
                            killed += 1
                    except:
                        pass
                        
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
        
        if killed > 0:
            logger.info(f"Killed {killed} zombie browser processes")


# 全局超时管理器实例
timeout_manager = ScraperTimeoutManager()


def apply_timeout_patches():
    """应用超时补丁到现有代码"""
    
    patches = """
# ============================================================
# 补丁说明
# ============================================================
# 
# 1. 在 scheduler.py 中导入超时管理器:
#    from fix_scraper_timeout import timeout_manager, BrowserResourceManager
#
# 2. 为每个爬虫任务添加超时装饰器:
#
#    @timeout_manager.with_timeout("eleduck")
#    async def _run_eleduck_scrape(self):
#        scraper = EleduckPlaywrightScraper(...)
#        async with BrowserResourceManager(scraper):
#            jobs = await scraper.fetch_job_list(...)
#            return jobs
#
# 3. 修改页面加载超时（在各爬虫文件中）:
#
#    # 修改前
#    await page.goto(url, timeout=15000)
#    
#    # 修改后
#    await page.goto(url, timeout=5000)
#
# 4. 在 scheduler._run_daily_scrape() 中使用:
#
#    try:
#        result = await self._run_eleduck_scrape()
#        results["eleduck"] = result
#    except Exception as e:
#        logger.error(f"Eleduck failed: {e}")
#        results["eleduck"] = {"error": str(e)}
#
# ============================================================
"""
    
    print(patches)
    
    # 生成具体的补丁文件
    generate_scheduler_patch()
    generate_scraper_patches()


def generate_scheduler_patch():
    """生成 scheduler.py 的补丁"""
    
    patch_content = '''
# 在 scheduler.py 顶部添加导入
from fix_scraper_timeout import timeout_manager, BrowserResourceManager

# 在 JobScrapeScheduler 类中添加以下方法:

@timeout_manager.with_timeout("eleduck")
async def _run_eleduck_scrape(self):
    """Eleduck爬虫任务（带超时控制）"""
    from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
    
    scraper = EleduckPlaywrightScraper(proxy_url=self.proxy_url, headless=True)
    
    async with BrowserResourceManager(scraper):
        all_jobs = []
        max_pages = 10
        
        for page_num in range(1, max_pages + 1):
            logger.info(f"Fetching Eleduck page {page_num}/{max_pages}")
            
            page_jobs = await scraper.fetch_job_list(
                page=page_num,
                fetch_detail=True,
                check_duplicate=True,
                save_batch_size=0,
            )
            
            if not page_jobs:
                logger.info(f"No more new jobs on Eleduck page {page_num}, stopping")
                break
            
            all_jobs.extend(page_jobs)
            await asyncio.sleep(2)
        
        saved_count = 0
        if all_jobs:
            saved_count = await scraper.save_jobs_to_db(all_jobs)
        
        return {
            "total_found": len(all_jobs),
            "saved": saved_count,
            "duplicates": len(all_jobs) - saved_count,
        }

@timeout_manager.with_timeout("guopin")
async def _run_guopin_scrape(self):
    """GuoPin爬虫任务（带超时控制）"""
    from app.services.scraper.sources.guopin import GuoPinScraper
    
    scraper = GuoPinScraper(proxy_url=self.proxy_url)
    
    async with BrowserResourceManager(scraper):
        stats = {
            "total_found": 0,
            "saved": 0,
            "already_exists": 0,
        }
        
        max_pages = 50
        max_consecutive_empty = 5
        consecutive_empty_pages = 0
        
        for page in range(1, max_pages + 1):
            jobs = await scraper.fetch_job_list(page=page, page_size=20)
            
            if not jobs:
                break
            
            stats["total_found"] += len(jobs)
            
            # 过滤已存在的职位
            job_urls = [job.url for job in jobs]
            existing_urls = await scraper.check_existing_jobs(job_urls)
            new_jobs = [job for job in jobs if job.url not in existing_urls]
            
            if not new_jobs:
                consecutive_empty_pages += 1
                if consecutive_empty_pages >= max_consecutive_empty:
                    break
                continue
            else:
                consecutive_empty_pages = 0
            
            # 抓取详情并保存
            valid_jobs = []
            for job in new_jobs:
                try:
                    detail = await scraper.fetch_job_detail(job.url)
                    if detail:
                        valid_jobs.append(detail)
                    await asyncio.sleep(1)
                except Exception as e:
                    logger.error(f"Error fetching detail: {e}")
            
            if valid_jobs:
                saved = await scraper.save_jobs_to_db(valid_jobs)
                stats["saved"] += saved
            
            await asyncio.sleep(2)
        
        return stats

@timeout_manager.with_timeout("company")
async def _run_company_scrape(self, company_id: str):
    """公司爬虫任务（带超时控制）"""
    from app.services.scraper.sources.company_configs import get_config_by_id
    
    config = get_config_by_id(company_id)
    if not config:
        return {"error": "config not found", "total_found": 0, "saved": 0}
    
    scraper = config.create_scraper(headless=True)
    
    async with BrowserResourceManager(scraper):
        max_pages = config.pagination.get("max_pages", 10) if config.pagination else 10
        new_jobs = await scraper.fetch_all_jobs(
            keyword=None,
            city=None,
            max_pages=max_pages,
            fetch_details=False,
            incremental=True,
        )
        
        stats = scraper.incremental_stats
        
        return {
            "total_found": stats["total_found"],
            "saved": stats["new_saved"],
            "duplicates": stats["duplicates"],
        }

# 然后在 _run_daily_scrape() 中使用这些方法替换原有代码
'''
    
    with open("JobPal-backend/scheduler_timeout_patch.txt", "w") as f:
        f.write(patch_content)
    
    logger.info("Generated scheduler_timeout_patch.txt")


def generate_scraper_patches():
    """生成各爬虫文件的补丁"""
    
    patch_content = '''
# ============================================================
# 爬虫文件补丁
# ============================================================

# 1. eleduck_playwright.py
# 将所有 timeout=15000 改为 timeout=5000

# 查找:
await page.goto(url, timeout=15000, wait_until="domcontentloaded")

# 替换为:
await page.goto(url, timeout=5000, wait_until="domcontentloaded")

# ============================================================

# 2. guopin.py
# 将所有 timeout=180000 改为 timeout=30000

# 查找:
self._browser = await self._playwright.chromium.launch(...)

# 在 _init_browser 方法末尾添加:
self._browser.on("disconnected", lambda: logger.warning("Browser disconnected"))

# ============================================================

# 3. company_career_scraper.py
# 在 close() 方法中添加强制清理

async def close(self):
    """关闭浏览器并清理资源"""
    try:
        if self.context:
            await asyncio.wait_for(self.context.close(), timeout=5)
    except:
        pass
    
    try:
        if self.browser:
            await asyncio.wait_for(self.browser.close(), timeout=5)
    except:
        pass
    
    try:
        if self._playwright:
            await asyncio.wait_for(self._playwright.stop(), timeout=5)
    except:
        pass
    
    # 强制杀死残留进程
    import psutil
    for proc in psutil.process_iter(['pid', 'name', 'cmdline']):
        try:
            cmdline = ' '.join(proc.info.get('cmdline', [])).lower()
            if 'chrome' in cmdline or 'chromium' in cmdline:
                proc.kill()
        except:
            pass

# ============================================================
'''
    
    with open("JobPal-backend/scraper_timeout_patches.txt", "w") as f:
        f.write(patch_content)
    
    logger.info("Generated scraper_timeout_patches.txt")


if __name__ == "__main__":
    print("=" * 60)
    print("爬虫超时和资源泄漏修复工具")
    print("=" * 60)
    print()
    
    apply_timeout_patches()
    
    print()
    print("✓ 补丁文件已生成:")
    print("  - scheduler_timeout_patch.txt")
    print("  - scraper_timeout_patches.txt")
    print()
    print("请按照补丁文件中的说明修改代码")

"""
Eleduck Scraper with Stealth Mode - 自动绕过 Cloudflare

使用 playwright-stealth 自动绕过 Cloudflare 验证，无需手动操作

安装：pip install playwright-stealth
"""
import asyncio
import random
from typing import List, Optional
from loguru import logger
from playwright.async_api import async_playwright, Page

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
from app.services.scraper.factory import register_scraper


@register_scraper("eleduck_stealth")
class EleduckStealthScraper(EleduckPlaywrightScraper):
    """
    电鸭抓取器 - Stealth 模式
    
    特点：
    1. 自动绕过 Cloudflare 验证
    2. 无需手动操作
    3. 无需代理或付费服务
    4. 使用 playwright-stealth 隐藏自动化特征
    """
    
    SOURCE_NAME = "eleduck"
    
    async def _init_browser(self):
        """初始化浏览器 - Stealth 模式"""
        if self.browser is None:
            try:
                # 尝试导入 playwright-stealth
                try:
                    from playwright_stealth import stealth_async
                    logger.info("✅ Using playwright-stealth")
                    use_stealth = True
                except ImportError:
                    logger.warning("⚠️  playwright-stealth not installed, using basic anti-detection")
                    logger.warning("   Install with: pip install playwright-stealth")
                    use_stealth = False
                
                playwright = await async_playwright().start()
                
                # 使用非 headless 模式（Cloudflare 更难检测）
                # 如果需要 headless，可以尝试但成功率会降低
                launch_options = {
                    "headless": False,  # 改为 True 可能会被检测
                    "args": [
                        "--disable-blink-features=AutomationControlled",
                        "--disable-dev-shm-usage",
                        "--no-sandbox",
                        "--disable-setuid-sandbox",
                        "--disable-gpu",
                        "--disable-web-security",
                        "--disable-features=IsolateOrigins,site-per-process",
                        "--disable-site-isolation-trials",
                    ]
                }
                
                # 尝试使用系统 Chrome
                import os
                chrome_paths = [
                    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                    "/usr/bin/google-chrome",
                    "/usr/bin/chromium-browser",
                ]
                
                for chrome_path in chrome_paths:
                    if os.path.exists(chrome_path):
                        launch_options["executable_path"] = chrome_path
                        logger.info(f"Using system Chrome: {chrome_path}")
                        break
                
                self.browser = await playwright.chromium.launch(**launch_options)
                
                # 创建上下文 - 模拟真实用户
                self.context = await self.browser.new_context(
                    user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                    viewport={"width": 1920, "height": 1080},
                    locale='zh-CN',
                    timezone_id='Asia/Shanghai',
                    # 添加更多真实浏览器特征
                    permissions=['geolocation'],
                    geolocation={'latitude': 39.9042, 'longitude': 116.4074},  # 北京
                    color_scheme='light',
                    has_touch=False,
                    is_mobile=False,
                )
                
                # 如果有 stealth，对每个新页面应用
                if use_stealth:
                    self.context.on("page", lambda page: asyncio.create_task(stealth_async(page)))
                
                logger.info("✅ Browser initialized with stealth mode")
                
            except Exception as e:
                logger.error(f"Failed to initialize browser: {e}")
                raise
    
    async def _create_stealth_page(self) -> Page:
        """创建一个隐身页面"""
        page = await self.context.new_page()
        
        # 注入反检测脚本
        await page.add_init_script("""
            // 隐藏 webdriver
            Object.defineProperty(navigator, 'webdriver', {
                get: () => undefined
            });
            
            // 伪造 plugins
            Object.defineProperty(navigator, 'plugins', {
                get: () => [1, 2, 3, 4, 5]
            });
            
            // 伪造 languages
            Object.defineProperty(navigator, 'languages', {
                get: () => ['zh-CN', 'zh', 'en-US', 'en']
            });
            
            // 添加 chrome 对象
            window.chrome = {
                runtime: {},
                loadTimes: function() {},
                csi: function() {},
                app: {}
            };
            
            // 伪造 permissions
            const originalQuery = window.navigator.permissions.query;
            window.navigator.permissions.query = (parameters) => (
                parameters.name === 'notifications' ?
                    Promise.resolve({ state: Notification.permission }) :
                    originalQuery(parameters)
            );
            
            // 隐藏自动化痕迹
            delete navigator.__proto__.webdriver;
            
            // 伪造 battery API
            Object.defineProperty(navigator, 'getBattery', {
                value: () => Promise.resolve({
                    charging: true,
                    chargingTime: 0,
                    dischargingTime: Infinity,
                    level: 1.0
                })
            });
            
            // 伪造 connection
            Object.defineProperty(navigator, 'connection', {
                get: () => ({
                    effectiveType: '4g',
                    rtt: 50,
                    downlink: 10,
                    saveData: false
                })
            });
        """)
        
        return page
    
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3,
        fetch_detail: bool = True,
        db = None,
        check_duplicate: bool = True,
        save_batch_size: int = 10,
    ) -> List:
        """
        抓取职位列表 - Stealth 模式
        
        增加了更多反检测措施：
        1. 随机延迟
        2. 模拟真实用户行为
        3. 多次重试
        """
        jobs = []
        
        try:
            await self._init_browser()
            
            # 构建 URL
            if page > 1:
                url = f"{self.JOBS_CHANNEL_URL}?page={page}"
            else:
                url = self.JOBS_CHANNEL_URL
            
            logger.info(f"🌐 Fetching Eleduck jobs (stealth mode) from page {page}: {url}")
            
            # 创建隐身页面
            page_obj = await self._create_stealth_page()
            
            try:
                # 策略：先访问首页建立 session
                logger.info("📍 Step 1: Visiting homepage to establish session...")
                await page_obj.goto(self.SOURCE_URL, wait_until='domcontentloaded', timeout=30000)
                
                # 随机延迟 2-4 秒（模拟真实用户）
                delay = random.uniform(2, 4)
                logger.info(f"⏳ Waiting {delay:.1f}s (simulating human behavior)...")
                await asyncio.sleep(delay)
                
                # 模拟鼠标移动
                await page_obj.mouse.move(random.randint(100, 500), random.randint(100, 500))
                await asyncio.sleep(random.uniform(0.5, 1))
                
                # 访问招聘页面
                logger.info("📍 Step 2: Navigating to jobs page...")
                await page_obj.goto(url, wait_until='domcontentloaded', timeout=60000)
                
                # 等待页面稳定
                await asyncio.sleep(random.uniform(2, 3))
                
                # 模拟滚动（触发懒加载，也让页面看起来更真实）
                logger.info("📜 Step 3: Scrolling page (simulating reading)...")
                for _ in range(3):
                    await page_obj.evaluate("window.scrollBy(0, window.innerHeight / 3)")
                    await asyncio.sleep(random.uniform(0.5, 1))
                
                # 等待职位列表加载
                logger.info("⏳ Step 4: Waiting for job posts...")
                try:
                    await page_obj.wait_for_selector('.post-item', timeout=30000)
                    logger.info("✅ Job posts loaded successfully!")
                except Exception as e:
                    logger.error(f"❌ Failed to load job posts: {e}")
                    # 截图用于调试
                    screenshot_path = f"eleduck_error_{page}.png"
                    await page_obj.screenshot(path=screenshot_path)
                    logger.info(f"📸 Screenshot saved: {screenshot_path}")
                    raise
                
                # 提取职位
                posts = await self._extract_posts(page_obj)
                logger.info(f"Found {len(posts)} posts on page {page}")
                
                # 批量检查重复
                existing_urls = set()
                if check_duplicate and posts:
                    all_urls = [post.get('url', '') for post in posts if post.get('url')]
                    existing_urls = self._check_urls_exist_batch(all_urls)
                    if existing_urls:
                        logger.info(f"🔍 Pre-check: {len(existing_urls)}/{len(all_urls)} URLs already in DB")
                
                # 过滤重复
                posts_to_process = [
                    post for post in posts 
                    if post.get('url', '') not in existing_urls
                ]
                
                skipped_duplicate = len(posts) - len(posts_to_process)
                logger.info(f"📋 After dedup: {len(posts_to_process)} posts to process, {skipped_duplicate} skipped")
                
                # 解析职位
                pending_jobs = []
                saved_count = 0
                
                for idx, post_data in enumerate(posts_to_process):
                    try:
                        post_url = post_data.get('url', '')
                        
                        # 随机延迟（避免请求过快）
                        if idx > 0:
                            await asyncio.sleep(random.uniform(1, 2))
                        
                        # 深度解析
                        if fetch_detail:
                            job = await self.fetch_job_detail(post_url)
                        else:
                            job = self._parse_post_data(post_data)
                        
                        if job:
                            # 应用筛选
                            if keyword and keyword.lower() not in job.title.lower():
                                continue
                            if city and job.city and city not in job.city:
                                continue
                            
                            jobs.append(job)
                            pending_jobs.append(job)
                            
                            # 批量保存
                            if save_batch_size > 0 and len(pending_jobs) >= save_batch_size:
                                batch_saved = await self.save_jobs_to_db(pending_jobs)
                                saved_count += batch_saved
                                logger.info(f"💾 Batch save: {batch_saved}/{len(pending_jobs)} jobs saved (total: {saved_count})")
                                pending_jobs = []
                                
                    except Exception as e:
                        logger.warning(f"Failed to parse post: {e}")
                        continue
                
                # 保存剩余
                if save_batch_size > 0 and pending_jobs:
                    batch_saved = await self.save_jobs_to_db(pending_jobs)
                    saved_count += batch_saved
                    logger.info(f"💾 Final batch save: {batch_saved}/{len(pending_jobs)} jobs saved (total: {saved_count})")
                
                logger.info(f"✅ Extracted {len(jobs)} new jobs from Eleduck page {page}, saved {saved_count} to DB")
                
            finally:
                await page_obj.close()
            
            # 速率限制
            await asyncio.sleep(random.uniform(2, 4))
            
        except Exception as e:
            logger.error(f"Error fetching Eleduck with stealth mode: {e}", exc_info=True)
        
        return jobs
    
    async def fetch_job_detail(self, url: str):
        """抓取职位详情 - Stealth 模式"""
        try:
            # 创建新页面
            page = await self._create_stealth_page()
            
            try:
                # 随机延迟
                await asyncio.sleep(random.uniform(1, 2))
                
                # 访问详情页
                await page.goto(url, wait_until='domcontentloaded', timeout=30000)
                await asyncio.sleep(random.uniform(1, 2))
                
                # 模拟滚动
                await page.evaluate("window.scrollBy(0, window.innerHeight / 2)")
                await asyncio.sleep(0.5)
                
                # 提取内容
                # ... 使用父类的解析逻辑
                return await super().fetch_job_detail(url)
                
            finally:
                await page.close()
                
        except Exception as e:
            logger.error(f"Error fetching job detail: {e}")
            return None

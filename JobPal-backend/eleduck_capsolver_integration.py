"""
电鸭爬虫 - CapSolver 集成版本
自动解决 Cloudflare Turnstile 验证

使用方法：
1. 安装依赖: pip install capsolver-python
2. 配置 .env: CAPSOLVER_API_KEY=CAP-xxxxx
3. 运行: python3 eleduck_capsolver_integration.py
"""

import asyncio
import os
import json
from typing import Optional
from loguru import logger
from playwright.async_api import async_playwright, Page
import capsolver


class EleduckCapSolverScraper:
    """电鸭爬虫 - 使用 CapSolver 自动解决 Cloudflare 验证"""
    
    SOURCE_URL = "https://eleduck.com"
    JOBS_CHANNEL_URL = "https://eleduck.com/jobs-channel"
    COOKIES_FILE = "eleduck_cookies.json"
    
    def __init__(self, api_key: Optional[str] = None, headless: bool = False):
        """
        初始化
        
        Args:
            api_key: CapSolver API Key（如果不提供，从环境变量读取）
            headless: 是否使用无头模式（建议 False，方便调试）
        """
        self.api_key = api_key or os.getenv("CAPSOLVER_API_KEY")
        if not self.api_key:
            raise ValueError(
                "CapSolver API Key not found! "
                "Please set CAPSOLVER_API_KEY in .env or pass api_key parameter"
            )
        
        self.headless = headless
        self.browser = None
        self.context = None
        
        # 配置 CapSolver
        capsolver.api_key = self.api_key
        logger.info(f"✅ CapSolver initialized with API key: {self.api_key[:10]}...")
    
    async def _init_browser(self):
        """初始化浏览器"""
        if self.browser is None:
            playwright = await async_playwright().start()
            
            launch_options = {
                "headless": self.headless,
                "args": [
                    "--disable-blink-features=AutomationControlled",
                    "--disable-dev-shm-usage",
                    "--no-sandbox",
                ],
            }
            
            # 优先使用系统 Chrome
            chrome_paths = [
                "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                "/usr/bin/google-chrome",
                "/usr/bin/chromium-browser",
            ]
            
            for chrome_path in chrome_paths:
                if os.path.exists(chrome_path):
                    launch_options["executable_path"] = chrome_path
                    logger.info(f"Using Chrome from: {chrome_path}")
                    break
            
            self.browser = await playwright.chromium.launch(**launch_options)
            self.context = await self.browser.new_context(
                user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                viewport={"width": 1920, "height": 1080},
                locale='zh-CN',
            )
            
            # 尝试加载已保存的 cookies
            await self._load_cookies()
    
    async def _load_cookies(self):
        """加载已保存的 cookies"""
        if os.path.exists(self.COOKIES_FILE):
            try:
                with open(self.COOKIES_FILE, 'r') as f:
                    cookies = json.load(f)
                await self.context.add_cookies(cookies)
                logger.info(f"✅ Loaded cookies from {self.COOKIES_FILE}")
                return True
            except Exception as e:
                logger.warning(f"Failed to load cookies: {e}")
        return False
    
    async def _save_cookies(self):
        """保存 cookies"""
        try:
            cookies = await self.context.cookies()
            with open(self.COOKIES_FILE, 'w') as f:
                json.dump(cookies, f, indent=2)
            logger.info(f"✅ Saved cookies to {self.COOKIES_FILE}")
        except Exception as e:
            logger.error(f"Failed to save cookies: {e}")
    
    async def _detect_cloudflare_challenge(self, page: Page) -> bool:
        """检测是否遇到 Cloudflare 验证"""
        try:
            # 检查页面标题
            title = await page.title()
            if "Just a moment" in title or "Checking your browser" in title:
                return True
            
            # 检查是否有 Cloudflare challenge iframe
            challenge_frame = page.frame_locator('iframe[src*="challenges.cloudflare.com"]')
            if await challenge_frame.locator('body').count() > 0:
                return True
            
            # 检查是否有 Turnstile widget
            turnstile = await page.locator('[name="cf-turnstile-response"]').count()
            if turnstile > 0:
                return True
            
            return False
        except Exception as e:
            logger.debug(f"Error detecting Cloudflare: {e}")
            return False
    
    async def _solve_cloudflare_with_capsolver(self, page: Page) -> bool:
        """
        使用 CapSolver 解决 Cloudflare Turnstile 验证
        
        Returns:
            True if solved successfully, False otherwise
        """
        try:
            logger.info("🔍 Detected Cloudflare challenge, calling CapSolver...")
            
            # 获取当前页面 URL
            page_url = page.url
            
            # 查找 Turnstile sitekey
            sitekey = None
            try:
                # 方法1: 从 iframe src 提取
                iframe = await page.query_selector('iframe[src*="challenges.cloudflare.com"]')
                if iframe:
                    src = await iframe.get_attribute('src')
                    if 'sitekey=' in src:
                        sitekey = src.split('sitekey=')[1].split('&')[0]
                
                # 方法2: 从 div 属性提取
                if not sitekey:
                    turnstile_div = await page.query_selector('[data-sitekey]')
                    if turnstile_div:
                        sitekey = await turnstile_div.get_attribute('data-sitekey')
                
                # 方法3: 从页面源码提取
                if not sitekey:
                    content = await page.content()
                    import re
                    match = re.search(r'sitekey["\']?\s*[:=]\s*["\']([^"\']+)["\']', content)
                    if match:
                        sitekey = match.group(1)
            
            except Exception as e:
                logger.warning(f"Failed to extract sitekey: {e}")
            
            if not sitekey:
                logger.error("❌ Could not find Cloudflare Turnstile sitekey")
                return False
            
            logger.info(f"📝 Found sitekey: {sitekey}")
            
            # 调用 CapSolver API
            logger.info("🚀 Calling CapSolver API...")
            solution = capsolver.solve({
                "type": "AntiTurnstileTaskProxyLess",
                "websiteURL": page_url,
                "websiteKey": sitekey,
            })
            
            if not solution or 'token' not in solution:
                logger.error("❌ CapSolver failed to solve challenge")
                return False
            
            token = solution['token']
            logger.info(f"✅ Got solution token: {token[:50]}...")
            
            # 注入 token 到页面
            await page.evaluate(f"""
                () => {{
                    const input = document.querySelector('[name="cf-turnstile-response"]');
                    if (input) {{
                        input.value = '{token}';
                    }}
                    
                    // 触发表单提交
                    const form = document.querySelector('form');
                    if (form) {{
                        form.submit();
                    }}
                }}
            """)
            
            # 等待页面跳转
            await page.wait_for_load_state('networkidle', timeout=30000)
            
            # 验证是否成功
            if not await self._detect_cloudflare_challenge(page):
                logger.info("✅ Cloudflare challenge solved successfully!")
                # 保存 cookies 供后续使用
                await self._save_cookies()
                return True
            else:
                logger.warning("⚠️ Challenge still present after solving")
                return False
        
        except Exception as e:
            logger.error(f"❌ Error solving Cloudflare challenge: {e}", exc_info=True)
            return False
    
    async def fetch_jobs(self, max_retries: int = 3):
        """
        抓取电鸭招聘列表
        
        Args:
            max_retries: 最大重试次数
        """
        await self._init_browser()
        
        page = await self.context.new_page()
        
        try:
            logger.info(f"📡 Navigating to {self.JOBS_CHANNEL_URL}...")
            
            # 访问招聘页面
            await page.goto(self.JOBS_CHANNEL_URL, wait_until='domcontentloaded', timeout=60000)
            
            # 等待一下让页面加载
            await asyncio.sleep(2)
            
            # 检查是否遇到 Cloudflare 验证
            retry_count = 0
            while await self._detect_cloudflare_challenge(page) and retry_count < max_retries:
                logger.warning(f"⚠️ Cloudflare challenge detected (attempt {retry_count + 1}/{max_retries})")
                
                # 使用 CapSolver 解决
                if await self._solve_cloudflare_with_capsolver(page):
                    logger.info("✅ Challenge solved, continuing...")
                    break
                else:
                    retry_count += 1
                    if retry_count < max_retries:
                        logger.info(f"🔄 Retrying... ({retry_count}/{max_retries})")
                        await asyncio.sleep(5)
                    else:
                        logger.error("❌ Failed to solve Cloudflare challenge after max retries")
                        return []
            
            # 等待职位列表加载
            logger.info("⏳ Waiting for job posts to load...")
            await page.wait_for_selector('.post-item', timeout=30000)
            
            # 提取职位
            posts = await page.query_selector_all('.post-item')
            logger.info(f"✅ Found {len(posts)} job posts!")
            
            # 提取职位信息
            jobs = []
            for post in posts[:5]:  # 只提取前5个作为示例
                try:
                    title_elem = await post.query_selector('.post-title a')
                    if title_elem:
                        title = await title_elem.inner_text()
                        href = await title_elem.get_attribute('href')
                        jobs.append({
                            'title': title.strip(),
                            'url': f"{self.SOURCE_URL}{href}",
                        })
                except Exception as e:
                    logger.debug(f"Error extracting post: {e}")
            
            logger.info(f"✅ Extracted {len(jobs)} jobs:")
            for i, job in enumerate(jobs, 1):
                logger.info(f"  {i}. {job['title']}")
                logger.info(f"     {job['url']}")
            
            return jobs
        
        except Exception as e:
            logger.error(f"❌ Error fetching jobs: {e}", exc_info=True)
            return []
        
        finally:
            await page.close()
    
    async def close(self):
        """关闭浏览器"""
        if self.browser:
            await self.browser.close()


async def main():
    """主函数"""
    logger.info("=" * 60)
    logger.info("电鸭爬虫 - CapSolver 集成测试")
    logger.info("=" * 60)
    
    # 检查 API Key
    api_key = os.getenv("CAPSOLVER_API_KEY")
    if not api_key:
        logger.error("❌ CAPSOLVER_API_KEY not found in environment variables!")
        logger.error("Please add to .env file:")
        logger.error("  CAPSOLVER_API_KEY=CAP-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")
        return
    
    # 创建爬虫实例
    scraper = EleduckCapSolverScraper(headless=False)  # 使用可见模式方便调试
    
    try:
        # 抓取职位
        jobs = await scraper.fetch_jobs()
        
        logger.info("=" * 60)
        logger.info(f"✅ 测试完成！成功抓取 {len(jobs)} 个职位")
        logger.info("=" * 60)
    
    finally:
        await scraper.close()


if __name__ == "__main__":
    asyncio.run(main())

"""
Eleduck (电鸭社区) Job Scraper with Playwright - 使用浏览器自动化抓取动态内容

这个版本使用 Playwright 来处理客户端渲染的内容。
需要安装: pip install playwright && playwright install chromium

支持 Camoufox 反检测浏览器，用于绕过 Cloudflare Turnstile 验证。
安装: pip install camoufox[geoip] && python3 -m camoufox fetch
"""
import re
import asyncio
from datetime import datetime
from typing import List, Optional, Dict, Any, Tuple
from urllib.parse import urljoin

from loguru import logger
from playwright.async_api import async_playwright, Page, BrowserContext

from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import register_scraper
from app.services.prompts import JOB_TITLE_PARSE_PROMPT

# 尝试导入 Camoufox（可选依赖）
try:
    from camoufox.async_api import AsyncCamoufox
    CAMOUFOX_AVAILABLE = True
except ImportError:
    CAMOUFOX_AVAILABLE = False
    AsyncCamoufox = None


@register_scraper("eleduck_playwright")
class EleduckPlaywrightScraper(BaseScraper):
    """Scraper for Eleduck using Playwright for dynamic content."""
    
    SOURCE_NAME = "eleduck"
    SOURCE_URL = "https://eleduck.com"
    RATE_LIMIT = 3.0  # 更保守的速率限制
    
    # 电鸭招聘频道
    JOBS_CHANNEL_URL = "https://eleduck.com/jobs-channel"
    
    # LLM cache to avoid duplicate API calls
    _llm_cache: dict = {}
    
    # Cookies 文件路径
    COOKIES_FILE = "eleduck_cookies.json"
    
    def __init__(self, proxy_url: Optional[str] = None, headless: bool = True, use_camoufox: bool = True):
        """
        初始化电鸭爬虫
        
        Args:
            proxy_url: 代理URL（可选）
            headless: 是否无头模式
            use_camoufox: 是否使用 Camoufox 反检测浏览器（默认 True，可以绕过 Cloudflare）
        """
        super().__init__(proxy_url)
        self.headless = headless
        self.use_camoufox = use_camoufox and CAMOUFOX_AVAILABLE  # 只有安装了才使用
        self.browser = None
        self.context = None
        self._playwright = None
        self._camoufox_context = None  # Camoufox 上下文管理器
        self._ssh_tunnel = None  # SSH 隧道对象
        self._capsolver_enabled = False  # CapSolver 是否启用
        self._init_capsolver()  # 初始化 CapSolver
        
        if self.use_camoufox:
            logger.info("🦊 Camoufox anti-detect browser enabled")
        elif use_camoufox and not CAMOUFOX_AVAILABLE:
            logger.warning("⚠️  Camoufox not installed, falling back to Playwright Chromium")
            logger.warning("💡 Install with: pip install camoufox[geoip] && python3 -m camoufox fetch")
    
    def _init_capsolver(self):
        """初始化 CapSolver（如果配置了 API Key）"""
        import os
        try:
            api_key = os.getenv("CAPSOLVER_API_KEY")
            if api_key:
                try:
                    import capsolver_python as capsolver
                except ImportError:
                    import capsolver
                capsolver.api_key = api_key
                self._capsolver_enabled = True
                logger.info(f"✅ CapSolver enabled with API key: {api_key[:15]}...")
            else:
                logger.info("ℹ️  CapSolver not configured (CAPSOLVER_API_KEY not set)")
        except ImportError:
            logger.warning("⚠️  capsolver-python not installed, Cloudflare solving disabled")
        except Exception as e:
            logger.warning(f"⚠️  Failed to initialize CapSolver: {e}")
    
    async def _load_cookies(self):
        """从文件加载 cookies"""
        import os
        import json
        
        if not os.path.exists(self.COOKIES_FILE):
            return False
        
        try:
            with open(self.COOKIES_FILE, 'r') as f:
                cookies = json.load(f)
            await self.context.add_cookies(cookies)
            logger.info(f"✅ Cookies loaded from {self.COOKIES_FILE}")
            return True
        except Exception as e:
            logger.warning(f"Failed to load cookies: {e}")
            return False
    
    async def _save_cookies(self):
        """保存 cookies"""
        import json
        try:
            cookies = await self.context.cookies()
            with open(self.COOKIES_FILE, 'w') as f:
                json.dump(cookies, f, indent=2)
            logger.info(f"✅ Saved cookies to {self.COOKIES_FILE}")
        except Exception as e:
            logger.error(f"Failed to save cookies: {e}")
    
    async def _detect_cloudflare_challenge(self, page: Page) -> bool:
        """
        检测是否遇到 Cloudflare 验证
        
        增强版：检测多种 Cloudflare 验证形式
        """
        try:
            # 等待页面稳定
            await asyncio.sleep(1)
            
            # 获取页面内容用于检测
            content = await page.content()
            title = await page.title()
            url = page.url
            
            # 检测方法 0: 电鸭特有的验证页面 (/verification)
            if "/verification" in url:
                logger.info(f"🔍 Eleduck verification page detected: {url}")
                return True
            
            # 检测方法 0.5: 检查是否有 cf-turnstile div（即使 iframe 还没加载）
            try:
                turnstile_div = await page.locator('#cf-turnstile').count()
                if turnstile_div > 0:
                    logger.info(f"🔍 Cloudflare Turnstile div (#cf-turnstile) detected")
                    return True
            except:
                pass
            
            # 检测方法 1: 页面标题
            if any(keyword in title.lower() for keyword in [
                "just a moment",
                "checking your browser",
                "please wait",
                "ddos protection",
                "cloudflare",
                "验证",
                "请稍候"
            ]):
                logger.info(f"🔍 Cloudflare detected by title: {title}")
                return True
            
            # 检测方法 2: URL 包含 challenges
            if "challenges.cloudflare.com" in url or "/cdn-cgi/" in url:
                logger.info(f"🔍 Cloudflare detected by URL: {url}")
                return True
            
            # 检测方法 3: 页面内容包含 Cloudflare 特征（更严格的检测）
            cloudflare_keywords = [
                "cf-challenge",
                "cf_challenge",
                "cf-browser-verification",
                "cf-spinner",
                "checking your browser",
                "ddos protection by cloudflare",
                "ray id:",
                "cloudflare ray id",
                "cf-wrapper",
                "cf-error-details"
            ]
            
            content_lower = content.lower()
            for keyword in cloudflare_keywords:
                if keyword in content_lower:
                    logger.info(f"🔍 Cloudflare detected by content keyword: {keyword}")
                    return True
            
            # 检测方法 4: 查找 Cloudflare iframe
            try:
                iframe_count = await page.locator('iframe[src*="challenges.cloudflare.com"]').count()
                if iframe_count > 0:
                    logger.info(f"🔍 Cloudflare detected by iframe")
                    return True
            except:
                pass
            
            # 检测方法 5: 查找 Turnstile widget
            try:
                turnstile_count = await page.locator('[name="cf-turnstile-response"]').count()
                if turnstile_count > 0:
                    logger.info(f"🔍 Cloudflare Turnstile detected")
                    return True
            except:
                pass
            
            # 检测方法 6: 检查是否有验证失败提示
            try:
                error_texts = await page.locator('text=/验证组件加载失败|重新验证|刷新页面/i').count()
                if error_texts > 0:
                    logger.info(f"🔍 Cloudflare verification error detected")
                    return True
            except:
                pass
            
            return False
            
        except Exception as e:
            logger.debug(f"Error detecting Cloudflare: {e}")
            return False
    
    async def _solve_turnstile_verification(self, page: Page, max_wait: int = 60) -> bool:
        """
        尝试自动解决 Turnstile 验证（针对电鸭的 /verification 页面）
        
        Camoufox + humanize 应该能让 Turnstile 自动通过，
        但有时需要点击 checkbox。此方法会：
        1. 等待 Turnstile iframe 加载
        2. 尝试点击 checkbox（如果存在）
        3. 等待验证完成并自动跳转
        
        Args:
            page: Playwright page object
            max_wait: 最大等待秒数
        
        Returns:
            True if verification passed, False otherwise
        """
        logger.info(f"🔐 Attempting to solve Turnstile verification (max wait: {max_wait}s)...")
        
        start_time = asyncio.get_event_loop().time()
        
        while (asyncio.get_event_loop().time() - start_time) < max_wait:
            try:
                current_url = page.url
                
                # 检查是否已经离开验证页面
                if "/verification" not in current_url and "challenge" not in current_url.lower():
                    logger.info(f"✅ Verification passed! Redirected to: {current_url}")
                    return True
                
                # 等待 Turnstile iframe 加载
                try:
                    iframe = await page.wait_for_selector(
                        'iframe[src*="challenges.cloudflare.com"]',
                        timeout=5000
                    )
                    
                    if iframe:
                        logger.info("🔍 Turnstile iframe found, attempting to interact...")
                        
                        # 获取 iframe 的 bounding box
                        box = await iframe.bounding_box()
                        if box:
                            # 计算 checkbox 大致位置（通常在 iframe 左侧中间）
                            # Turnstile checkbox 大约在 iframe 内 (25, 25) 位置
                            click_x = box['x'] + 25
                            click_y = box['y'] + box['height'] / 2
                            
                            logger.info(f"🖱️ Clicking Turnstile checkbox at ({click_x}, {click_y})...")
                            
                            # 使用 Camoufox 的 humanize 点击
                            await page.mouse.click(click_x, click_y)
                            
                            # 等待一下看是否验证通过
                            await asyncio.sleep(3)
                            
                            # 再次检查 URL
                            new_url = page.url
                            if "/verification" not in new_url:
                                logger.info(f"✅ Turnstile verification passed after click!")
                                return True
                            
                except Exception as e:
                    logger.debug(f"Waiting for Turnstile iframe: {e}")
                
                # 等待一下再检查
                await asyncio.sleep(2)
                
                elapsed = int(asyncio.get_event_loop().time() - start_time)
                if elapsed % 10 == 0:  # 每 10 秒打印一次进度
                    logger.info(f"⏳ Still waiting for Turnstile... ({elapsed}s / {max_wait}s)")
                
            except Exception as e:
                logger.debug(f"Error in Turnstile solve loop: {e}")
                await asyncio.sleep(2)
        
        logger.warning(f"⚠️ Turnstile verification timed out after {max_wait}s")
        return False
    
    async def _wait_for_sitekey(self, page: Page, max_wait: int = 15) -> Optional[str]:
        """
        等待 sitekey 出现（用于动态加载的验证）
        
        Turnstile 的 sitekey 通常是通过 JavaScript 动态设置的，
        需要等待 iframe 完全加载后才能提取。
        
        Args:
            page: Playwright page object
            max_wait: 最大等待秒数
        
        Returns:
            sitekey 或 None
        """
        logger.info(f"⏳ Waiting up to {max_wait}s for sitekey to appear...")
        
        for attempt in range(max_wait):
            try:
                # 首先检查 iframe 是否存在
                iframe_count = await page.locator('iframe').count()
                if attempt == 0 or attempt % 5 == 0:  # 每 5 秒打印一次
                    logger.info(f"🔍 Attempt {attempt + 1}/{max_wait}: Found {iframe_count} iframes on page")
                
                # 方法1: 等待 Turnstile iframe 出现并提取 sitekey
                try:
                    # 查找 Turnstile iframe
                    iframes = await page.query_selector_all('iframe[src*="challenges.cloudflare.com"]')
                    if iframes:
                        for iframe in iframes:
                            src = await iframe.get_attribute('src')
                            if src and 'sitekey=' in src:
                                # 从 URL 中提取 sitekey
                                import urllib.parse
                                parsed = urllib.parse.urlparse(src)
                                params = urllib.parse.parse_qs(parsed.query)
                                if 'sitekey' in params:
                                    sitekey = params['sitekey'][0]
                                    if sitekey and (sitekey.startswith('0x') or len(sitekey) > 20):
                                        logger.info(f"✅ Found sitekey from iframe URL (attempt {attempt + 1}): {sitekey}")
                                        return sitekey
                except Exception as e:
                    logger.debug(f"Error checking iframe: {e}")
                
                # 方法2: 从 div 属性提取（如果 sitekey 被设置为属性）
                try:
                    turnstile_divs = await page.query_selector_all('[data-sitekey]')
                    for div in turnstile_divs:
                        sitekey = await div.get_attribute('data-sitekey')
                        if sitekey and (sitekey.startswith('0x') or len(sitekey) > 20):
                            # 过滤掉明显不是 sitekey 的字符串
                            if not any(exclude in sitekey.lower() for exclude in ['menu', 'uuid', 'button', 'input', 'form']):
                                logger.info(f"✅ Found sitekey from div attribute (attempt {attempt + 1}): {sitekey}")
                                return sitekey
                except Exception as e:
                    logger.debug(f"Error checking div: {e}")
                
                # 方法3: 执行 JavaScript 查找 Turnstile 配置
                try:
                    sitekey = await page.evaluate("""
                        () => {
                            // 查找所有 iframe
                            const iframes = document.querySelectorAll('iframe[src*="challenges.cloudflare.com"]');
                            for (const iframe of iframes) {
                                const src = iframe.src;
                                if (src && src.includes('sitekey=')) {
                                    const match = src.match(/sitekey=([^&]+)/);
                                    if (match) return match[1];
                                }
                            }
                            
                            // 查找 data-sitekey 属性
                            const divs = document.querySelectorAll('[data-sitekey]');
                            for (const div of divs) {
                                const key = div.getAttribute('data-sitekey');
                                if (key && key.length > 20) return key;
                            }
                            
                            // 查找 window.turnstile 配置
                            if (window.turnstile && window.turnstile._sitekey) {
                                return window.turnstile._sitekey;
                            }
                            
                            return null;
                        }
                    """)
                    
                    if sitekey and (sitekey.startswith('0x') or len(sitekey) > 20):
                        logger.info(f"✅ Found sitekey via JavaScript (attempt {attempt + 1}): {sitekey}")
                        return sitekey
                except Exception as e:
                    logger.debug(f"Error executing JavaScript: {e}")
                
                # 等待1秒后重试
                if attempt < max_wait - 1:
                    await asyncio.sleep(1)
                    
            except Exception as e:
                logger.debug(f"Error in sitekey search attempt {attempt + 1}: {e}")
                await asyncio.sleep(1)
        
        logger.warning(f"⚠️  No valid Turnstile sitekey found after {max_wait}s")
        logger.warning(f"⚠️  Turnstile widget may be loading very slowly or using dynamic configuration")
        
        # 保存调试信息
        try:
            content = await page.content()
            with open('turnstile_debug.html', 'w', encoding='utf-8') as f:
                f.write(content)
            logger.info("💾 Saved page HTML to turnstile_debug.html for debugging")
            
            # 保存截图
            await page.screenshot(path='turnstile_debug.png', full_page=True)
            logger.info("📸 Saved screenshot to turnstile_debug.png")
            
            # 打印所有 iframe 的 src
            iframes = await page.query_selector_all('iframe')
            logger.info(f"Found {len(iframes)} iframes on page:")
            for i, iframe in enumerate(iframes):
                src = await iframe.get_attribute('src')
                logger.info(f"  iframe {i+1}: {src[:100] if src else 'no src'}...")
        except Exception as e:
            logger.warning(f"Failed to save debug info: {e}")
        
        return None
    
    async def _solve_cloudflare_with_capsolver(self, page: Page) -> bool:
        """
        使用 CapSolver 解决 Cloudflare Turnstile 验证
        
        Returns:
            True if solved successfully, False otherwise
        """
        if not self._capsolver_enabled:
            logger.warning("⚠️  CapSolver not enabled, cannot solve Cloudflare challenge")
            return False
        
        try:
            try:
                import capsolver_python as capsolver
            except ImportError:
                import capsolver
            
            logger.info("🔍 Detected Cloudflare challenge, calling CapSolver...")
            
            # 获取当前页面 URL
            page_url = page.url
            
            # 等待页面完全加载（Cloudflare 验证可能动态加载）
            logger.info("⏳ Waiting for Turnstile widget to fully load...")
            
            # 等待 Turnstile iframe 出现（最多等待 30 秒）
            try:
                logger.info("⏳ Waiting for Turnstile iframe to appear...")
                await page.wait_for_selector('iframe[src*="challenges.cloudflare.com"]', timeout=30000)
                logger.info("✅ Turnstile iframe detected!")
                # 额外等待 3 秒确保 iframe 完全加载
                await asyncio.sleep(3)
            except Exception as e:
                logger.warning(f"⚠️  Timeout waiting for Turnstile iframe: {e}")
                logger.info("⏳ Continuing anyway, will try to find sitekey...")
                await asyncio.sleep(5)
            
            # 查找 Turnstile sitekey（带重试，最多等待 15 秒）
            sitekey = await self._wait_for_sitekey(page, max_wait=15)
            
            if not sitekey:
                # 保存页面 HTML 用于调试
                try:
                    content = await page.content()
                    
                    # 检查是否是旧版 Cloudflare Challenge
                    content_lower = content.lower()
                    if 'cf-challenge' in content_lower or 'jschl-answer' in content_lower:
                        logger.warning("⚠️  Detected OLD-STYLE Cloudflare challenge (not Turnstile)")
                        logger.warning("⚠️  CapSolver may not support this type")
                        with open('cloudflare_challenge_page.html', 'w', encoding='utf-8') as f:
                            f.write(content)
                        logger.info("💾 Saved page HTML to cloudflare_challenge_page.html")
                    else:
                        with open('cloudflare_page_debug.html', 'w', encoding='utf-8') as f:
                            f.write(content)
                        logger.info("💾 Saved page HTML to cloudflare_page_debug.html")
                    
                    # 也保存截图
                    try:
                        await page.screenshot(path='cloudflare_page_debug.png', full_page=True)
                        logger.info("📸 Saved screenshot to cloudflare_page_debug.png")
                    except:
                        pass
                        
                except Exception as e:
                    logger.warning(f"Failed to save debug files: {e}")
                
                logger.error("❌ Could not find Cloudflare Turnstile sitekey")
                logger.error("💡 Possible reasons:")
                logger.error("💡   1. Old-style Cloudflare challenge (not Turnstile)")
                logger.error("💡   2. Challenge loads very slowly")
                logger.error("💡   3. Different challenge type")
                logger.error("💡 Fallback solution: Run 'python3 get_cookies_now.py' to manually solve")
                return False
            
            logger.info(f"📝 Found sitekey: {sitekey}")
            
            # 调用 CapSolver API（使用 REST API）
            logger.info("🚀 Calling CapSolver API...")
            
            import requests
            import time
            
            # 创建任务
            create_task_url = "https://api.capsolver.com/createTask"
            task_data = {
                "clientKey": capsolver.api_key,
                "task": {
                    "type": "AntiTurnstileTaskProxyLess",
                    "websiteURL": page_url,
                    "websiteKey": sitekey,
                }
            }
            
            response = requests.post(create_task_url, json=task_data, timeout=30)
            response_data = response.json()
            
            if response_data.get('errorId', 0) != 0:
                logger.error(f"❌ CapSolver create task failed: {response_data.get('errorDescription', 'Unknown error')}")
                return False
            
            task_id = response_data.get('taskId')
            if not task_id:
                logger.error("❌ CapSolver did not return taskId")
                return False
            
            logger.info(f"📝 Task created: {task_id}")
            
            # 轮询获取结果
            get_result_url = "https://api.capsolver.com/getTaskResult"
            max_attempts = 60  # 最多等待 2 分钟
            
            for attempt in range(max_attempts):
                time.sleep(2)  # 每 2 秒查询一次
                
                result_data = {
                    "clientKey": capsolver.api_key,
                    "taskId": task_id
                }
                
                result_response = requests.post(get_result_url, json=result_data, timeout=30)
                result = result_response.json()
                
                status = result.get('status', '')
                
                if status == 'ready':
                    solution = result.get('solution', {})
                    token = solution.get('token')
                    
                    if not token:
                        logger.error("❌ CapSolver returned ready but no token")
                        return False
                    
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
                    break
                    
                elif status == 'failed':
                    logger.error(f"❌ CapSolver task failed: {result.get('errorDescription', 'Unknown error')}")
                    return False
                    
                elif status == 'processing':
                    if attempt % 5 == 0:  # 每 10 秒打印一次进度
                        logger.info(f"⏳ Waiting for CapSolver to solve... ({attempt * 2}s)")
                else:
                    logger.debug(f"Status: {status}")
            
            if status != 'ready':
                logger.error("❌ CapSolver timeout waiting for solution")
                return False
            
            # 验证是否成功
            if not await self._detect_cloudflare_challenge(page):
                logger.info("✅ Cloudflare challenge solved successfully!")
                # 保存 cookies 供后续使用
                await self._save_cookies()
                return True
            else:
                logger.warning("⚠️  Challenge still present after solving")
                return False
        
        except Exception as e:
            logger.error(f"❌ Error solving Cloudflare challenge: {e}", exc_info=True)
            return False
    
    async def _init_browser(self):
        """
        初始化浏览器
        
        支持两种模式：
        1. Camoufox 反检测浏览器（默认，可以绕过 Cloudflare Turnstile）
        2. Playwright Chromium（备用）
        """
        if self.context is not None:
            return  # 已初始化
        
        try:
            if self.use_camoufox:
                await self._init_camoufox_browser()
            else:
                await self._init_playwright_browser()
                
        except Exception as e:
            logger.error(f"Failed to initialize browser: {e}")
            raise
    
    def _parse_proxy_url(self, proxy_url: str) -> dict:
        """
        解析代理 URL 为 Playwright/Camoufox 格式
        
        支持格式:
        - http://host:port
        - http://username:password@host:port
        - socks5://host:port
        - socks5://username:password@host:port
        
        Returns:
            dict: {"server": "...", "username": "...", "password": "..."}
        """
        from urllib.parse import urlparse
        
        parsed = urlparse(proxy_url)
        
        proxy_config = {
            "server": f"{parsed.scheme}://{parsed.hostname}:{parsed.port}"
        }
        
        if parsed.username:
            proxy_config["username"] = parsed.username
        if parsed.password:
            proxy_config["password"] = parsed.password
        
        return proxy_config
    
    async def _init_camoufox_browser(self):
        """
        使用 Camoufox 反检测浏览器初始化
        
        Camoufox 是一个基于 Firefox 的反检测浏览器，专门设计用于绕过反爹虫检测。
        它将 Playwright 的所有内部 Page Agent 代码沙箱化并隔离，使网站无法通过 JavaScript 检测 Playwright。
        
        关键配置：
        - disable_coop=True: 允许点击跨域 iframe 中的 Turnstile checkbox
        - humanize=True: 人性化鼠标移动，模拟真实用户
        - os="macos": 生成 macOS 的指纹信息
        - proxy: 代理配置（可选，但强烈推荐使用 residential proxy）
        - geoip=True: 自动根据代理 IP 设置地理位置和时区
        """
        logger.info("🦊 Initializing Camoufox anti-detect browser...")
        
        try:
            # 准备启动参数
            launch_kwargs = {
                "headless": self.headless,
                # 关键：允许点击跨域 iframe 中的 Turnstile checkbox
                "disable_coop": True,
                # 人性化鼠标移动
                "humanize": True,
                # 使用 macOS 指纹（匹配当前系统）
                "os": "macos",
                # 设置窗口大小
                "window": (1920, 1080),
                # 语言设置
                "locale": "zh-CN",
            }
            
            # 🌐 配置代理（如果提供）
            if self.proxy_url:
                proxy_config = self._parse_proxy_url(self.proxy_url)
                launch_kwargs["proxy"] = proxy_config
                # 启用 geoip 自动根据代理 IP 设置地理位置和时区
                launch_kwargs["geoip"] = True
                logger.info(f"🌐 Proxy configured: {proxy_config['server']}")
                logger.info("🌍 GeoIP enabled: will auto-set timezone and location based on proxy IP")
            
            # 创建 Camoufox 上下文管理器
            self._camoufox_context = AsyncCamoufox(**launch_kwargs)
            
            # 启动浏览器并获取上下文
            self.browser = await self._camoufox_context.__aenter__()
            
            # Camoufox 返回的 browser 实际上是一个 BrowserContext
            # 所以直接使用它作为 context
            self.context = self.browser
            
            logger.info("✅ Camoufox browser initialized successfully")
            logger.info("🛡️  Anti-detect features: fingerprint spoofing, CDP hiding, human-like behavior")
            
            # 尝试加载 cookies（如果存在）
            await self._load_cookies()
            
        except Exception as e:
            logger.error(f"❌ Failed to initialize Camoufox: {e}")
            logger.info("🔄 Falling back to Playwright Chromium...")
            self.use_camoufox = False
            await self._init_playwright_browser()
    
    async def _init_playwright_browser(self):
        """使用 Playwright Chromium 初始化（备用方案）"""
        logger.info("🌐 Initializing Playwright Chromium browser...")

        try:
            if self._playwright is None:
                self._playwright = await async_playwright().start()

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
                        self.browser = await self._playwright.chromium.launch(**launch_options)
                        logger.info(f"Successfully launched system Chrome from {chrome_path}")
                        browser_launched = True
                        break
                    except Exception as e:
                        logger.warning(f"Failed to launch Chrome from {chrome_path}: {e}")

            # 如果系统 Chrome 失败，尝试 Playwright Chromium
            if not browser_launched:
                try:
                    launch_options.pop("executable_path", None)
                    self.browser = await self._playwright.chromium.launch(**launch_options)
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
                locale='zh-CN',
            )

            # 注入反检测脚本（隐藏 Playwright 特征）
            await self.context.add_init_script("""
                // 删除 webdriver 标记
                Object.defineProperty(navigator, 'webdriver', {
                    get: () => undefined
                });
                
                // 伪装 Chrome 插件
                Object.defineProperty(navigator, 'plugins', {
                    get: () => [1, 2, 3, 4, 5]
                });
                
                // 伪装语言
                Object.defineProperty(navigator, 'languages', {
                    get: () => ['zh-CN', 'zh', 'en']
                });
                
                // 删除自动化标记
                delete window.cdc_adoQpoasnfa76pfcZLmcfl_Array;
                delete window.cdc_adoQpoasnfa76pfcZLmcfl_Promise;
                delete window.cdc_adoQpoasnfa76pfcZLmcfl_Symbol;
            """)

            # 尝试加载 cookies（如果存在）
            await self._load_cookies()

            logger.info("✅ Playwright Chromium browser initialized")

        except Exception:
            if self.context:
                try:
                    await self.context.close()
                except Exception:
                    pass
                self.context = None

            if self.browser:
                try:
                    await self.browser.close()
                except Exception:
                    pass
                self.browser = None

            if self._playwright:
                try:
                    await self._playwright.stop()
                except Exception:
                    pass
                self._playwright = None

            raise
    
    def _get_db_connection(self):
        """
        获取直接的 pymysql 连接（绕过 SQLAlchemy 连接池，避免长时间操作时连接断开）
        
        支持 SSH 隧道连接（本地开发时使用）
        
        Returns:
            pymysql connection 或 None
        """
        try:
            import pymysql
            from app.config import get_settings
            
            settings = get_settings()
            # Parse connection string: mysql+pymysql://user:pass@host:port/database
            url = settings.db_url.replace("mysql+pymysql://", "")
            user_pass, host_db = url.split("@")
            user, password = user_pass.split(":", 1)
            password = password.replace("%40", "@")  # URL-encoded @
            host_port, database = host_db.split("/", 1)
            if ":" in host_port:
                host, port = host_port.split(":")
                port = int(port)
            else:
                host = host_port
                port = 3306
            
            # 检查是否需要 SSH 隧道
            connect_host = host
            connect_port = port
            
            if settings.use_ssh_tunnel:
                # 使用 SSH 隧道
                if self._ssh_tunnel is None or not self._ssh_tunnel.is_active:
                    try:
                        from sshtunnel import SSHTunnelForwarder
                        
                        logger.info(f"Creating SSH tunnel to {settings.ssh_host}:{settings.ssh_port}...")
                        self._ssh_tunnel = SSHTunnelForwarder(
                            (settings.ssh_host, settings.ssh_port),
                            ssh_username=settings.ssh_user,
                            ssh_pkey=settings.ssh_pkey,
                            ssh_private_key_password=settings.ssh_passphrase,
                            remote_bind_address=(host, port),
                            local_bind_address=('127.0.0.1', 0)  # 自动选择可用端口
                        )
                        self._ssh_tunnel.start()
                        logger.info(f"SSH tunnel established, local port: {self._ssh_tunnel.local_bind_port}")
                    except ImportError:
                        logger.warning("sshtunnel package not installed, falling back to direct connection")
                        logger.warning("Install with: pip install sshtunnel")
                        # Fall back to direct connection
                        pass
                    except Exception as e:
                        logger.warning(f"Failed to create SSH tunnel, falling back to direct connection: {e}")
                        # Fall back to direct connection
                        pass
                
                if self._ssh_tunnel and self._ssh_tunnel.is_active:
                    connect_host = '127.0.0.1'
                    connect_port = self._ssh_tunnel.local_bind_port
            
            conn = pymysql.connect(
                host=connect_host,
                port=connect_port,
                user=user,
                password=password,
                database=database,
                charset='utf8mb4',
                connect_timeout=30,  # Increased timeout
                read_timeout=300,    # 5 minutes for long operations
                write_timeout=300,   # 5 minutes for long operations
                autocommit=True
            )
            return conn
        except Exception as e:
            logger.warning(f"Failed to create direct DB connection: {e}")
            return None
    
    def _check_url_exists(self, url: str, db=None) -> bool:
        """
        检查 URL 是否已存在于数据库中
        
        使用直接的 pymysql 连接，避免 SQLAlchemy session 在长时间操作中超时断开。
        
        Args:
            url: 职位 URL
            db: 忽略此参数（保留以兼容旧代码）
        
        Returns:
            True 如果已存在，False 如果不存在
        """
        import hashlib
        
        conn = None
        try:
            conn = self._get_db_connection()
            if conn is None:
                return False
            
            url_hash = hashlib.md5(url.encode('utf-8')).hexdigest()
            
            with conn.cursor() as cursor:
                cursor.execute(
                    "SELECT id FROM jobs WHERE url_hash = %s LIMIT 1",
                    (url_hash,)
                )
                existing = cursor.fetchone()
                return existing is not None
                
        except Exception as e:
            logger.warning(f"Error checking URL existence: {e}")
            return False
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass
    
    def _check_urls_exist_batch(self, urls: List[str]) -> set:
        """
        批量检查多个 URL 是否已存在于数据库中
        
        一次查询检查多个 URL，避免逐个查询浪费数据库连接。
        在解析详情（特别是 LLM 解析）之前调用，可大幅节省 API 调用。
        
        Args:
            urls: URL 列表
        
        Returns:
            set: 已存在的 URL 集合
        """
        import hashlib
        
        if not urls:
            return set()
        
        conn = None
        existing_urls = set()
        
        try:
            conn = self._get_db_connection()
            if conn is None:
                logger.warning("Failed to get DB connection for batch URL check")
                return set()
            
            # 计算所有 URL 的 hash
            url_hash_map = {
                hashlib.md5(url.encode('utf-8')).hexdigest(): url 
                for url in urls
            }
            hashes = list(url_hash_map.keys())
            
            # 批量查询（每次最多 100 个，避免 SQL 太长）
            batch_size = 100
            for i in range(0, len(hashes), batch_size):
                batch_hashes = hashes[i:i + batch_size]
                placeholders = ','.join(['%s'] * len(batch_hashes))
                
                with conn.cursor() as cursor:
                    cursor.execute(
                        f"SELECT url_hash FROM jobs WHERE url_hash IN ({placeholders})",
                        tuple(batch_hashes)
                    )
                    results = cursor.fetchall()
                    
                    # 将找到的 hash 对应回 URL
                    for row in results:
                        found_hash = row[0]
                        if found_hash in url_hash_map:
                            existing_urls.add(url_hash_map[found_hash])
            
            logger.info(f"Batch URL check: {len(urls)} URLs, {len(existing_urls)} already exist")
            return existing_urls
                
        except Exception as e:
            logger.warning(f"Error in batch URL check: {e}")
            return set()
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass
    
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
        max_retries: int = 3,
        fetch_detail: bool = True,  # 默认启用深度解析，进入详情页提取完整JD
        db = None,  # 可选的数据库 Session，用于提前检测重复（已弃用，使用 check_duplicate）
        check_duplicate: bool = True,  # 是否在解析前检查重复
        save_batch_size: int = 10,  # 每解析多少个保存一次数据库（0 表示不自动保存）
    ) -> List[JobItem]:
        """
        使用 Playwright 抓取电鸭招聘列表（使用正确的招聘频道）
        
        🚀 优化说明：
        1. 解析前批量检查重复：先提取所有帖子 URL，一次性查询数据库，过滤已存在的
        2. 批量保存：每解析 save_batch_size 个职位就保存一次，避免全部解析完才发现中途出错
        3. 节省 LLM 调用：重复的职位不会进入详情页解析，大幅减少 LLM API 调用
        
        Args:
            keyword: 搜索关键词
            city: 城市筛选
            page: 页码
            max_retries: 最大重试次数
            fetch_detail: 是否进入详情页深度解析（提取完整JD、联系方式等），默认True
            db: 已弃用，保留以兼容旧代码
            check_duplicate: 是否在解析前批量检查重复，默认True
            save_batch_size: 每解析多少个保存一次数据库，默认10（0 表示不自动保存）
        
        Returns:
            JobItem 列表
        """
        jobs = []
        skipped_duplicate = 0
        saved_count = 0
        pending_jobs = []  # 待保存的 job 列表
        
        try:
            await self._init_browser()
            
            # 使用正确的招聘频道URL
            if page > 1:
                url = f"{self.JOBS_CHANNEL_URL}?page={page}"
            else:
                url = self.JOBS_CHANNEL_URL
            
            logger.info(f"Fetching Eleduck jobs from page {page}: {url}")
            
            # 创建新页面
            page_obj = await self.context.new_page()
            
            try:
                # 先访问首页建立session（避免403）
                logger.info("📡 Step 1: Visiting homepage...")
                try:
                    await page_obj.goto(self.SOURCE_URL, wait_until='domcontentloaded', timeout=15000)
                except Exception as e:
                    logger.warning(f"Homepage load timeout: {e}")
                
                await asyncio.sleep(1)
                
                # 访问招聘页面（带重试）
                max_page_retries = 3
                page_loaded = False
                
                for page_retry in range(max_page_retries):
                    logger.info(f"📡 Step 2: Visiting jobs page (attempt {page_retry + 1}/{max_page_retries})...")
                    
                    try:
                        await page_obj.goto(url, wait_until='domcontentloaded', timeout=15000)
                        page_loaded = True
                        break
                    except Exception as e:
                        logger.warning(f"Page load error: {e}")
                        
                        # 检查是否是 Cloudflare 验证失败
                        if page_retry < max_page_retries - 1:
                            logger.info("🔄 Retrying page load...")
                            await asyncio.sleep(3)
                            # 尝试刷新
                            try:
                                await page_obj.reload(wait_until='domcontentloaded', timeout=15000)
                            except:
                                pass
                
                if not page_loaded:
                    logger.error("❌ Failed to load page after retries")
                    return []
                
                # 额外等待确保内容渲染
                await asyncio.sleep(3)
                
                    # 🔒 检测并解决 Cloudflare 验证（在页面加载后立即检测）
                retry_count = 0
                max_cf_retries = 3
                
                while retry_count < max_cf_retries:
                    # 检测 Cloudflare
                    is_cloudflare = await self._detect_cloudflare_challenge(page_obj)
                    
                    if not is_cloudflare:
                        logger.info("✅ No Cloudflare challenge detected, proceeding...")
                        break
                    
                    logger.warning(f"⚠️  Cloudflare challenge detected (attempt {retry_count + 1}/{max_cf_retries})")
                    
                    # 🦊 如果使用 Camoufox，尝试自动解决 Turnstile
                    if self.use_camoufox:
                        logger.info("🦊 Camoufox detected, attempting automatic Turnstile solve...")
                        solved = await self._solve_turnstile_verification(page_obj, max_wait=60)
                        
                        if solved:
                            logger.info("✅ Turnstile verification solved with Camoufox!")
                            break
                        else:
                            logger.warning("⚠️  Camoufox failed to solve Turnstile, trying other methods...")
                    
                    # 🚀 尝试使用 CapSolver 自动解决
                    if self._capsolver_enabled:
                        logger.info("🔑 CapSolver is enabled, attempting automatic solve...")
                        solved = await self._solve_cloudflare_with_capsolver(page_obj)
                        
                        if solved:
                            logger.info("✅ CapSolver successfully solved the challenge!")
                            break
                        else:
                            logger.warning("⚠️  CapSolver failed to solve, falling back to manual/wait method")
                    
                    # 如果 CapSolver 未启用或失败，尝试等待（非 headless 模式）
                    if not self.headless and not self.use_camoufox:  # Camoufox 已经尝试过了
                        # 非 headless 模式：等待用户手动完成验证或自动通过
                        logger.info("⏳ Non-headless mode: waiting for Cloudflare verification...")
                        logger.info("💡 Please manually click the verification checkbox if it appears")
                        logger.info("💡 Or wait for automatic verification (may take 30-60 seconds)")
                        
                        # 等待最多 60 秒让 Cloudflare 通过（自动或手动）
                        max_wait_time = 60
                        check_interval = 3
                        
                        for elapsed in range(0, max_wait_time, check_interval):
                            await asyncio.sleep(check_interval)
                            
                            # 检查是否通过
                            is_cloudflare = await self._detect_cloudflare_challenge(page_obj)
                            if not is_cloudflare:
                                logger.info(f"✅ Cloudflare verification passed! (after {elapsed + check_interval}s)")
                                break
                            else:
                                remaining = max_wait_time - elapsed - check_interval
                                if remaining > 0 and elapsed % 15 == 0:  # 每 15 秒打印一次
                                    logger.info(f"⏳ Still waiting... ({remaining}s remaining)")
                        
                        if not is_cloudflare:
                            break
                    
                    # Headless 模式或等待超时
                    retry_count += 1
                    
                    if retry_count < max_cf_retries:
                        logger.info(f"🔄 Retrying ({retry_count}/{max_cf_retries})...")
                        # 尝试刷新页面
                        try:
                            logger.info("🔄 Refreshing page...")
                            await page_obj.reload(wait_until='domcontentloaded', timeout=15000)
                            await asyncio.sleep(5)
                        except Exception as e:
                            logger.warning(f"Reload failed: {e}")
                            await asyncio.sleep(5)
                    else:
                        logger.error("❌ Cloudflare challenge cannot be bypassed")
                        logger.error("💡 解决方案：")
                        if self.headless:
                            logger.error("💡 1. 使用非 headless 模式: EleduckPlaywrightScraper(headless=False)")
                            logger.error("💡 2. Cloudflare 会在非 headless 模式下自动通过")
                        logger.error("💡 3. 或使用 cookies: python3 get_cookies_now.py")
                        return []
                
                # 提取所有职位
                posts = await self._extract_posts(page_obj)
                
                logger.info(f"Found {len(posts)} posts on page {page}")
                
                # 🚀 优化1：批量检查重复（在解析前！）
                existing_urls = set()
                if check_duplicate and posts:
                    all_urls = [post.get('url', '') for post in posts if post.get('url')]
                    existing_urls = self._check_urls_exist_batch(all_urls)
                    if existing_urls:
                        logger.info(f"🔍 Pre-check: {len(existing_urls)}/{len(all_urls)} URLs already in DB, will skip")
                
                # 过滤掉已存在的帖子
                posts_to_process = []
                for post_data in posts:
                    post_url = post_data.get('url', '')
                    if post_url in existing_urls:
                        skipped_duplicate += 1
                        logger.debug(f"Skipped duplicate (batch check): {post_data.get('title', '')[:30]}...")
                    else:
                        posts_to_process.append(post_data)
                
                logger.info(f"📋 After dedup: {len(posts_to_process)} posts to process, {skipped_duplicate} skipped")
                
                # 解析每个职位（只处理非重复的）
                for idx, post_data in enumerate(posts_to_process):
                    try:
                        post_url = post_data.get('url', '')
                        
                        # 如果需要深度解析，进入详情页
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
                            
                            # 🚀 优化2：每 save_batch_size 个保存一次数据库
                            if save_batch_size > 0 and len(pending_jobs) >= save_batch_size:
                                batch_saved = await self.save_jobs_to_db(pending_jobs)
                                saved_count += batch_saved
                                logger.info(f"💾 Batch save: {batch_saved}/{len(pending_jobs)} jobs saved (total: {saved_count})")
                                pending_jobs = []  # 清空待保存列表
                                
                    except Exception as e:
                        logger.warning(f"Failed to parse post: {e}")
                        continue
                
                # 保存剩余的 jobs
                if save_batch_size > 0 and pending_jobs:
                    batch_saved = await self.save_jobs_to_db(pending_jobs)
                    saved_count += batch_saved
                    logger.info(f"💾 Final batch save: {batch_saved}/{len(pending_jobs)} jobs saved (total: {saved_count})")
                
                if skipped_duplicate > 0:
                    logger.info(f"✅ Skipped {skipped_duplicate} duplicates (saved LLM calls!)")
                logger.info(f"✅ Extracted {len(jobs)} new jobs from Eleduck page {page}, saved {saved_count} to DB")
                
            finally:
                await page_obj.close()
            
            # 速率限制
            await asyncio.sleep(self.RATE_LIMIT)
            
        except Exception as e:
            logger.error(f"Error fetching Eleduck with Playwright: {e}", exc_info=True)
            # 如果出错，尝试保存已解析的 jobs
            if save_batch_size > 0 and pending_jobs:
                batch_saved = await self.save_jobs_to_db(pending_jobs)
                saved_count += batch_saved
                logger.info(f"💾 Error recovery: saved {batch_saved} pending jobs before exit")
        
        return jobs
    
    async def _extract_posts(self, page: Page) -> List[Dict[str, Any]]:
        """从页面提取职位数据"""
        posts = []
        
        try:
            # 等待职位列表加载
            logger.info("⏳ Waiting for job posts to load...")
            try:
                await page.wait_for_selector('.post-item', timeout=60000)
            except Exception as e:
                logger.error(f"❌ Failed to load job posts: {e}")
                logger.error("💡 Cloudflare 验证失败！")
                logger.error("💡 解决方案：运行 python3 get_cookies_now.py 获取 cookies")
                logger.error("💡 然后 cookies 会自动加载，headless 模式也能正常工作")
                raise
            
            # 提取所有职位元素
            post_elements = await page.query_selector_all('.post-item')
            
            logger.info(f"Found {len(post_elements)} post elements")
            
            for element in post_elements:
                try:
                    # 提取标题和链接（从 h2.post-title a）
                    title_elem = await element.query_selector('.post-title a')
                    
                    if not title_elem:
                        continue
                    
                    title = await title_elem.inner_text()
                    href = await title_elem.get_attribute('href')
                    
                    if not title or not href:
                        continue
                    
                    # 检查是否有"招聘"标签或类别标识
                    category_elem = await element.query_selector('.category, .tag, [class*="category"], [class*="tag"]')
                    category_text = ""
                    if category_elem:
                        category_text = await category_elem.inner_text()
                    
                    # 提取内容（如果有）
                    content = ""
                    content_elem = await element.query_selector('.body, .content, [class*="content"]')
                    if content_elem:
                        content = await content_elem.inner_text()
                    
                    # 构建完整 URL
                    post_url = urljoin(self.SOURCE_URL, href)
                    post_id = href.split('/')[-1]
                    
                    # 提取发布时间（从元素中找时间信息）
                    pub_time_text = ""
                    time_elem = await element.query_selector('time, .time, [class*="time"], [class*="date"]')
                    if time_elem:
                        pub_time_text = await time_elem.inner_text()
                    else:
                        # 尝试从整个元素文本中提取
                        full_text = await element.inner_text()
                        # 查找"发布于"后面的时间
                        time_match = re.search(r'发布于\s*(.*?)(?:\n|$)', full_text)
                        if time_match:
                            pub_time_text = time_match.group(1).strip()
                    
                    posts.append({
                        'id': post_id,
                        'title': title.strip(),
                        'url': post_url,
                        'content': content.strip() if content else title.strip(),
                        'category': category_text.strip() if category_text else "",
                        'pub_time_text': pub_time_text,  # 添加发布时间文本
                    })
                    
                    logger.debug(f"Extracted post: {title[:50]}...")
                
                except Exception as e:
                    logger.debug(f"Error extracting post element: {e}")
                    continue
        
        except Exception as e:
            logger.error(f"Error extracting posts from page: {e}")
        
        return posts
    
    def _parse_post_data(self, post_data: Dict[str, Any]) -> Optional[JobItem]:
        """解析职位数据"""
        try:
            title = post_data.get('title', '').strip()
            url = post_data.get('url', '')
            post_id = post_data.get('id', '')
            content = post_data.get('content', '')
            pub_time_text = post_data.get('pub_time_text', '')
            
            if not title or not url:
                return None
            
            # 过滤非招聘帖
            if not self._is_job_post(title):
                return None
            
            # 提取公司名
            company = self._extract_company_from_title(title)
            
            # 提取城市
            city = self._extract_city_from_text(title + " " + content)
            
            # 提取薪资
            salary_info = self._extract_salary(title + " " + content)
            
            # 判断是否远程
            is_remote = any(kw in title.lower() or kw in content.lower() 
                          for kw in ['远程', 'remote', '在家'])
            
            # 提取技能
            combined_text = title + " " + content
            skills = self.extract_skills(combined_text)
            
            # 提取经验和学历要求
            experience_required = self._extract_experience_required(content)
            education_required = self._extract_education_required(content)
            
            # 清理标题
            clean_title = self._clean_job_title(title, company)
            
            # 解析发布时间
            pub_date = self._parse_relative_time(pub_time_text) if pub_time_text else datetime.now()
            
            return JobItem(
                title=clean_title or title,
                raw_title=title,
                company=company or "未知公司",
                url=url,
                source=self.SOURCE_NAME,
                city=city,
                salary_min=salary_info.get('min'),
                salary_max=salary_info.get('max'),
                salary_raw=salary_info.get('raw'),
                description=content,
                is_remote=is_remote,
                remote_type="远程" if is_remote else None,
                skills=skills,
                source_id=post_id,
                experience_required=experience_required,
                education_required=education_required,
                pub_date=pub_date,  # 添加发布时间
            )
            
        except Exception as e:
            logger.error(f"Error parsing post data: {e}", exc_info=True)
            return None
    
    def _is_job_post(self, title: str) -> bool:
        """
        判断是否是招聘帖子
        
        注意：由于使用的是 jobs-channel 招聘频道，大部分帖子都是招聘，
        所以采用宽松策略，只排除明显不是招聘的帖子
        """
        title_lower = title.lower()
        
        # 极少数需要排除的关键词（在招聘频道中出现的非招聘帖）
        exclude_keywords = [
            "咨询", "请教", "求助", "建议", "讨论", "分享",
            "有没有", "怎么办", "如何", "吐槽",
        ]
        
        # 如果标题很短且包含排除关键词，可能不是招聘
        if len(title) < 15 and any(kw in title_lower for kw in exclude_keywords):
            return False
        
        # 招聘频道的帖子默认都是招聘（宽松策略）
        # 只要不是明显的讨论帖，都认为是招聘
        return True
    
    def _extract_company_from_title(self, title: str) -> Optional[str]:
        """从标题提取公司名"""
        # Pattern 1: [公司名] or 【公司名】
        bracket_match = re.search(r'[\[【]([^\]】]+)[\]】]', title)
        if bracket_match:
            company = bracket_match.group(1).strip()
            if self._is_valid_company(company):
                return company
        
        # Pattern 2: 公司名 + 招聘
        company_match = re.search(r'^([^\s\[【（(]{2,15})\s*(?:招聘|诚聘|急招)', title)
        if company_match:
            company = company_match.group(1).strip()
            if self._is_valid_company(company):
                return company
        
        return None
    
    def _is_valid_company(self, name: str) -> bool:
        """验证公司名是否有效
        
        排除以下情况：
        1. 空值或太短/太长
        2. 分类前缀（社区帖子、精选职位推荐等）
        3. 城市名称（杭州、北京等）
        4. 职位相关词汇
        5. 工作模式词汇
        """
        if not name or len(name) < 2:
            return False
        
        # 公司名太长可能是描述而非公司名
        if len(name) > 30:
            return False
        
        # 分类前缀不是公司名
        category_prefixes = {
            "社区帖子", "社区帖子招聘", "精选职位推荐", "简历智能匹配",
            "未知公司", "未知", "社区"
        }
        if name in category_prefixes:
            return False
        
        # 城市名称不是公司名
        cities = {
            # 一线城市
            "北京", "上海", "深圳", "广州",
            # 新一线城市
            "杭州", "成都", "南京", "武汉", "西安", "苏州", "重庆", "天津",
            "郑州", "长沙", "东莞", "佛山", "宁波", "青岛", "沈阳",
            # 其他省会和主要城市
            "合肥", "厦门", "福州", "昆明", "济南", "大连", "无锡", "珠海", "贵阳", "长春",
            "太原", "南昌", "南宁", "海口", "三亚", "兰州", "乌鲁木齐", "呼和浩特", "惠州",
            # 特殊地区
            "海外", "欧洲", "北美", "东南亚", "新加坡", "香港", "台湾", "日本", "美国",
            "广东", "浙江", "江苏",  # 省份名
        }
        if name in cities:
            return False
        
        # 职位相关词汇不是公司名
        job_keywords = ["招聘", "工程师", "开发", "设计师", "实习", "产品经理", "运营"]
        if any(word in name for word in job_keywords):
            return False
        
        # 工作模式不是公司名
        work_mode_keywords = ["远程", "兼职", "全职", "坐班", "在家", "居家", "可远程", "可兼职"]
        if any(word in name for word in work_mode_keywords):
            return False
        
        # 推广相关词汇不是公司名
        promo_keywords = ["免费推荐", "付费推荐", "付费置顶", "急招", "进度更新"]
        if any(word in name for word in promo_keywords):
            return False
        
        return True
    
    def _extract_city_from_text(self, text: str) -> Optional[str]:
        """从文本提取城市"""
        # 扩展的城市列表，包括国内主要城市和特殊地区标识
        cities = [
            # 一线城市
            "北京", "上海", "深圳", "广州",
            # 新一线城市
            "杭州", "成都", "南京", "武汉", "西安", "苏州", "重庆", "天津",
            "郑州", "长沙", "东莞", "佛山", "宁波", "青岛", "沈阳",
            # 其他省会和主要城市
            "合肥", "厦门", "福州", "昆明", "济南", "大连", "无锡", "珠海", "贵阳", "长春",
            "太原", "南昌", "南宁", "海口", "三亚", "兰州", "乌鲁木齐", "呼和浩特",
            # 特殊地区标识
            "海外", "欧洲", "北美", "东南亚", "新加坡", "香港", "台湾", "日本", "美国",
        ]
        for city in cities:
            if city in text:
                return city
        # 检查特殊标记
        if "其他" in text and ("城市" in text or "地区" in text):
            return "其他"
        return None
    
    def _extract_salary(self, text: str) -> Dict[str, Any]:
        """
        提取薪资信息，支持多种货币
        
        支持格式：
        - 人民币: 15k-25k, 15-25K, 20-45K, 年薪20-40W, 年薪¥20-40W
        - 美金: 4000-6000U, $2500-$3000, 4000-6000USD, $4000-$6000
        - 欧元: 3000-5000€, 3000-5000EUR
        
        解析优先级（从高到低）：
        1. 带明确单位的格式（年薪¥XXW, $XXX, XXXU）
        2. K格式（XXK-XXK）
        3. 纯数字范围
        4. 时薪格式（需要明确的时薪标记）
        """
        # 预处理：移除时间指示器，避免将"X小时前"误识别为薪资
        # 例如："发布于 大约 11 小时前" -> 移除 "11 小时前"
        text = re.sub(r'\d+\s*(?:小时|分钟|秒|天|周|个月|年)前', '', text)
        text = re.sub(r'(?:大约|约)?\s*\d+\s*(?:hours?|minutes?|days?|weeks?|months?|years?)\s*ago', '', text, flags=re.IGNORECASE)
        
        # 初始化返回值
        result = {
            'min': None,
            'max': None,
            'raw': None,
            'currency': 'CNY',  # 默认人民币
        }
        
        # === 优先级1: 带明确单位的格式 ===
        
        # 模式1a: 人民币万 - 年薪¥20-40W, 年薪20-40W, 20-40万 (W/万 通常表示年薪)
        # 这个模式应该最先检查，因为它有明确的年薪标记
        wan_pattern = r'(?:年薪[¥￥]?)?(\d+)\s*[-–~至到]\s*(\d+)\s*[wW万]'
        match = re.search(wan_pattern, text)
        if match:
            min_val = int(match.group(1)) * 10000
            max_val = int(match.group(2)) * 10000
            # 验证：min 应该小于 max
            if min_val <= max_val:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'CNY'
                result['period'] = 'annual'
                return result
        
        # 模式1b: 美金月薪 - 4000-6000U, 4000-6000USD, 5000U–15000U
        usd_pattern1 = r'(\d+)\s*U?\s*[-–~至到]\s*(\d+)\s*(?:U|USD)\b(?!/[时h])'
        match = re.search(usd_pattern1, text, re.IGNORECASE)
        if match:
            min_val = int(match.group(1))
            max_val = int(match.group(2))
            if min_val <= max_val:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'USD'
                return result
        
        # 模式1c: 美金 - $2500-$3000, $4000-$6000
        usd_pattern2 = r'\$\s*(\d+)\s*[-–~至到]\s*\$?\s*(\d+)'
        match = re.search(usd_pattern2, text)
        if match:
            min_val = int(match.group(1))
            max_val = int(match.group(2))
            if min_val <= max_val:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'USD'
                return result
        
        # 模式1d: 欧元 - 3000-5000€, 3000-5000EUR
        eur_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)\s*(?:€|EUR)(?:/[月年])?'
        match = re.search(eur_pattern, text, re.IGNORECASE)
        if match:
            min_val = int(match.group(1))
            max_val = int(match.group(2))
            if min_val <= max_val:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'EUR'
                return result
        
        # === 优先级2: K格式 ===
        
        # 模式2: 人民币K - 15k-25k, 15-25k, 15K-25K, 20-45K
        cny_pattern = r'(\d+)\s*[kK]?\s*[-–~至到]\s*(\d+)\s*[kK]'
        match = re.search(cny_pattern, text)
        if match:
            min_val = int(match.group(1)) * 1000
            max_val = int(match.group(2)) * 1000
            if min_val <= max_val:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'CNY'
                return result
        
        # === 优先级3: 带时薪标记的格式（要求有明确的货币单位） ===
        
        # 模式3a: 明确的时薪格式 - 15-30u/时, $15-30/h
        # 要求有明确的货币单位（u/U/$）+ 时间单位
        hourly_explicit_pattern = r'(\d+)\s*(?:u|U|\$|元|¥)\s*[-–~至到]\s*(\d+)\s*(?:u|U|\$|元|¥)?\s*(?:/|\s*)(?:小时|时|h|hour)'
        match = re.search(hourly_explicit_pattern, text, re.IGNORECASE)
        if match:
            min_val = int(match.group(1))
            max_val = int(match.group(2))
            # 验证：min 应该小于 max，且值合理（时薪通常在10-500之间）
            if min_val <= max_val and 5 <= min_val <= 1000:
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['period'] = 'hourly'
                if 'u' in match.group(0).lower() or '$' in match.group(0):
                    result['currency'] = 'USD'
                return result
        
        # 模式3b: 单值时薪 - 50元/时, 100U/h, 时薪¥80
        # 要求有明确的货币单位或"时薪"前缀，避免匹配"XX 小时前"这种时间表述
        hourly_single_pattern = r'(?:时薪[¥￥]?|[¥￥]|元|u|U|\$)(\d+)\s*(?:/|\s*)(?:小时|时|h)'
        match = re.search(hourly_single_pattern, text, re.IGNORECASE)
        if match:
            single_val = int(match.group(1))
            # 检查后面是否有"前"字，如果有则是时间表述不是薪资
            after_match = text[match.end():match.end()+5] if match.end() < len(text) else ""
            if '前' not in after_match and 5 <= single_val <= 1000:
                result['min'] = single_val
                result['max'] = single_val
                result['raw'] = match.group(0)
                result['period'] = 'hourly'
                if 'u' in match.group(0).lower() or '$' in match.group(0):
                    result['currency'] = 'USD'
                return result
        
        # 模式3c: 时薪¥XX 格式（没有 /时 后缀）
        hourly_prefix_pattern = r'时薪[¥￥]?\s*(\d+)'
        match = re.search(hourly_prefix_pattern, text)
        if match:
            single_val = int(match.group(1))
            if 5 <= single_val <= 1000:
                result['min'] = single_val
                result['max'] = single_val
                result['raw'] = match.group(0)
                result['period'] = 'hourly'
                result['currency'] = 'CNY'
                return result
        
        # === 优先级4: 纯数字范围（最低优先级，需要更严格的验证） ===
        
        number_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)'
        match = re.search(number_pattern, text)
        if match:
            min_val = int(match.group(1))
            max_val = int(match.group(2))
            
            # 严格验证：
            # - min 必须小于等于 max
            # - 最小值不为0
            # - 最大值要大于3（排除 1-2, 1-3 等工作时间）
            # - 两个数不相等
            if min_val > max_val or min_val == 0 or max_val <= 3 or min_val == max_val:
                return result
            
            # 检查上下文，排除明显不是薪资的场景（工作时间、数量等）
            context = text[max(0, match.start()-15):min(len(text), match.end()+15)]
            non_salary_keywords = ['条', '个', '天', '周', '人', '次', '场', '页', '张', '份', '小时', '分钟', '年']
            if any(kw in context for kw in non_salary_keywords):
                return result
            
            # 判断是否是美金（通常美金月薪在1000-20000之间）
            if 1000 <= min_val <= 20000 and 1000 <= max_val <= 20000:
                context_wider = text[max(0, match.start()-30):min(len(text), match.end()+30)]
                if any(kw in context_wider.lower() for kw in ['usd', 'dollar', '美金', '美元', '$', 'u/月']):
                    result['min'] = min_val
                    result['max'] = max_val
                    result['raw'] = match.group(0)
                    result['currency'] = 'USD'
                    return result
            
            # 对于 5-100 范围的数字，假设是人民币K（月薪）
            if 5 <= min_val < 100 and 5 <= max_val <= 200:
                result['min'] = min_val * 1000
                result['max'] = max_val * 1000
                result['raw'] = match.group(0)
                result['currency'] = 'CNY'
                return result
        
        return result
    
    def _clean_job_title(self, title: str, company: Optional[str]) -> Optional[str]:
        """
        清理职位标题，提取真正的岗位名称
        
        电鸭标题格式：【免费推荐/全职远程】20K-30K/Product Designer/公共问题上报处理平台
        期望提取：Product Designer
        """
        clean_title = title
        
        # Step 1: 移除公司名
        if company:
            clean_title = clean_title.replace(f"[{company}]", "")
            clean_title = clean_title.replace(f"【{company}】", "")
            clean_title = clean_title.replace(company, "")
        
        # Step 2: 移除类别前缀（精选职位推荐、社区帖子招聘等）
        category_prefixes = ['精选职位推荐', '社区帖子招聘', '简历智能匹配', '社区帖子']
        for prefix in category_prefixes:
            if clean_title.startswith(prefix):
                clean_title = clean_title[len(prefix):]
                break
        
        # Step 3: 移除完整的【...】标签（循环直到没有）
        while True:
            new_title = re.sub(r'^【[^】]+】\s*', '', clean_title)
            if new_title == clean_title:
                break
            clean_title = new_title
        clean_title = clean_title.strip()
        
        # Step 4: 处理未闭合的【xxx/yyy/...模式
        # 例如：【免费推荐/全职/Product Designer/公共问题上报处理平台
        if clean_title.startswith('【') and '】' not in clean_title:
            clean_title = clean_title[1:]  # 去掉【
        
        # Step 5: 移除薪资部分（各种格式）
        salary_patterns = [
            r'(?:年薪)?[¥￥$]?\d+\s*[kKwW万U]?\s*[-–~至到]\s*\d+\s*[kKwW万U$]?(?:/[月年])?',  # 20K-30K, 年薪¥20-40W
            r'\$\s*\d+\s*[-–~至到]\s*\$?\s*\d+',  # $2500-$3000
        ]
        for pattern in salary_patterns:
            clean_title = re.sub(pattern, '', clean_title, flags=re.IGNORECASE)
        
        # Step 5.5: 清理开头和结尾的分隔符（移除薪资后可能留下 /设计师/...）
        clean_title = re.sub(r'^[/|｜\s]+', '', clean_title).strip()
        clean_title = re.sub(r'[/|｜\s]+$', '', clean_title).strip()
        
        # Step 6: 按 / 分割并提取岗位名称
        parts = self._smart_split_by_slash(clean_title)
        if parts:
            # 需要跳过的前缀关键词
            skip_keywords = {
                '免费推荐', '付费推荐', '全职', '兼职', '远程', '坐班', 
                '急招', '进度更新', '全职招聘', '兼职招聘', '外包招募',
                '海外', '欧洲', '美国', '东南亚', '全球', '可远程', '可兼职',
            }
            # 职位关键词
            job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试',
                           '全栈', '前端', '后端', '算法', '客户端', '负责人', '主管', '总监', '主任',
                           '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师', 'Designer', 
                           'Engineer', 'Developer', 'Manager']
            
            # 找到第一个看起来像职位名称的部分
            for part in parts:
                # 清理每个部分开头的分隔符
                part_clean = re.sub(r'^[/|｜\s]+', '', part).strip()
                # 跳过前缀关键词
                if part_clean in skip_keywords:
                    continue
                # 跳过太短的部分
                if len(part_clean) < 2:
                    continue
                # 如果包含职位关键词，直接返回
                if any(kw.lower() in part_clean.lower() for kw in job_keywords):
                    return part_clean
                # 如果长度合适且不是公司描述类的，也可以作为候选
                if 3 <= len(part_clean) <= 50 and not any(kw in part_clean for kw in ['公司', '团队', '平台', '初创']):
                    # 继续找，优先返回包含职位关键词的
                    continue
            
            # 如果没找到包含关键词的，返回第一个有效部分
            for part in parts:
                part_clean = re.sub(r'^[/|｜\s]+', '', part).strip()
                if part_clean in skip_keywords or len(part_clean) < 3:
                    continue
                # 跳过仅标签/工作模式的伪标题（如："（全职坐班）"）
                if re.match(r'^[（(【\[][^）)】\]]+[）)】\]]$', part_clean):
                    continue
                if part_clean in {'全职', '兼职', '远程', '坐班', '在家', '居家', '全职坐班', '远程兼职'}:
                    continue
                return part_clean
        
        # Step 7: 清理残留
        clean_title = re.sub(r'^[/|｜\s]+', '', clean_title).strip()
        clean_title = re.sub(r'[/|｜\s]+$', '', clean_title).strip()
        clean_title = re.sub(r'\s+', ' ', clean_title).strip()
        
        # Step 8: 验证结果是否为有效的职位名称
        # 如果结果只是一个标签（如"（全职坐班）"、"【远程】"），返回None
        if clean_title:
            # 检测只有标签的情况
            tag_only_patterns = [
                r'^[（(【\[]?[全职兼职远程坐班在家居家急招]+[）)】\]]?$',  # （全职坐班）
                r'^[（(【\[][^）)】\]]+[）)】\]]$',  # 只有括号包裹的短内容
            ]
            for pattern in tag_only_patterns:
                if re.match(pattern, clean_title):
                    return None  # 这只是一个标签，不是有效的职位名称
            
            # 检测太短的结果（少于3个字符可能不是有效职位）
            if len(clean_title) < 3:
                return None
            
            # 检测结果是否是工作模式而非职位
            work_mode_only = {'全职', '兼职', '远程', '坐班', '在家', '居家', '全职坐班', '远程兼职'}
            if clean_title in work_mode_only:
                return None
        
        return clean_title if clean_title else None
    
    def _extract_job_title_and_company(self, title: str, description: str) -> Tuple[Optional[str], Optional[str]]:
        """
        从标题和描述中提取职位名称和公司名
        
        电鸭的标题格式通常是：
        - 精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队
        - 社区帖子招聘招直播切片剪辑
        - 社区帖子招聘可远程/可兼职；快速增长的数字社交产品招募：增长运营
        - 【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件
        - 【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴
        
        格式分析：
        1. 可能有类别前缀：精选职位推荐、社区帖子招聘、简历智能匹配
        2. 可能有标签：【免费推荐/全职远程】、【急招/全职】
        3. 薪资/职位名称/公司名 或 职位名称 或 公司｜职位｜其他
        """
        job_title = None
        company_name = None
        
        # Step 1: 移除类别前缀
        clean_title = title
        category_prefixes = ['精选职位推荐', '社区帖子招聘', '简历智能匹配', '社区帖子']
        for prefix in category_prefixes:
            if clean_title.startswith(prefix):
                clean_title = clean_title[len(prefix):].strip()  # 移除前缀后去掉空格
                break
        
        # Step 2: 移除所有标签（【xxx】）- 循环直到没有
        while True:
            new_title = re.sub(r'^【[^】]+】\s*', '', clean_title)
            if new_title == clean_title:
                break
            clean_title = new_title
        clean_title = clean_title.strip()
        
        # Step 2.5: 处理未闭合的【xxx/yyy/...模式
        # 例如：【免费推荐/全职/Product Designer/公共问题上报处理平台
        # 或：【全职年薪¥/Founding商务负责人/共享算力方向
        if clean_title.startswith('【') and '】' not in clean_title:
            # 移除【开头，然后用智能分割（保留UI/UX等短词组合）
            temp_title = clean_title[1:]  # 去掉【
            parts = self._smart_split_by_slash(temp_title)
            
            # 需要跳过的前缀关键词（只有完全匹配才跳过）
            skip_exact_keywords = {
                '免费推荐', '付费推荐', '付费置顶', '置顶',  # 推广相关
                '全职', '兼职', '远程', '坐班',  # 工作方式
                '急招', '进度更新', '全职招聘', '兼职招聘',  # 招聘相关
                '海外', '欧洲', '美国', '东南亚', '全球',  # 地区
            }
            # 薪资模式 - 匹配各种格式
            salary_pattern = r'^(?:年薪)?[¥￥$]?\d+\s*[kKwW万U]?\s*[-–~至到]\s*\d+\s*[kKwW万U]?$'
            
            # 找到第一个不是前缀的部分作为起点
            start_idx = 0
            for i, part in enumerate(parts):
                part_clean = part.strip()
                # 检查是否完全匹配跳过关键词
                is_skip = part_clean in skip_exact_keywords
                # 检查是否是薪资格式
                is_salary = bool(re.match(salary_pattern, part_clean, re.IGNORECASE))
                # 检查是否太短（单个字母或数字，如"U"）但不是中文
                is_too_short = len(part_clean) <= 2 and not any(c.isalpha() and ord(c) > 127 for c in part_clean)
                
                if is_skip or is_salary or is_too_short:
                    start_idx = i + 1
                else:
                    break
            
            # 重组标题
            if start_idx < len(parts):
                clean_title = '/'.join(parts[start_idx:]).strip()
            else:
                # 如果全都是前缀，保留原内容
                clean_title = temp_title
        
        # Step 2.6: 移除开头的工作模式前缀（可远程/可兼职等）
        # 例如："可/可兼职；快速增长的数字社交产品招募：增长运营"
        work_mode_pattern = r'^(?:可远程|可兼职|远程|兼职|可)[/；;，,\s]*(?:可远程|可兼职|远程|兼职)?[/；;，,\s]*'
        clean_title = re.sub(work_mode_pattern, '', clean_title).strip()
        
        # Step 2.7: 移除开头的薪资残留（如 /月、/年 等）和分隔符
        # 例如："/月 | 客户端开发" -> "客户端开发"
        # 例如："| 客户端开发" -> "客户端开发"
        clean_title = re.sub(r'^[/\s]*(?:月|年|时|天)?\s*[|｜]\s*', '', clean_title).strip()
        clean_title = re.sub(r'^[/\s|｜]+', '', clean_title).strip()  # 移除开头的 / | 和空格
        
        # Step 3: 特殊处理 - 识别 "招募：职位名称" 格式
        # 例如："可远程/可兼职；快速增长的数字社交产品招募：增长运营"
        # 职位名称通常在"招募："、"招聘："后面
        recruit_match = re.search(r'(?:招募|招聘|诚聘|急招)[：:]\s*([^\n，。]+)', clean_title)
        if recruit_match:
            job_title = recruit_match.group(1).strip()
            # 公司信息可能在招募：前面
            before_recruit = clean_title[:recruit_match.start()].strip()
            # 尝试从前面的内容提取公司相关信息
            if before_recruit:
                # 移除 "可远程/可兼职；" 等前缀（循环移除直到没有）
                company_hint = before_recruit
                while True:
                    new_hint = re.sub(r'^(?:可远程|可兼职|远程|兼职)[/；;，,\s]*', '', company_hint)
                    if new_hint == company_hint:
                        break
                    company_hint = new_hint
                company_hint = company_hint.lstrip('；;，,/').strip()
                if company_hint and len(company_hint) >= 3:
                    # 这可能是对公司的描述，而非公司名
                    # 但我们可以作为 company_name 的候选
                    if len(company_hint) <= 30:
                        company_name = company_hint
        
        # Step 3.5: 特殊处理 - 识别 "寻/找一名xxx" 或 "招xxx伙伴/人才" 格式
        # 例如："硅谷 AI Startup 进展神速，...寻一名"AI Native"全职运营伙伴"
        # 例如："xxx公司正在寻找一名资深工程师"
        if not job_title:
            # 职位关键词列表
            job_kw_pattern = r'(?:运营|工程师|开发|设计师|经理|主管|总监|负责人|专员|助理|顾问|架构师|产品|编辑|策划)'
            
            seek_patterns = [
                # "寻一名"xxx"全职运营伙伴" - 处理引号包裹的修饰语
                rf'(?:寻|找|招|需要)[一]?名[^，。]+?(\S*{job_kw_pattern})\S*?(?:伙伴|人才)?',
            ]
            for pattern in seek_patterns:
                seek_match = re.search(pattern, clean_title)
                if seek_match:
                    job_title = seek_match.group(1).strip()
                    # 清理引号和多余字符
                    job_title = re.sub(r'^["「」""''\s]+|["「」""''\s]+$', '', job_title)
                    # 如果职位名太短或太长，尝试更精确的提取
                    if len(job_title) < 2 or len(job_title) > 20:
                        # 尝试提取 "全职运营" 这样的格式
                        more_precise = re.search(rf'([^\s"「」""'']+{job_kw_pattern})', clean_title)
                        if more_precise:
                            job_title = more_precise.group(1).strip()
                    break
            
            # 如果找到了职位，尝试从标题开头提取公司名
            if job_title and not company_name:
                # 公司名通常在标题开头，逗号或句号前
                # 例如："硅谷 AI Startup 进展神速，..." -> "硅谷 AI Startup"
                first_part_match = re.match(r'^([^，。、;；]+)', clean_title)
                if first_part_match:
                    first_part = first_part_match.group(1).strip()
                    # 检查是否包含公司相关的关键词（Startup、公司、团队等）
                    company_indicators = ['Startup', 'startup', '公司', '团队', '科技', 'Inc', 'Ltd', 'AI', '初创']
                    if any(indicator in first_part for indicator in company_indicators):
                        # 提取公司名（去掉后面的描述词，如"进展神速"）
                        # "硅谷 AI Startup 进展神速" -> "硅谷 AI Startup"
                        company_match = re.match(r'^(.+?(?:Startup|startup|公司|团队|科技|Inc|Ltd|初创))(?:\s|$)', first_part, re.IGNORECASE)
                        if company_match:
                            company_name = company_match.group(1).strip()
                        elif len(first_part) <= 20:
                            company_name = first_part
        
        # Step 4: 处理特殊分隔符 ｜ (全角竖线) - 更常见于电鸭
        if not job_title and '｜' in clean_title:
            parts = [p.strip() for p in clean_title.split('｜') if p.strip()]
            if len(parts) >= 2:
                # 检测公司名模式
                company_keywords = ['公司', '团队', '科技', 'Inc', 'Ltd', 'Co', '有限', '集团']
                job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试',
                               '负责人', '主管', '总监', '主任', '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师',
                               'Designer', 'Engineer', 'Developer', 'Manager', 'Director']
                
                for i, part in enumerate(parts):
                    # 如果包含公司关键词，认为是公司名
                    if any(kw in part for kw in company_keywords) and not company_name:
                        company_name = part
                    # 如果包含职位关键词，认为是职位名
                    elif any(kw in part for kw in job_keywords) and not job_title:
                        job_title = part
                
                # 如果还没确定，按位置推断
                if not job_title and not company_name:
                    # 通常第一个是公司或薪资，第二个是职位
                    # 先移除薪资部分
                    for i, part in enumerate(parts):
                        if not re.search(r'\d+[kKwW万]?\s*[-~至到]\s*\d+', part):
                            if not job_title:
                                job_title = part
                            elif not company_name:
                                company_name = part
        
        # Step 5: 处理 | (半角竖线) 分隔符
        if not job_title and '|' in clean_title:
            # 先移除薪资（包括 "元" 结尾的和 "/月" 格式）
            title_without_salary = re.sub(r'\d+[kKwW万$€¥￥U]?\s*[-–~至到]\s*\d+[kKwW万$€¥￥U元]?(?:/[月年])?', '', clean_title)
            # 移除 "招" 前缀
            title_without_salary = re.sub(r'\s*招\s*', ' ', title_without_salary)
            parts = [p.strip() for p in title_without_salary.split('|') if p.strip()]
            
            if len(parts) >= 1:
                job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试', 
                               'WordPress', 'Python', 'Java', 'Flutter', '客户端',
                               '负责人', '主管', '总监', '主任', '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师',
                               'Designer', 'Engineer', 'Developer', 'Manager', 'Director']
                company_keywords = ['软件', '平台', '公司', '团队', '科技', 'SaaS', 'AI']
                
                for part in parts:
                    # 跳过明显不是职位的部分
                    if any(skip in part for skip in ['已有', '无设计压力', '提供', '支持']):
                        continue
                    if any(kw in part for kw in job_keywords) and not job_title:
                        # 如果这个部分包含 /，可能需要进一步分割
                        if '/' in part:
                            sub_parts = self._smart_split_by_slash(part)
                            for sp in sub_parts:
                                sp = sp.strip()
                                if any(kw in sp for kw in job_keywords):
                                    job_title = sp
                                elif any(kw in sp for kw in company_keywords) and not company_name:
                                    company_name = sp
                            if not job_title:
                                job_title = sub_parts[0].strip() if sub_parts else part
                        else:
                            job_title = part
                        break
                    elif any(kw in part for kw in company_keywords) and not company_name:
                        company_name = part
                
                if not job_title and parts:
                    job_title = parts[0]
        
        # Step 6: 处理 / 分隔符（常见格式：薪资/职位/公司）
        if not job_title:
            # 找到薪资部分的位置
            salary_patterns = [
                r'\d+\s*U?\s*[-–~至到]\s*\d+\s*(?:U|USD)',  # 美金
                r'\$\s*\d+\s*[-–~至到]\s*\$?\s*\d+',  # $格式
                r'\d+\s*[kK]?\s*[-–~至到]\s*\d+\s*[kK]',  # 人民币K
                r'(?:年薪)?[¥￥]?\s*\d+\s*[-–~至到]\s*\d+\s*[wW万]',  # 人民币万（支持年薪¥前缀）
            ]
            
            salary_match = None
            for pattern in salary_patterns:
                salary_match = re.search(pattern, clean_title, re.IGNORECASE)
                if salary_match:
                    break
            
            if salary_match:
                # 薪资前面的内容（可能是职位名）
                before_salary = clean_title[:salary_match.start()].strip()
                if before_salary.endswith('/'):
                    before_salary = before_salary[:-1].strip()
                
                # 薪资后面的内容（可能是公司名）
                after_salary = clean_title[salary_match.end():].strip()
                if after_salary.startswith('/'):
                    after_salary = after_salary[1:].strip()
                
                # 关键词列表（补充了更多常见职位词，包括中英文）
                job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试', 
                               '全栈', '前端', '后端', '算法', '客户端', '负责人', '主管', '总监', '主任',
                               '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师',
                               'Designer', 'Engineer', 'Developer', 'Manager', 'Director']
                company_keywords = ['公司', '团队', '科技', '初创', 'startup', 'Inc', 'Ltd', 'SaaS', 'AI', 
                                   '软件', '平台', '交易所', '体验', '创作', '方向', '项目']
                
                # 先检查薪资前面的内容（通常是职位名）
                if before_salary:
                    parts_before = self._smart_split_by_slash(before_salary)
                    for part in parts_before:
                        if any(kw in part for kw in job_keywords) and not job_title:
                            job_title = part
                        elif any(kw in part for kw in company_keywords) and not company_name:
                            company_name = part
                    # 如果前面没有匹配到关键词但有内容，取最后一个作为职位
                    if not job_title and parts_before:
                        job_title = parts_before[-1]
                
                # 再检查薪资后面的内容（通常是公司名）
                parts_after = self._smart_split_by_slash(after_salary)
                if parts_after:
                    for part in parts_after:
                        if any(kw in part for kw in job_keywords) and not job_title:
                            job_title = part
                        elif any(kw in part for kw in company_keywords) and not company_name:
                            company_name = part
                    
                    # 如果还没确定公司，取最后一个
                    if not company_name and parts_after:
                        company_name = parts_after[-1]
            else:
                # 没有薪资，直接按 / 分割
                parts = self._smart_split_by_slash(clean_title)
                if parts:
                    job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试',
                                   '负责人', '主管', '总监', '主任', '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师',
                                   'Designer', 'Engineer', 'Developer', 'Manager', 'Director']
                    company_keywords = ['公司', '团队', '科技', '初创', 'startup']
                    
                    for part in parts:
                        # 跳过"可远程"、"可兼职"等标签
                        if part in ['可远程', '可兼职', '远程', '兼职', '全职', '外包']:
                            continue
                        if any(kw in part for kw in job_keywords) and not job_title:
                            job_title = part
                        elif any(kw in part for kw in company_keywords) and not company_name:
                            company_name = part
                    
                    if not job_title:
                        # 过滤掉标签类的内容，取第一个有意义的
                        for part in parts:
                            if part not in ['可远程', '可兼职', '远程', '兼职', '全职', '外包']:
                                job_title = part
                                break
        
        # Step 7: 如果还没提取到，尝试简单清理
        if not job_title:
            job_title = clean_title
            # 移除常见前缀
            job_title = re.sub(r'^(?:招聘|招募|诚聘|急招|招)\s*', '', job_title)
            # 移除薪资
            job_title = re.sub(r'\d+[kKwW万$€¥￥U]?\s*[-~至到]\s*\d+[kKwW万$€¥￥U]?[/月年]?', '', job_title)
            job_title = job_title.strip()
        
        # Step 8: 清理职位名称
        if job_title:
            # 移除标签和前缀
            job_title = re.sub(r'[\[【]([^】\]]+)[\]】]', '', job_title)
            job_title = re.sub(r'^(?:招聘|招募|诚聘|急招|招)\s*[：:,，]?\s*', '', job_title)
            job_title = re.sub(r'^\d+[kKwW万$€¥￥U元]?\s*[-~至到]\s*\d+[kKwW万$€¥￥U元]?[/月年]?\s*', '', job_title)
            # 移除 "元 招" 模式
            job_title = re.sub(r'^元?\s*招\s*', '', job_title)
            # 移除 "外包】" 等残留
            job_title = re.sub(r'^[^】]*】\s*', '', job_title)
            job_title = job_title.strip('/ ')
            job_title = re.sub(r'\s+', ' ', job_title).strip()
            
            # 如果太长，尝试截取
            if len(job_title) > 50:
                # 尝试在句号、分号、逗号处截断
                truncated = re.split(r'[。；;，,]', job_title)[0]
                if 3 <= len(truncated) <= 50:
                    job_title = truncated.strip()
            
            # 如果职位名称中包含 /公司类型，分割
            if '/' in job_title:
                parts = self._smart_split_by_slash(job_title)
                if len(parts) >= 2:
                    job_keywords = ['工程师', '开发', '设计师', '产品', '运营', '经理', '专员', '实习', '测试', '全栈', '前端', '后端',
                                   '负责人', '主管', '总监', '主任', '架构师', '顾问', '编导', '剪辑', '文案', '策划', '优化师',
                                   'Designer', 'Engineer', 'Developer', 'Manager', 'Director']
                    company_keywords = ['公司', '团队', '科技', '初创', 'startup', 'SaaS', 'AI', '软件', '平台']
                    
                    for part in parts:
                        if any(kw in part for kw in job_keywords):
                            job_title = part
                            break
                        elif any(kw in part for kw in company_keywords) and not company_name:
                            company_name = part
        
        # Step 9: 清理公司名
        if company_name:
            company_name = re.sub(r'[\[【]([^】\]]+)[\]】]', '', company_name)
            company_name = re.sub(r'\s+', ' ', company_name).strip()
            
            # 验证公司名
            invalid_keywords = ['工程师', '设计师', '开发', '经理', '主管', '专员', '可远程', '可兼职', '远程', '兼职']
            if len(company_name) < 3 or any(kw in company_name for kw in invalid_keywords):
                company_name = None
            elif len(company_name) > 50:
                # 截取到第一个逗号
                truncated = re.split(r'[，。,；;]', company_name)[0]
                if 3 <= len(truncated) <= 50:
                    company_name = truncated
                else:
                    company_name = None
        
        # Step 10: 从描述中提取公司名（如果还没找到）
        if not company_name and description:
            company_name = self._extract_company_from_description(description)
        
        return job_title, company_name
    
    def _smart_split_by_slash(self, text: str) -> List[str]:
        """
        智能按 / 分割，保留 UI/UX、iOS/Android 等组合词
        """
        parts = []
        current_part = ""
        paren_depth = 0
        
        i = 0
        while i < len(text):
            char = text[i]
            
            if char in '（([':
                paren_depth += 1
                current_part += char
            elif char in '）)]':
                paren_depth -= 1
                current_part += char
            elif char == '/' and paren_depth == 0:
                before = current_part.strip()
                # 向前看
                j = i + 1
                while j < len(text) and text[j] not in '/':
                    j += 1
                after = text[i+1:j].strip()
                
                # 如果前后都很短（<=6字符），可能是组合词如 UI/UX
                if len(before) <= 6 and len(after) <= 6:
                    current_part += char
                else:
                    if current_part.strip():
                        parts.append(current_part.strip())
                    current_part = ""
            else:
                current_part += char
            
            i += 1
        
        if current_part.strip():
            parts.append(current_part.strip())
        
        return parts
    
    def _extract_company_from_description(self, description: str) -> Optional[str]:
        """从描述中提取公司名 - 增强版
        
        支持多种公司介绍模式，包括：
        - 这家公司叫整数智能
        - 我们是一家xxx公司/团队
        - 公司简介：xxx
        - xxx团队招募
        """
        if not description:
            return None
        
        # 只搜索前 1500 字符
        text_to_search = description[:1500]
        
        # 高优先级模式 - 明确指出公司名的
        high_priority_patterns = [
            # "这家公司叫整数智能" - 最明确的公司名指示
            r'这家公司叫\s*([^\n，。、,]+)',
            # "公司名称：xxx" 或 "公司名：xxx"
            r'公司(?:名称|名)[：:]\s*([^\n，。、,]+)',
            # "xxx团队招募" - 团队名在开头
            r'^([A-Za-z\s]+(?:Lab|Team|团队))\s*(?:招募|招聘)',
        ]
        
        for pattern in high_priority_patterns:
            match = re.search(pattern, text_to_search, re.MULTILINE | re.IGNORECASE)
            if match:
                company = match.group(1).strip()
                # 清理多余内容
                company = re.sub(r'[，。、,；;]+.*$', '', company).strip()
                if 2 <= len(company) <= 30 and self._is_valid_company(company):
                    return company
        
        # 常见的公司介绍模式
        patterns = [
            # "我们是一家xxx公司/团队"
            r'我们是\s*[一]?家?\s*([^\n,，。]{3,30}(?:公司|团队|科技|平台|startup|初创))',
            # "公司简介：xxx"
            r'(?:公司简介|关于我们|公司介绍|团队介绍)[：:]\s*([^\n]{3,50})',
            # "xxx公司/科技/团队 专注于/致力于"
            r'^([^\n,，。]{3,30}(?:公司|团队|科技|平台))\s*(?:专注|致力|是)',
            # "⚠️ 人才库职位编号：xxx 公司介绍 我们是xxx"
            r'公司介绍\s+我们是\s*[一]?家?\s*([^\n,，。]{3,40})',
            # "来自xxx的创业团队"
            r'来自\s*([^\n，。、]+?)的(?:创业)?团队',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, text_to_search, re.MULTILINE)
            if match:
                company = match.group(1).strip()
                # 验证
                if 3 <= len(company) <= 40 and self._is_valid_company(company):
                    return company
        
        # 尝试更宽松的模式
        # 寻找"我们是"后面的内容
        we_are_match = re.search(r'我们是\s*([^\n,，。]{5,50})', text_to_search)
        if we_are_match:
            company_desc = we_are_match.group(1).strip()
            # 可能是 "一家专注于xxx的AI初创公司"，提取关键词
            ai_company_match = re.search(r'([A-Za-z]+(?:\s*[A-Za-z]+)?(?:公司|科技|团队|初创|startup))', company_desc, re.IGNORECASE)
            if ai_company_match:
                company = ai_company_match.group(1)
                if self._is_valid_company(company):
                    return company
            # 或者直接使用描述（如果不太长）
            if len(company_desc) <= 30 and self._is_valid_company(company_desc):
                return company_desc
        
        return None
    
    def _extract_job_title_from_description(self, description: str) -> Optional[str]:
        """从描述中提取职位名称 - 增强版
        
        支持从各种格式的JD描述中提取真正的职位名称，包括：
        - 岗位一：感知算法工程师（25-40K）
        - 招聘xxx岗位
        - 希望找到一位高级UI设计师
        - 想找一个 AI 产品经理
        """
        if not description:
            return None
        
        # 只搜索前 2000 字符
        text_to_search = description[:2000]
        
        # 职位相关关键词
        job_keywords_cn = ['运营', '工程师', '开发', '设计师', '产品', '经理', '主管', '总监', 
                          '负责人', '专员', '助理', '顾问', '架构师', '编辑', '策划', '讲师',
                          '翻译', '客服', '秘书', '文案', '剪辑', '摄影', '美工', '测试']
        job_keywords_en = ['Engineer', 'Developer', 'Designer', 'Manager', 'Director', 
                          'Lead', 'Operations', 'Architect', 'Specialist', 'PM', 'PD']
        
        # 常见的职位描述模式 - 按优先级排序
        patterns = [
            # 最高优先级：岗位一：感知算法工程师（25-40K）
            r'岗位[一二三四五六七八九十\d]?[：:]\s*([^\n（(]+?)(?:[（(]|$|\n)',
            # 岗位名称：xxx
            r'岗位名称[：:]\s*([^\n（(，。]+)',
            # 职位名称：xxx
            r'职位名称[：:]\s*([^\n（(，。]+)',
            # 【岗位】xxx 或 【职位】xxx
            r'【(?:岗位|职位)】\s*([^\n（(，。]+)',
            # "希望找到一位xxx设计师/工程师等"
            r'希望找到一位\s*([^\n，。、]+?(?:' + '|'.join(job_keywords_cn) + r'))',
            # "想找一个xxx产品经理等"
            r'想找一个\s*([^\n，。、]+?(?:' + '|'.join(job_keywords_cn) + r'))',
            # "我们需要一名 全职运营 (Founding Operations) 加入我们"
            r'(?:需要|寻找|招聘|招募)[一]?名?\s*(\S+(?:' + '|'.join(job_keywords_cn) + r'))\s*(?:\([^)]+\))?\s*(?:加入|伙伴|人才)',
            # "我们需要一名xxx运营"
            r'(?:需要|寻找|招聘|招募)[一]?名?\s*([^\n，。\s]+(?:' + '|'.join(job_keywords_cn) + r'))',
            # "现招聘xxx岗位"
            r'(?:现招聘|正在招聘|招聘)\s*([^\n，。]+?(?:' + '|'.join(job_keywords_cn) + r'))',
            # "Founding Operations" 或 "Senior Engineer"
            r'(?:Founding|Senior|Junior|Lead)\s+(' + '|'.join(job_keywords_en) + r')',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, text_to_search, re.IGNORECASE)
            if match:
                job_title = match.group(1).strip()
                # 清理括号内的薪资或英文翻译
                # "感知算法工程师（25-40K）" -> "感知算法工程师"
                # "全职运营 (Founding Operations)" -> "全职运营"
                job_title = re.sub(r'\s*[（(][^）)]*[）)]?\s*$', '', job_title).strip()
                job_title = re.sub(r'\s*\([^)]+\)\s*', '', job_title).strip()
                # 移除多余空格
                job_title = re.sub(r'\s+', ' ', job_title).strip()
                # 移除末尾的标点
                job_title = re.sub(r'[，。、：:；;]+$', '', job_title).strip()
                
                if 2 <= len(job_title) <= 30:
                    return job_title
        
        return None
    
    async def close(self):
        """关闭浏览器和 SSH 隧道"""
        # 关闭 Camoufox 上下文（如果使用）
        if self._camoufox_context is not None:
            try:
                await self._camoufox_context.__aexit__(None, None, None)
                logger.info("🦊 Camoufox browser closed")
            except Exception as e:
                logger.warning(f"Error closing Camoufox: {e}")
            self._camoufox_context = None
            self.context = None
            self.browser = None
        else:
            # 关闭 Playwright 浏览器
            if self.context:
                try:
                    await self.context.close()
                except Exception as e:
                    logger.warning(f"Error closing context: {e}")
                self.context = None
            if self.browser:
                try:
                    await self.browser.close()
                except Exception as e:
                    logger.warning(f"Error closing browser: {e}")
                self.browser = None
        
        if self._playwright:
            try:
                await self._playwright.stop()
            except Exception as e:
                logger.warning(f"Error stopping playwright: {e}")
            self._playwright = None
        
        # 关闭 SSH 隧道
        if self._ssh_tunnel is not None:
            try:
                self._ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except Exception as e:
                logger.warning(f"Error closing SSH tunnel: {e}")
            self._ssh_tunnel = None
    
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        获取职位详情（深度解析）
        
        Args:
            job_url: 职位 URL
        
        Returns:
            JobItem 或 None
        """
        try:
            await self._init_browser()
            
            logger.info(f"Fetching job detail: {job_url}")
            
            # 创建新页面
            page_obj = await self.context.new_page()
            
            try:
                # 访问详情页
                await page_obj.goto(job_url, wait_until='domcontentloaded', timeout=30000)
                await asyncio.sleep(2)
                
                # 提取详情信息
                detail = await self._extract_job_detail(page_obj, job_url)
                
                if detail:
                    logger.info(f"Successfully extracted job detail: {detail.get('title', '')[:50]}")
                    return self._parse_detail_to_job(detail, job_url)
                
            finally:
                await page_obj.close()
            
            # 速率限制
            await asyncio.sleep(self.RATE_LIMIT)
            
        except Exception as e:
            logger.error(f"Error fetching job detail from {job_url}: {e}", exc_info=True)
        
        return None
    
    async def _extract_job_detail(self, page: Page, url: str) -> Optional[Dict[str, Any]]:
        """从详情页提取完整信息（深度解析）"""
        try:
            # 提取标题 - 从第一个h1元素
            title = ""
            h1_elements = await page.query_selector_all('h1')
            if h1_elements:
                # 第一个h1通常包含完整标题
                title_elem = h1_elements[0]
                title = await title_elem.inner_text()
            
            # ========================================
            # 改进：提取完整的帖子正文内容
            # ========================================
            description = ""
            
            # 方法1: 尝试从主内容区域获取完整文本
            # 电鸭的帖子内容通常在特定的容器中
            content_selectors = [
                # 帖子正文区域 - 通常包含所有段落和列表
                'article',
                '.post-content',
                '.post-body',
                '[class*="post"] [class*="content"]',
                '[class*="content"]',
                # 更通用的选择器
                'main [class*="body"]',
            ]
            
            for selector in content_selectors:
                try:
                    content_elem = await page.query_selector(selector)
                    if content_elem:
                        text = await content_elem.inner_text()
                        if text and len(text) > len(description):
                            description = text
                except:
                    continue
            
            # 方法2: 如果上面没有获取到足够内容，尝试从页面主体提取
            if len(description) < 200:
                try:
                    # 获取页面主要内容区域（排除导航、侧边栏、页脚）
                    main_content = await page.evaluate('''() => {
                        // 尝试找到帖子主体内容
                        const selectors = [
                            // 帖子正文容器的常见选择器
                            '[class*="post"] [class*="body"]',
                            '[class*="article"] [class*="body"]',
                            '[class*="content"] [class*="body"]',
                            'article',
                            '.post-detail',
                            '.post-content',
                        ];
                        
                        for (const selector of selectors) {
                            const elem = document.querySelector(selector);
                            if (elem && elem.innerText && elem.innerText.length > 100) {
                                return elem.innerText;
                            }
                        }
                        
                        // 备用方案：获取主要区域内的所有段落文本
                        const paragraphs = document.querySelectorAll('main p, article p, [class*="post"] p');
                        if (paragraphs.length > 0) {
                            return Array.from(paragraphs).map(p => p.innerText).join('\\n\\n');
                        }
                        
                        return '';
                    }''')
                    
                    if main_content and len(main_content) > len(description):
                        description = main_content
                except Exception as e:
                    logger.debug(f"Failed to extract content via JS: {e}")
            
            # 方法3: 直接获取页面中所有文本段落（最后的兜底方案）
            if len(description) < 200:
                try:
                    # 获取页面上所有可能是正文的元素
                    all_text_parts = []
                    
                    # 获取所有段落
                    p_elements = await page.query_selector_all('p')
                    for p in p_elements:
                        text = await p.inner_text()
                        if text and len(text.strip()) > 10:
                            all_text_parts.append(text.strip())
                    
                    # 获取所有列表项
                    li_elements = await page.query_selector_all('li')
                    for li in li_elements:
                        text = await li.inner_text()
                        if text and len(text.strip()) > 10:
                            all_text_parts.append(f"• {text.strip()}")
                    
                    if all_text_parts:
                        combined = '\n\n'.join(all_text_parts)
                        if len(combined) > len(description):
                            description = combined
                except Exception as e:
                    logger.debug(f"Failed to extract paragraphs: {e}")
            
            # ========================================
            # 提取底部标签信息（招聘类型、职业、工作方式、领域）
            # ========================================
            job_meta = {
                'recruitment_type': None,  # 企业直招/猎头等
                'profession': None,        # 职业类别
                'work_mode': None,         # 全职远程/兼职等
                'field': None,             # 行业领域
            }
            
            try:
                # 电鸭详情页底部有几个标签链接，通常包含这些信息
                # 使用JavaScript提取这些标签
                meta_info = await page.evaluate('''() => {
                    const result = {
                        recruitment_type: null,
                        profession: null,
                        work_mode: null,
                        field: null,
                        all_tags: []
                    };
                    
                    // 找到帖子底部的标签区域
                    const links = document.querySelectorAll('a');
                    const tagTexts = [];
                    
                    for (const link of links) {
                        const text = link.innerText.trim();
                        if (!text || text.length > 30) continue;
                        
                        // 招聘类型
                        if (text.includes('直招') || text.includes('猎头') || text.includes('外包')) {
                            result.recruitment_type = text;
                            tagTexts.push(text);
                        }
                        // 工作方式
                        else if (text.includes('远程') || text.includes('兼职') || text.includes('全职') || text.includes('坐班')) {
                            result.work_mode = text;
                            tagTexts.push(text);
                        }
                        // 行业领域
                        else if (text.includes('AI') || text.includes('人工智能') || text.includes('Web3') || 
                                text.includes('区块链') || text.includes('金融') || text.includes('电商') ||
                                text.includes('游戏') || text.includes('教育') || text.includes('医疗')) {
                            result.field = text;
                            tagTexts.push(text);
                        }
                        // 职业类别（单独的链接文本，通常是职业名称）
                        else if (['运营', '开发', '设计', '产品', '测试', '市场', '销售', '客服', 
                                  '人事', '财务', '法务', '行政', '编辑', '翻译', '视频', '内容'].some(k => text.includes(k))) {
                            result.profession = text;
                            tagTexts.push(text);
                        }
                    }
                    
                    result.all_tags = tagTexts;
                    return result;
                }''')
                
                if meta_info:
                    job_meta['recruitment_type'] = meta_info.get('recruitment_type')
                    job_meta['profession'] = meta_info.get('profession')
                    job_meta['work_mode'] = meta_info.get('work_mode')
                    job_meta['field'] = meta_info.get('field')
                    
            except Exception as e:
                logger.debug(f"Failed to extract job meta: {e}")
            
            # 从描述中提取更准确的职位名称和公司名
            # 电鸭的格式通常是：【标签】薪资/职位名称/公司名
            job_title, company_name = self._extract_job_title_and_company(title, description)
            
            # 如果从标签中提取到了职业，可以用来辅助判断
            if not job_title and job_meta.get('profession'):
                job_title = job_meta['profession']
            
            # 提取联系方式（邮箱、微信、电话等）
            contact_info = await self._extract_contact_info(page, description)
            
            # 提取公司网站
            company_website = await self._extract_company_website(page, description)
            
            # 提取申请链接
            application_link = await self._extract_application_link(page, description)
            
            # 提取标签 - 包含底部提取的标签
            tags = []
            tag_elements = await page.query_selector_all('.tag, [class*="tag"]')
            for tag_elem in tag_elements:
                tag_text = await tag_elem.inner_text()
                if tag_text:
                    tags.append(tag_text.strip())
            
            # 添加从底部提取的标签
            if job_meta.get('recruitment_type') and job_meta['recruitment_type'] not in tags:
                tags.append(job_meta['recruitment_type'])
            if job_meta.get('work_mode') and job_meta['work_mode'] not in tags:
                tags.append(job_meta['work_mode'])
            if job_meta.get('field') and job_meta['field'] not in tags:
                tags.append(job_meta['field'])
            
            # 提取发布时间
            pub_date = None
            time_elem = await page.query_selector('time, .time, [class*="time"]')
            if time_elem:
                time_text = await time_elem.inner_text()
                pub_date = self._parse_relative_time(time_text)
            
            # 提取发布者
            author = ""
            author_elem = await page.query_selector('.author, [class*="author"], .username, [class*="username"]')
            if author_elem:
                author = await author_elem.inner_text()
            
            # 如果没找到作者，尝试从页面中找用户名链接
            if not author:
                try:
                    author_link = await page.query_selector('a[href*="/users/"], a[href*="/u/"]')
                    if author_link:
                        author = await author_link.inner_text()
                except:
                    pass
            
            logger.info(f"Extracted detail: title_len={len(title)}, desc_len={len(description)}, "
                       f"tags={len(tags)}, has_contact={bool(contact_info.get('email') or contact_info.get('wechat'))}")
            
            return {
                'title': title.strip(),
                'job_title': job_title,  # 提取的职位名称
                'company_name': company_name,  # 提取的公司名
                'description': description.strip(),
                'contact_info': contact_info,
                'company_website': company_website,
                'application_link': application_link,
                'tags': tags,
                'pub_date': pub_date,
                'author': author.strip(),
                # 新增的元信息
                'recruitment_type': job_meta.get('recruitment_type'),
                'profession': job_meta.get('profession'),
                'work_mode': job_meta.get('work_mode'),
                'field': job_meta.get('field'),
            }
            
        except Exception as e:
            logger.error(f"Error extracting job detail: {e}")
            return None
    
    async def _extract_contact_info(self, page: Page, text: str) -> Dict[str, Any]:
        """提取联系方式"""
        contact = {
            'email': None,
            'wechat': None,
            'phone': None,
            'telegram': None,
        }
        
        # 提取邮箱
        email_pattern = r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'
        emails = re.findall(email_pattern, text)
        if emails:
            contact['email'] = emails[0]
        
        # 提取微信
        wechat_patterns = [
            r'微信[：:]\s*([A-Za-z0-9_-]+)',
            r'WeChat[：:]\s*([A-Za-z0-9_-]+)',
            r'wx[：:]\s*([A-Za-z0-9_-]+)',
        ]
        for pattern in wechat_patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                contact['wechat'] = match.group(1)
                break
        
        # 提取电话
        phone_pattern = r'1[3-9]\d{9}'
        phones = re.findall(phone_pattern, text)
        if phones:
            contact['phone'] = phones[0]
        
        # 提取Telegram
        telegram_patterns = [
            r'Telegram[：:]\s*@?([A-Za-z0-9_]+)',
            r'TG[：:]\s*@?([A-Za-z0-9_]+)',
        ]
        for pattern in telegram_patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                contact['telegram'] = match.group(1)
                break
        
        return contact
    
    async def _extract_company_website(self, page: Page, text: str) -> Optional[str]:
        """提取公司网站"""
        # 查找链接元素
        link_elements = await page.query_selector_all('a[href^="http"]')
        
        for link_elem in link_elements:
            href = await link_elem.get_attribute('href')
            link_text = await link_elem.inner_text()
            
            # 跳过电鸭自己的链接
            if 'eleduck.com' in href:
                continue
            
            # 查找可能是公司网站的链接
            if any(keyword in link_text.lower() for keyword in ['官网', '网站', 'website', 'site', '公司']):
                return href
        
        # 从文本中提取URL
        url_pattern = r'https?://(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b(?:[-a-zA-Z0-9()@:%_\+.~#?&/=]*)'
        urls = re.findall(url_pattern, text)
        
        for url in urls:
            # 跳过常见的非公司网站
            if any(domain in url for domain in ['eleduck.com', 'github.com', 'linkedin.com', 'twitter.com', 'facebook.com']):
                continue
            return url
        
        return None
    
    async def _extract_application_link(self, page: Page, text: str) -> Optional[str]:
        """提取申请链接"""
        # 查找"申请"、"投递"等按钮或链接
        keywords = ['申请', '投递', '应聘', 'apply', 'join']
        
        link_elements = await page.query_selector_all('a[href^="http"]')
        
        for link_elem in link_elements:
            link_text = await link_elem.inner_text()
            link_text_lower = link_text.lower()
            
            if any(keyword in link_text_lower or keyword in link_text for keyword in keywords):
                href = await link_elem.get_attribute('href')
                return href
        
        # 从文本中查找申请链接
        for keyword in keywords:
            pattern = f'{keyword}[：:：]?\\s*(https?://[^\\s]+)'
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                return match.group(1)
        
        return None
    
    def _get_llm_cache_key(self, title: str, description: Optional[str] = None) -> str:
        """Generate cache key for LLM parsing."""
        import hashlib
        content = title + (description[:500] if description else "")
        return hashlib.md5(content.encode()).hexdigest()
    
    def _parse_with_llm(self, title: str, description: Optional[str] = None) -> Optional[dict]:
        """
        Use LLM (Qwen) to parse job info from title and JD.
        Includes caching to avoid duplicate API calls.
        
        电鸭特化的 LLM 解析，用于处理复杂的帖子格式。
        
        Args:
            title: Job title (原始标题)
            description: Full JD text (optional, for better parsing)
        
        Returns:
            Parsed job info dict or None
        """
        # Check cache first
        cache_key = self._get_llm_cache_key(title, description)
        if cache_key in self._llm_cache:
            logger.debug(f"LLM cache hit for: {title[:30]}...")
            return self._llm_cache[cache_key]
        
        try:
            from app.services.ai_service import AIService
            
            ai_service = AIService()
            
            # 电鸭特化的 prompt
            eleduck_prompt = """你是一位专业的招聘信息解析专家，擅长从电鸭社区的招聘帖子中提取结构化信息。

## 电鸭帖子的常见格式
1. 精选职位推荐格式：【免费推荐/全职远程】薪资/职位名称/公司类型
   例如："精选职位推荐【免费推荐/全职远程】20K-25K/产品经理/AI视觉创作体验"
   → 职位: 产品经理, 公司: AI视觉创作体验

2. 社区帖子格式：社区帖子招聘+标题
   例如："社区帖子招聘可远程/可兼职；快速增长的数字社交产品招募：增长运营"
   → 职位: 增长运营, 公司: 游牧岛

3. 简历智能匹配格式：【招事业共建者，公司直聘，非中介】职位描述
   例如："简历智能匹配【招事业共建者，公司直聘，非中介】招募全栈工程师/IOT物联网工程师+API"
   → 职位: 全栈工程师, 公司: 智能居家养老

4. 带明确公司名格式：公司｜职位｜其他信息
   例如："【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴"
   → 职位: Flutter IOS开发工程师, 公司: UPay 金融科技有限公司

## 解析规则
1. **职位名称**: 提取核心职位，去除前缀（精选职位推荐、社区帖子招聘、简历智能匹配等）
2. **公司名称**: 
   - 如果标题中有明确公司名，直接使用
   - 如果没有，从描述中提取（"我们是xxx"、"公司简介"、"公司介绍"等）
   - **重要**：只返回公司名称本身，不要添加任何说明文字或括号
3. **城市**: 识别工作地点（如"北京"、"上海"、"海外"、"远程"等）
4. **薪资**: 提取薪资范围，注意区分：
   - K/k = 千（月薪），如 20K-45K = 20000-45000元/月
   - W/w/万 = 万（通常是年薪），如 20-40W = 20-40万/年
   - U = 美元（月薪），如 4000-6000U = $4000-6000/月
   - 时薪格式：15-30u/时 = $15-30时薪
5. **远程**: 判断是否支持远程工作

## 重要提示
- 公司名称必须是简洁的名称，如"UPay金融科技"、"硅谷AI公司"、"游牧岛"
- 不要在公司名称中添加"从描述推断"、"从领域推断"等说明文字
- 不要在公司名称中添加任何括号和备注

## 输出格式（严格遵循）
```json
{
  "company": "纯粹的公司名称",
  "job_title": "核心岗位名称",
  "city": "城市名称或null",
  "salary_min": 数字或null,
  "salary_max": 数字或null,
  "salary_unit": "k/万/W/U/时薪 或null",
  "salary_period": "月薪/年薪/时薪 或null",
  "remote_type": "远程/部分远程/null"
}
```"""
            
            # Build prompt with title and optional JD
            if description and len(description) > 100:
                user_prompt = f"""请解析以下电鸭招聘信息：

## 标题
{title}

## 职位描述（JD）
{description[:3000]}
"""
            else:
                user_prompt = f"请解析以下电鸭招聘标题：\n\n{title}"
            
            # 爬虫解析统一使用 scraper_model（当前为 qwen3.6-plus）
            response, usage = ai_service._call_model(
                system_prompt=eleduck_prompt,
                user_prompt=user_prompt,
                temperature=0.1,
                model=ai_service.scraper_model
            )
            
            result = ai_service._parse_json_response(response)
            logger.info(f"LLM parsed eleduck: {title[:40]}... -> company={result.get('company')}, job={result.get('job_title')}")
            
            # Convert to our format
            parsed = {
                "title": result.get("job_title") or title,
                "company": result.get("company"),
                "city": result.get("city"),
                "salary_min": None,
                "salary_max": None,
                "salary_raw": None,
                "is_remote": result.get("remote_type") in ["远程", "部分远程"],
                "remote_type": result.get("remote_type"),
            }
            
            # Handle salary
            if result.get("salary_min") and result.get("salary_max"):
                unit = (result.get("salary_unit") or "").lower()
                period = (result.get("salary_period") or "").lower()
                min_val = result["salary_min"]
                max_val = result["salary_max"]
                
                # 判断是否为年薪
                is_annual = "年" in unit or "年薪" in period or "w" in unit or "万" in unit
                # 判断是否为时薪
                is_hourly = "时薪" in period or "时" in unit
                
                if is_annual:
                    # 年薪：存储为年薪数值，添加年薪标记
                    if "万" in unit or "w" in unit:
                        parsed["salary_min"] = min_val * 10000
                        parsed["salary_max"] = max_val * 10000
                    else:
                        parsed["salary_min"] = min_val
                        parsed["salary_max"] = max_val
                    parsed["salary_period"] = "annual"
                    parsed["salary_raw"] = f"{min_val}-{max_val}万/年"
                elif is_hourly:
                    # 时薪：保留原值，标记为时薪
                    parsed["salary_min"] = min_val
                    parsed["salary_max"] = max_val
                    parsed["salary_period"] = "hourly"
                    if "u" in unit:
                        parsed["salary_raw"] = f"${min_val}-{max_val}/时"
                    else:
                        parsed["salary_raw"] = f"{min_val}-{max_val}元/时"
                elif "k" in unit:
                    # K = 千，月薪
                    parsed["salary_min"] = min_val * 1000
                    parsed["salary_max"] = max_val * 1000
                    parsed["salary_raw"] = f"{min_val}-{max_val}K"
                elif "u" in unit:
                    # U = USD 月薪
                    parsed["salary_min"] = min_val
                    parsed["salary_max"] = max_val
                    parsed["salary_raw"] = f"${min_val}-{max_val}/月"
                else:
                    # 默认：直接使用数值
                    parsed["salary_min"] = min_val
                    parsed["salary_max"] = max_val
                    parsed["salary_raw"] = f"{min_val}-{max_val}"
            
            # Cache the result
            self._llm_cache[cache_key] = parsed
            return parsed
            
        except Exception as e:
            logger.warning(f"LLM parsing failed for '{title[:30]}...': {e}")
            # Cache failure to avoid retrying
            self._llm_cache[cache_key] = None
            return None
    
    def _needs_llm_parsing(self, job: JobItem) -> bool:
        """判断是否需要调用 LLM 补全信息
        
        使用 _is_valid_company 进行更全面的验证
        """
        # 公司名缺失或为默认值
        no_company = not job.company or job.company in ("未知公司", "未知")
        
        # 使用验证函数检查公司名是否有效
        company_invalid = job.company and not self._is_valid_company(job.company)
        
        # 岗位名看起来不像正常岗位（太长或包含太多描述）
        title_too_long = len(job.title) > 40
        title_unchanged = job.title == (job.raw_title or job.title)
        
        # 标题包含不应该有的内容（前缀没清理干净）
        invalid_title_keywords = ["精选职位推荐", "社区帖子招聘", "简历智能匹配", "社区帖子"]
        title_invalid = any(kw in job.title for kw in invalid_title_keywords)
        
        # 标题只是一个工作模式（不是真正的职位名称）
        work_mode_only = {"全职", "兼职", "远程", "坐班", "在家", "居家", "全职坐班", "远程兼职"}
        title_is_work_mode = job.title.strip('（）()【】[]') in work_mode_only
        
        # 标题只是括号包裹的标签
        title_is_tag = bool(re.match(r'^[（(【\[][^）)】\]]+[）)】\]]$', job.title))
        
        return no_company or company_invalid or title_invalid or title_is_work_mode or title_is_tag or (title_too_long and title_unchanged)
    
    def _clean_llm_output(self, text: str) -> str:
        """
        清洗 LLM 输出的文本，移除推断性描述和不必要的括号内容
        
        例如:
        - "AI初创公司（从描述中推断）" -> "AI初创公司"
        - "个人/直播内容创作者（从描述推断）" -> "个人/直播内容创作者"
        - "企业服务公司（从领域推断）" -> "企业服务公司"
        """
        if not text:
            return text
        
        # 移除各种推断性描述的括号
        # 支持中文括号（）和英文括号()
        inference_patterns = [
            r'[（(][^）)]*从描述[^）)]*推断[^）)]*[）)]',  # （从描述中推断）
            r'[（(][^）)]*从领域[^）)]*推断[^）)]*[）)]',  # （从领域推断）
            r'[（(][^）)]*从内容[^）)]*推断[^）)]*[）)]',  # （从内容推断）
            r'[（(][^）)]*推断[^）)]*[）)]',              # （推断）
            r'[（(]?从[^）)]*推断[^）)]*[）)]?',          # 从描述推断（不带完整括号）
        ]
        
        result = text
        for pattern in inference_patterns:
            result = re.sub(pattern, '', result)
        
        # 清理多余空格
        result = re.sub(r'\s+', ' ', result).strip()
        
        return result
    
    def _merge_llm_result(self, job: JobItem, llm_result: dict) -> JobItem:
        """将 LLM 解析结果合并到 JobItem"""
        # 更新公司名（如果 LLM 结果更好）
        if llm_result.get("company"):
            current_company = job.company or ""
            llm_company = self._clean_llm_output(llm_result["company"])
            # 如果当前公司名无效或 LLM 结果更合理，则使用 LLM 结果
            if (not current_company or 
                current_company == "未知公司" or 
                len(current_company) > 30 or
                any(kw in current_company for kw in ["可远程", "可兼职", "招聘", "社区帖子"])):
                job.company = llm_company
        
        # 更新职位名称
        if llm_result.get("title"):
            llm_title = self._clean_llm_output(llm_result["title"])
            if llm_title and llm_title != (job.raw_title or job.title):
                # 如果 LLM 结果更简洁且合理，使用它
                if len(llm_title) < len(job.title) or len(job.title) > 40:
                    job.title = llm_title
        
        # 更新城市
        if llm_result.get("city") and not job.city:
            job.city = self._clean_llm_output(llm_result["city"])
        
        # 更新薪资
        if llm_result.get("salary_min") and not job.salary_min:
            job.salary_min = llm_result["salary_min"]
            job.salary_max = llm_result.get("salary_max")
            job.salary_raw = llm_result.get("salary_raw")
        
        # 更新远程类型
        if llm_result.get("remote_type") and not job.remote_type:
            job.remote_type = llm_result["remote_type"]
            job.is_remote = llm_result.get("is_remote", False)
        
        return job
    
    def _extract_experience_required(self, text: str) -> Optional[str]:
        """从文本中提取经验要求"""
        if not text:
            return None
        
        # 匹配各种经验要求格式
        patterns = [
            # "3-5年经验"、"3年以上"、"1-3年"
            r'(\d+)\s*[-–~至到]\s*(\d+)\s*年(?:以上)?(?:经验|工作经验)?',
            r'(\d+)\s*年以上(?:经验|工作经验)?',
            r'(\d+)\s*\+?\s*年(?:经验|工作经验)',
            # "经验要求：3-5年"
            r'经验要求[：:]\s*(\d+)\s*[-–~至到]\s*(\d+)\s*年',
            r'经验要求[：:]\s*(\d+)\s*年以上',
            # "不限经验"、"经验不限"
            r'(?:不限经验|经验不限)',
            # "应届"、"应届生"
            r'应届(?:生|毕业生)?',
            # 英文格式
            r'(\d+)\s*[-–~至到]\s*(\d+)\s*years?',
            r'(\d+)\+?\s*years?\s*(?:experience)?',
        ]
        
        for pattern in patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                matched_text = match.group(0)
                if '不限' in matched_text:
                    return "不限"
                elif '应届' in matched_text:
                    return "应届"
                else:
                    return matched_text
        
        return None
    
    def _extract_education_required(self, text: str) -> Optional[str]:
        """从文本中提取学历要求"""
        if not text:
            return None
        
        # 匹配各种学历格式
        patterns = [
            # 学历关键词
            r'(?:学历要求[：:]\s*)?(本科|硕士|博士|大专|高中|中专)',
            r'(本科|硕士|博士|大专)(?:及)?以上(?:学历)?',
            # "学历不限"、"不限学历"
            r'(?:学历不限|不限学历)',
            # 英文格式
            r"(?:Bachelor'?s?|Master'?s?|PhD|Doctor)",
        ]
        
        for pattern in patterns:
            match = re.search(pattern, text, re.IGNORECASE)
            if match:
                matched_text = match.group(0)
                if '不限' in matched_text:
                    return "不限"
                # 提取核心学历词
                for edu in ['博士', '硕士', '本科', '大专', '高中', '中专']:
                    if edu in matched_text:
                        return edu
                # 英文学历
                matched_lower = matched_text.lower()
                if 'phd' in matched_lower or 'doctor' in matched_lower:
                    return "博士"
                elif 'master' in matched_lower:
                    return "硕士"
                elif 'bachelor' in matched_lower:
                    return "本科"
                return matched_text
        
        return None
    
    def _parse_relative_time(self, time_str: str) -> Optional[datetime]:
        """
        解析相对时间（如"3天前"、"大约 2 小时前"、"1 个月前"等）
        
        支持格式：
        - X天前、大约X天前、约X天前
        - X小时前、大约X小时前
        - X分钟前
        - X个月前
        - X周前
        - 刚刚、just now
        """
        if not time_str:
            return None
        
        try:
            from datetime import timedelta
            
            now = datetime.now()
            
            # 提取数字
            num_match = re.search(r'(\d+)', time_str)
            if not num_match:
                # 没有数字的情况
                if '刚刚' in time_str or 'just now' in time_str.lower():
                    return now
                return None
            
            num = int(num_match.group(1))
            
            # 匹配时间单位
            if '月前' in time_str or 'month' in time_str.lower():
                return now - timedelta(days=num * 30)
            elif '周前' in time_str or 'week' in time_str.lower():
                return now - timedelta(weeks=num)
            elif '天前' in time_str or 'day' in time_str.lower():
                return now - timedelta(days=num)
            elif '小时前' in time_str or 'hour' in time_str.lower():
                return now - timedelta(hours=num)
            elif '分钟前' in time_str or 'minute' in time_str.lower():
                return now - timedelta(minutes=num)
            elif '秒前' in time_str or 'second' in time_str.lower():
                return now - timedelta(seconds=num)
            
        except Exception as e:
            logger.debug(f"Failed to parse relative time: {time_str}, error: {e}")
        
        return None
    
    def _parse_detail_to_job(self, detail: Dict[str, Any], url: str) -> JobItem:
        """将详情数据转换为JobItem，并在必要时使用 LLM 兜底"""
        title = detail.get('title', '')
        description = detail.get('description', '')
        
        # Step 1: 优先使用提取的职位名称和公司名
        job_title = detail.get('job_title')
        company = detail.get('company_name')
        
        # Step 2: 如果没有提取到，尝试从标题中提取
        if not job_title or not company:
            extracted_title, extracted_company = self._extract_job_title_and_company(title, description)
            if not job_title:
                job_title = extracted_title
            if not company:
                company = extracted_company
        
        # Step 3: 如果还是没有公司名，使用旧的提取方法
        if not company:
            company = self._extract_company_from_title(title)
        
        # Step 3.2: 验证公司名是否有效，无效则尝试从描述中提取
        if company and not self._is_valid_company(company):
            logger.debug(f"Company '{company}' is invalid, trying to extract from description")
            company = self._extract_company_from_description(description)
        
        # Step 3.3: 如果公司名仍然无效或为空，尝试从描述中提取
        if not company or not self._is_valid_company(company):
            desc_company = self._extract_company_from_description(description)
            if desc_company and self._is_valid_company(desc_company):
                company = desc_company
        
        # Step 3.5: 如果还是没有职位名称，尝试从描述中提取
        if not job_title or len(job_title) > 40:
            desc_job_title = self._extract_job_title_from_description(description)
            if desc_job_title:
                job_title = desc_job_title
        
        # Step 3.6: 如果职位名称仍然无效（只是一个标签），从描述中提取
        if job_title:
            # 检测只是标签的情况
            tag_patterns = [r'^[（(【\[][^）)】\]]+[）)】\]]$']
            work_modes = {'全职', '兼职', '远程', '坐班', '全职坐班'}
            is_invalid_title = (
                any(re.match(p, job_title) for p in tag_patterns) or
                job_title.strip('（）()【】[]') in work_modes or
                len(job_title) < 2
            )
            if is_invalid_title:
                desc_job_title = self._extract_job_title_from_description(description)
                if desc_job_title:
                    job_title = desc_job_title
        
        # 从标题和描述中提取其他信息
        combined_text = title + " " + description
        city = self._extract_city_from_text(combined_text)
        salary_info = self._extract_salary(combined_text)
        
        # 判断是否远程 - 结合标签和文本
        work_mode = detail.get('work_mode', '')
        is_remote = any(kw in title.lower() or kw in description.lower() or kw in (work_mode or '').lower()
                       for kw in ['远程', 'remote', '在家', '居家'])
        
        # 提取远程类型
        remote_type = None
        if work_mode:
            if '全职远程' in work_mode:
                remote_type = '全职远程'
                is_remote = True
            elif '兼职' in work_mode and '远程' in work_mode:
                remote_type = '兼职远程'
                is_remote = True
            elif '远程' in work_mode:
                remote_type = '远程'
                is_remote = True
            elif '兼职' in work_mode:
                remote_type = '兼职'
        elif is_remote:
            remote_type = '远程'
        
        skills = self.extract_skills(combined_text)
        
        # 提取经验和学历要求
        experience_required = self._extract_experience_required(description)
        education_required = self._extract_education_required(description)
        
        # 使用提取的职位名称，如果没有则使用清理后的标题
        if not job_title:
            job_title = self._clean_job_title(title, company)
        
        # 提取source_id
        source_id = url.split('/')[-1]
        
        # 构建联系信息字符串
        contact_info = detail.get('contact_info', {})
        contact_str_parts = []
        if contact_info.get('email'):
            contact_str_parts.append(f"邮箱: {contact_info['email']}")
        if contact_info.get('wechat'):
            contact_str_parts.append(f"微信: {contact_info['wechat']}")
        if contact_info.get('phone'):
            contact_str_parts.append(f"电话: {contact_info['phone']}")
        if contact_info.get('telegram'):
            contact_str_parts.append(f"Telegram: {contact_info['telegram']}")
        
        contact_str = " | ".join(contact_str_parts) if contact_str_parts else None
        
        # 提取行业/领域
        company_industry = detail.get('field')
        
        # 提取招聘类型（企业直招/猎头等）
        recruitment_type = detail.get('recruitment_type')
        
        # 创建初始 JobItem
        job = JobItem(
            title=job_title or title,
            raw_title=title,
            company=company or "未知公司",
            url=url,
            source=self.SOURCE_NAME,
            city=city,
            salary_min=salary_info.get('min'),
            salary_max=salary_info.get('max'),
            salary_raw=salary_info.get('raw'),
            description=description,  # 完整的JD
            is_remote=is_remote,
            remote_type=remote_type,  # 使用详细的远程类型
            skills=skills,
            source_id=source_id,
            publisher_name=detail.get('author'),
            pub_date=detail.get('pub_date'),
            tags=detail.get('tags', []),
            # 经验和学历要求
            experience_required=experience_required,
            education_required=education_required,
            # 联系方式 - 使用独立字段
            contact_email=contact_info.get('email'),
            contact_wechat=contact_info.get('wechat'),
            contact_phone=contact_info.get('phone'),
            contact_telegram=contact_info.get('telegram'),
            contact_info=contact_str,  # 综合字符串
            # 其他链接
            company_website=detail.get('company_website'),
            application_link=detail.get('application_link'),
            application_url=detail.get('application_link'),  # 别名
            # 新增字段
            company_industry=company_industry,
        )
        
        # Step 4: 检查是否需要 LLM 兜底
        if self._needs_llm_parsing(job):
            logger.info(f"Using LLM to parse: {title[:50]}... (company={job.company}, title_len={len(job.title)})")
            llm_result = self._parse_with_llm(title, description)
            if llm_result:
                job = self._merge_llm_result(job, llm_result)
                logger.info(f"LLM result merged: company={job.company}, title={job.title[:30]}...")
        
        return job
    
    async def save_jobs_to_db(self, jobs: List[JobItem], batch_size: int = 50) -> int:
        """
        智能批量保存职位到数据库（优化版 - 2024-02-13）
        
        策略：
        1. 正常情况：批量插入，每 batch_size 个 commit 一次（减少 98% 的数据库压力）
        2. 失败时：自动降级为逐个重试，确保不丢数据
        
        Args:
            jobs: JobItem 列表
            batch_size: 批量大小，默认 50（可根据实际情况调整）
        
        Returns:
            成功保存的数量
        """
        import hashlib
        import json
        from app.services.job_quality import is_complete_job_payload, job_payload_quality_reason
        
        if not jobs:
            return 0

        valid_jobs = []
        for job in jobs:
            payload = job.to_dict()
            if not is_complete_job_payload(payload):
                logger.debug(
                    "Skipping incomplete Eleduck job: {} @ {} ({})",
                    payload.get("title"),
                    payload.get("company"),
                    job_payload_quality_reason(payload),
                )
                continue
            valid_jobs.append(job)

        if len(valid_jobs) != len(jobs):
            logger.info(f"Eleduck skipped {len(jobs) - len(valid_jobs)}/{len(jobs)} incomplete jobs before DB insert")
        jobs = valid_jobs
        if not jobs:
            return 0
        
        saved = 0
        total_batches = (len(jobs) + batch_size - 1) // batch_size
        
        logger.info(f"📦 Starting smart batch insert: {len(jobs)} jobs, {total_batches} batches (size={batch_size})")
        
        # 按批次处理
        for batch_idx in range(0, len(jobs), batch_size):
            batch = jobs[batch_idx:batch_idx + batch_size]
            batch_num = batch_idx // batch_size + 1
            
            conn = None
            try:
                conn = self._get_db_connection()
                if conn is None:
                    logger.warning(f"❌ Failed to get DB connection for batch {batch_num}/{total_batches}")
                    continue
                
                # 尝试批量插入
                batch_saved = 0
                with conn.cursor() as cursor:
                    for job in batch:
                        try:
                            # 检查是否已存在
                            url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                            cursor.execute(
                                "SELECT id FROM jobs WHERE url_hash = %s LIMIT 1",
                                (url_hash,)
                            )
                            if cursor.fetchone():
                                logger.debug(f"Job already exists: {job.source_id}")
                                continue
                            
                            # 准备数据
                            job_data = job.to_dict()
                            job_data['url_hash'] = url_hash
                            
                            # 转换 JSON 字段
                            if job_data.get('city'):
                                if isinstance(job_data['city'], str):
                                    job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                                elif isinstance(job_data['city'], list):
                                    job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
                                else:
                                    job_data['city'] = None
                            else:
                                job_data['city'] = None
                            
                            if job_data.get('tags'):
                                job_data['tags'] = json.dumps(job_data['tags'], ensure_ascii=False)
                            else:
                                job_data['tags'] = None
                            
                            if job_data.get('skills'):
                                job_data['skills'] = json.dumps(job_data['skills'], ensure_ascii=False)
                            else:
                                job_data['skills'] = None
                            
                            # 设置默认值
                            if not job_data.get('job_type'):
                                job_data['job_type'] = 'full-time'
                            
                            job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                            
                            # 构建 INSERT 语句
                            columns = [
                                'title', 'company', 'url', 'source', 'url_hash',
                                'city', 'salary_min', 'salary_max', 'salary_raw',
                                'description', 'benefits',
                                'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                                'company_size', 'company_industry',
                                'experience_required', 'education_required', 'job_type', 'is_remote',
                                'tags', 'skills', 'source_id',
                                'publisher_name', 'pub_date',
                                'contact_email', 'contact_phone', 'contact_wechat'
                            ]
                            
                            insert_columns = []
                            insert_values = []
                            
                            for col in columns:
                                value = job_data.get(col)
                                if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                    insert_columns.append(col)
                                    insert_values.append(value)
                                elif value is not None:
                                    insert_columns.append(col)
                                    insert_values.append(value)
                            
                            placeholders = ', '.join(['%s'] * len(insert_columns))
                            column_names = ', '.join(insert_columns)
                            
                            insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                            cursor.execute(insert_sql, tuple(insert_values))
                            batch_saved += 1
                            
                        except Exception as e:
                            logger.warning(f"⚠️ Error preparing job in batch: {e}")
                            continue
                    
                    # 批量 commit
                    conn.commit()
                    saved += batch_saved
                    logger.info(f"✅ Batch {batch_num}/{total_batches}: saved {batch_saved}/{len(batch)} jobs (total: {saved})")
                    
            except Exception as e:
                logger.warning(f"⚠️ Batch {batch_num}/{total_batches} failed: {e}, retrying individually...")
                if conn:
                    try:
                        conn.rollback()
                    except:
                        pass
                
                # 降级：逐个重试这一批
                for job in batch:
                    retry_conn = None
                    try:
                        retry_conn = self._get_db_connection()
                        if not retry_conn:
                            continue
                        
                        with retry_conn.cursor() as cursor:
                            # 检查重复
                            url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                            cursor.execute("SELECT id FROM jobs WHERE url_hash = %s LIMIT 1", (url_hash,))
                            if cursor.fetchone():
                                continue
                            
                            # 准备并插入数据（复用上面的逻辑）
                            job_data = job.to_dict()
                            job_data['url_hash'] = url_hash
                            
                            # JSON 字段转换
                            if job_data.get('city'):
                                if isinstance(job_data['city'], str):
                                    job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                                elif isinstance(job_data['city'], list):
                                    job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
                                else:
                                    job_data['city'] = None
                            else:
                                job_data['city'] = None
                            
                            if job_data.get('tags'):
                                job_data['tags'] = json.dumps(job_data['tags'], ensure_ascii=False)
                            else:
                                job_data['tags'] = None
                            
                            if job_data.get('skills'):
                                job_data['skills'] = json.dumps(job_data['skills'], ensure_ascii=False)
                            else:
                                job_data['skills'] = None
                            
                            if not job_data.get('job_type'):
                                job_data['job_type'] = 'full-time'
                            
                            job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                            
                            columns = [
                                'title', 'company', 'url', 'source', 'url_hash',
                                'city', 'salary_min', 'salary_max', 'salary_raw',
                                'description', 'benefits',
                                'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                                'company_size', 'company_industry',
                                'experience_required', 'education_required', 'job_type', 'is_remote',
                                'tags', 'skills', 'source_id',
                                'publisher_name', 'pub_date',
                                'contact_email', 'contact_phone', 'contact_wechat'
                            ]
                            
                            insert_columns = []
                            insert_values = []
                            
                            for col in columns:
                                value = job_data.get(col)
                                if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                    insert_columns.append(col)
                                    insert_values.append(value)
                                elif value is not None:
                                    insert_columns.append(col)
                                    insert_values.append(value)
                            
                            placeholders = ', '.join(['%s'] * len(insert_columns))
                            column_names = ', '.join(insert_columns)
                            
                            insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                            cursor.execute(insert_sql, tuple(insert_values))
                            retry_conn.commit()
                            saved += 1
                            
                    except Exception as e2:
                        logger.error(f"❌ Failed to save job individually: {job.title[:30]}, error: {e2}")
                    finally:
                        if retry_conn:
                            try:
                                retry_conn.close()
                            except:
                                pass
                
                logger.info(f"🔄 Batch {batch_num} retry completed")
                
            finally:
                if conn:
                    try:
                        conn.close()
                    except:
                        pass
        
        logger.info(f"✅ Smart batch insert completed: {saved}/{len(jobs)} jobs saved")
        return saved

"""
URL content fetcher for JD parsing from URLs.
"""
import httpx
import re
import json
import asyncio
from bs4 import BeautifulSoup
from loguru import logger
from typing import Optional, Tuple
from urllib.parse import urlparse, parse_qs

# Playwright 可能未安装，延迟导入
_playwright_available = None


class URLFetchError(Exception):
    """Exception raised when URL fetching fails."""
    
    def __init__(self, message: str, url: str):
        self.message = message
        self.url = url
        super().__init__(message)


def detect_job_site(url: str) -> Optional[str]:
    """
    Detect which job site the URL belongs to.
    
    Returns:
        Site identifier: 'boss_zhipin', 'liepin', 'zhilian', 'lagou', 'linkedin', or None
    """
    parsed = urlparse(url)
    domain = parsed.netloc.lower()
    
    if 'zhipin.com' in domain or 'bosszhipin' in domain:
        return 'boss_zhipin'
    elif 'liepin.com' in domain:
        return 'liepin'
    elif 'zhaopin.com' in domain:
        return 'zhilian'
    elif 'lagou.com' in domain:
        return 'lagou'
    elif 'linkedin.com' in domain:
        return 'linkedin'
    
    return None


def convert_boss_mobile_to_pc_url(mobile_url: str) -> str:
    """尝试将 Boss直聘移动端 URL 转换为 PC 端 URL"""
    # m.zhipin.com/mpa/html/weijd/weijd-job/xxx -> www.zhipin.com/job_detail/xxx.html
    # 提取 job ID（通常是 URL 最后一部分）
    match = re.search(r'/weijd-job/([^?]+)', mobile_url)
    if match:
        job_id = match.group(1)
        return f"https://www.zhipin.com/job_detail/{job_id}.html"
    return None


async def fetch_with_playwright(url: str, timeout: float = 15.0) -> Optional[str]:
    """
    使用 Playwright 渲染动态页面并获取内容。
    
    Args:
        url: 要抓取的 URL
        timeout: 超时时间（秒）
    
    Returns:
        页面 HTML 内容，如果失败返回 None
    """
    global _playwright_available
    
    # 检查 Playwright 是否可用
    if _playwright_available is False:
        return None
    
    try:
        from playwright.async_api import async_playwright
        _playwright_available = True
    except ImportError:
        logger.warning("Playwright 未安装，无法抓取动态页面")
        _playwright_available = False
        return None
    
    try:
        async with async_playwright() as p:
            # 使用 Chromium 浏览器
            browser = await p.chromium.launch(headless=True)
            context = await browser.new_context(
                user_agent="Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1",
                viewport={"width": 390, "height": 844}
            )
            page = await context.new_page()
            
            # 访问页面
            await page.goto(url, wait_until="networkidle", timeout=timeout * 1000)
            
            # 等待内容加载
            await page.wait_for_timeout(2000)  # 额外等待 2 秒让 JS 执行完
            
            # 获取页面内容
            html_content = await page.content()
            
            await browser.close()
            
            logger.info(f"Playwright 成功获取页面: {url}, 长度: {len(html_content)}")
            return html_content
            
    except Exception as e:
        logger.error(f"Playwright 抓取失败: {url}, 错误: {str(e)}")
        return None


async def fetch_boss_zhipin_jd(url: str, timeout: float = 15.0) -> str:
    """
    Fetch JD content from Boss直聘.
    
    Boss直聘的移动端页面使用 JavaScript 渲染，需要特殊处理。
    尝试多种方式获取内容：
    1. 尝试转换为 PC 端 URL 并请求
    2. 直接请求移动端页面
    3. 从页面中提取 JSON 数据
    """
    urls_to_try = [url]
    
    # 尝试转换为 PC 端 URL
    pc_url = convert_boss_mobile_to_pc_url(url)
    if pc_url:
        urls_to_try.insert(0, pc_url)  # 优先尝试 PC 端
        logger.info(f"转换为 PC 端 URL: {pc_url}")
    
    # 不同的 User-Agent 配置
    user_agents = [
        # PC Chrome
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        # Mobile Safari
        "Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1",
    ]
    
    html_content = None
    last_error = None
    
    for try_url in urls_to_try:
        for ua in user_agents:
            headers = {
                "User-Agent": ua,
                "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
                "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
                "Referer": "https://www.zhipin.com/",
                "Cache-Control": "no-cache",
            }
            
            try:
                async with httpx.AsyncClient(timeout=timeout, follow_redirects=True) as client:
                    response = await client.get(try_url, headers=headers)
                    response.raise_for_status()
                    html_content = response.text
                    logger.info(f"成功获取页面: {try_url}, 长度: {len(html_content)}")
                    break
            except Exception as e:
                last_error = e
                logger.debug(f"尝试 {try_url} 失败: {str(e)}")
                continue
        
        if html_content:
            break
    
    if not html_content:
        if last_error:
            raise URLFetchError(f"获取Boss直聘页面失败: {str(last_error)}", url)
        raise URLFetchError("无法获取Boss直聘页面", url)
    
    # 尝试从页面中提取职位信息
    soup = BeautifulSoup(html_content, "lxml")
    
    # 方法1: 尝试从 script 标签中提取 JSON 数据
    job_info_parts = []
    
    # 查找包含职位数据的 script 标签
    for script in soup.find_all("script"):
        script_text = script.string or ""
        # 查找 window.__INITIAL_STATE__ 或类似的数据
        if "__INITIAL_STATE__" in script_text or "jobInfo" in script_text:
            try:
                # 尝试提取 JSON
                json_match = re.search(r'window\.__INITIAL_STATE__\s*=\s*({.*?});', script_text, re.DOTALL)
                if json_match:
                    data = json.loads(json_match.group(1))
                    # 尝试从数据中提取职位信息
                    if "jobInfo" in data:
                        job_data = data["jobInfo"]
                        if "jobName" in job_data:
                            job_info_parts.append(f"职位名称: {job_data['jobName']}")
                        if "brandName" in job_data:
                            job_info_parts.append(f"公司名称: {job_data['brandName']}")
                        if "salaryDesc" in job_data:
                            job_info_parts.append(f"薪资: {job_data['salaryDesc']}")
                        if "cityName" in job_data:
                            job_info_parts.append(f"工作地点: {job_data['cityName']}")
                        if "jobLabels" in job_data:
                            job_info_parts.append(f"标签: {', '.join(job_data['jobLabels'])}")
                        if "postDescription" in job_data:
                            job_info_parts.append(f"\n职位描述:\n{job_data['postDescription']}")
            except (json.JSONDecodeError, KeyError):
                pass
    
    # 方法2: 从 HTML 元素中提取
    if not job_info_parts:
        # 尝试提取职位标题
        title_elem = soup.find("div", class_="job-title") or soup.find("h1", class_="name") or soup.find("div", class_="job-name")
        if title_elem:
            job_info_parts.append(f"职位名称: {title_elem.get_text(strip=True)}")
        
        # 尝试提取公司名称
        company_elem = soup.find("div", class_="company-name") or soup.find("a", class_="company-name") or soup.find("div", class_="info-company")
        if company_elem:
            job_info_parts.append(f"公司名称: {company_elem.get_text(strip=True)}")
        
        # 尝试提取薪资
        salary_elem = soup.find("span", class_="salary") or soup.find("div", class_="salary")
        if salary_elem:
            job_info_parts.append(f"薪资: {salary_elem.get_text(strip=True)}")
        
        # 尝试提取职位描述
        desc_elem = soup.find("div", class_="job-detail") or soup.find("div", class_="job-sec") or soup.find("div", class_="text")
        if desc_elem:
            desc_text = desc_elem.get_text(separator="\n", strip=True)
            job_info_parts.append(f"\n职位描述:\n{desc_text}")
    
    # 方法3: 如果以上都失败，提取页面主要文本
    if not job_info_parts:
        # 移除不需要的元素
        for element in soup(["script", "style", "nav", "header", "footer", "aside"]):
            element.decompose()
        
        # 获取主要内容区域
        main_content = soup.find("div", class_="job-detail") or soup.find("main") or soup.find("body")
        if main_content:
            text = main_content.get_text(separator="\n", strip=True)
            text = re.sub(r'\n{3,}', '\n\n', text)
            if len(text) > 50:
                return text
    
    if job_info_parts:
        return "\n".join(job_info_parts)
    
    # 方法4: 使用 Playwright 渲染动态页面
    logger.info(f"普通抓取未提取到内容，尝试使用 Playwright: {url}")
    playwright_html = await fetch_with_playwright(url, timeout=20.0)
    
    if playwright_html:
        soup = BeautifulSoup(playwright_html, "lxml")
        job_info_parts = []
        
        # 尝试从渲染后的页面提取信息
        # Boss直聘移动端页面的常见类名
        title_selectors = [
            ("div", "job-title"), ("h1", "name"), ("div", "job-name"),
            ("div", "title"), ("span", "job-name")
        ]
        for tag, cls in title_selectors:
            elem = soup.find(tag, class_=cls)
            if elem:
                job_info_parts.append(f"职位名称: {elem.get_text(strip=True)}")
                break
        
        company_selectors = [
            ("div", "company-name"), ("a", "company-name"), ("div", "info-company"),
            ("span", "company"), ("div", "company")
        ]
        for tag, cls in company_selectors:
            elem = soup.find(tag, class_=cls)
            if elem:
                job_info_parts.append(f"公司名称: {elem.get_text(strip=True)}")
                break
        
        salary_selectors = [("span", "salary"), ("div", "salary"), ("span", "red")]
        for tag, cls in salary_selectors:
            elem = soup.find(tag, class_=cls)
            if elem:
                job_info_parts.append(f"薪资: {elem.get_text(strip=True)}")
                break
        
        # 尝试提取职位描述
        desc_selectors = [
            ("div", "job-detail"), ("div", "job-sec"), ("div", "text"),
            ("div", "job-desc"), ("div", "detail-content")
        ]
        for tag, cls in desc_selectors:
            elem = soup.find(tag, class_=cls)
            if elem:
                desc_text = elem.get_text(separator="\n", strip=True)
                if len(desc_text) > 20:
                    job_info_parts.append(f"\n职位描述:\n{desc_text}")
                    break
        
        if job_info_parts:
            logger.info(f"Playwright 成功提取到职位信息: {len(job_info_parts)} 个字段")
            return "\n".join(job_info_parts)
        
        # 如果还是没有，提取页面主要文本
        for element in soup(["script", "style", "nav", "header", "footer"]):
            element.decompose()
        text = soup.get_text(separator="\n", strip=True)
        text = re.sub(r'\n{3,}', '\n\n', text)
        if len(text) > 100:
            logger.info(f"Playwright 提取页面文本，长度: {len(text)}")
            return text[:3000]
    
    raise URLFetchError("该链接无法直接抓取，请复制 JD 文本粘贴", url)


async def fetch_jd_from_url(url: str, timeout: float = 15.0) -> str:
    """
    Fetch JD content from a URL.
    
    This implementation:
    1. Detects the job site
    2. Uses site-specific parsers for popular job sites
    3. Falls back to generic HTML parsing
    
    Args:
        url: URL to fetch
        timeout: Request timeout in seconds
    
    Returns:
        Extracted text content
    
    Raises:
        URLFetchError: If fetching fails
    """
    # Detect job site and use specialized parser
    site = detect_job_site(url)
    
    if site == 'boss_zhipin':
        logger.info(f"Detected Boss直聘 URL, using specialized parser: {url}")
        return await fetch_boss_zhipin_jd(url, timeout)
    
    # Generic fetcher for other sites
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
    }
    
    try:
        async with httpx.AsyncClient(timeout=timeout, follow_redirects=True) as client:
            response = await client.get(url, headers=headers)
            response.raise_for_status()
            
            html_content = response.text
            
    except httpx.TimeoutException:
        logger.error(f"Timeout fetching URL: {url}")
        raise URLFetchError("请求超时，请稍后重试或直接粘贴JD文本", url)
    except httpx.HTTPStatusError as e:
        logger.error(f"HTTP error fetching URL: {url}, status: {e.response.status_code}")
        raise URLFetchError(f"无法访问页面 (HTTP {e.response.status_code})", url)
    except Exception as e:
        logger.error(f"Error fetching URL: {url}, error: {str(e)}")
        raise URLFetchError(f"获取页面失败: {str(e)}", url)
    
    # Parse HTML and extract text
    try:
        soup = BeautifulSoup(html_content, "lxml")
        
        # Remove script and style elements
        for element in soup(["script", "style", "nav", "header", "footer", "aside"]):
            element.decompose()
        
        # Get text content
        text = soup.get_text(separator="\n", strip=True)
        
        # Clean up multiple newlines
        text = re.sub(r'\n{3,}', '\n\n', text)
        
        if not text or len(text) < 50:
            raise URLFetchError("无法从页面提取有效内容，请直接粘贴JD文本", url)
        
        return text
        
    except URLFetchError:
        raise
    except Exception as e:
        logger.error(f"Error parsing HTML from URL: {url}, error: {str(e)}")
        raise URLFetchError(f"解析页面失败: {str(e)}", url)


def extract_jd_text_sync(html_content: str) -> str:
    """
    Synchronous version of text extraction from HTML.
    
    Args:
        html_content: Raw HTML content
    
    Returns:
        Extracted text content
    """
    soup = BeautifulSoup(html_content, "lxml")
    
    # Remove script and style elements
    for element in soup(["script", "style", "nav", "header", "footer", "aside"]):
        element.decompose()
    
    # Get text content
    text = soup.get_text(separator="\n", strip=True)
    
    # Clean up multiple newlines
    import re
    text = re.sub(r'\n{3,}', '\n\n', text)
    
    return text

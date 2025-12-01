"""
URL content fetcher for JD parsing from URLs.
"""
import httpx
from bs4 import BeautifulSoup
from loguru import logger
from typing import Optional


class URLFetchError(Exception):
    """Exception raised when URL fetching fails."""
    
    def __init__(self, message: str, url: str):
        self.message = message
        self.url = url
        super().__init__(message)


async def fetch_jd_from_url(url: str, timeout: float = 10.0) -> str:
    """
    Fetch JD content from a URL.
    
    This is a simple implementation that:
    1. Fetches the HTML content
    2. Extracts text from the body
    3. Cleans up whitespace
    
    For production, you may want to add:
    - Site-specific parsers for popular job sites
    - JavaScript rendering support
    - Rate limiting
    
    Args:
        url: URL to fetch
        timeout: Request timeout in seconds
    
    Returns:
        Extracted text content
    
    Raises:
        URLFetchError: If fetching fails
    """
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
    }
    
    try:
        async with httpx.AsyncClient(timeout=timeout, follow_redirects=True) as client:
            response = await client.get(url, headers=headers)
            response.raise_for_status()
            
            html_content = response.text
            
    except httpx.TimeoutException:
        logger.error(f"Timeout fetching URL: {url}")
        raise URLFetchError("Request timeout", url)
    except httpx.HTTPStatusError as e:
        logger.error(f"HTTP error fetching URL: {url}, status: {e.response.status_code}")
        raise URLFetchError(f"HTTP error: {e.response.status_code}", url)
    except Exception as e:
        logger.error(f"Error fetching URL: {url}, error: {str(e)}")
        raise URLFetchError(f"Failed to fetch URL: {str(e)}", url)
    
    # Parse HTML and extract text
    try:
        soup = BeautifulSoup(html_content, "lxml")
        
        # Remove script and style elements
        for element in soup(["script", "style", "nav", "header", "footer", "aside"]):
            element.decompose()
        
        # Get text content
        text = soup.get_text(separator="\n", strip=True)
        
        # Clean up multiple newlines
        import re
        text = re.sub(r'\n{3,}', '\n\n', text)
        
        if not text or len(text) < 50:
            raise URLFetchError("Could not extract meaningful content from URL", url)
        
        return text
        
    except URLFetchError:
        raise
    except Exception as e:
        logger.error(f"Error parsing HTML from URL: {url}, error: {str(e)}")
        raise URLFetchError(f"Failed to parse HTML: {str(e)}", url)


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

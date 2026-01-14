#!/usr/bin/env python3
"""Test V2EX HTML structure to debug scraper."""
import asyncio
import httpx
from bs4 import BeautifulSoup

async def test_v2ex_html():
    """Fetch and analyze V2EX HTML structure."""
    url = "https://www.v2ex.com/go/jobs?p=1"
    
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
        "Referer": "https://www.v2ex.com/",
    }
    
    async with httpx.AsyncClient(headers=headers, timeout=30.0, follow_redirects=True) as client:
        print(f"Fetching: {url}")
        response = await client.get(url)
        response.raise_for_status()
        
        soup = BeautifulSoup(response.text, "lxml")
        
        print("\n" + "="*60)
        print("Testing different selectors:")
        print("="*60)
        
        # Test selector 1: div.cell.item
        items1 = soup.select("div.cell.item")
        print(f"\n1. 'div.cell.item': {len(items1)} items")
        if items1:
            print(f"   First item classes: {items1[0].get('class')}")
            print(f"   First item HTML (first 200 chars): {str(items1[0])[:200]}")
        
        # Test selector 2: div.cell[class*='t_']
        items2 = soup.select("div.cell[class*='t_']")
        print(f"\n2. 'div.cell[class*=\"t_\"]': {len(items2)} items")
        if items2:
            print(f"   First item classes: {items2[0].get('class')}")
            print(f"   First item HTML (first 200 chars): {str(items2[0])[:200]}")
        
        # Test selector 3: div.cell
        items3 = soup.select("div.cell")
        print(f"\n3. 'div.cell': {len(items3)} items")
        if items3:
            print(f"   First item classes: {items3[0].get('class')}")
        
        # Test link selectors
        if items1:
            print(f"\n4. Testing link selectors in first item:")
            item = items1[0]
            link1 = item.select_one("a.topic-link")
            link2 = item.select_one("span.item_title a")
            link3 = item.select_one("a")
            print(f"   'a.topic-link': {link1 is not None}")
            print(f"   'span.item_title a': {link2 is not None}")
            print(f"   'a': {link3 is not None}")
            if link1:
                print(f"   topic-link text: {link1.get_text(strip=True)[:50]}")
            if link2:
                print(f"   item_title a text: {link2.get_text(strip=True)[:50]}")
        
        # Show sample HTML structure
        print(f"\n5. Sample HTML structure (first 500 chars):")
        print(response.text[:500])

if __name__ == "__main__":
    asyncio.run(test_v2ex_html())


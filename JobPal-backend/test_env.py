#!/usr/bin/env python3
import sys
print(f"Python: {sys.version}")
print(f"Path: {sys.path[0]}")

try:
    import httpx
    print("✓ httpx")
except:
    print("✗ httpx")

try:
    from bs4 import BeautifulSoup
    print("✓ BeautifulSoup")
except:
    print("✗ BeautifulSoup")

try:
    from loguru import logger
    print("✓ loguru")
except:
    print("✗ loguru")

try:
    import asyncio
    print("✓ asyncio")
    
    async def test():
        print("✓ async works")
        return "OK"
    
    result = asyncio.run(test())
    print(f"✓ asyncio.run: {result}")
except Exception as e:
    print(f"✗ asyncio: {e}")

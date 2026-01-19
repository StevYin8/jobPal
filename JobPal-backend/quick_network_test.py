#!/usr/bin/env python3
"""Quick network test for V2EX"""
import sys
import ssl

print("=" * 60)
print("Quick Network Diagnostic")
print("=" * 60)

# Check SSL version
print(f"\nSSL Version: {ssl.OPENSSL_VERSION}")
print(f"SSL Version Info: {ssl.OPENSSL_VERSION_INFO}")

# Test basic connection
print("\nTesting V2EX connection...")
try:
    import httpx
    import asyncio
    
    async def test():
        # Test 1: With SSL verification (will likely fail)
        print("\n[Test 1] With SSL verification:")
        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                r = await client.get("https://www.v2ex.com/go/jobs")
                print(f"  ✅ Success! Status: {r.status_code}, Size: {len(r.text)} bytes")
        except Exception as e:
            print(f"  ❌ Failed: {type(e).__name__}: {str(e)[:100]}")
        
        # Test 2: Without SSL verification (should work)
        print("\n[Test 2] Without SSL verification:")
        try:
            async with httpx.AsyncClient(timeout=10.0, verify=False) as client:
                r = await client.get("https://www.v2ex.com/go/jobs")
                print(f"  ✅ Success! Status: {r.status_code}, Size: {len(r.text)} bytes")
        except Exception as e:
            print(f"  ❌ Failed: {type(e).__name__}: {str(e)[:100]}")
    
    asyncio.run(test())
    
except ImportError as e:
    print(f"❌ Import error: {e}")
except Exception as e:
    print(f"❌ Error: {e}")

print("\n" + "=" * 60)

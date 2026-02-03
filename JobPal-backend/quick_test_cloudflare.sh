#!/bin/bash
# Quick test script for Cloudflare detection

echo "🚀 Starting Cloudflare detection test..."
echo ""

cd "$(dirname "$0")"

# Run Python test
python3 << 'PYTHON_SCRIPT'
import asyncio
import os
import sys
from pathlib import Path

# Add project to path
sys.path.insert(0, str(Path(__file__).parent))

# Load environment
from dotenv import load_dotenv
load_dotenv()

print(f"✅ Environment loaded")
print(f"📝 CapSolver API Key: {os.getenv('CAPSOLVER_API_KEY', 'NOT SET')[:25]}...")
print("")

# Import and run test
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def test():
    print("🌐 Creating scraper...")
    scraper = EleduckPlaywrightScraper(headless=False)
    
    print("📡 Fetching Eleduck jobs (this will test Cloudflare detection)...")
    print("")
    
    try:
        jobs = await scraper.fetch_job_list(
            page=1,
            fetch_detail=False,  # Don't fetch details, just test page load
            check_duplicate=False,
            save_batch_size=0
        )
        
        print("")
        print(f"✅ Test complete! Found {len(jobs)} jobs")
        
    except Exception as e:
        print(f"❌ Error: {e}")
    finally:
        await scraper.close()
        print("")
        print("🔍 Check for debug files:")
        print("  - cloudflare_page_debug.html")
        print("  - cloudflare_page_debug.png")
        print("  - cloudflare_challenge_page.html")

asyncio.run(test())
PYTHON_SCRIPT

echo ""
echo "✅ Test finished!"
echo ""
echo "📄 Debug files created (if Cloudflare was detected):"
ls -lh cloudflare*.html cloudflare*.png 2>/dev/null || echo "  (no debug files - Cloudflare may not have been triggered)"

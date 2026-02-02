#!/usr/bin/env python3
"""
Quick script to run comprehensive pipeline test
"""
import sys
import os
2
# Add parent directory to path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from tests.test_scraper import test_comprehensive_pipeline

if __name__ == "__main__":
    print("Starting comprehensive pipeline test...")
    print("This will test: scraping → parsing → splitting → validation")
    print("No data will be saved to database\n")
    
    try:
        result = test_comprehensive_pipeline()
        print("\n✅ Test completed successfully!")
        print(f"Processed {len(result) if result else 0} jobs")
    except KeyboardInterrupt:
        print("\n\n⚠️  Test interrupted by user")
    except Exception as e:
        print(f"\n\n❌ Test failed with error: {e}")
        import traceback
        traceback.print_exc()

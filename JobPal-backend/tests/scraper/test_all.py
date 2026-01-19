"""
Run all scraper tests.

Usage:
    pytest tests/scraper/test_all.py -v
    python3 tests/scraper/test_all.py
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from tests.scraper.test_v2ex import *
from tests.scraper.test_eleduck import *


if __name__ == "__main__":
    print("Run with: pytest tests/scraper/ -v")

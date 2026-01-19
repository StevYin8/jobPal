#!/bin/bash
# Quick syntax check for all Python files

echo "Checking Python syntax..."

# Check main files
python3 -m py_compile app/services/scraper/sources/v2ex.py && echo "✓ v2ex.py OK" || echo "✗ v2ex.py FAILED"
python3 -m py_compile tests/test_scraper.py && echo "✓ test_scraper.py OK" || echo "✗ test_scraper.py FAILED"
python3 -m py_compile app/services/jd_parser.py && echo "✓ jd_parser.py OK" || echo "✗ jd_parser.py FAILED"
python3 -m py_compile app/services/multi_position_detector.py && echo "✓ multi_position_detector.py OK" || echo "✗ multi_position_detector.py FAILED"

echo ""
echo "All syntax checks completed!"

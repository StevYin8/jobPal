import os, sys
from pathlib import Path
root = Path('/Users/stev/Projects/jobPal/JobPal-backend')
os.chdir(root)
sys.path.insert(0, str(root))
from tests.scraper.test_smoke_company_scraper import main
sys.argv = ['test_smoke_company_scraper.py', '--only', 'microsoft_cn,china_mobile,smic,comac,intel_cn,amazon_cn,china_telecom,china_unicom,byd,catl,xpeng,tcl', '--timeout', '120']
raise SystemExit(main())

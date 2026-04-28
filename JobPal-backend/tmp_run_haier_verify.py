import subprocess, sys
cmds = [
    [sys.executable, '-m', 'pytest', 'tests/unit/test_company_stage2_config.py', '-q'],
    [sys.executable, 'tests/scraper/test_smoke_company_scraper.py', '--only', 'haier'],
]
for cmd in cmds:
    print('$', ' '.join(cmd), flush=True)
    r = subprocess.run(cmd)
    if r.returncode != 0:
        raise SystemExit(r.returncode)

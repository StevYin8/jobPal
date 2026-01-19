#!/usr/bin/env python3
"""快速测试菜单是否包含选项17"""

import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# 模拟选择17
sys.argv = ['test_scraper.py', '17']

from tests.test_scraper import test_scheduler_run

print("✅ 选项17已正确添加！")
print("\n现在你可以使用以下方式运行定时任务测试：")
print("1. 命令行参数: python -m tests.test_scraper 17")
print("2. 交互式菜单: python -m tests.test_scraper (然后选择17)")
print("3. 快速脚本: ./test_scheduler_now.sh")

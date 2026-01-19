#!/usr/bin/env python3
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.multi_position_detector import get_multi_position_detector

test_desc = """
招聘岗位
资深研发负责人 / Tech Lead （中国）
全栈 / 偏后端工程师
iOS / Android 工程师

-------------------------------------
1. 资深研发经理

岗位职责
- 主导中国区工程架构的落地与演进

任职要求
- 5 年以上工程经验

-------------------------------------
2. 全栈/服务端

岗位职责
- 设计、搭建并维护中国区核心后端

任职要求
- 本科及以上学历

-------------------------------------
3. 客户端（ iOS / Android ）

岗位职责
- 负责中国区客户端的开发与维护

任职要求
- 本科及以上学历
"""

detector = get_multi_position_detector()
is_multi = detector.detect_multiple_positions(test_desc)
titles = detector._find_position_titles(test_desc)

print(f"Is multi-position: {is_multi}")
print(f"Found {len(titles)} titles:")
for t in titles:
    print(f"  - {t['title']}")

if is_multi and len(titles) == 3:
    print("\n✅ SUCCESS: Detected 3 positions with number format!")
else:
    print(f"\n❌ FAILED: Expected 3 positions, got {len(titles)}")

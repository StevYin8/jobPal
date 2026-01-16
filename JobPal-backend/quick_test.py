#!/usr/bin/env python3
import sys
print("Starting test...", file=sys.stderr)

from app.services.multi_position_detector import get_multi_position_detector

detector = get_multi_position_detector()
print("Detector loaded", file=sys.stderr)

# 测试职责列表不应该被拆分
jd1 = """
高级 Golang 后台工程师

岗位职责
1、负责公司产品后台服务的设计、开发与维护；
2、主导后台性能优化工作，协同产品团队推进优化落地。

岗位要求
1、本科及以上学历，计算机相关专业，3 年 + 后台开发经验；
2、编程基础扎实，代码风格规范；
3、掌握 MySQL 、Redis 等存储技术。
"""

is_multi = detector.detect_multiple_positions(jd1)
print(f"Test 1 - 职责列表: is_multi={is_multi} (expected: False)", file=sys.stderr)

# 测试真正的多岗位帖子
jd2 = """
我们公司招聘以下岗位：

【前端开发工程师】
负责公司 Web 产品的前端开发
要求：3年以上 React/Vue 经验

【后端开发工程师】
负责公司核心业务系统的后端开发
要求：3年以上 Java/Go 经验

【测试工程师】
负责产品质量保障和自动化测试
要求：2年以上测试经验
"""

is_multi2 = detector.detect_multiple_positions(jd2)
print(f"Test 2 - 多岗位帖子: is_multi={is_multi2} (expected: True)", file=sys.stderr)

print("Done!", file=sys.stderr)

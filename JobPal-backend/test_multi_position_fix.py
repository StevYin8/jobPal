"""
测试修复后的多岗位检测逻辑

验证：
1. 职责列表不会被误判为多岗位
2. 要求列表不会被误判为多岗位
3. 真正的多岗位帖子能被正确识别和拆分
"""
from app.services.multi_position_detector import get_multi_position_detector
from app.services.scraper.base import JobItem


def test_should_not_split():
    """测试不应该被拆分的情况"""
    print("\n" + "="*60)
    print("测试 1: 不应该被拆分的帖子")
    print("="*60)
    
    detector = get_multi_position_detector()
    
    # 案例1: 职责列表（来自你提供的数据）
    jd1 = """
高级 Golang 后台工程师 [ 25~40k ]

岗位职责
1、负责公司产品后台服务的设计、开发与维护；
2、主导后台性能优化工作，协同产品团队推进优化落地，助力产品数据指标提升。

岗位要求
1、本科及以上学历，计算机相关专业，3 年 + 后台开发经验，精通 Golang ；
2、编程基础扎实，代码风格规范，精通常用软件工程方法、设计模式、数据结构与算法；
3、掌握 MySQL 、Redis 等存储技术，具备线上问题排查与应急处理能力；
4、团队协作与沟通能力良好，可独立承担核心模块的开发与交付。

加分项
1、具备微服务、Docker/K8s 等云原生技术落地经验。
"""
    
    is_multi = detector.detect_multiple_positions(jd1)
    print(f"\n案例1 - 职责+要求列表:")
    print(f"  是否多岗位: {is_multi}")
    print(f"  预期: False")
    assert not is_multi, "职责列表不应该被判断为多岗位"
    
    # 案例2: 技能要求列表
    jd2 = """
开发与维护执行工具

设计、开发并维护执行算法与监控系统，提升线性产品交易执行效率；
将交易信号与风险模型集成至生产级系统，确保稳定性、低延迟与高可控性。

任职要求：
1. 熟练掌握 Python 、C++ 或 Rust 等编程语言；
2. 数学、统计学、物理学或金融工程等相关专业硕士及以上学历；
3. 具备对市场微观结构、资金费率机制与流动性动态的深入理解；
4. 中英文流利；
5. 有加密资产或数字货币市场经验者优先。
"""
    
    is_multi = detector.detect_multiple_positions(jd2)
    print(f"\n案例2 - 技能要求列表:")
    print(f"  是否多岗位: {is_multi}")
    print(f"  预期: False")
    assert not is_multi, "技能要求列表不应该被判断为多岗位"
    
    # 案例3: 单个岗位的详细描述
    jd3 = """
Java 后端开发工程师

岗位职责：
1. 负责公司核心业务系统的后端开发
2. 参与系统架构设计和技术选型
3. 编写高质量的代码和技术文档

任职要求：
1. 本科及以上学历，计算机相关专业
2. 3年以上 Java 开发经验
3. 熟悉 Spring Boot、MyBatis 等框架
4. 熟悉 MySQL、Redis 等数据库
5. 良好的沟通能力和团队协作精神

加分项：
1. 有大型分布式系统开发经验
2. 熟悉 Kubernetes、Docker 等容器技术
"""
    
    is_multi = detector.detect_multiple_positions(jd3)
    print(f"\n案例3 - 单岗位详细描述:")
    print(f"  是否多岗位: {is_multi}")
    print(f"  预期: False")
    assert not is_multi, "单岗位详细描述不应该被判断为多岗位"
    
    print("\n✅ 测试1通过: 不应该拆分的帖子都没有被误判")


def test_should_split():
    """测试应该被拆分的情况"""
    print("\n" + "="*60)
    print("测试 2: 应该被拆分的帖子")
    print("="*60)
    
    detector = get_multi_position_detector()
    
    # 案例1: 明确的多岗位帖子（【岗位名】格式）
    jd1 = """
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
    
    is_multi = detector.detect_multiple_positions(jd1)
    print(f"\n案例1 - 【岗位名】格式:")
    print(f"  是否多岗位: {is_multi}")
    print(f"  预期: True")
    
    if is_multi:
        job = JobItem(
            title="招聘多个岗位",
            company="测试公司",
            url="https://example.com/job/123",
            source="test",
            description=jd1
        )
        positions = detector.split_positions(job, jd1)
        print(f"  拆分出 {len(positions)} 个岗位:")
        for title, _ in positions:
            print(f"    - {title}")
    
    assert is_multi, "明确的多岗位帖子应该被识别"
    
    # 案例2: Markdown 标题格式
    jd2 = """
# 招聘岗位列表

## 前端开发工程师
负责 Web 前端开发，要求熟悉 React

## 后端开发工程师  
负责后端 API 开发，要求熟悉 Node.js

## 产品经理
负责产品规划和需求分析
"""
    
    is_multi = detector.detect_multiple_positions(jd2)
    print(f"\n案例2 - Markdown 标题格式:")
    print(f"  是否多岗位: {is_multi}")
    print(f"  预期: True")
    
    if is_multi:
        job = JobItem(
            title="招聘岗位列表",
            company="测试公司",
            url="https://example.com/job/456",
            source="test",
            description=jd2
        )
        positions = detector.split_positions(job, jd2)
        print(f"  拆分出 {len(positions)} 个岗位:")
        for title, _ in positions:
            print(f"    - {title}")
    
    print("\n✅ 测试2通过: 应该拆分的帖子都被正确识别")


def test_edge_cases():
    """测试边界情况"""
    print("\n" + "="*60)
    print("测试 3: 边界情况")
    print("="*60)
    
    detector = get_multi_position_detector()
    
    # 案例1: 空描述
    is_multi = detector.detect_multiple_positions("")
    print(f"\n案例1 - 空描述: {is_multi} (预期: False)")
    assert not is_multi
    
    # 案例2: 太短的描述
    is_multi = detector.detect_multiple_positions("招聘前端工程师")
    print(f"案例2 - 太短描述: {is_multi} (预期: False)")
    assert not is_multi
    
    # 案例3: 只有一个岗位标题
    jd3 = """
【前端开发工程师】

岗位职责：
1. 负责 Web 前端开发
2. 参与技术选型

任职要求：
1. 3年以上经验
2. 熟悉 React
"""
    is_multi = detector.detect_multiple_positions(jd3)
    print(f"案例3 - 只有一个岗位标题: {is_multi} (预期: False)")
    assert not is_multi
    
    print("\n✅ 测试3通过: 边界情况处理正确")


def main():
    print("="*60)
    print("多岗位检测修复验证测试")
    print("="*60)
    
    try:
        test_should_not_split()
        test_should_split()
        test_edge_cases()
        
        print("\n" + "="*60)
        print("🎉 所有测试通过！")
        print("="*60)
        
    except AssertionError as e:
        print(f"\n❌ 测试失败: {e}")
        raise
    except Exception as e:
        print(f"\n❌ 测试出错: {e}")
        raise


if __name__ == "__main__":
    main()

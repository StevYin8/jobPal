"""
测试 JD 解析功能

运行方式：
python test_jd_parser.py
"""
import asyncio
from app.services.jd_parser import get_jd_parser


# 测试用的 JD 文本
SAMPLE_JD = """
关于我们
我们是一家专注于 AI 技术的创业公司，团队来自阿里、字节、腾讯等一线互联网公司。
公司已完成 A 轮融资，规模 50-150 人。

岗位职责
1. 负责后端服务的设计与开发，包括 API 设计、数据库设计等
2. 参与系统架构设计，保证系统的高可用性和可扩展性
3. 优化系统性能，解决高并发场景下的技术难题
4. 参与技术方案评审，推动技术创新

任职要求
1. 本科及以上学历，计算机相关专业
2. 3年以上 Java 开发经验，熟悉 Spring Boot、MyBatis 等框架
3. 熟悉 MySQL、Redis 等数据库，有高并发系统经验者优先
4. 良好的代码习惯和文档能力
5. 有创业公司经验者优先

福利待遇
- 五险一金
- 带薪年假
- 弹性工作时间
- 免费下午茶
- 定期团建
"""


async def test_jd_parser():
    """测试 JD 解析器"""
    print("=" * 60)
    print("测试 JD 解析功能")
    print("=" * 60)
    
    # 获取解析器
    parser = get_jd_parser()
    
    # 解析 JD
    print("\n原始 JD:")
    print("-" * 60)
    print(SAMPLE_JD)
    print("-" * 60)
    
    print("\n开始解析...")
    result = parser.parse_jd(SAMPLE_JD, title="后端开发工程师")
    
    print("\n解析结果:")
    print("=" * 60)
    
    print("\n✅ 解析成功" if result["parse_success"] else "\n❌ 解析失败")
    
    if result["company_intro"]:
        print("\n【公司简介】")
        print("-" * 60)
        print(result["company_intro"])
    
    if result["job_requirements"]:
        print("\n【任职要求】")
        print("-" * 60)
        print(result["job_requirements"])
    
    if result["job_responsibilities"]:
        print("\n【岗位职责】")
        print("-" * 60)
        print(result["job_responsibilities"])
    
    print("\n" + "=" * 60)


if __name__ == "__main__":
    asyncio.run(test_jd_parser())

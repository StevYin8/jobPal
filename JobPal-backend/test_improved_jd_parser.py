#!/usr/bin/env python3
"""
测试改进后的 JD 解析器

验证：
1. description 保持完整不变
2. 正确提取 job_requirements 和 job_responsibilities
3. 正确提取联系方式和地址
4. company_intro 中移除了联系方式和地址
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))

from app.services.jd_parser import get_jd_parser
from app.database import SessionLocal
from app.models.job import Job
from loguru import logger


def test_with_sample_jd():
    """使用示例 JD 测试"""
    print("=" * 80)
    print("测试1: 使用示例 JD")
    print("=" * 80)
    
    sample_jd = """
关于我们
我们是一家专注于 AI 技术的创业公司，团队来自阿里、字节等一线互联网公司。
办公地点：北京市朝阳区望京 SOHO T3 座 10 层
联系方式：hr@example.com，微信：hr_ai_2024

福利待遇
- 五险一金 + 补充商业保险
- 14薪 + 年终奖
- 股票期权
- 弹性工作时间，不打卡
- 带薪年假 15 天
- 每周团建，每月下午茶
- 提供 MacBook Pro + 双显示器

岗位职责
1. 负责后端服务的设计与开发
2. 参与系统架构设计
3. 优化系统性能

任职要求
1. 本科及以上学历，3年以上 Java 开发经验
2. 熟悉 Spring Boot、MySQL
3. 有高并发系统经验者优先

薪资待遇：25-40k·14薪
联系电话：010-12345678
"""
    
    parser = get_jd_parser()
    result = parser.parse_jd(sample_jd, title="Java 后端工程师")
    
    print("\n✅ 解析结果：")
    print(f"  解析成功: {result['parse_success']}")
    print(f"\n📧 联系方式：")
    print(f"  邮箱: {result.get('contact_email')}")
    print(f"  电话: {result.get('contact_phone')}")
    print(f"  微信: {result.get('contact_wechat')}")
    print(f"\n📍 公司地址：")
    print(f"  {result.get('company_address')}")
    print(f"\n🎁 福利待遇：")
    print(f"  {result.get('benefits')}")
    print(f"\n🎓 学历要求：")
    print(f"  {result.get('education_required')}")
    
    print(f"\n🏢 公司简介（已移除联系方式、地址和福利）：")
    print("-" * 80)
    print(result.get('company_intro') or "【空】")
    print("-" * 80)
    
    print(f"\n📋 任职要求：")
    print("-" * 80)
    print(result.get('job_requirements') or "【空】")
    print("-" * 80)
    
    print(f"\n💼 岗位职责：")
    print("-" * 80)
    print(result.get('job_responsibilities') or "【空】")
    print("-" * 80)
    
    # 验证 company_intro 中是否还有联系方式、地址或福利
    company_intro = result.get('company_intro') or ""
    has_contact = any([
        result.get('contact_email') and result.get('contact_email') in company_intro,
        result.get('contact_phone') and result.get('contact_phone') in company_intro,
        result.get('contact_wechat') and result.get('contact_wechat') in company_intro,
        result.get('company_address') and result.get('company_address') in company_intro,
    ])
    
    # 检查是否还有福利关键词
    benefit_keywords = ['五险一金', '六险一金', '年终奖', '股票期权', '弹性工作', '带薪年假']
    has_benefits = any(kw in company_intro for kw in benefit_keywords)
    
    if has_contact:
        print("\n⚠️  警告：company_intro 中仍包含联系方式或地址！")
    elif has_benefits:
        print("\n⚠️  警告：company_intro 中仍包含福利待遇信息！")
    else:
        print("\n✅ 验证通过：company_intro 中已移除联系方式、地址和福利")


def test_with_real_job():
    """使用数据库中的真实 JD 测试"""
    print("\n" + "=" * 80)
    print("测试2: 使用数据库中的真实 JD")
    print("=" * 80)
    
    db = SessionLocal()
    try:
        # 获取一条有 description 的记录
        job = db.query(Job).filter(
            Job.description.isnot(None),
            Job.source == "v2ex"
        ).first()
        
        if not job:
            print("❌ 数据库中没有找到合适的测试数据")
            return
        
        print(f"\n测试职位：")
        print(f"  ID: {job.id}")
        print(f"  标题: {job.title}")
        print(f"  公司: {job.company}")
        print(f"  URL: {job.url}")
        
        original_description = job.description
        print(f"\n原始 description 长度: {len(original_description)}")
        
        # 解析 JD
        parser = get_jd_parser()
        result = parser.parse_jd(original_description, title=job.title)
        
        print(f"\n✅ 解析结果：")
        print(f"  解析成功: {result['parse_success']}")
        print(f"\n📧 联系方式：")
        print(f"  邮箱: {result.get('contact_email')}")
        print(f"  电话: {result.get('contact_phone')}")
        print(f"  微信: {result.get('contact_wechat')}")
        print(f"\n📍 公司地址：")
        print(f"  {result.get('company_address')}")
        print(f"\n🎁 福利待遇（前200字符）：")
        print("-" * 80)
        benefits = result.get('benefits') or ""
        print(benefits[:200] + ("..." if len(benefits) > 200 else ""))
        print("-" * 80)
        print(f"\n🎓 学历要求：")
        print(f"  {result.get('education_required')}")
        
        print(f"\n🏢 公司简介（前200字符）：")
        print("-" * 80)
        company_intro = result.get('company_intro') or ""
        print(company_intro[:200] + ("..." if len(company_intro) > 200 else ""))
        print("-" * 80)
        
        print(f"\n📋 任职要求（前200字符）：")
        print("-" * 80)
        job_requirements = result.get('job_requirements') or ""
        print(job_requirements[:200] + ("..." if len(job_requirements) > 200 else ""))
        print("-" * 80)
        
        print(f"\n💼 岗位职责（前200字符）：")
        print("-" * 80)
        job_responsibilities = result.get('job_responsibilities') or ""
        print(job_responsibilities[:200] + ("..." if len(job_responsibilities) > 200 else ""))
        print("-" * 80)
        
        # 验证 description 是否保持不变
        print(f"\n✅ 验证：description 保持完整")
        print(f"  原始长度: {len(original_description)}")
        print(f"  当前长度: {len(job.description)}")
        print(f"  是否相同: {original_description == job.description}")
        
        # 验证 company_intro 中是否还有联系方式或福利
        has_contact = any([
            result.get('contact_email') and result.get('contact_email') in company_intro,
            result.get('contact_phone') and result.get('contact_phone') in company_intro,
            result.get('contact_wechat') and result.get('contact_wechat') in company_intro,
        ])
        
        benefit_keywords = ['五险一金', '六险一金', '年终奖', '股票期权', '弹性工作', '带薪年假']
        has_benefits = any(kw in company_intro for kw in benefit_keywords)
        
        if has_contact:
            print("\n⚠️  警告：company_intro 中仍包含联系方式！")
        elif has_benefits:
            print("\n⚠️  警告：company_intro 中仍包含福利待遇信息！")
        else:
            print("\n✅ 验证通过：company_intro 中已移除联系方式和福利")
        
    finally:
        db.close()


def test_batch_parse():
    """批量测试前 5 条记录"""
    print("\n" + "=" * 80)
    print("测试3: 批量测试前 5 条记录")
    print("=" * 80)
    
    db = SessionLocal()
    try:
        jobs = db.query(Job).filter(
            Job.description.isnot(None),
            Job.source == "v2ex"
        ).limit(5).all()
        
        if not jobs:
            print("❌ 数据库中没有找到合适的测试数据")
            return
        
        parser = get_jd_parser()
        
        for i, job in enumerate(jobs, 1):
            print(f"\n{'='*80}")
            print(f"测试 {i}/5: {job.title}")
            print(f"{'='*80}")
            
            result = parser.parse_jd(job.description, title=job.title)
            
            print(f"  解析成功: {result['parse_success']}")
            print(f"  联系方式: 邮箱={bool(result.get('contact_email'))}, "
                  f"电话={bool(result.get('contact_phone'))}, "
                  f"微信={bool(result.get('contact_wechat'))}")
            print(f"  公司地址: {bool(result.get('company_address'))}")
            print(f"  福利待遇: {bool(result.get('benefits'))}")
            print(f"  学历要求: {result.get('education_required')}")
            print(f"  公司简介: {len(result.get('company_intro') or '')} 字符")
            print(f"  任职要求: {len(result.get('job_requirements') or '')} 字符")
            print(f"  岗位职责: {len(result.get('job_responsibilities') or '')} 字符")
        
    finally:
        db.close()


if __name__ == "__main__":
    print("""
╔════════════════════════════════════════════════════════════╗
║          测试改进后的 JD 解析器                            ║
╚════════════════════════════════════════════════════════════╝

功能验证：
1. description 保持完整不变
2. 正确提取 job_requirements 和 job_responsibilities
3. 正确提取联系方式（邮箱、电话、微信）和地址
4. 正确提取福利待遇
5. company_intro 中移除了联系方式、地址和福利
""")
    
    # 运行测试
    test_with_sample_jd()
    test_with_real_job()
    test_batch_parse()
    
    print("\n" + "=" * 80)
    print("✅ 所有测试完成")
    print("=" * 80)

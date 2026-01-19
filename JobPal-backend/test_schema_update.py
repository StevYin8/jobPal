#!/usr/bin/env python3
"""
测试 Schema 更新 - 验证 JobCreate 包含联系方式字段
"""
from app.schemas.job import JobCreate
from pydantic import ValidationError


def test_job_create_with_contacts():
    """测试 JobCreate 是否支持联系方式字段"""
    
    print("=" * 80)
    print("测试 JobCreate Schema 更新")
    print("=" * 80)
    
    # 测试数据
    job_data = {
        "title": "Python 后端工程师",
        "company": "测试公司",
        "source": "v2ex",
        "url": "https://example.com/job/123",
        "description": "我们需要一名优秀的 Python 工程师",
        "contact_email": "hr@example.com",
        "contact_phone": "13800000000",
        "contact_wechat": "tech_hr_2024",
        "company_address": "北京市朝阳区望京SOHO",
        "application_url": "https://example.com/apply/123",
    }
    
    try:
        # 创建 JobCreate 实例
        job_create = JobCreate(**job_data)
        
        print("\n✅ JobCreate 创建成功！")
        print(f"\n职位信息:")
        print(f"  - 标题: {job_create.title}")
        print(f"  - 公司: {job_create.company}")
        print(f"  - 来源: {job_create.source}")
        print(f"\n联系方式:")
        print(f"  - 邮箱: {job_create.contact_email}")
        print(f"  - 电话: {job_create.contact_phone}")
        print(f"  - 微信: {job_create.contact_wechat}")
        print(f"  - 地址: {job_create.company_address}")
        print(f"  - 投递链接: {job_create.application_url}")
        
        # 验证字段存在
        assert hasattr(job_create, 'contact_email'), "缺少 contact_email 字段"
        assert hasattr(job_create, 'contact_phone'), "缺少 contact_phone 字段"
        assert hasattr(job_create, 'contact_wechat'), "缺少 contact_wechat 字段"
        assert hasattr(job_create, 'company_address'), "缺少 company_address 字段"
        assert hasattr(job_create, 'application_url'), "缺少 application_url 字段"
        
        print("\n✅ 所有联系方式字段验证通过！")
        
        return True
        
    except ValidationError as e:
        print(f"\n❌ JobCreate 创建失败！")
        print(f"错误信息: {e}")
        return False
    except AssertionError as e:
        print(f"\n❌ 字段验证失败！")
        print(f"错误信息: {e}")
        return False


def test_job_create_without_contacts():
    """测试 JobCreate 在没有联系方式时也能正常工作"""
    
    print("\n" + "=" * 80)
    print("测试 JobCreate 不包含联系方式（可选字段）")
    print("=" * 80)
    
    # 最小化数据（不包含联系方式）
    job_data = {
        "title": "前端工程师",
        "company": "另一家公司",
        "source": "boss",
        "url": "https://example.com/job/456",
    }
    
    try:
        job_create = JobCreate(**job_data)
        
        print("\n✅ JobCreate 创建成功（无联系方式）！")
        print(f"\n职位信息:")
        print(f"  - 标题: {job_create.title}")
        print(f"  - 公司: {job_create.company}")
        print(f"\n联系方式（应为 None）:")
        print(f"  - 邮箱: {job_create.contact_email}")
        print(f"  - 电话: {job_create.contact_phone}")
        print(f"  - 微信: {job_create.contact_wechat}")
        
        # 验证可选字段为 None
        assert job_create.contact_email is None, "contact_email 应为 None"
        assert job_create.contact_phone is None, "contact_phone 应为 None"
        assert job_create.contact_wechat is None, "contact_wechat 应为 None"
        
        print("\n✅ 可选字段验证通过！")
        
        return True
        
    except Exception as e:
        print(f"\n❌ 测试失败！")
        print(f"错误信息: {e}")
        return False


if __name__ == "__main__":
    # 测试 1: 包含联系方式
    test1 = test_job_create_with_contacts()
    
    # 测试 2: 不包含联系方式
    test2 = test_job_create_without_contacts()
    
    # 总结
    print("\n" + "=" * 80)
    if test1 and test2:
        print("✅ 所有测试通过！Schema 更新成功。")
        exit(0)
    else:
        print("❌ 部分测试失败！")
        exit(1)

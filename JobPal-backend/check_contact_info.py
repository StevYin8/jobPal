#!/usr/bin/env python3
"""
检查数据库中职位的联系方式信息
"""
import sys
from sqlalchemy import create_engine, text
from app.config import settings

def check_contact_info():
    """检查数据库中的联系方式数据"""
    engine = create_engine(settings.DATABASE_URL)
    
    with engine.connect() as conn:
        # 统计有联系方式的职位数量
        result = conn.execute(text("""
            SELECT 
                COUNT(*) as total,
                SUM(CASE WHEN contact_email IS NOT NULL THEN 1 ELSE 0 END) as has_email,
                SUM(CASE WHEN contact_phone IS NOT NULL THEN 1 ELSE 0 END) as has_phone,
                SUM(CASE WHEN contact_wechat IS NOT NULL THEN 1 ELSE 0 END) as has_wechat,
                SUM(CASE WHEN application_url IS NOT NULL THEN 1 ELSE 0 END) as has_app_url,
                SUM(CASE WHEN company_address IS NOT NULL THEN 1 ELSE 0 END) as has_address,
                SUM(CASE WHEN 
                    contact_email IS NOT NULL OR 
                    contact_phone IS NOT NULL OR 
                    contact_wechat IS NOT NULL OR 
                    application_url IS NOT NULL OR 
                    company_address IS NOT NULL 
                THEN 1 ELSE 0 END) as has_any_contact
            FROM jobs
            WHERE is_active = 1
        """))
        
        stats = result.fetchone()
        
        print("=" * 60)
        print("职位联系方式统计")
        print("=" * 60)
        print(f"总职位数: {stats[0]}")
        print(f"有邮箱: {stats[1]} ({stats[1]/stats[0]*100:.1f}%)")
        print(f"有电话: {stats[2]} ({stats[2]/stats[0]*100:.1f}%)")
        print(f"有微信: {stats[3]} ({stats[3]/stats[0]*100:.1f}%)")
        print(f"有申请链接: {stats[4]} ({stats[4]/stats[0]*100:.1f}%)")
        print(f"有公司地址: {stats[5]} ({stats[5]/stats[0]*100:.1f}%)")
        print(f"有任意联系方式: {stats[6]} ({stats[6]/stats[0]*100:.1f}%)")
        print("=" * 60)
        
        # 显示一些有联系方式的职位示例
        print("\n有联系方式的职位示例（最近10条）:")
        print("-" * 60)
        
        result = conn.execute(text("""
            SELECT 
                id, title, company, source,
                contact_email, contact_phone, contact_wechat,
                application_url, company_address
            FROM jobs
            WHERE is_active = 1
            AND (
                contact_email IS NOT NULL OR 
                contact_phone IS NOT NULL OR 
                contact_wechat IS NOT NULL OR 
                application_url IS NOT NULL OR 
                company_address IS NOT NULL
            )
            ORDER BY id DESC
            LIMIT 10
        """))
        
        for row in result:
            print(f"\nID: {row[0]}")
            print(f"职位: {row[1]}")
            print(f"公司: {row[2]}")
            print(f"来源: {row[3]}")
            if row[4]:
                print(f"  📧 邮箱: {row[4]}")
            if row[5]:
                print(f"  📱 电话: {row[5]}")
            if row[6]:
                print(f"  💬 微信: {row[6]}")
            if row[7]:
                print(f"  🔗 申请链接: {row[7][:50]}...")
            if row[8]:
                print(f"  📍 地址: {row[8][:50]}...")
        
        # 显示一些没有联系方式的职位
        print("\n" + "=" * 60)
        print("没有联系方式的职位示例（最近5条）:")
        print("-" * 60)
        
        result = conn.execute(text("""
            SELECT 
                id, title, company, source, pub_date
            FROM jobs
            WHERE is_active = 1
            AND contact_email IS NULL 
            AND contact_phone IS NULL 
            AND contact_wechat IS NULL 
            AND application_url IS NULL 
            AND company_address IS NULL
            ORDER BY id DESC
            LIMIT 5
        """))
        
        for row in result:
            print(f"\nID: {row[0]}")
            print(f"职位: {row[1]}")
            print(f"公司: {row[2]}")
            print(f"来源: {row[3]}")
            print(f"发布时间: {row[4]}")
            print("  ❌ 无联系方式")

if __name__ == "__main__":
    try:
        check_contact_info()
    except Exception as e:
        print(f"❌ 错误: {e}")
        sys.exit(1)

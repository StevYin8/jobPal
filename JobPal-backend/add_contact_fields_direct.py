#!/usr/bin/env python3
"""
直接通过 SQLAlchemy 添加缺失的 application_url 字段到 jobs 表
"""
import sys
from sqlalchemy import create_engine, text
from app.config import settings

def add_application_url_field():
    """添加 application_url 字段"""
    print("=" * 60)
    print("添加 application_url 字段到 jobs 表")
    print("=" * 60)
    print()
    
    engine = create_engine(settings.DATABASE_URL)
    
    with engine.connect() as conn:
        # 检查表是否存在
        result = conn.execute(text("""
            SELECT COUNT(*) 
            FROM information_schema.tables 
            WHERE table_schema = DATABASE() 
            AND table_name = 'jobs'
        """))
        
        if result.scalar() == 0:
            print("❌ 错误: jobs 表不存在！")
            print("请先运行基础迁移: alembic upgrade head")
            return False
        
        # 检查 application_url 字段是否已存在
        result = conn.execute(text("""
            SELECT COUNT(*) 
            FROM information_schema.columns 
            WHERE table_schema = DATABASE() 
            AND table_name = 'jobs'
            AND COLUMN_NAME = 'application_url'
        """))
        
        if result.scalar() > 0:
            print("✅ application_url 字段已存在，无需添加")
            return True
        
        # 添加字段
        try:
            sql = """
                ALTER TABLE jobs 
                ADD COLUMN application_url VARCHAR(1024) NULL 
                COMMENT '官方投递链接'
            """
            conn.execute(text(sql))
            conn.commit()
            print("✅ 成功添加 application_url 字段")
        except Exception as e:
            print(f"❌ 添加字段失败: {e}")
            return False
        
        print()
        print("=" * 60)
        print("完成！")
        print("=" * 60)
        
        # 验证字段已添加
        print()
        print("📋 验证联系方式相关字段:")
        print("-" * 60)
        result = conn.execute(text("""
            SELECT COLUMN_NAME, COLUMN_TYPE, COLUMN_COMMENT
            FROM information_schema.columns 
            WHERE table_schema = DATABASE() 
            AND table_name = 'jobs'
            AND COLUMN_NAME IN (
                'contact_email', 'contact_phone', 'contact_wechat',
                'application_url', 'company_address'
            )
            ORDER BY COLUMN_NAME
        """))
        
        for row in result:
            comment = f" -- {row[2]}" if row[2] else ""
            print(f"  ✅ {row[0]}: {row[1]}{comment}")
        
        return True

if __name__ == "__main__":
    try:
        success = add_application_url_field()
        sys.exit(0 if success else 1)
    except Exception as e:
        print(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()
        sys.exit(1)

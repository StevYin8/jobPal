#!/usr/bin/env python3
"""
修复数据库中的 salary_months 字段
重新解析 salary_raw 或 description 来提取正确的薪资月数
"""
from app.database import SessionLocal
from app.models.job import Job
from app.services.scraper.base import BaseScraper
import re

def fix_salary_months():
    """修复数据库中的 salary_months"""
    
    print("=" * 70)
    print("修复数据库中的 salary_months 字段")
    print("=" * 70)
    print()
    
    db = SessionLocal()
    
    try:
        # 查询所有 V2EX 职位
        jobs = db.query(Job).filter(Job.source == 'v2ex').all()
        
        print(f"📊 找到 {len(jobs)} 个 V2EX 职位")
        print()
        
        if len(jobs) == 0:
            print("⚠️  没有需要修复的数据")
            return
        
        updated = 0
        
        for job in jobs:
            old_months = job.salary_months or 12
            new_months = 12
            
            # 尝试从多个来源提取薪资月数
            sources = []
            
            # 1. salary_raw
            if job.salary_raw:
                sources.append(("salary_raw", job.salary_raw))
            
            # 2. description (前500字符)
            if job.description:
                sources.append(("description", job.description[:500]))
            
            # 3. title
            if job.title:
                sources.append(("title", job.title))
            
            # 尝试从各个来源提取
            for source_name, text in sources:
                # 使用正则直接提取月数
                months_match = re.search(r'[·•\*x×]\s*(\d+)(?:\s*薪)?', text)
                if not months_match:
                    months_match = re.search(r'(\d+)\s*薪', text)
                
                if months_match:
                    months_val = int(months_match.group(1))
                    if 12 <= months_val <= 24:
                        new_months = months_val
                        break
            
            # 如果找到了不同的月数，更新
            if new_months != old_months:
                job.salary_months = new_months
                updated += 1
                
                print(f"✅ 更新: {job.title[:40]}...")
                print(f"   {old_months}薪 -> {new_months}薪")
                if job.salary_raw:
                    print(f"   原始: {job.salary_raw}")
                print()
        
        if updated > 0:
            db.commit()
            print("=" * 70)
            print(f"✅ 成功更新 {updated} 个职位的薪资月数")
            print("=" * 70)
        else:
            print("=" * 70)
            print("ℹ️  没有需要更新的数据（所有数据已是最新）")
            print("=" * 70)
        
    except Exception as e:
        db.rollback()
        print(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()
    finally:
        db.close()

if __name__ == "__main__":
    fix_salary_months()

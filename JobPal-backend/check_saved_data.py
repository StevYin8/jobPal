#!/usr/bin/env python3
"""
检查已保存的数据
"""
from app.database import SessionLocal
from app.models.job import Job
import json

def check_data():
    print("=" * 60)
    print("检查数据库中的 V2EX 职位")
    print("=" * 60)
    print()
    
    db = SessionLocal()
    
    try:
        # 统计
        total = db.query(Job).filter(Job.source == 'v2ex').count()
        print(f"📊 总职位数: {total}")
        print()
        
        if total == 0:
            print("⚠️  数据库中没有 V2EX 职位")
            return
        
        # 显示最近的5条
        jobs = db.query(Job).filter(Job.source == 'v2ex').order_by(Job.created_at.desc()).limit(5).all()
        
        print("📝 最近保存的职位:")
        print("-" * 60)
        
        for i, job in enumerate(jobs, 1):
            print(f"\n【{i}】{job.title}")
            print(f"  公司: {job.company}")
            
            # Parse city JSON
            if job.city:
                try:
                    cities = json.loads(job.city) if isinstance(job.city, str) else job.city
                    print(f"  城市: {', '.join(cities) if cities else '未知'}")
                except:
                    print(f"  城市: {job.city}")
            else:
                print(f"  城市: 未知")
            
            if job.salary_min and job.salary_max:
                print(f"  薪资: {job.salary_min//1000}-{job.salary_max//1000}k")
            elif job.salary_raw:
                print(f"  薪资: {job.salary_raw}")
            else:
                print(f"  薪资: 未知")
            
            print(f"  来源: {job.url}")
            print(f"  保存时间: {job.created_at}")
        
        print()
        print("=" * 60)
        print(f"✅ 数据验证完成！共 {total} 条记录")
        print("=" * 60)
        
    except Exception as e:
        print(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()
    finally:
        db.close()

if __name__ == "__main__":
    check_data()

#!/usr/bin/env python3
"""
查看错误记录的详细信息
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.database import SessionLocal
from app.models.job import Job

def check_records():
    """查看几条错误记录的详细信息"""
    db = SessionLocal()
    
    # 查看几条有问题的记录
    problem_ids = [357, 359, 360, 361, 374, 413, 422, 429, 443, 444]
    
    for job_id in problem_ids:
        job = db.query(Job).filter(Job.id == job_id).first()
        if job:
            print(f"\n{'='*80}")
            print(f"ID: {job.id}")
            print(f"Source ID: {job.source_id}")
            print(f"当前标题: {job.title}")
            print(f"公司: {job.company}")
            print(f"URL: {job.url}")
            print(f"\nDescription (前500字符):")
            print("-" * 80)
            print(job.description[:500] if job.description else "【空】")
            print("-" * 80)
            
            # 检查是否是拆分记录
            if '_pos' in (job.source_id or ''):
                print(f"\n⚠️  这是被拆分的记录！原始ID: {job.source_id.split('_pos')[0]}")
    
    db.close()

if __name__ == "__main__":
    check_records()

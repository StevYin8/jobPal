#!/usr/bin/env python3
"""
JD 解析分析脚本
用于分析数据库中的 JD 解析结果，发现问题
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.database import get_db_sync
from app.models.job import Job
from app.services.jd_parser import get_jd_parser
from sqlalchemy import text


def calculate_overlap_ratio(text1: str, text2: str) -> float:
    """计算两段文本的重复率"""
    if not text1 or not text2:
        return 0.0
    
    lines1 = set(line.strip() for line in text1.split('\n') if line.strip() and len(line.strip()) > 10)
    lines2 = set(line.strip() for line in text2.split('\n') if line.strip() and len(line.strip()) > 10)
    
    if not lines1 or not lines2:
        return 0.0
    
    overlap = lines1 & lines2
    total = lines1 | lines2
    
    return len(overlap) / len(total) if total else 0.0


def analyze_existing_parses():
    """分析已解析的 JD 数据"""
    print("=" * 60)
    print("分析已解析的 JD 数据")
    print("=" * 60)
    
    with get_db_sync() as db:
        # 获取有解析结果的职位
        jobs = db.query(Job).filter(
            Job.job_requirements.isnot(None),
            Job.job_responsibilities.isnot(None)
        ).limit(10).all()
        
        print(f"\n找到 {len(jobs)} 条已解析的职位\n")
        
        for job in jobs:
            print("-" * 60)
            print(f"职位: {job.title}")
            print(f"公司: {job.company}")
            print(f"来源: {job.source}")
            print()
            
            # 检查重复内容
            req = job.job_requirements or ""
            resp = job.job_responsibilities or ""
            
            # 简单的重复检测：检查是否有相同的行
            req_lines = set(line.strip() for line in req.split('\n') if line.strip())
            resp_lines = set(line.strip() for line in resp.split('\n') if line.strip())
            
            overlap = req_lines & resp_lines
            overlap_ratio = calculate_overlap_ratio(req, resp)
            
            if overlap:
                print(f"⚠️  发现重复内容 (重复率: {overlap_ratio:.1%}):")
                for line in list(overlap)[:5]:
                    print(f"   - {line[:80]}...")
            else:
                print("✅ 无重复内容")
            
            print(f"\n任职要求 ({len(req)} 字):")
            print(req[:300] + "..." if len(req) > 300 else req)
            
            print(f"\n岗位职责 ({len(resp)} 字):")
            print(resp[:300] + "..." if len(resp) > 300 else resp)
            print()


def get_unparsed_jobs():
    """获取未解析的职位"""
    print("=" * 60)
    print("获取未解析的职位")
    print("=" * 60)
    
    with get_db_sync() as db:
        # 获取有 description 但没有解析结果的职位
        jobs = db.query(Job).filter(
            Job.description.isnot(None),
            Job.description != "",
            Job.job_requirements.is_(None)
        ).limit(5).all()
        
        print(f"\n找到 {len(jobs)} 条未解析的职位\n")
        
        for job in jobs:
            print("-" * 60)
            print(f"ID: {job.id}")
            print(f"职位: {job.title}")
            print(f"公司: {job.company}")
            print(f"描述长度: {len(job.description or '')} 字")
            print(f"\n原始描述 (前500字):")
            print((job.description or "")[:500])
            print()
        
        return jobs


def test_parse_single(job_id: int = None):
    """测试解析单个职位"""
    print("=" * 60)
    print("测试解析单个职位")
    print("=" * 60)
    
    with get_db_sync() as db:
        if job_id:
            job = db.query(Job).filter(Job.id == job_id).first()
        else:
            # 获取一个有 description 的职位
            job = db.query(Job).filter(
                Job.description.isnot(None),
                Job.description != ""
            ).first()
        
        if not job:
            print("未找到职位")
            return
        
        print(f"\n职位: {job.title}")
        print(f"公司: {job.company}")
        print(f"描述长度: {len(job.description or '')} 字")
        print(f"\n原始描述:")
        print("-" * 40)
        print(job.description)
        print("-" * 40)
        
        # 解析
        parser = get_jd_parser()
        result = parser.parse_jd(job.description, job.title)
        
        print(f"\n解析结果:")
        print(f"成功: {result['parse_success']}")
        
        print(f"\n公司简介:")
        print(result['company_intro'] or "(无)")
        
        print(f"\n任职要求:")
        print(result['job_requirements'] or "(无)")
        
        print(f"\n岗位职责:")
        print(result['job_responsibilities'] or "(无)")
        
        # 检查重复
        req = result['job_requirements'] or ""
        resp = result['job_responsibilities'] or ""
        
        overlap_ratio = calculate_overlap_ratio(req, resp)
        
        req_lines = set(line.strip() for line in req.split('\n') if line.strip())
        resp_lines = set(line.strip() for line in resp.split('\n') if line.strip())
        
        overlap = req_lines & resp_lines
        if overlap:
            print(f"\n⚠️  发现重复内容 (重复率: {overlap_ratio:.1%}):")
            for line in overlap:
                print(f"   - {line}")
        else:
            print(f"\n✅ 无重复内容 (重复率: {overlap_ratio:.1%})")
        
        return result


def test_parse_batch(limit: int = 5):
    """批量测试解析"""
    print("=" * 60)
    print(f"批量测试解析 (最多 {limit} 条)")
    print("=" * 60)
    
    with get_db_sync() as db:
        jobs = db.query(Job).filter(
            Job.description.isnot(None),
            Job.description != ""
        ).limit(limit).all()
        
        print(f"\n找到 {len(jobs)} 条职位\n")
        
        parser = get_jd_parser()
        
        success_count = 0
        fail_count = 0
        overlap_count = 0
        
        for job in jobs:
            print("-" * 60)
            print(f"ID: {job.id} | {job.title} @ {job.company}")
            
            result = parser.parse_jd(job.description, job.title)
            
            if result['parse_success']:
                success_count += 1
                
                # 检查重复
                req = result['job_requirements'] or ""
                resp = result['job_responsibilities'] or ""
                overlap_ratio = calculate_overlap_ratio(req, resp)
                
                if overlap_ratio > 0.1:  # 超过 10% 重复
                    overlap_count += 1
                    print(f"  ⚠️  解析成功，但有 {overlap_ratio:.1%} 重复")
                else:
                    print(f"  ✅ 解析成功，无明显重复 ({overlap_ratio:.1%})")
            else:
                fail_count += 1
                print(f"  ❌ 解析失败")
        
        print("\n" + "=" * 60)
        print("批量测试结果")
        print("=" * 60)
        print(f"总数: {len(jobs)}")
        print(f"成功: {success_count}")
        print(f"失败: {fail_count}")
        print(f"有重复: {overlap_count}")
        print(f"成功率: {success_count/len(jobs)*100:.1f}%")
        print(f"重复率: {overlap_count/success_count*100:.1f}%" if success_count > 0 else "N/A")


def get_stats():
    """获取统计信息"""
    print("=" * 60)
    print("JD 解析统计")
    print("=" * 60)
    
    with get_db_sync() as db:
        total = db.query(Job).count()
        with_desc = db.query(Job).filter(
            Job.description.isnot(None),
            Job.description != ""
        ).count()
        parsed = db.query(Job).filter(
            Job.job_requirements.isnot(None)
        ).count()
        
        print(f"\n总职位数: {total}")
        print(f"有描述的职位: {with_desc}")
        print(f"已解析的职位: {parsed}")
        print(f"未解析的职位: {with_desc - parsed}")
        print(f"解析率: {parsed/with_desc*100:.1f}%" if with_desc > 0 else "N/A")


if __name__ == "__main__":
    import argparse
    
    parser = argparse.ArgumentParser(description="JD 解析分析工具")
    parser.add_argument("--stats", action="store_true", help="显示统计信息")
    parser.add_argument("--analyze", action="store_true", help="分析已解析的数据")
    parser.add_argument("--unparsed", action="store_true", help="显示未解析的职位")
    parser.add_argument("--test", type=int, nargs="?", const=0, help="测试解析单个职位 (可指定ID)")
    parser.add_argument("--batch", type=int, nargs="?", const=5, help="批量测试解析 (可指定数量)")
    
    args = parser.parse_args()
    
    if args.stats:
        get_stats()
    elif args.analyze:
        analyze_existing_parses()
    elif args.unparsed:
        get_unparsed_jobs()
    elif args.test is not None:
        test_parse_single(args.test if args.test > 0 else None)
    elif args.batch is not None:
        test_parse_batch(args.batch)
    else:
        # 默认显示所有信息
        get_stats()
        print()
        analyze_existing_parses()

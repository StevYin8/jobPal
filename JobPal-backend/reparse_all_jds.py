#!/usr/bin/env python3
"""
重新解析所有 JD 并分析结果
自动发现问题并输出报告
"""
import sys
import os

# 确保工作目录正确
script_dir = os.path.dirname(os.path.abspath(__file__))
os.chdir(script_dir)
sys.path.insert(0, script_dir)

# 显式加载 .env 文件
from dotenv import load_dotenv
load_dotenv(os.path.join(script_dir, '.env'), override=True)

import time
import json
from app.database import get_db_sync
from app.models.job import Job
from app.services.jd_parser import get_jd_parser
from sqlalchemy import text
from collections import defaultdict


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


def analyze_parse_quality(result: dict, original_desc: str) -> dict:
    """分析解析质量"""
    issues = []
    
    company_intro = result.get('company_intro') or ""
    job_requirements = result.get('job_requirements') or ""
    job_responsibilities = result.get('job_responsibilities') or ""
    
    # 1. 检查是否全部为空
    if not company_intro and not job_requirements and not job_responsibilities:
        issues.append("全部字段为空")
    
    # 2. 检查重复率
    overlap_ratio = calculate_overlap_ratio(job_requirements, job_responsibilities)
    if overlap_ratio > 0.1:
        issues.append(f"任职要求和岗位职责重复率过高: {overlap_ratio:.1%}")
    
    # 3. 检查内容是否太短
    if job_requirements and len(job_requirements) < 50:
        issues.append(f"任职要求内容过短: {len(job_requirements)} 字")
    if job_responsibilities and len(job_responsibilities) < 50:
        issues.append(f"岗位职责内容过短: {len(job_responsibilities)} 字")
    
    # 4. 检查是否缺少关键部分
    if not job_requirements and len(original_desc) > 200:
        issues.append("缺少任职要求")
    if not job_responsibilities and len(original_desc) > 200:
        issues.append("缺少岗位职责")
    
    # 5. 检查内容是否被错误分类
    req_keywords = ['负责', '参与', '开发', '设计', '实现', '维护']
    resp_keywords = ['要求', '熟悉', '精通', '掌握', '学历', '经验']
    
    if job_requirements:
        req_has_resp_keywords = sum(1 for kw in req_keywords if kw in job_requirements)
        if req_has_resp_keywords >= 3:
            issues.append("任职要求可能包含岗位职责内容")
    
    if job_responsibilities:
        resp_has_req_keywords = sum(1 for kw in resp_keywords if kw in job_responsibilities)
        if resp_has_req_keywords >= 3:
            issues.append("岗位职责可能包含任职要求内容")
    
    return {
        'issues': issues,
        'overlap_ratio': overlap_ratio,
        'has_company_intro': bool(company_intro),
        'has_requirements': bool(job_requirements),
        'has_responsibilities': bool(job_responsibilities),
        'requirements_length': len(job_requirements),
        'responsibilities_length': len(job_responsibilities),
    }


def reparse_all():
    """重新解析所有 JD"""
    print("=" * 70)
    print("开始重新解析所有 JD")
    print("=" * 70)
    
    parser = get_jd_parser()
    
    with get_db_sync() as db:
        # 获取所有有 description 的职位
        jobs = db.query(Job).filter(
            Job.description.isnot(None),
            Job.description != ""
        ).all()
        
        total = len(jobs)
        print(f"\n找到 {total} 条需要解析的职位\n")
        
        # 统计
        success_count = 0
        fail_count = 0
        issues_count = defaultdict(int)
        all_results = []
        
        for i, job in enumerate(jobs):
            print(f"[{i+1}/{total}] 解析: {job.title[:30]}... ", end="", flush=True)
            
            start_time = time.time()
            result = parser.parse_jd(job.description, job.title)
            elapsed = time.time() - start_time
            
            if result['parse_success']:
                success_count += 1
                
                # 更新数据库
                job.company_intro = result['company_intro']
                job.job_requirements = result['job_requirements']
                job.job_responsibilities = result['job_responsibilities']
                
                # 分析质量
                quality = analyze_parse_quality(result, job.description)
                
                if quality['issues']:
                    print(f"⚠️  ({elapsed:.1f}s) 问题: {', '.join(quality['issues'])}")
                    for issue in quality['issues']:
                        issues_count[issue] += 1
                else:
                    print(f"✅ ({elapsed:.1f}s)")
                
                all_results.append({
                    'id': job.id,
                    'title': job.title,
                    'company': job.company,
                    'success': True,
                    'quality': quality,
                    'result': {
                        'company_intro': result['company_intro'][:100] if result['company_intro'] else None,
                        'job_requirements': result['job_requirements'][:100] if result['job_requirements'] else None,
                        'job_responsibilities': result['job_responsibilities'][:100] if result['job_responsibilities'] else None,
                    }
                })
            else:
                fail_count += 1
                print(f"❌ ({elapsed:.1f}s) 解析失败")
                all_results.append({
                    'id': job.id,
                    'title': job.title,
                    'company': job.company,
                    'success': False,
                    'quality': None,
                    'result': None
                })
            
            # 每10条提交一次
            if (i + 1) % 10 == 0:
                db.commit()
                print(f"  [已提交 {i+1} 条]")
        
        # 最终提交
        db.commit()
        print(f"\n[已提交所有更改]")
    
    # 输出报告
    print("\n" + "=" * 70)
    print("解析报告")
    print("=" * 70)
    print(f"\n总数: {total}")
    print(f"成功: {success_count} ({success_count/total*100:.1f}%)")
    print(f"失败: {fail_count} ({fail_count/total*100:.1f}%)")
    
    if issues_count:
        print(f"\n发现的问题:")
        for issue, count in sorted(issues_count.items(), key=lambda x: -x[1]):
            print(f"  - {issue}: {count} 条")
    
    # 保存详细结果
    with open('parse_results.json', 'w', encoding='utf-8') as f:
        json.dump(all_results, f, ensure_ascii=False, indent=2)
    print(f"\n详细结果已保存到 parse_results.json")
    
    return all_results, issues_count


def show_problem_samples(results: list, issues_count: dict):
    """显示问题样本"""
    print("\n" + "=" * 70)
    print("问题样本")
    print("=" * 70)
    
    # 找出有问题的样本
    problem_samples = [r for r in results if r['success'] and r['quality']['issues']]
    
    if not problem_samples:
        print("\n没有发现问题样本！")
        return
    
    # 按问题类型分组显示
    shown_issues = set()
    for sample in problem_samples[:10]:  # 最多显示10个
        issues = sample['quality']['issues']
        for issue in issues:
            if issue not in shown_issues:
                shown_issues.add(issue)
                print(f"\n--- 问题: {issue} ---")
                print(f"职位: {sample['title']}")
                print(f"公司: {sample['company']}")
                print(f"ID: {sample['id']}")
                if sample['result']:
                    print(f"任职要求预览: {sample['result']['job_requirements']}")
                    print(f"岗位职责预览: {sample['result']['job_responsibilities']}")
                break


if __name__ == "__main__":
    results, issues = reparse_all()
    show_problem_samples(results, issues)

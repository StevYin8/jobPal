#!/usr/bin/env python3
"""
综合修复脚本：修复 salary_months 和 company_address
"""
from app.database import SessionLocal
from app.models.job import Job
import re

def extract_address_from_text(text):
    """从文本中提取地址"""
    if not text:
        return None
    
    # 地址模式（扩展版）
    address_patterns = [
        # 工作地点：北京, 上地
        r'(?:工作地点|工作地址|办公地点|办公地址|公司地址|地址|Address)[：:]\s*([^()\n]{3,100}?)(?:\s*\(|$|\n)',
        # Base 在某地
        r'(?:base|Base|BASE)\s*(?:在|于|:|：)\s*([^\n]{5,80})',
        # 详细地址模式（省市区街道）
        r'((?:北京|上海|深圳|广州|杭州|成都|南京|武汉|西安|苏州|天津|重庆|厦门|青岛|长沙|郑州|合肥|佛山|东莞|珠海|宁波|无锡|大连|沈阳|济南|福州|昆明|贵阳|海口|三亚)(?:市)?[^\n]{5,80}(?:号|楼|层|室|座|栋|区|园|中心|大厦|广场|科技园))',
    ]
    
    for pattern in address_patterns:
        match = re.search(pattern, text)
        if match:
            address = match.group(1).strip()
            # 清理地址（移除多余的逗号、空格）
            address = re.sub(r'\s+', ' ', address)
            address = address.strip(',，')
            return address
    
    return None

def extract_salary_months(text):
    """从文本中提取薪资月数"""
    if not text:
        return 12
    
    # 薪资月数模式
    months_match = re.search(r'[·•\*x×]\s*(\d+)(?:\s*薪)?', text)
    if not months_match:
        months_match = re.search(r'(\d+)\s*薪', text)
    
    if months_match:
        months = int(months_match.group(1))
        if 12 <= months <= 24:
            return months
    
    return 12

def fix_all_data():
    """修复所有数据"""
    
    print("=" * 70)
    print("综合数据修复工具")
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
        
        updated_months = 0
        updated_address = 0
        
        for job in jobs:
            updated = False
            changes = []
            
            # 1. 修复 salary_months
            old_months = job.salary_months or 12
            new_months = 12
            
            # 尝试从多个来源提取薪资月数
            sources = [
                job.salary_raw,
                job.description[:500] if job.description else None,
                job.title,
            ]
            
            for text in sources:
                if text:
                    new_months = extract_salary_months(text)
                    if new_months != 12:
                        break
            
            if new_months != old_months:
                job.salary_months = new_months
                updated = True
                updated_months += 1
                changes.append(f"薪资月数: {old_months}薪 -> {new_months}薪")
            
            # 2. 修复 company_address
            if not job.company_address:
                # 尝试从多个来源提取地址
                sources = [
                    job.description,
                    job.company_intro,
                    job.job_requirements,
                ]
                
                for text in sources:
                    if text:
                        address = extract_address_from_text(text)
                        if address:
                            job.company_address = address
                            updated = True
                            updated_address += 1
                            changes.append(f"地址: {address[:50]}...")
                            break
            
            # 打印更新信息
            if updated:
                print(f"✅ {job.title[:40]}...")
                for change in changes:
                    print(f"   {change}")
                print()
        
        if updated_months > 0 or updated_address > 0:
            db.commit()
            print("=" * 70)
            print(f"✅ 修复完成:")
            print(f"   - 薪资月数: {updated_months} 个职位")
            print(f"   - 公司地址: {updated_address} 个职位")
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
    fix_all_data()

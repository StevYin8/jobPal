#!/usr/bin/env python3
"""
V2EX 爬虫简化测试 - 测试爬取、解析、拆分
"""
import asyncio
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


async def test_v2ex():
    """测试V2EX爬虫"""
    print("="*80)
    print("V2EX 爬虫测试")
    print("="*80)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    from app.services.multi_position_detector import get_multi_position_detector
    from app.services.jd_parser import get_jd_parser
    
    scraper = V2EXScraper()
    detector = get_multi_position_detector()
    parser = get_jd_parser()
    
    stats = {
        "fetched": 0,
        "with_jd": 0,
        "multi_position": 0,
        "jd_parsed": 0,
        "contacts": 0,
        "errors": []
    }
    
    try:
        # 1. 抓取列表
        print("\n[1] 抓取职位列表...")
        jobs = await scraper.fetch_job_list(page=1)
        stats["fetched"] = len(jobs)
        print(f"✓ 抓取到 {len(jobs)} 个职位")
        
        if not jobs:
            print("❌ 没有职位，测试结束")
            return
        
        # 2. 测试前2个职位
        test_jobs = jobs[:2]
        
        for i, job in enumerate(test_jobs, 1):
            print(f"\n{'='*80}")
            print(f"[{i}] 测试职位: {job.title}")
            print(f"{'='*80}")
            print(f"  公司: {job.company}")
            print(f"  城市: {job.city or '未知'}")
            print(f"  薪资: {job.salary_raw or '面议'}")
            print(f"  URL: {job.url}")
            
            # 2.1 抓取详情
            print(f"\n[{i}.1] 抓取详情...")
            detail = await scraper.fetch_job_detail(job.url)
            
            if not detail:
                print(f"  ❌ 抓取失败")
                stats["errors"].append(f"Job {i}: fetch failed")
                continue
            
            if not detail.description:
                print(f"  ⚠️  无JD内容")
                continue
            
            stats["with_jd"] += 1
            print(f"  ✓ JD长度: {len(detail.description)} 字符")
            print(f"  JD预览: {detail.description[:150]}...")
            
            # 2.2 多岗位检测
            print(f"\n[{i}.2] 多岗位检测...")
            is_multi = detector.detect_multiple_positions(detail.description)
            
            if is_multi:
                print(f"  ✓ 检测到多岗位")
                stats["multi_position"] += 1
                
                positions = detector.split_positions(detail, detail.description)
                print(f"  ✓ 拆分成 {len(positions)} 个岗位:")
                for j, (title, desc) in enumerate(positions, 1):
                    print(f"    [{j}] {title} ({len(desc)} 字符)")
            else:
                print(f"  ✓ 单岗位")
                positions = [(detail.title, detail.description)]
            
            # 2.3 JD解析
            print(f"\n[{i}.3] JD解析...")
            for j, (title, desc) in enumerate(positions, 1):
                if len(positions) > 1:
                    print(f"  --- 子岗位 {j} ---")
                
                result = parser.parse_jd(desc, title=title)
                
                if result.get("parse_success"):
                    print(f"  ✓ 解析成功")
                    stats["jd_parsed"] += 1
                    
                    if result.get("company_intro"):
                        print(f"    - 公司简介: {len(result['company_intro'])} 字符")
                    if result.get("job_requirements"):
                        print(f"    - 任职要求: {len(result['job_requirements'])} 字符")
                    if result.get("job_responsibilities"):
                        print(f"    - 岗位职责: {len(result['job_responsibilities'])} 字符")
                    
                    # 联系方式
                    contacts = []
                    if result.get("contact_email"):
                        contacts.append(f"邮箱:{result['contact_email']}")
                        stats["contacts"] += 1
                    if result.get("contact_phone"):
                        contacts.append(f"电话:{result['contact_phone']}")
                    if result.get("contact_wechat"):
                        contacts.append(f"微信:{result['contact_wechat']}")
                    
                    if contacts:
                        print(f"    - 联系方式: {', '.join(contacts)}")
                    
                    if result.get("company_address"):
                        print(f"    - 地址: {result['company_address'][:50]}...")
                    if result.get("benefits"):
                        print(f"    - 福利: {result['benefits'][:50]}...")
                    if result.get("education_required"):
                        print(f"    - 学历: {result['education_required']}")
                else:
                    print(f"  ❌ 解析失败")
                    stats["errors"].append(f"Job {i}.{j}: parse failed")
            
            # 间隔
            if i < len(test_jobs):
                await asyncio.sleep(2)
        
    except Exception as e:
        print(f"\n❌ 测试异常: {e}")
        import traceback
        traceback.print_exc()
        stats["errors"].append(f"Exception: {e}")
    
    finally:
        await scraper.close()
    
    # 总结
    print(f"\n{'='*80}")
    print("测试总结")
    print(f"{'='*80}")
    print(f"抓取职位: {stats['fetched']}")
    print(f"含JD: {stats['with_jd']}")
    print(f"多岗位: {stats['multi_position']}")
    print(f"JD解析成功: {stats['jd_parsed']}")
    print(f"联系方式提取: {stats['contacts']}")
    
    if stats["errors"]:
        print(f"\n错误 ({len(stats['errors'])}):")
        for err in stats["errors"]:
            print(f"  - {err}")
    else:
        print(f"\n✓ 所有测试通过")


if __name__ == "__main__":
    asyncio.run(test_v2ex())

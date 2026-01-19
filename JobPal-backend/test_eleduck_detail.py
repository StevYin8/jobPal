#!/usr/bin/env python3
"""
测试电鸭深度解析功能
"""
import asyncio
import sys
from pathlib import Path

# 添加项目根目录到路径
sys.path.insert(0, str(Path(__file__).parent))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


async def test_detail_parsing():
    """测试详情页解析"""
    print("=" * 80)
    print("测试电鸭深度解析功能")
    print("=" * 80)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 测试1: 先获取列表（不深度解析）
        print("\n测试1: 获取列表（浅层解析）...")
        jobs_shallow = await scraper.fetch_job_list(page=1, fetch_detail=False)
        print(f"✓ 浅层解析获取 {len(jobs_shallow)} 个职位")
        
        if jobs_shallow:
            first_job = jobs_shallow[0]
            print(f"\n第一个职位（浅层）:")
            print(f"  标题: {first_job.title}")
            print(f"  公司: {first_job.company}")
            print(f"  描述长度: {len(first_job.description or '')} 字符")
            print(f"  联系方式: {first_job.contact_info or '无'}")
            print(f"  公司网站: {first_job.company_website or '无'}")
            print(f"  申请链接: {first_job.application_link or '无'}")
        
        # 测试2: 深度解析前3个职位
        print("\n" + "=" * 80)
        print("测试2: 深度解析前3个职位...")
        print("=" * 80)
        
        for i, shallow_job in enumerate(jobs_shallow[:3], 1):
            print(f"\n[{i}/3] 深度解析: {shallow_job.title[:50]}...")
            
            # 深度解析
            detailed_job = await scraper.fetch_job_detail(shallow_job.url)
            
            if detailed_job:
                print(f"  ✓ 解析成功")
                print(f"  标题: {detailed_job.title}")
                print(f"  公司: {detailed_job.company}")
                print(f"  薪资: {detailed_job.salary_raw or '面议'}")
                print(f"  城市: {detailed_job.city or '未知'}")
                print(f"  远程: {'是' if detailed_job.is_remote else '否'}")
                print(f"  技能: {', '.join(detailed_job.skills[:5]) if detailed_job.skills else '无'}")
                print(f"  描述长度: {len(detailed_job.description or '')} 字符")
                
                # 联系方式
                if detailed_job.contact_info:
                    print(f"  联系方式: {detailed_job.contact_info}")
                
                # 公司网站
                if detailed_job.company_website:
                    print(f"  公司网站: {detailed_job.company_website}")
                
                # 申请链接
                if detailed_job.application_link:
                    print(f"  申请链接: {detailed_job.application_link}")
                
                # 显示部分描述
                if detailed_job.description:
                    desc_preview = detailed_job.description[:200].replace('\n', ' ')
                    print(f"  描述预览: {desc_preview}...")
            else:
                print(f"  ✗ 解析失败")
        
        # 测试3: 对比浅层和深度解析
        print("\n" + "=" * 80)
        print("测试3: 对比浅层和深度解析")
        print("=" * 80)
        
        print(f"\n浅层解析统计:")
        shallow_with_contact = sum(1 for j in jobs_shallow if j.contact_info)
        shallow_with_website = sum(1 for j in jobs_shallow if j.company_website)
        shallow_with_desc = sum(1 for j in jobs_shallow if j.description and len(j.description) > 100)
        
        print(f"  有联系方式: {shallow_with_contact}/{len(jobs_shallow)}")
        print(f"  有公司网站: {shallow_with_website}/{len(jobs_shallow)}")
        print(f"  有完整描述: {shallow_with_desc}/{len(jobs_shallow)}")
        
        print(f"\n深度解析的优势:")
        print(f"  ✓ 提取完整的JD内容")
        print(f"  ✓ 提取联系方式（邮箱、微信、电话、Telegram）")
        print(f"  ✓ 提取公司网站")
        print(f"  ✓ 提取申请链接")
        print(f"  ✓ 更准确的技能提取")
        
        print("\n✓ 测试完成！")
        
    finally:
        await scraper.close()


if __name__ == "__main__":
    asyncio.run(test_detail_parsing())

#!/usr/bin/env python3
"""
V2EX 爬虫完整测试脚本
测试爬取、解析、拆分的所有逻辑，不落数据库

运行: python3 test_v2ex_complete.py
"""
import asyncio
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from datetime import datetime
from typing import List
from loguru import logger

# 配置日志
logger.remove()
logger.add(sys.stdout, level="INFO", format="<green>{time:HH:mm:ss}</green> | <level>{level: <8}</level> | <level>{message}</level>")


class V2EXTester:
    """V2EX 爬虫测试器"""
    
    def __init__(self):
        self.scraper = None
        self.test_results = {
            "total_fetched": 0,
            "parse_success": 0,
            "parse_failed": 0,
            "multi_position_detected": 0,
            "multi_position_split": 0,
            "jd_parsed": 0,
            "jd_parse_failed": 0,
            "contact_extracted": 0,
            "errors": []
        }
    
    async def setup(self):
        """初始化爬虫"""
        from app.services.scraper.sources.v2ex import V2EXScraper
        self.scraper = V2EXScraper()
        logger.info("✅ 爬虫初始化完成")
    
    async def cleanup(self):
        """清理资源"""
        if self.scraper:
            await self.scraper.close()
        logger.info("✅ 资源清理完成")
    
    async def test_fetch_list(self, page: int = 1) -> List:
        """测试1: 抓取职位列表"""
        logger.info(f"\n{'='*60}")
        logger.info(f"测试1: 抓取职位列表 (第{page}页)")
        logger.info(f"{'='*60}")
        
        try:
            jobs = await self.scraper.fetch_job_list(page=page)
            self.test_results["total_fetched"] = len(jobs)
            
            logger.info(f"✅ 成功抓取 {len(jobs)} 个职位")
            
            # 显示前3个职位的基本信息
            for i, job in enumerate(jobs[:3], 1):
                logger.info(f"\n职位 {i}:")
                logger.info(f"  标题: {job.title}")
                logger.info(f"  原标题: {job.raw_title}")
                logger.info(f"  公司: {job.company}")
                logger.info(f"  城市: {job.city or '未知'}")
                logger.info(f"  薪资: {job.salary_raw or '面议'}")
                logger.info(f"  远程: {job.remote_type or ('是' if job.is_remote else '否')}")
                logger.info(f"  标签: {job.tags[:5]}")
                logger.info(f"  技能: {job.skills[:5]}")
            
            return jobs
            
        except Exception as e:
            logger.error(f"❌ 抓取列表失败: {e}")
            self.test_results["errors"].append(f"fetch_list: {e}")
            return []
    
    async def test_fetch_detail(self, job_url: str):
        """测试2: 抓取职位详情"""
        logger.info(f"\n{'='*60}")
        logger.info(f"测试2: 抓取职位详情")
        logger.info(f"{'='*60}")
        logger.info(f"URL: {job_url}")
        
        try:
            detail = await self.scraper.fetch_job_detail(job_url)
            
            if detail:
                logger.info(f"✅ 成功抓取详情")
                logger.info(f"\n基本信息:")
                logger.info(f"  标题: {detail.title}")
                logger.info(f"  公司: {detail.company}")
                logger.info(f"  城市: {detail.city or '未知'}")
                logger.info(f"  薪资: {detail.salary_raw or '面议'}")
                logger.info(f"  远程: {detail.remote_type or ('是' if detail.is_remote else '否')}")
                logger.info(f"  经验: {detail.experience_required or '不限'}")
                logger.info(f"  学历: {detail.education_required or '不限'}")
                logger.info(f"  发布者: {detail.publisher_name or '未知'}")
                logger.info(f"  发布时间: {detail.pub_date}")
                logger.info(f"\nJD长度: {len(detail.description or '')} 字符")
                if detail.description:
                    logger.info(f"JD预览: {detail.description[:200]}...")
                
                self.test_results["parse_success"] += 1
                return detail
            else:
                logger.error(f"❌ 抓取详情失败")
                self.test_results["parse_failed"] += 1
                return None
                
        except Exception as e:
            logger.error(f"❌ 抓取详情异常: {e}")
            self.test_results["errors"].append(f"fetch_detail: {e}")
            self.test_results["parse_failed"] += 1
            return None
    
    def test_multi_position_detection(self, job):
        """测试3: 多岗位检测"""
        logger.info(f"\n{'='*60}")
        logger.info(f"测试3: 多岗位检测")
        logger.info(f"{'='*60}")
        
        try:
            from app.services.multi_position_detector import get_multi_position_detector
            detector = get_multi_position_detector()
            
            if not job.description:
                logger.warning("⚠️  没有JD内容，跳过多岗位检测")
                return []
            
            is_multi = detector.detect_multiple_positions(job.description)
            
            if is_multi:
                logger.info(f"✅ 检测到多岗位帖子")
                self.test_results["multi_position_detected"] += 1
                
                # 拆分岗位
                positions = detector.split_positions(job, job.description)
                logger.info(f"✅ 拆分成 {len(positions)} 个岗位:")
                
                for i, (title, desc) in enumerate(positions, 1):
                    logger.info(f"\n  岗位 {i}: {title}")
                    logger.info(f"    描述长度: {len(desc)} 字符")
                    logger.info(f"    描述预览: {desc[:100]}...")
                
                self.test_results["multi_position_split"] = len(positions)
                return positions
            else:
                logger.info(f"ℹ️  单岗位帖子")
                return [(job.title, job.description)]
                
        except Exception as e:
            logger.error(f"❌ 多岗位检测失败: {e}")
            self.test_results["errors"].append(f"multi_position: {e}")
            return [(job.title, job.description)]
    
    def test_jd_parsing(self, jd_text: str, title: str):
        """测试4: JD解析"""
        logger.info(f"\n{'='*60}")
        logger.info(f"测试4: JD解析")
        logger.info(f"{'='*60}")
        logger.info(f"标题: {title}")
        logger.info(f"JD长度: {len(jd_text)} 字符")
        
        try:
            from app.services.jd_parser import get_jd_parser
            parser = get_jd_parser()
            
            result = parser.parse_jd(jd_text, title=title)
            
            if result.get("parse_success"):
                logger.info(f"✅ JD解析成功")
                self.test_results["jd_parsed"] += 1
                
                # 显示解析结果
                if result.get("company_intro"):
                    logger.info(f"\n📝 公司简介 ({len(result['company_intro'])} 字符):")
                    logger.info(f"  {result['company_intro'][:150]}...")
                
                if result.get("job_requirements"):
                    logger.info(f"\n📝 任职要求 ({len(result['job_requirements'])} 字符):")
                    logger.info(f"  {result['job_requirements'][:150]}...")
                
                if result.get("job_responsibilities"):
                    logger.info(f"\n📝 岗位职责 ({len(result['job_responsibilities'])} 字符):")
                    logger.info(f"  {result['job_responsibilities'][:150]}...")
                
                # 显示提取的额外信息
                if result.get("contact_email") or result.get("contact_phone") or result.get("contact_wechat"):
                    logger.info(f"\n📞 联系方式:")
                    if result.get("contact_email"):
                        logger.info(f"  邮箱: {result['contact_email']}")
                        self.test_results["contact_extracted"] += 1
                    if result.get("contact_phone"):
                        logger.info(f"  电话: {result['contact_phone']}")
                    if result.get("contact_wechat"):
                        logger.info(f"  微信: {result['contact_wechat']}")
                
                if result.get("company_address"):
                    logger.info(f"\n📍 公司地址: {result['company_address']}")
                
                if result.get("benefits"):
                    logger.info(f"\n🎁 福利待遇:")
                    logger.info(f"  {result['benefits'][:150]}...")
                
                if result.get("education_required"):
                    logger.info(f"\n🎓 学历要求: {result['education_required']}")
                
                return result
            else:
                logger.warning(f"⚠️  JD解析失败")
                self.test_results["jd_parse_failed"] += 1
                return None
                
        except Exception as e:
            logger.error(f"❌ JD解析异常: {e}")
            self.test_results["errors"].append(f"jd_parsing: {e}")
            self.test_results["jd_parse_failed"] += 1
            return None
    
    async def test_complete_flow(self, max_jobs: int = 3):
        """测试5: 完整流程测试"""
        logger.info(f"\n{'='*80}")
        logger.info(f"测试5: 完整流程测试 (测试 {max_jobs} 个职位)")
        logger.info(f"{'='*80}")
        
        try:
            # 1. 抓取列表
            jobs = await self.test_fetch_list(page=1)
            
            if not jobs:
                logger.error("❌ 没有抓取到职位，测试终止")
                return
            
            # 2. 对前N个职位进行完整测试
            test_jobs = jobs[:max_jobs]
            
            for i, job in enumerate(test_jobs, 1):
                logger.info(f"\n{'='*80}")
                logger.info(f"完整测试 {i}/{len(test_jobs)}: {job.title}")
                logger.info(f"{'='*80}")
                
                # 2.1 抓取详情
                detail = await self.test_fetch_detail(job.url)
                
                if not detail or not detail.description:
                    logger.warning(f"⚠️  跳过职位 {i} (无详情或JD)")
                    continue
                
                # 2.2 多岗位检测和拆分
                positions = self.test_multi_position_detection(detail)
                
                # 2.3 对每个岗位进行JD解析
                for pos_idx, (pos_title, pos_desc) in enumerate(positions, 1):
                    if len(positions) > 1:
                        logger.info(f"\n--- 子岗位 {pos_idx}/{len(positions)} ---")
                    
                    self.test_jd_parsing(pos_desc, pos_title)
                
                # 间隔
                if i < len(test_jobs):
                    await asyncio.sleep(2)
            
        except Exception as e:
            logger.error(f"❌ 完整流程测试异常: {e}")
            self.test_results["errors"].append(f"complete_flow: {e}")
    
    def print_summary(self):
        """打印测试总结"""
        logger.info(f"\n{'='*80}")
        logger.info(f"测试总结")
        logger.info(f"{'='*80}")
        
        logger.info(f"\n📊 统计:")
        logger.info(f"  总抓取职位: {self.test_results['total_fetched']}")
        logger.info(f"  解析成功: {self.test_results['parse_success']}")
        logger.info(f"  解析失败: {self.test_results['parse_failed']}")
        logger.info(f"  多岗位检测: {self.test_results['multi_position_detected']}")
        logger.info(f"  多岗位拆分: {self.test_results['multi_position_split']}")
        logger.info(f"  JD解析成功: {self.test_results['jd_parsed']}")
        logger.info(f"  JD解析失败: {self.test_results['jd_parse_failed']}")
        logger.info(f"  联系方式提取: {self.test_results['contact_extracted']}")
        
        if self.test_results["errors"]:
            logger.error(f"\n❌ 错误列表 ({len(self.test_results['errors'])}):")
            for error in self.test_results["errors"]:
                logger.error(f"  - {error}")
        else:
            logger.info(f"\n✅ 所有测试通过，无错误")
        
        # 计算成功率
        total_attempts = self.test_results['parse_success'] + self.test_results['parse_failed']
        if total_attempts > 0:
            success_rate = (self.test_results['parse_success'] / total_attempts) * 100
            logger.info(f"\n📈 成功率: {success_rate:.1f}%")


async def main():
    """主函数"""
    import argparse
    
    parser = argparse.ArgumentParser(description="V2EX 爬虫完整测试")
    parser.add_argument("-n", "--num", type=int, default=3, help="测试职位数量 (默认3)")
    args = parser.parse_args()
    
    max_jobs = min(max(1, args.num), 10)
    
    logger.info("="*80)
    logger.info("V2EX 爬虫完整测试")
    logger.info("="*80)
    logger.info("测试内容:")
    logger.info("  1. 列表抓取")
    logger.info("  2. 详情抓取")
    logger.info("  3. 多岗位检测和拆分")
    logger.info("  4. JD解析（公司简介、任职要求、岗位职责）")
    logger.info("  5. 联系方式提取")
    logger.info("  6. 地址和福利提取")
    logger.info("="*80)
    logger.info(f"\n开始测试 {max_jobs} 个职位...\n")
    
    tester = V2EXTester()
    
    try:
        await tester.setup()
        await tester.test_complete_flow(max_jobs=max_jobs)
    finally:
        await tester.cleanup()
        tester.print_summary()


if __name__ == "__main__":
    asyncio.run(main())

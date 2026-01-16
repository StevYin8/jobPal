"""
Job Processor - 职位数据处理器

集成所有处理逻辑：
1. 多城市提取
2. 联系方式提取
3. 多岗位检测和拆分
4. JD 解析（公司简介、任职要求、岗位职责）
"""
from typing import List, Optional
from loguru import logger

from app.services.scraper.base import JobItem
from app.services.city_extractor import get_city_extractor
from app.services.contact_extractor import get_contact_extractor
from app.services.multi_position_detector import get_multi_position_detector
from app.services.jd_parser import get_jd_parser


class JobProcessor:
    """职位数据处理器"""
    
    def __init__(self):
        self.city_extractor = get_city_extractor()
        self.contact_extractor = get_contact_extractor()
        self.multi_position_detector = get_multi_position_detector()
        self.jd_parser = get_jd_parser()
    
    def process_job(
        self,
        job: JobItem,
        extract_cities: bool = True,
        extract_contacts: bool = True,
        detect_multi_positions: bool = True,
        parse_jd: bool = True
    ) -> List[JobItem]:
        """
        处理单个职位，返回处理后的职位列表
        
        处理流程：
        1. 提取多个城市（如果启用）
        2. 检测并拆分多岗位（如果启用）
        3. 对每个拆分后的岗位：
           a. 提取联系方式（如果启用）
           b. 解析 JD（如果启用）
        
        Args:
            job: 原始 JobItem
            extract_cities: 是否提取多个城市
            extract_contacts: 是否提取联系方式
            detect_multi_positions: 是否检测多岗位
            parse_jd: 是否解析 JD
            
        Returns:
            处理后的 JobItem 列表（单岗位返回1个，多岗位返回多个）
        """
        # Step 1: 提取多个城市
        if extract_cities and job.description:
            cities = self.city_extractor.extract_cities_from_title_and_description(
                job.title or job.raw_title or "",
                job.description,
                max_cities=5
            )
            if cities:
                job.cities = cities
                # 保持 city 字段兼容性（取第一个城市）
                if not job.city:
                    job.city = cities[0]
                logger.info(f"Extracted {len(cities)} cities: {cities}")
        
        # Step 2: 检测并拆分多岗位
        job_items = [job]
        if detect_multi_positions and job.description:
            job_items = self.multi_position_detector.process_job_with_multi_positions(job)
            if len(job_items) > 1:
                logger.info(f"Split into {len(job_items)} positions")
        
        # Step 3: 对每个岗位进行后续处理
        for job_item in job_items:
            # 3a. 提取联系方式
            if extract_contacts and job_item.description:
                contacts = self.contact_extractor.extract_all_contacts(job_item.description)
                job_item.contact_email = contacts.get("contact_email")
                job_item.contact_phone = contacts.get("contact_phone")
                job_item.contact_wechat = contacts.get("contact_wechat")
            
            # 3b. 解析 JD（拆分成公司简介、任职要求、岗位职责）
            if parse_jd and job_item.description:
                jd_result = self.jd_parser.parse_jd(
                    job_item.description,
                    title=job_item.title
                )
                
                # 更新 JobItem 的字段
                if jd_result.get("parse_success"):
                    # 注意：JobItem 没有这些字段，需要在保存到数据库时处理
                    # 这里我们将结果存储在 JobItem 的 dict 中，供后续使用
                    if not hasattr(job_item, '_jd_parsed'):
                        job_item._jd_parsed = {}
                    job_item._jd_parsed.update(jd_result)
        
        return job_items
    
    def process_jobs_batch(
        self,
        jobs: List[JobItem],
        **kwargs
    ) -> List[JobItem]:
        """
        批量处理职位
        
        Args:
            jobs: JobItem 列表
            **kwargs: 传递给 process_job 的参数
            
        Returns:
            处理后的 JobItem 列表（可能比输入多，因为多岗位拆分）
        """
        processed_jobs = []
        
        for job in jobs:
            try:
                result_jobs = self.process_job(job, **kwargs)
                processed_jobs.extend(result_jobs)
            except Exception as e:
                logger.error(f"Error processing job {job.title}: {e}")
                # 出错时仍然保留原始 job
                processed_jobs.append(job)
        
        logger.info(f"Batch processing: {len(jobs)} input -> {len(processed_jobs)} output")
        
        return processed_jobs


# 全局单例
_job_processor_instance = None


def get_job_processor() -> JobProcessor:
    """获取职位处理器单例"""
    global _job_processor_instance
    if _job_processor_instance is None:
        _job_processor_instance = JobProcessor()
    return _job_processor_instance

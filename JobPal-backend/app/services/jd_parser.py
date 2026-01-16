"""
JD Parser Service - 职位描述解析服务

用于将原始 JD 文本拆分成结构化的三个部分：
1. 公司简介
2. 任职要求
3. 岗位职责
"""
from typing import Dict, Optional, Tuple
from loguru import logger
from app.services.ai_service import AIService, AIServiceError


class JDParser:
    """JD 解析器，使用 AI 服务拆分 JD 文本"""
    
    def __init__(self):
        self.ai_service = AIService()
    
    def parse_jd(
        self,
        jd_text: str,
        title: Optional[str] = None
    ) -> Dict[str, Optional[str]]:
        """
        解析 JD 文本，拆分成三个部分
        
        Args:
            jd_text: 完整的 JD 文本
            title: 职位标题（可选，用于日志）
        
        Returns:
            Dict containing:
            - company_intro: 公司简介
            - job_requirements: 任职要求
            - job_responsibilities: 岗位职责
            - parse_success: 是否解析成功
        """
        if not jd_text or not jd_text.strip():
            logger.warning(f"JD 文本为空，跳过解析 | title={title}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False
            }
        
        try:
            logger.info(f"开始解析 JD | title={title} | length={len(jd_text)}")
            
            # 调用 AI 服务拆分 JD
            result, usage = self.ai_service.split_jd(jd_text)
            
            # 记录 token 使用情况
            logger.info(
                f"JD 解析完成 | title={title} | "
                f"tokens={usage.get('total_tokens')} | "
                f"success={result.get('parse_success', False)}"
            )
            
            # 返回结果
            return {
                "company_intro": result.get("company_intro"),
                "job_requirements": result.get("job_requirements"),
                "job_responsibilities": result.get("job_responsibilities"),
                "parse_success": result.get("parse_success", False)
            }
            
        except AIServiceError as e:
            logger.error(f"AI 服务错误 | title={title} | error={e.message}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False
            }
        except Exception as e:
            logger.error(f"JD 解析异常 | title={title} | error={str(e)}")
            return {
                "company_intro": None,
                "job_requirements": None,
                "job_responsibilities": None,
                "parse_success": False
            }
    
    def parse_jd_batch(
        self,
        jobs: list[Dict]
    ) -> list[Dict]:
        """
        批量解析 JD
        
        Args:
            jobs: 职位列表，每个职位包含 description 和 title
        
        Returns:
            更新后的职位列表，添加了拆分后的字段
        """
        logger.info(f"开始批量解析 JD | count={len(jobs)}")
        
        success_count = 0
        failed_count = 0
        
        for job in jobs:
            jd_text = job.get("description")
            title = job.get("title", "未知")
            
            if not jd_text:
                logger.debug(f"跳过空 JD | title={title}")
                continue
            
            # 解析 JD
            result = self.parse_jd(jd_text, title)
            
            # 更新职位数据
            job["company_intro"] = result["company_intro"]
            job["job_requirements"] = result["job_requirements"]
            job["job_responsibilities"] = result["job_responsibilities"]
            
            if result["parse_success"]:
                success_count += 1
            else:
                failed_count += 1
        
        logger.info(
            f"批量解析完成 | total={len(jobs)} | "
            f"success={success_count} | failed={failed_count}"
        )
        
        return jobs


# 全局单例
_jd_parser_instance = None


def get_jd_parser() -> JDParser:
    """获取 JD 解析器单例"""
    global _jd_parser_instance
    if _jd_parser_instance is None:
        _jd_parser_instance = JDParser()
    return _jd_parser_instance

"""
Education Parser - 从职位描述中解析学历要求

支持识别：
- 高中
- 大专
- 本科
- 硕士
- 博士
- 不限
"""
import re
from typing import Optional
from loguru import logger


class EducationParser:
    """学历解析器"""
    
    # 学历关键词映射
    EDUCATION_KEYWORDS = {
        "博士": "博士",
        "phd": "博士",
        "博士学位": "博士",
        "博士研究生": "博士",
        
        "硕士": "硕士",
        "master": "硕士",
        "研究生": "硕士",
        "硕士学位": "硕士",
        "硕士研究生": "硕士",
        
        "本科": "本科",
        "bachelor": "本科",
        "学士": "本科",
        "学士学位": "本科",
        "大学本科": "本科",
        "统招本科": "本科",
        "全日制本科": "本科",
        
        "大专": "大专",
        "专科": "大专",
        "associate": "大专",
        "高职": "大专",
        "大专学历": "大专",
        
        "高中": "高中",
        "中专": "高中",
        "高中学历": "高中",
        "high school": "高中",
        
        "不限": "不限",
        "学历不限": "不限",
        "无学历要求": "不限",
    }
    
    # 学历优先级（用于多个学历时选择最高的）
    EDUCATION_PRIORITY = {
        "博士": 5,
        "硕士": 4,
        "本科": 3,
        "大专": 2,
        "高中": 1,
        "不限": 0,
    }
    
    def parse_education(self, text: str) -> Optional[str]:
        """
        从文本中解析学历要求
        
        Args:
            text: 待解析的文本（通常是职位描述或任职要求）
            
        Returns:
            学历要求字符串，如 "本科"、"硕士及以上"、"不限"
        """
        if not text:
            return None
        
        text_lower = text.lower()
        found_educations = []
        
        # 查找所有匹配的学历关键词
        for keyword, education in self.EDUCATION_KEYWORDS.items():
            if keyword in text_lower:
                found_educations.append(education)
        
        if not found_educations:
            return None
        
        # 去重
        found_educations = list(set(found_educations))
        
        # 如果只有一个，直接返回
        if len(found_educations) == 1:
            return found_educations[0]
        
        # 如果有多个，选择优先级最高的
        found_educations.sort(key=lambda x: self.EDUCATION_PRIORITY.get(x, 0), reverse=True)
        highest_education = found_educations[0]
        
        # 检查是否有"及以上"、"以上"等表述
        if self._has_above_indicator(text, highest_education):
            return f"{highest_education}及以上"
        
        return highest_education
    
    def _has_above_indicator(self, text: str, education: str) -> bool:
        """
        检查文本中是否有"及以上"、"以上"等表述
        
        Args:
            text: 原始文本
            education: 学历名称
            
        Returns:
            True 如果有"及以上"表述
        """
        # 查找学历关键词附近是否有"及以上"、"以上"等词
        patterns = [
            rf'{education}[及]?以上',
            rf'{education}及以上学历',
            rf'{education}或以上',
            rf'{education}\+',
        ]
        
        for pattern in patterns:
            if re.search(pattern, text):
                return True
        
        return False
    
    def parse_education_from_jd(
        self,
        description: Optional[str] = None,
        requirements: Optional[str] = None,
        job_requirements: Optional[str] = None
    ) -> Optional[str]:
        """
        从职位描述的多个字段中解析学历要求
        
        优先级：job_requirements > requirements > description
        
        Args:
            description: 完整职位描述
            requirements: 任职要求
            job_requirements: 结构化的任职要求
            
        Returns:
            学历要求字符串
        """
        # 按优先级尝试解析
        for text in [job_requirements, requirements, description]:
            if text:
                education = self.parse_education(text)
                if education:
                    logger.debug(f"Parsed education: {education}")
                    return education
        
        return None


# 全局单例
_education_parser_instance = None


def get_education_parser() -> EducationParser:
    """获取学历解析器单例"""
    global _education_parser_instance
    if _education_parser_instance is None:
        _education_parser_instance = EducationParser()
    return _education_parser_instance

"""
Multi-Position Detector - 检测并拆分包含多个岗位的招聘帖子

功能：
1. 检测一个帖子是否包含多个岗位
2. 拆分岗位描述，为每个岗位生成独立的 JobItem
3. 针对每个岗位重新分析职责和要求
"""
import re
from typing import List, Optional, Dict, Tuple
from loguru import logger
from dataclasses import replace

from app.services.scraper.base import JobItem
from app.services.ai_service import AIService


class MultiPositionDetector:
    """多岗位检测器"""
    
    # 岗位分隔标记（常见的多岗位招聘格式）
    POSITION_MARKERS = [
        # 数字编号
        re.compile(r'^(?:岗位|职位)?[一二三四五六七八九十\d]+[、．.）\)]\s*(.+?)(?:工程师|开发|设计师|经理|专员|实习生)?$', re.MULTILINE),
        # 标题格式
        re.compile(r'^#+\s*(.+?)(?:工程师|开发|设计师|经理|专员|实习生)?$', re.MULTILINE),
        # 【岗位名】格式
        re.compile(r'^【(.+?)】', re.MULTILINE),
        # 岗位：xxx 格式
        re.compile(r'^(?:岗位|职位|招聘)[：:]\s*(.+?)$', re.MULTILINE),
    ]
    
    # 岗位关键词（用于判断是否是岗位标题）
    POSITION_KEYWORDS = [
        '工程师', '开发', '设计师', '经理', '总监', '专员', '主管', '架构师',
        '实习生', '产品', '运营', '测试', '算法', '数据', '前端', '后端',
        'engineer', 'developer', 'designer', 'manager', 'intern', 'lead'
    ]
    
    def __init__(self):
        self.ai_service = AIService()
    
    def detect_multiple_positions(self, description: str) -> bool:
        """
        检测描述中是否包含多个岗位
        
        Args:
            description: 职位描述文本
            
        Returns:
            True 如果包含多个岗位
        """
        if not description or len(description) < 100:
            return False
        
        # 统计岗位标记出现次数
        position_count = 0
        
        for pattern in self.POSITION_MARKERS:
            matches = pattern.findall(description)
            # 过滤：匹配的文本必须包含岗位关键词
            valid_matches = [
                m for m in matches 
                if any(kw in (m if isinstance(m, str) else m[0]).lower() 
                      for kw in self.POSITION_KEYWORDS)
            ]
            position_count += len(valid_matches)
        
        # 如果找到 2 个或以上的岗位标记，认为是多岗位
        is_multi = position_count >= 2
        
        if is_multi:
            logger.info(f"Detected multiple positions: {position_count} position markers found")
        
        return is_multi
    
    def split_positions(
        self, 
        job: JobItem, 
        description: str
    ) -> List[Tuple[str, str]]:
        """
        拆分多岗位描述，返回每个岗位的标题和描述
        
        Args:
            job: 原始 JobItem
            description: 职位描述文本
            
        Returns:
            List of (position_title, position_description) tuples
        """
        if not self.detect_multiple_positions(description):
            return [(job.title, description)]
        
        positions = []
        
        # 尝试按岗位标记拆分
        # 策略：找到所有岗位标记的位置，然后按位置切分文本
        markers = []
        
        for pattern in self.POSITION_MARKERS:
            for match in pattern.finditer(description):
                title = match.group(1) if pattern.groups > 0 else match.group(0)
                # 验证是否包含岗位关键词
                if any(kw in title.lower() for kw in self.POSITION_KEYWORDS):
                    markers.append({
                        'start': match.start(),
                        'end': match.end(),
                        'title': title.strip(),
                        'full_match': match.group(0)
                    })
        
        # 按位置排序
        markers.sort(key=lambda x: x['start'])
        
        if len(markers) < 2:
            # 无法拆分，返回原始内容
            return [(job.title, description)]
        
        # 按标记位置切分文本
        for i, marker in enumerate(markers):
            title = marker['title']
            
            # 描述内容：从当前标记结束到下一个标记开始（或文本结尾）
            desc_start = marker['end']
            desc_end = markers[i + 1]['start'] if i + 1 < len(markers) else len(description)
            desc = description[desc_start:desc_end].strip()
            
            # 过滤太短的描述（可能是误判）
            if len(desc) >= 50:
                positions.append((title, desc))
        
        logger.info(f"Split into {len(positions)} positions: {[p[0] for p in positions]}")
        
        return positions if positions else [(job.title, description)]
    
    def create_job_items_from_positions(
        self,
        original_job: JobItem,
        positions: List[Tuple[str, str]]
    ) -> List[JobItem]:
        """
        从拆分的岗位创建多个 JobItem
        
        Args:
            original_job: 原始 JobItem（包含公司、城市等共享信息）
            positions: 拆分后的岗位列表 [(title, description), ...]
            
        Returns:
            List of JobItem，每个岗位一个
        """
        if len(positions) <= 1:
            return [original_job]
        
        job_items = []
        
        for i, (title, desc) in enumerate(positions):
            # 复制原始 job 的共享字段
            new_job = replace(
                original_job,
                title=title,
                description=desc,
                # 为每个岗位生成唯一的 source_id（添加后缀）
                source_id=f"{original_job.source_id}_pos{i+1}" if original_job.source_id else None,
                # 清空需要重新分析的字段
                requirements=None,
                benefits=None,
                tags=[],
                skills=[],
            )
            
            job_items.append(new_job)
        
        logger.info(f"Created {len(job_items)} job items from multi-position post")
        
        return job_items
    
    def process_job_with_multi_positions(
        self,
        job: JobItem
    ) -> List[JobItem]:
        """
        处理可能包含多个岗位的 JobItem
        
        完整流程：
        1. 检测是否多岗位
        2. 如果是，拆分岗位
        3. 为每个岗位创建独立的 JobItem
        4. 返回 JobItem 列表
        
        Args:
            job: 原始 JobItem
            
        Returns:
            List of JobItem（单岗位返回1个，多岗位返回多个）
        """
        if not job.description:
            return [job]
        
        # 检测并拆分
        if not self.detect_multiple_positions(job.description):
            return [job]
        
        # 拆分岗位
        positions = self.split_positions(job, job.description)
        
        if len(positions) <= 1:
            return [job]
        
        # 创建多个 JobItem
        job_items = self.create_job_items_from_positions(job, positions)
        
        return job_items


# 全局单例
_multi_position_detector_instance = None


def get_multi_position_detector() -> MultiPositionDetector:
    """获取多岗位检测器单例"""
    global _multi_position_detector_instance
    if _multi_position_detector_instance is None:
        _multi_position_detector_instance = MultiPositionDetector()
    return _multi_position_detector_instance

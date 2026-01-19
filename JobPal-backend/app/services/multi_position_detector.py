"""
Multi-Position Detector - 检测并拆分包含多个岗位的招聘帖子

功能：
1. 检测一个帖子是否包含多个岗位
2. 拆分岗位描述，为每个岗位生成独立的 JobItem
3. 针对每个岗位重新分析职责和要求

注意：
- 只有明确的多岗位帖子才会被拆分
- 职责列表、要求列表不应该被误判为多岗位
- 拆分后的每个岗位必须有完整的标题和描述
"""
import re
from typing import List, Optional, Dict, Tuple
from loguru import logger
from dataclasses import replace

from app.services.scraper.base import JobItem
from app.services.ai_service import AIService


class MultiPositionDetector:
    """多岗位检测器"""
    
    # 真正的岗位标题模式（更严格）
    # 这些模式用于识别明确的岗位标题，而不是职责/要求列表
    POSITION_TITLE_PATTERNS = [
        # 【岗位名】格式 - 最可靠
        re.compile(r'^【(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*)】', re.MULTILINE),
        # [岗位名] 格式
        re.compile(r'^\[(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*)\]', re.MULTILINE),
        # 数字编号 + 岗位名格式：1. 后端工程师、2. iOS工程师（新增）
        re.compile(r'^[1-9]\.\s+(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*?)$', re.MULTILINE),
        # 岗位/职位 + 数字 + 岗位名 格式：岗位一：前端工程师
        re.compile(r'^(?:岗位|职位)\s*[一二三四五六七八九十\d]+[：:、．.）\)]\s*(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*?)$', re.MULTILINE),
        # ### 岗位名 格式（Markdown 标题）
        re.compile(r'^#{1,3}\s*(?:岗位|职位)?[：:]?\s*(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*?)$', re.MULTILINE),
        # 独立行的岗位名（前后有空行或分隔符）
        re.compile(r'(?:^|\n\n|---+\n)(.+?(?:工程师|开发|设计师|经理|总监|专员|主管|架构师|实习生|运营|测试|算法|产品|负责人|Lead|lead).*?)(?:\n\n|---+|\n(?:岗位|职位|任职|工作))', re.MULTILINE),
    ]
    
    # 明确的多岗位帖子标志
    MULTI_POSITION_INDICATORS = [
        # 明确说明招聘多个岗位
        re.compile(r'(?:招聘|诚聘|急招)\s*(?:以下|多个|多种|各类)\s*(?:岗位|职位)', re.IGNORECASE),
        re.compile(r'(?:以下|多个|多种)\s*(?:岗位|职位)\s*(?:招聘|诚聘)', re.IGNORECASE),
        # 岗位列表标题
        re.compile(r'^(?:招聘|岗位|职位)\s*(?:列表|清单|如下)', re.MULTILINE | re.IGNORECASE),
        # 多个【岗位名】格式
        re.compile(r'【.+?(?:工程师|开发|设计师|经理|专员|实习生).*?】.*【.+?(?:工程师|开发|设计师|经理|专员|实习生).*?】', re.DOTALL),
    ]
    
    # 不应该被当作岗位标题的模式（职责/要求列表）
    EXCLUDE_PATTERNS = [
        # 职责列表
        re.compile(r'^[1-9一二三四五六七八九十][、．.）\)]\s*(?:负责|参与|完成|协助|支持|配合|跟进|维护|开发|设计|编写|实现|优化|管理|推动|主导)', re.MULTILINE),
        # 要求列表
        re.compile(r'^[1-9一二三四五六七八九十][、．.）\)]\s*(?:熟悉|精通|掌握|了解|具备|有|拥有|本科|硕士|博士|年以上|年及以上)', re.MULTILINE),
        # 技能要求
        re.compile(r'^[1-9一二三四五六七八九十][、．.）\)]\s*(?:熟练|良好|优秀|较强|扎实)', re.MULTILINE),
    ]
    
    # 岗位关键词（用于验证岗位标题）
    POSITION_KEYWORDS = [
        '工程师', '开发', '设计师', '经理', '总监', '专员', '主管', '架构师',
        '实习生', '产品', '运营', '测试', '算法', '数据', '前端', '后端',
        'engineer', 'developer', 'designer', 'manager', 'intern', 'lead', 'Lead',
        '顾问', '分析师', '研究员', '科学家', '助理', '秘书', '客服', '负责人',
        '全栈', '服务端', '客户端', 'iOS', 'Android', 'Tech Lead'
    ]
    
    def __init__(self):
        self.ai_service = AIService()
    
    def detect_multiple_positions(self, description: str) -> bool:
        """
        检测描述中是否包含多个岗位
        
        判断标准（必须同时满足）：
        1. 有明确的多岗位标志，或者
        2. 有 2 个以上明确的岗位标题格式
        
        排除标准：
        - 只是职责列表（1.负责xxx 2.负责xxx）
        - 只是要求列表（1.熟悉xxx 2.精通xxx）
        
        Args:
            description: 职位描述文本
            
        Returns:
            True 如果包含多个岗位
        """
        if not description or len(description) < 200:
            return False
        
        # 首先检查是否有明确的多岗位标志
        has_multi_indicator = any(
            pattern.search(description) 
            for pattern in self.MULTI_POSITION_INDICATORS
        )
        
        # 统计明确的岗位标题数量
        position_titles = self._find_position_titles(description)
        
        # 判断逻辑：
        # 1. 有明确的多岗位标志 + 至少 2 个岗位标题
        # 2. 或者有 3 个以上明确的岗位标题（更严格）
        if has_multi_indicator and len(position_titles) >= 2:
            logger.info(f"Detected multiple positions: has indicator + {len(position_titles)} titles")
            return True
        
        if len(position_titles) >= 3:
            logger.info(f"Detected multiple positions: {len(position_titles)} distinct position titles")
            return True
        
        return False
    
    def _find_position_titles(self, description: str) -> List[Dict]:
        """
        查找描述中的岗位标题
        
        Returns:
            List of {'start': int, 'end': int, 'title': str, 'full_match': str}
        """
        titles = []
        seen_titles = set()  # 去重
        
        for pattern in self.POSITION_TITLE_PATTERNS:
            for match in pattern.finditer(description):
                title = match.group(1).strip() if match.lastindex else match.group(0).strip()
                
                # 清理标题
                title = self._clean_title(title)
                
                # 验证是否是有效的岗位标题
                if not self._is_valid_position_title(title, description, match.start()):
                    continue
                
                # 去重（相似标题只保留一个）
                title_key = self._normalize_title(title)
                if title_key in seen_titles:
                    continue
                seen_titles.add(title_key)
                
                titles.append({
                    'start': match.start(),
                    'end': match.end(),
                    'title': title,
                    'full_match': match.group(0)
                })
        
        # 按位置排序
        titles.sort(key=lambda x: x['start'])
        
        return titles
    
    def _clean_title(self, title: str) -> str:
        """清理岗位标题"""
        # 移除常见前缀
        title = re.sub(r'^(?:岗位|职位|招聘)[：:]\s*', '', title)
        # 移除薪资信息
        title = re.sub(r'\s*[\(（]?\d+[-~到至]\d+[kKwW万]?[\)）]?\s*$', '', title)
        # 移除多余空白
        title = ' '.join(title.split())
        return title.strip()
    
    def _normalize_title(self, title: str) -> str:
        """标准化标题用于去重"""
        # 移除空格、标点
        normalized = re.sub(r'[\s\-_/\\（）\(\)【】\[\]]+', '', title.lower())
        return normalized
    
    def _is_valid_position_title(self, title: str, description: str, position: int) -> bool:
        """
        验证是否是有效的岗位标题
        
        排除：
        - 职责描述（负责xxx、参与xxx）
        - 要求描述（熟悉xxx、精通xxx）
        - 太短或太长的标题
        """
        if not title or len(title) < 3 or len(title) > 50:
            return False
        
        # 必须包含岗位关键词
        if not any(kw in title.lower() for kw in self.POSITION_KEYWORDS):
            return False
        
        # 检查上下文：获取标题前后的文本
        context_before = description[max(0, position - 50):position]
        
        # 如果前面是"岗位职责"、"任职要求"等，则不是岗位标题
        if re.search(r'(?:岗位职责|工作职责|任职要求|岗位要求|技能要求|加分项)[：:]*\s*$', context_before):
            return False
        
        # 如果标题以动词开头，可能是职责描述
        if re.match(r'^(?:负责|参与|完成|协助|支持|配合|跟进|维护|开发|设计|编写|实现|优化|管理|推动|主导)', title):
            return False
        
        # 如果标题以形容词/副词开头，可能是要求描述
        if re.match(r'^(?:熟悉|精通|掌握|了解|具备|有|拥有|熟练|良好|优秀|较强|扎实)', title):
            return False
        
        return True
    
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
        
        # 查找所有岗位标题
        titles = self._find_position_titles(description)
        
        if len(titles) < 2:
            return [(job.title, description)]
        
        positions = []
        
        # 按标记位置切分文本
        for i, marker in enumerate(titles):
            title = marker['title']
            
            # 描述内容：从当前标记结束到下一个标记开始（或文本结尾）
            desc_start = marker['end']
            desc_end = titles[i + 1]['start'] if i + 1 < len(titles) else len(description)
            desc = description[desc_start:desc_end].strip()
            
            # 清理描述开头的分隔符
            desc = re.sub(r'^[\-=]+\s*', '', desc)
            
            # 过滤太短的描述（可能是误判）
            if len(desc) >= 50:
                positions.append((title, desc))
            else:
                logger.debug(f"Skipping position '{title}' - description too short ({len(desc)} chars)")
        
        if positions:
            logger.info(f"Split into {len(positions)} positions: {[p[0] for p in positions]}")
            return positions
        
        return [(job.title, description)]
    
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

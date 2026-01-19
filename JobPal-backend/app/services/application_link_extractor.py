"""
Application Link Extractor - 从 JD 中提取官方投递链接

支持的链接类型：
1. 招聘平台链接（Boss直聘、拉勾、猎聘等）
2. 公司官网招聘页面
3. 第三方申请表单（金数据、问卷星等）
4. ATS 系统链接（Greenhouse、Lever等）
"""
import re
from typing import Optional
from loguru import logger


class ApplicationLinkExtractor:
    """官方投递链接提取器"""
    
    # 招聘平台域名
    JOB_PLATFORMS = [
        'zhipin.com',  # Boss直聘
        'lagou.com',  # 拉勾
        'liepin.com',  # 猎聘
        '51job.com',  # 前程无忧
        'zhaopin.com',  # 智联招聘
        'linkedin.com',  # LinkedIn
        'indeed.com',  # Indeed
        'glassdoor.com',  # Glassdoor
    ]
    
    # 申请表单平台
    FORM_PLATFORMS = [
        'jinshuju.net',  # 金数据
        'wjx.cn',  # 问卷星
        'wjx.top',  # 问卷星
        'typeform.com',  # Typeform
        'forms.gle',  # Google Forms
        'airtable.com',  # Airtable
    ]
    
    # ATS 系统
    ATS_SYSTEMS = [
        'greenhouse.io',
        'lever.co',
        'workable.com',
        'breezy.hr',
        'recruitee.com',
        'ashbyhq.com',
    ]
    
    # 常见的招聘页面路径关键词
    CAREER_PATH_KEYWORDS = [
        '/jobs',
        '/careers',
        '/join',
        '/recruit',
        '/hiring',
        '/positions',
        '/opportunities',
        '/apply',
        '/job-openings',
        '/work-with-us',
        '/招聘',
        '/加入我们',
    ]
    
    def extract_application_link(self, description: str) -> Optional[str]:
        """
        从职位描述中提取官方投递链接
        
        Args:
            description: 职位描述文本
            
        Returns:
            官方投递链接，如果没找到返回 None
        """
        if not description:
            return None
        
        # 查找所有 URL
        url_pattern = r'https?://[^\s<>"{}|\\^`\[\]]+[^\s<>"{}|\\^`\[\].,;:!?)]'
        urls = re.findall(url_pattern, description, re.IGNORECASE)
        
        if not urls:
            return None
        
        # 优先级排序
        # 1. 招聘平台链接
        for url in urls:
            if any(platform in url.lower() for platform in self.JOB_PLATFORMS):
                logger.debug(f"Found job platform link: {url}")
                return self._clean_url(url)
        
        # 2. 申请表单链接
        for url in urls:
            if any(platform in url.lower() for platform in self.FORM_PLATFORMS):
                logger.debug(f"Found form platform link: {url}")
                return self._clean_url(url)
        
        # 3. ATS 系统链接
        for url in urls:
            if any(ats in url.lower() for ats in self.ATS_SYSTEMS):
                logger.debug(f"Found ATS system link: {url}")
                return self._clean_url(url)
        
        # 4. 包含招聘路径关键词的链接
        for url in urls:
            if any(keyword in url.lower() for keyword in self.CAREER_PATH_KEYWORDS):
                logger.debug(f"Found career page link: {url}")
                return self._clean_url(url)
        
        # 5. 如果只有一个链接，且看起来像是申请链接，就返回它
        if len(urls) == 1:
            url = urls[0]
            # 排除明显不是申请链接的 URL
            excluded_patterns = [
                r'github\.com/[^/]+$',  # GitHub 个人主页
                r'twitter\.com',  # Twitter
                r'weibo\.com',  # 微博
                r'zhihu\.com',  # 知乎
                r'v2ex\.com/t/',  # V2EX 帖子本身
            ]
            
            if not any(re.search(pattern, url, re.IGNORECASE) for pattern in excluded_patterns):
                logger.debug(f"Found single URL (assumed application link): {url}")
                return self._clean_url(url)
        
        # 没找到合适的链接
        return None
    
    def _clean_url(self, url: str) -> str:
        """
        清理 URL
        
        - 移除尾部的标点符号
        - 移除 Markdown 链接语法
        - 限制长度
        """
        # 移除 Markdown 链接语法
        url = re.sub(r'^\[.*?\]\((.*?)\)$', r'\1', url)
        
        # 移除尾部的标点符号
        url = url.rstrip('.,;:!?)')
        
        # 限制长度（数据库字段是 1024）
        if len(url) > 1000:
            url = url[:1000]
        
        return url


# 全局单例
_application_link_extractor_instance = None


def get_application_link_extractor() -> ApplicationLinkExtractor:
    """获取官方投递链接提取器单例"""
    global _application_link_extractor_instance
    if _application_link_extractor_instance is None:
        _application_link_extractor_instance = ApplicationLinkExtractor()
    return _application_link_extractor_instance

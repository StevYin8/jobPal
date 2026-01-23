#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
测试电鸭爬虫解析修复

运行方法:
    python -m pytest tests/test_eleduck_parsing_fixes.py -v

测试的修复包括:
1. 标题解析 - 处理只有标签的情况（如"（全职坐班）"）
2. 公司名验证 - 排除城市名、"社区帖子"等无效值  
3. 从描述中提取职位和公司名
"""

import pytest
import sys
import os

# 添加项目根目录到 Python 路径
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


class TestIsValidCompany:
    """测试 _is_valid_company 函数"""
    
    @pytest.fixture
    def scraper(self):
        return EleduckPlaywrightScraper()
    
    # 无效的公司名 - 分类前缀
    @pytest.mark.parametrize("company", [
        "社区帖子",
        "社区帖子招聘",
        "精选职位推荐",
        "简历智能匹配",
        "未知公司",
    ])
    def test_invalid_category_prefixes(self, scraper, company):
        """分类前缀不应该作为公司名"""
        assert scraper._is_valid_company(company) == False
    
    # 无效的公司名 - 城市
    @pytest.mark.parametrize("city", [
        "北京", "上海", "深圳", "广州", "杭州", 
        "成都", "南京", "武汉", "西安", "苏州",
        "海外", "欧洲", "北美", "东南亚", "新加坡",
    ])
    def test_invalid_cities(self, scraper, city):
        """城市名称不应该作为公司名"""
        assert scraper._is_valid_company(city) == False
    
    # 无效的公司名 - 工作模式
    @pytest.mark.parametrize("work_mode", [
        "远程", "兼职", "全职", "坐班", "在家", "居家",
    ])
    def test_invalid_work_modes(self, scraper, work_mode):
        """工作模式不应该作为公司名"""
        assert scraper._is_valid_company(work_mode) == False
    
    # 有效的公司名
    @pytest.mark.parametrize("company", [
        "整数智能",
        "无人船公司",
        "飞智",
        "XXX Lab",
        "AI Startup",
        "HobbyLand",
        "币界网",
        "小米汽车",
        "天奕软件公司",
    ])
    def test_valid_companies(self, scraper, company):
        """有效的公司名应该通过验证"""
        assert scraper._is_valid_company(company) == True
    
    def test_too_long_company(self, scraper):
        """太长的描述性文字不应该作为公司名"""
        long_desc = "这是一个很长很长的描述性文字，根本不是公司名称，而是对公司的一段介绍"
        assert scraper._is_valid_company(long_desc) == False


class TestExtractJobTitleFromDescription:
    """测试 _extract_job_title_from_description 函数"""
    
    @pytest.fixture
    def scraper(self):
        return EleduckPlaywrightScraper()
    
    def test_extract_from_job_position_format(self, scraper):
        """测试 '岗位一：xxx（薪资）' 格式"""
        desc = """岗位一：感知算法工程师（25-40K）
        
        我们希望你：
        作为感知团队的核心，你将负责攻破水面复杂环境下的多传感器融合难题。
        """
        result = scraper._extract_job_title_from_description(desc)
        assert result is not None
        assert "感知算法工程师" in result
    
    def test_extract_from_looking_for_format(self, scraper):
        """测试 '希望找到一位xxx' 格式"""
        desc = """公司简介：
        
        我们是一家初创公司，致力于改变运动爱好者之间的连接和互动方式。
        
        希望找到一位高级UI设计师加入, 共同创造一款年轻化的运动社区app。
        """
        result = scraper._extract_job_title_from_description(desc)
        assert result is not None
        assert "高级UI设计师" in result
    
    def test_extract_from_want_format(self, scraper):
        """测试 '想找一个xxx' 格式"""
        desc = """Hi 大家，这家公司叫整数智能，目前融到了 A 轮。
        现在这个业务部门属于公司战略部，想找一个 AI 产品经理。
        """
        result = scraper._extract_job_title_from_description(desc)
        # 可能提取到 "AI产品经理" 或包含 "产品经理"
        if result:
            assert "产品经理" in result or "AI" in result


class TestExtractCompanyFromDescription:
    """测试 _extract_company_from_description 函数"""
    
    @pytest.fixture
    def scraper(self):
        return EleduckPlaywrightScraper()
    
    def test_extract_from_company_is_called_format(self, scraper):
        """测试 '这家公司叫xxx' 格式"""
        desc = "Hi 大家，这家公司叫整数智能，目前融到了 A 轮，属于闷声发大财的公司。"
        result = scraper._extract_company_from_description(desc)
        assert result is not None
        assert "整数智能" in result
    
    def test_extract_from_team_recruitment_format(self, scraper):
        """测试 'xxx团队招募' 格式"""
        desc = """XXX Lab团队招募
        
        🔥【我们在找谁】
        产品端
        有独特的思维方式
        """
        result = scraper._extract_company_from_description(desc)
        # 可能提取到 "XXX Lab" 或类似
        if result:
            assert "Lab" in result or "XXX" in result


class TestCleanJobTitle:
    """测试 _clean_job_title 函数"""
    
    @pytest.fixture
    def scraper(self):
        return EleduckPlaywrightScraper()
    
    def test_tag_only_title_returns_none(self, scraper):
        """只有标签的标题应该返回None"""
        result = scraper._clean_job_title("（全职坐班）", None)
        assert result is None
    
    def test_extract_job_from_complex_title(self, scraper):
        """从复杂标题中提取职位名"""
        result = scraper._clean_job_title(
            "【全职远程】20K-30K/Product Designer/公共问题上报处理平台",
            None
        )
        assert result is not None
        assert "Designer" in result
    
    def test_work_mode_only_returns_none(self, scraper):
        """只有工作模式的标题应该返回None"""
        result = scraper._clean_job_title("全职", None)
        assert result is None
        
        result = scraper._clean_job_title("远程", None)
        assert result is None


class TestNeedsLLMParsing:
    """测试 _needs_llm_parsing 函数"""
    
    @pytest.fixture
    def scraper(self):
        return EleduckPlaywrightScraper()
    
    def test_needs_llm_when_company_is_city(self, scraper):
        """当公司名是城市时需要LLM"""
        from app.services.scraper.base import JobItem
        job = JobItem(
            title="AI产品经理",
            company="杭州",
            url="https://eleduck.com/posts/test",
            source="eleduck"
        )
        assert scraper._needs_llm_parsing(job) == True
    
    def test_needs_llm_when_company_is_category(self, scraper):
        """当公司名是分类前缀时需要LLM"""
        from app.services.scraper.base import JobItem
        job = JobItem(
            title="语音房运营负责人",
            company="社区帖子",
            url="https://eleduck.com/posts/test",
            source="eleduck"
        )
        assert scraper._needs_llm_parsing(job) == True
    
    def test_no_llm_for_valid_data(self, scraper):
        """有效数据不需要LLM"""
        from app.services.scraper.base import JobItem
        job = JobItem(
            title="感知算法工程师",
            company="整数智能",
            url="https://eleduck.com/posts/test",
            source="eleduck"
        )
        assert scraper._needs_llm_parsing(job) == False


if __name__ == "__main__":
    pytest.main([__file__, "-v"])










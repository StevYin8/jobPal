"""
Scraper source implementations.

Each source has its own scraper class that inherits from BaseScraper.

可用的爬虫:
1. V2EXScraper / V2EXPlaywrightScraper - V2EX 酷工作
2. EleduckScraper / EleduckPlaywrightScraper - 电鸭社区
3. GuoPinScraper - 国聘网 (中国人力资源和社会保障部官方招聘平台)
4. CompanyCareerScraper - 通用公司官网爬虫 (支持 100+ 公司)

使用通用爬虫示例:
    from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper
    from app.services.scraper.sources.company_configs import get_config_by_id
    
    config = get_config_by_id("alibaba")
    scraper = CompanyCareerScraper(config=config)
    jobs = await scraper.fetch_job_list(keyword="Python")
"""
# Import all scrapers to trigger registration
from app.services.scraper.sources.v2ex import V2EXScraper
from app.services.scraper.sources.eleduck import EleduckScraper
from app.services.scraper.sources.guopin import GuoPinScraper

# Import company career scraper (通用公司官网爬虫)
from app.services.scraper.sources.company_career_scraper import (
    CompanyCareerScraper,
    CompanyConfig,
    PageType,
    SelectorType,
    FieldSelector,
    scrape_multiple_companies,
)

# Import company configs
from app.services.scraper.sources.company_configs import (
    COMPANY_CONFIGS,
    COMPANY_CATEGORIES,
    ALL_COMPANY_URLS,
    STATS,
    get_config_by_id,
    get_configs_by_category,
    get_all_company_ids,
    get_all_company_urls,
)

__all__ = [
    # 原有爬虫
    "V2EXScraper",
    "EleduckScraper",
    "GuoPinScraper",
    # 通用公司官网爬虫
    "CompanyCareerScraper",
    "CompanyConfig",
    "PageType",
    "SelectorType",
    "FieldSelector",
    "scrape_multiple_companies",
    # 配置相关
    "COMPANY_CONFIGS",
    "COMPANY_CATEGORIES",
    "ALL_COMPANY_URLS",
    "STATS",
    "get_config_by_id",
    "get_configs_by_category",
    "get_all_company_ids",
    "get_all_company_urls",
]


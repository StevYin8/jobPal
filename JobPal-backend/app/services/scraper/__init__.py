"""
Job Scraper Module - Aggregates job listings from various sources.

Supported Sources:
- V2EX (v2ex.com/go/jobs) - 简单，适合 MVP
- Boss直聘 (zhipin.com) - 复杂，需要 Playwright
- 拉勾 (lagou.com) - 中等难度
- 电鸭 (eleduck.com) - 远程工作
"""
from app.services.scraper.base import BaseScraper, JobItem
from app.services.scraper.factory import ScraperFactory

__all__ = ["BaseScraper", "JobItem", "ScraperFactory"]


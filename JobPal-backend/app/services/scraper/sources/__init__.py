"""
Scraper source implementations.

Each source has its own scraper class that inherits from BaseScraper.
"""
# Import all scrapers to trigger registration
from app.services.scraper.sources.v2ex import V2EXScraper

__all__ = ["V2EXScraper"]


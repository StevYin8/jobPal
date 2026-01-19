"""
Scraper source implementations.

Each source has its own scraper class that inherits from BaseScraper.
"""
# Import all scrapers to trigger registration
from app.services.scraper.sources.v2ex import V2EXScraper
from app.services.scraper.sources.eleduck import EleduckScraper

__all__ = ["V2EXScraper", "EleduckScraper"]


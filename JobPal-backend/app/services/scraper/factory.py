"""
Scraper Factory - Creates scraper instances based on source name.

Usage:
    scraper = ScraperFactory.create("v2ex")
    jobs = await scraper.fetch_job_list(keyword="Python")
"""
from typing import Optional, Dict, Type
from loguru import logger

from app.services.scraper.base import BaseScraper


class ScraperFactory:
    """Factory for creating scraper instances."""
    
    # Registry of available scrapers
    _scrapers: Dict[str, Type[BaseScraper]] = {}
    
    @classmethod
    def register(cls, source_name: str, scraper_class: Type[BaseScraper]):
        """
        Register a scraper class.
        
        Args:
            source_name: Unique identifier (e.g., 'v2ex', 'boss')
            scraper_class: The scraper class to register
        """
        cls._scrapers[source_name.lower()] = scraper_class
        logger.debug(f"Registered scraper: {source_name} -> {scraper_class.__name__}")
    
    @classmethod
    def create(cls, source_name: str, proxy_url: Optional[str] = None) -> BaseScraper:
        """
        Create a scraper instance for the given source.
        
        Args:
            source_name: Source identifier (e.g., 'v2ex', 'boss')
            proxy_url: Optional proxy URL
            
        Returns:
            Scraper instance
            
        Raises:
            ValueError: If source is not registered
        """
        source_key = source_name.lower()
        
        if source_key not in cls._scrapers:
            available = list(cls._scrapers.keys())
            raise ValueError(
                f"Unknown source: {source_name}. Available: {available}"
            )
        
        scraper_class = cls._scrapers[source_key]
        return scraper_class(proxy_url=proxy_url)
    
    @classmethod
    def get_available_sources(cls) -> list[str]:
        """Get list of registered source names."""
        return list(cls._scrapers.keys())
    
    @classmethod
    def is_registered(cls, source_name: str) -> bool:
        """Check if a source is registered."""
        return source_name.lower() in cls._scrapers


# Auto-register scrapers when they are imported
def register_scraper(source_name: str):
    """
    Decorator to auto-register a scraper class.
    
    Usage:
        @register_scraper("v2ex")
        class V2EXScraper(BaseScraper):
            ...
    """
    def decorator(cls: Type[BaseScraper]):
        ScraperFactory.register(source_name, cls)
        return cls
    return decorator


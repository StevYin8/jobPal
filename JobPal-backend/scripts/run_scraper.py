#!/usr/bin/env python3
"""
Scraper Runner Script - Manual script to run job scrapers.

Usage:
    # Run V2EX scraper
    python scripts/run_scraper.py --source v2ex --pages 5
    
    # Run with details
    python scripts/run_scraper.py --source v2ex --pages 3 --details
    
    # Run all scrapers
    python scripts/run_scraper.py --all
    
    # List available sources
    python scripts/run_scraper.py --list
"""
import os
import sys
import asyncio
import argparse

# Add project root to path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from loguru import logger
from app.database import SessionLocal
from app.services.scraper.pipeline import ScraperPipeline
from app.services.scraper.factory import ScraperFactory

# Import sources to register them
from app.services.scraper.sources import *  # noqa


def setup_logging(verbose: bool = False):
    """Setup logging for CLI."""
    logger.remove()
    level = "DEBUG" if verbose else "INFO"
    logger.add(
        sys.stdout,
        level=level,
        format="<green>{time:HH:mm:ss}</green> | <level>{level: <8}</level> | <level>{message}</level>"
    )


async def run_single_scraper(args):
    """Run a single scraper."""
    db = SessionLocal()
    try:
        pipeline = ScraperPipeline(db, proxy_url=args.proxy)
        
        result = await pipeline.run_scraper(
            source=args.source,
            keyword=args.keyword,
            city=args.city,
            max_pages=args.pages,
            fetch_details=args.details,
            max_days=args.days
        )
        
        logger.info("=" * 50)
        logger.info("Scrape Results:")
        logger.info(f"  Source: {result.get('source')}")
        logger.info(f"  Total Found: {result.get('total_found')}")
        logger.info(f"  New Added: {result.get('new_added')}")
        logger.info(f"  Updated: {result.get('updated')}")
        logger.info(f"  Failed: {result.get('failed')}")
        logger.info(f"  Skipped (too old): {result.get('skipped_old')}")
        logger.info("=" * 50)
        
        return result
        
    finally:
        db.close()


async def run_all_scrapers(args):
    """Run all registered scrapers."""
    db = SessionLocal()
    try:
        pipeline = ScraperPipeline(db, proxy_url=args.proxy)
        
        results = await pipeline.run_all_scrapers(
            max_pages=args.pages,
            fetch_details=args.details,
            max_days=args.days
        )
        
        logger.info("=" * 50)
        logger.info("All Scrape Results:")
        for source, result in results.items():
            logger.info(f"  {source}:")
            logger.info(f"    Total: {result.get('total_found', 0)}, New: {result.get('new_added', 0)}")
        logger.info("=" * 50)
        
        return results
        
    finally:
        db.close()


async def test_scraper(args):
    """Test a scraper without saving to database."""
    logger.info(f"Testing scraper: {args.source}")
    
    scraper = ScraperFactory.create(args.source, proxy_url=args.proxy)
    
    # Fetch first page
    jobs = await scraper.fetch_job_list(
        keyword=args.keyword,
        city=args.city,
        page=1
    )
    
    logger.info(f"Found {len(jobs)} jobs on page 1")
    
    if jobs:
        logger.info("\nSample jobs:")
        for i, job in enumerate(jobs[:5]):
            logger.info(f"\n  [{i+1}] {job.title}")
            logger.info(f"      Company: {job.company}")
            logger.info(f"      City: {job.city or 'N/A'}")
            logger.info(f"      Salary: {job.salary_raw or 'N/A'}")
            logger.info(f"      Remote: {job.is_remote}")
            logger.info(f"      URL: {job.url}")
        
        # Test detail fetch
        if args.details and jobs:
            logger.info("\n\nFetching detail for first job...")
            detail = await scraper.fetch_job_detail(jobs[0].url)
            if detail:
                logger.info(f"\nDetail for: {detail.title}")
                logger.info(f"Description ({len(detail.description or '')} chars):")
                if detail.description:
                    logger.info(f"  {detail.description[:500]}...")
                logger.info(f"Skills: {detail.skills}")
    
    await scraper.close()


def main():
    parser = argparse.ArgumentParser(description="JobPal Scraper Runner")
    
    parser.add_argument(
        "--source", "-s",
        type=str,
        help="Source to scrape (e.g., v2ex, boss)"
    )
    parser.add_argument(
        "--all", "-a",
        action="store_true",
        help="Run all registered scrapers"
    )
    parser.add_argument(
        "--list", "-l",
        action="store_true",
        help="List available sources"
    )
    parser.add_argument(
        "--test", "-t",
        action="store_true",
        help="Test mode (don't save to database)"
    )
    parser.add_argument(
        "--pages", "-p",
        type=int,
        default=5,
        help="Maximum pages to scrape (default: 5)"
    )
    parser.add_argument(
        "--details", "-d",
        action="store_true",
        help="Fetch detailed job info"
    )
    parser.add_argument(
        "--keyword", "-k",
        type=str,
        help="Search keyword filter"
    )
    parser.add_argument(
        "--city", "-c",
        type=str,
        help="City filter"
    )
    parser.add_argument(
        "--days",
        type=int,
        default=30,
        help="Only keep jobs from last N days (default: 30)"
    )
    parser.add_argument(
        "--proxy",
        type=str,
        help="Proxy URL (e.g., http://proxy.example.com:8080)"
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Verbose output"
    )
    
    args = parser.parse_args()
    
    setup_logging(args.verbose)
    
    # List sources
    if args.list:
        sources = ScraperFactory.get_available_sources()
        logger.info("Available sources:")
        for source in sources:
            logger.info(f"  - {source}")
        return
    
    # Validate args
    if not args.source and not args.all:
        parser.error("Either --source or --all is required")
    
    # Run
    if args.test:
        if not args.source:
            parser.error("--test requires --source")
        asyncio.run(test_scraper(args))
    elif args.all:
        asyncio.run(run_all_scrapers(args))
    else:
        asyncio.run(run_single_scraper(args))


if __name__ == "__main__":
    main()


"""Weimob official career scraper.

Weimob signs its public position API requests in the browser. Loading the
official list page and consuming the same JSON response keeps the integration
stable without duplicating the frontend signing code.
"""

from __future__ import annotations

import asyncio
from typing import Any, Dict, List, Optional
from urllib.parse import quote

from loguru import logger

from app.services.scraper.base import JobItem
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


class WeimobScraper(CompanyCareerScraper):
    async def fetch_job_list(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
    ) -> List[JobItem]:
        browser_page = await self._get_page()
        payload: Dict[str, Any] = {}

        async def capture_response(response: Any) -> None:
            nonlocal payload
            if response.url != "https://job.weimob.com/recruit-manage/front/position/position/list":
                return
            try:
                data = await response.json()
            except Exception as exc:
                logger.debug(f"[{self.config.company_name}] Weimob response parse failed: {exc}")
                return
            if data.get("code") == 0 and isinstance(data.get("data"), dict):
                payload = data["data"]

        browser_page.on("response", capture_response)
        try:
            await browser_page.goto(
                "https://job.weimob.com/public/websitePositionList?t=1",
                wait_until="networkidle",
                timeout=self.config.timeout,
            )
            for _ in range(20):
                if payload:
                    break
                await browser_page.wait_for_timeout(250)
        except Exception as exc:
            logger.warning(f"[{self.config.company_name}] Weimob browser fetch failed: {exc}")
            return []
        finally:
            await browser_page.close()

        rows = payload.get("data") if isinstance(payload, dict) else []
        if not isinstance(rows, list):
            rows = []

        jobs: List[JobItem] = []
        for item in rows[: self.config.observed_job_limit or 10]:
            title = str(item.get("positionName") or item.get("weightPositionName") or "").strip()
            if len(title) < 3:
                continue
            job_id = str(item.get("id") or "").strip()
            if not job_id:
                continue
            addresses = item.get("workAddresses") or []
            city_text = "、".join(
                str(addr.get("label") or "").strip()
                for addr in addresses
                if isinstance(addr, dict) and str(addr.get("label") or "").strip()
            )
            desc = str(item.get("positionDesc") or "").strip()
            req = str(item.get("positionRequire") or "").strip()
            detail_url = (
                "https://job.weimob.com/public/websitePositionDetail"
                f"?positionId={quote(job_id, safe='')}&tag=t%3D1"
            )
            job = JobItem(
                title=title,
                company=self.config.company_name,
                url=detail_url,
                source=self.SOURCE_NAME,
                city=city_text or None,
                company_address=city_text or None,
                description=desc,
                job_requirements=req or desc,
                job_responsibilities=desc,
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
            )
            self._clean_job_text_fields(job)
            jobs.append(job)

        logger.info(f"[{self.config.company_name}] Weimob browser API fetched {len(jobs)} jobs")
        return jobs

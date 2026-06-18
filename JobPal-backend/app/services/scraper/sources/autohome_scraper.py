"""Autohome official career scraper.

The public APIs reject non-browser clients, but work from the same-origin
career page. Keep this scraper scoped to the official Autohome career portal.
"""

from __future__ import annotations

from typing import List, Optional

from loguru import logger

from app.services.scraper.base import JobItem
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


class AutohomeScraper(CompanyCareerScraper):
    async def fetch_job_list(
        self,
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1,
    ) -> List[JobItem]:
        browser_page = await self._get_page()
        try:
            await browser_page.goto(
                "https://talent.autohome.com.cn/recruit-list.html",
                wait_until="domcontentloaded",
                timeout=self.config.timeout,
            )
            payload = await browser_page.evaluate(
                """async ({ page, keyword }) => {
                    const form = new URLSearchParams({
                        currentPage: String(page),
                        pageSize: "10",
                        targetId: "",
                        work_place: "",
                        func_cat_id: "",
                        dept_id: "",
                        search: keyword || "",
                    });
                    const listResp = await fetch("/api/officialPosition/getPositionList", {
                        method: "POST",
                        headers: {"Content-Type": "application/x-www-form-urlencoded; charset=UTF-8"},
                        body: form.toString(),
                    });
                    const listData = await listResp.json();
                    const items = listData?.returnObject?.list || [];
                    const details = [];
                    for (const item of items.slice(0, 10)) {
                        const detailForm = new URLSearchParams({positionId: String(item.id)});
                        const detailResp = await fetch("/api/officialPosition/getPositionDetail", {
                            method: "POST",
                            headers: {"Content-Type": "application/x-www-form-urlencoded; charset=UTF-8"},
                            body: detailForm.toString(),
                        });
                        const detailData = await detailResp.json();
                        details.push({item, detail: detailData?.returnObject || null});
                    }
                    return details;
                }""",
                {"page": page, "keyword": keyword or ""},
            )
        except Exception as exc:
            logger.warning(f"[{self.config.company_name}] Autohome browser API failed: {exc}")
            return []
        finally:
            await browser_page.close()

        jobs: List[JobItem] = []
        for row in payload or []:
            item = row.get("item") or {}
            detail = row.get("detail") or {}
            title = (item.get("name") or detail.get("name") or "").strip()
            if len(title) < 3:
                continue
            job_id = str(item.get("id") or detail.get("id") or "").strip()
            detail_text = str(detail.get("detail") or "").strip()
            city_text = (
                detail.get("showWorkPlace")
                or item.get("workPlaceShow")
                or item.get("workCityShow")
                or ""
            )
            job = JobItem(
                title=title,
                company=self.config.company_name,
                url=f"https://talent.autohome.com.cn/recruit-delivery.html?pid={job_id}",
                source=self.SOURCE_NAME,
                city=str(city_text).strip() or None,
                salary_raw=item.get("salaryShow") or detail.get("showSalary"),
                description=detail_text,
                job_requirements=detail_text,
                job_responsibilities=detail_text,
                experience_required=detail.get("showJobExp") or item.get("jobExperienceShow"),
                education_required=detail.get("shwoEdu") or item.get("eduLevelShow"),
                company_industry=self.config.company_industry,
                company_size=self.config.company_size,
            )
            self._clean_job_text_fields(job)
            jobs.append(job)

        logger.info(f"[{self.config.company_name}] Autohome browser API fetched {len(jobs)} jobs")
        return jobs

import asyncio
import tempfile
import unittest
from pathlib import Path

from app.config import (
    DEFAULT_ACTIVE_COMPANY_IDS,
    DEFAULT_COMPANY_BATCH_A_IDS,
    DEFAULT_COMPANY_BATCH_B_IDS,
    DEFAULT_COMPANY_BATCH_C_IDS,
    Settings,
)
from app.services.scraper.sources.company_configs import (
    COMPANY_BATCHES,
    COMPANY_CONFIGS,
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
)
from app.services.scraper.sources.company_candidate_urls import COMPANY_CAREER_CANDIDATES
import app.services.scheduler as scheduler_module


class TestCompanyStage2Config(unittest.TestCase):
    def test_full_candidate_pool_has_domestic_market_career_urls(self):
        self.assertGreaterEqual(len(COMPANY_CAREER_CANDIDATES), 150)
        blocked_domains = (
            "zhipin.com",
            "liepin.com",
            "51job.com",
            "zhaopin.com",
            "lagou.com",
            "kanzhun.com",
            "linkedin.com",
            "indeed.com",
            "glassdoor.com",
            "chinahr.com",
        )
        forbidden_sources = (
            "awesome-remote-job",
            "companies-hiring-security-remote",
            "career-ops portals.example.yml",
            "careerslist.pages.dev",
            "Greenhouse board API verified",
            "Lever postings API verified",
        )
        ids = set()
        urls = set()
        for candidate in COMPANY_CAREER_CANDIDATES:
            self.assertTrue(candidate["id"])
            self.assertTrue(candidate["name"])
            self.assertTrue(candidate["career_url"].startswith(("https://", "http://")))
            self.assertNotIn(candidate["id"], ids)
            self.assertNotIn(candidate["career_url"], urls)
            self.assertFalse(
                any(domain in candidate["career_url"].lower() for domain in blocked_domains),
                candidate,
            )
            self.assertFalse(
                any(source in candidate["source_note"] for source in forbidden_sources),
                candidate,
            )
            ids.add(candidate["id"])
            urls.add(candidate["career_url"])

    def test_prd_stage2_company_pools_exist_in_configs(self):
        # P0 池会随新公司达标而扩展，不再写死数量
        self.assertGreaterEqual(len(COMPANY_P0_IDS), 8)
        self.assertGreaterEqual(len(COMPANY_P1_IDS), 6)

        for company_id in [*COMPANY_P0_IDS, *COMPANY_P1_IDS]:
            self.assertIn(company_id, COMPANY_CONFIGS)

    def test_batch_mapping_matches_current_distribution(self):
        self.assertEqual(
            set(COMPANY_BATCHES.keys()),
            {"companies_batch_a", "companies_batch_b", "companies_batch_c"},
        )
        for batch in COMPANY_BATCHES.values():
            self.assertGreater(len(batch), 0)
            for company_id in batch:
                self.assertIn(company_id, COMPANY_CONFIGS)

    def test_default_active_company_ids_align_with_stage2_targets(self):
        active_ids = tuple(item.strip() for item in DEFAULT_ACTIVE_COMPANY_IDS.split(",") if item.strip())
        self.assertEqual(active_ids, (*COMPANY_P0_IDS, *COMPANY_P1_IDS))
        self.assertEqual(
            tuple(DEFAULT_COMPANY_BATCH_A_IDS.split(",")),
            COMPANY_BATCHES["companies_batch_a"],
        )
        self.assertEqual(
            tuple(DEFAULT_COMPANY_BATCH_B_IDS.split(",")),
            COMPANY_BATCHES["companies_batch_b"],
        )
        self.assertEqual(
            tuple(DEFAULT_COMPANY_BATCH_C_IDS.split(",")),
            COMPANY_BATCHES["companies_batch_c"],
        )


class TestSchedulerBatchRegistration(unittest.TestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None
        self.settings = Settings(
            scraper_state_file=str(Path(self.tmpdir.name) / "scraper_state.json"),
            scraper_lock_file=str(Path(self.tmpdir.name) / "scraper.lock"),
            scraper_mock_eleduck=True,
            scraper_alert_webhook_url="",
        )
        self.scheduler = scheduler_module.JobScrapeScheduler(settings=self.settings)

    def tearDown(self):
        if getattr(self.scheduler, "_is_running", False):
            self.scheduler.shutdown(wait=False)
        self.tmpdir.cleanup()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None

    def test_start_registers_three_company_batches(self):
        loop = asyncio.new_event_loop()
        try:
            asyncio.set_event_loop(loop)
            self.scheduler.start()
            for job_id in (
                "scrape_companies_batch_a",
                "scrape_companies_batch_b",
                "scrape_companies_batch_c",
                "scrape_guopin",
            ):
                self.assertIsNotNone(self.scheduler.scheduler.get_job(job_id))
            self.assertIsNone(self.scheduler.scheduler.get_job("scrape_eleduck"))
            self.scheduler.shutdown(wait=False)
        finally:
            asyncio.set_event_loop(None)
            loop.close()

    def test_job_link_health_schedule_reads_control_file(self):
        control_file = Path(self.tmpdir.name) / "scraper_controls.env"
        control_file.write_text(
            'JOB_LINK_HEALTH_AUTO_ENABLED="false"\n'
            'JOB_LINK_HEALTH_SCHEDULE="0 */2 * * *"\n',
            encoding="utf-8",
        )
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler = scheduler_module.JobScrapeScheduler(
            settings=Settings(
                scraper_state_file=str(Path(self.tmpdir.name) / "controlled_state.json"),
                scraper_lock_file=str(Path(self.tmpdir.name) / "controlled.lock"),
                scraper_control_file=str(control_file),
                scraper_mock_eleduck=True,
                scraper_alert_webhook_url="",
            )
        )

        self.assertFalse(scheduler._job_link_health_auto_enabled())
        self.assertEqual(scheduler._job_link_health_schedule(), "0 */2 * * *")

    def test_start_respects_disabled_job_link_health_control(self):
        control_file = Path(self.tmpdir.name) / "scraper_controls.env"
        control_file.write_text('JOB_LINK_HEALTH_AUTO_ENABLED="false"\n', encoding="utf-8")
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler = scheduler_module.JobScrapeScheduler(
            settings=Settings(
                scraper_state_file=str(Path(self.tmpdir.name) / "disabled_health_state.json"),
                scraper_lock_file=str(Path(self.tmpdir.name) / "disabled_health.lock"),
                scraper_control_file=str(control_file),
                scraper_mock_eleduck=True,
                scraper_alert_webhook_url="",
            )
        )
        loop = asyncio.new_event_loop()
        try:
            asyncio.set_event_loop(loop)
            scheduler.start()
            self.assertIsNone(scheduler.scheduler.get_job("job_link_health_check"))
            scheduler.shutdown(wait=False)
        finally:
            asyncio.set_event_loop(None)
            loop.close()

    def test_get_status_reports_batch_schedules_and_mocked_sources(self):
        status = self.scheduler.get_status()
        self.assertIn("companies_batch_a", status["schedules"])
        self.assertIn("companies_batch_b", status["schedules"])
        self.assertIn("companies_batch_c", status["schedules"])
        self.assertEqual(
            status["mocked_sources"]["eleduck"]["status"],
            "mocked",
        )

    def test_get_company_ids_for_source_uses_stage2_batches(self):
        self.assertEqual(
            self.scheduler._get_company_ids_for_source("companies_batch_a"),
            list(COMPANY_BATCHES["companies_batch_a"]),
        )
        self.assertEqual(
            self.scheduler._get_company_ids_for_source("companies_batch_b"),
            list(COMPANY_BATCHES["companies_batch_b"]),
        )
        self.assertEqual(
            self.scheduler._get_company_ids_for_source("companies_batch_c"),
            list(COMPANY_BATCHES["companies_batch_c"]),
        )


if __name__ == "__main__":
    unittest.main()

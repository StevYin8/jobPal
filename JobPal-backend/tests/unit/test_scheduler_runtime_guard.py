import tempfile
import unittest
import json
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import AsyncMock, patch, call

from app.config import Settings
from app.services.scraper.base import JobItem
from app.services.scraper_runtime import SystemPressureSnapshot
from app.services.scraper.sources.company_configs import COMPANY_BATCHES
import app.services.scheduler as scheduler_module


class TestSchedulerRuntimeGuard(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None
        self.settings = Settings(
            scraper_state_file=str(Path(self.tmpdir.name) / "scraper_state.json"),
            scraper_lock_file=str(Path(self.tmpdir.name) / "scraper.lock"),
            scraper_runtime_status_file=str(Path(self.tmpdir.name) / "scraper_runtime_status.json"),
            scraper_progress_file=str(Path(self.tmpdir.name) / "scraper_progress.json"),
            scraper_schedule_jitter_minutes=0,
            scraper_health_max_retries=1,
            scraper_health_retry_delay_minutes=1,
            scraper_budget_round_minutes=1,
            scraper_alert_webhook_url="",
            scraper_enabled_sources=",".join(scheduler_module.ALL_SUPPORTED_SOURCES),
            scraper_mock_eleduck=False,
        )
        self.scheduler = scheduler_module.JobScrapeScheduler(settings=self.settings)

    def tearDown(self):
        self.tmpdir.cleanup()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None

    async def test_high_pressure_keeps_retrying_instead_of_skipping(self):
        unhealthy = {
            "healthy": False,
            "reason": "cpu_5m>65.0%",
            "details": {
                "cpu_1m_percent": 120.0,
                "cpu_5m_percent": 95.0,
                "peak_process_memory_mb": 188.0,
            },
        }

        run_lock = self.scheduler._get_source_run_lock("companies")
        with patch.object(run_lock, "acquire", return_value=True), patch.object(
            run_lock, "release"
        ), patch.object(self.scheduler, "preflight_health_check", return_value=unhealthy), patch.object(
            self.scheduler, "_schedule_retry"
        ) as schedule_retry_mock, patch.object(
            self.scheduler, "_execute_source_run", AsyncMock()
        ) as execute_mock:
            delayed = await self.scheduler._run_source(
                source="companies",
                manual=False,
                retry_count=0,
            )
            queued_again = await self.scheduler._run_source(
                source="companies",
                manual=False,
                retry_count=1,
            )

        self.assertEqual(delayed["status"], "queued_due_to_system_pressure")
        self.assertEqual(queued_again["status"], "queued_due_to_system_pressure")
        self.assertIn("retry_at", delayed)
        self.assertIn("retry_at", queued_again)
        self.assertEqual(schedule_retry_mock.call_count, 2)
        execute_mock.assert_not_called()

        source_state = self.scheduler._state_store.get_source_state("companies")
        self.assertEqual(source_state["skip_reasons"]["queued_due_to_system_pressure"], 1)
        self.assertEqual(source_state["consecutive_anomalies"], 0)
        self.assertIsNone(source_state["circuit_open_until"])

    async def test_low_load_recovery_after_circuit_window(self):
        for _ in range(3):
            self.scheduler._state_store.record_anomaly(
                source="companies",
                reason="timeout_failed",
                metrics={"peak_cpu_percent": 85.0, "peak_memory_mb": 256.0},
                threshold=3,
                break_hours=6,
                peak_cpu_alert_percent=80.0,
                alert_streak_threshold=2,
            )

        state = self.scheduler._state_store.load()
        state["sources"]["companies"]["circuit_open_until"] = (
            datetime.now() - timedelta(minutes=1)
        ).isoformat()
        self.scheduler._state_store.save(state)
        self.assertTrue(self.scheduler._state_store.should_use_low_load("companies"))

        healthy = {
            "healthy": True,
            "reason": None,
            "details": {
                "cpu_1m_percent": 10.0,
                "cpu_5m_percent": 12.0,
                "peak_process_memory_mb": 128.0,
            },
        }
        run_result = {
            "status": "completed",
            "source": "companies",
            "results": {},
            "metrics": {"peak_cpu_percent": 20.0, "peak_memory_mb": 180.0},
            "anomaly_reason": None,
        }
        finished_snapshot = SystemPressureSnapshot(
            cpu_count=8,
            load1=0.5,
            load5=0.4,
            load15=0.3,
            cpu_1m_percent=6.25,
            cpu_5m_percent=5.0,
            memory_available_percent=60.0,
            peak_process_memory_mb=140.0,
        )
        execute_mock = AsyncMock(return_value=run_result)

        run_lock = self.scheduler._get_source_run_lock("companies")
        with patch.object(run_lock, "acquire", return_value=True), patch.object(
            run_lock, "release"
        ), patch.object(self.scheduler, "preflight_health_check", return_value=healthy), patch.object(
            self.scheduler, "_execute_source_run", execute_mock
        ), patch.object(
            scheduler_module, "capture_system_pressure", return_value=finished_snapshot
        ):
            result = await self.scheduler._run_source(
                source="companies",
                manual=False,
                retry_count=0,
            )

        execute_mock.assert_awaited_once_with("companies", True)
        self.assertEqual(result["status"], "completed")
        self.assertTrue(result["metrics"]["low_load_mode"])
        self.assertFalse(self.scheduler._state_store.get_source_state("companies")["low_load_next"])

    async def test_mutex_is_source_scoped(self):
        companies_a_lock = self.scheduler._get_source_run_lock("companies_batch_a")
        self.assertTrue(companies_a_lock.acquire())

        healthy = {
            "healthy": True,
            "reason": None,
            "details": {
                "cpu_1m_percent": 10.0,
                "cpu_5m_percent": 12.0,
                "peak_process_memory_mb": 128.0,
            },
        }
        run_result = {
            "status": "completed",
            "source": "companies_batch_b",
            "results": {},
            "metrics": {},
            "anomaly_reason": None,
        }
        finished_snapshot = SystemPressureSnapshot(
            cpu_count=8,
            load1=0.5,
            load5=0.4,
            load15=0.3,
            cpu_1m_percent=6.25,
            cpu_5m_percent=5.0,
            memory_available_percent=60.0,
            peak_process_memory_mb=140.0,
        )
        execute_mock = AsyncMock(return_value=run_result)

        try:
            with patch.object(self.scheduler, "preflight_health_check", return_value=healthy), patch.object(
                self.scheduler, "_execute_source_run", execute_mock
            ), patch.object(
                scheduler_module, "capture_system_pressure", return_value=finished_snapshot
            ):
                same_source = await self.scheduler._run_source(
                    source="companies_batch_a",
                    manual=True,
                    retry_count=0,
                )
                other_source = await self.scheduler._run_source(
                    source="companies_batch_b",
                    manual=True,
                    retry_count=0,
                )
        finally:
            companies_a_lock.release()

        self.assertEqual(same_source["status"], "queued_due_to_mutex")
        self.assertEqual(other_source["status"], "completed")
        execute_mock.assert_awaited_once_with("companies_batch_b", False)

        runtime = json.loads(Path(self.settings.scraper_runtime_status_file).read_text(encoding="utf-8"))
        self.assertEqual(runtime["last_runs"]["companies_batch_a"]["status"], "queued_due_to_mutex")
        self.assertEqual(runtime["last_runs"]["companies_batch_b"]["status"], "completed")
        self.assertEqual(runtime["last_runs"]["companies_batch_b"]["result"]["status"], "completed")

    async def test_disabled_source_records_last_run_result(self):
        self.scheduler.settings.scraper_enabled_sources = ",".join(
            source
            for source in scheduler_module.ALL_SUPPORTED_SOURCES
            if source != "companies_batch_a"
        )

        result = await self.scheduler._run_source(
            source="companies_batch_a",
            manual=True,
            retry_count=0,
        )

        self.assertEqual(result["status"], "disabled")
        runtime = json.loads(Path(self.settings.scraper_runtime_status_file).read_text(encoding="utf-8"))
        last_run = runtime["last_runs"]["companies_batch_a"]
        self.assertEqual(last_run["status"], "disabled")
        self.assertTrue(last_run["manual"])
        self.assertEqual(last_run["reason"], "disabled_by_scraper_control")

    async def test_run_now_without_source_uses_batch_sources_only(self):
        run_source_mock = AsyncMock(side_effect=lambda source, manual, retry_count: {"source": source})

        with patch.object(self.scheduler, "_run_source", run_source_mock):
            result = await self.scheduler.run_now(source=None, manual=True)

        self.assertEqual(list(result.keys()), list(scheduler_module.DEFAULT_RUN_NOW_SOURCES))
        run_source_mock.assert_has_awaits(
            [
                call(source=source, manual=True, retry_count=0)
                for source in scheduler_module.DEFAULT_RUN_NOW_SOURCES
            ]
        )

    async def test_daily_sequence_runs_sources_serially_and_skips_mocked_eleduck(self):
        self.scheduler.settings.scraper_daily_sequence_sources = "companies_batch_a,eleduck,guopin"
        self.scheduler.settings.scraper_mock_eleduck = True
        run_source_mock = AsyncMock(side_effect=lambda source, manual, retry_count: {"source": source})

        with patch.object(self.scheduler, "_run_source", run_source_mock):
            result = await self.scheduler._run_daily_sequence()

        self.assertEqual(result["status"], "completed")
        self.assertEqual(result["sequence"], ["companies_batch_a", "guopin"])
        self.assertEqual(list(result["results"].keys()), ["companies_batch_a", "guopin"])
        run_source_mock.assert_has_awaits(
            [
                call(source="companies_batch_a", manual=False, retry_count=0),
                call(source="guopin", manual=False, retry_count=0),
            ]
        )

    def test_get_status_exposes_company_batches(self):
        status = self.scheduler.get_status()

        for batch_name, company_ids in COMPANY_BATCHES.items():
            self.assertEqual(
                status["company_batches"][batch_name],
                list(company_ids),
            )
        self.assertEqual(
            status["daily_sequence_sources"],
            [*scheduler_module.COMPANY_BATCH_SOURCES, "guopin"],
        )
        self.assertEqual(status["schedules"]["daily_sequence"], "0 0 * * *")

    async def test_company_crawler_pause_then_resume_uses_next_index(self):
        self.scheduler.settings.scraper_company_batch_a_ids = "company_one,company_two"
        self.scheduler.settings.scraper_company_detail_sample_size = 0
        fetched: list[str] = []

        class DummyDb:
            def close(self):
                pass

        class DummyLog:
            id = 1

        class FakeScraper:
            def __init__(self, company_id: str, should_pause: bool):
                self.company_id = company_id
                self.should_pause = should_pause
                self.incremental_stats = {"new_saved": 1, "total_found": 1, "duplicates": 0}

            async def fetch_all_jobs(self, **_kwargs):
                fetched.append(self.company_id)
                if self.should_pause:
                    self_outer.scheduler.request_source_pause("companies_batch_a")
                return []

            async def close(self):
                pass

        class FakeConfig:
            def __init__(self, company_id: str, should_pause: bool):
                self.company_id = company_id
                self.company_name = company_id
                self.should_pause = should_pause

            def create_scraper(self, headless=True):
                return FakeScraper(self.company_id, self.should_pause)

        self_outer = self
        with patch(
            "app.services.scraper.sources.company_configs.get_config_by_id",
            side_effect=lambda company_id: FakeConfig(company_id, company_id == "company_one"),
        ), patch.object(
            scheduler_module, "SessionLocal", return_value=DummyDb()
        ), patch.object(
            scheduler_module.ScrapeLogService, "create_log", return_value=DummyLog()
        ), patch.object(
            scheduler_module.ScrapeLogService, "update_log"
        ):
            paused = await self.scheduler._run_companies(low_load_mode=False, source="companies_batch_a")

        self.assertEqual(paused["status"], "paused")
        self.assertEqual(fetched, ["company_one"])
        progress = json.loads(Path(self.settings.scraper_progress_file).read_text(encoding="utf-8"))
        self.assertEqual(progress["sources"]["companies_batch_a"]["status"], "paused")
        self.assertEqual(progress["sources"]["companies_batch_a"]["next_index"], 1)

        fetched.clear()
        with patch(
            "app.services.scraper.sources.company_configs.get_config_by_id",
            side_effect=lambda company_id: FakeConfig(company_id, False),
        ), patch.object(
            scheduler_module, "SessionLocal", return_value=DummyDb()
        ), patch.object(
            scheduler_module.ScrapeLogService, "create_log", return_value=DummyLog()
        ), patch.object(
            scheduler_module.ScrapeLogService, "update_log"
        ):
            resumed = await self.scheduler._run_companies(low_load_mode=False, source="companies_batch_a")

        self.assertEqual(resumed["status"], "completed")
        self.assertEqual(fetched, ["company_two"])
        progress = json.loads(Path(self.settings.scraper_progress_file).read_text(encoding="utf-8"))
        self.assertEqual(progress["sources"]["companies_batch_a"]["status"], "completed")
        self.assertFalse(progress["sources"]["companies_batch_a"]["resume_available"])

    async def test_company_crawler_interrupted_progress_resumes(self):
        self.scheduler.settings.scraper_company_batch_a_ids = "company_one,company_two"
        self.scheduler.settings.scraper_company_detail_sample_size = 0
        self.scheduler._update_source_progress(
            "companies_batch_a",
            status="running",
            cursor_kind="company_index",
            target_companies=["company_one", "company_two"],
            target_count=2,
            next_index=1,
            resume_available=True,
        )
        fetched: list[str] = []

        class DummyDb:
            def close(self):
                pass

        class DummyLog:
            id = 1

        class FakeScraper:
            def __init__(self, company_id: str):
                self.company_id = company_id
                self.incremental_stats = {"new_saved": 1, "total_found": 1, "duplicates": 0}

            async def fetch_all_jobs(self, **_kwargs):
                fetched.append(self.company_id)
                return []

            async def close(self):
                pass

        class FakeConfig:
            def __init__(self, company_id: str):
                self.company_id = company_id
                self.company_name = company_id

            def create_scraper(self, headless=True):
                return FakeScraper(self.company_id)

        with patch(
            "app.services.scraper.sources.company_configs.get_config_by_id",
            side_effect=lambda company_id: FakeConfig(company_id),
        ), patch.object(
            scheduler_module, "SessionLocal", return_value=DummyDb()
        ), patch.object(
            scheduler_module.ScrapeLogService, "create_log", return_value=DummyLog()
        ), patch.object(
            scheduler_module.ScrapeLogService, "update_log"
        ):
            result = await self.scheduler._run_companies(low_load_mode=False, source="companies_batch_a")

        self.assertEqual(result["status"], "completed")
        self.assertEqual(fetched, ["company_two"])

    def test_build_company_quality_summary(self):
        jobs = [
            JobItem(title="后端工程师", company="携程", url="https://example.com/1", source="companies", city="上海", description="desc"),
            JobItem(title="测试工程师", company="携程", url="https://example.com/2", source="companies", city="北京"),
        ]

        summary = self.scheduler._build_company_quality_summary(jobs)

        self.assertEqual(summary["observed_jobs"], 2)
        self.assertEqual(summary["required_fields_present"]["title"], 2)
        self.assertEqual(summary["required_fields_present"]["url"], 2)
        self.assertEqual(summary["required_fields_present"]["city"], 2)
        self.assertEqual(summary["required_fields_present"]["description"], 1)
        self.assertEqual(summary["fully_complete_jobs"], 1)
        self.assertAlmostEqual(summary["required_field_completeness_rate"], 0.875)
        self.assertAlmostEqual(summary["fully_complete_rate"], 0.5)

    async def test_sample_company_detail_metrics(self):
        class DetailScraper:
            async def fetch_job_detail(self, url):
                if url.endswith("1"):
                    return JobItem(
                        title="后端工程师",
                        company="携程",
                        url=url,
                        source="companies",
                        description="full detail",
                    )
                return JobItem(title="空详情", company="携程", url=url, source="companies")

            async def close(self):
                return None

        class DummyConfig:
            def create_scraper(self, **kwargs):
                return DetailScraper()

        jobs = [
            JobItem(title="A", company="携程", url="https://example.com/1", source="companies"),
            JobItem(title="B", company="携程", url="https://example.com/2", source="companies"),
        ]

        metrics = await self.scheduler._sample_company_detail_metrics(DummyConfig(), jobs)

        self.assertEqual(metrics["detail_sample_size"], 2)
        self.assertEqual(metrics["detail_sample_success"], 1)
        self.assertAlmostEqual(metrics["detail_success_rate"], 0.5)

    async def test_guopin_stops_after_consecutive_duplicate_pages(self):
        self.scheduler.settings.scraper_guopin_max_pages = 50
        self.scheduler.settings.scraper_guopin_duplicate_page_stop_threshold = 3

        class DummyGuopinScraper:
            def __init__(self, proxy_url=None):
                self.pages = []

            async def fetch_job_list(self, page, page_size):
                self.pages.append(page)
                return [
                    JobItem(
                        title=f"岗位{page}",
                        company="国聘公司",
                        url=f"https://example.com/guopin/{page}",
                        source="guopin",
                    )
                ]

            async def check_existing_jobs(self, urls):
                return set(urls)

            async def close(self):
                return None

        class DummyLog:
            id = 123

        with patch("app.services.scraper.sources.guopin.GuoPinScraper", DummyGuopinScraper), patch.object(
            scheduler_module, "SessionLocal"
        ) as session_mock, patch.object(
            scheduler_module.ScrapeLogService, "create_log", return_value=DummyLog()
        ), patch.object(
            scheduler_module.ScrapeLogService, "update_log"
        ) as update_log_mock, patch.object(
            scheduler_module, "capture_system_pressure"
        ) as pressure_mock:
            session_mock.return_value.close.return_value = None
            pressure_mock.return_value = SystemPressureSnapshot(
                cpu_count=8,
                load1=0.1,
                load5=0.1,
                load15=0.1,
                cpu_1m_percent=1.0,
                cpu_5m_percent=1.0,
                memory_available_percent=80.0,
                peak_process_memory_mb=100.0,
            )

            result = await self.scheduler._run_guopin(low_load_mode=False)

        self.assertEqual(result["status"], "completed")
        self.assertEqual(result["metrics"]["pages_processed"], 3)
        self.assertEqual(result["metrics"]["stop_reason"], "consecutive_duplicate_pages")
        self.assertEqual(result["metrics"]["consecutive_duplicate_pages"], 3)
        update_log_mock.assert_called_once()


if __name__ == "__main__":
    unittest.main()

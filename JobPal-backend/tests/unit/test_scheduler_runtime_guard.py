import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import AsyncMock, patch

from app.config import Settings
from app.services.scraper_runtime import SystemPressureSnapshot
import app.services.scheduler as scheduler_module


class TestSchedulerRuntimeGuard(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.tmpdir = tempfile.TemporaryDirectory()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None
        self.settings = Settings(
            scraper_state_file=str(Path(self.tmpdir.name) / "scraper_state.json"),
            scraper_lock_file=str(Path(self.tmpdir.name) / "scraper.lock"),
            scraper_schedule_jitter_minutes=0,
            scraper_health_max_retries=1,
            scraper_health_retry_delay_minutes=1,
            scraper_budget_round_minutes=1,
            scraper_alert_webhook_url="",
        )
        self.scheduler = scheduler_module.JobScrapeScheduler(settings=self.settings)

    def tearDown(self):
        self.tmpdir.cleanup()
        scheduler_module.JobScrapeScheduler._instance = None
        scheduler_module._scheduler = None

    async def test_high_pressure_delay_then_skip(self):
        unhealthy = {
            "healthy": False,
            "reason": "cpu_5m>65.0%",
            "details": {
                "cpu_1m_percent": 120.0,
                "cpu_5m_percent": 95.0,
                "peak_process_memory_mb": 188.0,
            },
        }

        with patch.object(self.scheduler._run_lock, "acquire", return_value=True), patch.object(
            self.scheduler._run_lock, "release"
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
            skipped = await self.scheduler._run_source(
                source="companies",
                manual=False,
                retry_count=1,
            )

        self.assertEqual(delayed["status"], "delayed_due_to_system_pressure")
        self.assertEqual(skipped["status"], "skipped_due_to_system_pressure")
        schedule_retry_mock.assert_called_once()
        execute_mock.assert_not_called()

        source_state = self.scheduler._state_store.get_source_state("companies")
        self.assertEqual(source_state["skip_reasons"]["skipped_due_to_system_pressure"], 1)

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

        with patch.object(self.scheduler._run_lock, "acquire", return_value=True), patch.object(
            self.scheduler._run_lock, "release"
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


if __name__ == "__main__":
    unittest.main()

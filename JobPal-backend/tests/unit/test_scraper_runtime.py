import tempfile
import unittest
import os
from pathlib import Path
from unittest.mock import Mock, patch

from app.services.scraper_runtime import (
    ProcessRunLock,
    ScraperStateStore,
    SystemPressureSnapshot,
    evaluate_system_pressure,
)


class TestScraperRuntime(unittest.TestCase):
    def test_process_run_lock_removes_dead_pid_lock(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            lock_path = Path(tmpdir) / "scraper.lock"
            lock_path.write_text('{"pid": 999999999, "created_at": "2026-05-01T00:00:00"}', encoding="utf-8")

            lock = ProcessRunLock(str(lock_path), stale_after_seconds=60)
            self.assertTrue(lock.acquire())

            lock.release()
            self.assertFalse(lock_path.exists())

    def test_process_run_lock_keeps_active_pid_lock(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            lock_path = Path(tmpdir) / "scraper.lock"
            lock_path.write_text(str(os.getpid()), encoding="utf-8")

            lock = ProcessRunLock(str(lock_path), stale_after_seconds=3600)
            self.assertFalse(lock.acquire())
            self.assertTrue(lock_path.exists())

    def test_evaluate_system_pressure_flags_thresholds(self):
        snapshot = SystemPressureSnapshot(
            cpu_count=4,
            load1=6.0,
            load5=3.0,
            load15=2.0,
            cpu_1m_percent=150.0,
            cpu_5m_percent=75.0,
            memory_available_percent=20.0,
            peak_process_memory_mb=256.0,
        )

        result = evaluate_system_pressure(
            snapshot=snapshot,
            cpu_5m_threshold_percent=65.0,
            memory_available_threshold_percent=25.0,
            load1_per_cpu_threshold=1.2,
        )

        self.assertFalse(result.healthy)
        self.assertIn("cpu_5m>65.0%", result.details["reasons"])
        self.assertNotIn("memory_available<25.0%", result.details["reasons"])
        self.assertNotIn("load1>1.20x_cpu", result.details["reasons"])

    def test_circuit_breaker_opens_after_threshold(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "scraper_state.json"
            store = ScraperStateStore(str(state_path))
            metrics = {"peak_cpu_percent": 85.0, "peak_memory_mb": 512.0}

            store.record_anomaly(
                source="companies",
                reason="timeout_failed",
                metrics=metrics,
                threshold=3,
                break_hours=6,
                peak_cpu_alert_percent=80.0,
                alert_streak_threshold=2,
            )
            store.record_anomaly(
                source="companies",
                reason="timeout_failed",
                metrics=metrics,
                threshold=3,
                break_hours=6,
                peak_cpu_alert_percent=80.0,
                alert_streak_threshold=2,
            )
            state = store.record_anomaly(
                source="companies",
                reason="timeout_failed",
                metrics=metrics,
                threshold=3,
                break_hours=6,
                peak_cpu_alert_percent=80.0,
                alert_streak_threshold=2,
            )

            self.assertTrue(store.is_circuit_open("companies"))
            self.assertTrue(state["low_load_next"])
            self.assertEqual(state["circuit_trips"], 1)

    def test_success_clears_low_load_flag(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "scraper_state.json"
            store = ScraperStateStore(str(state_path))
            metrics = {"peak_cpu_percent": 30.0, "peak_memory_mb": 256.0}

            for _ in range(3):
                store.record_anomaly(
                    source="eleduck",
                    reason="timeout_failed",
                    metrics={"peak_cpu_percent": 85.0, "peak_memory_mb": 512.0},
                    threshold=3,
                    break_hours=6,
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=2,
                )

            state = store.load()
            state["sources"]["eleduck"]["circuit_open_until"] = None
            store.save(state)
            self.assertTrue(store.should_use_low_load("eleduck"))

            updated = store.record_success(
                source="eleduck",
                metrics=metrics,
                peak_cpu_alert_percent=80.0,
                alert_streak_threshold=2,
            )
            self.assertFalse(updated["low_load_next"])

    def test_high_cpu_alert_webhook_payload_emitted(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "scraper_state.json"
            store = ScraperStateStore(
                str(state_path),
                alert_webhook_url="https://example.com/hooks/scraper",
                memory_events_paths=[],
            )
            response = Mock()
            response.raise_for_status = Mock()

            with patch("app.services.scraper_runtime.requests.post", return_value=response) as post_mock:
                store.record_success(
                    source="guopin",
                    metrics={"peak_cpu_percent": 85.0, "peak_memory_mb": 256.0},
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=2,
                )
                store.record_success(
                    source="guopin",
                    metrics={"peak_cpu_percent": 86.0, "peak_memory_mb": 260.0},
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=2,
                )

            self.assertEqual(post_mock.call_count, 1)
            payload = post_mock.call_args.kwargs["json"]
            self.assertEqual(payload["source"], "guopin")
            self.assertEqual(payload["event"], "consecutive_high_cpu")
            self.assertIn("timestamp", payload)
            self.assertEqual(payload["metrics"]["high_cpu_streak"], 2)
            self.assertEqual(payload["metrics"]["high_cpu_threshold"], 2)
            self.assertGreater(payload["metrics"]["peak_cpu_percent"], 80.0)

    def test_alert_noop_when_webhook_not_configured(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "scraper_state.json"
            store = ScraperStateStore(str(state_path), memory_events_paths=[])

            with patch("app.services.scraper_runtime.requests.post") as post_mock:
                store.record_success(
                    source="companies",
                    metrics={"peak_cpu_percent": 90.0, "peak_memory_mb": 300.0},
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=1,
                )

            post_mock.assert_not_called()

    def test_oom_delta_detected_from_temp_memory_events_fixture(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            state_path = Path(tmpdir) / "scraper_state.json"
            memory_events_path = Path(tmpdir) / "memory.events"
            memory_events_path.write_text(
                "low 0\nhigh 0\nmax 0\noom 0\noom_kill 0\n",
                encoding="utf-8",
            )

            store = ScraperStateStore(
                str(state_path),
                alert_webhook_url="https://example.com/hooks/scraper",
                memory_events_paths=[str(memory_events_path)],
            )
            response = Mock()
            response.raise_for_status = Mock()

            with patch("app.services.scraper_runtime.requests.post", return_value=response) as post_mock:
                store.record_success(
                    source="eleduck",
                    metrics={"peak_cpu_percent": 10.0, "peak_memory_mb": 120.0},
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=2,
                )
                self.assertEqual(post_mock.call_count, 0)

                memory_events_path.write_text(
                    "low 0\nhigh 0\nmax 0\noom 2\noom_kill 1\n",
                    encoding="utf-8",
                )
                state = store.record_success(
                    source="eleduck",
                    metrics={"peak_cpu_percent": 12.0, "peak_memory_mb": 130.0},
                    peak_cpu_alert_percent=80.0,
                    alert_streak_threshold=2,
                )

            self.assertEqual(post_mock.call_count, 1)
            payload = post_mock.call_args.kwargs["json"]
            self.assertEqual(payload["event"], "oom_counter_increase")
            self.assertEqual(payload["metrics"]["oom_delta"]["oom"], 2)
            self.assertEqual(payload["metrics"]["oom_delta"]["oom_kill"], 1)
            self.assertEqual(state["last_oom_delta"]["oom"], 2)
            self.assertEqual(state["last_oom_delta"]["oom_kill"], 1)


if __name__ == "__main__":
    unittest.main()

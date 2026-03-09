import tempfile
import unittest
from pathlib import Path

from app.services.scraper_runtime import (
    ScraperStateStore,
    SystemPressureSnapshot,
    evaluate_system_pressure,
)


class TestScraperRuntime(unittest.TestCase):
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
        self.assertIn("memory_available<25.0%", result.details["reasons"])
        self.assertIn("load1>1.20x_cpu", result.details["reasons"])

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


if __name__ == "__main__":
    unittest.main()

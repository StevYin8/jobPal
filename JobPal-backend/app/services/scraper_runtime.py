"""Runtime helpers for scraper scheduling, pressure checks, and circuit breaking."""
from __future__ import annotations

import json
import os
import platform
import resource
import subprocess
from dataclasses import asdict, dataclass
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, Optional

from loguru import logger


@dataclass
class SystemPressureSnapshot:
    cpu_count: int
    load1: float
    load5: float
    load15: float
    cpu_1m_percent: float
    cpu_5m_percent: float
    memory_available_percent: Optional[float]
    peak_process_memory_mb: float


@dataclass
class HealthCheckResult:
    healthy: bool
    reason: Optional[str]
    details: Dict[str, Any]


class ProcessRunLock:
    def __init__(self, path: str):
        self.path = Path(path)
        self.fd: Optional[int] = None

    def acquire(self) -> bool:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        try:
            self.fd = os.open(str(self.path), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            os.write(self.fd, str(os.getpid()).encode("utf-8"))
            return True
        except FileExistsError:
            return False

    def release(self) -> None:
        if self.fd is not None:
            try:
                os.close(self.fd)
            except OSError:
                pass
            self.fd = None
        try:
            self.path.unlink(missing_ok=True)
        except OSError:
            logger.warning(f"Failed to remove run lock: {self.path}")


class ScraperStateStore:
    def __init__(self, path: str):
        self.path = Path(path)
        self.path.parent.mkdir(parents=True, exist_ok=True)

    def load(self) -> Dict[str, Any]:
        if not self.path.exists():
            return {"sources": {}}
        try:
            return json.loads(self.path.read_text(encoding="utf-8"))
        except Exception as exc:
            logger.warning(f"Failed to read scraper state file: {exc}")
            return {"sources": {}}

    def save(self, state: Dict[str, Any]) -> None:
        tmp_path = self.path.with_suffix(".tmp")
        tmp_path.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8")
        tmp_path.replace(self.path)

    def _ensure_source(self, source: str) -> Dict[str, Any]:
        state = self.load()
        sources = state.setdefault("sources", {})
        source_state = sources.setdefault(
            source,
            {
                "consecutive_anomalies": 0,
                "circuit_open_until": None,
                "low_load_next": False,
                "skip_reasons": {},
                "circuit_trips": 0,
                "high_cpu_streak": 0,
                "last_result": None,
                "last_metrics": {},
            },
        )
        self.save(state)
        return source_state

    def get_source_state(self, source: str) -> Dict[str, Any]:
        self._ensure_source(source)
        return self.load()["sources"][source]

    def is_circuit_open(self, source: str, now: Optional[datetime] = None) -> bool:
        source_state = self.get_source_state(source)
        open_until = _parse_datetime(source_state.get("circuit_open_until"))
        if open_until is None:
            return False
        current_time = now or datetime.now()
        return open_until > current_time

    def should_use_low_load(self, source: str) -> bool:
        source_state = self.get_source_state(source)
        return bool(source_state.get("low_load_next")) and not self.is_circuit_open(source)

    def record_success(
        self,
        source: str,
        metrics: Dict[str, Any],
        peak_cpu_alert_percent: float,
        alert_streak_threshold: int,
    ) -> Dict[str, Any]:
        state = self.load()
        source_state = state.setdefault("sources", {}).setdefault(source, {})
        peak_cpu = float(metrics.get("peak_cpu_percent") or 0.0)
        high_cpu_streak = int(source_state.get("high_cpu_streak") or 0)
        high_cpu_streak = high_cpu_streak + 1 if peak_cpu > peak_cpu_alert_percent else 0

        source_state.update(
            {
                "consecutive_anomalies": 0,
                "high_cpu_streak": high_cpu_streak,
                "last_result": "success",
                "last_metrics": metrics,
                "last_completed_at": datetime.now().isoformat(),
                "low_load_next": False,
            }
        )
        self.save(state)

        if high_cpu_streak >= alert_streak_threshold:
            logger.error(
                f"[{source}] consecutive high CPU alert: streak={high_cpu_streak}, peak_cpu={peak_cpu:.1f}%"
            )

        return source_state

    def record_anomaly(
        self,
        source: str,
        reason: str,
        metrics: Dict[str, Any],
        threshold: int,
        break_hours: int,
        peak_cpu_alert_percent: float,
        alert_streak_threshold: int,
    ) -> Dict[str, Any]:
        state = self.load()
        source_state = state.setdefault("sources", {}).setdefault(source, {})
        skip_reasons = source_state.setdefault("skip_reasons", {})
        skip_reasons[reason] = int(skip_reasons.get(reason) or 0) + 1

        anomalies = int(source_state.get("consecutive_anomalies") or 0) + 1
        peak_cpu = float(metrics.get("peak_cpu_percent") or 0.0)
        high_cpu_streak = int(source_state.get("high_cpu_streak") or 0)
        high_cpu_streak = high_cpu_streak + 1 if peak_cpu > peak_cpu_alert_percent else 0

        source_state.update(
            {
                "consecutive_anomalies": anomalies,
                "high_cpu_streak": high_cpu_streak,
                "last_result": reason,
                "last_metrics": metrics,
                "last_completed_at": datetime.now().isoformat(),
            }
        )

        if anomalies >= threshold:
            open_until = datetime.now() + timedelta(hours=break_hours)
            source_state.update(
                {
                    "consecutive_anomalies": 0,
                    "circuit_open_until": open_until.isoformat(),
                    "low_load_next": True,
                    "circuit_trips": int(source_state.get("circuit_trips") or 0) + 1,
                }
            )
            logger.error(
                f"[{source}] circuit opened until {open_until.isoformat()} after reason={reason}"
            )

        self.save(state)

        if high_cpu_streak >= alert_streak_threshold:
            logger.error(
                f"[{source}] consecutive high CPU alert: streak={high_cpu_streak}, peak_cpu={peak_cpu:.1f}%"
            )

        return source_state


def apply_process_priority(nice_value: int) -> None:
    if nice_value <= 0:
        return
    try:
        os.nice(nice_value)
        logger.info(f"Applied process nice value: +{nice_value}")
    except Exception as exc:
        logger.warning(f"Failed to apply process nice value: {exc}")


def get_process_peak_memory_mb() -> float:
    usage = resource.getrusage(resource.RUSAGE_SELF)
    rss = float(usage.ru_maxrss)
    if platform.system() == "Darwin":
        return rss / 1024 / 1024
    return rss / 1024


def capture_system_pressure() -> SystemPressureSnapshot:
    cpu_count = os.cpu_count() or 1
    try:
        load1, load5, load15 = os.getloadavg()
    except OSError:
        load1, load5, load15 = 0.0, 0.0, 0.0

    return SystemPressureSnapshot(
        cpu_count=cpu_count,
        load1=load1,
        load5=load5,
        load15=load15,
        cpu_1m_percent=(load1 / cpu_count) * 100,
        cpu_5m_percent=(load5 / cpu_count) * 100,
        memory_available_percent=get_system_available_memory_percent(),
        peak_process_memory_mb=get_process_peak_memory_mb(),
    )


def evaluate_system_pressure(
    snapshot: SystemPressureSnapshot,
    cpu_5m_threshold_percent: float,
    memory_available_threshold_percent: float,
    load1_per_cpu_threshold: float,
) -> HealthCheckResult:
    reasons = []
    if snapshot.cpu_5m_percent > cpu_5m_threshold_percent:
        reasons.append(f"cpu_5m>{cpu_5m_threshold_percent:.1f}%")

    if (
        snapshot.memory_available_percent is not None
        and snapshot.memory_available_percent < memory_available_threshold_percent
    ):
        reasons.append(f"memory_available<{memory_available_threshold_percent:.1f}%")

    if snapshot.load1 > load1_per_cpu_threshold * snapshot.cpu_count:
        reasons.append(f"load1>{load1_per_cpu_threshold:.2f}x_cpu")

    details = asdict(snapshot)
    details["reasons"] = reasons
    return HealthCheckResult(
        healthy=not reasons,
        reason=",".join(reasons) if reasons else None,
        details=details,
    )


def validate_linux_runtime_limits(
    expected_memory_max_mb: int,
    expected_cpu_quota_percent: int,
) -> Dict[str, Any]:
    status: Dict[str, Any] = {
        "platform": platform.system(),
        "memory_limit_mb": None,
        "cpu_quota_percent": None,
        "memory_ok": None,
        "cpu_ok": None,
        "errors": [],
    }

    if platform.system() != "Linux":
        logger.warning("Linux runtime limit validation skipped on non-Linux platform")
        return status

    memory_limit_mb = _detect_linux_memory_limit_mb()
    cpu_quota_percent = _detect_linux_cpu_quota_percent()

    status["memory_limit_mb"] = memory_limit_mb
    status["cpu_quota_percent"] = cpu_quota_percent
    status["memory_ok"] = memory_limit_mb is not None and memory_limit_mb <= expected_memory_max_mb
    status["cpu_ok"] = cpu_quota_percent is not None and cpu_quota_percent <= expected_cpu_quota_percent

    if not status["memory_ok"]:
        status["errors"].append(
            f"MemoryMax missing or too high: detected={memory_limit_mb}, expected<={expected_memory_max_mb}MB"
        )
    if not status["cpu_ok"]:
        status["errors"].append(
            f"CPUQuota missing or too high: detected={cpu_quota_percent}, expected<={expected_cpu_quota_percent}%"
        )

    if status["errors"]:
        for error in status["errors"]:
            logger.error(error)
    else:
        logger.info(
            f"Linux runtime limits validated: memory={memory_limit_mb}MB cpu={cpu_quota_percent}%"
        )

    return status


def get_system_available_memory_percent() -> Optional[float]:
    system = platform.system()
    if system == "Linux":
        return _linux_available_memory_percent()
    if system == "Darwin":
        return _darwin_available_memory_percent()
    return None


def _linux_available_memory_percent() -> Optional[float]:
    try:
        values: Dict[str, int] = {}
        with open("/proc/meminfo", "r", encoding="utf-8") as handle:
            for line in handle:
                key, raw_value = line.split(":", 1)
                values[key] = int(raw_value.strip().split()[0])
        total = values.get("MemTotal")
        available = values.get("MemAvailable")
        if not total or available is None:
            return None
        return (available / total) * 100
    except Exception:
        return None


def _darwin_available_memory_percent() -> Optional[float]:
    try:
        total_bytes = int(
            subprocess.check_output(["sysctl", "-n", "hw.memsize"], text=True).strip()
        )
        vm_stat_output = subprocess.check_output(["vm_stat"], text=True)

        page_size = 4096
        first_line = vm_stat_output.splitlines()[0]
        if "page size of" in first_line:
            page_size = int(first_line.split("page size of", 1)[1].split("bytes", 1)[0].strip())

        pages: Dict[str, int] = {}
        for line in vm_stat_output.splitlines()[1:]:
            if ":" not in line:
                continue
            key, value = line.split(":", 1)
            pages[key.strip()] = int(value.strip().rstrip(".").replace(".", ""))

        free_like_pages = (
            pages.get("Pages free", 0)
            + pages.get("Pages inactive", 0)
            + pages.get("Pages speculative", 0)
        )
        available_bytes = free_like_pages * page_size
        return (available_bytes / total_bytes) * 100 if total_bytes else None
    except Exception:
        return None


def _detect_linux_memory_limit_mb() -> Optional[float]:
    candidates = [
        "/sys/fs/cgroup/memory.max",
        "/sys/fs/cgroup/memory/memory.limit_in_bytes",
    ]
    raw = _read_first_existing(candidates)
    if raw is None or raw == "max":
        return None
    try:
        value = int(raw)
        if value <= 0 or value >= 1 << 60:
            return None
        return value / 1024 / 1024
    except ValueError:
        return None


def _detect_linux_cpu_quota_percent() -> Optional[float]:
    cpu_max = _read_first_existing(["/sys/fs/cgroup/cpu.max"])
    if cpu_max and cpu_max != "max":
        parts = cpu_max.split()
        if len(parts) == 2 and parts[0] != "max":
            try:
                quota = int(parts[0])
                period = int(parts[1])
                if quota > 0 and period > 0:
                    return (quota / period) * 100
            except ValueError:
                pass

    quota_raw = _read_first_existing(["/sys/fs/cgroup/cpu/cpu.cfs_quota_us"])
    period_raw = _read_first_existing(["/sys/fs/cgroup/cpu/cpu.cfs_period_us"])
    if quota_raw and period_raw:
        try:
            quota = int(quota_raw)
            period = int(period_raw)
            if quota > 0 and period > 0:
                return (quota / period) * 100
        except ValueError:
            return None
    return None


def _read_first_existing(paths: list[str]) -> Optional[str]:
    for path in paths:
        candidate = Path(path)
        if candidate.exists():
            try:
                return candidate.read_text(encoding="utf-8").strip()
            except Exception:
                continue
    return None


def _parse_datetime(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        return datetime.fromisoformat(value)
    except ValueError:
        return None

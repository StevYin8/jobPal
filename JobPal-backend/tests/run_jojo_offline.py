"""Reproducible Jojo regression suite; never uses the configured database/API."""
import os
import socket
from pathlib import Path


def main():
    os.chdir(Path(__file__).resolve().parents[1])
    os.environ["DB_URL"] = "sqlite:///:memory:"
    original_connect = socket.socket.connect

    def offline_connect(connection, address):
        if connection.family in (socket.AF_INET, socket.AF_INET6):
            raise OSError("Network disabled by Jojo offline regression runner")
        return original_connect(connection, address)

    socket.socket.connect = offline_connect
    import pytest
    suites = [
        "test_jojo_runtime.py", "test_jojo_tool_calling.py", "test_career_planning_engine.py",
        "test_jojo_agent_maturity.py", "test_personalized_career_agent.py", "test_chat_helpers.py",
        "test_resume_library_route.py", "test_rate_limiter_model_selection.py",
        "test_jojo_job_recommendation_cards.py", "test_ai_service_resume_guard.py",
    ]
    return pytest.main(["-q", "-p", "no:cacheprovider", "--tb=short", "--disable-warnings",
                        *("tests/unit/" + name for name in suites)])


if __name__ == "__main__":
    raise SystemExit(main())

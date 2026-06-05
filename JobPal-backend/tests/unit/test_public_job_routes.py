from app.api.routes.public_job import router


def test_public_job_router_excludes_scraper_and_scheduler_routes():
    paths = {route.path for route in router.routes}

    assert "/public/jobs" in paths
    assert "/public/jobs/{job_id}" in paths
    assert not any("scheduler" in path for path in paths)
    assert not any("scrape" in path for path in paths)

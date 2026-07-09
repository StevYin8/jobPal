from app.api.routes.public_job import router


def test_public_job_router_excludes_scraper_and_scheduler_routes():
    paths = {route.path for route in router.routes}

    assert "/public/jobs" in paths
    assert "/public/jobs/{job_id}" in paths
    assert not any("scheduler" in path for path in paths)
    assert not any("scrape" in path for path in paths)


def test_public_job_router_keeps_link_health_admin_routes_out():
    paths = {route.path for route in router.routes}

    assert not any("link-health" in path for path in paths)


def test_public_job_router_exposes_jobs_page_auth_compat_routes():
    paths = {route.path for route in router.routes}

    assert "/public/jobs/auth/send-code" in paths
    assert "/public/jobs/auth/login" in paths
    assert "/public/jobs/auth/phone-login" in paths
    assert "/public/jobs/auth/phone-register" in paths


def test_public_job_router_exposes_jobs_page_membership_compat_routes():
    paths = {route.path for route in router.routes}

    assert "/public/jobs/payment/user/pro-status" in paths
    assert "/public/jobs/redeem-code/redeem" in paths

from app.api.routes.admin import router as admin_router


def test_admin_router_exposes_job_link_health_routes():
    paths = {route.path for route in admin_router.routes}

    assert "/admin/jobs/link-health/stats" in paths
    assert "/admin/jobs/link-health/check" in paths
    assert "/admin/jobs/{job_id}/link-health/check" in paths

from fastapi.testclient import TestClient

from app.main import app


def test_root_homepage_serves_content_without_jobs_redirect():
    client = TestClient(app)

    response = client.get("/", follow_redirects=False)

    assert response.status_code == 200
    assert "location" not in response.headers
    assert "JobPal" in response.text


def test_root_head_check_does_not_redirect_to_jobs():
    client = TestClient(app)

    response = client.head("/", follow_redirects=False)

    assert response.status_code == 200
    assert "location" not in response.headers


def test_jobs_workspace_job_intention_editor_is_wired_to_api():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="jobIntentionForm"' in response.text
    assert 'id="saveJobIntentionButton"' in response.text
    assert 'requestProtectedJson("/auth/user/job-intention", {' in response.text
    assert 'method: "PUT"' in response.text
    assert "求职意愿编辑入口已预留" not in response.text
    assert "编辑入口已预留" not in response.text

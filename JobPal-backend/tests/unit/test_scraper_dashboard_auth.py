from types import SimpleNamespace
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.api.routes.auth import hash_password as account_hash_password
from scripts.local.scraper_dashboard import (
    app,
    _dashboard_hash_password,
    _dashboard_verify_password,
    _is_dashboard_admin_user,
)


def test_dashboard_admin_predicate_requires_allowed_phone_and_user_id():
    admin = SimpleNamespace(id=21, phone="19821191299", provider_user_id="19821191299")
    wrong_phone = SimpleNamespace(id=21, phone="13800000000", provider_user_id="13800000000")
    wrong_id = SimpleNamespace(id=22, phone="19821191299", provider_user_id="19821191299")

    assert _is_dashboard_admin_user(admin) is True
    assert _is_dashboard_admin_user(wrong_phone) is False
    assert _is_dashboard_admin_user(wrong_id) is False


def test_dashboard_password_verification_matches_normal_account_passwords():
    password = "admin-password-123"
    account_hash = account_hash_password(password)

    assert _dashboard_hash_password(password) == account_hash
    assert _dashboard_verify_password(password, account_hash) is True
    assert _dashboard_verify_password("wrong-password", account_hash) is False


def test_dashboard_page_requires_login_before_rendering_data():
    client = TestClient(app)

    response = client.get("/api/admin/scraper/dashboard/home")

    assert response.status_code == 401
    assert response.headers["content-type"].startswith("text/html")
    assert "看板登录" in response.text
    assert "仅管理员账号" in response.text


def test_dashboard_api_requires_login_before_returning_json_data():
    client = TestClient(app)

    response = client.get("/api/admin/scraper/dashboard/status")

    assert response.status_code == 401
    assert response.headers["content-type"].startswith("application/json")
    assert response.json()["error"] == "未登录"


def test_dashboard_api_rejects_logged_in_non_admin_user():
    client = TestClient(app)
    non_admin = SimpleNamespace(id=22, phone="13800000000", provider_user_id="13800000000")

    with patch("scripts.local.scraper_dashboard._load_dashboard_gate_user", return_value=non_admin):
        response = client.get("/api/admin/scraper/dashboard/status")

    assert response.status_code == 403
    assert "没有 JobPal 看板管理员权限" in response.json()["error"]


def test_dashboard_api_allows_only_configured_admin_user():
    client = TestClient(app)
    admin = SimpleNamespace(id=21, phone="19821191299", provider_user_id="19821191299")

    with patch("scripts.local.scraper_dashboard._load_dashboard_gate_user", return_value=admin), patch(
        "scripts.local.scraper_dashboard.build_dashboard_status",
        return_value={"ok": True, "source": "unit-test"},
    ):
        response = client.get("/api/admin/scraper/dashboard/status")

    assert response.status_code == 200
    assert response.json() == {"ok": True, "source": "unit-test"}


def test_dashboard_auth_endpoints_stay_reachable_but_reject_other_phones():
    client = TestClient(app)

    login_page = client.get("/api/admin/scraper/dashboard/login")
    send_code = client.post("/api/admin/scraper/dashboard/auth/send-code", json={"phone": "13800000000"})
    login = client.post(
        "/api/admin/scraper/dashboard/auth/login",
        json={"mode": "code", "phone": "13800000000", "code": "123456"},
    )

    assert login_page.status_code == 200
    assert send_code.status_code == 403
    assert login.status_code == 403
    assert "没有 JobPal 看板管理员权限" in send_code.json()["detail"]
    assert "没有 JobPal 看板管理员权限" in login.json()["detail"]


def test_dashboard_login_page_supports_password_mode():
    client = TestClient(app)

    response = client.get("/api/admin/scraper/dashboard/login")

    assert response.status_code == 200
    assert "密码登录" in response.text
    assert "验证码登录" in response.text
    assert 'let loginMode = "password";' in response.text
    assert 'id="password"' in response.text
    assert 'type="password"' in response.text
    assert '? { mode: "password", phone, password }' in response.text
    assert ': { mode: "code", phone, code };' in response.text

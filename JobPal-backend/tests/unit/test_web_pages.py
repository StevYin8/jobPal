from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app

REPO_ROOT = Path(__file__).resolve().parents[2]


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


def test_jobs_head_check_succeeds_without_redirect():
    client = TestClient(app)

    response = client.head("/jobs", follow_redirects=False)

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


def test_jobs_pro_redeem_expired_token_prompts_relogin():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'requestProtectedJson("/redeem-code/redeem", {' in response.text
    assert "登录状态已失效，请重新登录后兑换会员码。" in response.text
    assert "markAuthSessionExpired(loginMessage);" in response.text
    assert 'openLoginModal({ title: "登录后兑换会员码"' in response.text


def test_jobs_uses_single_explicit_api_backend_mode():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="apiEnvButton" type="button" title="切换本地 / 线上后端" hidden' in response.text
    assert 'window.JOBPAL_SHOW_API_SWITCHER === true || localStorage.getItem("jobpal_show_api_switcher") === "1"' in response.text
    assert 'const API_MODE_STORAGE_KEY = "jobpal_api_mode";' in response.text
    assert 'const LOCAL_API_BASE = "/api";' in response.text
    assert 'const ONLINE_API_BASE = String(window.JOBPAL_ONLINE_API_BASE || "https://jobpal.dev/api")' in response.text
    assert 'const PUBLIC_WEB_API_BASE = String(window.JOBPAL_PUBLIC_WEB_API_BASE || "/api/public/jobs")' in response.text
    assert "const authApiBases = uniqueApiBases([PUBLIC_WEB_API_BASE, selectedApiBase]);" in response.text
    assert "const protectedApiBases = uniqueApiBases([PUBLIC_WEB_API_BASE, selectedApiBase]);" in response.text
    assert "const aiApiBases = [selectedApiBase];" in response.text
    assert "http://120.55.96.42:8000/api" not in response.text


def test_jobs_auth_expiry_detection_does_not_match_generic_login_copy():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "if (status === 401 || status === 403) return true;" in response.text
    assert "if (status === 404 && /用户不存在/i.test(String(message || \"\"))) return true;" in response.text
    assert "Token已过期|无效的Token|未提供有效的认证信息|认证失败" in response.text
    assert "Token|认证|登录|用户不存在" not in response.text
    assert "isAuthSessionErrorMessage(message, error?.status)" in response.text


def test_jobs_jojo_recommendations_render_cards_inline_with_stable_numbering():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "ai-job-recommendation-list" in response.text
    assert "ai-job-recommendation-index" in response.text
    assert "ai-job-recommendation-reason" in response.text
    assert "下面每个推荐项都对应一张可操作职位卡片" in response.text
    assert "renderJojoAnswerWithInlineJobCards(content, message.structured)" in response.text
    assert "renderJojoRecommendationDetail(job)" in response.text
    assert "job.reason" in response.text
    assert "job.risk" in response.text
    assert "job.next_action" in response.text
    assert "splitJojoRecommendationText(content, jobs)" not in response.text
    assert "fallbackJojoRecommendationReason" not in response.text
    assert "startAttr = list.type === \"ol\"" in response.text


def test_jobs_jojo_ai_sidebar_loads_user_model_and_memory_signals():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'requestProtectedJson("/agent/user-model")' in response.text
    assert "function loadAiSignals(options = {})" in response.text
    assert "inferAiSignalRoles(userModel = {})" in response.text
    assert "normalizeJobIntentionDetail(state.account?.job_intention_detail || {})" in response.text
    assert "state.agent = { ...(state.agent || {}), user_model: userModel }" in response.text
    assert "state.agentMemoriesLoaded = true" in response.text
    assert 'state.aiSignalsLoading ? "同步中" : "待同步"' in response.text
    assert "loadWorkspaceData({ skipAgentWorkspace: true })" in response.text
    assert "if (!options.skipAgentWorkspace) loadAgentWorkspace();" in response.text


def test_jobs_route_not_found_copy_is_endpoint_specific():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "兑换接口暂不可用，请确认后端和 nginx 已部署最新版本" in response.text
    assert "会员状态接口暂不可用，请确认后端和 nginx 已部署最新版本" in response.text
    assert "登录接口暂不可用，请确认后端和 nginx 已部署最新版本" in response.text
    assert "登录接口暂不可用，请确认后端已部署最新版本" not in response.text


def test_public_nginx_config_exposes_web_membership_endpoints_narrowly():
    config = (REPO_ROOT / "deploy/nginx/jobpal.dev.conf.example").read_text(encoding="utf-8")

    assert "location = / {\n        proxy_pass http://127.0.0.1:8000/;" in config
    assert "location = / {\n        return 302" not in config
    assert "location = / {\n        return 301" not in config
    assert "location = /api/payment/user/pro-status" in config
    assert "location = /api/redeem-code/redeem" in config
    assert "location /api/ {\n        return 404;\n    }" in config
    assert "location ^~ /api/ {" not in config

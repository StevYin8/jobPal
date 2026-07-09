from pathlib import Path


SOURCE = Path(__file__).resolve().parents[2] / "scripts" / "local" / "scraper_dashboard.py"


def test_dashboard_home_renders_operations_overview():
    source = SOURCE.read_text(encoding="utf-8")

    assert '@app.get("/", include_in_schema=False)' in source
    assert 'return HTMLResponse(render_public_web_page("home"))' in source
    assert 'return HTMLResponse(render_public_web_page("jobs"))' in source
    assert '@app.get("/api/admin/scraper/dashboard/home", include_in_schema=False)' in source
    assert "return HTMLResponse(DASHBOARD_HOME_HTML)" in source
    assert 'DASHBOARD_HOME_HTML = r"""' in source
    assert "<title>JobPal 看板首页</title>" in source
    assert "<h1>看板首页</h1>" in source
    assert "最近爬虫运行" in source
    assert "生产健康" in source
    assert "AI 成本" in source
    assert 'fetchJson("/api/admin/scraper/dashboard/status")' in source
    assert 'fetchJson("/api/admin/scraper/dashboard/production/data")' in source
    assert 'return RedirectResponse("/", status_code=302)' not in source
    assert "RedirectResponse" not in source
    assert '@app.head("/", include_in_schema=False)' in source
    assert "return Response(status_code=200)" in source


def test_dashboard_navigation_uses_dashboard_home_and_active_crawler_title():
    source = SOURCE.read_text(encoding="utf-8")

    assert '<a class="nav" href="/api/admin/scraper/dashboard/home">首页</a>' in source
    assert '<a class="nav active" href="/api/admin/scraper/dashboard/home">首页</a>' in source
    assert '<a class="nav" href="/">首页</a>' not in source
    assert '<a class="nav active" href="/api/admin/scraper/dashboard">爬虫看板</a>' in source
    assert '<a class="nav" href="/api/admin/scraper/dashboard/rag-knowledge">RAG知识库</a>' in source
    assert '<a class="nav" href="/api/admin/scraper/dashboard/subscriptions">后台订阅</a>' in source
    assert '@app.get("/api/admin/scraper/dashboard/subscriptions", response_class=HTMLResponse, include_in_schema=False)' in source
    assert '@app.get("/api/admin/scraper/dashboard/subscriptions/members", include_in_schema=False)' in source
    assert '@app.post("/api/admin/scraper/dashboard/subscriptions/redeem-codes/generate", include_in_schema=False)' in source
    assert '@app.get("/api/admin/scraper/dashboard/subscriptions/redeem-codes", include_in_schema=False)' in source
    assert '@app.post("/api/admin/scraper/dashboard/subscriptions/redeem", include_in_schema=False)' in source
    assert '@app.post("/api/admin/scraper/dashboard/subscriptions/remove", include_in_schema=False)' in source
    assert "当前会员用户" in source
    assert 'id="memberTotal"' in source
    assert "生成会员兑换码" in source
    assert "兑换码开通" in source
    assert "移出会员" in source
    assert "活动发放 · 免费码" in source
    assert "闲鱼 · 营收码" in source
    assert "小红书 · 营收码" in source
    assert 'class="operations-layout"' in source
    assert 'class="dashboard-stack"' in source
    assert 'function loadMembers()' in source
    assert 'function generateRedeemCodes()' in source
    assert 'function redeemMembershipCode()' in source
    assert 'function removeMembership()' in source
    assert '"/api/admin/scraper/dashboard/subscriptions/members"' in source
    assert '"/api/admin/scraper/dashboard/subscriptions/redeem"' in source
    assert '"/api/admin/scraper/dashboard/subscriptions/remove"' in source
    assert '"/api/admin/scraper/dashboard/subscriptions/redeem-codes/generate"' in source
    assert '@app.get("/api/admin/scraper/dashboard/rag-knowledge", response_class=HTMLResponse, include_in_schema=False)' in source
    assert '@app.get("/api/admin/scraper/dashboard/rag/knowledge/documents", include_in_schema=False)' in source
    assert '@app.post("/api/admin/scraper/dashboard/rag/knowledge/upload", include_in_schema=False)' in source
    assert "function openDocument" in source
    assert "function saveDocument" in source
    assert "function deleteCurrentDocument" in source
    assert '<header class="topbar">' in source
    assert '<div class="topbar-inner">' in source
    assert '<div class="metric-grid">' in source
    assert "brand-kicker" not in source
    assert "header-row" not in source
    assert "hero-metrics" not in source
    assert "<title>JobPal 爬虫看板</title>" in source
    assert "<h1>爬虫看板</h1>" in source


def test_production_dashboard_surfaces_ai_token_and_cost_metrics():
    source = SOURCE.read_text(encoding="utf-8")
    start = source.index("PRODUCTION_HTML = r\"\"\"")
    end = source.index("DASHBOARD_HTML = r\"\"\"")
    production_html = source[start:end]

    assert "_dashboard_estimate_ai_cost" in source
    assert '"input_tokens_30d": 0' in source
    assert '"output_tokens_30d": 0' in source
    assert '"estimated_cost_30d": 0.0' in source
    assert '"by_model": []' in source
    assert "30天 Token" in production_html
    assert "30天预计花费" in production_html
    assert "AI 模型成本" in production_html
    assert "输入Token" in production_html
    assert "输出Token" in production_html
    assert "预计花费" in production_html


def test_dashboard_area_requires_single_admin_account():
    source = SOURCE.read_text(encoding="utf-8")

    assert 'DASHBOARD_ADMIN_USER_ID = 21' in source
    assert 'DASHBOARD_ADMIN_PHONE = "19821191299"' in source
    assert 'DASHBOARD_PROTECTED_PREFIX = "/api/admin/scraper/dashboard"' in source
    assert '@app.middleware("http")' in source
    assert "async def dashboard_admin_gate_middleware" in source
    assert "path.startswith(DASHBOARD_PROTECTED_PREFIX)" in source
    assert "path.startswith(f\"{DASHBOARD_AUTH_PREFIX}/\")" in source
    assert "_is_dashboard_admin_user(user)" in source
    assert "response.delete_cookie(\"jobpal_dashboard_token\")" in source
    assert '@app.get("/api/admin/scraper/dashboard/login", response_class=HTMLResponse, include_in_schema=False)' in source
    assert "当前账号没有 JobPal 看板管理员权限" in source
    assert "该手机号没有 JobPal 看板管理员权限" in source


def test_subscription_dashboard_surfaces_and_logs_request_failures():
    source = SOURCE.read_text(encoding="utf-8")
    start = source.index('SUBSCRIPTIONS_ADMIN_HTML = r"""')
    end = source.index('RAG_KNOWLEDGE_HTML = r"""')
    subscription_html = source[start:end]

    assert '@app.exception_handler(HTTPException)' in source
    assert '@app.exception_handler(Exception)' in source
    assert "[dashboard] unhandled request error" in source
    assert "[dashboard] grant membership failed" in source
    assert "_configure_dashboard_file_logging()" in source
    assert "网络请求失败" in subscription_html
    assert "HTTP ${res.status}" in subscription_html
    assert "服务返回非 JSON 响应" in subscription_html
    assert "function errorDetailText(value)" in subscription_html
    assert "技术细节：" in subscription_html
    assert "处理建议：" in subscription_html


def test_subscription_dashboard_uses_database_preflight_for_all_endpoints():
    source = SOURCE.read_text(encoding="utf-8")
    start = source.index('@app.get("/api/admin/scraper/dashboard/subscriptions/members", include_in_schema=False)')
    end = source.index('@app.get("/api/admin/scraper/dashboard/production/data", include_in_schema=False)')
    subscription_api_source = source[start:end]

    assert "_dashboard_open_subscription_db" in source
    assert "_dashboard_database_failure_detail" in source
    assert 'db = _dashboard_open_subscription_db("list_members")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("search_users")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("load_user")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("grant_membership")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("remove_membership")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("redeem_membership_code")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("list_redeem_codes")' in subscription_api_source
    assert 'db = _dashboard_open_subscription_db("generate_redeem_codes")' in subscription_api_source
    assert "SessionLocal()" not in subscription_api_source

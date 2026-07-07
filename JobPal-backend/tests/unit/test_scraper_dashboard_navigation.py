from pathlib import Path


SOURCE = Path(__file__).resolve().parents[2] / "scripts" / "local" / "scraper_dashboard.py"


def test_legacy_dashboard_home_redirects_to_public_root():
    source = SOURCE.read_text(encoding="utf-8")

    assert '@app.get("/api/admin/scraper/dashboard/home", include_in_schema=False)' in source
    assert 'return RedirectResponse("/", status_code=302)' in source
    assert '@app.head("/", include_in_schema=False)' in source
    assert "return Response(status_code=200)" in source


def test_dashboard_navigation_uses_public_home_and_active_crawler_title():
    source = SOURCE.read_text(encoding="utf-8")

    assert 'href="/api/admin/scraper/dashboard/home"' not in source
    assert '<a class="nav" href="/">首页</a>' in source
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


def test_subscription_dashboard_endpoints_do_not_require_login():
    source = SOURCE.read_text(encoding="utf-8")
    start = source.index('@app.get("/api/admin/scraper/dashboard/subscriptions/members", include_in_schema=False)')
    end = source.index('@app.get("/api/admin/scraper/dashboard/production/data", include_in_schema=False)')
    subscription_api_source = source[start:end]

    assert "_current_dashboard_user(request, db, required=True)" not in subscription_api_source
    assert "operator = _optional_dashboard_user(request, db)" in subscription_api_source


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

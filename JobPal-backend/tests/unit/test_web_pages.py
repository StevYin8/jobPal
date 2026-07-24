from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app
from app.schemas.career_profile import CareerProfile

REPO_ROOT = Path(__file__).resolve().parents[2]


def test_root_homepage_serves_content_without_jobs_redirect():
    client = TestClient(app)

    response = client.get("/", follow_redirects=False)

    assert response.status_code == 200
    assert "location" not in response.headers
    assert "JobPal" in response.text
    assert "<title>JobPal 首页</title>" in response.text
    assert '<a data-nav="home" class="active" href="/">首页</a>' in response.text
    assert '<a data-nav="jobs" href="/jobs">搜索</a>' in response.text
    assert '<section class="page" id="homePage">' in response.text
    assert '<section class="page" id="jobsPage" hidden>' in response.text


def test_jobs_page_serves_search_home_separately_from_web_homepage():
    client = TestClient(app)

    response = client.get("/jobs", follow_redirects=False)

    assert response.status_code == 200
    assert "<title>JobPal 搜索</title>" in response.text
    assert '<a data-nav="home" href="/">首页</a>' in response.text
    assert '<a data-nav="jobs" class="active" href="/jobs">搜索</a>' in response.text
    assert '<section class="page" id="homePage" hidden>' in response.text
    assert '<section class="page" id="jobsPage">' in response.text
    assert '<section class="page" id="jobsPage" hidden>' not in response.text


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


def test_web_assets_are_long_cached():
    client = TestClient(app)

    response = client.get("/web-assets/company-logos/cache/alibaba.webp")

    assert response.status_code == 200
    assert response.headers["cache-control"] == "public, max-age=31536000, immutable"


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


def test_jobs_resume_builder_can_save_profile_without_saving_resume():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="resumeBuilderSaveProfileButton" type="button">保存档案</button>' in response.text
    assert 'id="resumeBuilderRegenerateButton" type="button">AI优化</button>' in response.text
    assert 'id="resumeBuilderInlineSaveProfileButton" type="button">保存档案</button>' in response.text
    assert "function saveResumeBuilderProfile()" in response.text
    assert 'requestProtectedJson("/career-profile/me", {' in response.text
    assert 'requestProtectedJson("/auth/user/job-intention", {' in response.text
    assert 'requestProtectedJson("/auth/user/profile", {' in response.text
    assert 'el.resumeBuilderSaveProfileButton?.addEventListener("click", saveResumeBuilderProfile);' in response.text
    assert 'el.resumeBuilderInlineSaveProfileButton?.addEventListener("click", saveResumeBuilderProfile);' in response.text


def test_jobs_resume_builder_labels_experience_cards_with_content_names():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "data-resume-item-title" in response.text
    assert 'title: item.company || "未命名公司"' in response.text
    assert 'title: item.name || "未命名项目"' in response.text
    assert 'title: item.school || "未命名学校"' in response.text
    assert "function syncResumeBuilderItemHeading(input)" in response.text
    assert "syncResumeBuilderItemHeading(event.target);" in response.text


def test_jobs_resume_builder_persists_layout_and_custom_sections():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="resumeBuilderCustomSections"' in response.text
    assert "data-resume-builder-add-custom" in response.text
    assert "function normalizeResumeBuilderCustomSections(value = [])" in response.text
    assert "function renderResumeBuilderCustomSectionEditor(rawSection, index)" in response.text
    assert "function syncResumeBuilderCustomSectionsFromDom()" in response.text
    assert "custom_sections: customSections" in response.text
    assert "resume_builder: resumeBuilderSettings" in response.text
    assert "section_order: normalizeResumeBuilderSectionOrder(draft.sectionOrder, customSections)" in response.text
    assert "renderResumeBuilderCustomSections(state.resumeBuilderDraft.customSections);" in response.text


def test_jobs_resume_builder_has_word_export():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="resumeBuilderExportWordButton" type="button">导出 Word</button>' in response.text
    assert "function exportResumeBuilderWord()" in response.text
    assert 'new Blob([html], { type: "application/msword;charset=utf-8" })' in response.text


def test_career_profile_schema_keeps_resume_builder_state():
    profile = CareerProfile(
        real_name="张三",
        avatar_url="data:image/jpeg;base64,avatar",
        headline="Java工程师",
        custom_sections=[{
            "id": "custom-awards",
            "title": "所获荣誉",
            "content": "校级一等奖学金",
            "visible": True,
        }],
        resume_builder={
            "template": "compact",
            "visibility": {"skills": True, "projects": False},
            "section_order": ["experiences", "custom:custom-awards", "skills"],
        },
    )

    assert profile.real_name == "张三"
    assert profile.avatar_url == "data:image/jpeg;base64,avatar"
    assert profile.custom_sections[0].title == "所获荣誉"
    assert profile.resume_builder.template == "compact"
    assert profile.resume_builder.section_order == ["experiences", "custom:custom-awards", "skills"]


def test_jobs_career_profile_uses_real_name_avatar_and_score_panel():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="profileScorePanel"' in response.text
    assert 'id="profileScoreBadge"' in response.text
    assert "function calculateCareerProfileScoreBreakdown(profile = {})" in response.text
    assert "职业定位 5 分，所在地 5 分，工作年限 5 分，技能最多 20 分，教育经历 20 分，工作经历最多 30 分，项目经历最多 10 分" in response.text
    assert 'name="real_name"' in response.text
    assert "real_name: careerProfileRealName(profile)" in response.text
    assert "avatar_url: careerProfileAvatarUrl(profile)" in response.text
    assert "data-profile-avatar-input" in response.text
    assert 'id="profileAvatarCropModal"' in response.text
    assert 'id="profileAvatarCropStage"' in response.text
    assert 'id="profileAvatarCropZoom" type="range" min="1" max="3" step="0.01" value="1"' in response.text
    assert "function openProfileAvatarCropper(file, options = {})" in response.text
    assert "function buildProfileAvatarCroppedDataUrl()" in response.text
    assert "function confirmProfileAvatarCrop()" in response.text
    assert "openProfileAvatarCropper(file, { source: avatarInput.dataset.profileAvatarInput || \"profile\" })" in response.text
    assert "saveCareerProfileAvatar(file)" not in response.text
    assert "avatar_url: avatarUrl" in response.text
    assert "profileBadge.textContent = inlineEdit ? \"编辑中\" : (hasData ? \"已保存\" : \"待完善\")" in response.text


def test_jobs_resume_builder_uses_profile_real_name_and_avatar():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "const displayName = careerProfileRealName(profile);" in response.text
    assert "const avatarUrl = careerProfileAvatarUrl(profile);" in response.text
    assert "real_name: String(draft.name || \"\").trim() || currentProfile.real_name || \"\"" in response.text
    assert "avatar_url: draft.avatarRemoved ? \"\" : (draft.avatarUrl || currentProfile.avatar_url || \"\")" in response.text
    assert 'id="resumeBuilderAvatarEditor"' in response.text
    assert 'id="resumeBuilderAvatarInput" type="file" accept="image/png,image/jpeg,image/webp,image/gif" data-profile-avatar-input="resume-builder" hidden' in response.text
    assert 'id="resumeBuilderAvatarRemoveButton" type="button">移除照片</button>' in response.text
    assert "function renderResumeBuilderAvatarEditor" in response.text
    assert "function setResumeBuilderAvatarUrl" in response.text
    assert "keepResumeBuilderDraft: state.profileAvatarCrop?.source === \"resume-builder\"" in response.text
    assert "resume-preview-avatar" in response.text
    assert "width: 20mm;" in response.text
    assert "height: 28mm;" in response.text
    assert '${avatarUrl ? `<img class="resume-preview-avatar"' in response.text
    assert 'alt="${escapeAttr(draft.name || "一寸照片")}"' in response.text
    assert "draft.avatarUrl" in response.text
    assert "accountPatch.nickname" not in response.text


def test_jobs_resume_builder_has_template_sidebar_with_nine_templates():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'id="resumeTemplateSidebar"' in response.text
    assert 'id="resumeTemplateSidebarToggle"' in response.text
    assert 'id="resumeTemplateSplitter"' in response.text
    assert 'id="resumeTemplateList"' in response.text
    assert "const RESUME_BUILDER_TEMPLATES = [" in response.text
    assert "--resume-template-width: 320px;" in response.text
    assert "grid-template-columns: minmax(360px, var(--resume-editor-width)) 14px minmax(420px, 1fr) 14px var(--resume-template-width);" in response.text
    assert "grid-template-columns: repeat(auto-fit, minmax(min(190px, 100%), 1fr));" in response.text
    assert "grid-template-columns: auto minmax(0, 1fr);" in response.text
    for template_id in [
        "classic",
        "modern",
        "compact",
        "executive",
        "campus",
        "tech",
        "ruby",
        "slate",
        "timeline",
    ]:
        assert f'id: "{template_id}"' in response.text
        assert f'value="{template_id}"' in response.text
    assert 'data-resume-template="${escapeAttr(template.id)}"' in response.text
    assert "function renderResumeBuilderTemplateMini(template)" in response.text
    assert "张姗姗 Alice" in response.text
    assert "AI 产品经理" in response.text
    assert "/web-assets/resume-templates/zhang-shanshan-alice.jpeg" in response.text
    assert "resume-template-page-mini" in response.text
    assert "--resume-template-thumb-scale: 0.14" in response.text
    assert "resumeBuilderDocumentHtml(sample)" in response.text
    assert ".resume-preview-head.has-avatar { padding-right: 30mm; }" in response.text
    assert ".resume-preview-head.has-avatar + .resume-preview-section { padding-right: 30mm; }" in response.text
    assert "resume-template-sample-avatar" not in response.text
    assert "WonderCV - 高级产品经理" in response.text
    assert "语言与证书" in response.text
    assert "function selectResumeBuilderTemplate(template)" in response.text
    assert ".resume-preview-paper.timeline" in response.text


def test_jobs_career_profile_degree_display_is_localized():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "function careerProfileDegreeLabel(value = \"\")" in response.text
    assert "careerProfileDegreeLabel(item.degree)" in response.text
    assert "[\"bachelor\", \"本科\"]" in response.text
    assert "[\"master\", \"硕士\"]" in response.text


def test_jobs_career_profile_items_render_newest_first():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "function sortCareerProfileItemsByTime(items = [])" in response.text
    assert "function careerProfileItemTimeRank(item = {})" in response.text
    assert "educations: sortCareerProfileItemsByTime(profile.educations)" in response.text
    assert "experiences: sortCareerProfileItemsByTime(profile.experiences)" in response.text
    assert "projects: sortCareerProfileItemsByTime(profile.projects)" in response.text


def test_jobs_account_menu_view_profile_opens_account_settings():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'data-account-action="account">查看资料</button>' in response.text
    assert '<section class="page" id="accountPage" hidden>' in response.text
    assert 'if (window.location.hash === "#account") return "account";' in response.text
    assert 'history.pushState(null, "", "/jobs#account");\n        showPage("account");' in response.text
    assert 'requestProtectedJson("/auth/user/profile", {' in response.text
    assert 'requestProtectedJson("/auth/change-password", {' in response.text
    assert 'data-account-action="profile">查看资料</button>' not in response.text


def test_web_home_route_is_not_the_workspace_route():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'if (window.location.pathname === "/") return "home";' in response.text
    assert 'if (window.location.hash === "#workspace") return "workspace";' in response.text
    assert 'history.pushState(null, "", "/jobs");\n          showPage("jobs");' in response.text
    assert 'history.pushState(null, "", "/jobs");\n          showPage("home");' not in response.text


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


def test_jobs_initial_search_does_not_wait_for_filter_options():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert 'el.jobsList.innerHTML = \'<div class="empty">正在加载职位...</div>\';' in response.text
    assert 'const option = document.createElement("option");' in response.text
    assert "option.value = requested;" in response.text
    assert "function ensureSearchOptionsLoaded({ silent = false } = {})" in response.text
    assert "function bootstrapSearchPage()" in response.text
    assert "function scheduleSearchOptionsLoad()" in response.text
    assert "search(1).finally(scheduleSearchOptionsLoad);" in response.text
    assert "void ensureSearchOptionsLoaded({ silent: true });" in response.text
    assert 'params.set("include_total", "false");' in response.text
    assert 'if (route === "jobs") {\n        setSearchMode(isCompanySearchRoute() ? "companies" : "jobs", { syncUrl: false });\n        bootstrapSearchPage();\n      }' in response.text
    assert "loadOptions()\n      .catch((error) => setStatus(error.message, \"error\"))\n      .finally(() => {" not in response.text
    assert "const searchOptionsPromise = loadOptions()" not in response.text
    assert "const optionsPromise = ensureSearchOptionsLoaded();\n      if (state.searchMode === \"companies\")" not in response.text


def test_web_home_defers_search_page_bootstrap():
    client = TestClient(app)

    response = client.get("/")

    assert response.status_code == 200
    assert "function scheduleHomeWarmup()" in response.text
    assert 'if (route === "home") {\n        renderHomeFeatured();\n        scheduleHomeWarmup();\n      }' in response.text
    assert "getJson(`${apiBase}?days=30&page=1&page_size=6`)" in response.text


def test_web_topbar_navigation_uses_client_side_route_switching():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "function navigateWithinApp(url)" in response.text
    assert 'if (nextPath !== currentPath) history.pushState(null, "", nextPath);' in response.text
    assert 'showPage(getRoute());' in response.text
    assert 'document.querySelector(".topbar")?.addEventListener("click", (event) => {' in response.text
    assert 'const link = event.target.closest?.("a[href]");' in response.text
    assert "if (navigateWithinApp(link.href)) event.preventDefault();" in response.text


def test_jobs_logout_clears_account_scoped_local_data():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "function clearAccountLocalData({ keepAuth = false, keepJojo = false } = {})" in response.text
    assert '"jobpal_saved_jobs"' in response.text
    assert '"jobpal_tracked_jobs"' in response.text
    assert '"jobpal_tracked_interviews"' in response.text
    assert 'key.startsWith("jobpal_ai_usage_") || (!keepJojo && key.startsWith("jobpal_jojo_chat_"))' in response.text
    assert "clearAccountLocalData({ keepJojo: true });" in response.text
    assert 'renderLoggedOutWorkspace("已退出登录，本地求职记录和收藏缓存已清除。");' in response.text


def test_jobs_jojo_history_syncs_with_account_cloud_cache():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "const JOJO_CHAT_SYNC_DEBOUNCE_MS = 1200;" in response.text
    assert "function buildJojoSyncSession(session)" in response.text
    assert "function mergeJojoSyncData(syncData, options = {})" in response.text
    assert 'requestProtectedJson("/sync/upload", {' in response.text
    assert "chatSessions," in response.text
    assert "mergeJojoSyncData(syncData, { uploadAfterMerge: true });" in response.text
    assert "const jojoSnapshot = snapshotJojoChatState();" in response.text
    assert "restoreJojoChatSnapshot(jojoSnapshot);" in response.text
    assert "resetAccountScopedState({ keepJojo: true });" in response.text
    assert "chatSessions: (state.jojoSessions || []).map(buildJojoSyncSession).filter(Boolean)" in response.text


def test_jobs_jojo_history_orders_by_last_message_not_open_time():
    client = TestClient(app)

    response = client.get("/jobs")

    assert response.status_code == 200
    assert "function getJojoSessionActivityAt(session = {}, fallback = null)" in response.text
    assert "const updatedAt = getJojoSessionActivityAt({ ...session, messages }, createdAt);" in response.text
    assert "sessions.sort((a, b) => jojoSessionUpdatedMs(b) - jojoSessionUpdatedMs(a));" in response.text
    assert "formatJojoHistoryTime(getJojoSessionActivityAt(session))" in response.text
    assert "if (state.jojoMessages.length) persistJojoChatState({ sync: false });" in response.text
    assert "saveJojoChatStore({ sync: false });" in response.text

    persist_start = response.text.index("    function persistJojoChatState")
    persist_end = response.text.index("    function jojoSessionUpdatedMs", persist_start)
    persist_body = response.text[persist_start:persist_end]

    assert "const lastMessageAt = getJojoSessionActivityAt({ messages }" in persist_body
    assert "updated_at: lastMessageAt" in persist_body
    assert "updated_at: now" not in persist_body
    assert ".sort((a, b) => jojoSessionUpdatedMs(b) - jojoSessionUpdatedMs(a))" in persist_body


def test_jobs_company_logos_use_local_optimized_cache():
    client = TestClient(app)

    response = client.get("/")

    assert response.status_code == 200
    assert "/web-assets/jobpal-logo-128.webp?v=20260709" in response.text
    assert '<img src="/web-assets/jobpal-logo.png" alt="JobPal">' not in response.text
    assert 'const COMPANY_LOGO_CACHE_VERSION = "20260709";' in response.text
    assert "/web-assets/company-logos/cache/${slug}.webp?v=${COMPANY_LOGO_CACHE_VERSION}" in response.text
    assert "if (profileImageUrl) return profileImageUrl;" not in response.text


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

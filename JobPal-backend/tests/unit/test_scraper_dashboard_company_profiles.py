from unittest.mock import patch
from types import SimpleNamespace

from fastapi.testclient import TestClient

from scripts.local.scraper_dashboard import (
    CompanyProfile,
    app,
    _crawler_last_run_summary,
    _profile_description_is_rejected,
    _profile_logo_domains,
    _profile_logo_is_rejected,
    _profile_text_is_recruiting_placeholder,
    _profile_title_is_rejected,
    _is_company_profile_candidate,
    _read_json_file,
    _read_runtime_status,
    _wikipedia_query_terms,
)


def test_profile_logo_domains_excludes_shared_zhiye_ats_domain():
    companies = [
        {
            "id": "guosen_sec",
            "name": "国信证券",
            "career_url": "https://guosen.zhiye.com/jobs",
        },
        {
            "id": "qingan",
            "name": "庆安集团",
            "career_url": "https://qingan.zhiye.com/jobs",
        },
        {
            "id": "crchi",
            "name": "中国铁建重工",
            "career_url": "https://crchi.zhiye.com/jobs",
        },
    ]

    for company in companies:
        assert _profile_logo_domains(company) == []


def test_profile_logo_domains_excludes_campus_and_university_domains():
    company = {
        "id": "citic_bank",
        "name": "中信银行",
        "career_url": "https://tx.bistu.edu.cn/xsyd/cb570a9025cc48b48cf0d12e8bf71052.htm",
    }

    assert _profile_logo_domains(company) == []


def test_profile_logo_domains_keeps_company_owned_domain():
    company = {
        "id": "example",
        "name": "Example",
        "career_url": "https://careers.example.com/jobs",
    }

    assert _profile_logo_domains(company) == ["example.com"]


def test_cached_external_logo_does_not_reject_company_owned_education_name():
    profile = CompanyProfile(
        company_id="global_guild_education",
        company_name="Guild Education",
        image_url="https://img.logo.dev/guildeducation.com?token=test",
        image_source="logo_dev_domain",
        source_url="https://careers.guildeducation.com",
    )

    assert _profile_logo_is_rejected(profile) is False


def test_cached_platform_logo_is_rejected_from_feishu_jobs_page():
    profile = CompanyProfile(
        company_id="duxiaoman",
        company_name="度小满",
        title="Moka: 登录",
        image_url="https://duxiaoman.jobs.feishu.cn/favicon.ico",
        image_source="official_favicon",
        source_url="https://duxiaoman.jobs.feishu.cn/index/position/list",
    )

    assert _profile_logo_is_rejected(profile) is True
    assert _profile_title_is_rejected(profile.title, profile.company_name, profile.source_url) is True


def test_cached_baike_page_logo_is_rejected_from_text_only_source():
    profile = CompanyProfile(
        company_id="zhihu",
        company_name="知乎",
        title="知乎",
        image_url="https://bkssl.bdimg.com/static/wiki-common/widget/component/topbar/logo.png",
        image_source="official_meta_logo",
        source_url="https://baike.baidu.com/item/%E7%9F%A5%E4%B9%8E",
    )

    assert _profile_logo_is_rejected(profile) is True


def test_external_logo_is_allowed_when_profile_text_comes_from_baike():
    profile = CompanyProfile(
        company_id="zhihu",
        company_name="知乎",
        title="知乎",
        image_url="https://img.logo.dev/zhihu.com?token=test",
        image_source="logo_dev_domain",
        source_url="https://baike.baidu.com/item/%E7%9F%A5%E4%B9%8E",
    )

    assert _profile_logo_is_rejected(profile) is False


def test_platform_titles_are_rejected_across_shared_recruiting_domains():
    cases = [
        ("度小满", "Moka: 登录", "https://duxiaoman.jobs.feishu.cn/index/position/list"),
        ("三一集团", "北森招聘 - 404", "https://sany.zhiye.com/404?errorpath=%2fjobs"),
        ("知乎", "Moka | 登录", "https://app.mokahr.com/apply/zhihu/3819#/jobs"),
        ("喜茶", "职位搜索", "https://heytea.zhiye.com/jobs"),
        ("安克创新", "飞书招聘", "https://anker-in.jobs.feishu.cn/index"),
    ]

    for company_name, title, source_url in cases:
        assert _profile_title_is_rejected(title, company_name, source_url) is True


def test_platform_description_is_rejected_without_company_mention():
    assert (
        _profile_description_is_rejected(
            "Moka 招聘管理系统登录页面，请先登录后查看职位。",
            "度小满",
            "https://duxiaoman.jobs.feishu.cn/index/position/list",
        )
        is True
    )


def test_company_mentions_are_kept_on_shared_recruiting_domains():
    assert _profile_title_is_rejected("度小满招聘官网", "度小满", "https://duxiaoman.jobs.feishu.cn/index") is False
    assert (
        _profile_description_is_rejected(
            "度小满是金融科技公司，持续招聘技术、产品和运营岗位。",
            "度小满",
            "https://duxiaoman.jobs.feishu.cn/index",
        )
        is False
    )


def test_recruiting_placeholder_profile_text_is_rejected_even_on_custom_domain():
    title = "加入杭州分叉智能科技有限公司"
    description = "到杭州分叉智能科技有限公司，开启你的新工作"
    source_url = "https://join.yingdao.com/index/position/list"

    assert _profile_text_is_recruiting_placeholder(description) is True
    assert _profile_title_is_rejected(title, "影刀RPA", source_url) is True
    assert _profile_description_is_rejected(description, "影刀RPA", source_url) is True


def test_wikipedia_query_terms_include_chinese_brand_without_ascii_suffix():
    terms = _wikipedia_query_terms({"name": "影刀RPA", "name_en": "Yingdao"})

    assert terms[:2] == ["影刀RPA", "影刀"]
    assert "Yingdao" in terms


def test_same_name_wikipedia_tv_drama_is_not_company_profile_candidate():
    company = {
        "id": "igetget",
        "name": "得到",
        "name_en": "iGet",
        "career_url": "https://www.igetget.com/careers",
        "company_industry": "知识服务/互联网教育",
    }

    assert (
        _is_company_profile_candidate(
            company,
            "得到幸福吧",
            "《得到幸福吧》，日本富士电视台月九剧。2011年4月18日至6月27日播放。香取慎吾主演。",
            "https://zh.wikipedia.org/wiki/%E5%BE%97%E5%88%B0%E5%B9%B8%E7%A6%8F%E5%90%A7",
        )
        is False
    )


def test_knowledge_service_app_is_company_profile_candidate_for_short_brand():
    company = {
        "id": "igetget",
        "name": "得到",
        "name_en": "iGet",
        "career_url": "https://www.igetget.com/careers",
        "company_industry": "知识服务/互联网教育",
    }

    assert (
        _is_company_profile_candidate(
            company,
            "得到",
            "得到 App 是面向终身学习者的知识服务平台，提供课程、听书和电子书等互联网教育产品。",
            "https://baike.baidu.com/item/%E5%BE%97%E5%88%B0",
        )
        is True
    )


def test_missing_logo_is_not_marked_as_bad_logo():
    profile = CompanyProfile(
        company_id="01ai",
        company_name="零一万物",
        title="加入零一万物AGI",
        image_url=None,
        image_source=None,
        source_url="https://01ai.jobs.feishu.cn/index/",
    )

    assert _profile_logo_is_rejected(profile) is False


def test_crawler_last_run_summary_translates_skipped_mutex():
    summary = _crawler_last_run_summary(
        {
            "source": "companies_batch_a",
            "status": "skipped_due_to_mutex",
            "manual": True,
            "reason": "the same scraper source is already running",
            "finished_at": "2026-06-23T11:00:00",
            "result": {
                "status": "skipped_due_to_mutex",
                "source": "companies_batch_a",
            },
        }
    )

    assert summary["status_label"] == "未运行：已有同源任务"
    assert summary["manual"] is True
    assert "已经在运行" in summary["reason"]


def test_crawler_last_run_summary_counts_company_result():
    summary = _crawler_last_run_summary(
        {
            "status": "completed",
            "metrics": {"duration_seconds": 62.4},
            "result": {
                "status": "completed",
                "results": {
                    "alibaba": {"total_found": 10, "saved": 3},
                    "tencent": {"total_found": 4, "saved": 1},
                    "bad": {"error": "timeout_failed", "saved": 0},
                },
            },
        }
    )

    assert summary["status_label"] == "完成"
    assert summary["total_found"] == 14
    assert summary["saved_total"] == 4
    assert summary["failure_count"] == 1
    assert summary["duration_human"] == "1m 2s"


def test_run_once_returns_json_when_subprocess_start_fails():
    client = TestClient(app)
    admin_user = SimpleNamespace(id=21, phone="19821191299", provider_user_id="19821191299")

    with patch("scripts.local.scraper_dashboard._load_dashboard_gate_user", return_value=admin_user), patch(
        "scripts.local.scraper_dashboard._read_enabled_sources", return_value={"companies_batch_a"}
    ), patch(
        "scripts.local.scraper_dashboard._read_runtime_status",
        return_value={"phase": "idle", "tasks": {}},
    ), patch("scripts.local.scraper_dashboard._read_source_lock", return_value={"exists": False}), patch(
        "scripts.local.scraper_dashboard.subprocess.Popen",
        side_effect=OSError("spawn failed"),
    ):
        response = client.post(
            "/api/admin/scraper/dashboard/run-once",
            json={"source": "companies_batch_a"},
        )

    assert response.status_code == 500
    assert response.headers["content-type"].startswith("application/json")
    payload = response.json()
    assert payload["status"] == "failed"
    assert "spawn failed" in payload["error"]


def test_read_json_file_ignores_empty_path_and_directories(tmp_path):
    assert _read_json_file("") == {}
    assert _read_json_file(str(tmp_path)) == {}


def test_read_runtime_status_ignores_blank_path():
    with patch(
        "scripts.local.scraper_dashboard.settings",
        SimpleNamespace(scraper_runtime_status_file=""),
    ):
        payload = _read_runtime_status()

    assert payload["phase"] == "idle"
    assert payload["tasks"] == {}

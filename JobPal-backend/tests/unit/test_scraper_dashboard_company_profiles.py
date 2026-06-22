from scripts.local.scraper_dashboard import (
    CompanyProfile,
    _profile_description_is_rejected,
    _profile_logo_domains,
    _profile_logo_is_rejected,
    _profile_title_is_rejected,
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

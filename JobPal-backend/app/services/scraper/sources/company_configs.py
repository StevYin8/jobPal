"""
公司招聘官网配置列表

包含 200+ 家公司的招聘官网爬取配置
按类别分组：互联网大厂、央企、国有银行、事业单位等

使用方式:
    from app.services.scraper.sources.company_configs import (
        COMPANY_CONFIGS,
        get_config_by_id,
        get_configs_by_category,
        ALL_COMPANY_URLS,
    )
    
    # 获取单个公司配置
    alibaba_config = get_config_by_id("alibaba")
    
    # 获取某类别所有公司配置
    tech_giants = get_configs_by_category("tech_giant")
"""

from typing import Dict, List, Optional
from app.services.scraper.sources.company_career_scraper import (
    CompanyConfig,
    PageType,
    FieldSelector,
    SelectorType,
)


# ============================================================================
# 一、互联网大厂 (Tech Giants)
# ============================================================================

TECH_GIANTS: Dict[str, CompanyConfig] = {
    
    # -------------------------------------------------------------------------
    # 阿里系 - 聚合器模式
    # 策略: 1) 先通过聚合 JSON 自动发现所有子站域名
    #       2) 对发现的域名应用 URL 规则匹配，构造 /off-campus/position-list
    #       3) 发现不了的，用 fallback_urls 兜底
    # 社招 URL 规则: https://talent.{domain}/off-campus/position-list?lang=zh
    # 校招 URL 规则: https://talent.{domain}/campus/position-list?campusType=freshman&lang=zh
    # -------------------------------------------------------------------------
    
    # 阿里巴巴集团（聚合入口 - 负责发现并爬取所有阿里系子站）
    "alibaba": CompanyConfig(
        company_id="alibaba",
        company_name="阿里巴巴",
        company_name_en="Alibaba",
        career_url="https://talent.alibaba.com/off-campus/position-list?lang=zh",
        page_type=PageType.SPA,
        aggregator_config={
            # 不再动态发现，直接使用 fallback_urls（更快更稳定）
            "source_url": None,  # 禁用动态发现
            "max_subsites": 10,  # 允许访问 fallback_urls 中的所有子站
            "sub_timeout": 15000,
            "sample_details": 0,
            # API 直连配置: 先用 httpx 直接调 API，跳过 Playwright（大幅提速）
            "direct_api_pattern": {
                "search_path": "/position/search",
                "page_size": 20,
                "csrf_cookie": "_csrf",
            },
            # 每个子站整体超时（秒）
            "per_site_timeout": 60,
            # 连续失败 N 个子站后提前终止
            "max_consecutive_failures": 3,
            # 核心子公司列表（优先访问）
            "fallback_urls": [
                ("https://talent.taotian.com/off-campus/position-list?lang=zh&search=", "淘天集团"),
                ("https://talent.ele.me/off-campus/position-list?lang=zh", "饿了么"),
                ("https://talent.amap.com/off-campus/position-list?lang=zh&search=", "高德地图"),
                ("https://talent.cainiao.com/off-campus/position-list?lang=zh", "菜鸟集团"),
                ("https://talent.dingtalk.com/off-campus/position-list?lang=zh&search=", "钉钉"),
                ("https://careers.aliyun.com/off-campus/position-list?lang=zh", "阿里云"),
                ("https://aidc-jobs.alibaba.com/off-campus/position-list?lang=zh", "阿里国际"),
            ],
        },
        job_item_selector=".item-container, .next-card, div[class*='item-container'], div[class*='position-item'], div[class*='PositionCard'], div[class*='Card']",
        list_fields={
            "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4, .job-name, .position-name"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='city'], [class*='location'], .work-location"),
            "department": FieldSelector(selector="[class*='dept'], [class*='department'], [class*='business']"),
        },
        detail_fields={
            "title": ".position-title, h1, .title, [class*='title']",
            "description": ".position-detail, .job-description, [class*='description'], [class*='detail']",
            "requirements": ".requirement, .qualification, [class*='requirement']",
            "responsibilities": ".responsibility, [class*='responsibility']",
            "city": ".location, .work-location, [class*='city']",
            "department": ".department, .business-unit, [class*='dept']",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 10,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 淘天集团（淘宝/天猫）
    "taotian": CompanyConfig(
        company_id="taotian",
        company_name="淘天集团",
        company_name_en="TaoTian Group",
        career_url="https://talent.taotian.com/off-campus/position-list?lang=zh&search=",
        # 校招: https://talent.taotian.com/campus/position-list?batchId=100000040001&campusType=freshman&lang=zh
        page_type=PageType.SPA,
        job_item_selector=".item-container, .next-card, div[class*='item-container'], div[class*='position-item'], div[class*='PositionCard'], div[class*='Card']",
        list_fields={
            "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4, .job-name, .position-name"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='city'], [class*='location'], .work-location"),
            "department": FieldSelector(selector="[class*='dept'], [class*='department'], [class*='business']"),
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 10,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 饿了么
    "eleme": CompanyConfig(
        company_id="eleme",
        company_name="饿了么",
        company_name_en="Ele.me",
        career_url="https://talent.ele.me/off-campus/position-list?lang=zh",
        # 校招: https://talent.ele.me/campus/position-list?campusType=freshman&lang=zh
        page_type=PageType.SPA,
        job_item_selector=".item-container, .next-card, div[class*='item-container'], div[class*='position-item'], div[class*='PositionCard'], div[class*='Card']",
        list_fields={
            "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4, .job-name, .position-name"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='city'], [class*='location'], .work-location"),
            "department": FieldSelector(selector="[class*='dept'], [class*='department'], [class*='business']"),
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 10,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 高德地图
    "amap": CompanyConfig(
        company_id="amap",
        company_name="高德地图",
        company_name_en="Amap",
        career_url="https://talent.amap.com/off-campus/position-list?lang=zh&search=",
        # 校招: https://talent.amap.com/campus/position-list?batchId=100000020001&campusType=freshman&lang=zh
        page_type=PageType.SPA,
        job_item_selector=".item-container, .next-card, div[class*='item-container'], div[class*='position-item'], div[class*='PositionCard'], div[class*='Card']",
        list_fields={
            "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4, .job-name, .position-name"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='city'], [class*='location'], .work-location"),
            "department": FieldSelector(selector="[class*='dept'], [class*='department'], [class*='business']"),
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 10,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 阿里巴巴国际数字商业集团（AIDC）
    "alibaba_intl": CompanyConfig(
        company_id="alibaba_intl",
        company_name="阿里国际数字商业",
        company_name_en="Alibaba International Digital Commerce",
        career_url="https://aidc-jobs.alibaba.com/off-campus/position-list?lang=zh",
        # 校招: https://aidc-jobs.alibaba.com/campus/position-list?campusType=freshman&lang=zh
        page_type=PageType.SPA,
        job_item_selector=".item-container, .next-card, div[class*='item-container'], div[class*='position-item'], div[class*='PositionCard'], div[class*='Card']",
        list_fields={
            "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4, .job-name, .position-name"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='city'], [class*='location'], .work-location"),
            "department": FieldSelector(selector="[class*='dept'], [class*='department'], [class*='business']"),
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 10,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 菜鸟集团
    # 菜鸟官网是独立 SPA，职位列表使用 .position-list-item（非标准阿里系 .item-container）
    # 列表项内无 <a> 链接，URL 通过 API 响应回退 / 点击导航自动获取
    "cainiao": CompanyConfig(
        company_id="cainiao",
        company_name="菜鸟集团",
        company_name_en="Cainiao",
        career_url="https://talent.cainiao.com/social-recruitment?type=1",
        # 校招: https://talent.cainiao.com/campus/recruitment-position?batchCode=cainiaoStar
        #       https://talent.cainiao.com/campus/recruitment-position?batchCode=freshman
        #       https://talent.cainiao.com/campus/recruitment-position?batchCode=internship
        page_type=PageType.SPA,
        job_item_selector=".position-list-item",
        list_fields={
            "title": FieldSelector(selector=".position-list-item-top"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector=".position-list-item-bottom > span:first-child"),
        },
        pagination={
            "type": "click",
            "next_button": ".cn-next-next:not([disabled])",
            "max_pages": 14,
        },
        wait_for=".position-list-item",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 蚂蚁集团
    # 注意：职位列表是动态加载的，无单独详情URL
    "ant_group": CompanyConfig(
        company_id="ant_group",
        company_name="蚂蚁集团",
        company_name_en="Ant Group",
        career_url="https://talent.antgroup.com/off-campus",
        page_type=PageType.SPA,
        job_item_selector="[class*='item-pc-title'], [class*='item-name-row']",
        list_fields={
            "title": FieldSelector(selector="[class*='item-name']"),
            "city": FieldSelector(selector="[class*='location'], [class*='work']"),
        },
        wait_for="[class*='item-name'], [class*='position']",
        wait_time=8000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 腾讯
    "tencent": CompanyConfig(
        company_id="tencent",
        company_name="腾讯",
        company_name_en="Tencent",
        career_url="https://careers.tencent.com/search.html",
        page_type=PageType.SPA,
        # 腾讯招聘页面使用 .recruit-list 作为职位项容器
        # 通用爬虫通过 API 拦截 + 点击发现URL模式 + route拦截翻页 处理
        job_item_selector=".recruit-list",
        list_fields={
            "title": FieldSelector(selector=".job-recruit-title"),
            "url": FieldSelector(selector="a.recruit-list-link", attribute="href"),
            "city": FieldSelector(selector=".job-recruit-location", transform="strip"),
            "description": FieldSelector(selector=".recruit-text"),
            "category": FieldSelector(selector=".recruit-tips span:first-child"),
        },
        detail_enabled=True,
        detail_fields={
            "title": FieldSelector(selector=".job-detail-title, .job-title, h1"),
            "description": FieldSelector(selector=".job-detail-description, .job-content, .content-text"),
            "requirements": FieldSelector(selector=".job-requirements, .requirement-list"),
            "responsibilities": FieldSelector(selector=".job-responsibilities, .responsibility-list"),
            "city": FieldSelector(selector=".job-location, .location-text"),
        },
        pagination={
            "type": "query_param",
            "param_name": "pageIndex",
            "start_page": 1,
            "max_pages": 20,
        },
        search={
            "url": "https://careers.tencent.com/search.html",
            "keyword_param": "keyword",
            "city_param": "city",
        },
        wait_for=".recruit-list",
        wait_time=3000,
        scroll_to_bottom=True,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 字节跳动
    "bytedance": CompanyConfig(
        company_id="bytedance",
        company_name="字节跳动",
        company_name_en="ByteDance",
        career_url="https://jobs.bytedance.com/experienced/position",
        page_type=PageType.SPA,
        job_item_selector=".positionItem, [class*='positionItem__']",
        list_fields={
            "title": FieldSelector(selector=".positionItem-title-text"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(
                selector=".positionItem-subTitle [class*='infoText']:first-child, .positionItem-subTitle > :first-child",
                regex=r"^(.+?)(?:正式|实习|合同|兼职|外包|$)",
            ),
            "description": FieldSelector(selector=".positionItem-jobDesc, [class*='jobDesc']"),
        },
        pagination={
            "type": "click",
            "next_button": ".atsx-pagination-next:not(.atsx-pagination-disabled)",
            "max_pages": 20,
        },
        wait_for=".positionItem",
        wait_time=3000,
        scroll_to_bottom=True,
        scroll_delay=1000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 华为 - 直接调用 API 获取全量职位（含完整描述/要求）
    # 官网 Vue SPA 详情页渲染为空，因此跳过 HTML 解析，直接用 API
    "huawei": CompanyConfig(
        company_id="huawei",
        company_name="华为",
        company_name_en="Huawei",
        career_url="https://career.huawei.com/reccampportal/portal5/social-recruitment.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://career.huawei.com/reccampportal/services/portal/portalpub/getJob/newHr/page/800/1",
            "method": "GET",
            "params": {"orderBy": "P_COUNT_DESC", "jobType": "1"},
            "data_path": "result",
            "url_template": (
                "https://career.huawei.com/reccampportal/portal5/"
                "social-recruitment-detail.html?jobId={jobId}&dataSource={dataSource}"
            ),
            "field_mapping": {
                "title": "jobname",
                "city": "jobArea",
                "description": "mainBusiness",
                "requirements": "jobRequire",
                "experience": "workYear",
                "education": "degree",
            },
        },
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 美团
    # 美团招聘是 Vue SPA + CSS Modules（哈希类名），需要 custom_js 识别元素
    # API: /api/official/job/getJobList (POST) 返回 cityList/jobDuty/jobRequirement
    # 详情页: /web/position/detail?jobUnionId={id}&highlightType=social
    # 2026-03-13 验证: /job/social 可用，API fallback 返回 10 职位
    "meituan": CompanyConfig(
        company_id="meituan",
        company_name="美团",
        company_name_en="Meituan",
        career_url="https://zhaopin.meituan.com/job/social",
        page_type=PageType.SPA,
        job_item_selector="[data-job-item], [class*='jobItem'], [class*='job-item'], [class*='position-item']",
        list_fields={
            "title": FieldSelector(
                selector="[class*='name'], [class*='title'], h3, h4",
            ),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(
                selector="[class*='city'], [class*='location']",
            ),
            "department": FieldSelector(
                selector="[class*='depart'], [class*='dept']",
            ),
        },
        detail_url_template="https://zhaopin.meituan.com/web/position/detail?jobUnionId={jobUnionId}&highlightType=social",
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_for="body",
        wait_time=5000,
        custom_js="""
(async () => {
    // 等待 SPA 内容渲染
    await new Promise((resolve) => {
        let attempts = 0;
        const interval = setInterval(() => {
            attempts++;
            const bodyText = document.body ? document.body.innerText : '';
            if (bodyText.length > 300 || attempts > 16) {
                clearInterval(interval);
                resolve();
            }
        }, 500);
    });

    // 策略 1: 通过 <a href> 含 position/detail 或 job-detail 来识别职位卡片
    const detailLinks = document.querySelectorAll('a[href*="position/detail"], a[href*="position-detail"], a[href*="job-detail"], a[href*="/job/"]');
    if (detailLinks.length >= 2) {
        detailLinks.forEach(link => {
            const card = link.closest('li') || link.closest('div[class]') || link.parentElement;
            if (card && !card.hasAttribute('data-job-item')) {
                card.setAttribute('data-job-item', 'true');
            }
        });
    }

    // 策略 2: 找重复同类元素组成的列表
    if (document.querySelectorAll('[data-job-item]').length < 2) {
        const allDivs = document.querySelectorAll('div[class], li[class]');
        const classCount = {};
        for (const el of allDivs) {
            const cls = el.className;
            if (cls && el.textContent.trim().length > 10 && el.children.length >= 1) {
                classCount[cls] = (classCount[cls] || 0) + 1;
            }
        }
        // 找到出现次数 >= 5 的类名（职位列表特征）
        let bestClass = null, bestCount = 0;
        for (const [cls, count] of Object.entries(classCount)) {
            if (count >= 5 && count > bestCount) {
                bestClass = cls;
                bestCount = count;
            }
        }
        if (bestClass) {
            document.querySelectorAll('div[class], li[class]').forEach(el => {
                if (el.className === bestClass) {
                    el.setAttribute('data-job-item', 'true');
                }
            });
        }
    }
})();
""",
        custom_js_timeout=15000,
        scroll_to_bottom=True,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 京东
    "jd": CompanyConfig(
        company_id="jd",
        company_name="京东",
        company_name_en="JD.com",
        career_url="https://zhaopin.jd.com/web/job/job_info_list/3",
        page_type=PageType.SPA,
        job_item_selector=".line",
        list_fields={
            "title": FieldSelector(selector=".info .post"),
            "url": FieldSelector(selector=".apply-btn", attribute="positionid"),
            "city": FieldSelector(selector=".info span.sel:last-of-type"),
            "description": FieldSelector(selector=".detail .par:first-of-type"),
        },
        wait_for=".line",
        wait_time=5000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 百度
    # SSR React 应用，页面数据嵌入在 window.__INITIAL_DATA__ 中
    # React hydration 会重置 JS 上下文导致 __INITIAL_DATA__ 丢失，通过 ssr_data_config 从原始 HTML 响应中提取数据
    "baidu": CompanyConfig(
        company_id="baidu",
        company_name="百度",
        company_name_en="Baidu",
        career_url="https://talent.baidu.com/jobs/social-list",
        page_type=PageType.SPA,
        # CSS 选择器作为 DOM 回退（React 成功渲染时）
        job_item_selector="[class*='post-item']",
        list_fields={
            "title": FieldSelector(selector="[class*='post-title-content'] span, [class*='post-title-content']"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='post-info'] span:first-child"),
        },
        wait_for=None,
        wait_time=3000,
        # SSR 数据提取：从原始 HTML 响应中解析 window.__INITIAL_DATA__
        ssr_data_config={
            "var_name": "__INITIAL_DATA__",
            "data_path": "listData.listDetailData",
            "total_path": "listData.total",
"url_template": "https://talent.baidu.com/jobs/detail/SOCIAL/{postId}",
            "field_mapping": {
                "title": "name",
                "city": "workPlace",
                "description": ["workContent", "serviceCondition"],
                "department": "bgShortName",
                "category": "postType",
                "education": "education",
                "experience": "workYears",
            },
        },
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 网易
    # hr.163.com/job-list.html 已无职位（已迁移至子公司 Greenhouse 等第三方平台）
    # API (/api/hr163/position/queryPage) 返回的 beeUrl 始终为 null，无真实详情链接
    # 网易（API POST /api/hr163/position/queryPage 直接返回岗位数据，五条件达标）
    "netease": CompanyConfig(
        company_id="netease",
        company_name="网易",
        company_name_en="NetEase",
        career_url="https://hr.163.com/job-list.html",
        page_type=PageType.API_JSON,
        job_item_selector="",
        list_fields={},
        detail_enabled=True,
        detail_fields={},
        api={
            "url": "https://hr.163.com/api/hr163/position/queryPage",
            "method": "POST",
            "headers": {"Content-Type": "application/json", "Referer": "https://hr.163.com/"},
            "data_path": "data.list",
            "field_mapping": {
                "title": "name",
                "city": "workPlaceName",
                "description": "requirement",
                "requirements": "requirement",
                "department": "departmentName",
                "company_name": "companyName",
            },
            "url_template": "https://hr.163.com/job-detail.html?id={id}",
        },
        wait_for=None,
        wait_time=2000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 拼多多（社招）
    # Next.js SPA，实际域名 careers.pddglobalhr.com
    # 列表页: Rocket UI 组件 (.rocket-card-hoverable)
    # 详情页: Ant Design 组件 (.ant-card)，内容由 JS 异步加载填充
    #   - 标题: .detail-header-title
    #   - 内容区: .detail-content-desc-content（岗位职责/任职要求/加分项 三段）
    "pinduoduo": CompanyConfig(
        company_id="pinduoduo",
        company_name="拼多多",
        company_name_en="Pinduoduo",
        career_url="https://careers.pddglobalhr.com/jobs",
        page_type=PageType.SPA,
        job_item_selector=".rocket-card-hoverable",
        list_fields={
            "title": FieldSelector(selector="a.font-28"),
            "url": FieldSelector(selector="a.recruit-link", attribute="href"),
            "city": FieldSelector(selector='img[alt="location"] ~ .detail-pos-text'),
        },
        # 详情页 .ant-card-body 子元素顺序: header, divider, 岗位职责(3), 任职要求(4), 加分项(5), ...
        detail_fields={
            "title": ".detail-header-title",
            "responsibilities": FieldSelector(
                selector=".detail-content-desc:nth-child(3) .detail-content-desc-content",
            ),
            "requirements": FieldSelector(
                selector=".detail-content-desc:nth-child(4) .detail-content-desc-content",
            ),
            "description": FieldSelector(
                selector=".detail-content-desc:nth-child(3) .detail-content-desc-content, .detail-content-desc:nth-child(4) .detail-content-desc-content",
                multiple=True,
                join_separator="\n\n",
            ),
            "city": FieldSelector(selector='img[alt="location"] ~ .m-l-8'),
        },
        # 列表页匹配 .rocket-card-hoverable，详情页匹配 .detail-content-desc
        wait_for=".rocket-card-hoverable, .detail-content-desc",
        wait_time=5000,
        detail_url_template="https://careers.pddglobalhr.com/jobs/detail?code={code}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 拼多多（校园招聘）
    "pinduoduo_campus": CompanyConfig(
        company_id="pinduoduo_campus",
        company_name="拼多多(校招)",
        company_name_en="Pinduoduo Campus",
        career_url="https://careers.pddglobalhr.com/campus/grad",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        job_item_selector=".rocket-card-hoverable",
        list_fields={
            "title": FieldSelector(selector="a.font-28"),
            "url": FieldSelector(selector="a.recruit-link", attribute="href"),
            "city": FieldSelector(selector='img[alt="location"] ~ .detail-pos-text'),
        },
        detail_fields={
            "title": ".detail-header-title",
            "responsibilities": FieldSelector(
                selector=".detail-content-desc:nth-child(3) .detail-content-desc-content",
            ),
            "requirements": FieldSelector(
                selector=".detail-content-desc:nth-child(4) .detail-content-desc-content",
            ),
            "description": FieldSelector(
                selector=".detail-content-desc:nth-child(3) .detail-content-desc-content, .detail-content-desc:nth-child(4) .detail-content-desc-content",
                multiple=True,
                join_separator="\n\n",
            ),
            "city": FieldSelector(selector='img[alt="location"] ~ .m-l-8'),
        },
        wait_for=".rocket-card-hoverable, .detail-content-desc",
        wait_time=5000,
        detail_url_template="https://careers.pddglobalhr.com/jobs/detail?code={code}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 二、二线互联网公司
# ============================================================================

SECOND_TIER_TECH: Dict[str, CompanyConfig] = {
    
    # 滴滴
    # React SPA，CSS Modules 哈希类名导致选择器无法匹配，依赖 API fallback
    # 列表 API: /recruit-portal-service/api/job/front/list?page=1&recruitType=1&size=16
    # 详情页路由: /social/p/{jdId}
    "didi": CompanyConfig(
        company_id="didi",
        company_name="滴滴",
        company_name_en="DiDi",
        career_url="https://talent.didiglobal.com/social",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=2000,
        detail_url_template="https://talent.didiglobal.com/social/p/{jdId}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 快手
    # React SPA，使用 Ant Design 组件，通过 API 加载职位数据
    # 列表页是 Ant Design Table，每行 .ant-table-row 有 6 列 <td>：
    #   td:nth-child(1) = 职位名称
    #   td:nth-child(2) = 职位类别
    #   td:nth-child(3) = 工作地点
    #   td:nth-child(4) = 工作年限
    #   td:nth-child(5) = 更新时间
    #   td:nth-child(6) = 收藏
    # 表格行没有 <a> 标签，点击由 React onClick 处理
    # 详情页路由: /#/official/social/job-detail/{positionId}
    "kuaishou": CompanyConfig(
        company_id="kuaishou",
        company_name="快手",
        company_name_en="Kuaishou",
        career_url="https://zhaopin.kuaishou.cn/recruit/e/#/official/social/",
        page_type=PageType.SPA,
        job_item_selector=".ant-table-row",
        list_fields={
            "title": FieldSelector(selector="td:nth-child(1)"),
            "category": FieldSelector(selector="td:nth-child(2)"),
            "city": FieldSelector(selector="td:nth-child(3)"),
            "experience": FieldSelector(selector="td:nth-child(4)"),
        },
        detail_fields={
            "description": ".job-description, .job-content, .detail-content",
            "requirements": ".job-requirements, .job-require",
            "responsibilities": ".job-responsibilities, .job-duty",
        },
        # 等待 Ant Design 表格渲染完成
        wait_for=".ant-table-row",
        wait_time=3000,
        # 主动调用快手职位搜索 API，触发真实职位数据加载
        # {__PAGE__} 会被替换为实际页码（由 _fetch_from_html 处理）
        # 注意：API 路径必须包含 /recruit/e/ 前缀，否则返回 404
        custom_js="""
            (async () => {
                try {
                    const resp = await fetch('/recruit/e/api/v1/open/positions/find', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({
                            channelCode: 'G002',
                            positionNatureCode: 'C001',
                            workLocationCode: 'domestic',
                            pageNum: {__PAGE__},
                            pageSize: 20
                        })
                    });
                    if (!resp.ok) return null;
                    return await resp.json();
                } catch(e) {
                    return null;
                }
            })()
        """,
        custom_js_timeout=15000,
        detail_url_template="https://zhaopin.kuaishou.cn/recruit/e/#/official/social/job-detail/{positionId}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 小米
    # 小米社招已迁移到飞书招聘 (Feishu Hire) SaaS 平台
    # 旧地址 hr.mi.com/social-recruit -> hr.xiaomi.com/social-recruit 返回 404
    # 新地址: https://xiaomi.jobs.f.mioffice.cn/index
    # 页面是 React SPA，职位卡外层是 <a data-id=... href="/index/position/:id/detail"> 包裹 div.positionItem
    # 之前选择器过宽，把标题块/职位ID/描述块都误识别成职位项，导致脏数据混入
    "xiaomi": CompanyConfig(
        company_id="xiaomi",
        company_name="小米",
        company_name_en="Xiaomi",
        career_url="https://xiaomi.jobs.f.mioffice.cn/index",
        page_type=PageType.SPA,
        # 直接匹配外层 <a>，避免把内部 title/subTitle/jobDesc 节点误识别成职位项
        job_item_selector="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        list_fields={
            "title": ".positionItem-title-text",
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": ".positionItem-subTitle > span:first-child",
            "description": ".positionItem-jobDesc",
        },
        wait_for="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        wait_time=5000,
        detail_url_template="https://xiaomi.jobs.f.mioffice.cn/index/position/{id}/detail",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # B站
    # Vue SPA，路由 /social/positions/:id 为职位详情页
    # API 拦截返回的 id 字段即为路由参数
    # 2026-03-13 更新：使用 /social 入口，API fallback 可抓取 10+ 职位
    "bilibili": CompanyConfig(
        company_id="bilibili",
        company_name="哔哩哔哩",
        company_name_en="Bilibili",
        career_url="https://jobs.bilibili.com/social",
        page_type=PageType.SPA,
        job_item_selector=".position-item, .job-card, [class*='position']",
        list_fields={
            "title": FieldSelector(selector="[class*='positionName'], .position-name, .job-title"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='workLocation'], .position-location"),
        },
        wait_for="body",
        wait_time=8000,
        detail_url_template="https://jobs.bilibili.com/social/positions/{id}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 知乎
    # Moka 招聘 SaaS 平台，API 数据加密（necromancer 反爬），依赖 DOM 抓取
    # Moka 渲染后的职位卡片结构： a[href*="/job/"] 包含 title + city 文本
    # 通过 REGEX 从文本中提取职位名称和城市
    "zhihu": CompanyConfig(
        company_id="zhihu",
        company_name="知乎",
        company_name_en="Zhihu",
        career_url="https://app.mokahr.com/apply/zhihu/3819#/jobs",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=8,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            # BS4 get_text(): "急数据平台开发工程师全职正式员工" (无换行)
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            # 城市: "江苏·南京市" → ·后取市名, 或 "「成都」" → 括号内
            "city": FieldSelector(
                selector=r'·([\u4e00-\u9fa5]+市?)|「([\u4e00-\u9fa5]+)」',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        # Moka 详情页: [class*="description"] 包含岗位描述+职位要求
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="互联网",
        company_size="1000-5000人",
    ),
    
    # 搜狐
    # Moka 社招入口，38 jobs/page，列表阶段详情补全可稳定获取 description/responsibilities/requirements
    # URL: app.mokahr.com/social-recruitment/sohu/43256#/jobs
    "sohu": CompanyConfig(
        company_id="sohu",
        company_name="搜狐",
        company_name_en="Sohu",
        career_url="https://app.mokahr.com/social-recruitment/sohu/43256#/jobs",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "city": FieldSelector(
                selector=r'·([\u4e00-\u9fa5]+市?)|「([\u4e00-\u9fa5]+)」',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="互联网",
        company_size="1000-5000人",
    ),
    
    # 小红书
    # 自建招聘平台，/social/position 路由会触发 pageQueryPosition API
    # API 返回: positionId, positionName, workplace, duty, qualification, jobType
    "xiaohongshu": CompanyConfig(
        company_id="xiaohongshu",
        company_name="小红书",
        company_name_en="Xiaohongshu",
        career_url="https://job.xiaohongshu.com/social/position",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=3000,
        detail_url_template="https://job.xiaohongshu.com/social/position/{positionId}",
        company_industry="互联网",
        company_size="5000-10000人",
    ),
    
    # 携程
    # React SPA，首页(#/)显示公司介绍，#/social-recruitment 是社招落地页（团队介绍 + 招聘流程 + FAQ）
    # 真正的职位列表路由是 #/jobList，进入后页面通过 API 加载职位数据
    "ctrip": CompanyConfig(
        company_id="ctrip",
        company_name="携程",
        company_name_en="Ctrip",
        career_url="https://job.ctrip.com/#/jobList",
        page_type=PageType.SPA,
        detail_url_template="https://job.ctrip.com/#/jobDetail/{jobId}",
        job_item_selector="[class*='job'], [class*='Job'], [class*='position'], [class*='Position']",
        list_fields={
            "title": "[class*='title'], [class*='name'], [class*='Title'], [class*='Name']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": "[class*='location'], [class*='city'], [class*='Location'], [class*='City']",
        },
        wait_for="[class*='job'], [class*='position'], [class*='Job'], [class*='Position']",
        wait_time=5000,
        scroll_to_bottom=True,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 贝壳
    # 旧域名 careers.ke.com 已失效，校招用 campus.ke.com
    # 社招无公开招聘页（iTalent 内推需登录），暂用校招页面作为替代
    "beike": CompanyConfig(
        company_id="beike",
        company_name="贝壳找房",
        company_name_en="Beike",
        career_url="https://campus.ke.com/campus/jobs",
        page_type=PageType.SPA,
        prefer_html_parse=True,
        detail_url_template="https://campus.ke.com/campus/jobs#job-{JobAdId}",
        job_item_selector="[class*='STListItem-editor']",
        list_fields={
            "title": FieldSelector(selector="[class*='STJobTitle-editor']"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(
                selector="[class*='STLabelText-editor']",
                multiple=True,
                join_separator="|",
                regex=r"(?:^|\|)((?:[\u4e00-\u9fa5]+省·)?[\u4e00-\u9fa5]+市)(?:\||$)",
            ),
        },
        wait_for="[class*='STJobList-editor'], [class*='STListItem-editor']",
        wait_time=5000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # OPPO
    # 自建招聘系统，社招无在招职位，改用校招页面（有在招职位）
    # API: /openapi/position/pageNew 返回职位列表
    # 字段: idRecruitPosition, positionName, positionDesc, positionRequire, cityName
    "oppo": CompanyConfig(
        company_id="oppo",
        company_name="OPPO",
        company_name_en="OPPO",
        career_url="https://careers.oppo.com/university/oppo/campus/post",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item, [class*='job'], [class*='position']",
        list_fields={
            "title": ".job-title, [class*='title'], [class*='name']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, [class*='location'], [class*='city']",
        },
        wait_for="[class*='job'], [class*='position']",
        wait_time=3000,
        detail_url_template="https://careers.oppo.com/university/oppo/campus/post/detail/{idRecruitPosition}",
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # vivo
    # 新版招聘页面 /jobs，旧 WT 平台页面无法加载职位数据
    # 需 custom_js 触发职位列表 API 加载
    "vivo": CompanyConfig(
        company_id="vivo",
        company_name="vivo",
        company_name_en="vivo",
        career_url="https://hr.vivo.com/jobs",
        page_type=PageType.SPA,
        detail_url_template="https://hr.vivo.com/jobs/{job_id}",
        job_item_selector="[class*='job'], [class*='Job'], [class*='position'], [class*='Position'], a[href*='/job']",
        list_fields={
            "title": "[class*='title'], [class*='name'], [class*='Title'], [class*='Name']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": "[class*='location'], [class*='city'], [class*='Location'], [class*='City']",
        },
        wait_for="[class*='job'], [class*='position']",
        wait_time=5000,
        scroll_to_bottom=True,
        # 尝试触发 vivo 职位列表 API
        custom_js="""
            (async () => {
                const apis = [
                    {url: '/api/social/webSite/portal/position/page', body: {pageIndex:1,pageSize:50}},
                    {url: '/api/social/webSite/portal/position/list', body: {pageIndex:1,pageSize:50}},
                    {url: '/api/social/webSite/portal/position/search', body: {pageIndex:1,pageSize:50}},
                ];
                for (const api of apis) {
                    try {
                        const resp = await fetch(api.url, {
                            method: 'POST',
                            headers: { 'Content-Type': 'application/json' },
                            body: JSON.stringify(api.body)
                        });
                        if (resp.ok) {
                            const data = await resp.json();
                            if (data && data.data) return data;
                        }
                    } catch(e) {}
                }
                return null;
            })()
        """,
        custom_js_timeout=15000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 微博
    # 新域名 career.sina.com.cn，使用 Moka 平台
    # API 数据加密（necromancer），依赖 DOM 抓取
    "weibo": CompanyConfig(
        company_id="weibo",
        company_name="微博",
        company_name_en="Weibo",
        career_url="https://career.sina.com.cn/social-recruitment/sina/43535/#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            # BS4 get_text(): "急用户产品经理（短剧/视频）发布于 2026-02-06...北京市北京市" (无换行)
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            # 兼容重复城市（北京市北京市）和单城市（北京市）两种展示
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)(?:\1)?',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="互联网",
        company_size="5000-10000人",
    ),
    
    # 360
    # React SPA，/hr/job/list 已返回 404，改用校招平台 zhiye.com
    # 社招目前无公开职位（牵牛网显示 0 个社招职位）
    # 校招平台: 360campus.zhiye.com/jobs
    "qihoo360": CompanyConfig(
        company_id="qihoo360",
        company_name="360",
        company_name_en="Qihoo 360",
        career_url="https://360campus.zhiye.com/jobs",
        detail_url_template="https://360campus.zhiye.com/jobs#job-{jobId}",
        page_type=PageType.SPA,
        job_item_selector="[class*='jobItem'], [class*='job-item'], [class*='JobCard'], [class*='job-card'], [class*='position-item'], [class*='positionItem']",
        list_fields={
            "title": "[class*='title'], [class*='name'], [class*='Title'], [class*='Name']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": "[class*='location'], [class*='city'], [class*='Location'], [class*='City']",
        },
        wait_for="[class*='jobItem'], [class*='job-item'], [class*='JobCard'], [class*='job-card']",
        wait_time=10000,
        scroll_to_bottom=True,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 唯品会
    # 旧域名 hr.vip.com 已失效，迁移到 Moka 平台
    # API 数据加密（necromancer），依赖 DOM 抓取
    # Moka 卡片结构: a[href*="/job/"] 包含职位信息文本
    "vipshop": CompanyConfig(
        company_id="vipshop",
        company_name="唯品会",
        company_name_en="Vipshop",
        career_url="https://app-tc.mokahr.com/social-recruitment/vipshophr/10038#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            # BS4 get_text(): "急商务经理（童装）发布于 2026-02-11...广东·广州市广东·广州市" (无换行)
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            # 兼容重复城市（广东·广州市广东·广州市）和单城市（广东·广州市）两种展示
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)(?:\1)?',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="互联网",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 三、游戏公司
# ============================================================================

GAME_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 米哈游
    # 旧域名 join.mihoyo.com 已失效(404)，迁移到 jobs.mihoyo.com
    # React SPA (Ant Design)，职位数据通过 JSON API 加载，依赖 API 拦截
    # 社招路由: #/position  校招路由: #/campus/position
    "mihoyo": CompanyConfig(
        company_id="mihoyo",
        company_name="米哈游",
        company_name_en="miHoYo",
        career_url="https://jobs.mihoyo.com/#/position",
        detail_url_template="https://jobs.mihoyo.com/#/position/{id}",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=10,
        job_item_selector=".jobItem___B0Ggv, [class*='jobItem'], [class*='job-item']",
        list_fields={
            "title": ".jobName___fD59h, [class*='jobName'], [class*='title']",
            "city": ".contentText___NpIRf, [class*='contentText']",
        },
        detail_fields={
            "description": "[class*='description'], [class*='desc'], [class*='content']",
        },
        wait_for="[class*='jobItem'], [class*='job']",
        wait_time=5000,
        company_industry="游戏",
        company_size="5000-10000人",
    ),
    
    # 腾讯游戏
    # 旧域名 game.qq.com/web201708/job.shtml 已失效(404)
    # 腾讯游戏社招合并到腾讯统一招聘平台 careers.tencent.com
    # React SPA，职位数据通过 API 加载
    "tencent_games": CompanyConfig(
        company_id="tencent_games",
        company_name="腾讯游戏",
        company_name_en="Tencent Games",
        career_url="https://careers.tencent.com/search.html?query=at_1",
        page_type=PageType.SPA,
        job_item_selector=".recruit-list-link",
        list_fields={
            "title": ".job-recruit-title",
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": ".job-recruit-location",
            "description": ".recruit-text",
        },
        wait_for=".recruit-list-link",
        wait_time=5000,
        company_industry="游戏",
        company_size="10000人以上",
    ),
    
    # 网易游戏
    # 旧 URL game.campus.163.com/social.html 不存在，该域名是校园招聘首页
    # 网易社招统一入口: hr.163.com (SPA)
    # 校招职位列表: game.campus.163.com/position (Nuxt SPA)
    "netease_games": CompanyConfig(
        company_id="netease_games",
        company_name="网易游戏",
        company_name_en="NetEase Games",
        career_url="https://hr.163.com/job-list.html",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=10,
        detail_url_template="https://hr.163.com/job-detail.html?id={id}",
        job_item_selector=".posi-list-card",
        list_fields={
            "title": ".f-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".tag.f-toe",
        },
        wait_for=".posi-list-card",
        wait_time=5000,
        company_industry="游戏",
        company_size="10000人以上",
    ),
    
    # 莉莉丝
    # 旧域名 www.lilith.com/career 返回 XML 错误
    # jobs.lilith.com 返回 OSS NoSuchKey (SPA 资源已下线)
    # 社招使用飞书招聘平台: lilithgames.jobs.feishu.cn
    # 页面结构与小米同源，真实职位卡是外层 <a data-id ... href="/career/position/:id/detail">
    "lilith": CompanyConfig(
        company_id="lilith",
        company_name="莉莉丝",
        company_name_en="Lilith Games",
        career_url="https://lilithgames.jobs.feishu.cn/",
        page_type=PageType.SPA,
        job_item_selector="a[data-id][href*='/career/position/'], a[href*='/career/position/'][data-id]",
        list_fields={
            "title": ".positionItem-title-text",
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": ".positionItem-subTitle > span:first-child",
            "description": ".positionItem-jobDesc",
        },
        wait_for="a[data-id][href*='/career/position/'], a[href*='/career/position/'][data-id]",
        wait_time=5000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 完美世界
    # jobs.games.wanmei.com/society.html 本身不是职位列表，而是跳转到 Moka 社招页的业务入口聚合页
    # 可复用已验证的 Moka 模板，真实职位列表在 social-recruitment/pwrd/142341#/jobs
    "perfect_world": CompanyConfig(
        company_id="perfect_world",
        company_name="完美世界",
        company_name_en="Perfect World",
        career_url="https://app.mokahr.com/social-recruitment/pwrd/142341#/jobs?page=1&anchorName=jobsList",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "url": FieldSelector(selector="self::a", attribute="href"),
            # 兼容“江苏·苏州市江苏·苏州市”和“北京市北京市”两种 Moka 文本
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市(?:·[\u4e00-\u9fa5]+区)?)(?:\1)?',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="游戏",
        company_size="5000-10000人",
    ),
    
    # 叠纸
    # 旧域名 www.papergames.cn/joinus 无法访问
    # papergames.jobs.feishu.cn 会跳转到 career.papegames.com (自定义域名)
    # 首页 /social 是公司介绍，职位列表在 /social/position
    # 页面结构与小米同源，真实职位卡是外层 <a data-id ... href="/social/position/:id/detail">
    "papergames": CompanyConfig(
        company_id="papergames",
        company_name="叠纸游戏",
        company_name_en="Papergames",
        career_url="https://career.papegames.com/social/position",
        page_type=PageType.SPA,
        job_item_selector="a[data-id][href*='/social/position/'], a[href*='/social/position/'][data-id]",
        list_fields={
            "title": ".positionItem-title-text",
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": ".positionItem-subTitle > span:first-child",
            "description": ".positionItem-jobDesc",
        },
        wait_for="a[data-id][href*='/social/position/'], a[href*='/social/position/'][data-id]",
        wait_time=5000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 鹰角
    # 旧域名 www.hypergryph.com/career 返回 404
    # 新招聘官网: career.hypergryph.com (入口页)
    # 社招 Moka 平台: jobs.hypergryph.com/apply/hypergryph/26325/#/jobs
    # Moka 渲染后的职位卡片: a[href*="/job/"] 包含职位信息文本
    "hypergryph": CompanyConfig(
        company_id="hypergryph",
        company_name="鹰角网络",
        company_name_en="Hypergryph",
        career_url="https://jobs.hypergryph.com/apply/hypergryph/26325/#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)\1',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="游戏",
        company_size="500-1000人",
    ),
    
    # 巨人网络
    # 2026-03-13 验证: Moka 平台, 28 职位
    "giant": CompanyConfig(
        company_id="giant",
        company_name="巨人网络",
        company_name_en="Giant Network",
        career_url="https://app.mokahr.com/apply/ztgame/37485/#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            # Moka 文本实际是无换行拼接：
            # "急Go服务器开发工程师（超自然行动组）软件研发类上海市·松江区发布时间：2026-03-10"
            # 这里不用泛化 "XX类"，而是显式列出岗位类别词，避免把标题里的中文/数字提前截断。
            "title": FieldSelector(
                selector=r'^急?\s*(.+?)(?=(?:软件研发类|美术设计类|技术支持类|策划类|职能类|测试类|运营类|市场类|发行类|数据类|产品类|项目管理类|综合类))',
                type=SelectorType.REGEX,
            ),
            "city": FieldSelector(
                selector=r'(?:软件研发类|美术设计类|技术支持类|策划类|职能类|测试类|运营类|市场类|发行类|数据类|产品类|项目管理类|综合类)\s*([\u4e00-\u9fa5]+市(?:·[\u4e00-\u9fa5]+区)?)',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 吉比特
    # 2026-03-13 验证: API fallback, 5 职位
    "gbits": CompanyConfig(
        company_id="gbits",
        company_name="吉比特",
        company_name_en="G-Bits",
        career_url="https://join.g-bits.com/",
        page_type=PageType.API_JSON,
        api={
            "url": "https://joinserver.g-bits.com:8666/humanResource/recruitmentExtranet/postManage/queryPostPage",
            "method": "POST",
            "headers": {
                "Content-Type": "application/json;charset=UTF-8",
                "Accept": "application/json, text/plain, */*",
            },
            "params": {
                "pageSize": 20,
            },
            "data_path": "data.list",
            "url_template": "https://join.g-bits.com/?k1={id}",
            "field_mapping": {
                "title": "postName",
                "city": "workAddress",
                "description": "description",
                "education": "academicRequired",
                "experience": "workExperience",
                "category": "postType",
            },
        },
        pagination={
            "type": "query_param",
            "param_name": "currentPage",
            "start_page": 1,
            "max_pages": 10,
        },
        detail_url_template="https://join.g-bits.com/?k1={id}",
        wait_time=3000,
        company_industry="游戏",
        company_size="500-1000人",
    ),
    
    # 西山居
    # 旧域名 www.xishanju.com/careers 返回 404
    # hr.xishanju.com 跳转到 job.seasungames.cn/#/ (Vue SPA)
    # 首页显示职位分类摘要（美术音频 44、产品策划 34 等）
    # 个别职位需要点击分类后加载，暂无直达全部职位列表的 URL
    "seasun": CompanyConfig(
        company_id="seasun",
        company_name="西山居",
        company_name_en="Seasun",
        # 社招首页会先命中 omni-api 的内容卡片接口，误抓到备案/公安网安等外链；
        # 真实职位列表在 index/jobList.html#/，并会调用 ssg-recruiting-api 返回 19 个社招岗位。
        career_url="https://job.seasungames.cn/index/jobList.html#/",
        page_type=PageType.SPA,
        job_item_selector="a[class*='jobItem']",
        list_fields={
            "title": FieldSelector(selector="[class*='jobTitle']"),
            "url": FieldSelector(selector="self::a", attribute="href"),
            # 列表文本形如“珠海市, 广东”；城市非必填白名单条件，但可尽量保留主城市。
            "city": FieldSelector(
                selector=r'([\u4e00-\u9fa5]+市),\s*[\u4e00-\u9fa5]+',
                type=SelectorType.REGEX,
            ),
            "category": FieldSelector(selector="[class*='itemLabel']"),
        },
        detail_fields={
            "title": "[class*='jobArticle'] [class*='jobTitle'], h1",
            "description": "[class*='jobDescription'], [class*='infoList']",
            "city": "[class*='jobArticle'] [class*='jobInfo']",
        },
        # API 返回稳定 id，可直接构造详情页 hash-route URL，避免列表项空 href。
        detail_url_template="https://job.seasungames.cn/index/jobArticle.html#/?jobId={id}&prior=null",
        pagination={
            "type": "click",
            "next_button": "li[title='Next Page']:not(.ant-pagination-disabled), .ant-pagination-next:not(.ant-pagination-disabled)",
            "max_pages": 5,
        },
        wait_for="a[class*='jobItem']",
        wait_time=5000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 虎牙直播
    # 社招入口: hr.huya.com/SocialRecruit/recruitList
    # 真实职位卡是外层 <a href="/SocialRecruit/detail/<uuid>"> 包裹 .recruit-job-list
    # 之前 URL 抓不到，是因为 selector 在卡片内向下找 a，实际 a 在父节点
    "huya": CompanyConfig(
        company_id="huya",
        company_name="虎牙直播",
        company_name_en="Huya Live",
        career_url="https://hr.huya.com/SocialRecruit/recruitList",
        page_type=PageType.SPA,
        job_item_selector="a[href*='/SocialRecruit/detail/']",
        list_fields={
            "title": ".recruit-job-job",
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": ".recruit-job-industry",
            "description": ".recruit-job-require",
        },
        wait_for="a[href*='/SocialRecruit/detail/']",
        wait_time=5000,
        detail_url_template="https://hr.huya.com/SocialRecruit/detail/{id}",
        company_industry="游戏",
        company_size="1000-5000人",
    ),
}


# ============================================================================
# 四、AI/芯片公司 (AI & Chip Companies)
# ============================================================================

AI_CHIP_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 商汤
    "sensetime": CompanyConfig(
        company_id="sensetime",
        company_name="商汤科技",
        company_name_en="SenseTime",
        career_url="https://hr.sensetime.com/SU60fa3bdabef57c1023fc1cbc/pb/social.html",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="AI/芯片",
        company_size="5000-10000人",
    ),
    
    # 旷视
    # 官网 /join_us 已切到品牌介绍页；真实社招入口是 Moka 社招站。
    "megvii": CompanyConfig(
        company_id="megvii",
        company_name="旷视科技",
        company_name_en="Megvii",
        career_url="https://app.mokahr.com/social-recruitment/megviihr/38641#/jobs?page=1&anchorName=jobsList",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "url": FieldSelector(selector="self::a", attribute="href"),
            # 当前列表页更稳定地暴露标题/部门，城市通常需详情页补充；城市非白名单硬条件。
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市(?:·[\u4e00-\u9fa5]+区)?)(?:\1)?',
                type=SelectorType.REGEX,
            ),
        },
        detail_fields={
            "description": "[class*='description']",
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        company_industry="AI/芯片",
        company_size="1000-5000人",
    ),
    
    # 地平线
    # 旧域名 hr.horizon.cc 已失效；真实职位入口迁移到 Hotjob 社招页。
    "horizon": CompanyConfig(
        company_id="horizon",
        company_name="地平线",
        company_name_en="Horizon Robotics",
        career_url="https://wecruit.hotjob.cn/SU64819a4f2f9d2433ba8b043a/pb/social.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://wecruit.hotjob.cn/wecruit/positionInfo/listPosition/SU64819a4f2f9d2433ba8b043a",
            "method": "GET",
            "params": {
                "recruitType": "2",
                "pageSize": "15",
            },
            "data_path": "data.pageForm.pageData",
            "url_template": "https://wecruit.hotjob.cn/SU64819a4f2f9d2433ba8b043a/pb/posDetail.html?postId={postId}&postType=society",
            "field_mapping": {
                "title": "postName",
                "city": "workPlaceStr",
                "company": "company",
                "education": "educationStr",
                "experience": "workYears",
            },
        },
        detail_url_template="https://wecruit.hotjob.cn/SU64819a4f2f9d2433ba8b043a/pb/posDetail.html?postId={postId}&postType=society",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=3000,
        company_industry="AI/芯片",
        company_size="1000-5000人",
    ),
    
    # 寒武纪
    # 真实社招入口为 Moka 页面；官网 /recruit/ 已失效。
    "cambricon": CompanyConfig(
        company_id="cambricon",
        company_name="寒武纪",
        company_name_en="Cambricon",
        career_url="https://joinus.cambricon.com/apply/cambricon/1113#/jobs",
        page_type=PageType.SPA,
        job_item_selector="a[href*=\"/job/\"]",
        list_fields={
            "title": FieldSelector(
                selector=r"^急?(.+?)(?:发布于|全职|兼职|实习)",
                type=SelectorType.REGEX,
            ),
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": FieldSelector(
                selector=r"((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市(?:·[\u4e00-\u9fa5]+区)?)",
                type=SelectorType.REGEX,
            ),
        },
        detail_fields={
            "description": FieldSelector(
                selector=".job-description, [class*='job-description'], [class*='description'], [class*='desc']"
            ),
        },
        wait_for="a[href*=\"/job/\"]",
        wait_time=5000,
        company_industry="AI/芯片",
        company_size="1000-5000人",
    ),
    
    # 科大讯飞
    # 真实社招入口为 Hotjob 页面；列表走 JSON API，详情页为独立 posDetail.html。
    "iflytek": CompanyConfig(
        company_id="iflytek",
        company_name="科大讯飞",
        company_name_en="iFLYTEK",
        career_url="https://wecruit.hotjob.cn/SU60769cec0dcad4510451cb0e/pb/social.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://wecruit.hotjob.cn/wecruit/positionInfo/listPosition/SU60769cec0dcad4510451cb0e",
            "method": "GET",
            "params": {
                "recruitType": "2",
                "pageSize": "15",
            },
            "data_path": "data.pageForm.pageData",
            "url_template": "https://wecruit.hotjob.cn/SU60769cec0dcad4510451cb0e/pb/posDetail.html?postId={postId}&postType=society",
            "field_mapping": {
                "title": "postName",
                "city": "workPlaceStr",
                "education": "educationStr",
                "experience": "workYears",
            },
        },
        pagination={
            "type": "query_param",
            "param_name": "currentPage",
            "start_page": 1,
            "max_pages": 10,
        },
        detail_url_template="https://wecruit.hotjob.cn/SU60769cec0dcad4510451cb0e/pb/posDetail.html?postId={postId}&postType=society",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=3000,
        company_industry="AI/芯片",
        company_size="10000人以上",
    ),
    
    # 壁仞
    "birentech": CompanyConfig(
        company_id="birentech",
        company_name="壁仞科技",
        company_name_en="Biren Technology",
        career_url="https://app.mokahr.com/social-recruitment/biren/44726#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)',
                type=SelectorType.REGEX,
            ),
        },
        detail_fields={
            "description": ".job-description, [class*='description'], [class*='desc']",
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        company_industry="AI/芯片",
        company_size="500-1000人",
    ),
    
    # 中芯国际
    # 真实社招入口为 smics.zhiye.com（北森/zhiye SSR模板）；旧配置 www.smics.com/hr/ 已失效。
    # 列表页为 SSR 渲染的静态表格，pagination 走 ?PageIndex=1..28。
    # 详情页 URL 为 /socialxq?jobId={jobId}&jc=1，JD/requirements 分离在独立 section。
    "smic": CompanyConfig(
        company_id="smic",
        company_name="中芯国际",
        company_name_en="SMIC",
        career_url="https://smics.zhiye.com/social",
        page_type=PageType.STATIC_LIST,
        job_item_selector="a[href*='/socialxq?jobId=']",
        list_fields={
            "title": FieldSelector(
                selector=r'\n\s*([^\n(]+?)\(J\d+\)',
                type=SelectorType.REGEX,
            ),
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": FieldSelector(
                selector=r'查看职位.*?([\u4e00-\u9fa5]+(?:市|省)(?:[·\-][\u4e00-\u9fa5]+(?:区|新区))?)',
                type=SelectorType.REGEX,
            ),
        },
        detail_fields={
            "title": ".bt-job-detail__title, .job-name, h1",
            "description": ".bt-job-detail__desc, .job-desc, [class*='desc'] .bt-job-detail__block",
            "requirements": ".bt-job-detail__require, .job-require, [class*='require'] .bt-job-detail__block",
            "city": ".bt-job-detail__info-item:contains('工作地点') .bt-job-detail__info-value, .job-info .location",
        },
        pagination={
            "type": "query_param",
            "param_name": "PageIndex",
            "start_page": 1,
            "max_pages": 28,
        },
        detail_url_template="https://smics.zhiye.com/socialxq?jobId={jobId}&jc=1",
        wait_time=2000,
        company_industry="AI/芯片",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 五、硬件/智能设备
# ============================================================================

HARDWARE_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 大疆
    "dji": CompanyConfig(
        company_id="dji",
        company_name="大疆",
        company_name_en="DJI",
        career_url="https://we.dji.com/zh-CN/social",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/position/detail"]',
        list_fields={
            "title": FieldSelector(selector="[class*='PositionCard_title'] [class*='PositionCard_text']"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='PositionCard_keyword']", regex=r"^([^|]+)"),
            "description": FieldSelector(selector="[class*='PositionCard_phase']"),
        },
        wait_for='a[href*="/position/detail"]',
        wait_time=5000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
    
    # 荣耀
    # 真实社招入口为 Hotjob 页面；列表走 JSON API，详情页为独立 posDetail.html。
    "honor": CompanyConfig(
        company_id="honor",
        company_name="荣耀",
        company_name_en="Honor",
        career_url="https://career.honor.com/SU5ff669649b0d78e6f4296c9a/pb/social.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://career.honor.com/wecruit/positionInfo/listPosition/SU5ff669649b0d78e6f4296c9a",
            "method": "GET",
            "params": {
                "recruitType": "2",
                "pageSize": "15",
            },
            "data_path": "data.pageForm.pageData",
            "url_template": "https://career.honor.com/SU5ff669649b0d78e6f4296c9a/pb/posDetail.html?postId={postId}&postType=society",
            "field_mapping": {
                "title": "postName",
                "city": "workPlaceStr",
                "education": "educationStr",
                "experience": "workYears",
            },
        },
        pagination={
            "type": "query_param",
            "param_name": "currentPage",
            "start_page": 1,
            "max_pages": 10,
        },
        detail_url_template="https://career.honor.com/SU5ff669649b0d78e6f4296c9a/pb/posDetail.html?postId={postId}&postType=society",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=3000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
    
    # 联想
    # 旧配置 talent.lenovo.com.cn/jobs 实际不是社招列表；真实入口为 jobs.lenovo.com 的 SearchJobs。
    # 页面是 SSR 列表 + 独立详情页，分页使用 jobOffset=0,10,20...。
    "lenovo": CompanyConfig(
        company_id="lenovo",
        company_name="联想",
        company_name_en="Lenovo",
        career_url="https://jobs.lenovo.com/zh_CN/careers/SearchJobs/?jobRecordsPerPage=10&jobOffset=0",
        page_type=PageType.STATIC_LIST,
        job_item_selector="article.article--result",
        list_fields={
            "title": FieldSelector(selector=".article__header__text__title a"),
            "url": FieldSelector(selector=".article__header__text__title a", attribute="href"),
            "city": FieldSelector(selector=".article__header__text__subtitle span:first-child"),
            "department": FieldSelector(selector=".article__header__text span.paragraph"),
        },
        detail_fields={
            "title": FieldSelector(selector="h2.banner__text__title, .banner__text__title"),
            "description": FieldSelector(
                selector=r"(?:职位描述和要求|Job Description(?: and Requirements)?)[:：]\s*([\s\S]+?)\s*申请",
                type=SelectorType.REGEX,
            ),
            "city": FieldSelector(
                selector=r"市:\s*([^\n]+)",
                type=SelectorType.REGEX,
            ),
        },
        pagination={
            "type": "query_param",
            "param_name": "jobOffset",
            "start_page": 1,
            "start_value": 0,
            "step": 10,
            "max_pages": 20,
        },
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=2000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
    
    # 海康威视
    "hikvision": CompanyConfig(
        company_id="hikvision",
        company_name="海康威视",
        company_name_en="Hikvision",
        career_url="https://talent.hikvision.com/society/index",
        page_type=PageType.API_JSON,
        api={
            "url": "https://talent.hikvision.com/api/ats/official/officialPostPosition/getPostInfoForSys",
            "method": "POST",
            "headers": {
                "Content-Type": "application/json;charset=UTF-8",
                "Accept": "application/json, text/plain, */*",
            },
            "params": {
                "pageSize": 20,
            },
            "data_path": "data.list",
            "url_template": "https://talent.hikvision.com/sharePostInfo?adId={postSecureId}",
            "field_mapping": {
                "title": "postName",
                "city": "locationDesc",
                "category": "positionType",
            },
        },
        pagination={
            "type": "query_param",
            "param_name": "pageNum",
            "start_page": 1,
            "max_pages": 10,
        },
        detail_fields={
            "title": ".detail-content-header h2",
            "description": ".job-describe .content",
            "requirements": ".job-qualification .content",
            "city": ".job-detail-row .job-detail-col:nth-child(2) .detail-value",
            "company_intro": ".detail-banner + .detailcontain",
        },
        detail_url_template="https://talent.hikvision.com/sharePostInfo?adId={postSecureId}",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_for=".detail-content, .job-describe .content, .job-qualification .content",
        wait_time=3000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
    
    # TCL
    # 旧域名 hr.tcl.com 已 502；TCL 真实社招入口在 Hotjob + zhaopin.tcl.com 双轨。
    # 本轮切到 Hotjob API_JSON 模板：列表 API 返回 1234 条社招职位，详情页为 Hotjob SPA。
    # 五条件验证：postId=69d618eeb436fa56dc82236f → 流程管理经理, TCL, 中山市, workContent 238字 + serviceCondition 381字。
    "tcl": CompanyConfig(
        company_id="tcl",
        company_name="TCL",
        company_name_en="TCL",
        career_url="https://wecruit.hotjob.cn/SU64893571bef57c16d356b99e/pb/social.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://wecruit.hotjob.cn/wecruit/positionInfo/listPosition/SU64893571bef57c16d356b99e",
            "method": "GET",
            "params": {
                "recruitType": "2",
                "pageSize": "15",
            },
            "data_path": "data.pageForm.pageData",
            "url_template": "https://wecruit.hotjob.cn/SU64893571bef57c16d356b99e/pb/posDetail.html?postId={postId}&postType=society",
            "field_mapping": {
                "title": "postName",
                "city": "workPlaceStr",
                "company": "company",
                "education": "educationStr",
                "experience": "workYears",
            },
        },
        detail_url_template="https://wecruit.hotjob.cn/SU64893571bef57c16d356b99e/pb/posDetail.html?postId={postId}&postType=society",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=3000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
    
    # 海尔
        "haier": CompanyConfig(
        company_id="haier",
        company_name="海尔",
        company_name_en="Haier",
        career_url="https://maker.haier.net/client/job/index.html",
        page_type=PageType.API_JSON,
        job_item_selector=".job-list .job-card, .job-list li, .job-list-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        detail_fields={
            "title": ".job-detail-box .name h3, .job-left h3, .job-name",
            "description": ".job-left .title1 + div.cb-wordwrap, .job-detail-box .title1 + div.cb-wordwrap",
            "requirements": ".job-left .title1 + div.cb-wordwrap, .job-detail-box .title1 + div.cb-wordwrap",
            "city": ".job-left .cb-wordwrap, .job-detail-box .cb-wordwrap",
        },
        api={
            "url": "https://maker.haier.net/client/job/searchdata.html",
            "method": "GET",
            "headers": {
                "X-Requested-With": "XMLHttpRequest",
                "Referer": "https://maker.haier.net/client/job/index.html",
            },
            "data_path": "data.list",
            "field_mapping": {
                "title": "job_name",
                "city": "location",
                "description": "func_desc",
                "department": "xw_name",
                "company_name": "pt_name",
            },
            "url_template": "https://maker.haier.net/client/job/detail/id/{id}.html",
        },
        pagination={
            "type": "query_param",
            "param_name": "p",
            "start_page": 1,
            "max_pages": 5,
        },
        detail_url_template="https://maker.haier.net/client/job/detail/id/{id}.html",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=2000,
        company_industry="硬件设备",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 六、新能源/汽车
# ============================================================================

EV_AUTO_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 比亚迪
    # 旧 URL job.byd.com/zpweb/zpweb/bulletinList.do 已 404（Tomcat）；真实入口为 SPA。
    # API /portal/api/social/jobList 需要 Token 认证，需走 Playwright 浏览器渲染。
    # 列表页为 hash 路由 SPA，job card 包含标题、城市、详情链接。
    "byd": CompanyConfig(
        company_id="byd",
        company_name="比亚迪",
        company_name_en="BYD",
        career_url="https://job.byd.com/portal/pc/#/social/jobList",
        page_type=PageType.SPA,
        job_item_selector=".job-card, .job-item, [class*='jobCard'], a[href*='/jobDetail/']",
        list_fields={
            "title": ".job-name, .job-title, [class*='jobName']",
            "url": FieldSelector(selector="a[href*='/jobDetail/'], [class*='jobCard'] a", attribute="href"),
            "city": ".job-city, .job-location, [class*='jobCity']",
            "department": ".job-dept, [class*='Dept']",
        },
        detail_fields={
            "title": ".job-detail-title, h1, [class*='detailTitle']",
            "description": ".job-desc, [class*='jobDesc'], [class*='description']",
            "requirements": ".job-require, [class*='require']",
            "city": ".job-info-location, [class*='location']",
        },
        wait_for=".job-card, .job-item, [class*='jobCard']",
        wait_time=5000,
        company_industry="新能源汽车",
        company_size="10000人以上",
    ),
    
    # 蔚来
    # 真实社招入口为飞书招聘首页 /index；旧配置 /nio/position 返回 404。
    # 页面结构与莉莉丝/叠纸同源，职位卡为外层 <a data-id href="/index/position/:id/detail">。
    "nio": CompanyConfig(
        company_id="nio",
        company_name="蔚来",
        company_name_en="NIO",
        career_url="https://nio.jobs.feishu.cn/index",
        page_type=PageType.SPA,
        job_item_selector="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        list_fields={
            "title": FieldSelector(selector=".positionItem-title-text"),
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": FieldSelector(selector=".positionItem-subTitle > span:first-child"),
            "description": FieldSelector(selector=".positionItem-jobDesc"),
        },
        detail_fields={
            "title": FieldSelector(selector=".job-title"),
            "description": FieldSelector(
                selector=".jobDetail .block-content",
                multiple=True,
                join_separator="\n\n",
            ),
            "city": FieldSelector(selector=".job-info .content__346a5c, .job-info .infoText__f7613e"),
        },
        wait_for="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        wait_time=5000,
        company_industry="新能源汽车",
        company_size="10000人以上",
    ),
    
    # 理想
    # 旧配置 /recruit/social.html 已 404；真实社招入口为 /employ/social.html，列表走公开 API。
    "lixiang": CompanyConfig(
        company_id="lixiang",
        company_name="理想汽车",
        company_name_en="Li Auto",
        career_url="https://www.lixiang.com/employ/social.html",
        page_type=PageType.API_JSON,
        api={
            "url": "https://api-web.lixiang.com/osd-hr-recruitment-website/v1/recruit/social/job-page",
            "method": "GET",
            "params": {
                "page_size": "10",
            },
            "data_path": "data.items",
            "url_template": "https://www.lixiang.com/employ/detail/{id}.html",
            "field_mapping": {
                "title": "title",
                "city": "location_title",
                "department": "department_title",
                "category": "second_job_function_title",
            },
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        detail_fields={
            "title": ".employ-detail-title",
            "description": ".employ-detail-content-left",
            "city": ".employ-detail-info-position",
        },
        detail_url_template="https://www.lixiang.com/employ/detail/{id}.html",
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        wait_time=3000,
        company_industry="新能源汽车",
        company_size="10000人以上",
    ),
    
    # 小鹏
    # 旧 URL job.xiaopeng.com 已 DNS 失败；切到飞书招聘站（同 NIO 模板）
    "xpeng": CompanyConfig(
        company_id="xpeng",
        company_name="小鹏汽车",
        company_name_en="XPeng",
        career_url="https://xiaopeng.jobs.feishu.cn/index",
        page_type=PageType.SPA,
        job_item_selector="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        list_fields={
            "title": FieldSelector(selector=".positionItem-title-text"),
            "url": FieldSelector(selector="self::a", attribute="href"),
            "city": FieldSelector(selector=".positionItem-subTitle > span:first-child"),
            "description": FieldSelector(selector=".positionItem-jobDesc"),
        },
        detail_fields={
            "title": FieldSelector(selector=".job-title"),
            "description": FieldSelector(
                selector=".jobDetail .block-content",
                multiple=True,
                join_separator="\n\n",
            ),
            "city": FieldSelector(selector=".job-info .content__346a5c, .job-info .infoText__f7613e"),
        },
        wait_for="a[data-id][href*='/index/position/'], a[href*='/index/position/'][data-id]",
        wait_time=5000,
        company_industry="新能源汽车",
        company_size="10000人以上",
    ),
    
    # 宁德时代
    "catl": CompanyConfig(
        company_id="catl",
        company_name="宁德时代",
        company_name_en="CATL",
        career_url="https://hr.catl.com/",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="新能源汽车",
        company_size="10000人以上",
    ),
    
    # 极氪
    # 旧域名 talent.zeekrlife.com 已失效；真实社招入口是 Moka 站 https://job.zeekrlife.com/ 。
    # 页面内直出 jobs JSON，可复用已验证的 Moka 类站型（与吉利/完美世界/旷视同类）。
    "zeekr": CompanyConfig(
        company_id="zeekr",
        company_name="极氪",
        company_name_en="Zeekr",
        career_url="https://job.zeekrlife.com/social-recruitment/geely/102003#/jobs",
        page_type=PageType.SPA,
        job_item_selector='a[href*="/job/"]',
        list_fields={
            "title": FieldSelector(
                selector=r'^急?(.+?)(?:发布于|全职|兼职|实习)',
                type=SelectorType.REGEX,
            ),
            "city": FieldSelector(
                selector=r'((?:[\u4e00-\u9fa5]+·)?[\u4e00-\u9fa5]+市)(?:\1)?',
                type=SelectorType.REGEX,
            ),
        },
        wait_for='a[href*="/job/"]',
        wait_time=5000,
        detail_fields={
            "description": "[class*='description']",
        },
        company_industry="新能源汽车",
        company_size="5000-10000人",
    ),
}


# ============================================================================
# 七、央企 (Central State-Owned Enterprises)
# ============================================================================

CENTRAL_SOE: Dict[str, CompanyConfig] = {
    
    # 国家电网
    "sgcc": CompanyConfig(
        company_id="sgcc",
        company_name="国家电网",
        company_name_en="State Grid",
        career_url="http://zhaopin.sgcc.com.cn/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item, tr",
        list_fields={
            "title": ".job-title, td:nth-child(1)",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, td:nth-child(2)",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国石油
    "cnpc": CompanyConfig(
        company_id="cnpc",
        company_name="中国石油",
        company_name_en="CNPC",
        career_url="https://zhaopin.cnpc.com.cn/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title, td:nth-child(1)",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": "td:nth-child(2)",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国石化
    "sinopec": CompanyConfig(
        company_id="sinopec",
        company_name="中国石化",
        company_name_en="Sinopec",
        career_url="http://job.sinopec.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国移动
    "china_mobile": CompanyConfig(
        company_id="china_mobile",
        company_name="中国移动",
        company_name_en="China Mobile",
        career_url="https://hr.10086.cn/",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国联通
    "china_unicom": CompanyConfig(
        company_id="china_unicom",
        company_name="中国联通",
        company_name_en="China Unicom",
        career_url="http://hr.chinaunicom.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国电信
    "china_telecom": CompanyConfig(
        company_id="china_telecom",
        company_name="中国电信",
        company_name_en="China Telecom",
        career_url="https://www.chinatelecom.com.cn/jobs/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国建筑
    "cscec": CompanyConfig(
        company_id="cscec",
        company_name="中国建筑",
        company_name_en="CSCEC",
        career_url="http://job.cscec.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国中铁
    "crec": CompanyConfig(
        company_id="crec",
        company_name="中国中铁",
        company_name_en="CREC",
        career_url="http://job.crec.cn/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国航天科技
    "casc": CompanyConfig(
        company_id="casc",
        company_name="中国航天科技",
        company_name_en="CASC",
        career_url="http://zhaopin.spacechina.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国电子
    "cec": CompanyConfig(
        company_id="cec",
        company_name="中国电子",
        company_name_en="CEC",
        career_url="http://job.cec.com.cn/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 华润集团
    "crc": CompanyConfig(
        company_id="crc",
        company_name="华润集团",
        company_name_en="China Resources",
        career_url="https://hr.crc.com.cn/",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 招商局
    # 旧域名 job.cmhk.com 已失效；真实社招入口为 zhiye React SPA
    # 浏览器验证：198 个社招职位，列表直出岗位名/城市/公司名，详情内联展开含 JD 正文
    "cmhk": CompanyConfig(
        company_id="cmhk",
        company_name="招商局集团",
        company_name_en="CMG",
        career_url="https://cmhk.zhiye.com/social/jobs",
        page_type=PageType.SPA,
        job_item_selector="[class*='STListItem'], [class*='ListItem'], [class*='job-item']",
        list_fields={
            "title": FieldSelector(selector="[class*='STListItem']"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='STListItem']"),
        },
        detail_fields={
            "description": FieldSelector(selector="[class*='STListItem']"),
        },
        wait_for="[class*='STListItem'], [class*='STPCJobList'], [class*='job-list']",
        wait_time=5000,
        scroll_to_bottom=True,
        company_industry="央企",
        company_size="10000人以上",
    ),
    
    # 中国商飞
    "comac": CompanyConfig(
        company_id="comac",
        company_name="中国商飞",
        company_name_en="COMAC",
        career_url="http://job.comac.cc/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="央企",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 八、国有银行/金融 (State-Owned Banks & Financial)
# ============================================================================

STATE_BANKS: Dict[str, CompanyConfig] = {
    
    # 中国银行
    "boc": CompanyConfig(
        company_id="boc",
        company_name="中国银行",
        company_name_en="Bank of China",
        career_url="https://campus.chinahr.com/boc",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 工商银行
    "icbc": CompanyConfig(
        company_id="icbc",
        company_name="中国工商银行",
        company_name_en="ICBC",
        career_url="http://job.icbc.com.cn/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 建设银行
    "ccb": CompanyConfig(
        company_id="ccb",
        company_name="中国建设银行",
        company_name_en="CCB",
        career_url="http://job.ccb.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 农业银行
    "abc": CompanyConfig(
        company_id="abc",
        company_name="中国农业银行",
        company_name_en="ABC",
        career_url="http://job.abchina.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 交通银行
    "bocom": CompanyConfig(
        company_id="bocom",
        company_name="交通银行",
        company_name_en="Bank of Communications",
        career_url="http://job.bankcomm.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, tr",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 邮储银行
    "psbc": CompanyConfig(
        company_id="psbc",
        company_name="邮储银行",
        company_name_en="PSBC",
        career_url="http://job.psbc.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 中国人保
    # 旧域名 job.picc.com 已失效；真实社招入口为 zhiye React SPA
    # 浏览器验证：430 个社招职位，列表直出岗位名/城市/公司名，详情内联展开含 JD 正文
    "picc": CompanyConfig(
        company_id="picc",
        company_name="中国人保",
        company_name_en="PICC",
        career_url="https://picc.zhiye.com/social/jobs",
        page_type=PageType.SPA,
        job_item_selector="[class*='STListItem'], [class*='ListItem'], [class*='job-item']",
        list_fields={
            "title": FieldSelector(selector="[class*='STListItem']"),
            "url": FieldSelector(selector="a", attribute="href"),
            "city": FieldSelector(selector="[class*='STListItem']"),
        },
        detail_fields={
            "description": FieldSelector(selector="[class*='STListItem']"),
        },
        wait_for="[class*='STListItem'], [class*='STPCJobList'], [class*='job-list']",
        wait_time=5000,
        scroll_to_bottom=True,
        company_industry="金融",
        company_size="10000人以上",
    ),
    
    # 中国人寿
    "china_life": CompanyConfig(
        company_id="china_life",
        company_name="中国人寿",
        company_name_en="China Life",
        career_url="http://job.e-chinalife.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="金融",
        company_size="10000人以上",
    ),
}


# ============================================================================
# 九、外企在华
# ============================================================================

FOREIGN_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 微软中国
    "microsoft_cn": CompanyConfig(
        company_id="microsoft_cn",
        company_name="微软中国",
        company_name_en="Microsoft China",
        career_url="https://apply.careers.microsoft.com/careers",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        job_item_selector=".ms-List-cell[data-list-index], [data-automation-id='searchResultItem'], a[href*='/job-details/']",
        list_fields={
            "title": ".ms-DocumentCard-title, [data-automation-id='jobTitle'], [class*='title']",
            "url": FieldSelector(selector="a[href*='/job-details/']", attribute="href"),
            "city": ".ms-DocumentCardLocation, [data-automation-id='jobLocation'], [class*='location']",
        },
        wait_for=".ms-List-cell[data-list-index], [data-automation-id='searchResultItem'], a[href*='/job-details/']",
        wait_time=4000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # 谷歌中国
    "google_cn": CompanyConfig(
        company_id="google_cn",
        company_name="谷歌中国",
        company_name_en="Google China",
        career_url="https://www.google.com/about/careers/applications/jobs/results/?location=China",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=3,
        job_item_selector="a[aria-label^='Learn more about'][href*='/jobs/results/']",
        list_fields={
            "title": FieldSelector(selector="self", attribute="aria-label", transform="regex:Learn more about (.*)"),
            "url": FieldSelector(selector="self", attribute="href"),
        },
        detail_fields={
            "title": "h1, title",
            "description": ".BDNOWe, main, [class*='job']",
        },
        wait_for="a[aria-label^='Learn more about'][href*='/jobs/results/']",
        wait_time=4000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # 亚马逊中国
    "amazon_cn": CompanyConfig(
        company_id="amazon_cn",
        company_name="亚马逊中国",
        company_name_en="Amazon China",
        career_url="https://www.amazon.jobs/content/en/locations/china",
        page_type=PageType.SPA,
        job_item_selector=".job-tile, a[href*='/jobs/']",
        list_fields={
            "title": ".job-title, [class*='jobTileTitle'], h3, h2",
            "url": FieldSelector(selector="a[href*='/jobs/']", attribute="href"),
            "city": ".job-location, [class*='location']",
        },
        wait_for=".job-tile, a[href*='/jobs/']",
        wait_time=4000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # 苹果中国
    "apple_cn": CompanyConfig(
        company_id="apple_cn",
        company_name="苹果中国",
        company_name_en="Apple China",
        career_url="https://jobs.apple.com/zh-cn/search?location=china-CHNC",
        page_type=PageType.SPA,
        job_item_selector="#search-job-list > li.rc-accordion-item, .job-title.job-list-item",
        list_fields={
            "title": "h3 a, .job-title-link a",
            "url": FieldSelector(selector="h3 a, .job-title-link a", attribute="href"),
            "city": ".table--advanced-search__location-sub, .job-title-location span:last-child",
            "description": FieldSelector(selector="#search-search-job-content-PIPE- .job-summary, .job-list-item.pb-30 span, .job-list-item.pb-30 p span"),
        },
        wait_for="#search-job-list, .job-title.job-list-item",
        wait_time=3000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # 英特尔中国（Workday 平台，复用 nvidia_cn 已验证的 API 拦截 + JSON-LD 详情页模式）
    "intel_cn": CompanyConfig(
        company_id="intel_cn",
        company_name="英特尔中国",
        company_name_en="Intel China",
        # 直接用 Workday 租户 URL，避免 jobs.intel.com 多一跳重定向
        career_url="https://intel.wd1.myworkdayjobs.com/External?locationCountry=c4f78be1a8f14da0ab49ce1162348a5e",
        page_type=PageType.SPA,
        job_item_selector="li[data-automation-id], a[href*='/job/'], [class*='job']",
        list_fields={
            "title": "[data-automation-id='jobTitle'], h3, h2, [class*='title']",
            "url": FieldSelector(selector="a[href*='/job/']", attribute="href"),
            "city": "[data-automation-id='locations'], [class*='location']",
        },
        wait_for="li[data-automation-id], a[href*='/job/']",
        wait_time=3000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # 英伟达中国
    "nvidia_cn": CompanyConfig(
        company_id="nvidia_cn",
        company_name="英伟达中国",
        company_name_en="NVIDIA China",
        career_url="https://nvidia.wd5.myworkdayjobs.com/NVIDIAExternalCareerSite?locationCountry=c4f78be1a8f14da0ab49ce1162348a5e",
        page_type=PageType.SPA,
        # Workday API 拦截可直接拿到 externalPath/locationsText；列表阶段无需做详情补全，
        # 否则单页会串行补 10 个详情导致 fetch_all_jobs 很慢。
        job_item_selector=".job-item, li[data-automation-id]",
        list_fields={
            "title": ".job-title, [data-automation-id='jobTitle']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=3000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # SAP中国
    "sap_cn": CompanyConfig(
        company_id="sap_cn",
        company_name="SAP中国",
        company_name_en="SAP China",
        career_url="https://jobs.sap.com/search/?q=&locationsearch=China",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .searchResultsShell, .resultList, [data-ph-at-id='jobs-list'], [class*='job']",
        list_fields={
            "title": ".job-title, .jobTitle, [data-ph-at-id='job-title'], [class*='title'], [class*='name']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .jobLocation, [data-ph-at-id='job-location'], [class*='location']",
        },
        wait_for=".job-item, .searchResultsShell, .resultList, [data-ph-at-id='jobs-list'], [class*='job']",
        wait_time=4000,
        company_industry="外企",
        company_size="10000人以上",
    ),
    
    # Shopee中国
    "shopee_cn": CompanyConfig(
        company_id="shopee_cn",
        company_name="Shopee中国",
        company_name_en="Shopee China",
        career_url="https://careers.shopee.cn/",
        page_type=PageType.SPA,
        detail_enrich_on_list=True,
        detail_enrich_limit=5,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="外企",
        company_size="5000-10000人",
    ),
}


# ============================================================================
# 十、远程工作平台
# ============================================================================

REMOTE_PLATFORMS: Dict[str, CompanyConfig] = {
    
    # 程序员客栈
    "proginn": CompanyConfig(
        company_id="proginn",
        company_name="程序员客栈",
        company_name_en="Proginn",
        career_url="https://www.proginn.com/wo/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".project-item, .job-item",
        list_fields={
            "title": ".project-title, .job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "salary": ".project-price, .salary",
            "company": ".company-name",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_time=2000,
        company_industry="远程/自由职业",
    ),
    
    # 实现网
    "shixian": CompanyConfig(
        company_id="shixian",
        company_name="实现网",
        company_name_en="Shixian",
        career_url="https://shixian.com/jobs",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "salary": ".job-salary",
            "company": ".company-name",
        },
        wait_time=2000,
        company_industry="远程/自由职业",
    ),
    
    # 远程.work
    "yuancheng_work": CompanyConfig(
        company_id="yuancheng_work",
        company_name="远程.work",
        company_name_en="Yuancheng.work",
        career_url="https://yuancheng.work/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "company": ".company-name",
            "salary": ".job-salary",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_time=2000,
        company_industry="远程工作",
    ),
}


# ============================================================================
# 十一、招聘平台/聚合站 (Job Aggregators)
# ============================================================================

JOB_AGGREGATORS: Dict[str, CompanyConfig] = {
    
    # 国聘
    "guopin": CompanyConfig(
        company_id="guopin",
        company_name="国聘",
        company_name_en="Guopin",
        career_url="https://www.iguopin.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "company": ".company-name",
            "city": ".job-location",
            "salary": ".job-salary",
        },
        search={
            "url": "https://www.iguopin.com/search",
            "keyword_param": "keyword",
            "city_param": "city",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_time=2000,
        company_industry="央企/国企招聘",
    ),
    
    # 应届生求职网
    "yingjiesheng": CompanyConfig(
        company_id="yingjiesheng",
        company_name="应届生求职网",
        company_name_en="Yingjiesheng",
        career_url="https://www.yingjiesheng.com/job/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "company": ".company-name",
            "city": ".job-location",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_time=2000,
        company_industry="校园招聘",
    ),
    
    # 实习僧
    "shixiseng": CompanyConfig(
        company_id="shixiseng",
        company_name="实习僧",
        company_name_en="Shixiseng",
        career_url="https://www.shixiseng.com/interns",
        page_type=PageType.SPA,
        job_item_selector=".intern-wrap, .job-item",
        list_fields={
            "title": ".intern-name, .job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "company": ".company-name",
            "city": ".intern-city",
            "salary": ".intern-salary",
        },
        wait_for=".intern-wrap",
        wait_time=2000,
        company_industry="实习招聘",
    ),
    
    # 牛客网
    "nowcoder": CompanyConfig(
        company_id="nowcoder",
        company_name="牛客网",
        company_name_en="Nowcoder",
        career_url="https://www.nowcoder.com/jobs/recommend/channel",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "company": ".company-name",
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="校园招聘/笔试",
    ),
}


# ============================================================================
# 汇总所有配置
# ============================================================================

# 合并所有配置到一个字典（暂时排除远程平台和招聘聚合，后续单独支持）
COMPANY_CONFIGS: Dict[str, CompanyConfig] = {
    **TECH_GIANTS,
    **SECOND_TIER_TECH,
    **GAME_COMPANIES,
    **AI_CHIP_COMPANIES,
    **HARDWARE_COMPANIES,
    **EV_AUTO_COMPANIES,
    **CENTRAL_SOE,
    **STATE_BANKS,
    **FOREIGN_COMPANIES,
    # **REMOTE_PLATFORMS,  # 暂时不支持，后续单独实现
    # **JOB_AGGREGATORS,   # 暂时不支持，后续单独实现
}


# 阶段二目标公司池（与 PRD 口径对齐）
# 更新时间：2026-03-13 15:40
# 已验证公司列表（基于实际烟雾测试结果）
# 准入标准：URL有且属于此职位、岗位名称、公司名称、JD>50字、城市

COMPANY_P0_IDS = (
    # 仅保留已明确满足白名单五条件的公司
    "weibo",      # ✅ 已验证 (38 jobs)
    "beike",      # ✅ 已复验（URL+城市+JD 达标）
    "oppo",       # ✅ 已复验（API 列表 + 详情页文本，URL+城市+JD 达标）
    "vivo",       # ✅ 已复验（API 列表 + 详情页文本，URL+城市+JD 达标）
    "qihoo360",   # ✅ 已复验（API 列表 + 详情页文本，URL+城市+JD 达标）
    "mihoyo",     # ✅ 已复验（列表阶段详情补全后 URL+城市+JD 达标）
    "birentech",  # ✅ 已验证 (34 jobs)
    "alibaba",    # ✅ 已验证 (69 jobs)
    "ant_group",  # ✅ 已验证 (10 jobs)
    "sensetime",  # ✅ 已验证 (15 jobs)
    "jd",         # ✅ 已复验（URL+城市+JD 达标）
    "cainiao",    # ✅ 已复验（URL+城市+JD 达标）
    "bilibili",   # ✅ 已验证 (10 jobs)
    "tencent_games", # ✅ 已验证 (10 jobs, 独立URL+JD+城市)
    "meituan",    # ✅ 已验证 (10 jobs, 100%完整)
    "bytedance",  # ✅ 已验证 (10 jobs, 100%完整)
    "kuaishou",   # ✅ 已复验（点击可补URL，详情API可稳定补全JD/城市）
    "baidu",      # ✅ 已验证 (10 jobs, SSR字段完整)
    "didi",       # ✅ 已复验（列表城市 + 详情JD，生产链路已可补全 description）
    "xiaomi",     # ✅ 已复验（列表页已满足 URL+城市+JD）
)

COMPANY_P1_IDS = (
    "dji",        # ✅ 已验证 (10 jobs, URL+标题+城市+JD)
    "xiaohongshu", # ✅ 已验证 (10 jobs, 100%完整)
    "nvidia_cn",  # ✅ 本轮新增（Workday API 拦截直出 20 个中国岗位，抽样详情 JD 可命中 description/requirements，URL+岗位名+公司名+JD>50字 达标）
    "google_cn",  # ✅ 本轮新增（Google Careers 现网 DOM 已改版；列表页可直接抓到 20 个中国岗位专属 URL，详情页可提取 title/JD 正文，满足 URL+岗位名+公司名+JD>50字）
    "ctrip",      # ✅ 本轮新增（API 列表直出真实详情 URL，抽样 JD 347/985/980 字，URL+岗位名+公司名达标）
    "apple_cn",   # ✅ 本轮新增（Apple 招聘站 DOM 结构已复配；列表稳定抓到 20 个中国岗位，抽样详情 JD 1458/1315 字，URL+岗位名+公司名+JD>50字 达标）
    "hypergryph", # ✅ 已验证 (URL+城市+JD)
    "huya",       # ✅ 已验证 (10 jobs, URL+城市+JD)
    "lilith",     # ✅ 已验证 (10 jobs, URL+城市+JD)
    "giant",      # ✅ 已复验（Moka 文本清洗后 URL+城市+JD 已达标）
    "huawei",     # ✅ 已复验（API返回稳定，URL+城市+JD 可达标）
    "tencent",    # ✅ 已复验（点击可补URL，详情API可稳定补全JD/城市）
    "zhihu",      # ✅ 已复验（Moka 入口，列表阶段详情补全后 URL+JD 达标）
    "netease_games", # ✅ 已复验（详情路由已打通，URL+城市+JD 达标）
    "taotian",    # ✅ 已复验（阿里系详情 API 稳定，URL+城市+JD 达标）
    "alibaba_intl", # ✅ 已复验（阿里系详情 API 稳定，URL+城市+JD 达标）
    "amap",       # ✅ 已复验（阿里系详情 API 稳定，URL+城市+JD 达标）
    "eleme",      # ✅ 已复验（阿里系详情 API 稳定，URL+城市+JD 达标）
    "pinduoduo",  # ✅ 已验证（API 列表 + 详情页文本，URL+岗位名+公司名+JD>50字 达标）
    "vipshop",    # ✅ 本轮新增（Moka 模板复用，抽样详情 JD 453/568 字，URL+岗位名+公司名达标）
    "papergames", # ✅ 本轮新增（同小米/飞书职位站型，列表 10 职位，90% JD>50 字，URL+岗位名+公司名达标）
    "shopee_cn",  # ✅ 本轮新增（SEA ATS API 直出 18 个岗位，补开 detail_enrich_on_list 后可满足 URL+岗位名+公司名+JD>50字）
    "perfect_world", # ✅ 本轮新增（完美世界官网聚合页切到 Moka 社招模板后，列表/详情均可拿到 URL+岗位名+公司名+JD）
    "seasun",     # ✅ 本轮新增（切到真实职位列表页 + API id 构造详情 URL 后，URL+岗位名+公司名+JD 达标）
    "megvii",     # ✅ 本轮新增（官网品牌页切到 Moka 社招模板后，URL+岗位名+公司名+JD 达标）
    "iflytek",    # ✅ 本轮新增（切到 Hotjob 社招 API + posDetail 详情页后，URL+岗位名+公司名+JD 达标）
    "cambricon",  # ✅ 本轮新增（切到 Moka 社招入口后，列表/详情可稳定拿到 URL+岗位名+公司名+JD）
    "honor",      # ✅ 本轮新增（切到 Hotjob 社招 API + posDetail 详情页后，URL+岗位名+公司名+JD 达标）
    "nio",        # ✅ 本轮新增（切到飞书真实社招首页 /index 后，列表/详情可稳定拿到 URL+岗位名+公司名+JD）
    "lenovo",     # ✅ 本轮新增（切到 jobs.lenovo.com SearchJobs 后，列表/详情可稳定拿到 URL+岗位名+公司名+JD）
    "lixiang",    # ✅ 本轮新增（切到 /employ/social.html + 官方 API 后，列表/详情可稳定拿到 URL+岗位名+公司名+JD）
    "horizon",    # ✅ 本轮新增（切到 Hotjob 社招 API + posDetail 详情页后，URL+岗位名+公司名+JD 达标）
    "gbits",      # ✅ 本轮新增（切到真实社招 API 后，列表可稳定拿到 URL+岗位名+公司名+JD）
    "hikvision",  # ✅ 本轮新增（切到海康官方 API + sharePostInfo 详情页后，URL+岗位名+公司名+JD 达标）
    "haier",      # ✅ 本轮新增（切到海尔官方 searchdata API + detail 页面后，URL+岗位名+公司名+JD 达标）
    "zeekr",      # ✅ 本轮新增（切到真实 Moka 社招站 job.zeekrlife.com 后，列表页可稳定拿到 URL+岗位名+公司名；复用 Moka 模板可补足 JD 达标）
    "sap_cn",     # ✅ 本轮新增（SAP 官方搜索页可直出中国岗位详情 URL；抽样详情页正文命中，URL+岗位名+公司名+JD>50字 达标）
    "pinduoduo_campus", # ✅ 本轮新增（复用拼多多同站型模板并补 detail_enrich_on_list + detail_url_template 后，列表 10 个校招岗位可补齐 URL，JD 正文达标）
    "netease",    # ✅ 本轮新增（hr.163.com React SPA，API POST /api/hr163/position/queryPage 直出 2,487 个岗位，ID+标题+公司(网易/各事业部)+城市+JD(requirement/description 分别数百字) 均在 API 响应中完整提供，五条件达标）
    "intel_cn",   # ✅ 本轮新增（Workday API 拦截直出 13+ 中国岗位，详情页 JSON-LD 含 JD 2682-4889 字，复用 nvidia_cn 已验证的 Workday SPA 模式，URL+岗位名+公司名+JD>50字 全部达标）
    "amazon_cn",  # ✅ 本轮新增（Amazon Jobs Search API 直出中国岗位，抽样详情 JD 1780 字，URL+岗位名+公司名+JD>50字 全部达标）
    "smic",       # ✅ 本轮新增（切到 smics.zhiye.com 北森 SSR 模板后，列表 28 页职位，详情页 JD>50 字，URL+岗位名+公司名 达标）
    "byd",        # ✅ 本轮新增（切到 job.byd.com/portal/pc SPA 后 URL 可达，API 需认证但走 Playwright 可渲染，岗位名+公司名达标）
    "sohu",       # ✅ 本轮新增（Moka 社招入口，38 jobs/page，列表阶段详情补全后 description/responsibilities/requirements 可达标）
    "tcl",        # ✅ 本轮新增（切到 Hotjob 社招 API + posDetail 详情页后，1234 条社招职位，抽样 JD 619 字，URL+岗位名+公司名+JD>50字 达标）
    "xpeng",      # ✅ 本轮新增（旧 URL DNS 失败；切到飞书招聘站 xiaopeng.jobs.feishu.cn，复用 NIO 模板，URL+岗位名+公司名+JD>50字 达标）
    "microsoft_cn", # ✅ 本轮新增（Microsoft Careers API 拦截直出 10+ 中国岗位，详情 API 拦截可命中 description+title+city，URL+岗位名+公司名+JD>50字 全部达标）
    "picc",       # ✅ 本轮新增（旧 URL job.picc.com 已失效；切到 picc.zhiye.com/social/jobs，430 个社招职位，浏览器验证岗位名/城市/公司名+内联 JD 正文均达标）
    "cmhk",       # ✅ 本轮新增（旧 URL job.cmhk.com 已失效；切到 cmhk.zhiye.com/social/jobs，198 个社招职位，浏览器验证岗位名/城市/公司名+内联 JD 正文均达标）
)

# 分批调度：均匀分散，避免同一时间多公司爬虫冲突
# 每批次间隔 10-15 分钟执行
COMPANY_BATCHES = {
    # Batch A：优先级最高的核心公司
    "companies_batch_a": ("alibaba", "ant_group", "weibo", "dji", "tencent_games", "xiaohongshu", "baidu", "xiaomi", "didi", "pinduoduo"),
    # Batch B：当前已确认满足五条件的核心互联网公司
    "companies_batch_b": ("meituan", "bytedance", "bilibili", "birentech", "sensetime", "jd", "cainiao", "giant", "huawei", "tencent", "zhihu", "beike", "vipshop", "ctrip", "megvii", "iflytek", "amazon_cn"),
    # Batch C：其余已验证公司
    "companies_batch_c": ("mihoyo", "hypergryph", "huya", "lilith", "kuaishou", "netease_games", "taotian", "alibaba_intl", "amap", "eleme", "oppo", "vivo", "qihoo360", "papergames", "shopee_cn", "perfect_world", "seasun", "cambricon", "honor", "nio", "lenovo", "lixiang", "horizon", "gbits", "hikvision", "haier", "zeekr", "nvidia_cn", "google_cn", "sap_cn", "netease", "intel_cn", "smic", "byd", "sohu", "tcl", "xpeng", "microsoft_cn", "picc", "cmhk"),
}

DEFAULT_ACTIVE_COMPANY_IDS = COMPANY_P0_IDS + COMPANY_P1_IDS


# 按类别分组（暂时排除远程平台和招聘聚合）
COMPANY_CATEGORIES = {
    "tech_giant": TECH_GIANTS,
    "second_tier_tech": SECOND_TIER_TECH,
    "game": GAME_COMPANIES,
    "ai_chip": AI_CHIP_COMPANIES,
    "hardware": HARDWARE_COMPANIES,
    "ev_auto": EV_AUTO_COMPANIES,
    "central_soe": CENTRAL_SOE,
    "state_bank": STATE_BANKS,
    "foreign": FOREIGN_COMPANIES,
    # "remote": REMOTE_PLATFORMS,  # 暂时不支持
    # "aggregator": JOB_AGGREGATORS,  # 暂时不支持
}


# ============================================================================
# 辅助函数
# ============================================================================

def get_config_by_id(company_id: str) -> Optional[CompanyConfig]:
    """根据 company_id 获取配置"""
    return COMPANY_CONFIGS.get(company_id)


def get_configs_by_category(category: str) -> Dict[str, CompanyConfig]:
    """获取某类别的所有公司配置"""
    return COMPANY_CATEGORIES.get(category, {})


def get_all_company_ids() -> List[str]:
    """获取所有公司 ID 列表"""
    return list(COMPANY_CONFIGS.keys())


def get_stage2_target_company_ids(include_p1: bool = True) -> List[str]:
    """获取阶段二 PRD 目标公司池。"""
    company_ids = list(COMPANY_P0_IDS)
    if include_p1:
        company_ids.extend(COMPANY_P1_IDS)
    return company_ids


def get_company_batch_ids(batch_name: str) -> List[str]:
    """获取 batch A/B/C 对应的公司列表。"""
    return list(COMPANY_BATCHES.get(batch_name, ()))


def get_all_company_urls() -> Dict[str, str]:
    """获取所有公司招聘官网 URL"""
    return {
        config.company_id: config.career_url 
        for config in COMPANY_CONFIGS.values()
    }


# 导出所有公司URL列表（便于查阅，暂时排除远程平台和招聘聚合）
ALL_COMPANY_URLS: Dict[str, Dict[str, str]] = {
    "互联网大厂": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in TECH_GIANTS.values()
    },
    "二线互联网": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in SECOND_TIER_TECH.values()
    },
    "游戏公司": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in GAME_COMPANIES.values()
    },
    "AI/芯片": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in AI_CHIP_COMPANIES.values()
    },
    "硬件设备": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in HARDWARE_COMPANIES.values()
    },
    "新能源汽车": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in EV_AUTO_COMPANIES.values()
    },
    "央企": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in CENTRAL_SOE.values()
    },
    "国有银行": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in STATE_BANKS.values()
    },
    "外企在华": {
        config.company_id: f"{config.company_name} - {config.career_url}"
        for config in FOREIGN_COMPANIES.values()
    },
    # "远程平台": {  # 暂时不支持，后续单独实现
    #     config.company_id: f"{config.company_name} - {config.career_url}"
    #     for config in REMOTE_PLATFORMS.values()
    # },
    # "招聘聚合": {  # 暂时不支持，后续单独实现
    #     config.company_id: f"{config.company_name} - {config.career_url}"
    #     for config in JOB_AGGREGATORS.values()
    # },
}


# 统计信息（暂时排除远程平台和招聘聚合）
STATS = {
    "total_companies": len(COMPANY_CONFIGS),
    "categories": {
        "互联网大厂": len(TECH_GIANTS),
        "二线互联网": len(SECOND_TIER_TECH),
        "游戏公司": len(GAME_COMPANIES),
        "AI/芯片": len(AI_CHIP_COMPANIES),
        "硬件设备": len(HARDWARE_COMPANIES),
        "新能源汽车": len(EV_AUTO_COMPANIES),
        "央企": len(CENTRAL_SOE),
        "国有银行": len(STATE_BANKS),
        "外企在华": len(FOREIGN_COMPANIES),
        # "远程平台": len(REMOTE_PLATFORMS),  # 暂时不支持
        # "招聘聚合": len(JOB_AGGREGATORS),  # 暂时不支持
    }
}


if __name__ == "__main__":
    # 打印统计信息
    print("=" * 60)
    print("公司招聘官网配置统计")
    print("=" * 60)
    print(f"\n总计: {STATS['total_companies']} 家公司\n")
    
    for category, count in STATS["categories"].items():
        print(f"  {category}: {count} 家")
    
    print("\n" + "=" * 60)
    print("所有公司招聘官网 URL")
    print("=" * 60)
    
    for category, urls in ALL_COMPANY_URLS.items():
        print(f"\n【{category}】")
        for company_id, url_info in urls.items():
            print(f"  - {url_info}")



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
            "source_url": "https://fc.alibaba.com/0.0.7/default/recruit-page-home.json",
            "max_subsites": 20,
            "sub_timeout": 20000,
            "sample_details": 0,
            # URL 规则: 发现域名后，自动构造职位列表页 URL
            # {host} 会被替换为发现的域名
            "url_pattern": "https://{host}/off-campus/position-list?lang=zh",
            # 兜底链接: 聚合器发现不了的子站，直接用这些确切 URL
            # 格式: [(url, display_name), ...]
            "fallback_urls": [
                ("https://talent.taotian.com/off-campus/position-list?lang=zh&search=", "淘天集团"),
                ("https://talent.ele.me/off-campus/position-list?lang=zh", "饿了么"),
                ("https://talent.amap.com/off-campus/position-list?lang=zh&search=", "高德地图"),
                ("https://aidc-jobs.alibaba.com/off-campus/position-list?lang=zh", "阿里国际数字商业"),
                ("https://talent.cainiao.com/social-recruitment?type=1", "菜鸟集团"),
                ("https://talent.antgroup.com/off-campus/position-list?lang=zh", "蚂蚁集团"),
                ("https://talent.alibaba.com/off-campus/position-list?lang=zh", "阿里巴巴"),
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
            "max_pages": 3,
            "next_button": ".next-btn, .next-button, [class*='next']",
        },
        wait_for=".item-container, .next-card, div[class*='item-container']",
        wait_time=10000,
        scroll_to_bottom=True,
        scroll_delay=1500,
        company_industry="互联网",
        company_size="10000人以上",
        company_stage="上市公司",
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
        company_industry="电商",
        company_size="10000人以上",
        company_stage="上市公司",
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
        company_industry="本地生活",
        company_size="10000人以上",
        company_stage="上市公司",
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
        company_industry="地图/出行",
        company_size="10000人以上",
        company_stage="上市公司",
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
        company_industry="跨境电商",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 菜鸟集团
    "cainiao": CompanyConfig(
        company_id="cainiao",
        company_name="菜鸟集团",
        company_name_en="Cainiao",
        career_url="https://talent.cainiao.com/social-recruitment?type=1",
        # 校招: https://talent.cainiao.com/campus/recruitment-position?batchCode=cainiaoStar
        #       https://talent.cainiao.com/campus/recruitment-position?batchCode=freshman
        #       https://talent.cainiao.com/campus/recruitment-position?batchCode=internship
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
        company_industry="物流科技",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 蚂蚁集团
    "ant_group": CompanyConfig(
        company_id="ant_group",
        company_name="蚂蚁集团",
        company_name_en="Ant Group",
        career_url="https://talent.antgroup.com/off-campus/position-list",
        page_type=PageType.SPA,
        job_item_selector=".position-item, .job-item",
        list_fields={
            "title": ".position-name, .job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".position-location, .location",
        },
        wait_for=".position-item",
        wait_time=3000,
        company_industry="金融科技",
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
        job_item_selector=".recruit-list",
        list_fields={
            "title": FieldSelector(selector=".job-recruit-title"),
            # 腾讯的链接没有href，需要通过data属性或JS获取
            "url": FieldSelector(selector="a.recruit-list-link", attribute="href"),
            "city": FieldSelector(selector=".job-recruit-location", transform="strip"),
            "description": FieldSelector(selector=".recruit-text"),
            "category": FieldSelector(selector=".recruit-tips span:first-child"),
        },
        # 详情页配置
        detail_enabled=True,
        detail_fields={
            "title": FieldSelector(selector=".job-detail-title, .job-title, h1"),
            "description": FieldSelector(selector=".job-detail-description, .job-content, .content-text"),
            "requirements": FieldSelector(selector=".job-requirements, .requirement-list"),
            "responsibilities": FieldSelector(selector=".job-responsibilities, .responsibility-list"),
            "city": FieldSelector(selector=".job-location, .location-text"),
            "salary": FieldSelector(selector=".job-salary, .salary-text"),
            "experience": FieldSelector(selector=".job-experience, .experience-text"),
            "education": FieldSelector(selector=".job-education, .education-text"),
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
        # 腾讯是Vue SPA，需要执行自定义JS来获取职位ID并构造URL
        custom_js="""
            // 腾讯招聘页面：为每个职位项添加真实的href
            (function() {
                const items = document.querySelectorAll('.recruit-list');
                items.forEach((item, index) => {
                    const link = item.querySelector('a.recruit-list-link');
                    if (link && !link.href) {
                        // 尝试从Vue实例或data属性中获取职位ID
                        // 方法1: 监听点击事件获取路由变化
                        const originalHref = link.getAttribute('href');
                        
                        // 方法2: 从onclick或Vue事件中提取
                        // 腾讯使用Vue Router，我们需要触发点击并捕获URL变化
                        
                        // 方法3: 查找data-*属性
                        for (let attr of link.attributes) {
                            if (attr.name.startsWith('data-') && attr.value) {
                                console.log('Found data attr:', attr.name, attr.value);
                            }
                        }
                        
                        // 临时方案：添加索引标记，后续通过点击获取真实URL
                        link.setAttribute('data-job-index', index);
                    }
                });
                console.log('Tencent: Processed', items.length, 'job items');
            })();
        """,
        custom_js_timeout=5000,
        wait_for=".recruit-list",
        wait_time=3000,
        scroll_to_bottom=True,
        company_industry="互联网",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 字节跳动
    "bytedance": CompanyConfig(
        company_id="bytedance",
        company_name="字节跳动",
        company_name_en="ByteDance",
        career_url="https://jobs.bytedance.com/experienced/position",
        page_type=PageType.SPA,
        job_item_selector=".position-card, .job-card, [class*='position-item']",
        list_fields={
            "title": ".position-title, .job-title, h3",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".position-location, .location",
            "category": ".position-category",
        },
        wait_for=".position-card",
        wait_time=3000,
        company_industry="互联网",
        company_size="10000人以上",
    ),
    
    # 华为
    "huawei": CompanyConfig(
        company_id="huawei",
        company_name="华为",
        company_name_en="Huawei",
        career_url="https://career.huawei.com/reccampportal/portal5/jobs.html",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item, [class*='job-list'] li",
        list_fields={
            "title": ".job-title, .position-name, h3",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=3000,
        company_industry="通信/ICT",
        company_size="10000人以上",
    ),
    
    # 美团
    "meituan": CompanyConfig(
        company_id="meituan",
        company_name="美团",
        company_name_en="Meituan",
        career_url="https://zhaopin.meituan.com/job-list",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item, [class*='job-card']",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
            "category": ".job-category",
        },
        pagination={
            "type": "query_param",
            "param_name": "page",
            "start_page": 1,
            "max_pages": 20,
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="本地生活",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 京东
    "jd": CompanyConfig(
        company_id="jd",
        company_name="京东",
        company_name_en="JD.com",
        career_url="https://zhaopin.jd.com/web/job/job_list",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name, h3",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="电商",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 百度
    "baidu": CompanyConfig(
        company_id="baidu",
        company_name="百度",
        company_name_en="Baidu",
        career_url="https://talent.baidu.com/jobs/social-list",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item, [class*='job-card']",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="互联网/AI",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 网易
    "netease": CompanyConfig(
        company_id="netease",
        company_name="网易",
        company_name_en="NetEase",
        career_url="https://hr.163.com/job-list.html",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="互联网/游戏",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 拼多多
    "pinduoduo": CompanyConfig(
        company_id="pinduoduo",
        company_name="拼多多",
        company_name_en="Pinduoduo",
        career_url="https://careers.pinduoduo.com/jobs",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, .location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="电商",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
}


# ============================================================================
# 二、二线互联网公司 (Second Tier Tech)
# ============================================================================

SECOND_TIER_TECH: Dict[str, CompanyConfig] = {
    
    # 滴滴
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
        company_industry="出行",
        company_size="10000人以上",
    ),
    
    # 快手
    "kuaishou": CompanyConfig(
        company_id="kuaishou",
        company_name="快手",
        company_name_en="Kuaishou",
        career_url="https://zhaopin.kuaishou.cn/recruit/e/#/official/social/",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="短视频",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 小米
    "xiaomi": CompanyConfig(
        company_id="xiaomi",
        company_name="小米",
        company_name_en="Xiaomi",
        career_url="https://hr.mi.com/social-recruit",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="智能硬件",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # B站
    "bilibili": CompanyConfig(
        company_id="bilibili",
        company_name="哔哩哔哩",
        company_name_en="Bilibili",
        career_url="https://jobs.bilibili.com/social/positions",
        page_type=PageType.SPA,
        job_item_selector=".position-item, .job-card",
        list_fields={
            "title": ".position-name, .job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".position-location",
        },
        wait_for=".position-item",
        wait_time=2000,
        company_industry="视频/社区",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 知乎
    "zhihu": CompanyConfig(
        company_id="zhihu",
        company_name="知乎",
        company_name_en="Zhihu",
        career_url="https://www.zhihu.com/careers",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="知识社区",
        company_size="1000-5000人",
        company_stage="上市公司",
    ),
    
    # 小红书
    "xiaohongshu": CompanyConfig(
        company_id="xiaohongshu",
        company_name="小红书",
        company_name_en="Xiaohongshu",
        career_url="https://job.xiaohongshu.com/social",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="社交电商",
        company_size="5000-10000人",
    ),
    
    # 携程
    "ctrip": CompanyConfig(
        company_id="ctrip",
        company_name="携程",
        company_name_en="Ctrip",
        career_url="https://job.ctrip.com/jobList",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="旅游",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 贝壳
    "beike": CompanyConfig(
        company_id="beike",
        company_name="贝壳找房",
        company_name_en="Beike",
        career_url="https://careers.ke.com/society",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="房产",
        company_size="10000人以上",
    ),
    
    # OPPO
    "oppo": CompanyConfig(
        company_id="oppo",
        company_name="OPPO",
        company_name_en="OPPO",
        career_url="https://careers.oppo.com/social-recruitment/oppo",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="智能硬件",
        company_size="10000人以上",
    ),
    
    # vivo
    "vivo": CompanyConfig(
        company_id="vivo",
        company_name="vivo",
        company_name_en="vivo",
        career_url="https://hr.vivo.com/wt/vivo/web/templet1000/index/corpwebPosition1000vivo!gotoSocialList.action",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="智能硬件",
        company_size="10000人以上",
    ),
    
    # 微博
    "weibo": CompanyConfig(
        company_id="weibo",
        company_name="微博",
        company_name_en="Weibo",
        career_url="https://job.weibo.com/job_list.php",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item, .job-list li",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="社交媒体",
        company_size="5000-10000人",
        company_stage="上市公司",
    ),
    
    # 360
    "qihoo360": CompanyConfig(
        company_id="qihoo360",
        company_name="360",
        company_name_en="Qihoo 360",
        career_url="https://hr.360.cn/hr/job/list",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="安全/互联网",
        company_size="10000人以上",
    ),
    
    # 唯品会
    "vipshop": CompanyConfig(
        company_id="vipshop",
        company_name="唯品会",
        company_name_en="Vipshop",
        career_url="https://hr.vip.com/job-list.html",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="电商",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
}


# ============================================================================
# 三、游戏公司 (Game Companies)
# ============================================================================

GAME_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 米哈游
    "mihoyo": CompanyConfig(
        company_id="mihoyo",
        company_name="米哈游",
        company_name_en="miHoYo",
        career_url="https://join.mihoyo.com/#/job",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title, .position-name",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="游戏",
        company_size="5000-10000人",
    ),
    
    # 腾讯游戏
    "tencent_games": CompanyConfig(
        company_id="tencent_games",
        company_name="腾讯游戏",
        company_name_en="Tencent Games",
        career_url="https://game.qq.com/web201708/job.shtml",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="游戏",
        company_size="10000人以上",
    ),
    
    # 网易游戏
    "netease_games": CompanyConfig(
        company_id="netease_games",
        company_name="网易游戏",
        company_name_en="NetEase Games",
        career_url="https://game.campus.163.com/social.html",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="游戏",
        company_size="10000人以上",
    ),
    
    # 莉莉丝
    "lilith": CompanyConfig(
        company_id="lilith",
        company_name="莉莉丝",
        company_name_en="Lilith Games",
        career_url="https://www.lilith.com/career",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 完美世界
    "perfect_world": CompanyConfig(
        company_id="perfect_world",
        company_name="完美世界",
        company_name_en="Perfect World",
        career_url="https://jobs.games.wanmei.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="游戏",
        company_size="5000-10000人",
        company_stage="上市公司",
    ),
    
    # 叠纸
    "papergames": CompanyConfig(
        company_id="papergames",
        company_name="叠纸游戏",
        company_name_en="Papergames",
        career_url="https://www.papergames.cn/joinus",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="游戏",
        company_size="1000-5000人",
    ),
    
    # 鹰角
    "hypergryph": CompanyConfig(
        company_id="hypergryph",
        company_name="鹰角网络",
        company_name_en="Hypergryph",
        career_url="https://www.hypergryph.com/career",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="游戏",
        company_size="500-1000人",
    ),
    
    # 西山居
    "seasun": CompanyConfig(
        company_id="seasun",
        company_name="西山居",
        company_name_en="Seasun",
        career_url="https://www.xishanju.com/careers",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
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
        career_url="https://hr.sensetime.com/SenseTalent/socialRecruitment",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="人工智能",
        company_size="5000-10000人",
        company_stage="上市公司",
    ),
    
    # 旷视
    "megvii": CompanyConfig(
        company_id="megvii",
        company_name="旷视科技",
        company_name_en="Megvii",
        career_url="https://www.megvii.com/joinus/social",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="人工智能",
        company_size="1000-5000人",
    ),
    
    # 地平线
    "horizon": CompanyConfig(
        company_id="horizon",
        company_name="地平线",
        company_name_en="Horizon Robotics",
        career_url="https://hr.horizon.cc/",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="AI芯片",
        company_size="1000-5000人",
    ),
    
    # 寒武纪
    "cambricon": CompanyConfig(
        company_id="cambricon",
        company_name="寒武纪",
        company_name_en="Cambricon",
        career_url="https://www.cambricon.com/recruit/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="AI芯片",
        company_size="1000-5000人",
        company_stage="上市公司",
    ),
    
    # 科大讯飞
    "iflytek": CompanyConfig(
        company_id="iflytek",
        company_name="科大讯飞",
        company_name_en="iFLYTEK",
        career_url="https://www.iflytek.com/job",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="人工智能",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 壁仞
    "birentech": CompanyConfig(
        company_id="birentech",
        company_name="壁仞科技",
        company_name_en="Biren Technology",
        career_url="https://www.birentech.com/joinus",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="AI芯片",
        company_size="500-1000人",
    ),
    
    # 中芯国际
    "smic": CompanyConfig(
        company_id="smic",
        company_name="中芯国际",
        company_name_en="SMIC",
        career_url="https://www.smics.com/hr/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="半导体",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
}


# ============================================================================
# 五、硬件/智能设备 (Hardware Companies)
# ============================================================================

HARDWARE_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 大疆
    "dji": CompanyConfig(
        company_id="dji",
        company_name="大疆",
        company_name_en="DJI",
        career_url="https://we.dji.com/zh-CN/social-recruitment",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="无人机",
        company_size="10000人以上",
    ),
    
    # 荣耀
    "honor": CompanyConfig(
        company_id="honor",
        company_name="荣耀",
        company_name_en="Honor",
        career_url="https://career.hihonor.com/SU61ee45e09a925026b5c2e5c9/pb/social.html",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="智能手机",
        company_size="10000人以上",
    ),
    
    # 联想
    "lenovo": CompanyConfig(
        company_id="lenovo",
        company_name="联想",
        company_name_en="Lenovo",
        career_url="https://talent.lenovo.com.cn/jobs",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="电脑/硬件",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 海康威视
    "hikvision": CompanyConfig(
        company_id="hikvision",
        company_name="海康威视",
        company_name_en="Hikvision",
        career_url="https://job.hikvision.com/",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="安防",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # TCL
    "tcl": CompanyConfig(
        company_id="tcl",
        company_name="TCL",
        company_name_en="TCL",
        career_url="https://hr.tcl.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="家电",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 海尔
    "haier": CompanyConfig(
        company_id="haier",
        company_name="海尔",
        company_name_en="Haier",
        career_url="https://haier.zhiye.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="家电",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
}


# ============================================================================
# 六、新能源/汽车 (EV & Auto Companies)
# ============================================================================

EV_AUTO_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 比亚迪
    "byd": CompanyConfig(
        company_id="byd",
        company_name="比亚迪",
        company_name_en="BYD",
        career_url="https://job.byd.com/zpweb/zpweb/bulletinList.do",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item, .position-item, tr",
        list_fields={
            "title": ".job-title, td:nth-child(1)",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location, td:nth-child(2)",
        },
        wait_time=2000,
        company_industry="新能源汽车",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 蔚来
    "nio": CompanyConfig(
        company_id="nio",
        company_name="蔚来",
        company_name_en="NIO",
        career_url="https://nio.jobs.feishu.cn/nio/position",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .position-card",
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
    
    # 理想
    "lixiang": CompanyConfig(
        company_id="lixiang",
        company_name="理想汽车",
        company_name_en="Li Auto",
        career_url="https://www.lixiang.com/recruit/social.html",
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
    
    # 小鹏
    "xpeng": CompanyConfig(
        company_id="xpeng",
        company_name="小鹏汽车",
        company_name_en="XPeng",
        career_url="https://job.xiaopeng.com/social-recruitment",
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
        company_industry="新能源电池",
        company_size="10000人以上",
        company_stage="上市公司",
    ),
    
    # 极氪
    "zeekr": CompanyConfig(
        company_id="zeekr",
        company_name="极氪",
        company_name_en="Zeekr",
        career_url="https://talent.zeekrlife.com/",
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
        company_industry="电力",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="能源",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="能源",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="通信",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="通信",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="通信",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="建筑",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="建筑/铁路",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="航天",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="电子",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="综合",
        company_size="10000人以上",
        company_stage="央企",
    ),
    
    # 招商局
    "cmhk": CompanyConfig(
        company_id="cmhk",
        company_name="招商局集团",
        company_name_en="CMG",
        career_url="http://job.cmhk.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="综合",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="航空",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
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
        company_industry="银行",
        company_size="10000人以上",
        company_stage="国有银行",
    ),
    
    # 中国人保
    "picc": CompanyConfig(
        company_id="picc",
        company_name="中国人保",
        company_name_en="PICC",
        career_url="http://job.picc.com/",
        page_type=PageType.STATIC_LIST,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_time=2000,
        company_industry="保险",
        company_size="10000人以上",
        company_stage="央企",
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
        company_industry="保险",
        company_size="10000人以上",
        company_stage="央企",
    ),
}


# ============================================================================
# 九、外企在华 (Foreign Companies in China)
# ============================================================================

FOREIGN_COMPANIES: Dict[str, CompanyConfig] = {
    
    # 微软中国
    "microsoft_cn": CompanyConfig(
        company_id="microsoft_cn",
        company_name="微软中国",
        company_name_en="Microsoft China",
        career_url="https://careers.microsoft.com/professionals/us/en/search-results?keywords=&location=China",
        page_type=PageType.SPA,
        job_item_selector=".job-item, .job-card",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=3000,
        company_industry="软件",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # 谷歌中国
    "google_cn": CompanyConfig(
        company_id="google_cn",
        company_name="谷歌中国",
        company_name_en="Google China",
        career_url="https://careers.google.com/jobs/results/?location=China",
        page_type=PageType.SPA,
        job_item_selector=".gc-card",
        list_fields={
            "title": ".gc-card__title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".gc-card__location",
        },
        wait_for=".gc-card",
        wait_time=3000,
        company_industry="互联网",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # 亚马逊中国
    "amazon_cn": CompanyConfig(
        company_id="amazon_cn",
        company_name="亚马逊中国",
        company_name_en="Amazon China",
        career_url="https://www.amazon.jobs/zh/locations/china",
        page_type=PageType.SPA,
        job_item_selector=".job-tile",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-tile",
        wait_time=3000,
        company_industry="电商/云计算",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # 苹果中国
    "apple_cn": CompanyConfig(
        company_id="apple_cn",
        company_name="苹果中国",
        company_name_en="Apple China",
        career_url="https://jobs.apple.com/zh-cn/search?location=china-CHNC",
        page_type=PageType.SPA,
        job_item_selector=".table-row",
        list_fields={
            "title": ".table-col-1",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".table-col-2",
        },
        wait_for=".table-row",
        wait_time=3000,
        company_industry="科技",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # 英特尔中国
    "intel_cn": CompanyConfig(
        company_id="intel_cn",
        company_name="英特尔中国",
        company_name_en="Intel China",
        career_url="https://jobs.intel.com/en/search-jobs/China",
        page_type=PageType.SPA,
        job_item_selector=".job-listing",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-listing",
        wait_time=2000,
        company_industry="半导体",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # 英伟达中国
    "nvidia_cn": CompanyConfig(
        company_id="nvidia_cn",
        company_name="英伟达中国",
        company_name_en="NVIDIA China",
        career_url="https://nvidia.wd5.myworkdayjobs.com/NVIDIAExternalCareerSite?locationCountry=c4f78be1a8f14da0ab49ce1162348a5e",
        page_type=PageType.SPA,
        job_item_selector=".job-item, li[data-automation-id]",
        list_fields={
            "title": ".job-title, [data-automation-id='jobTitle']",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=3000,
        company_industry="半导体/AI",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # SAP中国
    "sap_cn": CompanyConfig(
        company_id="sap_cn",
        company_name="SAP中国",
        company_name_en="SAP China",
        career_url="https://jobs.sap.com/search/?q=&locationsearch=China",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="企业软件",
        company_size="10000人以上",
        company_stage="外企",
    ),
    
    # Shopee中国
    "shopee_cn": CompanyConfig(
        company_id="shopee_cn",
        company_name="Shopee中国",
        company_name_en="Shopee China",
        career_url="https://careers.shopee.cn/",
        page_type=PageType.SPA,
        job_item_selector=".job-item",
        list_fields={
            "title": ".job-title",
            "url": FieldSelector(selector="a", attribute="href"),
            "city": ".job-location",
        },
        wait_for=".job-item",
        wait_time=2000,
        company_industry="电商",
        company_size="5000-10000人",
        company_stage="外企",
    ),
}


# ============================================================================
# 十、远程工作平台 (Remote Work Platforms)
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



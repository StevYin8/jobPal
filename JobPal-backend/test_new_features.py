"""
测试新功能：
1. 多城市提取
2. 联系方式提取（包括 Base64 和 Cloudflare Email Protection 解码）
3. 多岗位检测和拆分
"""
import asyncio
from loguru import logger

from app.services.city_extractor import get_city_extractor
from app.services.contact_extractor import get_contact_extractor
from app.services.multi_position_detector import get_multi_position_detector
from app.services.job_processor import get_job_processor
from app.services.scraper.base import JobItem


def test_city_extraction():
    """测试城市提取"""
    print("\n" + "="*60)
    print("测试 1: 城市提取")
    print("="*60)
    
    extractor = get_city_extractor()
    
    test_cases = [
        "工作地点：北京/上海/深圳",
        "base: 杭州、成都、广州",
        "坐标：北京中关村 or 上海张江",
        "我们在北京、上海、深圳都有办公室",
        "Remote or 东京 or 新加坡",
    ]
    
    for text in test_cases:
        cities = extractor.extract_cities_from_text(text)
        print(f"\n文本: {text}")
        print(f"提取的城市: {cities}")


def test_contact_extraction():
    """测试联系方式提取"""
    print("\n" + "="*60)
    print("测试 2: 联系方式提取")
    print("="*60)
    
    extractor = get_contact_extractor()
    
    test_cases = [
        # 标准格式
        "联系邮箱：jobs@example.com，电话：13800138000",
        # Base64 编码
        "邮箱：am9ic0BleGFtcGxlLmNvbQ==",  # jobs@example.com
        # Cloudflare Email Protection
        '<a class="__cf_email__" data-cfemail="4420252c28210425282d2d6a272b29">[email protected]</a>',
        # 微信号
        "微信：wechat_id_123，欢迎咨询",
        # 混合格式
        "联系方式：\n邮箱：MTM4MDAxMzgwMDBAMTYzLmNvbQ==\n微信：wx_hiring_2024\n电话：138-0013-8000",
    ]
    
    for text in test_cases:
        result = extractor.extract_all_contacts(text)
        print(f"\n文本: {text[:80]}...")
        print(f"邮箱: {result['contact_email']}")
        print(f"电话: {result['contact_phone']}")
        print(f"微信: {result['contact_wechat']}")


def test_multi_position_detection():
    """测试多岗位检测"""
    print("\n" + "="*60)
    print("测试 3: 多岗位检测和拆分")
    print("="*60)
    
    detector = get_multi_position_detector()
    
    # 模拟多岗位招聘帖子
    multi_position_jd = """
我们公司招聘以下岗位：

一、前端开发工程师
负责公司产品的前端开发工作，使用 React/Vue 技术栈。
要求：3年以上前端开发经验，熟悉 React 或 Vue。

二、后端开发工程师  
负责后端 API 开发和数据库设计，使用 Python/Django。
要求：3年以上后端开发经验，熟悉 Python 和 Django。

三、产品经理
负责产品规划和需求分析。
要求：5年以上产品经验，有 B端产品经验优先。

联系方式：jobs@company.com
"""
    
    job = JobItem(
        title="招聘多个岗位",
        company="测试公司",
        url="https://example.com/job/123",
        source="test",
        description=multi_position_jd
    )
    
    # 检测是否多岗位
    is_multi = detector.detect_multiple_positions(multi_position_jd)
    print(f"\n是否多岗位: {is_multi}")
    
    if is_multi:
        # 拆分岗位
        positions = detector.split_positions(job, multi_position_jd)
        print(f"\n拆分出 {len(positions)} 个岗位:")
        for i, (title, desc) in enumerate(positions, 1):
            print(f"\n岗位 {i}: {title}")
            print(f"描述: {desc[:100]}...")
        
        # 创建多个 JobItem
        job_items = detector.create_job_items_from_positions(job, positions)
        print(f"\n创建了 {len(job_items)} 个 JobItem")
        for i, item in enumerate(job_items, 1):
            print(f"  {i}. {item.title} (source_id: {item.source_id})")


def test_integrated_processing():
    """测试集成处理流程"""
    print("\n" + "="*60)
    print("测试 4: 集成处理流程")
    print("="*60)
    
    processor = get_job_processor()
    
    # 模拟一个完整的职位数据
    job = JobItem(
        title="招聘前端和后端工程师",
        company="科技公司",
        url="https://example.com/job/456",
        source="test",
        description="""
我们是一家快速成长的科技公司，现招聘以下岗位：

1. 前端开发工程师
工作地点：北京/上海/深圳
负责产品前端开发，使用 React 技术栈。
要求：3年以上经验，熟悉 React、TypeScript。

2. 后端开发工程师
工作地点：北京/杭州
负责后端 API 开发，使用 Python/FastAPI。
要求：3年以上经验，熟悉 Python、MySQL、Redis。

联系方式：
邮箱：aHJAZXhhbXBsZS5jb20=
微信：hr_tech_2024
电话：138-0013-8000
"""
    )
    
    # 处理职位
    processed_jobs = processor.process_job(
        job,
        extract_cities=True,
        extract_contacts=True,
        detect_multi_positions=True,
        parse_jd=False  # 暂时不测试 JD 解析（需要 AI 服务）
    )
    
    print(f"\n处理结果: 输入 1 个职位，输出 {len(processed_jobs)} 个职位")
    
    for i, processed_job in enumerate(processed_jobs, 1):
        print(f"\n--- 职位 {i} ---")
        print(f"标题: {processed_job.title}")
        print(f"公司: {processed_job.company}")
        print(f"城市列表: {processed_job.cities}")
        print(f"主城市: {processed_job.city}")
        print(f"联系邮箱: {processed_job.contact_email}")
        print(f"联系电话: {processed_job.contact_phone}")
        print(f"联系微信: {processed_job.contact_wechat}")
        print(f"Source ID: {processed_job.source_id}")


def main():
    """运行所有测试"""
    print("\n" + "="*60)
    print("开始测试新功能")
    print("="*60)
    
    try:
        test_city_extraction()
        test_contact_extraction()
        test_multi_position_detection()
        test_integrated_processing()
        
        print("\n" + "="*60)
        print("所有测试完成！")
        print("="*60)
        
    except Exception as e:
        logger.error(f"测试失败: {e}", exc_info=True)


if __name__ == "__main__":
    main()

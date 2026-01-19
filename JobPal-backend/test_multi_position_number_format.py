#!/usr/bin/env python3
"""
测试数字编号格式的多岗位检测

测试案例：
- 1. 资深研发经理
- 2. 全栈/服务端
- 3. 客户端（iOS/Android）
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.multi_position_detector import get_multi_position_detector

# 真实的职位描述（来自 ID 461）
test_description = """团队背景
硅谷 AI 创业公司，产品已在海外市场规模化上线，服务数百万用户。目前开始搭建 中国区核心工程团队，负责 真实上线产品的核心工程（非外包 / 非 Demo / 非概念验证）。

招聘岗位
资深研发负责人 / Tech Lead （中国）
全栈 / 偏后端工程师
iOS / Android 工程师

有意向者请将 中英文简历 投递至招聘邮箱：china.hiring.team@gmail.com
合适者我们将通过邮箱或微信进一步联系。

-------------------------------------
1. 资深研发经理

岗位职责
- 主导中国区工程架构的落地与演进，对稳定性、合规与关键业务指标结果负责，覆盖支付与合规、AI 基础设施、移动端性能与稳定性等关键模块
- 与总部工程团队紧密协作，确保中国区代码与全球主干架构的优雅对接，并在全球技术体系中代表中国市场的特殊需求；
- 搭建并带领中国工程团队：招聘、培养并激励优秀工程师，建立清晰的工程规范、Code Review 机制与技术决策流程，塑造自驱、敏捷、以用户为中心的工程文化；
- 深度参与产品与技术决策，从工程视角持续优化核心指标（转化率、稳定性、延迟、支付成功率等），提升产品核心指标；

任职要求
- 5 年以上工程经验，2 年以上技术管理或 Tech Lead 经验；在 全栈 / 移动端 / AI 应用 中至少一个方向具备专家级判断力；
- 熟悉 Node.js / TypeScript 、React / React Native 、Python ，具备跨端（ Web / Mobile / Backend / AI ）的系统设计与代码评估能力；
- 有 从 0→1 或从孵化到上线 的完整项目经验，或在创业公司 / 快速增长型业务中独当一面的经历；
- 具备良好的英文沟通能力，能够向总部清晰解释中国市场的技术复杂性（如合规、备案、特殊网络环境等）；
- 强烈的主人翁意识，对工程质量有高要求，愿意为长期工程质量与团队成长负责；

加分项 （可选）
- 有跨国科技公司或一线硅谷风格初创公司的工程或管理经验；
- 有 AI / LLM 应用层经验或系统级理解，能够在模型能力、工程复杂度与业务目标之间做出合理判断；

-------------------------------------
2. 全栈/服务端

岗位职责
- 设计、搭建并维护中国区核心后端与 AI 服务架构，对系统稳定性、可扩展性与长期可维护性负责，覆盖支付、订阅、模型接入与推理服务；
- 在国内云环境 部署并接入大语言模型与语音模型，管理多家模型 API ，理解能力差异并优化调用策略；
- 设计并维护 本地化推理与 AI 服务，包括低延迟优化、吞吐扩展、内容安全与合规处理；
- 建立并优化 LLM Ops 流程：Prompt 管理、自动化评测、日志监控、多模型路由与成本控制；
- 与总部工程团队协作，对接全球服务与代码主干，确保中国区系统与整体架构的一致性；
- 与客户端（ iOS / Android ）及产品团队协作，保障端到端体验稳定、可扩展、可持续迭代

任职要求
- 本科及以上学历，计算机或相关专业，3 年以上全栈 / 服务端 / 平台开发经验；
- 熟练掌握 Python / Node.js / TypeScript ，具备扎实的服务端开发与系统设计能力；
- 熟悉 Web 架构、API 设计、性能优化与安全性设计（高并发、稳定性、权限与数据安全）；
- 熟悉数据库设计与实现（如 MySQL 、MongoDB 等），具备 API 网关或中间层开发经验；
- 对 LLM 应用开发有实践经验，了解 LangChain / Vector DB / RAG / Embedding 等相关技术；
- 熟悉云原生技术（ Docker 、Kubernetes ），有国内云环境部署与运维经验；
- 具备良好的英文沟通能力，能够与海外团队进行跨国、跨职能协作；
- 具备良好的产品意识与沟通能力，自我驱动力强，能在不确定环境中快速推进和迭代；

加分项 （可选）
- 有支付、教育等 强合规场景 的系统或 AI 服务部署经验；
- 有大规模 AI 应用、语音或多模态应用的研发经验；
- 有 LLM Ops 、成本优化或多模型调度的实际经验；
- 有开源项目贡献或技术社区活跃经历；

-------------------------------------
3.  客户端（ iOS / Android ）

岗位职责
- 负责中国区客户端的开发与维护，对核心用户体验、性能与稳定性负责，支持 iOS 国区 App Store 与国内安卓应用市场上架与合规；
- 负责支付 SDK 、推送 SDK 等本地化功能接入，保证用户完整的订阅和通知体验；
- 优化弱网环境和多机型适配，保障用户在不同设备上的性能与稳定性；
- 与服务端和海外团队协作，确保核心功能和用户体验顺利落地和快速迭代；

任职要求
- 本科及以上学历，3 年以上移动端开发经验，有实际产品上线经验；
- 熟练掌握 Swift/Objective-C 或 Kotlin ，具备原生移动开发经验；
- 熟悉移动应用常见架构（ MVC 、MVVM 等），具备良好的代码质量与性能优化能力；
- 有应用商店支付 SDK 接入经验；熟悉国内应用市场上架流程与审核要求；
- 具备良好的英文沟通能力，能与海外团队协作；
- 良好的产品意识与沟通能力，自我驱动力强，能够快速迭代并独立解决问题；

加分项 （可选）
- 有 React Native / Flutter 跨端开发经验
- 有移动端音视频流式技术经验（如 WebSockets 、LL-HLS ）
"""

def main():
    print("=" * 80)
    print("测试数字编号格式的多岗位检测")
    print("=" * 80)
    
    detector = get_multi_position_detector()
    
    # 1. 检测是否为多岗位
    print("\n【步骤 1】检测是否为多岗位")
    print("-" * 80)
    is_multi = detector.detect_multiple_positions(test_description)
    print(f"结果: {'✅ 是多岗位' if is_multi else '❌ 不是多岗位'}")
    
    # 2. 查找岗位标题
    print("\n【步骤 2】查找岗位标题")
    print("-" * 80)
    titles = detector._find_position_titles(test_description)
    print(f"找到 {len(titles)} 个岗位标题:")
    for i, title_info in enumerate(titles, 1):
        print(f"  {i}. {title_info['title']}")
        print(f"     位置: {title_info['start']}-{title_info['end']}")
        print(f"     匹配: {title_info['full_match'][:50]}...")
    
    # 3. 拆分岗位
    print("\n【步骤 3】拆分岗位")
    print("-" * 80)
    from app.services.scraper.base import JobItem
    
    # 创建一个测试 JobItem
    test_job = JobItem(
        title="资深研发负责人 / Tech Lead / 全栈 / 偏后端工程师 / iOS / Android 工程师",
        company="硅谷 AI 创业团队",
        url="https://www.v2ex.com/t/1186108",
        source="v2ex",
        source_id="1186108",
        description=test_description
    )
    
    positions = detector.split_positions(test_job, test_description)
    print(f"拆分结果: {len(positions)} 个岗位")
    
    for i, (title, desc) in enumerate(positions, 1):
        print(f"\n  【岗位 {i}】{title}")
        print(f"  描述长度: {len(desc)} 字符")
        print(f"  描述预览: {desc[:150].replace(chr(10), ' ')}...")
    
    # 4. 创建 JobItem
    print("\n【步骤 4】创建独立的 JobItem")
    print("-" * 80)
    job_items = detector.create_job_items_from_positions(test_job, positions)
    print(f"创建了 {len(job_items)} 个 JobItem:")
    
    for i, job in enumerate(job_items, 1):
        print(f"\n  【JobItem {i}】")
        print(f"    标题: {job.title}")
        print(f"    公司: {job.company}")
        print(f"    来源ID: {job.source_id}")
        print(f"    描述长度: {len(job.description)} 字符")
    
    print("\n" + "=" * 80)
    print("测试完成！")
    print("=" * 80)
    
    # 返回结果用于验证
    return {
        "is_multi": is_multi,
        "titles_count": len(titles),
        "positions_count": len(positions),
        "job_items_count": len(job_items),
        "titles": [t['title'] for t in titles],
        "success": is_multi and len(positions) == 3 and len(job_items) == 3
    }

if __name__ == "__main__":
    result = main()
    
    print("\n" + "=" * 80)
    print("验证结果:")
    print("=" * 80)
    print(f"✅ 检测为多岗位: {result['is_multi']}")
    print(f"✅ 找到 {result['titles_count']} 个标题: {result['titles']}")
    print(f"✅ 拆分为 {result['positions_count']} 个岗位")
    print(f"✅ 创建 {result['job_items_count']} 个 JobItem")
    print()
    
    if result['success']:
        print("🎉 测试通过！数字编号格式的多岗位检测正常工作")
        sys.exit(0)
    else:
        print("❌ 测试失败！请检查检测逻辑")
        sys.exit(1)

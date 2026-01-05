//
//  SampleDataProvider.swift
//  JobPal
//
//  示例数据提供者 - 为新用户提供多行业示例数据
//

import Foundation

struct SampleDataProvider {
    
    // MARK: - 示例数据标记
    static let sampleDataKey = "hasSampleDataLoaded"
    
    // MARK: - 示例公司列表（用于识别示例数据）
    static let sampleCompanies = ["字节跳动", "招商银行", "麦肯锡", "新东方", "宝洁", "蔚来汽车", "腾讯", "阿里巴巴", "美团", "京东", "网易"]
    
    // MARK: - 生成多维度示例数据
    
    static func generateSampleJobs() -> [Job] {
        let now = Date()
        let calendar = Calendar.current
        
        return [
            // 1. 互联网/科技 - 面试中（12天前投递）
            Job(
                companyName: "字节跳动",
                position: "产品经理",
                status: .interviewing,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -12, to: now),
                salary: "30-50K·16薪",
                location: "北京·海淀区",
                description: "负责抖音电商产品线，3-5年产品经验，熟悉电商业务流程",
                notes: "HR态度很好，流程约3轮面试",
                contactPerson: "张经理",
                contactEmail: "hr@bytedance.com"
            ),
            
            // 2. 金融/银行 - 已投递（3天前投递）
            Job(
                companyName: "招商银行",
                position: "数据分析师",
                status: .applied,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -3, to: now),
                salary: "25-40K",
                location: "深圳·福田区",
                description: "金融数据建模与风控分析，需要SQL和Python技能",
                notes: "需要CFA或FRM证书优先"
            ),
            
            // 3. 咨询 - 意向
            Job(
                companyName: "麦肯锡",
                position: "咨询顾问",
                status: .wishlist,
                interviews: [],
                salary: "50-80K",
                location: "上海·陆家嘴",
                description: "战略咨询项目，需要MBA背景或顶尖院校本科",
                notes: "内推渠道，下周投递简历"
            ),
            
            // 4. 教育 - 已获Offer（14天前投递）
            Job(
                companyName: "新东方",
                position: "英语培训师",
                status: .offer,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -14, to: now),
                salary: "15-25K",
                location: "广州·天河区",
                description: "成人英语口语培训，需要英语专业八级或雅思7.5+",
                notes: "Offer已发，正在考虑中，需要一周内答复",
                statusUpdatedAt: calendar.date(byAdding: .day, value: -2, to: now)
            ),
            
            // 5. 市场营销 - 被拒（10天前投递）
            Job(
                companyName: "宝洁",
                position: "品牌经理",
                status: .rejected,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -10, to: now),
                salary: "35-50K",
                location: "广州·天河区",
                description: "日化品牌营销策划，需要3年以上品牌管理经验",
                notes: "终面后被拒，反馈说行业经验不足，下次可以多准备案例",
                statusUpdatedAt: calendar.date(byAdding: .day, value: -3, to: now)
            ),
            
            // 6. 设计/汽车 - 面试中（8天前投递）
            Job(
                companyName: "蔚来汽车",
                position: "UI/UX设计师",
                status: .interviewing,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -8, to: now),
                salary: "25-40K",
                location: "上海·嘉定区",
                description: "车载交互界面设计，需要熟悉Figma和车载HMI设计规范",
                notes: "已完成作品集评审，等待设计主管面试"
            ),
            
            // ===== 归档数据示例 =====
            
            // 7. 腾讯 - 已归档（Offer）
            Job(
                companyName: "腾讯",
                position: "后端开发工程师",
                status: .offer,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -90, to: now),
                salary: "35-55K·16薪",
                location: "深圳·南山区",
                description: "负责微信支付后台开发，需要Java/Go经验，熟悉分布式系统",
                notes: "已接受Offer并入职，归档留作记录",
                isArchived: true,
                statusUpdatedAt: calendar.date(byAdding: .day, value: -60, to: now),
                createdAt: calendar.date(byAdding: .day, value: -90, to: now) ?? now
            ),
            
            // 8. 阿里巴巴 - 已归档（被拒）
            Job(
                companyName: "阿里巴巴",
                position: "算法工程师",
                status: .rejected,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -120, to: now),
                salary: "40-70K",
                location: "杭州·余杭区",
                description: "推荐算法优化，需要机器学习和深度学习经验",
                notes: "三轮面试后被拒，技术深度不够，需要继续学习",
                isArchived: true,
                statusUpdatedAt: calendar.date(byAdding: .day, value: -100, to: now),
                createdAt: calendar.date(byAdding: .day, value: -120, to: now) ?? now
            ),
            
            // 9. 美团 - 已归档（Offer）
            Job(
                companyName: "美团",
                position: "产品运营",
                status: .offer,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -150, to: now),
                salary: "20-35K",
                location: "北京·朝阳区",
                description: "外卖业务运营，负责用户增长和活动策划",
                notes: "拿到Offer但最终选择了其他公司",
                isArchived: true,
                statusUpdatedAt: calendar.date(byAdding: .day, value: -130, to: now),
                createdAt: calendar.date(byAdding: .day, value: -150, to: now) ?? now
            ),
            
            // 10. 京东 - 已归档（被拒）
            Job(
                companyName: "京东",
                position: "供应链管理",
                status: .rejected,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -180, to: now),
                salary: "25-40K",
                location: "北京·亦庄",
                description: "物流供应链优化，需要供应链管理经验",
                notes: "一面后被拒，专业背景不匹配",
                isArchived: true,
                statusUpdatedAt: calendar.date(byAdding: .day, value: -170, to: now),
                createdAt: calendar.date(byAdding: .day, value: -180, to: now) ?? now
            ),
            
            // 11. 网易 - 已归档（Offer）
            Job(
                companyName: "网易",
                position: "游戏策划",
                status: .offer,
                interviews: [],
                applicationDate: calendar.date(byAdding: .day, value: -200, to: now),
                salary: "28-45K",
                location: "广州·天河区",
                description: "手游系统策划，需要游戏行业经验和数值设计能力",
                notes: "收到Offer，但薪资未达预期，最终放弃",
                isArchived: true,
                statusUpdatedAt: calendar.date(byAdding: .day, value: -185, to: now),
                createdAt: calendar.date(byAdding: .day, value: -200, to: now) ?? now
            )
        ]
    }
    
    // MARK: - 生成示例面试
    
    static func generateSampleInterviews(for jobs: [Job]) -> [Interview] {
        let now = Date()
        let calendar = Calendar.current
        var interviews: [Interview] = []
        
        // 为"字节跳动"添加面试（一面5天前已完成，二面3天后）
        if let bytedanceJob = jobs.first(where: { $0.companyName == "字节跳动" }) {
            // 已完成的一面（5天前）
            interviews.append(Interview(
                jobId: bytedanceJob.id,
                companyName: bytedanceJob.companyName,
                jobTitle: bytedanceJob.position,
                date: calendar.date(byAdding: .day, value: -5, to: now)!,
                startTime: "14:00",
                endTime: "15:00",
                location: "视频面试 - 飞书会议",
                type: .video,
                status: .completed,
                customTypeName: "一面（产品思维）",
                notes: "聊了产品方法论和过往项目经验，面试官是产品总监",
                result: .success,
                feedback: "整体表现不错，逻辑清晰，等待二面通知"
            ))
            
            // 即将到来的二面（3天后）
            interviews.append(Interview(
                jobId: bytedanceJob.id,
                companyName: bytedanceJob.companyName,
                jobTitle: bytedanceJob.position,
                date: calendar.date(byAdding: .day, value: 3, to: now)!,
                startTime: "10:00",
                endTime: "11:30",
                location: "北京字节跳动总部 - 方恒时尚中心B座",
                type: .onsite,
                status: .scheduled,
                customTypeName: "二面（业务面）",
                notes: "需要准备产品案例分析，可能会有白板设计环节"
            ))
        }
        
        // 为"蔚来汽车"添加面试（7天后）
        if let nioJob = jobs.first(where: { $0.companyName == "蔚来汽车" }) {
            interviews.append(Interview(
                jobId: nioJob.id,
                companyName: nioJob.companyName,
                jobTitle: nioJob.position,
                date: calendar.date(byAdding: .day, value: 7, to: now)!,
                startTime: "15:00",
                endTime: "16:00",
                location: "腾讯会议 - 会议号稍后发送",
                type: .video,
                status: .scheduled,
                customTypeName: "设计主管面",
                notes: "准备作品集讲解PPT，重点展示车载UI相关项目"
            ))
        }
        
        // 为"宝洁"添加已完成的面试（6天前）
        if let pgJob = jobs.first(where: { $0.companyName == "宝洁" }) {
            interviews.append(Interview(
                jobId: pgJob.id,
                companyName: pgJob.companyName,
                jobTitle: pgJob.position,
                date: calendar.date(byAdding: .day, value: -6, to: now)!,
                startTime: "14:00",
                endTime: "15:30",
                location: "广州宝洁总部 - 珠江新城",
                type: .onsite,
                status: .completed,
                customTypeName: "终面（VP面）",
                notes: "与VP聊了品牌战略和职业规划",
                result: .failure,
                feedback: "行业经验不足，建议先积累快消行业经验"
            ))
        }
        
        // 为"招商银行"添加即将到来的面试（10天后）
        if let cmbJob = jobs.first(where: { $0.companyName == "招商银行" }) {
            interviews.append(Interview(
                jobId: cmbJob.id,
                companyName: cmbJob.companyName,
                jobTitle: cmbJob.position,
                date: calendar.date(byAdding: .day, value: 10, to: now)!,
                startTime: "09:30",
                endTime: "10:30",
                location: "深圳招商银行大厦",
                type: .onsite,
                status: .scheduled,
                customTypeName: "一面（技术面）",
                notes: "准备SQL和Python相关的技术问题"
            ))
        }
        
        // 为"新东方"添加已完成的面试（2天前）
        if let xdfJob = jobs.first(where: { $0.companyName == "新东方" }) {
            interviews.append(Interview(
                jobId: xdfJob.id,
                companyName: xdfJob.companyName,
                jobTitle: xdfJob.position,
                date: calendar.date(byAdding: .day, value: -2, to: now)!,
                startTime: "11:00",
                endTime: "12:00",
                location: "广州新东方学校 - 天河校区",
                type: .onsite,
                status: .completed,
                customTypeName: "HR终面",
                notes: "谈薪资和入职时间",
                result: .success,
                feedback: "面试顺利，已发放Offer"
            ))
        }
        
        return interviews
    }
    
    // MARK: - 检查是否有示例数据
    
    static func hasSampleData(in jobs: [Job]) -> Bool {
        // 检查是否有任何示例公司的数据
        return jobs.contains { sampleCompanies.contains($0.companyName) }
    }
    
    // MARK: - 获取示例数据Job IDs（用于清除）
    
    static func getSampleJobIds(from jobs: [Job]) -> [UUID] {
        return jobs.filter { sampleCompanies.contains($0.companyName) }.map { $0.id }
    }
}

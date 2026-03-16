import Foundation

enum AIJobSearchStage: String, CaseIterable, Codable {
    case exploring = "exploring"
    case resumePolishing = "resume_polishing"
    case activeApplying = "active_applying"
    case interviewPreparing = "interview_preparing"
    case waitingResults = "waiting_results"
    case decisionComparing = "decision_comparing"

    var displayName: String {
        switch self {
        case .exploring:
            return "起步探索期"
        case .resumePolishing:
            return "简历打磨期"
        case .activeApplying:
            return "集中投递期"
        case .interviewPreparing:
            return "面试准备期"
        case .waitingResults:
            return "结果等待期"
        case .decisionComparing:
            return "决策比较期"
        }
    }

    var strategyHint: String {
        switch self {
        case .exploring:
            return "先定方向，再完成第一轮职位筛选。"
        case .resumePolishing:
            return "先把简历改到可投，再扩大投递。"
        case .activeApplying:
            return "保持投递节奏，优先跟进高潜机会。"
        case .interviewPreparing:
            return "围绕近期面试做针对性准备与复盘。"
        case .waitingResults:
            return "稳住节奏，持续跟进并准备保底方案。"
        case .decisionComparing:
            return "把多个机会拉到同一标准下比较后决策。"
        }
    }

    static func fromStoredStage(_ value: String?) -> AIJobSearchStage {
        guard let value else { return .exploring }
        if let exact = AIJobSearchStage(rawValue: value) {
            return exact
        }

        switch value {
        case "刚开始找工作":
            return .exploring
        case "已投递":
            return .activeApplying
        case "面试中":
            return .interviewPreparing
        case "已拿 Offer":
            return .decisionComparing
        case "起步探索期":
            return .exploring
        case "简历打磨期":
            return .resumePolishing
        case "集中投递期":
            return .activeApplying
        case "面试准备期":
            return .interviewPreparing
        case "结果等待期":
            return .waitingResults
        case "决策比较期":
            return .decisionComparing
        default:
            return .exploring
        }
    }

    static func infer(
        jobIntention: JobIntention?,
        jobs: [Job],
        interviews: [Interview],
        resumes: [Resume]
    ) -> AIJobSearchStage {
        let activeJobs = jobs.filter { !$0.isArchived }
        let offerCount = activeJobs.filter { $0.status == .offer }.count
        let interviewingCount = activeJobs.filter { $0.status == .interviewing }.count
        let appliedCount = activeJobs.filter { $0.status == .applied }.count
        let totalAppliedLikeCount = activeJobs.filter { $0.status != .wishlist && $0.status != .rejected }.count

        let hasUpcomingInterview = interviews.contains { interview in
            interview.status == .scheduled || interview.status == .rescheduled
        }
        let hasWaitingInterviewResult = interviews.contains { interview in
            interview.status == .completed
        }

        if offerCount >= 2 || (offerCount >= 1 && (hasUpcomingInterview || interviewingCount > 0)) {
            return .decisionComparing
        }

        if hasUpcomingInterview || interviewingCount > 0 {
            return .interviewPreparing
        }

        if offerCount == 1 || hasWaitingInterviewResult {
            return .waitingResults
        }

        if totalAppliedLikeCount >= 3 || appliedCount >= 2 {
            return .activeApplying
        }

        let hasResume = !resumes.isEmpty
        let hasIntent = (jobIntention?.position.isEmpty == false) || !(jobIntention?.workCities.isEmpty ?? true)
        if hasResume || hasIntent || totalAppliedLikeCount > 0 {
            return .resumePolishing
        }

        return .exploring
    }
}

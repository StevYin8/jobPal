import Foundation

enum MembershipPolicy {
    static let freeActiveJobLimit = 20
    static let freeInterviewLimitPerJob = 2
    static let freeResumeLimit = 1
    static let freeMonthlyAICallLimit = 15

    static func isPro(isSubscriptionActive: Bool) -> Bool {
        isSubscriptionActive
    }

    static func activeJobCount(_ jobs: [Job]) -> Int {
        jobs.filter { !$0.isArchived }.count
    }

    static func canAddJob(jobs: [Job], isSubscriptionActive: Bool) -> Bool {
        isPro(isSubscriptionActive: isSubscriptionActive) || activeJobCount(jobs) < freeActiveJobLimit
    }

    static func remainingJobCount(jobs: [Job], isSubscriptionActive: Bool) -> Int {
        guard !isPro(isSubscriptionActive: isSubscriptionActive) else { return -1 }
        return max(0, freeActiveJobLimit - activeJobCount(jobs))
    }

    static func canAddInterview(interviews: [Interview], forJobId jobId: UUID, isSubscriptionActive: Bool) -> Bool {
        guard !isPro(isSubscriptionActive: isSubscriptionActive) else { return true }
        return interviews.filter { $0.jobId == jobId }.count < freeInterviewLimitPerJob
    }

    static func canAddResume(resumes: [Resume], isSubscriptionActive: Bool) -> Bool {
        isPro(isSubscriptionActive: isSubscriptionActive) || resumes.count < freeResumeLimit
    }

    static func remainingResumeCount(resumes: [Resume], isSubscriptionActive: Bool) -> Int {
        guard !isPro(isSubscriptionActive: isSubscriptionActive) else { return -1 }
        return max(0, freeResumeLimit - resumes.count)
    }

    static var jobLimitDescription: String {
        "最多\(freeActiveJobLimit)个"
    }

    static var interviewLimitDescription: String {
        "每职位\(freeInterviewLimitPerJob)个"
    }

    static var resumeLimitDescription: String {
        "\(freeResumeLimit)个简历"
    }

    static var aiLimitDescription: String {
        "每月\(freeMonthlyAICallLimit)次"
    }
}

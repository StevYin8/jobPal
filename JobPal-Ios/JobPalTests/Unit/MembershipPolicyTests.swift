import Foundation
import Testing
@testable import JobPal

struct MembershipPolicyTests {

    @Test("免费版额度与后端会员策略保持一致")
    func freeLimitConstantsMatchBackendPolicy() {
        #expect(MembershipPolicy.freeActiveJobLimit == 20)
        #expect(MembershipPolicy.freeInterviewLimitPerJob == 2)
        #expect(MembershipPolicy.freeResumeLimit == 1)
        #expect(MembershipPolicy.freeMonthlyAICallLimit == 15)
    }

    @Test("归档职位不占免费版活跃职位额度")
    func archivedJobsDoNotCountTowardFreeJobLimit() {
        var jobs = (0..<MembershipPolicy.freeActiveJobLimit).map {
            Job(companyName: "Company \($0)", position: "Role \($0)", salary: "")
        }
        jobs[0].isArchived = true

        #expect(MembershipPolicy.activeJobCount(jobs) == MembershipPolicy.freeActiveJobLimit - 1)
        #expect(MembershipPolicy.canAddJob(jobs: jobs, isSubscriptionActive: false))
    }

    @Test("免费版面试额度按职位单独计算")
    func freeInterviewLimitIsPerJob() {
        let firstJobId = UUID()
        let secondJobId = UUID()
        let interviews = [
            makeInterview(jobId: firstJobId),
            makeInterview(jobId: firstJobId),
            makeInterview(jobId: secondJobId)
        ]

        #expect(!MembershipPolicy.canAddInterview(interviews: interviews, forJobId: firstJobId, isSubscriptionActive: false))
        #expect(MembershipPolicy.canAddInterview(interviews: interviews, forJobId: secondJobId, isSubscriptionActive: false))
    }

    @Test("Pro 状态解除职位和简历免费版限制")
    func proStatusUnlocksFreeLimits() {
        let jobs = (0..<MembershipPolicy.freeActiveJobLimit).map {
            Job(companyName: "Company \($0)", position: "Role \($0)", salary: "")
        }
        let resumes = [
            Resume(name: "Resume", lastUpdated: Date(), fileType: "pdf", fileSize: "1 MB")
        ]

        #expect(!MembershipPolicy.canAddJob(jobs: jobs, isSubscriptionActive: false))
        #expect(!MembershipPolicy.canAddResume(resumes: resumes, isSubscriptionActive: false))
        #expect(MembershipPolicy.canAddJob(jobs: jobs, isSubscriptionActive: true))
        #expect(MembershipPolicy.canAddResume(resumes: resumes, isSubscriptionActive: true))
    }

    private func makeInterview(jobId: UUID) -> Interview {
        Interview(
            jobId: jobId,
            companyName: "Company",
            jobTitle: "Role",
            date: Date(),
            startTime: "10:00",
            endTime: "11:00",
            location: "Remote",
            type: .ability,
            customTypeName: "",
            notes: ""
        )
    }
}

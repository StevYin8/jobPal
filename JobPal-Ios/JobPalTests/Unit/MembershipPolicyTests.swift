import Foundation
import Testing
@testable import JobPal

struct MembershipPolicyTests {

    @Test("离线免费版支持五个活跃职位和一份简历")
    func freeLimits() {
        #expect(MembershipPolicy.freeActiveJobLimit == 5)
        #expect(MembershipPolicy.freeResumeLimit == 1)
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

}

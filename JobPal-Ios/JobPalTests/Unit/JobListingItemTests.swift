import Foundation
import Testing
@testable import JobPal

struct JobListingItemTests {

    @Test("发现页发布时间超过一周后统一显示一周前")
    func formattedPubDateCapsOlderJobsAtOneWeek() {
        let job = makeJob(pubDate: Calendar.current.date(byAdding: .day, value: -8, to: Date()))

        #expect(job.formattedPubDate == "一周前")
    }

    @Test("发现页发布时间一周内保持按天展示")
    func formattedPubDateKeepsRecentDayGranularity() {
        let job = makeJob(pubDate: Calendar.current.date(byAdding: .day, value: -6, to: Date()))

        #expect(job.formattedPubDate == "6天前")
    }

    @Test("发现页发布时间不足一天时保持细粒度展示")
    func formattedPubDateKeepsHourGranularity() {
        let job = makeJob(pubDate: Calendar.current.date(byAdding: .hour, value: -2, to: Date()))

        #expect(job.formattedPubDate == "2小时前")
    }

    private func makeJob(pubDate: Date?) -> JobListingItem {
        JobListingItem(
            id: 1,
            title: "iOS 工程师",
            company: "JobPal",
            city: ["上海"],
            salaryMin: 30000,
            salaryMax: 45000,
            salaryRaw: nil,
            isRemote: false,
            tags: nil,
            skills: nil,
            source: "boss",
            url: "https://example.com/jobs/1",
            pubDate: pubDate,
            createdAt: nil,
            experienceRequired: "3年+",
            educationRequired: "本科",
            companySize: "100-499人",
            matchScore: nil,
            scoreDetails: nil,
            cityPriority: nil,
            matchReasons: nil
        )
    }
}

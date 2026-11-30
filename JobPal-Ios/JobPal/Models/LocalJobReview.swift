import Foundation

struct LocalJobReview {
    enum Metric: String, CaseIterable, Identifiable {
        case applied, reply, interview, offer
        var id: String { rawValue }
        var title: String { "tracker.design.analytics.metric.\(rawValue)".localized }
        var recordsTitle: String { "tracker.design.analytics.records.\(rawValue)".localized }
    }

    struct Activity: Identifiable {
        let id: UUID
        let job: Job
        let date: Date
        var interview: Interview?
    }

    struct Bin: Identifiable {
        let range: DateInterval
        let activities: [Activity]
        var id: Date { range.start }
    }

    let snapshot: LocalAnalyticsSnapshot
    let allInterviews: [Interview]
    let calendar: Calendar
    let range: DateInterval
    let period: Int
    private let allEvents: [UUID: [ApplicationEvent]]

    init(snapshot: LocalAnalyticsSnapshot, allInterviews: [Interview], days: Int) {
        let calendar = snapshot.calendar
        let start = calendar.date(byAdding: .day, value: 1 - days, to: snapshot.today) ?? snapshot.today
        let end = calendar.date(byAdding: .day, value: 1, to: snapshot.today) ?? snapshot.today
        let validIDs = Set(snapshot.jobs.map(\.id))
        self.snapshot = snapshot
        self.allInterviews = allInterviews.filter { validIDs.contains($0.jobId) }
        self.calendar = calendar
        self.range = DateInterval(start: start, end: end)
        self.period = days
        self.allEvents = Dictionary(uniqueKeysWithValues: snapshot.jobs.map {
            ($0.id, ApplicationEventReducer.activeEvents($0.applicationEvents))
        })
    }

    var cohort: [Job] { snapshot.jobs.filter { $0.applicationDate.map { contains($0, in: range) } ?? false } }

    func activity(_ metric: Metric) -> [Activity] {
        activities(metric, including: snapshot.jobs, in: range)
    }

    func bins(for metric: Metric) -> [Bin] {
        let records = activity(metric)
        let stride = period == 7 ? 1 : 7
        return Swift.stride(from: 0, to: period, by: stride).compactMap { offset in
            guard let start = calendar.date(byAdding: .day, value: offset, to: range.start),
                  let end = calendar.date(byAdding: .day, value: min(period, offset + stride), to: range.start) else { return nil }
            let slice = DateInterval(start: start, end: end)
            return Bin(range: slice, activities: records.filter { contains($0.date, in: slice) })
        }
    }

    func conversion(_ metric: Metric, for jobs: [Job]) -> [Activity] {
        var seen = Set<UUID>()
        let records = activities(metric, including: jobs, in: nil).sorted { $0.date > $1.date }
        return records.filter { seen.insert($0.job.id).inserted }
    }

    func canceledInterviews(in interval: DateInterval) -> Int {
        allInterviews.filter { $0.status == .canceled && contains($0.date, in: interval) }.count
    }

    func canceledInterviews(for cohort: [Job]) -> Int {
        let jobs = Dictionary(uniqueKeysWithValues: cohort.map { ($0.id, $0) })
        return allInterviews.filter {
            guard let job = jobs[$0.jobId], $0.status == .canceled else { return false }
            return matches($0.date, job: job, window: nil)
        }.count
    }

    private func activities(_ metric: Metric, including jobs: [Job], in window: DateInterval?) -> [Activity] {
        let jobsByID = Dictionary(uniqueKeysWithValues: jobs.map { ($0.id, $0) })
        if metric == .interview {
            return allInterviews.compactMap { interview in
                guard let job = jobsByID[interview.jobId], interview.status != .canceled,
                      matches(interview.date, job: job, window: window) else { return nil }
                return Activity(id: interview.id, job: job, date: interview.date, interview: interview)
            }.sorted { $0.date > $1.date }
        }
        return jobs.compactMap { job in
            let events = allEvents[job.id] ?? []
            let dates: [Date]
            switch metric {
            case .applied: dates = job.applicationDate.map { [$0] } ?? []
            case .reply: dates = events.filter { $0.sourceType == .confirmedMail && $0.eventType != .note }.map(\.occurredAt)
            case .offer:
                let offers = events.filter { ($0.stage ?? $0.eventType.projectedStage) == .offer }.map(\.occurredAt)
                let legacy = job.detailedStage == .offer ? job.statusUpdatedAt : nil
                dates = offers.isEmpty ? legacy.map { [$0] } ?? [] : offers
            case .interview: dates = []
            }
            guard let date = dates.filter({ matches($0, job: job, window: window) }).min() else { return nil }
            return Activity(id: job.id, job: job, date: date)
        }.sorted { $0.date > $1.date }
    }

    private func matches(_ date: Date, job: Job, window: DateInterval?) -> Bool {
        if let window { return contains(date, in: window) }
        return date >= (job.applicationDate ?? .distantPast) && date < range.end
    }

    private func contains(_ date: Date, in interval: DateInterval) -> Bool {
        date >= interval.start && date < interval.end
    }

    func endsOn(_ interval: DateInterval) -> Date {
        calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
    }
}

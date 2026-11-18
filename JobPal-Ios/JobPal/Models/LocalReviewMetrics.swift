import Foundation

/// Historical activity is never inferred from today's status or record creation date.
enum LocalReviewMetrics {
    static func jobs(_ jobs: [Job], entering stages: Set<ApplicationStage>, from start: Date, through end: Date) -> [Job] {
        var seen = Set<UUID>()
        return jobs.filter { job in
            guard seen.insert(job.id).inserted else { return false }
            let events = job.applicationEvents.filter { $0.applicationID == job.id }
            // Corrections and reversals must not leave the original event counted.
            let replaced = Set(events.compactMap(\.supersedesEventID) + events.compactMap(\.reversesEventID))
            return events.contains { event in
                !replaced.contains(event.id) && event.reversesEventID == nil && event.sourceType != .migration && event.eventType != .interviewRescheduled &&
                event.occurredAt >= start && event.occurredAt <= end &&
                (event.stage ?? event.eventType.projectedStage).map { stages.contains($0) } == true
            }
        }
    }
    static func applications(_ jobs: [Job], from start: Date, through end: Date) -> [Job] {
        let eventIDs = Set(Self.jobs(jobs, entering: [.applied], from: start, through: end).map(\.id))
        var seen = Set<UUID>()
        return jobs.filter { job in
            seen.insert(job.id).inserted && (eventIDs.contains(job.id) || job.applicationDate.map { $0 >= start && $0 <= end } == true)
        }
    }
}

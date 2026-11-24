import Foundation

/// Historical activity is never inferred from today's status or record creation date.
enum LocalReviewMetrics {
    struct ApplicationDay: Identifiable {
        let date: Date
        let jobs: [Job]
        var id: Date { date }
    }

    /// Only real activity dates are considered; empty days are not fabricated.
    static func applicationDays(_ jobs: [Job], from start: Date, through end: Date, calendar: Calendar = .current) -> [ApplicationDay] {
        let dates = jobs.flatMap { job in
            job.applicationEvents.map(\.occurredAt) + [job.applicationDate].compactMap { $0 }
        }.filter { $0 >= start && $0 <= end }
        return Set(dates.map { calendar.startOfDay(for: $0) }).sorted().compactMap { day in
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let records = applications(jobs, from: max(day, start), through: min(Date(timeIntervalSinceReferenceDate: next.timeIntervalSinceReferenceDate.nextDown), end))
            return records.isEmpty ? nil : ApplicationDay(date: day, jobs: records)
        }
    }

    static let interviewStages: Set<ApplicationStage> = [.interview, .firstRound, .secondRound, .finalRound, .groupInterview]

    /// Stage-entry activity, not scheduled/attended interview counts or reschedules.
    static func interviewDays(_ jobs: [Job], from start: Date, through end: Date, calendar: Calendar = .current) -> [ApplicationDay] {
        let dates = jobs.flatMap { $0.applicationEvents.map(\.occurredAt) }.filter { $0 >= start && $0 <= end }
        return Set(dates.map { calendar.startOfDay(for: $0) }).sorted().compactMap { day in
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let records = Self.jobs(jobs, entering: interviewStages, from: max(day, start),
                                    through: min(Date(timeIntervalSinceReferenceDate: next.timeIntervalSinceReferenceDate.nextDown), end))
            return records.isEmpty ? nil : ApplicationDay(date: day, jobs: records)
        }
    }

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
    static func pendingJobs(_ jobs: [Job], interviews: [Interview], now: Date, calendar: Calendar = .current) -> [Job] {
        guard let end = calendar.date(byAdding: .day, value: 7, to: now) else { return [] }
        let scheduledJobIDs = Set(interviews.filter {
            ($0.status == .scheduled || $0.status == .rescheduled) && $0.date <= end
        }.map(\.jobId))
        var seen = Set<UUID>()
        return jobs.filter { job in
            guard !job.isArchived, seen.insert(job.id).inserted else { return false }
            return scheduledJobIDs.contains(job.id) || job.nextAction.map {
                !$0.isCompleted && $0.dueAt.map { $0 <= end } == true
            } == true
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

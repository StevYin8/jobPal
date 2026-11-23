import SwiftUI

struct LocalReviewView: View {
    @EnvironmentObject private var manager: DataManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var days = 7
    @State private var staleDays = 14
    @State private var adding = false
    private var start: Date { days == 0 ? .distantPast : Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date()))! }
    private var active: [Job] { manager.jobs.filter { !$0.isArchived } }
    private func events(_ stages: Set<ApplicationStage>) -> [Job] {
        LocalReviewMetrics.jobs(manager.jobs, entering: stages, from: start, through: Date())
    }
    private var applications: [Job] {
        LocalReviewMetrics.applications(manager.jobs, from: start, through: Date())
    }
    private var actions: [Job] {
        LocalReviewMetrics.pendingJobs(manager.jobs, interviews: manager.interviews, now: Date())
    }
    var body: some View {
        List {
            Section {
                Text("review.title".localized).font(.largeTitle.bold())
                if dynamicTypeSize.isAccessibilitySize {
                    periodPicker.pickerStyle(.navigationLink)
                        .accessibilityIdentifier("tracker.review.period")
                } else {
                    periodPicker.pickerStyle(.segmented)
                        .accessibilityIdentifier("tracker.review.period")
                }
                Text(days == 0 ? "review.all.history".localized(with: reviewDate(Date())) : "\(reviewDate(start)) – \(reviewDate(Date()))")
                    .font(.caption).foregroundStyle(Color.secondaryText)
            }
            if manager.jobs.isEmpty {
                Section {
                    JoJoCompanionCard(pose: .welcome, title: "review.empty.title".localized, message: "review.empty.message".localized, actionTitle: "review.empty.add".localized) { adding = true }
                }
            } else {
                if applications.isEmpty && events(LocalReviewMetrics.interviewStages).isEmpty && events([.offer]).isEmpty {
                    Section {
                        Text(!active.isEmpty && active.allSatisfy { $0.detailedStage == .saved }
                             ? "review.saved.hint".localized(with: active.count)
                             : "review.history.insufficient".localized)
                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                } else {
                Section {
                    records("review.activity.applied".localized, applications, id: "activity.applied")
                    records("review.activity.interview".localized, events(LocalReviewMetrics.interviewStages), id: "activity.interview")
                    records("review.activity.offer".localized, events([.offer]), id: "activity.offer")
                    Text("review.activity.explanation".localized)
                        .font(.caption).foregroundStyle(Color.secondaryText)
                } header: {
                    Text("review.activity.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
                Section {
                    let activity = LocalReviewMetrics.applicationDays(manager.jobs, from: start, through: Date())
                    if activity.isEmpty {
                        Text("review.applications.empty".localized).foregroundStyle(Color.secondaryText)
                    } else {
                        ForEach(activity) { day in
                            NavigationLink { jobList(reviewDate(day.date), day.jobs) } label: {
                                VStack(alignment: .leading) {
                                    countLabel(reviewDate(day.date), count: day.jobs.count)
                                    ProgressView(value: Double(day.jobs.count), total: Double(activity.map { $0.jobs.count }.max() ?? 1))
                                        .tint(.primaryAccent)
                                }
                                .contentShape(Rectangle())
                            }
                        }
                        Text("review.applications.explanation".localized)
                            .font(.caption).foregroundStyle(Color.secondaryText)
                    }
                } header: {
                    Text("review.applications.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
                Section {
                    let activity = LocalReviewMetrics.interviewDays(manager.jobs, from: start, through: Date())
                    if activity.isEmpty {
                        Text("review.interviews.empty".localized).foregroundStyle(Color.secondaryText)
                    } else {
                        ForEach(activity) { day in
                            NavigationLink { jobList(reviewDate(day.date), day.jobs) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    countLabel(reviewDate(day.date), count: day.jobs.count)
                                    ProgressView(value: Double(day.jobs.count), total: Double(activity.map { $0.jobs.count }.max() ?? 1)).tint(.primaryAccent)
                                }
                                .contentShape(Rectangle())
                            }
                        }
                        Text("review.interviews.explanation".localized)
                            .font(.caption).foregroundStyle(Color.secondaryText)
                    }
                } header: {
                    Text("review.interviews.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
                }
                Section {
                    if actions.isEmpty { Text("review.next.empty".localized).foregroundStyle(Color.secondaryText) }
                    ForEach(actions) { job in
                        NavigationLink { JobDetailView(job: job) } label: {
                            VStack(alignment: .leading) {
                                Text(job.companyName + " · " + job.position)
                                if let action = job.nextAction, !action.isCompleted {
                                    Text(action.title).font(.subheadline)
                                }
                                Text("review.next.detail".localized).font(.caption).foregroundStyle(Color.secondaryText)
                            }
                        }
                    }
                } header: {
                    Text("review.next.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
                Section {
                    ForEach(ApplicationStage.allCases) { stage in
                        let jobs = active.filter { $0.detailedStage == stage }
                        if !jobs.isEmpty {
                            NavigationLink { jobList(stage.displayName, jobs) } label: {
                                VStack(alignment: .leading) {
                                    countLabel(stage.displayName, count: jobs.count)
                                    ProgressView(value: Double(jobs.count), total: Double(max(active.count, 1))).tint(.primaryAccent)
                                }
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("tracker.review.distribution." + stage.rawValue)
                            .accessibilityValue("review.records.count".localized(with: jobs.count))
                        }
                    }
                } header: {
                    Text("review.distribution.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
                Section {
                    Picker(selection: $staleDays) {
                        Text("review.revisit.fortnight".localized).tag(14)
                        Text("review.revisit.month".localized).tag(30)
                    } label: {
                        Text("review.revisit.days".localized)
                            .font(.body)
                            .foregroundStyle(Color.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .pickerStyle(.navigationLink)
                    records("review.revisit.stale".localized, active.filter { ($0.statusUpdatedAt ?? $0.createdAt) < Calendar.current.date(byAdding: .day, value: -staleDays, to: Date())! })
                    records("review.revisit.feedback".localized, active.filter { job in
                        manager.interviews.contains { $0.jobId == job.id && $0.status == .completed && $0.date <= Date() && ($0.feedback?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
                    })
                    Text("review.revisit.explanation".localized).font(.caption).foregroundStyle(Color.secondaryText)
                } header: {
                    Text("review.revisit.title".localized)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondaryText)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden).background(Color.background)
        .sheet(isPresented: $adding) { NavigationView { AddJobView() } }
    }
    private var periodPicker: some View {
        Picker(selection: $days) {
            Text("review.period.week".localized).tag(7)
            Text("review.period.month".localized).tag(30)
            Text("review.period.all".localized).tag(0)
        } label: {
            Text("review.period".localized)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reviewDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .numeric, time: .omitted)
            .locale(Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)))
    }
    private func records(_ title: String, _ jobs: [Job], id: String? = nil) -> some View {
        NavigationLink { jobList(title, jobs) } label: {
            countLabel(title, count: jobs.count)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("tracker.review." + (id ?? title))
        .accessibilityValue("review.records.count".localized(with: jobs.count))
    }

    private func countLabel(_ title: String, count: Int) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(title)
                .foregroundStyle(Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(count, format: .number)
                .monospacedDigit()
                .foregroundStyle(Color.secondaryText)
        }
        .font(.body)
    }
    private func jobList(_ title: String, _ jobs: [Job]) -> some View {
        List {
            if jobs.isEmpty { Text("review.list.empty".localized).foregroundStyle(Color.secondaryText) }
            ForEach(jobs) { job in
                NavigationLink { JobDetailView(job: job) } label: {
                    VStack(alignment: .leading) {
                        Text(job.companyName).font(.headline)
                        Text(job.position)
                        if job.isArchived { Text("review.archived".localized).font(.caption).accessibilityIdentifier("tracker.review.archived") }
                    }
                }
                .accessibilityIdentifier("tracker.review.job." + job.id.uuidString)
            }
        }.navigationTitle(title)
    }
}

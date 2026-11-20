import SwiftUI

struct LocalReviewView: View {
    @EnvironmentObject private var manager: DataManager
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
                Text("求职复盘").font(.largeTitle.bold())
                Picker("周期", selection: $days) {
                    Text("近7天").tag(7); Text("近30天").tag(30); Text("全部").tag(0)
                }.pickerStyle(.segmented).accessibilityIdentifier("tracker.review.period")
                Text(days == 0 ? "全部已记录历史，截至 \(Date().formatted(date: .numeric, time: .omitted))" : "\(start.formatted(date: .numeric, time: .omitted)) – \(Date().formatted(date: .numeric, time: .omitted))")
                    .font(.caption).foregroundStyle(Color.secondaryText)
            }
            if manager.jobs.isEmpty {
                Section {
                    JoJoCompanionCard(pose: .welcome, title: "第一份记录，从这里开始", message: "离线记录机会，再回来回顾真实进展。", actionTitle: "添加求职记录") { adding = true }
                }
            } else {
                if applications.isEmpty && events(LocalReviewMetrics.interviewStages).isEmpty && events([.offer]).isEmpty {
                    Section {
                        Text(!active.isEmpty && active.allSatisfy { $0.detailedStage == .saved }
                             ? "\(active.count) 条收藏；记录投递后，再来看进展。"
                             : "历史记录不足；只统计有日期的真实活动。")
                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                } else {
                Section("周期活动 · 含归档，按职位去重") {
                    records("新增投递", applications, id: "activity.applied")
                    records("进入面试", events(LocalReviewMetrics.interviewStages), id: "activity.interview")
                    records("收到Offer", events([.offer]), id: "activity.offer")
                    Text("仅使用投递日期与真实阶段事件；没有可靠时间的旧记录不补算。历史记录不足时不计算转化率。")
                        .font(.caption).foregroundStyle(Color.secondaryText)
                }
                Section("投递活动 · 按日、职位去重，含归档") {
                    let activity = LocalReviewMetrics.applicationDays(manager.jobs, from: start, through: Date())
                    if activity.isEmpty {
                        Text("历史记录不足，暂无可靠投递活动").foregroundStyle(Color.secondaryText)
                    } else {
                        ForEach(activity) { day in
                            NavigationLink { jobList(day.date.formatted(date: .numeric, time: .omitted), day.jobs) } label: {
                                VStack(alignment: .leading) {
                                    HStack {
                                        Text(day.date.formatted(date: .numeric, time: .omitted))
                                        Spacer()
                                        Text("\(day.jobs.count)").monospacedDigit()
                                    }
                                    ProgressView(value: Double(day.jobs.count), total: Double(activity.map { $0.jobs.count }.max() ?? 1))
                                        .tint(.primaryAccent)
                                }
                            }
                        }
                        Text("只显示有真实投递的日期；同一职位跨日再次投递可在各日出现，不等于周期独立职位总数。")
                            .font(.caption).foregroundStyle(Color.secondaryText)
                    }
                }
                Section("进入面试活动 · 按日、职位去重，含归档") {
                    let activity = LocalReviewMetrics.interviewDays(manager.jobs, from: start, through: Date())
                    if activity.isEmpty {
                        Text("暂无可靠的面试阶段进入记录").foregroundStyle(Color.secondaryText)
                    } else {
                        ForEach(activity) { day in
                            NavigationLink { jobList(day.date.formatted(date: .numeric, time: .omitted), day.jobs) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack { Text(day.date.formatted(date: .numeric, time: .omitted)); Spacer(); Text("\(day.jobs.count)").monospacedDigit() }
                                    ProgressView(value: Double(day.jobs.count), total: Double(activity.map { $0.jobs.count }.max() ?? 1)).tint(.primaryAccent)
                                }
                            }
                        }
                        Text("统计真实进入面试阶段的职位，不把安排等同于参加；改期不算新增进入。")
                            .font(.caption).foregroundStyle(Color.secondaryText)
                    }
                }
                }
                Section("接下来要做 · 逾期与未来7天") {
                    if actions.isEmpty { Text("暂无有截止时间的待办或面试").foregroundStyle(Color.secondaryText) }
                    ForEach(actions) { job in
                        NavigationLink { JobDetailView(job: job) } label: {
                            VStack(alignment: .leading) {
                                Text(job.companyName + " · " + job.position)
                                if let action = job.nextAction, !action.isCompleted {
                                    Text(action.title).font(.subheadline)
                                }
                                Text("进入详情完成、改期或查看面试").font(.caption).foregroundStyle(Color.secondaryText)
                            }
                        }
                    }
                }
                Section("机会分布 · 当前未归档快照") {
                    ForEach(ApplicationStage.allCases) { stage in
                        let jobs = active.filter { $0.detailedStage == stage }
                        if !jobs.isEmpty {
                            NavigationLink { jobList(stage.displayName, jobs) } label: {
                                VStack(alignment: .leading) {
                                    HStack { Text(stage.displayName); Spacer(); Text("\(jobs.count)") }
                                    ProgressView(value: Double(jobs.count), total: Double(max(active.count, 1))).tint(.primaryAccent)
                                }
                            }
                            .accessibilityIdentifier("tracker.review.distribution." + stage.rawValue)
                            .accessibilityValue("\(jobs.count) 条记录")
                        }
                    }
                }
                Section("值得回看 · 未归档") {
                    Picker("未更新天数", selection: $staleDays) {
                        Text("14天").tag(14); Text("30天").tag(30)
                    }
                    records("长期未更新", active.filter { ($0.statusUpdatedAt ?? $0.createdAt) < Calendar.current.date(byAdding: .day, value: -staleDays, to: Date())! })
                    records("面试结束后未复盘", active.filter { job in
                        manager.interviews.contains { $0.jobId == job.id && $0.status == .completed && $0.date <= Date() && ($0.feedback?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
                    })
                    Text("未更新不代表企业拒绝。进入详情回顾面试与记录。").font(.caption).foregroundStyle(Color.secondaryText)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden).background(Color.background)
        .sheet(isPresented: $adding) { NavigationView { AddJobView() } }
    }
    private func records(_ title: String, _ jobs: [Job], id: String? = nil) -> some View {
        NavigationLink { jobList(title, jobs) } label: {
            HStack { Text(title); Spacer(); Text("\(jobs.count)").monospacedDigit().foregroundStyle(Color.secondaryText) }
        }
        .accessibilityIdentifier("tracker.review." + (id ?? title))
        .accessibilityValue("\(jobs.count) 条记录")
    }
    private func jobList(_ title: String, _ jobs: [Job]) -> some View {
        List {
            if jobs.isEmpty { Text("此口径下暂无记录").foregroundStyle(Color.secondaryText) }
            ForEach(jobs) { job in
                NavigationLink { JobDetailView(job: job) } label: {
                    VStack(alignment: .leading) {
                        Text(job.companyName).font(.headline)
                        Text(job.position)
                        if job.isArchived { Text("已归档").font(.caption).accessibilityIdentifier("tracker.review.archived") }
                    }
                }
                .accessibilityIdentifier("tracker.review.job." + job.id.uuidString)
            }
        }.navigationTitle(title)
    }
}

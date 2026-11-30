import SwiftUI

struct AnalyticsViewNew: View {
    @EnvironmentObject private var dataManager: DataManager
    @Binding var selectedTab: Int
    @State private var addingJob = false
    @State private var period = 7
    @State private var showingCalendar = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var snapshot: LocalAnalyticsSnapshot { LocalAnalyticsSnapshot(jobs: dataManager.jobs, interviews: dataManager.interviews) }

    var body: some View {
        Group {
            if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
                PublicTrackAnalyticsView()
            } else if snapshot.jobs.isEmpty || !dataManager.localReadErrors.isEmpty {
                VStack(spacing: 0) {
                    TrackerHeader(title: "review.title".localized) {}
                        .padding(.horizontal, TrackerLayout.inset)
                    localStatistics
                }
            } else if snapshot.interviews.isEmpty && snapshot.jobs.allSatisfy({ $0.detailedStage == .saved }) {
                savedOnly
            } else {
                review
            }
        }
    }

    private var savedOnly: some View {
        ScrollView {
            VStack(spacing: 14) {
                TrackerHeader(title: "review.title".localized) {}
                JoJoIllustration(pose: .rest, size: 126)
                Text("review.saved.only".localized).font(.title3.bold()).foregroundStyle(TrackerLayout.ink)
                Text(String(format: "review.saved.only.detail".localized, snapshot.jobs.count))
                    .font(.subheadline).foregroundStyle(TrackerLayout.label)
                TrackerFormAction(title: "review.saved.only.action".localized) { selectedTab = 0 }
                NavigationLink("review.more".localized) { localStatistics }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("tracker.analytics.more")
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.bottom, 16)
        }
        .background(TrackerLayout.canvas)
    }

    private var review: some View {
        let data = snapshot
        let next = data.interviews.filter {
            ($0.status == .scheduled || $0.status == .rescheduled) && ($0.scheduledStart ?? $0.date) >= Date()
        }.min { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
        let followUps = data.jobs.filter { job in
            job.detailedStage == .applied && (job.applicationDate.map {
                (data.calendar.dateComponents([.day], from: data.calendar.startOfDay(for: $0), to: data.today).day ?? 0) >= 5
            } ?? false) && !job.applicationEvents.contains(where: { $0.sourceType == .confirmedMail })
            && !data.interviews.contains(where: { $0.jobId == job.id })
        }.sorted { ($0.applicationDate ?? .distantFuture) < ($1.applicationDate ?? .distantFuture) }
        let report = LocalJobReview(snapshot: data, allInterviews: dataManager.interviews, days: period)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                TrackerHeader(title: "review.title".localized) {
                    TrackerIconButton(symbol: "calendar", title: "review.calendar".localized) { showingCalendar = true }
                }
                JobSearchSections(options: [7, 30], selection: $period, title: { "review.days.\($0)".localized },
                                  identifierPrefix: "tracker.analytics.period")

                recentMetrics(report)
                TrackerSectionHeading(title: "tracker.design.analytics.trend".localized) {}
                    .padding(.top, 10)
                TrackerReviewTrend(review: report)

                TrackerSectionHeading(title: "tracker.design.analytics.analysis".localized) {}
                    .padding(.top, 10)
                VStack(spacing: 0) {
                    NavigationLink {
                        TrackerConversionReport(review: report, resumes: dataManager.resumes)
                    } label: {
                        TrackerRow(title: "tracker.design.analytics.conversion".localized, symbol: "chart.bar",
                                   subtitle: "tracker.design.analytics.conversion.subtitle".localized)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.analytics.conversion")
                    NavigationLink {
                        TrackerDimensionReport(review: report, resumes: dataManager.resumes)
                    } label: {
                        TrackerRow(title: "tracker.design.analytics.dimensions".localized, symbol: "chart.pie",
                                   subtitle: "tracker.design.analytics.dimensions.subtitle".localized, showsDivider: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.analytics.dimensions")
                }
                .padding(.horizontal, 11)
                .modifier(TrackerPaper())

                TrackerSectionHeading(title: "review.up.next".localized) {}
                    .padding(.top, 10)
                if let next {
                    NavigationLink {
                        if let job = data.jobs.first(where: { $0.id == next.jobId }) { JobDetailView(job: job) }
                        else { InterviewDetailView(interview: next) }
                    } label: {
                        JobSearchAppointment(date: next.date, title: next.typeDisplayName,
                                             subtitle: [next.companyName, next.location].filter { !$0.isEmpty }.joined(separator: " · "),
                                             time: next.startTime)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("review.no.interview".localized).foregroundStyle(Color.secondaryText).font(.subheadline)
                }
                TrackerSectionHeading(title: "review.follow.up".localized) {}
                    .padding(.top, 14)
                if followUps.isEmpty {
                    Text("review.no.follow.up".localized).foregroundStyle(Color.secondaryText).font(.subheadline)
                }
                ForEach(followUps.prefix(3)) { job in
                    NavigationLink { JobDetailView(job: job) } label: {
                        let age = job.applicationDate.map {
                            data.calendar.dateComponents([.day], from: data.calendar.startOfDay(for: $0), to: data.today).day ?? 0
                        } ?? 0
                        TrackerRow(title: job.companyName, symbol: "clock", subtitle: "review.waiting".localized,
                                   value: String(format: "review.applied.age".localized, age))
                    }
                    .buttonStyle(.plain)
                }
                NavigationLink("interview.stats.title".localized) { InterviewStatsView() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("tracker.analytics.interviewStats")
                NavigationLink("review.more".localized) { localStatistics }
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("tracker.analytics.more")
            }
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.bottom, 16)
        }
        .background(TrackerLayout.canvas)
        .navigationTitle("review.title".localized)
        .fullScreenCover(isPresented: $showingCalendar) { CalendarView().environmentObject(dataManager) }
    }

    private func recentMetrics(_ report: LocalJobReview) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return VStack(alignment: .leading, spacing: 10) {
            layout {
                Text("review.recent".localized).font(.subheadline.bold())
                Spacer(minLength: 4)
                Text(trackerDateRange(report.range, review: report)).font(.caption).foregroundStyle(Color(hex: "DCECFF"))
            }
            layout {
                ForEach([LocalJobReview.Metric.applied, .reply, .interview]) { metric in
                    let records = report.activity(metric)
                    NavigationLink {
                        TrackerActivityRecords(title: metric.recordsTitle, summary: trackerDateRange(report.range, review: report),
                                               activities: records, showsInterviews: metric == .interview,
                                               canceledInterviews: report.canceledInterviews(in: report.range))
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(records.count.formatted()).font(.system(size: typeSize.isAccessibilitySize ? 30 : 40, weight: .bold)).monospacedDigit()
                            Text(metric == .reply ? "review.responded".localized : metric.title)
                                .font(.caption).foregroundStyle(Color(hex: "DCECFF"))
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.analytics.metric.\(metric.rawValue)")
                }
            }
        }
        .foregroundStyle(.white)
        .padding(15)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [Color(hex: "101F46"), Color(hex: "164E99")],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }

    private var localStatistics: some View {
        List {
            if !dataManager.localReadErrors.isEmpty {
                Section {
                    Label("jojo.analytics.unreadable".localized, systemImage: "exclamationmark.triangle")
                    NavigationLink("jojo.profile.backup".localized) { DataImportExportView() }
                }
            } else if snapshot.jobs.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        JoJoIllustration(pose: .thinking, size: 120)
                        Text("analytics.empty.title".localized).font(.headline)
                        Text("analytics.empty.subtitle".localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                        Button("jojo.add.record".localized) { addingJob = true }
                            .buttonStyle(.borderedProminent).accessibilityIdentifier("tracker.analytics.empty.add")
                    }
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            } else {
                Section {
                    recordLink("jojo.analytics.all".localized, filter: .all, id: "all")
                    recordLink("jojo.analytics.with.interview".localized, filter: .withInterview, id: "withInterview")
                    recordLink("jojo.analytics.completed".localized, filter: .completedInterview, id: "completed")
                    LabeledContent("jojo.analytics.interview.records".localized, value: "\(snapshot.interviews.count)")
                        .monospacedDigit()
                } header: { Text("jojo.analytics.overview".localized) } footer: {
                    Text("jojo.analytics.scope".localized)
                }
                Section {
                    ForEach(ApplicationStage.allCases) { stage in
                        recordLink(stage.displayName, filter: .stage(stage), id: stage.rawValue)
                    }
                } header: { Text("jojo.analytics.stages".localized) } footer: { Text("jojo.analytics.stages.help".localized) }
                Section {
                    ForEach(snapshot.days, id: \.self) { day in
                        NavigationLink {
                            LocalAnalyticsRecordList(title: dateLabel(day), filter: .appliedDay(day))
                        } label: {
                            LabeledContent(dateLabel(day), value: "\(snapshot.records(.appliedDay(day)).count)")
                                .monospacedDigit()
                        }
                        .accessibilityIdentifier("tracker.analytics.appliedDay.\(snapshot.days.firstIndex(of: day) ?? 0)")
                    }
                } header: { Text("jojo.analytics.recent.applications".localized) } footer: { Text("jojo.analytics.dates.help".localized) }
                Section {
                    ForEach(snapshot.days, id: \.self) { day in
                        NavigationLink {
                            LocalAnalyticsRecordList(title: dateLabel(day), filter: .interviewDay(day))
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(dateLabel(day))
                                Text(String(format: "jojo.analytics.interview.day".localized, snapshot.interviewCount(on: day), snapshot.records(.interviewDay(day)).count))
                                    .font(.subheadline).foregroundStyle(Color.secondaryText).monospacedDigit()
                            }
                        }
                        .accessibilityIdentifier("tracker.analytics.interviewDay.\(snapshot.days.firstIndex(of: day) ?? 0)")
                    }
                } header: { Text("jojo.analytics.recent.interviews".localized) } footer: { Text("jojo.analytics.interviews.help".localized) }
                if TrackerFeatureFlags.releaseCAdvancedOrganization && dataManager.isSubscriptionActive {
                    Section { AdvancedConversionDimensionsView(jobs: snapshot.jobs, resumes: dataManager.resumes) }
                }
                Section {
                    NavigationLink("interview.stats.title".localized) { InterviewStatsView() }
                        .accessibilityIdentifier("tracker.analytics.interviewStats")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("analytics.page.title".localized)
        .sheet(isPresented: $addingJob) { NavigationStack { AddJobView().environmentObject(dataManager) } }
    }

    private func dateLabel(_ day: Date) -> String {
        day.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)))
    }

    private func recordLink(_ title: String, filter: LocalAnalyticsSnapshot.Filter, id: String) -> some View {
        NavigationLink { LocalAnalyticsRecordList(title: title, filter: filter) } label: {
            LabeledContent(title, value: "\(snapshot.records(filter).count)").monospacedDigit()
        }
        .accessibilityIdentifier("tracker.analytics.records.\(id)")
    }
}

private struct LocalAnalyticsRecordList: View {
    @EnvironmentObject private var dataManager: DataManager
    let title: String
    let filter: LocalAnalyticsSnapshot.Filter
    private var records: [Job] { LocalAnalyticsSnapshot(jobs: dataManager.jobs, interviews: dataManager.interviews).records(filter) }
    var body: some View {
        List {
            if records.isEmpty { Text("jojo.analytics.no.records".localized).foregroundStyle(Color.secondaryText).accessibilityIdentifier("tracker.analytics.records.empty") }
            ForEach(records) { job in
                NavigationLink { JobDetailView(job: job) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(job.companyName).font(.headline)
                        Text(job.position).font(.body)
                        Text(job.detailedStage.displayName).font(.subheadline).foregroundStyle(Color.secondaryText)
                    }.padding(.vertical, 4)
                }
                .accessibilityIdentifier("tracker.analytics.job.\(job.id)")
            }
        }
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

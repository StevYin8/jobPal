import SwiftUI

struct TrackerReviewTrend: View {
    let review: LocalJobReview
    @State private var metric = LocalJobReview.Metric.applied
    @State private var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let bins = review.bins(for: metric)
        let selected = bins.first { $0.id == selection }
        let activity = selected?.activities ?? review.activity(metric)
        VStack(spacing: 8) {
            JobSearchSections(options: [.applied, .reply, .interview], selection: $metric, title: \.title,
                              identifierPrefix: "tracker.analytics.trend.metric")
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    ForEach(bins) { bin in
                        Button {
                            selection = selection == bin.id ? nil : bin.id
                        } label: {
                            LabeledContent(trackerDateRange(bin.range, review: review),
                                           value: bin.activities.count.formatted())
                                .padding(.vertical, 10)
                                .foregroundStyle(selection == bin.id ? TrackerLayout.blue : TrackerLayout.ink)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == bin.id ? .isSelected : [])
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 3) {
                    let peak = max(2, bins.map(\.activities.count).max() ?? 0)
                    VStack {
                        Text(peak.formatted())
                        Spacer()
                        Text("0")
                    }
                    .font(.caption).foregroundStyle(TrackerLayout.label)
                    .frame(height: 71)
                    ForEach(Array(bins.enumerated()), id: \.element.id) { index, bin in
                        Button {
                            selection = selection == bin.id ? nil : bin.id
                        } label: {
                            VStack(spacing: 3) {
                                ZStack(alignment: .bottom) {
                                    VStack { TrackerLayout.divider.frame(height: 1); Spacer(); TrackerLayout.divider.frame(height: 1) }
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(bin.activities.isEmpty ? TrackerLayout.divider : TrackerLayout.blue)
                                        .frame(width: 18, height: max(2, 62 * CGFloat(bin.activities.count) / CGFloat(peak)))
                                }
                                .frame(height: 64)
                                Text(trackerShortDate(bin.range.start)).font(.caption).minimumScaleFactor(0.7).lineLimit(1)
                            }
                            .padding(.horizontal, 1)
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(TrackerLayout.label)
                            .background(selection == bin.id ? TrackerLayout.panel : .clear, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(trackerDateRange(bin.range, review: review))
                        .accessibilityValue(bin.activities.count.formatted() + " " + metric.title)
                        .accessibilityAddTraits(selection == bin.id ? .isSelected : [])
                        .accessibilityIdentifier("tracker.analytics.trend.bin.\(index)")
                    }
                }
                .padding(.top, 5)
            }
            NavigationLink {
                TrackerActivityRecords(title: metric.recordsTitle,
                                       summary: trackerDateRange(selected?.range ?? review.range, review: review),
                                       activities: activity, showsInterviews: metric == .interview,
                                       canceledInterviews: review.canceledInterviews(in: selected?.range ?? review.range))
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(metric.title + " " + activity.count.formatted()).font(.subheadline.weight(.bold)).foregroundStyle(TrackerLayout.ink)
                        Text(trackerDateRange(selected?.range ?? review.range, review: review)).font(.caption).foregroundStyle(TrackerLayout.label)
                    }
                    Spacer()
                    Text("tracker.design.analytics.view.records".localized).font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                    TrackerChevron()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tracker.analytics.trend.records")
        }
        .padding(11)
        .modifier(TrackerPaper())
        .onChange(of: metric) { _ in selection = nil }
        .onChange(of: review.period) { _ in selection = nil }
    }
}

struct TrackerConversionReport: View {
    @Environment(\.dismiss) private var dismiss
    let review: LocalJobReview
    let resumes: [Resume]

    var body: some View {
        TrackerReportPage(title: "tracker.design.analytics.conversion".localized,
                          subtitle: trackerDateRange(review.range, review: review) + " · " + review.cohort.count.formatted(),
                          back: { dismiss() }) {
            VStack(spacing: 0) {
                ForEach(LocalJobReview.Metric.allCases) { metric in
                    let records = review.conversion(metric, for: review.cohort)
                    let total = review.cohort.count
                    let rate = total == 0 ? nil : Double(records.count) / Double(total)
                    NavigationLink {
                        TrackerActivityRecords(title: metric.recordsTitle,
                                               summary: trackerDateRange(review.range, review: review),
                                               activities: records, showsInterviews: metric == .interview,
                                               canceledInterviews: review.canceledInterviews(for: review.cohort))
                    } label: {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Text(metric.title).font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.ink)
                                Spacer()
                                Text("\(records.count)/\(total)").font(.caption).foregroundStyle(TrackerLayout.label)
                                Text(rate?.formatted(.percent.precision(.fractionLength(0))) ?? "—")
                                    .font(.subheadline.bold()).foregroundStyle(TrackerLayout.blue)
                                TrackerChevron()
                            }
                            GeometryReader { geometry in
                                Capsule().fill(TrackerLayout.control)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(TrackerLayout.accent)
                                            .frame(width: geometry.size.width * (rate ?? 0))
                                    }
                            }
                            .frame(height: 8).accessibilityHidden(true)
                        }
                        .padding(.vertical, 13)
                        .padding(.horizontal, 14)
                        .overlay(alignment: .bottom) {
                            if metric != .offer { TrackerLayout.divider.frame(height: 1) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.analytics.conversion.\(metric.rawValue)")
                }
            }
            .modifier(TrackerPaper(radius: 24))
            Text("tracker.design.analytics.conversion.help".localized)
                .font(.footnote).foregroundStyle(TrackerLayout.label)
            NavigationLink {
                TrackerDimensionReport(review: review, resumes: resumes)
            } label: {
                TrackerRow(title: "tracker.design.analytics.dimensions".localized, symbol: "chart.pie", showsDivider: false)
                    .padding(.horizontal, 11)
                    .modifier(TrackerPaper())
            }
            .buttonStyle(.plain)
        }
    }
}

struct TrackerDimensionReport: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    let review: LocalJobReview
    let resumes: [Resume]
    @State private var dimension = Dimension.source

    private enum Dimension: String, CaseIterable {
        case source, city, role, resume
        var title: String { "tracker.design.analytics.dimension.\(rawValue)".localized }
    }

    var body: some View {
        TrackerReportPage(title: "tracker.design.analytics.dimensions".localized,
                          subtitle: trackerDateRange(review.range, review: review), back: { dismiss() }) {
            JobSearchSections(options: Dimension.allCases, selection: $dimension, title: \.title,
                              identifierPrefix: "tracker.analytics.dimension")
            if dataManager.isSubscriptionActive || dimension == .city || dimension == .role {
                dimensionResults
            } else {
                Label("pro.feature.analytics".localized, systemImage: "lock")
                    .foregroundStyle(TrackerLayout.label)
                NavigationLink("pro.upgrade".localized) { SubscriptionUpgradeView() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var dimensionResults: some View {
        Group {
            if review.cohort.isEmpty {
                Text("jojo.analytics.no.records".localized).font(.subheadline).foregroundStyle(TrackerLayout.label)
            } else {
                let groups = Dictionary(grouping: review.cohort, by: groupName).sorted {
                    $0.value.count == $1.value.count ? $0.key.localizedStandardCompare($1.key) == .orderedAscending : $0.value.count > $1.value.count
                }
                VStack(spacing: 0) {
                    ForEach(groups, id: \.key) { name, jobs in
                        NavigationLink {
                            TrackerActivityRecords(title: name, summary: trackerDateRange(review.range, review: review),
                                                   activities: review.conversion(.applied, for: jobs))
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(name).font(.subheadline.bold()).foregroundStyle(TrackerLayout.ink)
                                    Spacer()
                                    TrackerChevron()
                                }
                                let countLayout = typeSize.isAccessibilitySize
                                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
                                countLayout {
                                    ForEach(LocalJobReview.Metric.allCases) { metric in
                                        HStack(spacing: 4) {
                                            Text(review.conversion(metric, for: jobs).count.formatted())
                                                .font(.subheadline.bold()).foregroundStyle(TrackerLayout.ink)
                                            Text(metric.title).font(.caption).foregroundStyle(TrackerLayout.label)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                            .padding(.vertical, 13)
                            .overlay(alignment: .bottom) {
                                if name != groups.last?.key { TrackerLayout.divider.frame(height: 1) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .modifier(TrackerPaper())
            }
            Text("tracker.design.analytics.dimensions.help".localized)
                .font(.footnote).foregroundStyle(TrackerLayout.label)
        }
    }

    private func groupName(_ job: Job) -> String {
        let unknown = "tracker.design.analytics.unknown".localized
        switch dimension {
        case .source: return job.sourceType?.displayName ?? unknown
        case .city: return value(job.location) ?? unknown
        case .role: return value(job.position) ?? unknown
        case .resume:
            guard let identifier = job.resumeVersionID ?? job.selectedResumeId else { return "jojo.detail.resume.none".localized }
            return resumes.first { $0.id == identifier }?.name ?? unknown
        }
    }

    private func value(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

struct TrackerActivityRecords: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let summary: String
    let activities: [LocalJobReview.Activity]
    var showsInterviews = false
    var canceledInterviews = 0

    var body: some View {
        TrackerReportPage(title: title, subtitle: summary + " · " + activities.count.formatted(), back: { dismiss() }) {
            if showsInterviews {
                HStack {
                    ForEach([InterviewStatus.scheduled, .completed, .canceled], id: \.rawValue) { status in
                        VStack(spacing: 4) {
                            let count = status == .canceled ? canceledInterviews : activities.filter {
                                let current = $0.interview?.status
                                return current == status || (status == .scheduled && current == .rescheduled)
                            }.count
                            Text(count.formatted()).font(.title2.bold()).foregroundStyle(TrackerLayout.blue)
                            Text(status.displayName).font(.caption).foregroundStyle(TrackerLayout.label)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(12).modifier(TrackerPaper())
            }
            if activities.isEmpty {
                Text("jojo.analytics.no.records".localized).font(.subheadline).foregroundStyle(TrackerLayout.label)
            } else {
                VStack(spacing: 0) {
                    ForEach(activities) { activity in
                        NavigationLink {
                            if let interview = activity.interview { InterviewDetailView(interview: interview) }
                            else { JobDetailView(job: activity.job) }
                        } label: {
                            TrackerRow(title: activity.job.companyName, symbol: activity.interview == nil ? "briefcase" : "calendar",
                                       subtitle: activity.job.position, value: trackerShortDate(activity.date),
                                       showsDivider: activity.id != activities.last?.id)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tracker.analytics.activity.\(activity.id)")
                    }
                }
                .padding(.horizontal, 11)
                .modifier(TrackerPaper())
            }
        }
    }
}

private struct TrackerReportPage<Content: View>: View {
    let title: String
    let subtitle: String
    let back: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            TrackerChildHeader(title: title, back: back) {}
                .padding(.horizontal, TrackerLayout.inset)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title).font(.title.bold()).foregroundStyle(TrackerLayout.ink).accessibilityAddTraits(.isHeader)
                    Text(subtitle).font(.footnote).foregroundStyle(TrackerLayout.label)
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, TrackerLayout.inset).padding(.vertical, 12)
            }
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

func trackerShortDate(_ date: Date) -> String {
    date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).locale(Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)))
}

func trackerDateRange(_ range: DateInterval, review: LocalJobReview) -> String {
    let end = review.endsOn(range)
    return review.calendar.isDate(range.start, inSameDayAs: end) ? trackerShortDate(range.start) : trackerShortDate(range.start) + " – " + trackerShortDate(end)
}

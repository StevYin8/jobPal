import SwiftUI

struct AdvancedConversionDimensionsView: View {
    let jobs: [Job]
    let resumes: [Resume]

    private var isChinese: Bool {
        Locale.current.language.languageCode?.identifier.hasPrefix("zh") == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isChinese ? "高级转化分析" : "Advanced conversion")
                .font(.headline)

            dimension(
                title: isChinese ? "按投递来源" : "By source",
                rows: sourceRows
            )
            dimension(
                title: isChinese ? "按简历版本" : "By resume version",
                rows: resumeRows
            )

            Text(isChinese ? "为保护隐私并避免误导，仅展示样本数不少于 5 的分组。" : "Only groups with at least 5 applications are shown to avoid misleading rates.")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding()
        .background(Color.secondaryBackground)
        .cornerRadius(16)
    }

    @ViewBuilder
    private func dimension(title: String, rows: [ConversionRow]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            if rows.isEmpty {
                Text(isChinese ? "样本不足" : "Not enough data")
                    .font(.subheadline).foregroundColor(.secondary)
            } else {
                ForEach(rows) { row in
                    HStack {
                        Text(row.name).lineLimit(1)
                        Spacer()
                        Text("\(row.interviewed)/\(row.total)")
                            .foregroundColor(.secondary)
                        Text(row.rate.formatted(.percent.precision(.fractionLength(0))))
                            .monospacedDigit().frame(width: 48, alignment: .trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private var eligibleJobs: [Job] {
        jobs.filter { !$0.isArchived && $0.status != .wishlist }
    }

    private var sourceRows: [ConversionRow] {
        Dictionary(grouping: eligibleJobs, by: { ($0.sourceType ?? .other).displayName })
            .compactMap(makeRow)
            .sorted { $0.rate == $1.rate ? $0.total > $1.total : $0.rate > $1.rate }
    }

    private var resumeRows: [ConversionRow] {
        let names = Dictionary(uniqueKeysWithValues: resumes.map { ($0.id, $0.versionName) })
        return Dictionary(grouping: eligibleJobs.compactMap { job -> (String, Job)? in
            guard let id = job.resumeVersionID ?? job.selectedResumeId else { return nil }
            return (names[id] ?? (isChinese ? "已删除的简历" : "Deleted resume"), job)
        }, by: { $0.0 })
        .compactMap { name, values in makeRow(name: name, jobs: values.map(\.1)) }
        .sorted { $0.rate == $1.rate ? $0.total > $1.total : $0.rate > $1.rate }
    }

    private func makeRow(name: String, jobs: [Job]) -> ConversionRow? {
        guard jobs.count >= 5 else { return nil }
        let interviewed = jobs.filter(hasInterviewSignal).count
        return ConversionRow(name: name, total: jobs.count, interviewed: interviewed)
    }

    private func hasInterviewSignal(_ job: Job) -> Bool {
        !job.interviews.isEmpty || job.status == .interviewing || job.status == .offer ||
        job.applicationEvents.contains { event in
            [.recruiterScreen, .interview, .finalRound, .interviewRescheduled, .offer].contains(event.eventType)
        }
    }
}

private struct ConversionRow: Identifiable {
    let name: String
    let total: Int
    let interviewed: Int
    var id: String { name }
    var rate: Double { total == 0 ? 0 : Double(interviewed) / Double(total) }
}

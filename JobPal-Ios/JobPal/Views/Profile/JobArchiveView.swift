import SwiftUI

/// 归档保留完整记录，恢复只改变归档标记，不改写求职阶段。
struct JobArchiveView: View {
    @EnvironmentObject private var dataManager: DataManager
    @State private var search = ""
    @State private var recordConfirmation: JobRecordConfirmation?

    private var jobs: [Job] {
        dataManager.getArchivedJobs()
            .filter { search.isEmpty || $0.companyName.localizedCaseInsensitiveContains(search) || $0.position.localizedCaseInsensitiveContains(search) }
            .sorted { ($0.applicationDate ?? $0.createdAt) > ($1.applicationDate ?? $1.createdAt) }
    }
    private var years: [Int] { Array(Set(jobs.map { Calendar.current.component(.year, from: $0.applicationDate ?? $0.createdAt) })).sorted(by: >) }

    var body: some View {
        List {
            if dataManager.getArchivedJobs().isEmpty {
                Section {
                    VStack(spacing: 16) {
                        JoJoIllustration(pose: .rest, size: 128)
                        Text("jobarchive.empty.title".localized).font(.headline)
                        Text("jobarchive.empty.subtitle".localized).font(.body).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else if jobs.isEmpty {
                Text("dashboard.no.results".localized).foregroundStyle(.secondary)
            } else {
                Section { Text("jojo.archive.help".localized).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(years, id: \.self) { year in
                    Section(String(year)) {
                        ForEach(jobs.filter { Calendar.current.component(.year, from: $0.applicationDate ?? $0.createdAt) == year }) { job in
                            ArchivedRecordRow(job: job, onRestore: { recordConfirmation = .restore(job.id) }, onDelete: { recordConfirmation = .delete(job.id) }).environmentObject(dataManager)
                        }
                    }
                }
            }
        }
        .alert(recordConfirmation?.title ?? "", isPresented: Binding(get: { recordConfirmation != nil }, set: { if !$0 { recordConfirmation = nil } }), presenting: recordConfirmation) { action in
            Button(action.buttonTitle, role: action.role) { action.perform(using: dataManager) }
                .accessibilityIdentifier("tracker.record.confirm")
            Button("common.cancel".localized, role: .cancel) { }
        } message: { action in Text(action.message) }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .searchable(text: $search, prompt: LocalizedStrings.dashboardSearch.localized)
        .navigationTitle("jobarchive.title".localized)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ArchivedRecordRow: View {
    let job: Job
    let onRestore: () -> Void
    let onDelete: () -> Void
    @EnvironmentObject private var dataManager: DataManager

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            NavigationLink {
                JobDetailView(job: job).environmentObject(dataManager)
            } label: { JobRecordSummary(job: job).padding(.vertical, 8) }
            JobRecordActions(job: job, showsSummary: false, actions: [
                .init(title: "jobarchive.restore".localized, perform: onRestore),
                .init(title: "common.delete".localized, role: .destructive, perform: onDelete)
            ])
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { onRestore() } label: { Label("jobarchive.restore".localized, systemImage: "arrow.uturn.backward") }.tint(Color.primaryAccent)
            Button(role: .destructive) { onDelete() } label: { Label("common.delete".localized, systemImage: "trash") }
        }
    }
}

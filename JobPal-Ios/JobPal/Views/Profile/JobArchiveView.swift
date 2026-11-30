import SwiftUI

/// 归档保留完整记录，恢复只改变归档标记，不改写求职阶段。
struct JobArchiveView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var recordConfirmation: JobRecordConfirmation?
    @State private var showingLimit = false
    @State private var showingUpgrade = false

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
                        Text("jobarchive.empty.subtitle".localized).font(.body).foregroundStyle(Color.secondaryText)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else if jobs.isEmpty {
                Text("dashboard.no.results".localized).foregroundStyle(Color.secondaryText)
            } else {
                Section { Text("jojo.archive.help".localized).font(.subheadline).foregroundStyle(Color.secondaryText) }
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
            Button(action.buttonTitle, role: action.role) {
                if action.needsActiveSlot(using: dataManager) { showingLimit = true }
                else { action.perform(using: dataManager) }
            }
                .accessibilityIdentifier("tracker.record.confirm")
            Button("common.cancel".localized, role: .cancel) { }
        } message: { action in Text(action.message) }
        .alert("pro.jobs.limit.title".localized, isPresented: $showingLimit) {
            Button("pro.upgrade".localized) { showingUpgrade = true }
            Button("common.cancel".localized, role: .cancel) {}
        } message: { Text(LocalizedStrings.upgradePromptMessageJob.localized) }
        .sheet(isPresented: $showingUpgrade) { ProUpgradeSheet() }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 6) {
                TrackerChildHeader(title: "jobarchive.title".localized, back: { dismiss() }) {}
                if !dataManager.getArchivedJobs().isEmpty {
                    SearchBarView(text: $search, placeholder: "review.jobs.search".localized)
                        .padding(.bottom, 8)
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
            .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct ArchivedRecordRow: View {
    let job: Job
    let onRestore: () -> Void
    let onDelete: () -> Void
    @EnvironmentObject private var dataManager: DataManager
    @State private var showingActions = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            NavigationLink {
                JobDetailView(job: job).environmentObject(dataManager)
            } label: {
                TrackerRow(title: job.companyName, symbol: "archivebox",
                           subtitle: [job.position, job.trackerStageName].joined(separator: " / "))
            }
            Button { showingActions = true } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(String(format: "jojo.record.actions".localized, job.companyName))
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { onRestore() } label: { Label("jobarchive.restore".localized, systemImage: "arrow.uturn.backward") }.tint(Color.primaryAccent)
            Button(role: .destructive) { onDelete() } label: { Label("common.delete".localized, systemImage: "trash") }
        }
        .confirmationDialog(LocalizedStrings.dashboardSelectAction.localized, isPresented: $showingActions, titleVisibility: .visible) {
            Button("jobarchive.restore".localized) { onRestore() }
            Button("common.delete".localized, role: .destructive) { onDelete() }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }
}

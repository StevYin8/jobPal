import SwiftUI
import UniformTypeIdentifiers

/// 本地备份不依赖账号或云端配置，文件由系统“文件”界面实际读写。
@MainActor
struct DataImportExportView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var showingImporter = false
    @State private var exporting: LocalFileExport?
    @State private var preview: LocalBackupPreview?
    @State private var message: String?
    @State private var pendingMessage: String?
    @State private var busy = false

    private var service: LocalBackupService { LocalBackupService(manager: dataManager) }

    var body: some View {
        Form {
            if !dataManager.localReadErrors.isEmpty {
                Section {
                    Label("jojo.backup.recovery.title".localized, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("tracker.backup.recovery")
                    Text("jojo.backup.recovery.message".localized)
                        .font(.subheadline).foregroundStyle(Color.secondaryText)
                    Button {
                        if !dataManager.retryLocalRead() {
                            message = "jojo.backup.recovery.retry.failed".localized
                        }
                    } label: {
                        Label("jojo.backup.recovery.retry".localized, systemImage: "arrow.clockwise")
                    }
                    .accessibilityIdentifier("tracker.backup.retry")
                }
            }
            Section {
                TrackerFormIntro(title: "tracker.design.backup.title".localized,
                                 subtitle: "tracker.design.backup.subtitle".localized, symbol: "externaldrive")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 2, trailing: 0))
            }
            Section {
                LabeledContent("jojo.backup.jobs".localized) { Text(count(dataManager.jobs.count, key: "savedJobs")).foregroundStyle(Color.secondaryText) }
                LabeledContent("jojo.backup.interviews".localized) { Text(count(dataManager.interviews.count, key: "savedInterviews")).foregroundStyle(Color.secondaryText) }
                LabeledContent("jojo.backup.resumes".localized) { Text(count(dataManager.resumes.count, key: "savedResumes")).foregroundStyle(Color.secondaryText) }
            } header: { Text("jojo.backup.local".localized) } footer: {
                Text("jojo.backup.scope".localized).foregroundStyle(Color.secondaryText)
            }
            Section {
                Button { export(raw: false) } label: {
                    TrackerRow(title: "jojo.backup.export".localized, symbol: "square.and.arrow.up")
                }
                .disabled(busy || !dataManager.localReadErrors.isEmpty)
                .accessibilityIdentifier("tracker.backup.export")
                Button { showingImporter = true } label: {
                    TrackerRow(title: "jojo.backup.import".localized, symbol: "square.and.arrow.down")
                }
                .disabled(busy)
                .accessibilityIdentifier("tracker.backup.import")
            } footer: { Text("jojo.backup.import.help".localized).foregroundStyle(Color.secondaryText) }
            Section {
                Button { export(raw: true) } label: {
                    TrackerRow(title: "jojo.backup.raw".localized, symbol: "doc.badge.arrow.up")
                }
                .disabled(busy)
                .accessibilityIdentifier("tracker.backup.raw")
            } footer: { Text("jojo.backup.raw.help".localized).foregroundStyle(Color.secondaryText) }
            if busy { Section { ProgressView("jojo.backup.preparing".localized) } }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: "jojo.profile.backup".localized,
                               showsBack: dataManager.localReadErrors.isEmpty, back: { dismiss() }) {}
                .padding(.horizontal, TrackerLayout.inset)
                .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): read(url)
            case .failure(let error): if !isCancellation(error) { message = error.localizedDescription }
            }
        }
        .background(LocalFileExporter(export: $exporting) { destination in
            if destination != nil { message = "jojo.backup.export.saved".localized }
        }.frame(width: 0, height: 0))
        .sheet(item: $preview, onDismiss: {
            if let pendingMessage { message = pendingMessage; self.pendingMessage = nil }
        }) { preview in
            BackupRestoreReview(preview: preview, service: service, recoveryRequired: !dataManager.localReadErrors.isEmpty) { report in
                pendingMessage = String(format: "jojo.backup.restored".localized, report.jobs, report.interviews, report.resumes, report.skipped)
                self.preview = nil
            }
        }
        .alert("jojo.profile.backup".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("common.done".localized) { message = nil }
                .accessibilityIdentifier("tracker.backup.alert.close")
        } message: { Text(message ?? "") }
        .interactiveDismissDisabled(!dataManager.localReadErrors.isEmpty)
    }

    private func count(_ value: Int, key: String) -> String {
        dataManager.localReadErrors.contains(key) ? "jojo.backup.count.unreadable".localized : String(value)
    }

    private func export(raw: Bool) {
        busy = true
        Task { @MainActor in
            await Task.yield()
            defer { busy = false }
            do {
                let data = try (raw ? service.rawRecoveryData() : service.exportData())
                let name = (raw ? "JobPal_Recovery_" : "JobPal_Backup_") + Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
                exporting = try LocalFileExport(data: data, name: name, type: .json)
            } catch { message = error.localizedDescription }
        }
    }
    private func read(_ url: URL) {
        busy = true
        Task { @MainActor in
            await Task.yield()
            defer { busy = false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do { preview = try service.preview(Data(contentsOf: url), filename: url.lastPathComponent) }
            catch { message = error.localizedDescription }
        }
    }
    private func isCancellation(_ error: Error) -> Bool { (error as NSError).code == NSUserCancelledError }
}

@MainActor
private struct BackupRestoreReview: View {
    @Environment(\.dismiss) private var dismiss
    let preview: LocalBackupPreview
    let service: LocalBackupService
    let recoveryRequired: Bool
    let onComplete: (LocalRestoreReport) -> Void
    @State private var mode: LocalRestoreMode
    @State private var restoreProfile = true
    @State private var confirmingReplacement = false
    @State private var errorMessage: String?
    @State private var busy = false

    init(preview: LocalBackupPreview, service: LocalBackupService, recoveryRequired: Bool, onComplete: @escaping (LocalRestoreReport) -> Void) {
        self.preview = preview; self.service = service; self.recoveryRequired = recoveryRequired; self.onComplete = onComplete
        _mode = State(initialValue: recoveryRequired ? .replace : .merge)
    }

    var body: some View {
        TrackerSheetForm(title: "jojo.backup.review".localized,
                         cancelIdentifier: "tracker.backup.review.cancel") {
            if !busy { dismiss() }
        } fields: {
            VStack(alignment: .leading, spacing: 4) {
                Text(preview.filename).font(.headline).foregroundStyle(TrackerLayout.ink)
                Text(preview.archive.exportDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote).foregroundStyle(TrackerLayout.label)
            }
            VStack(spacing: 0) {
                countRow("jojo.backup.jobs", preview.archive.jobs.count)
                countRow("jojo.backup.interviews", preview.archive.interviews.count)
                countRow("jojo.backup.resumes", preview.archive.resumes.count)
                countRow("jojo.backup.attachments", preview.attachmentCount)
            }
            Picker("jojo.backup.mode".localized, selection: $mode) {
                ForEach(LocalRestoreMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .disabled(recoveryRequired || busy)
            .accessibilityIdentifier("tracker.backup.mode")
            if preview.archive.profile != nil {
                Toggle("jojo.backup.profile".localized, isOn: $restoreProfile).disabled(busy)
            }
            Text((mode == .merge ? "jojo.backup.merge.help" : "jojo.backup.replace.help").localized)
                .font(.footnote).foregroundStyle(TrackerLayout.label)
            Text("jojo.backup.reminders".localized).font(.footnote).foregroundStyle(TrackerLayout.label)
        } footer: {
            if busy { ProgressView("jojo.backup.restoring".localized) }
            TrackerFormAction(title: "jojo.backup.restore".localized) {
                if mode == .replace { confirmingReplacement = true } else { restore() }
            }
            .disabled(busy)
            .accessibilityIdentifier("tracker.backup.restore")
        }
        .interactiveDismissDisabled(busy)
        .confirmationDialog("jojo.backup.replace.confirm".localized, isPresented: $confirmingReplacement, titleVisibility: .visible) {
            Button("jojo.backup.replace.action".localized, role: .destructive, action: restore)
            Button("common.cancel".localized, role: .cancel) { }
        }
        .alert("jojo.backup.failed".localized, isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("common.done".localized) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func countRow(_ title: String, _ count: Int) -> some View {
        LabeledContent(title.localized) { Text(count, format: .number).foregroundStyle(TrackerLayout.label) }
            .padding(.vertical, 9)
            .overlay(alignment: .bottom) { TrackerLayout.divider.frame(height: 1).allowsHitTesting(false) }
    }

    private func restore() {
        busy = true
        Task { @MainActor in
            await Task.yield()
            defer { busy = false }
            do { onComplete(try service.restore(preview.archive, mode: mode, restoreProfile: restoreProfile)) }
            catch { errorMessage = error.localizedDescription }
        }
    }
}

struct LocalBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

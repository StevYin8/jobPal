import SwiftUI
import UniformTypeIdentifiers
import QuickLook
import PDFKit

/// 本地附件与职位关联共用同一份简历，不在查看时自动关联。
struct ResumeManagementView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: ResumeSheet?
    @State private var showingUpgrade = false
    @State private var pendingEdit: Resume?
    @State private var deleting: Resume?
    @State private var showingLimit = false

    private enum ResumeSheet: Identifiable {
        case edit(Resume?), preview(Resume)
        var id: String {
            switch self {
            case .edit(let resume): return "edit-" + (resume?.id.uuidString ?? "new")
            case .preview(let resume): return "preview-" + resume.id.uuidString
            }
        }
    }

    var body: some View {
        List {
            if !dataManager.resumes.isEmpty {
                Section {
                    TrackerFormIntro(title: "tracker.design.resume.title".localized,
                                     subtitle: String(format: "tracker.design.resume.count".localized, dataManager.resumes.count),
                                     symbol: "doc.text")
                        .listRowBackground(Color.clear)
                }
            }
            if dataManager.resumes.isEmpty {
                Section {
                    JoJoCompanionCard(pose: .thinking,
                        title: "jojo.resume.empty.title".localized,
                        message: "jojo.resume.empty.message".localized,
                        actionTitle: "resume.management.add.button".localized, action: add)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(dataManager.resumes) { resume in
                        HStack(alignment: .top, spacing: 8) {
                            Button { sheet = .preview(resume) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                JobSearchRowIcon(symbol: "doc.text")
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(resume.name).font(.headline).foregroundStyle(Color.primaryText)
                                    if resume.isDefault {
                                        Label("resume.management.default".localized, systemImage: "checkmark.circle.fill")
                                            .font(.caption).foregroundStyle(Color.primaryAccent)
                                    }
                                    Text("\(resume.fileType) · \(resume.fileSize)")
                                        .font(.subheadline).foregroundStyle(Color.secondaryText)
                                    Text(resume.lastUpdated, style: .date)
                                        .font(.caption).foregroundStyle(Color.secondaryText)
                                    if !fileExists(resume) {
                                        Label("jojo.resume.missing.short".localized, systemImage: "exclamationmark.triangle")
                                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                                    }
                                }
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("tracker.resumes.preview.\(resume.id)")
                            Menu {
                                Button { sheet = .preview(resume) } label: { Label("resume.management.preview".localized, systemImage: "eye") }
                                Button { sheet = .edit(resume) } label: { Label("resume.management.edit".localized, systemImage: "pencil") }
                                    .accessibilityIdentifier("tracker.resumes.edit")
                                if !resume.isDefault {
                                    Button { dataManager.setDefaultResume(id: resume.id) } label: {
                                        Label("resume.management.set.default".localized, systemImage: "checkmark.circle")
                                    }
                                }
                                Button(role: .destructive) { deleting = resume } label: {
                                    Label("resume.management.delete".localized, systemImage: "trash")
                                }
                                .accessibilityIdentifier("tracker.resumes.delete")
                            } label: {
                                Image(systemName: "ellipsis").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(String(format: "jojo.resume.actions".localized, resume.name))
                            .accessibilityIdentifier("tracker.resumes.menu.\(resume.id)")
                        }
                        .padding(.vertical, 4)
                    }
                } header: { Text("jojo.resume.local".localized).foregroundStyle(Color.secondaryText) } footer: {
                    Text("jojo.resume.library.help".localized).foregroundStyle(Color.secondaryText)
                }
                Section {
                    TrackerFormAction(title: "resume.management.add.button".localized, action: add)
                        .accessibilityIdentifier("tracker.resumes.add")
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                Text("jojo.resume.privacy".localized).foregroundStyle(Color.secondaryText)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: "resume.management.title".localized, back: { dismiss() }) {
                TrackerIconButton(symbol: "plus", title: "resume.management.add.button".localized, action: add)
                    .accessibilityIdentifier("tracker.resumes.add.toolbar")
            }
            .padding(.horizontal, TrackerLayout.inset)
            .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet, onDismiss: {
            if let pendingEdit {
                self.pendingEdit = nil
                sheet = .edit(pendingEdit)
            }
        }) { item in
            switch item {
            case .edit(let resume): AddResumeView(existingResume: resume) { _ in }.environmentObject(dataManager)
            case .preview(let resume):
                ResumePreviewView(fileURL: resume.fileURL ?? dataManager.localDocumentsDirectory.appendingPathComponent("missing-resume"), resume: resume, onReplace: { pendingEdit = resume })
            }
        }
        .alert("resume.management.delete.confirm.title".localized,
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { resume in
            Button("resume.management.delete".localized, role: .destructive) {
                dataManager.deleteResume(withId: resume.id); deleting = nil
            }
            .accessibilityIdentifier("tracker.resumes.delete.confirm")
            Button("common.cancel".localized, role: .cancel) { deleting = nil }
        } message: { _ in Text("jojo.resume.delete.message".localized) }
        .alert("jojo.resume.limit.title".localized, isPresented: $showingLimit) {
            Button("pro.upgrade".localized) { showingUpgrade = true }
            Button("common.cancel".localized, role: .cancel) {}
        } message: { Text("jojo.resume.error.quota".localized) }
        .sheet(isPresented: $showingUpgrade) { ProUpgradeSheet() }
    }

    private func add() {
        guard dataManager.canAddNewResume() else { showingLimit = true; return }
        sheet = .edit(nil)
    }
    private func fileExists(_ resume: Resume) -> Bool {
        resume.fileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }
}

/// 保存成功后才回调；所有调用者拿到的都是已经存入本地的记录。
struct AddResumeView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let existingResume: Resume?
    let onComplete: (Resume?) -> Void
    @State private var name: String
    @State private var attachment: LocalResumeAttachment?
    @State private var importing = false
    @State private var discarding = false
    @State private var busy = false
    @State private var errorMessage: String?

    init(existingResume: Resume? = nil, onComplete: @escaping (Resume?) -> Void) {
        self.existingResume = existingResume
        self.onComplete = onComplete
        _name = State(initialValue: existingResume?.name ?? "")
    }

    private var changed: Bool { name != (existingResume?.name ?? "") || attachment != nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (attachment != nil || existingResume?.fileURL != nil) && !busy && changed
    }

    var body: some View {
        TrackerSheetForm(title: existingResume == nil ? "resume.management.add.title".localized : "resume.management.edit".localized,
                         cancelIdentifier: "tracker.resumes.form.cancel") {
            if !busy {
                if changed { discarding = true } else { cancel() }
            }
        } fields: {
            TrackerFormField(title: "resume.management.name".localized) {
                TextField("resume.management.name".localized, text: $name,
                          prompt: Text("resume.management.name".localized).foregroundColor(TrackerLayout.label), axis: .vertical)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityIdentifier("tracker.resumes.form.name")
            }
            TrackerFormField(title: "jojo.resume.file".localized) {
                VStack(alignment: .leading, spacing: 8) {
                    if let attachment {
                        LabeledContent("jojo.resume.file".localized) {
                            Text(attachment.filename).foregroundStyle(Color.secondaryText)
                        }
                        Text("\(attachment.fileExtension.uppercased()) · \(attachment.sizeDescription)")
                            .foregroundStyle(Color.secondaryText)
                        Button("jojo.resume.selection.remove".localized, role: .destructive) { self.attachment = nil }
                            .accessibilityIdentifier("tracker.resumes.form.remove")
                    } else if let existingResume {
                        Text("\(existingResume.fileType) · \(existingResume.fileSize)")
                            .foregroundStyle(Color.secondaryText)
                        if existingResume.fileURL.map({ FileManager.default.fileExists(atPath: $0.path) }) != true {
                            Label("jojo.resume.missing.short".localized, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(Color.secondaryText)
                        }
                    }
                    Button { importing = true } label: {
                        Label(existingResume != nil || attachment != nil ? "resume.management.replace.file".localized : "resume.management.select.file".localized,
                              systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("tracker.resumes.form.file")
                }
            }
            Text("jojo.resume.file.help".localized).font(.footnote).foregroundStyle(TrackerLayout.label)
            if existingResume != nil {
                Text("jojo.resume.replace.help".localized).font(.footnote).foregroundStyle(TrackerLayout.label)
            }
        } footer: {
            if busy { ProgressView("jojo.resume.saving".localized) }
            TrackerFormAction(title: "common.save".localized, action: save)
                .disabled(!canSave).accessibilityIdentifier("tracker.resumes.form.save")
        }
        .presentationDetents([.fraction(0.62), .large])
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .plainText]) { result in
            switch result {
            case .success(let url):
                do {
                    let selected = try LocalResumeAttachment.read(url)
                    attachment = selected
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        name = (selected.filename as NSString).deletingPathExtension
                    }
                } catch { errorMessage = error.localizedDescription }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { errorMessage = error.localizedDescription }
            }
        }
        .confirmationDialog("jojo.resume.discard.title".localized, isPresented: $discarding, titleVisibility: .visible) {
            Button("jojo.resume.discard".localized, role: .destructive, action: cancel)
                .accessibilityIdentifier("tracker.resumes.form.discard")
            Button("common.cancel".localized, role: .cancel) {}
        }
        .alert("resume.management.alert.title".localized, isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("common.done".localized) { errorMessage = nil }
                .accessibilityIdentifier("tracker.resumes.form.alert.close")
        } message: { Text(errorMessage ?? "") }
        .interactiveDismissDisabled(changed || busy)
    }

    private func cancel() { onComplete(nil); dismiss() }
    private func save() {
        busy = true
        Task { @MainActor in
            await Task.yield()
            defer { busy = false }
            do {
                let resume = try LocalResumeFileStore(manager: dataManager).save(name: name, attachment: attachment, replacing: existingResume?.id)
                onComplete(resume)
                dismiss()
            } catch { errorMessage = error.localizedDescription }
        }
    }
}

struct ResumePreviewView: View {
    let fileURL: URL
    var resume: Resume? = nil
    var onDelete: (() -> Void)? = nil
    var onReplace: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var exporting = false
    @State private var exportDocument = ResumeFileDocument(data: Data())
    @State private var exportType: UTType = .pdf
    @State private var message: String?
    @State private var confirmingDelete = false
    private var fileExists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    var body: some View {
        NavigationStack {
            Group {
                if fileExists {
                    LocalResumePreviewContent(url: fileURL)
                } else {
                    List {
                        Section {
                            Label("resume.management.file.not.exist".localized, systemImage: "doc.badge.ellipsis")
                                .font(.headline)
                            Text("jojo.resume.error.missing".localized).foregroundStyle(Color.secondaryText)
                            if let onReplace {
                                Button("resume.management.replace.file".localized) { onReplace(); dismiss() }
                                    .accessibilityIdentifier("tracker.resumes.preview.replace")
                            }
                            if onDelete != nil {
                                Button("resume.management.delete".localized, role: .destructive) { confirmingDelete = true }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.background)
                }
            }
            .navigationTitle(resume?.name ?? "resume.management.preview".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.done".localized) { dismiss() }
                        .accessibilityIdentifier("tracker.resumes.preview.done")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if fileExists {
                        Button(action: export) { Image(systemName: "square.and.arrow.up").frame(minWidth: 44, minHeight: 44) }
                            .accessibilityLabel("jojo.resume.export".localized)
                            .accessibilityIdentifier("tracker.resumes.preview.export")
                        if let onReplace {
                            Button { onReplace(); dismiss() } label: { Image(systemName: "arrow.triangle.2.circlepath").frame(minWidth: 44, minHeight: 44) }
                                .accessibilityLabel("resume.management.replace.file".localized)
                                .accessibilityIdentifier("tracker.resumes.preview.replace")
                        }
                    }
                }
            }
            .fileExporter(isPresented: $exporting, document: exportDocument, contentType: exportType,
                          defaultFilename: resume?.name ?? fileURL.deletingPathExtension().lastPathComponent) { result in
                switch result {
                case .success: message = "jojo.resume.export.saved".localized
                case .failure(let error): if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
                }
            }
            .alert("resume.management.preview".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("common.done".localized) { message = nil }
                    .accessibilityIdentifier("tracker.resumes.alert.close")
            } message: { Text(message ?? "") }
            .alert("resume.management.delete.confirm.title".localized, isPresented: $confirmingDelete) {
                Button("resume.management.delete".localized, role: .destructive) { onDelete?(); dismiss() }
                Button("common.cancel".localized, role: .cancel) {}
            } message: { Text("jojo.resume.delete.message".localized) }
        }
    }

    private func export() {
        do {
            let data = try Data(contentsOf: fileURL)
            guard !data.isEmpty else { throw LocalResumeError.missingFile }
            exportDocument = ResumeFileDocument(data: data)
            exportType = UTType(filenameExtension: fileURL.pathExtension) ?? .data
            exporting = true
        } catch { message = error.localizedDescription }
    }
}

/// 已支持的本地文件直接渲染正文，避免系统 QuickLook 扩展加载失败后只剩空白。
private struct LocalResumePreviewContent: View {
    let url: URL
    @State private var pdf: PDFDocument?
    @State private var text: String?
    @State private var failure: String?
    @State private var loading = true

    var body: some View {
        Group {
            if loading { ProgressView("jojo.resume.loading".localized) }
            else if let pdf { LocalResumePDFView(document: pdf) }
            else if let text {
                ScrollView {
                    Text(text)
                        .font(.body).foregroundStyle(Color.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20).textSelection(.enabled)
                        .accessibilityIdentifier("tracker.resumes.preview.text")
                }
                .background(Color.secondaryBackground)
            } else if let failure {
                VStack(alignment: .leading, spacing: 16) {
                    Label("jojo.resume.preview.failed".localized, systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text(failure).foregroundStyle(Color.secondaryText)
                    Button("common.retry".localized, action: load)
                        .frame(minHeight: 44)
                }
                .padding(20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url, load)
    }

    private func load() {
        loading = true; failure = nil; pdf = nil; text = nil
        defer { loading = false }
        do {
            let attachment = try LocalResumeAttachment.read(url)
            if attachment.fileExtension == "pdf" {
                guard let document = PDFDocument(data: attachment.data), !document.isLocked, document.pageCount > 0 else { throw LocalResumeError.invalidFile }
                pdf = document
            } else {
                guard let decoded = String(data: attachment.data, encoding: .utf8) ?? String(data: attachment.data, encoding: .utf16) else { throw LocalResumeError.invalidFile }
                text = decoded
            }
        } catch { failure = error.localizedDescription }
    }
}

private struct LocalResumePDFView: UIViewRepresentable {
    let document: PDFDocument
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        view.accessibilityIdentifier = "tracker.resumes.preview.pdf"
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document; view.autoScales = true }
    }
}

private struct ResumeFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .plainText, .data] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw LocalResumeError.invalidFile }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// 保持现有职业档案、模板预览的 QuickLook 调用接口。
struct QuickLookPreview: UIViewControllerRepresentable {
    var url: URL
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        guard context.coordinator.url != url else { return }
        context.coordinator.url = url
        controller.reloadData()
    }
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    final class Coordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
        var url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as QLPreviewItem }
        func previewController(_ controller: QLPreviewController, editingModeFor previewItem: QLPreviewItem) -> QLPreviewItemEditingMode { .disabled }
    }
}

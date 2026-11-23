import SwiftUI
import UserNotifications

/// 详情始终根据 ID 读取当前记录，查看页面不会自动关联或改写简历。
struct JobDetailView: View {
    @EnvironmentObject private var dataManager: DataManager
    let jobId: UUID
    @State private var showingEdit = false
    @State private var showingStage = false
    @State private var draftStage: ApplicationStage?
    @State private var draftCustomStageID: UUID?
    @State private var showingNextAction = false
    @State private var showingInterview = false
    @State private var showingResumeSelection = false
    @State private var preview: ResumeFilePreview?
    @State private var fileMessage: String?
    @State private var confirmation: DetailConfirmation?

    init(job: Job) { jobId = job.id }
    private var job: Job? { dataManager.getJob(byId: jobId) }

    var body: some View {
        Group {
            if let job { recordContent(job) }
            else {
                VStack(spacing: 16) {
                    Image(systemName: "doc.questionmark").font(.largeTitle)
                    Text("jojo.detail.removed".localized).font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("jobdetail.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if job?.isArchived == false {
                ToolbarItem(placement: .confirmationAction) {
                    Button("jobdetail.edit".localized) { showingEdit = true }
                        .accessibilityIdentifier("tracker.detail.edit")
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let job { NavigationStack { AddJobView(job: job).environmentObject(dataManager) } }
        }
        .sheet(isPresented: $showingStage) {
            if let job { JobStageEditor(job: job, initialStage: draftStage, initialCustomStageID: draftCustomStageID).environmentObject(dataManager) }
        }
        .sheet(isPresented: $showingNextAction) {
            if let job { NextActionEditor(job: job) { dataManager.setNextAction($0, for: job.id) } }
        }
        .sheet(isPresented: $showingInterview) {
            if let job { NavigationStack { AddInterviewView(jobId: job.id).environmentObject(dataManager) } }
        }
        .sheet(isPresented: $showingResumeSelection) {
            NavigationStack { LocalResumeAssociationView(jobID: jobId).environmentObject(dataManager) }
        }
        .sheet(item: $preview) { ResumePreviewView(fileURL: $0.url) }
        .alert("jojo.detail.file.unavailable".localized, isPresented: Binding(get: { fileMessage != nil }, set: { if !$0 { fileMessage = nil } })) {
            Button("common.done".localized) { fileMessage = nil }
        } message: { Text(fileMessage ?? "") }
        .confirmationDialog(confirmation?.title ?? "", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), titleVisibility: .visible, presenting: confirmation) { action in
            switch action {
            case .restore:
                Button("jobarchive.restore.confirm".localized) {
                    if let job { dataManager.unarchiveJob(job) }
                }
            case .snapshot:
                Button("common.delete".localized, role: .destructive) { dataManager.deleteJobDescriptionSnapshot(for: jobId) }
            }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }

    private func recordContent(_ job: Job) -> some View {
        List {
            Section {
                JobRecordSummary(job: job, showTrack: false).padding(.vertical, 8)
                StageTrack(job: job, stage: job.detailedStage, customStageID: job.customStageID, select: job.isArchived ? nil : { stage, custom in
                    draftStage = stage; draftCustomStageID = custom; showingStage = true
                })
                if job.isArchived {
                    Text("jojo.interview.stage.archived".localized).foregroundStyle(Color.secondaryText)
                    Button("jobarchive.restore".localized) { confirmation = .restore }
                } else {
                    Button("jojo.interview.stage".localized) { draftStage = nil; draftCustomStageID = nil; showingStage = true }
                        .accessibilityIdentifier("tracker.detail.stage")
                }
            }
            if !job.isArchived || job.nextAction != nil {
                Section("jojo.detail.next".localized) {
                    HStack(alignment: .top, spacing: 12) {
                        JoJoIllustration(pose: job.nextAction?.isCompleted == true ? .cheer : .thinking, size: 64)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(job.nextAction?.title ?? "jojo.detail.next.empty".localized).font(.headline)
                            if let action = job.nextAction {
                                Text((action.isCompleted ? "jojo.detail.next.done" : "jojo.detail.next.todo").localized)
                                    .font(.subheadline).foregroundStyle(Color.secondaryText)
                                if let due = action.dueAt {
                                    Text(due.formatted(date: .abbreviated, time: .shortened))
                                        .font(.subheadline).foregroundStyle(action.isOverdue ? Color.red : Color.secondaryText)
                                }
                            }
                        }
                    }
                    if let warning = dataManager.nextActionReminderWarnings[job.id] {
                        Text(warning.localized).font(.footnote).foregroundStyle(Color.secondaryText)
                            .accessibilityIdentifier("tracker.next.reminder.warning")
                    }
                    if !job.isArchived {
                        Button((job.nextAction == nil ? "jojo.detail.next.add" : "jojo.detail.next.edit").localized) { showingNextAction = true }
                            .accessibilityIdentifier("tracker.detail.nextAction")
                    }
                }
            }
            Section("jobdetail.interview.records".localized) {
                let interviews = dataManager.getInterviews(forJobId: job.id).sorted { $0.date > $1.date }
                if interviews.isEmpty { Text("jobdetail.no.interview".localized).foregroundStyle(Color.secondaryText) }
                ForEach(interviews) { interview in
                    NavigationLink {
                        InterviewDetailView(interview: interview).environmentObject(dataManager)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(interview.typeDisplayName).font(.headline)
                            Text(interview.date.formatted(date: .abbreviated, time: .omitted) + " · " + interview.startTime + "–" + interview.endTime)
                                .font(.subheadline).foregroundStyle(Color.secondaryText)
                            Text(interview.status.displayName + (interview.result == .none ? "" : " · " + interview.result.displayName))
                                .font(.subheadline).foregroundStyle(Color.primaryAccent)
                        }
                        .padding(.vertical, 6)
                    }
                    .accessibilityIdentifier("tracker.detail.interview.row")
                }
                if !job.isArchived {
                    if dataManager.canAddInterview(forJobId: job.id) {
                        Button { showingInterview = true } label: {
                            Text("jobdetail.add.interview".localized)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                            .accessibilityIdentifier("tracker.detail.addInterview")
                    } else {
                        Text("jojo.detail.interview.limit".localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                }
            }
            Section("jojo.detail.information".localized) {
                LabeledContent("jobdetail.salary".localized, value: job.salary.isEmpty ? "jojo.detail.unfilled".localized : job.salary)
                if let location = job.location, !location.isEmpty {
                    if let url = webURL(location) { Link(location, destination: url) }
                    else {
                        Text(location).textSelection(.enabled)
                        if let url = mapsURL(location) { Link("jojo.detail.open.map".localized, destination: url) }
                    }
                }
                if let raw = job.jobUrl, !raw.isEmpty {
                    if let url = webURL(raw) { Link(raw, destination: url).accessibilityIdentifier("tracker.detail.url") }
                    else { Text(raw).textSelection(.enabled) }
                }
                if let source = job.sourceType { LabeledContent("jojo.detail.source".localized, value: source.displayName) }
                if let sourceURL = job.sourceURL, sourceURL != job.jobUrl, let url = webURL(sourceURL) {
                    Link(sourceURL, destination: url)
                }
                if let date = job.applicationDate {
                    LabeledContent("jojo.detail.applied.date".localized, value: date.formatted(date: .abbreviated, time: .omitted))
                }
            }
            if [job.contactPerson, job.contactEmail, job.contactPhone].contains(where: { $0?.isEmpty == false }) {
                Section("jojo.detail.contacts".localized) {
                    ForEach(Array([job.contactPerson, job.contactEmail, job.contactPhone].compactMap { $0 }.filter { !$0.isEmpty }.enumerated()), id: \.offset) { _, contact in
                        Text(contact).textSelection(.enabled)
                    }
                }
            }
            Section("jobdetail.resume".localized) {
                if let id = job.selectedResumeId ?? job.resumeVersionID, let resume = dataManager.getResume(byId: id) {
                    Text(resume.name).font(.headline)
                    Text(resume.versionName.isEmpty ? resume.fileType : resume.versionName).font(.subheadline).foregroundStyle(Color.secondaryText)
                    Button("jobdetail.preview".localized) { previewResume(resume) }
                        .accessibilityIdentifier("tracker.detail.resume.preview")
                } else { Text("jobdetail.no.resume.selected".localized).foregroundStyle(Color.secondaryText) }
                if !job.isArchived {
                    Button("jobdetail.change.resume".localized) { showingResumeSelection = true }
                        .accessibilityIdentifier("tracker.detail.resume.select")
                }
            }
            if job.descriptionType == .text, let description = job.description, !description.isEmpty {
                Section("jojo.form.jd.text".localized) { Text(description).textSelection(.enabled).accessibilityIdentifier("tracker.detail.jd.text") }
            }
            if let paths = job.descriptionImagePaths, !paths.isEmpty {
                Section("jojo.form.jd.images".localized) { JobDescriptionImagesView(imagePaths: paths) }
            }
            if job.descriptionType == .images, let description = job.description, !description.isEmpty {
                Section("jojo.form.jd.text".localized) { Text(description).textSelection(.enabled).accessibilityIdentifier("tracker.detail.jd.text") }
            }
            if let snapshot = job.jobDescriptionSnapshot {
                Section("snapshot.title".localized) {
                    Text(snapshot).textSelection(.enabled)
                    if let captured = job.snapshotCapturedAt {
                        Text(captured.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Color.secondaryText)
                    }
                    if !job.isArchived {
                        Button("jojo.detail.snapshot.delete".localized, role: .destructive) { confirmation = .snapshot }
                    }
                }
            }
            Section("jobdetail.notes".localized) {
                Text(job.notes?.isEmpty == false ? job.notes! : "jobdetail.no.notes".localized)
                    .textSelection(.enabled)
                    .foregroundStyle(job.notes?.isEmpty == false ? Color.primaryText : Color.secondaryText)
            }
            Section("jojo.detail.timeline".localized) {
                ForEach(job.applicationEvents.sorted { $0.occurredAt > $1.occurredAt }) { event in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(event.summary ?? event.stage?.displayName ?? event.eventType.displayName)
                        Text(event.occurredAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Color.secondaryText)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
    }

    private func webURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }
    private func mapsURL(_ location: String) -> URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: location)]
        return components?.url
    }
    private func previewResume(_ resume: Resume) {
        guard let url = resume.fileURL, FileManager.default.fileExists(atPath: url.path) else {
            fileMessage = "jojo.detail.file.missing".localized
            return
        }
        preview = ResumeFilePreview(url: url)
    }
}

private struct ResumeFilePreview: Identifiable {
    let id = UUID()
    let url: URL
}

private enum DetailConfirmation: Identifiable {
    case restore, snapshot
    var id: String { String(describing: self) }
    var title: String { (self == .restore ? "jobarchive.restore.title" : "jojo.detail.snapshot.confirm").localized }
}

private struct LocalResumeAssociationView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let jobID: UUID

    var body: some View {
        List {
            Section {
                Button("jojo.detail.resume.none".localized) { select(nil) }
                    .accessibilityIdentifier("tracker.resume.unlink")
                ForEach(dataManager.resumes) { resume in
                    Button { select(resume.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(resume.name).foregroundStyle(Color.primaryText)
                                Text(resume.fileType).font(.subheadline).foregroundStyle(Color.secondaryText)
                            }
                            Spacer()
                            if dataManager.getJob(byId: jobID)?.selectedResumeId == resume.id { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityIdentifier("tracker.resume.select.\(resume.id)")
                }
            } footer: { Text("jojo.detail.resume.help".localized) }
            Section {
                NavigationLink {
                    ResumeManagementView().environmentObject(dataManager)
                } label: { Label("resume.select.go.upload".localized, systemImage: "doc.badge.plus") }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle("resume.select.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { dismiss() } } }
    }

    private func select(_ id: UUID?) {
        guard var job = dataManager.getJob(byId: jobID), !job.isArchived else { return }
        job.selectedResumeId = id
        job.resumeVersionID = id
        dataManager.updateJob(job)
        dismiss()
    }
}

private struct NextActionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let job: Job
    let onSave: (NextAction?) -> Void
    private let initialDueAt: Date
    @State private var title: String
    @State private var hasDueDate: Bool
    @State private var dueAt: Date
    @State private var reminderChoice: Int
    @State private var isCompleted: Bool
    @State private var confirmation: ActionConfirmation?
    @State private var notificationsDenied = false
    @State private var openingSettings = false
    @State private var settingsOpenFailed = false

    init(job: Job, onSave: @escaping (NextAction?) -> Void) {
        self.job = job
        self.onSave = onSave
        let date = job.nextAction?.dueAt ?? Date().addingTimeInterval(86_400)
        initialDueAt = date
        _title = State(initialValue: job.nextAction?.title ?? "")
        _hasDueDate = State(initialValue: job.nextAction?.dueAt != nil)
        _dueAt = State(initialValue: date)
        _reminderChoice = State(initialValue: job.nextAction?.reminderOffsetsSeconds.first ?? -1)
        _isCompleted = State(initialValue: job.nextAction?.isCompleted ?? false)
    }

    private var hasChanges: Bool {
        title != (job.nextAction?.title ?? "") || hasDueDate != (job.nextAction?.dueAt != nil) ||
        (hasDueDate && dueAt != initialDueAt) || reminderChoice != (job.nextAction?.reminderOffsetsSeconds.first ?? -1) ||
        isCompleted != (job.nextAction?.isCompleted ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("jojo.next.content".localized) {
                    TextField("jojo.next.placeholder".localized, text: $title, axis: .vertical)
                        .accessibilityIdentifier("tracker.next.title")
                }
                Section {
                    Toggle("jojo.next.deadline".localized, isOn: $hasDueDate)
                        .accessibilityIdentifier("tracker.next.hasDue")
                    if hasDueDate {
                        DatePicker("jojo.next.due".localized, selection: $dueAt)
                        Picker("jojo.next.reminder".localized, selection: $reminderChoice) {
                            Text("jojo.next.reminder.none".localized).tag(-1)
                            Text("jojo.next.reminder.hour".localized).tag(3_600)
                            Text("jojo.next.reminder.day".localized).tag(86_400)
                        }
                        if reminderChoice >= 0 && dueAt.addingTimeInterval(TimeInterval(-reminderChoice)) <= Date() {
                            Text("jojo.next.reminder.past".localized).font(.footnote).foregroundStyle(Color.secondaryText)
                        }
                        if notificationsDenied && reminderChoice >= 0 {
                            Text("jojo.next.reminder.denied".localized).font(.footnote).foregroundStyle(Color.secondaryText)
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                Button("jojo.next.reminder.settings".localized) {
                                    openingSettings = true
                                    Task { @MainActor in
                                        defer { openingSettings = false }
                                        settingsOpenFailed = !(await UIApplication.shared.open(url))
                                    }
                                }
                                .disabled(openingSettings)
                                .accessibilityIdentifier("tracker.next.settings")
                            }
                            Text("jojo.next.reminder.settings.path".localized)
                                .font(.footnote)
                                .foregroundStyle(Color.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("tracker.next.settings.path")
                        }
                    }
                } footer: { Text("jojo.next.local".localized) }
                if job.nextAction != nil {
                    Section {
                        Toggle("jojo.detail.next.done".localized, isOn: $isCompleted)
                            .accessibilityIdentifier("tracker.next.completed")
                        Button("jojo.next.delete".localized, role: .destructive) { confirmation = .delete }
                            .accessibilityIdentifier("tracker.next.delete")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.background)
            .navigationTitle("jojo.detail.next".localized)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(hasChanges)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) {
                        if hasChanges { confirmation = .discard } else { dismiss() }
                    }
                    .accessibilityIdentifier("tracker.next.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("profile.save.button".localized, action: save)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("tracker.next.save")
                }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                guard !Task.isCancelled else { return }
                notificationsDenied = settings.authorizationStatus == .denied
            }
            .alert("jojo.next.reminder".localized, isPresented: $settingsOpenFailed) {
                Button("common.done".localized, role: .cancel) { }
            } message: {
                Text("jojo.next.reminder.settings.failed".localized)
            }
            .confirmationDialog(confirmation?.title ?? "", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), titleVisibility: .visible, presenting: confirmation) { action in
                Button((action == .delete ? "jojo.next.delete" : "jojo.profile.discard.confirm").localized, role: .destructive) {
                    if action == .delete { onSave(nil) }
                    dismiss()
                }
                .accessibilityIdentifier("tracker.next.confirm")
                Button("common.cancel".localized, role: .cancel) { }
            }
        }
    }

    private func save() {
        var action = job.nextAction ?? NextAction(applicationID: job.id, title: title, dueAt: nil, timeZoneIdentifier: nil, reminderOffsetsSeconds: [])
        action.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        action.dueAt = hasDueDate ? dueAt : nil
        action.timeZoneIdentifier = hasDueDate ? TimeZone.current.identifier : nil
        action.reminderOffsetsSeconds = hasDueDate && reminderChoice >= 0 ? [reminderChoice] : []
        action.isCompleted = isCompleted
        action.completedAt = isCompleted ? (action.completedAt ?? Date()) : nil
        onSave(action)
        dismiss()
    }

    private enum ActionConfirmation {
        case discard, delete
        var title: String { (self == .discard ? "jojo.profile.discard" : "jojo.next.delete.confirm").localized }
    }
}

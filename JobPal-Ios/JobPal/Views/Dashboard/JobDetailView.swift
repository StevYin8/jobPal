import SwiftUI
import UserNotifications

/// 详情始终根据 ID 读取当前记录，查看页面不会自动关联或改写简历。
struct JobDetailView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let jobId: UUID
    @State private var showingEdit = false
    @State private var showingStage = false
    @State private var showingJobActions = false
    @State private var showingNextAction = false
    @State private var showingInterview = false
    @State private var showingLimit = false
    @State private var showingUpgrade = false
    @State private var showingResumeSelection = false
    @State private var preview: ResumeFilePreview?
    @State private var fileMessage: String?
    @State private var confirmation: DetailConfirmation?
    @State private var section: DetailSection = .progress

    private enum DetailSection: String, CaseIterable {
        case progress, materials, notes
        var title: String { "review.detail.\(rawValue)".localized }
    }

    init(job: Job) { jobId = job.id }
    private var job: Job? { dataManager.getJob(byId: jobId) }

    var body: some View {
        VStack(spacing: 0) {
            TrackerChildHeader(title: "tracker.design.detail.title".localized, back: { dismiss() }) {
                if job?.isArchived == false {
                    TrackerIconButton(symbol: "ellipsis", title: LocalizedStrings.dashboardSelectAction.localized) { showingJobActions = true }
                        .accessibilityIdentifier("tracker.detail.edit")
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
            if let job { recordContent(job) }
            else {
                VStack(spacing: 16) {
                    Image(systemName: "doc.questionmark").font(.largeTitle)
                    Text("jojo.detail.removed".localized).font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingEdit) {
            if let job { NavigationStack { AddJobView(job: job).environmentObject(dataManager) } }
        }
        .sheet(isPresented: $showingStage) {
            if let job { JobStageEditor(job: job).environmentObject(dataManager) }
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
        .sheet(isPresented: $showingUpgrade) { ProUpgradeSheet() }
        .alert("pro.jobs.limit.title".localized, isPresented: $showingLimit) {
            Button("pro.upgrade".localized) { showingUpgrade = true }
            Button("common.cancel".localized, role: .cancel) {}
        } message: { Text(LocalizedStrings.upgradePromptMessageJob.localized) }
        .alert("jojo.detail.file.unavailable".localized, isPresented: Binding(get: { fileMessage != nil }, set: { if !$0 { fileMessage = nil } })) {
            Button("common.done".localized) { fileMessage = nil }
        } message: { Text(fileMessage ?? "") }
        .confirmationDialog(LocalizedStrings.dashboardSelectAction.localized, isPresented: $showingJobActions, titleVisibility: .visible) {
            Button("jobdetail.edit".localized) { showingEdit = true }
                .accessibilityIdentifier("tracker.detail.edit.action")
            Button("dashboard.archive".localized) { confirmation = .archive }
            Button("common.delete".localized, role: .destructive) { confirmation = .delete }
        }
        .confirmationDialog(confirmation?.title ?? "", isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }), titleVisibility: .visible, presenting: confirmation) { action in
            switch action {
            case .restore:
                Button("jobarchive.restore.confirm".localized) {
                    if let job {
                        if dataManager.canAddNewJob() { dataManager.unarchiveJob(job) }
                        else { showingLimit = true }
                    }
                }
            case .snapshot:
                Button("common.delete".localized, role: .destructive) { dataManager.deleteJobDescriptionSnapshot(for: jobId) }
            case .archive:
                Button("dashboard.archive".localized) { if let job { dataManager.archiveJob(job); dismiss() } }
            case .delete:
                Button("common.delete".localized, role: .destructive) {
                    if let job { dataManager.deleteJob(job); dismiss() }
                }
            }
            Button("common.cancel".localized, role: .cancel) { }
        }
    }

    private func recordContent(_ job: Job) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    JobSearchCompanyMark(company: job.companyName, large: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.companyName).font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                        Text(job.position).font(.title2.bold()).foregroundStyle(TrackerLayout.ink)
                        Text([job.location ?? "", job.salary].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(TrackerLayout.label)
                    }
                }
                .padding(.top, 8)
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("tracker.design.detail.track".localized)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.ink)
                        Spacer(minLength: 8)
                        TrackerStageTag(job: job)
                    }
                    JobSearchProgress(job: job)
                    if job.isArchived {
                        Button("jobarchive.restore".localized) { confirmation = .restore }
                    } else {
                        TrackerFormAction(title: "tracker.design.detail.update".localized) { showingStage = true }
                            .accessibilityIdentifier("tracker.detail.stage")
                    }
                }
                .padding(15)
                .modifier(TrackerPaper(radius: 23))
                JobSearchSections(options: DetailSection.allCases, selection: $section, title: { $0.title },
                                  identifierPrefix: "tracker.detail.section")
                Group {
                    switch section {
                    case .progress: progressContent(job)
                    case .materials: materialContent(job)
                    case .notes:
                        TrackerSectionHeading(title: "review.detail.my.notes".localized) {}
                        let row = TrackerRow(title: job.notes.flatMap { $0.isEmpty ? nil : $0 } ?? "jobdetail.no.notes".localized,
                                             symbol: "note.text", showsChevron: !job.isArchived)
                        if !job.isArchived {
                            Button { showingEdit = true } label: { row }
                                .buttonStyle(.plain)
                        } else {
                            row
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.bottom, 20)
        }
        .background(TrackerLayout.canvas)
    }

    private func progressContent(_ job: Job) -> some View {
        let interviews = dataManager.getInterviews(forJobId: job.id)
        let upcoming = interviews.filter {
            ($0.status == .scheduled || $0.status == .rescheduled) && ($0.scheduledStart ?? $0.date) >= Date()
        }.min { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
        let events = job.applicationEvents.sorted { $0.occurredAt > $1.occurredAt }
        return VStack(alignment: .leading, spacing: 5) {
            TrackerSectionHeading(title: "jojo.detail.next".localized) {}
            if let upcoming {
                NavigationLink {
                    InterviewDetailView(interview: upcoming)
                } label: {
                    TrackerRow(title: upcoming.typeDisplayName, symbol: "video",
                               subtitle: upcoming.date.formatted(.dateTime.month().day()) + " · " + upcoming.startTime,
                               showsDivider: false)
                        .padding(.horizontal, 11)
                        .modifier(TrackerPaper())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.detail.upcomingInterview")
            }
            if !job.isArchived || job.nextAction != nil {
                let action = job.nextAction
                let row = TrackerRow(title: action?.title ?? "jojo.detail.next.empty".localized,
                                     symbol: action?.isCompleted == true ? "checkmark.circle" : "clock",
                                     subtitle: action?.dueAt?.formatted(date: .abbreviated, time: .shortened),
                                     showsChevron: !job.isArchived)
                    if !job.isArchived {
                        Button { showingNextAction = true } label: { row }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("tracker.detail.nextAction")
                    } else {
                        row
                    }
            }
            TrackerSectionHeading(title: "tracker.design.detail.history".localized) {
                if !job.isArchived {
                    Button("jobdetail.add.interview".localized) { showingInterview = true }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("tracker.detail.addInterview")
                }
            }
            .padding(.top, 10)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(events) { event in
                    HStack(alignment: .top, spacing: 11) {
                        Circle().fill(event.id == events.first?.id ? TrackerLayout.accent : TrackerLayout.color("9BB6CD", dark: "788EA6"))
                            .frame(width: 7, height: 7).padding(.top, 7)
                            .frame(width: 8)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.summary ?? event.stage?.displayName ?? event.eventType.displayName)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.ink)
                                .accessibilityIdentifier("tracker.detail.event.summary")
                            HStack(spacing: 7) {
                                Text(event.occurredAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption).foregroundStyle(TrackerLayout.label)
                                if event.sourceType == .confirmedMail {
                                    Text("review.mail.source".localized).font(.caption2).foregroundStyle(TrackerLayout.blue)
                                        .padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(TrackerLayout.control, in: RoundedRectangle(cornerRadius: 3))
                                }
                            }
                        }
                    }
                    .padding(.bottom, 12)
                    .background(alignment: .leading) {
                        if event.id != events.last?.id {
                            TrackerLayout.panelBorder.frame(width: 1).padding(.top, 10)
                                .padding(.leading, 3.5).offset(y: 7)
                        }
                    }
                }
            }
            .padding(.leading, 6)
            ForEach(interviews.filter { $0.id != upcoming?.id }.sorted { $0.date > $1.date }) { interview in
                NavigationLink { InterviewDetailView(interview: interview) } label: {
                    TrackerRow(title: interview.typeDisplayName, symbol: "calendar",
                               subtitle: interview.date.formatted(date: .abbreviated, time: .omitted) + " · " + interview.startTime,
                               value: interview.status.displayName)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func materialContent(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrackerSectionHeading(title: "jojo.detail.information".localized) {}
                if let location = job.location, !location.isEmpty {
                    let url = webURL(location) ?? mapsURL(location)
                    let row = TrackerRow(title: location, symbol: "mappin", subtitle: "addjob.location.label".localized,
                                         showsChevron: url != nil)
                    if let url {
                        Link(destination: url) { row }.buttonStyle(.plain)
                    } else {
                        row
                    }
                }
                TrackerRow(title: "jobdetail.salary".localized, symbol: "banknote",
                           value: job.salary.isEmpty ? "jojo.detail.unfilled".localized : job.salary, showsChevron: false)
                if let source = job.sourceType {
                    TrackerRow(title: "jojo.detail.source".localized, symbol: "tray", value: source.displayName, showsChevron: false)
                }
                if let date = job.applicationDate {
                    TrackerRow(title: "jojo.detail.applied.date".localized, symbol: "calendar",
                               value: date.formatted(date: .abbreviated, time: .omitted), showsChevron: false)
                }
            TrackerSectionHeading(title: "review.detail.resume.original".localized) {
                if !job.isArchived {
                    Button("jobdetail.change.resume".localized) { showingResumeSelection = true }
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("tracker.detail.resume.select")
                }
            }
            .padding(.top, 17)
            if let id = job.selectedResumeId ?? job.resumeVersionID, let resume = dataManager.getResume(byId: id) {
                Button { previewResume(resume) } label: { TrackerRow(title: resume.name, symbol: "doc.text") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.detail.resume.preview")
            } else {
                TrackerRow(title: "jobdetail.no.resume.selected".localized, symbol: "doc.text", showsChevron: false)
            }
            if let raw = job.jobUrl, !raw.isEmpty {
                if let url = webURL(raw) {
                    Link(destination: url) {
                        TrackerRow(title: "review.detail.original".localized, symbol: "link")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.detail.url")
                } else { Text(raw).textSelection(.enabled) }
            }
            if let sourceURL = job.sourceURL, sourceURL != job.jobUrl, let url = webURL(sourceURL) {
                Link(destination: url) { TrackerRow(title: "jojo.detail.source".localized, symbol: "link") }.buttonStyle(.plain)
            }
            if [job.contactPerson, job.contactEmail, job.contactPhone].contains(where: { $0?.isEmpty == false }) {
                TrackerDetailGroup("jojo.detail.contacts".localized) {
                    ForEach(Array([job.contactPerson, job.contactEmail, job.contactPhone].compactMap { $0 }.filter { !$0.isEmpty }.enumerated()), id: \.offset) { _, contact in
                        Text(contact).textSelection(.enabled)
                    }
                }
                .padding(.top, 17)
            }
            if job.descriptionType == .text, let description = job.description, !description.isEmpty {
                TrackerDetailGroup("jojo.form.jd.text".localized) { Text(description).textSelection(.enabled).accessibilityIdentifier("tracker.detail.jd.text") }
            }
            if let paths = job.descriptionImagePaths, !paths.isEmpty {
                TrackerDetailGroup("jojo.form.jd.images".localized) { JobDescriptionImagesView(imagePaths: paths) }
            }
            if job.descriptionType == .images, let description = job.description, !description.isEmpty {
                TrackerDetailGroup("jojo.form.jd.text".localized) { Text(description).textSelection(.enabled).accessibilityIdentifier("tracker.detail.jd.text") }
            }
            if let snapshot = job.jobDescriptionSnapshot {
                TrackerDetailGroup("snapshot.title".localized) {
                    Text(snapshot).textSelection(.enabled)
                    if let captured = job.snapshotCapturedAt {
                        Text(captured.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Color.secondaryText)
                    }
                    if !job.isArchived {
                        Button("jojo.detail.snapshot.delete".localized, role: .destructive) { confirmation = .snapshot }
                    }
                }
            }
        }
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

private struct TrackerDetailGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrackerSectionHeading(title: title) {}
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ResumeFilePreview: Identifiable {
    let id = UUID()
    let url: URL
}

private enum DetailConfirmation: Identifiable {
    case restore, snapshot, archive, delete
    var id: String { String(describing: self) }
    var title: String {
        switch self {
        case .restore: "jobarchive.restore.title".localized
        case .snapshot: "jojo.detail.snapshot.confirm".localized
        case .archive: "tracker.design.archive.confirm".localized
        case .delete: "tracker.design.delete.confirm".localized
        }
    }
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
                            .accessibilityIdentifier("tracker.next.due")
                        Picker("jojo.next.reminder".localized, selection: $reminderChoice) {
                            Text("jojo.next.reminder.none".localized).tag(-1)
                            Text("jojo.next.reminder.hour".localized).tag(3_600)
                            Text("jojo.next.reminder.day".localized).tag(86_400)
                        }
                        .accessibilityIdentifier("tracker.next.reminder")
                        if reminderChoice >= 0 && dueAt.addingTimeInterval(TimeInterval(-reminderChoice)) <= Date() {
                            Text("jojo.next.reminder.past".localized).font(.footnote).foregroundStyle(Color.secondaryText)
                        }
                        if notificationsDenied && reminderChoice >= 0 {
                            Text("jojo.next.reminder.denied".localized).font(.footnote).foregroundStyle(Color.secondaryText)
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                Link("jojo.next.reminder.settings".localized, destination: url)
                                    .accessibilityIdentifier("tracker.next.settings")
                            }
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
            .task {
                notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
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

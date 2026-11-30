import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct AddJobView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var workflows = CustomWorkflowManager.shared
    let job: Job?
    @State private var draft: LocalJobDraft
    private let initial: LocalJobDraft
    private let initialDate = Date()
    @State private var discarding = false
    @State private var message: String?
    @State private var busy = false
    @State private var importing = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var preview: JDImagePreviewItem?
    @FocusState private var focused: Field?
    private enum Field: Hashable { case company, position, salary, location, url, description, notes, person, email, phone }

    init(job: Job? = nil) {
        self.job = job
        let draft = LocalJobDraft(job: job)
        self.initial = draft
        _draft = State(initialValue: draft)
    }
    private var editor: LocalJobEditor { LocalJobEditor(manager: dataManager) }
    private var changed: Bool { draft != initial }
    private var selectedWorkflow: CustomWorkflow? { workflows.workflow(id: draft.customWorkflowID) }
    private var workflowValid: Bool {
        draft.customWorkflowID == nil || selectedWorkflow?.stages.contains(where: { $0.id == draft.customStageID }) == true
    }
    private var urlValid: Bool { (try? LocalJobDraft.webURL(draft.jobURL)) != nil || draft.jobURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            TrackerFormIntro(title: job == nil ? "review.jobs.add".localized : LocalizedStrings.editJobTitle.localized,
                             subtitle: "tracker.design.form.job".localized, symbol: "briefcase")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))

            Section {
                field(LocalizedStrings.addJobCompanyName.localized, placeholder: LocalizedStrings.addJobCompanyPlaceholder.localized,
                      text: $draft.company, id: "tracker.form.company", focus: .company)
                field(LocalizedStrings.addJobPosition.localized, placeholder: LocalizedStrings.addJobPositionPlaceholder.localized,
                      text: $draft.position, id: "tracker.form.position", focus: .position)
            } header: { heading(LocalizedStrings.addJobBasicInfo.localized) } footer: {
                Text("jojo.form.required.help".localized).foregroundStyle(Color.secondaryText)
            }
            progressSection
            Section {
                field(LocalizedStrings.addJobSalary.localized, placeholder: LocalizedStrings.addJobSalaryPlaceholder.localized,
                      text: $draft.salary, id: "tracker.form.salary", focus: .salary)
                field("addjob.location.label".localized, placeholder: "addjob.location.placeholder".localized,
                      text: $draft.location, id: "tracker.form.location", focus: .location)
            } header: { heading("jojo.form.role.info".localized) }
            Section {
                Picker("jojo.detail.source".localized, selection: $draft.source) {
                    ForEach(ApplicationSourceType.allCases) { Text($0.displayName).tag($0) }
                }
                .accessibilityIdentifier("tracker.form.source")
                if !dataManager.resumes.isEmpty || draft.resumeID != nil {
                    Picker("jojo.form.resume".localized, selection: $draft.resumeID) {
                        Text("jojo.form.resume.none".localized).tag(UUID?.none)
                        ForEach(dataManager.resumes) { Text($0.name).tag(UUID?.some($0.id)) }
                        if let id = draft.resumeID, dataManager.getResume(byId: id) == nil {
                            Text("jojo.form.resume.missing".localized).tag(UUID?.some(id))
                        }
                    }
                    .accessibilityIdentifier("tracker.form.resume")
                }
                field("addjob.job.url.label".localized, placeholder: "https://…", text: $draft.jobURL, id: "tracker.form.url", focus: .url)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !urlValid { Label("jojo.form.error.url".localized, systemImage: "exclamationmark.circle").foregroundStyle(.red) }
            } header: { heading("jojo.form.source.title".localized) }
            Section {
                Picker("jojo.form.jd.display".localized, selection: $draft.descriptionType) {
                    Text("jojo.form.jd.text".localized).tag(DescriptionType.text)
                    Text("jojo.form.jd.images".localized).tag(DescriptionType.images)
                }
                .accessibilityIdentifier("tracker.form.jd.type")
                NavigationLink {
                    JDTextEditor(text: $draft.description)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("jojo.form.jd.text".localized)
                        Text(draft.description.isEmpty ? "jojo.form.jd.text.empty".localized : draft.description)
                            .font(.subheadline).foregroundStyle(Color.secondaryText).lineLimit(3)
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("tracker.form.jd.text")
                ForEach(Array(draft.images.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .center, spacing: 8) {
                        Button { showImage(item) } label: {
                            HStack(spacing: 12) {
                                JDThumbnail(image: editor.thumbnail(item))
                                Text(String(format: "jojo.form.image.number".localized, index + 1))
                                    .foregroundStyle(Color.primaryText)
                            }
                            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("tracker.form.image.preview.\(index)")
                        Menu {
                            if index > 0 { Button("jojo.form.image.up".localized) { draft.images.swapAt(index, index - 1) } }
                            if index + 1 < draft.images.count { Button("jojo.form.image.down".localized) { draft.images.swapAt(index, index + 1) } }
                            Button("jojo.form.image.remove".localized, role: .destructive) { draft.images.remove(at: index) }
                                .accessibilityIdentifier("tracker.form.image.remove")
                        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                        .accessibilityLabel(String(format: "jojo.form.image.actions".localized, index + 1))
                        .accessibilityIdentifier("tracker.form.image.menu.\(index)")
                    }
                }
                if draft.images.count < 5 {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: max(1, 5 - draft.images.count), matching: .images) {
                        Label("jojo.form.image.photos".localized, systemImage: "photo.on.rectangle")
                    }
                    .disabled(busy).accessibilityIdentifier("tracker.form.images.photos")
                    Button { importing = true } label: { Label("jojo.form.image.files".localized, systemImage: "folder") }
                        .disabled(busy).accessibilityIdentifier("tracker.form.images.files")
                }
            } header: { heading("jobdetail.job.description".localized) } footer: {
                Text("jojo.form.jd.help".localized).foregroundStyle(Color.secondaryText)
            }
            Section {
                TextField("jobdetail.notes".localized, text: $draft.notes,
                          prompt: Text("jojo.form.notes.placeholder".localized).foregroundColor(Color.secondaryText), axis: .vertical)
                    .lineLimit(4...12).focused($focused, equals: .notes).accessibilityIdentifier("tracker.form.notes")
            } header: { heading("jobdetail.notes".localized) }
            Section {
                field("jojo.form.contact.person".localized, placeholder: "jojo.form.optional".localized, text: $draft.contactPerson, id: "tracker.form.contact.person", focus: .person)
                field("jojo.form.contact.email".localized, placeholder: "jojo.form.optional".localized, text: $draft.contactEmail, id: "tracker.form.contact.email", focus: .email)
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                field("jojo.form.contact.phone".localized, placeholder: "jojo.form.optional".localized, text: $draft.contactPhone, id: "tracker.form.contact.phone", focus: .phone)
                    .keyboardType(.phonePad)
            } header: { heading("jojo.detail.contacts".localized) }
            if busy { Section { ProgressView("jojo.form.preparing".localized) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerSheetHeader(title: job == nil ? "review.jobs.add".localized : LocalizedStrings.editJobTitle.localized,
                               cancelIdentifier: "tracker.form.cancel") {
                focused = nil
                if changed { discarding = true } else { dismiss() }
            }
            .disabled(busy)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TrackerFormAction(title: (job == nil ? "review.jobs.add.record" : "common.save").localized, action: save)
                .disabled(!draft.requiredFieldsValid || !workflowValid || !urlValid || busy || (job != nil && !changed))
                .accessibilityIdentifier("tracker.form.save")
                .padding(.horizontal, TrackerLayout.inset)
                .padding(.vertical, 6)
                .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .interactiveDismissDisabled(changed || busy)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("common.done".localized) { focused = nil }.accessibilityIdentifier("tracker.form.keyboard.done")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                do { try append(try urls.map(LocalJDImage.read)) }
                catch { message = error.localizedDescription }
            case .failure(let error): if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
            }
        }
        .onChange(of: photoItems) { items in
            guard !items.isEmpty else { return }
            busy = true
            Task { @MainActor in
                defer { busy = false; photoItems = [] }
                do {
                    var images: [LocalJDImage] = []
                    for item in items {
                        guard let bytes = try await item.loadTransferable(type: Data.self) else { throw LocalJobError.invalidImage }
                        images.append(try LocalJDImage.selected(bytes))
                    }
                    try append(images)
                } catch { message = error.localizedDescription }
            }
        }
        .sheet(item: $preview) { JDImagePreview(image: $0.image) }
        .confirmationDialog("jojo.resume.discard.title".localized, isPresented: $discarding, titleVisibility: .visible) {
            Button("jojo.resume.discard".localized, role: .destructive) { dismiss() }
                .accessibilityIdentifier("tracker.form.discard")
            Button("common.cancel".localized, role: .cancel) {}
        }
        .alert("jojo.form.alert".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("common.done".localized) { message = nil }
                .accessibilityIdentifier("tracker.form.alert.close")
        } message: { Text(message ?? "") }
    }

    private var progressSection: some View {
        Section {
            if dataManager.isSubscriptionActive || draft.customWorkflowID != nil {
                Picker("addjob.workflow.plan".localized, selection: $draft.customWorkflowID) {
                    Text("workflow.builtin".localized).tag(UUID?.none)
                    ForEach(workflows.workflows.filter { dataManager.isSubscriptionActive || $0.id == job?.customWorkflowID }) {
                        Text($0.name).tag(UUID?.some($0.id))
                    }
                    if let id = draft.customWorkflowID, selectedWorkflow == nil {
                        Text("jojo.form.workflow.missing".localized).tag(UUID?.some(id))
                    }
                }
                .accessibilityIdentifier("tracker.form.workflow")
                .onChange(of: draft.customWorkflowID) { _ in draft.customStageID = selectedWorkflow?.stages.sorted { $0.order < $1.order }.first?.id }
            }
            if let workflow = selectedWorkflow {
                Picker(LocalizedStrings.addJobStatus.localized, selection: $draft.customStageID) {
                    if !workflow.stages.contains(where: { $0.id == draft.customStageID }) {
                        Text("jojo.form.workflow.select.stage".localized).tag(UUID?.none)
                    }
                    ForEach(workflow.stages.sorted { $0.order < $1.order }) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .accessibilityIdentifier("tracker.form.stage")
            } else if draft.customWorkflowID == nil {
                Picker("addjob.workflow.type".localized, selection: $draft.template) {
                    Text("addjob.workflow.international".localized).tag(WorkflowTemplate.international)
                    Text("addjob.workflow.campus".localized).tag(WorkflowTemplate.chinaCampus)
                }
                .accessibilityIdentifier("tracker.form.template")
                .onChange(of: draft.template) { _ in
                    let originalStage = draft.stage
                    draft.stage = .saved
                    if draft.stages.contains(originalStage) { draft.stage = originalStage }
                }
                Picker(LocalizedStrings.addJobStatus.localized, selection: $draft.stage) {
                    ForEach(draft.stages) { Text($0.displayName).tag($0) }
                }
                .accessibilityIdentifier("tracker.form.stage")
            }
            if !workflowValid { Label("jojo.form.error.workflow".localized, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            Toggle("jojo.form.date.include".localized, isOn: Binding(get: { draft.applicationDate != nil }, set: { draft.applicationDate = $0 ? initialDate : nil }))
                .accessibilityIdentifier("tracker.form.date.include")
            if draft.applicationDate != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text(LocalizedStrings.addJobDate.localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                    AccessibleDatePicker(title: LocalizedStrings.addJobDate.localized, selection: Binding(get: { draft.applicationDate ?? initialDate }, set: { draft.applicationDate = $0 }), components: .date)
                        .accessibilityIdentifier("tracker.form.date")
                }
            }
        } header: { heading("jojo.form.progress".localized) } footer: { Text("jojo.form.date.help".localized).foregroundStyle(Color.secondaryText) }
    }
    private func heading(_ text: String) -> some View { Text(text).foregroundStyle(Color.secondaryText) }
    private func field(_ title: String, placeholder: String, text: Binding<String>, id: String, focus: Field) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(Color.secondaryText)
            TextField(title, text: text, prompt: Text(placeholder).foregroundColor(Color.secondaryText))
                .focused($focused, equals: focus).accessibilityIdentifier(id)
                .modifier(TrackerFieldStyle())
        }
        .padding(.vertical, 4)
    }
    private func append(_ images: [LocalJDImage]) throws {
        guard draft.images.count + images.count <= 5 else { throw LocalJobError.imageCount }
        draft.images += images
        if !images.isEmpty { draft.descriptionType = .images }
    }
    private func showImage(_ item: LocalJDImage) {
        if let image = editor.image(item) { preview = JDImagePreviewItem(image: image) }
        else { message = "jojo.form.image.missing".localized }
    }
    private func save() {
        focused = nil; busy = true
        Task { @MainActor in
            await Task.yield()
            defer { busy = false }
            do { _ = try editor.save(draft, original: job); dismiss() }
            catch { message = error.localizedDescription }
        }
    }
}

private struct JDTextEditor: View {
    @Binding var text: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 260)
                    .accessibilityIdentifier("tracker.form.jd.editor")
            } footer: { Text("jojo.form.jd.text.help".localized).foregroundStyle(Color.secondaryText) }
        }
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("jojo.form.jd.text".localized).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("common.done".localized) { dismiss() }.accessibilityIdentifier("tracker.form.jd.done")
            }
        }
    }
}

struct JDThumbnail: View {
    let image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else { Image(systemName: "photo.badge.exclamationmark").foregroundStyle(Color.secondaryText) }
        }
        .frame(width: 56, height: 72).accessibilityHidden(true)
    }
}
struct JDImagePreviewItem: Identifiable { let id = UUID(); let image: UIImage }
struct JDImagePreview: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    var body: some View {
        NavigationStack {
            ZoomableImageView(image: image) {}
                .background(Color.secondaryBackground)
                .navigationTitle("jojo.form.image.preview".localized)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("common.done".localized) { dismiss() }.accessibilityIdentifier("tracker.jd.preview.done")
                    }
                }
                .accessibilityIdentifier("tracker.jd.preview.image")
        }
    }
}

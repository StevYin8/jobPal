import SwiftUI

struct WorkflowManagementView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = CustomWorkflowManager.shared
    @State private var editor: WorkflowSheet?
    @State private var showingUpgrade = false
    @State private var deleting: CustomWorkflow?

    private enum WorkflowSheet: Identifiable {
        case create, edit(CustomWorkflow)

        var id: String {
            switch self {
            case .create: return "new"
            case .edit(let workflow): return "edit-" + workflow.id.uuidString
            }
        }

        var workflow: CustomWorkflow? {
            switch self {
            case .create: return nil
            case .edit(let workflow): return workflow
            }
        }
    }

    var body: some View {
        List {
            if manager.hasReadFailure {
                Section {
                    Text("workflow.error.read".localized).foregroundStyle(Color.secondaryText)
                    Button("workflow.retry".localized) { manager.reloadFromLocalStorage() }
                        .accessibilityIdentifier("tracker.workflow.retry")
                    NavigationLink("jojo.profile.backup".localized) {
                        DataImportExportView().environmentObject(dataManager)
                    }
                }
            }
            Section {
                if manager.workflows.isEmpty && !manager.hasReadFailure {
                    Text("workflow.empty".localized).foregroundColor(.secondary)
                }
                ForEach(manager.workflows) { workflow in
                    Button {
                        editor = .edit(workflow)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workflow.name).foregroundColor(.primary)
                            Text(workflow.stages.sorted { $0.order < $1.order }.map(\.name).joined(separator: " · "))
                                .font(.caption).foregroundColor(.secondary).lineLimit(2)
                        }
                    }
                    .accessibilityIdentifier("tracker.workflow.row." + workflow.id.uuidString)
                    .swipeActions {
                        Button(role: .destructive) { deleting = workflow } label: {
                            Label("common.delete".localized, systemImage: "trash")
                        }
                    }
                    .disabled(manager.hasReadFailure)
                }
            } footer: {
                Text("workflow.footer".localized)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("workflow.title".localized)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    guard dataManager.isSubscriptionActive else {
                        showingUpgrade = true
                        return
                    }
                    editor = .create
                } label: { Image(systemName: "plus") }
                .disabled(manager.hasReadFailure)
                .accessibilityLabel("workflow.add".localized)
                .accessibilityIdentifier("tracker.workflow.add")
            }
        }
        .sheet(item: $editor) { item in
            NavigationView { WorkflowEditorView(workflow: item.workflow) }
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionUpgradeView().environmentObject(dataManager)
        }
        .confirmationDialog("workflow.delete.title".localized, isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { workflow in
            Button("common.delete".localized, role: .destructive) { delete(workflow); deleting = nil }
            Button("common.cancel".localized, role: .cancel) { deleting = nil }
        } message: { _ in Text("workflow.delete.message".localized) }
        .alert("common.error".localized, isPresented: Binding(get: { manager.actionError != nil && editor == nil }, set: { if !$0 { manager.dismissError() } })) {
            Button("common.ok".localized) { manager.dismissError() }
        } message: { Text(manager.actionError ?? "") }
    }

    private func delete(_ workflow: CustomWorkflow) {
        guard dataManager.localReadErrors.isEmpty else { return }
        guard manager.delete(workflow, expected: workflow) else { return }
        for job in dataManager.jobs where job.customWorkflowID == workflow.id {
            var updated = job
            updated.customWorkflowID = nil
            updated.customStageID = nil
            dataManager.updateJob(updated)
        }
    }
}

private struct WorkflowEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = CustomWorkflowManager.shared
    @State private var draft: CustomWorkflow
    private let initial: CustomWorkflow
    private let original: CustomWorkflow?
    @State private var discarding = false

    init(workflow: CustomWorkflow?) {
        let value = workflow ?? CustomWorkflow(
            name: "",
            stages: [
                CustomWorkflowStage(name: ApplicationStage.applied.displayName, mappedEventTypes: [.applied], legacyStatus: .applied, order: 0),
                CustomWorkflowStage(name: ApplicationStage.interview.displayName, mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 1),
                CustomWorkflowStage(name: ApplicationStage.offer.displayName, mappedEventTypes: [.offer], legacyStatus: .offer, order: 2)
            ]
        )
        initial = value
        original = workflow
        _draft = State(initialValue: value)
    }

    var body: some View {
        Form {
            if manager.hasReadFailure {
                Section {
                    Text("workflow.error.read".localized).foregroundStyle(Color.secondaryText)
                    Button("workflow.retry".localized) { manager.reloadFromLocalStorage() }
                }
            }
            Section("workflow.name".localized) {
                TextField("workflow.name.placeholder".localized, text: $draft.name)
                    .accessibilityIdentifier("tracker.workflow.name")
            }
            Section("workflow.stages".localized) {
                ForEach($draft.stages) { $stage in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("workflow.stage.name".localized, text: $stage.name)
                            .accessibilityIdentifier("tracker.workflow.stage.name." + stage.id.uuidString)
                        Picker("workflow.stage.status".localized, selection: $stage.legacyStatus) {
                            ForEach(JobStatus.allCases, id: \.self) { status in
                                Text(status.displayName).tag(status)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }
                .onDelete { draft.stages.remove(atOffsets: $0) }
                .onMove { draft.stages.move(fromOffsets: $0, toOffset: $1) }
                Button {
                    draft.stages.append(CustomWorkflowStage(
                        name: "", mappedEventTypes: [.note], legacyStatus: .applied,
                        order: draft.stages.count
                    ))
                } label: { Label("workflow.stage.add".localized, systemImage: "plus.circle") }
                .accessibilityIdentifier("tracker.workflow.stage.add")
            }
        }
        .navigationTitle("workflow.editor.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden).background(Color.background)
        .interactiveDismissDisabled(draft != initial)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel".localized) { if draft != initial { discarding = true } else { dismiss() } }
                    .accessibilityIdentifier("tracker.workflow.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("profile.save.button".localized) {
                    for index in draft.stages.indices {
                        draft.stages[index].mappedEventTypes = mappedEvents(for: draft.stages[index].legacyStatus)
                    }
                    if manager.save(draft, expected: original) { dismiss() }
                }
                .accessibilityIdentifier("tracker.workflow.save")
                .disabled(manager.hasReadFailure || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          draft.stages.isEmpty || draft.stages.contains { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
            ToolbarItem(placement: .navigationBarTrailing) { EditButton() }
        }
        .confirmationDialog("workflow.discard.title".localized, isPresented: $discarding, titleVisibility: .visible) {
            Button("workflow.discard.action".localized, role: .destructive) { dismiss() }
            Button("common.cancel".localized, role: .cancel) { }
        }
        .alert("common.error".localized, isPresented: Binding(get: { manager.actionError != nil }, set: { if !$0 { manager.dismissError() } })) {
            Button("common.ok".localized) { manager.dismissError() }
        } message: { Text(manager.actionError ?? "") }
    }

    private func mappedEvents(for status: JobStatus) -> [ApplicationEventType] {
        switch status {
        case .wishlist: return [.saved]
        case .applied: return [.applied, .assessment]
        case .interviewing: return [.recruiterScreen, .interview, .finalRound, .interviewRescheduled]
        case .offer: return [.offer]
        case .rejected: return [.rejected, .withdrawn]
        }
    }
}

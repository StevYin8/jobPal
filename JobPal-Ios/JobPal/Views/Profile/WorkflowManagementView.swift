import SwiftUI

struct WorkflowManagementView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = CustomWorkflowManager.shared
    private struct EditingDraft: Identifiable {
        let id = UUID()
        let workflow: CustomWorkflow?
    }
    @State private var editingDraft: EditingDraft?
    @State private var showingUpgrade = false
    @State private var deletingWorkflow: CustomWorkflow?
    @State private var failed = false

    var body: some View {
        List {
            Section {
                if manager.localReadFailed {
                    Label("jojo.workflow.unreadable".localized, systemImage: "exclamationmark.triangle")
                    Button("jojo.workflow.retry".localized) { manager.reloadFromLocalStorage() }
                } else if manager.workflows.isEmpty {
                    Text("workflow.empty".localized).foregroundColor(Color.secondaryText)
                }
                ForEach(manager.workflows) { workflow in
                    Button {
                        editingDraft = EditingDraft(workflow: workflow)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workflow.name).foregroundColor(.primary)
                            Text(workflow.stages.sorted { $0.order < $1.order }.map(\.name).joined(separator: " · "))
                                .font(.caption).foregroundColor(Color.secondaryText).lineLimit(2)
                        }
                    }
                    .accessibilityIdentifier("tracker.workflow.edit.\(workflow.id)")
                    .swipeActions {
                        Button(role: .destructive) { deletingWorkflow = workflow } label: {
                            Label("common.delete".localized, systemImage: "trash")
                        }
                    }
                }
            } footer: {
                Text("workflow.footer".localized).foregroundStyle(Color.secondaryText)
            }
        }
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("workflow.title".localized)
        .alert("jojo.workflow.delete.title".localized, isPresented: Binding(
            get: { deletingWorkflow != nil }, set: { if !$0 { deletingWorkflow = nil } }
        )) {
            Button("common.cancel".localized, role: .cancel) { deletingWorkflow = nil }
            Button("common.delete".localized, role: .destructive) {
                if let workflow = deletingWorkflow { delete(workflow) }
                deletingWorkflow = nil
            }
        } message: { Text("jojo.workflow.delete.detail".localized) }
        .alert("common.error".localized, isPresented: $failed) {
            Button("common.ok".localized, role: .cancel) {}
        } message: { Text("jojo.workflow.unreadable".localized) }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    guard dataManager.isSubscriptionActive else {
                        showingUpgrade = true
                        return
                    }
                    editingDraft = EditingDraft(workflow: nil)
                } label: { Label("jojo.workflow.add".localized, systemImage: "plus") }
                .disabled(manager.localReadFailed)
                .accessibilityIdentifier("tracker.workflow.add")
            }
        }
        .sheet(item: $editingDraft) { draft in
            NavigationStack { WorkflowEditorView(workflow: draft.workflow).environmentObject(dataManager) }
        }
        .sheet(isPresented: $showingUpgrade) {
            NavigationStack {
                SubscriptionUpgradeView().environmentObject(dataManager)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("common.done".localized) { showingUpgrade = false }
                                .accessibilityIdentifier("tracker.workflow.upgrade.close")
                        }
                    }
            }
        }
    }

    private func delete(_ workflow: CustomWorkflow) {
        guard dataManager.localReadErrors.isEmpty, !manager.localReadFailed else { failed = true; return }
        do { try dataManager.detachLocalWorkflow(workflow.id) }
        catch { failed = true; return }
        if !manager.delete(workflow) { failed = true }
    }
}

private struct WorkflowEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = CustomWorkflowManager.shared
    @EnvironmentObject private var dataManager: DataManager
    @State private var draft: CustomWorkflow
    private let initial: CustomWorkflow
    @State private var discarding = false
    @State private var failed = false

    init(workflow: CustomWorkflow?) {
        let initial = workflow ?? CustomWorkflow(
            name: "",
            stages: [
                CustomWorkflowStage(name: ApplicationStage.applied.displayName, mappedEventTypes: [.applied], legacyStatus: .applied, order: 0),
                CustomWorkflowStage(name: ApplicationStage.interview.displayName, mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 1),
                CustomWorkflowStage(name: ApplicationStage.offer.displayName, mappedEventTypes: [.offer], legacyStatus: .offer, order: 2)
            ]
        )
        self.initial = initial
        _draft = State(initialValue: initial)
    }

    var body: some View {
        Form {
            Section("workflow.name".localized) {
                TextField("workflow.name.placeholder".localized, text: $draft.name)
                    .accessibilityIdentifier("tracker.workflow.name")
            }
            Section("workflow.stages".localized) {
                ForEach($draft.stages) { $stage in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("workflow.stage.name".localized, text: $stage.name)
                            .accessibilityIdentifier("tracker.workflow.stage.name.\(stage.id)")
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
        .scrollContentBackground(.hidden).background(Color.background)
        .interactiveDismissDisabled(draft != initial)
        .navigationTitle("workflow.editor.title".localized)
        .confirmationDialog("jojo.resume.discard.title".localized, isPresented: $discarding, titleVisibility: .visible) {
            Button("jojo.resume.discard".localized, role: .destructive) { dismiss() }
                .accessibilityIdentifier("tracker.workflow.discard")
            Button("common.cancel".localized, role: .cancel) {}
        }
        .alert("common.error".localized, isPresented: $failed) {
            Button("common.ok".localized, role: .cancel) {}
        } message: { Text("jojo.workflow.save.failed".localized) }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("common.cancel".localized) { if draft != initial { discarding = true } else { dismiss() } }
                    .accessibilityIdentifier("tracker.workflow.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("common.save".localized) {
                    guard dataManager.localReadErrors.isEmpty else { failed = true; return }
                    let retained = Set(draft.stages.map(\.id))
                    guard !dataManager.jobs.contains(where: { $0.customWorkflowID == draft.id && $0.customStageID.map { !retained.contains($0) } == true }) else { failed = true; return }
                    for index in draft.stages.indices {
                        draft.stages[index].mappedEventTypes = mappedEvents(for: draft.stages[index].legacyStatus)
                    }
                    if manager.save(draft) { dismiss() } else { failed = true }
                }
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          draft.stages.isEmpty || draft.stages.contains { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                .accessibilityIdentifier("tracker.workflow.save")
            }
            ToolbarItem(placement: .navigationBarTrailing) { EditButton() }
        }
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

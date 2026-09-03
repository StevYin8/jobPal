import SwiftUI

struct WorkflowManagementView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = CustomWorkflowManager.shared
    @State private var editingWorkflow: CustomWorkflow?
    @State private var showingEditor = false
    @State private var showingUpgrade = false

    var body: some View {
        List {
            Section {
                if manager.workflows.isEmpty {
                    Text("workflow.empty".localized).foregroundColor(.secondary)
                }
                ForEach(manager.workflows) { workflow in
                    Button {
                        editingWorkflow = workflow
                        showingEditor = true
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workflow.name).foregroundColor(.primary)
                            Text(workflow.stages.sorted { $0.order < $1.order }.map(\.name).joined(separator: " · "))
                                .font(.caption).foregroundColor(.secondary).lineLimit(2)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { delete(workflow) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } footer: {
                Text("workflow.footer".localized)
            }
        }
        .navigationTitle("workflow.title".localized)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    guard dataManager.isSubscriptionActive else {
                        showingUpgrade = true
                        return
                    }
                    editingWorkflow = nil
                    showingEditor = true
                } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showingEditor) {
            NavigationView { WorkflowEditorView(workflow: editingWorkflow) }
        }
        .sheet(isPresented: $showingUpgrade) {
            SubscriptionUpgradeView().environmentObject(dataManager)
        }
    }

    private func delete(_ workflow: CustomWorkflow) {
        for job in dataManager.jobs where job.customWorkflowID == workflow.id {
            var updated = job
            updated.customWorkflowID = nil
            updated.customStageID = nil
            dataManager.updateJob(updated)
        }
        manager.delete(workflow)
    }
}

private struct WorkflowEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = CustomWorkflowManager.shared
    @State private var draft: CustomWorkflow

    init(workflow: CustomWorkflow?) {
        _draft = State(initialValue: workflow ?? CustomWorkflow(
            name: "",
            stages: [
                CustomWorkflowStage(name: "Applied", mappedEventTypes: [.applied], legacyStatus: .applied, order: 0),
                CustomWorkflowStage(name: "Interview", mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 1),
                CustomWorkflowStage(name: "Offer", mappedEventTypes: [.offer], legacyStatus: .offer, order: 2)
            ]
        ))
    }

    var body: some View {
        Form {
            Section("workflow.name".localized) {
                TextField("workflow.name.placeholder".localized, text: $draft.name)
            }
            Section("workflow.stages".localized) {
                ForEach($draft.stages) { $stage in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("workflow.stage.name".localized, text: $stage.name)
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
            }
        }
        .navigationTitle("workflow.editor.title".localized)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    for index in draft.stages.indices {
                        draft.stages[index].mappedEventTypes = mappedEvents(for: draft.stages[index].legacyStatus)
                    }
                    manager.save(draft)
                    dismiss()
                }
                .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          draft.stages.isEmpty || draft.stages.contains { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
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

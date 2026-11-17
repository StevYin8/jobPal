import SwiftUI

struct JobStageEditor: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var workflows = CustomWorkflowManager.shared
    let job: Job
    @State private var stage: ApplicationStage
    @State private var customStageID: UUID?
    @State private var message: String?

    init(job: Job) {
        self.job = job
        _stage = State(initialValue: job.detailedStage)
        let workflow = CustomWorkflowManager.shared.workflow(id: job.customWorkflowID)
        _customStageID = State(initialValue: workflow?.stages.first(where: { $0.id == job.customStageID })?.id)
    }

    private var workflow: CustomWorkflow? { workflows.workflow(id: job.customWorkflowID) }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Text(job.companyName).font(.headline)
                    Text(job.position).foregroundStyle(.secondary)
                }
                Section("jojo.interview.stage.current".localized) {
                    if let workflow {
                        Picker("jojo.interview.stage.current".localized, selection: $customStageID) {
                            if customStageID == nil { Text("jojo.form.workflow.select.stage".localized).tag(UUID?.none) }
                            ForEach(workflow.stages.sorted(by: { $0.order < $1.order })) {
                                Text($0.name).tag(UUID?.some($0.id))
                            }
                        }
                        .accessibilityIdentifier("tracker.stage.selection")
                    } else {
                        Picker("jojo.interview.stage.current".localized, selection: $stage) {
                            ForEach(ApplicationStage.allCases) { Text($0.displayName).tag($0) }
                        }
                        .accessibilityIdentifier("tracker.stage.selection")
                    }
                }
            }
            .navigationTitle("jojo.interview.stage".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("jojo.interview.stage.save".localized) {
                        var draft = LocalJobDraft(job: job)
                        draft.stage = stage
                        draft.customStageID = customStageID
                        if workflow == nil { draft.customWorkflowID = nil; draft.customStageID = nil }
                        do {
                            _ = try LocalJobEditor(manager: dataManager).save(draft, original: job)
                            dismiss()
                        } catch {
                            message = error.localizedDescription
                        }
                    }
                    .disabled(job.isArchived || (workflow != nil && workflow?.stages.contains(where: { $0.id == customStageID }) != true))
                    .accessibilityIdentifier("tracker.stage.save")
                }
            }
            .alert("jojo.form.alert".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("common.done".localized) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}

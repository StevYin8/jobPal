import SwiftUI

struct JobStageEditor: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var workflows = CustomWorkflowManager.shared
    let job: Job
    @State private var stage: ApplicationStage
    @State private var customStageID: UUID?
    @State private var message: String?

    init(job: Job, initialStage: ApplicationStage? = nil, initialCustomStageID: UUID? = nil) {
        self.job = job
        _stage = State(initialValue: initialStage ?? job.detailedStage)
        let workflow = CustomWorkflowManager.shared.workflow(id: job.customWorkflowID)
        _customStageID = State(initialValue: initialCustomStageID ?? workflow?.stages.first(where: { $0.id == job.customStageID })?.id)
    }

    private var workflow: CustomWorkflow? { workflows.workflow(id: job.customWorkflowID) }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    Text(job.companyName).font(.headline)
                    Text(job.position).foregroundStyle(Color.secondaryText)
                }
                Section("jojo.interview.stage.current".localized) {
                    StageTrack(job: job, stage: stage, customStageID: customStageID) { selected, custom in
                        stage = selected
                        customStageID = custom
                    }
                    Text("点选只修改草稿，保存后生效；回退保留面试、附件和历史。")
                        .font(.caption).foregroundStyle(Color.secondaryText)

                }
            }
            .accessibilityIdentifier("tracker.stage.editor")
            .navigationTitle("jojo.interview.stage".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) { dismiss() }
                        .accessibilityIdentifier("tracker.stage.cancel")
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

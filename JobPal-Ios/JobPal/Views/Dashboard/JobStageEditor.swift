import SwiftUI

struct JobStageEditor: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var workflows = CustomWorkflowManager.shared
    let job: Job
    @State private var stage: ApplicationStage
    @State private var customStageID: UUID?
    @State private var message: String?
    @State private var showsAll = false
    @State private var recordDate = Date()
    @State private var note = ""

    init(job: Job) {
        self.job = job
        _stage = State(initialValue: job.detailedStage)
        let workflow = CustomWorkflowManager.shared.workflow(id: job.customWorkflowID)
        _customStageID = State(initialValue: workflow?.stages.first(where: { $0.id == job.customStageID })?.id)
    }

    private var workflow: CustomWorkflow? { workflows.workflow(id: job.customWorkflowID) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("jojo.interview.stage".localized)
                    .font(.title3.bold()).foregroundStyle(TrackerLayout.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                TrackerIconButton(symbol: "xmark", title: "common.cancel".localized) { dismiss() }
            }
            .padding(.bottom, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(job.companyName + " · " + job.position)
                        .font(.footnote).foregroundStyle(TrackerLayout.label)
                    VStack(spacing: 0) {
                        if let workflow {
                            ForEach(workflow.stages.sorted(by: { $0.order < $1.order })) { option in
                                choice(option.name, selected: customStageID == option.id) { customStageID = option.id }
                            }
                        } else {
                            ForEach(stageOptions) { option in
                                choice(option.displayName, selected: stage == option) { stage = option }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .modifier(TrackerPaper())
                    if workflow == nil {
                        Button((showsAll ? "tracker.design.stage.less" : "tracker.design.stage.all").localized) { showsAll.toggle() }
                            .font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        DatePicker("tracker.design.stage.date".localized, selection: $recordDate, in: ...Date(), displayedComponents: .date)
                            .accessibilityIdentifier("tracker.stage.date")
                        TrackerLayout.divider.frame(height: 1)
                        TextField("jobdetail.notes".localized, text: $note, axis: .vertical)
                            .accessibilityIdentifier("tracker.stage.note")
                    }
                    .padding(12)
                    .modifier(TrackerPaper())
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            TrackerFormAction(title: "jojo.interview.stage.save".localized, action: save)
            .padding(.top, 8)
            .disabled(job.isArchived || (workflow == nil ? stage == job.detailedStage :
                customStageID == job.customStageID || workflow?.stages.contains(where: { $0.id == customStageID }) != true))
            .accessibilityIdentifier("tracker.stage.save")
        }
        .padding(.horizontal, TrackerLayout.inset)
        .padding(.top, 24)
        .padding(.bottom, 10)
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .alert("jojo.form.alert".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("common.done".localized) { message = nil }
        } message: { Text(message ?? "") }
    }

    private var stageOptions: [ApplicationStage] {
        guard !showsAll else { return ApplicationStage.allCases }
        let primary: Set<ApplicationStage> = [.saved, .applied, .interview, .offer, .rejected, stage, job.detailedStage]
        return ApplicationStage.allCases.filter { primary.contains($0) }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? TrackerLayout.blue : TrackerLayout.label)
                    .accessibilityHidden(true)
                Text(title).foregroundStyle(TrackerLayout.ink)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(TrackerLayout.blue).accessibilityHidden(true) }
            }
            .font(.subheadline)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        var draft = LocalJobDraft(job: job)
        draft.stage = stage
        draft.customStageID = customStageID
        if workflow == nil { draft.customWorkflowID = nil; draft.customStageID = nil }
        do {
            _ = try LocalJobEditor(manager: dataManager).save(draft, original: job, stageRecord: .init(date: recordDate, note: note))
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}

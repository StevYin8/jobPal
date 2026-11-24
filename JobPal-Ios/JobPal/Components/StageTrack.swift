import SwiftUI

/// Selection only changes the caller's draft. No persistence or automatic status projection.
struct StageTrack: View {
    @EnvironmentObject private var manager: DataManager
    let job: Job
    let stage: ApplicationStage
    let customStageID: UUID?
    var select: ((ApplicationStage, UUID?) -> Void)? = nil
    private var isChinese: Bool { LanguageManager.shared.actualLanguage == .chinese }

    private struct Node: Identifiable {
        let id: String
        let title: String
        let stage: ApplicationStage
        var custom: UUID? = nil
        var selectable = true
    }
    private var nodes: [Node] {
        if let workflow = CustomWorkflowManager.shared.workflow(id: job.customWorkflowID) {
            return workflow.stages.sorted { $0.order < $1.order }.map {
                Node(id: $0.id.uuidString, title: $0.name, stage: .migrated(from: $0.legacyStatus), custom: $0.id)
            }
        }
        let stages: [ApplicationStage] = job.workflowTemplateID == .chinaCampus
            ? [.saved, .applied, .assessment, .groupInterview, .firstRound, .secondRound, .finalRound, .offer, .rejected, .withdrawn]
            : [.saved, .applied, .assessment, .recruiterScreen, .interview, .offer, .rejected, .withdrawn]
        var result = stages.map { Node(id: $0.rawValue, title: $0.displayName, stage: $0) }
        if !stages.contains(stage) { result.insert(Node(id: stage.rawValue, title: stage.displayName, stage: stage), at: 2) }
        let interviews = manager.interviews.filter { $0.jobId == job.id }.sorted { $0.date < $1.date }
        let index = result.firstIndex { $0.stage == .offer } ?? result.count
        result.insert(contentsOf: interviews.enumerated().map { i, interview in
            Node(id: interview.id.uuidString, title: isChinese ? "面试 \(i + 1)" : "Interview \(i + 1)", stage: .interview, selectable: false)
        }, at: index)
        return result
    }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 6) {
                ForEach(nodes) { node in
                    let selected = node.selectable && (node.custom != nil ? node.custom == customStageID : node.stage == stage)
                    Group {
                        if let select, node.selectable {
                            Button { select(node.stage, node.custom) } label: { label(node, selected) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("tracker.stage.node." + node.id)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityHint(isChinese ? "点选修改草稿，保存后生效" : "Select a draft stage, then save to apply")
                        } else {
                            label(node, selected)
                        }
                    }
                    .accessibilityLabel(node.title + (selected ? (isChinese ? "，当前阶段" : ", current stage") : ""))
                }
            }
        }
        .accessibilityIdentifier("tracker.stage.track")
    }
    private func label(_ node: Node, _ selected: Bool) -> some View {
        VStack(spacing: 4) {
            Image(systemName: selected ? "circle.inset.filled" : "circle")
                .foregroundStyle(selected ? Color.primaryAccent : Color.secondaryText)
                .accessibilityHidden(true)
            Text(node.title).font(.caption).fixedSize()
                .foregroundStyle(selected ? Color.primaryText : Color.secondaryText)
        }
        .frame(minWidth: 44, minHeight: 44)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .background(selected ? Color.jojoSurface : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

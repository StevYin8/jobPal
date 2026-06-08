import SwiftUI

private struct ResumeAgentWorkspacePanel: Identifiable {
    let id: String
    let view: AnyView
}

private struct EnrichmentConversationMessage: Identifiable {
    enum Role {
        case system
        case user
        case agent
        case reviewer

        var title: String {
            switch self {
            case .system: return "系统"
            case .user: return "你"
            case .agent: return "Agent"
            case .reviewer: return "Reviewer"
            }
        }

        var tint: Color {
            switch self {
            case .system: return Color(hex: "2563EB")
            case .user: return Color(hex: "7C3AED")
            case .agent: return Color(hex: "10B981")
            case .reviewer: return Color(hex: "F59E0B")
            }
        }

        var background: Color {
            switch self {
            case .system: return Color(hex: "EFF6FF")
            case .user: return Color(hex: "F5F3FF")
            case .agent: return Color(hex: "ECFDF5")
            case .reviewer: return Color(hex: "FFF7ED")
            }
        }
    }

    let id = UUID()
    let role: Role
    let text: String
}

private struct ResumeAgentWorkspaceView: View {
    let overviewPanels: [ResumeAgentWorkspacePanel]
    let editorPanels: [ResumeAgentWorkspacePanel]

    var body: some View {
        VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Resume Agent Workspace")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Text("把 Agent 控制、审稿、质量门和结构化编辑区收口到统一工作区，避免页面心智继续发散。")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)

            VStack(spacing: 16) {
                ForEach(overviewPanels) { panel in
                    panel.view
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("结构化编辑工作区")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                    .padding(.horizontal, 16)

                VStack(spacing: 16) {
                    ForEach(editorPanels) { panel in
                        panel.view
                    }
                }
            }
        }
    }
}

struct ResumeTemplateBuilderView: View {
    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var dataManager: DataManager

    @StateObject private var careerProfileService = CareerProfileService.shared
    @StateObject private var userProfileManager = UserProfileManager.shared

    @State private var isProcessing = false
    @State private var isLoadingRemoteProfile = false
    @State private var selectedResumeId: UUID?
    @State private var selectedResumeText = ""
    @State private var selectedTemplate: ResumeTemplate = .professional
    @State private var currentMode: AIResumeBuilderView.EntryMode = .createFromProfile

    @State private var showUpgradePrompt = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var generatedDocument: ResumeDocument?
    @State private var showSuggestionsSheet = false
    @State private var pendingExportAction: WorkspaceExportAction?
    @State private var showExportConfirmation = false
    @State private var activeTuneTarget: EditorTuneTarget?
    @State private var tuneInstruction = ""
    @State private var isTuningSection = false
    @State private var pendingEnrichmentPrompts: [String] = []
    @State private var enrichmentSuggestionId: UUID?
    @State private var enrichmentConversationMessages: [EnrichmentConversationMessage] = []
    @State private var polishConversationMessages: [EnrichmentConversationMessage] = []
    @State private var exportConversationMessages: [EnrichmentConversationMessage] = []
    @State private var builderNote = ""
    @State private var selectedOptimizeFocus: OptimizeFocus = .balanced
    @State private var showStrategyConfirmation = false
    @State private var hasConfirmedCurrentStrategy = false
    @State private var isAdvancedStrategyExpanded = false
    @State private var supplementalTargetRole = ""
    @State private var supplementalHighlights = ""
    @State private var supplementalConstraints = ""
    @State private var hasAcknowledgedDiagnosis = false
    @State private var previewPDFURL: URL?
    @State private var showGeneratedPreview = false
    @State private var generationStage: GenerationStage?
    @State private var generationStageMessage = ""
    @State private var showTemplateGallery = false
    @State private var diagnosisHighlights: [String] = []
    @State private var currentAgentStage: ResumeAgentStage = .diagnose
    @State private var restoredHistoryRecord: AIResumeWorkspaceHistoryRecord?
    @State private var currentHistoryRecordId: UUID?
    private let preferredResumeId: UUID?
    private let forcedEntryMode: AIResumeBuilderView.EntryMode?
    private let autoGenerateOnAppear: Bool
    private let initialHistoryRecord: AIResumeWorkspaceHistoryRecord?
    @State private var hasAttemptedAutoGeneration = false

    var onComplete: (Resume?) -> Void

    private enum WorkspaceExportAction {
        case saveDraft
        case exportPDF

        var buttonTitle: String {
            switch self {
            case .saveDraft:
                return "保存文本稿"
            case .exportPDF:
                return "导出 PDF"
            }
        }

        var format: ExportFormat {
            switch self {
            case .saveDraft:
                return .txt
            case .exportPDF:
                return .pdf
            }
        }
    }

    init(
        preferredResume: Resume? = nil,
        entryMode: AIResumeBuilderView.EntryMode? = nil,
        autoGenerateOnAppear: Bool = false,
        initialHistoryRecord: AIResumeWorkspaceHistoryRecord? = nil,
        onComplete: @escaping (Resume?) -> Void
    ) {
        self.preferredResumeId = preferredResume?.id
        self.forcedEntryMode = entryMode
        self.autoGenerateOnAppear = autoGenerateOnAppear
        self.initialHistoryRecord = initialHistoryRecord
        self.onComplete = onComplete
    }


    private enum GenerationStage: String, CaseIterable, Identifiable {
        case preparing = "准备上下文"
        case summary = "生成个人优势"
        case experience = "生成经历项目"
        case skills = "生成技能关键词"
        case finalizing = "整合最终稿"
        case reviewing = "AI 审稿"
        case rendering = "生成预览"

        var id: String { rawValue }

        var detail: String {
            switch self {
            case .preparing:
                return "正在读取职业档案、求职意向和当前简历。"
            case .summary:
                return "AI 正在先写个人优势，确定这版简历的开头定位。"
            case .experience:
                return "AI 正在重写工作/实习经历和项目经历。"
            case .skills:
                return "AI 正在整理技能、关键词和证书表达。"
            case .finalizing:
                return "AI 正在把各模块整合成统一风格的完整简历。"
            case .reviewing:
                return "AI reviewer 正在做质量检验与风险审稿。"
            case .rendering:
                return "正在生成 PDF 预览，马上就能浏览成品。"
            }
        }
    }

    private enum ResumeAgentStage: String, CaseIterable, Identifiable {
        case diagnose = "诊断"
        case recommend = "推荐"
        case prepare = "准备"
        case generate = "生成"
        case enrich = "补全"
        case polish = "打磨"
        case confirm = "确认"
        case export = "导出"

        var id: String { rawValue }

        var title: String { rawValue }

        var subtitle: String {
            switch self {
            case .diagnose:
                return "判断资料、目标岗位与当前阻塞项。"
            case .recommend:
                return "推荐更合适的路径与模板。"
            case .prepare:
                return "确认资料已足够支撑生成。"
            case .generate:
                return "生成或重写目标岗位简历。"
            case .enrich:
                return "补项目、补量化结果、补关键词。"
            case .polish:
                return "按 reviewer 建议继续打磨表达。"
            case .confirm:
                return "导出前确认是否适合投递。"
            case .export:
                return "保存文本稿或导出 PDF。"
            }
        }
    }

    private enum OptimizeFocus: String, CaseIterable, Identifiable {
        case balanced = "综合优化"
        case ats = "ATS 友好"
        case results = "突出成果"
        case concise = "压缩一页"
        case leadership = "突出管理"

        var id: String { rawValue }

        var subtitle: String {
            switch self {
            case .balanced: return "默认平衡表达、结构和可读性"
            case .ats: return "优先关键词覆盖、结构规整、机器可读"
            case .results: return "优先量化结果与业务贡献"
            case .concise: return "优先删繁就简，压缩到更利于投递的长度"
            case .leadership: return "优先强调带队、协同和业务 ownership"
            }
        }
    }

    private enum EditorTuneTarget: Identifiable {
        case summary
        case workExperience(UUID)
        case project(UUID)
        case skills

        var id: String {
            switch self {
            case .summary:
                return "summary"
            case .workExperience(let id):
                return "work_\(id.uuidString)"
            case .project(let id):
                return "project_\(id.uuidString)"
            case .skills:
                return "skills"
            }
        }

        var sectionKey: String {
            switch self {
            case .summary:
                return "summary"
            case .workExperience:
                return "work_experience"
            case .project:
                return "project"
            case .skills:
                return "skills"
            }
        }

        var title: String {
            switch self {
            case .summary:
                return "微调个人简介"
            case .workExperience:
                return "微调工作经历"
            case .project:
                return "微调项目经历"
            case .skills:
                return "微调技能证书"
            }
        }
    }

    private struct EnrichmentStep: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let prompt: String
        let isCompleted: Bool
    }

    private var modeSpecificSection: some View {
        Group {
            if currentMode == .optimizeExisting {
                resumeSelectionSection
            } else {
                careerProfileSection
                jobIntentionSection
            }
        }
    }

    private var overviewWorkspacePanels: [ResumeAgentWorkspacePanel] {
        var panels: [ResumeAgentWorkspacePanel] = [
            ResumeAgentWorkspacePanel(id: "control_center", view: AnyView(agentControlCenterSection)),
            ResumeAgentWorkspacePanel(id: "stage", view: AnyView(agentStageSection)),
            ResumeAgentWorkspacePanel(id: "next_action", view: AnyView(agentNextActionSection))
        ]

        if hasUnifiedConversation {
            panels.append(ResumeAgentWorkspacePanel(id: "conversation_hub", view: AnyView(agentConversationHubSection)))
        }

        panels.append(contentsOf: [
            ResumeAgentWorkspacePanel(id: "reviewer", view: AnyView(reviewerGateSection)),
            ResumeAgentWorkspacePanel(id: "quality", view: AnyView(qualityGateSection)),
            ResumeAgentWorkspacePanel(id: "revision_history", view: AnyView(revisionHistorySection)),
            ResumeAgentWorkspacePanel(id: "preview", view: AnyView(generatedPreviewEntrySection))
        ])

        return panels
    }

    private var editorWorkspacePanels: [ResumeAgentWorkspacePanel] {
        [
            ResumeAgentWorkspacePanel(id: "overview", view: AnyView(workspaceOverviewSection)),
            ResumeAgentWorkspacePanel(id: "basic_info", view: AnyView(basicInfoSection)),
            ResumeAgentWorkspacePanel(id: "education", view: AnyView(educationSection)),
            ResumeAgentWorkspacePanel(id: "summary", view: AnyView(summaryEditorSection)),
            ResumeAgentWorkspacePanel(id: "experience", view: AnyView(experienceSection)),
            ResumeAgentWorkspacePanel(id: "projects", view: AnyView(projectsSection)),
            ResumeAgentWorkspacePanel(id: "skills", view: AnyView(skillsSection)),
            ResumeAgentWorkspacePanel(id: "suggestions", view: AnyView(suggestionEntrySection)),
            ResumeAgentWorkspacePanel(id: "export", view: AnyView(exportActionSection))
        ]
    }

    private var generatedWorkspaceSection: some View {
        ResumeAgentWorkspaceView(
            overviewPanels: overviewWorkspacePanels,
            editorPanels: editorWorkspacePanels
        )
    }

    private var scrollContent: some View {
        VStack(spacing: 24) {
            headerSection
            modeSelectionSection
            diagnosisSection
            diagnosisConfirmationSection
            templateSelectionSection
            generationReadinessSection
            modeSpecificSection
            strategyConfirmationSection
            advancedStrategySection
            generateButton
            if isProcessing {
                progressSection
            }

            if generatedDocument != nil {
                generatedWorkspaceSection
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.bottom, 24)
    }

    private var contentView: some View {
        ScrollView {
            scrollContent
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationBarTitle("AI 简历工作台", displayMode: .inline)
        .navigationBarItems(
            leading: Button("取消") {
                presentationMode.wrappedValue.dismiss()
                onComplete(nil)
            },
            trailing: Button(suggestionButtonTitle) {
                showSuggestionsSheet = true
            }
            .disabled(generatedDocument == nil)
        )
        .alert(isPresented: $showAlert) {
            Alert(
                title: Text("提示"),
                message: Text(alertMessage),
                dismissButton: .default(Text("确定"))
            )
        }
        .alert("继续导出？", isPresented: $showExportConfirmation, presenting: pendingExportAction) { action in
            Button("取消", role: .cancel) {
                pendingExportAction = nil
            }
            Button(action.buttonTitle) {
                executeExport(action)
            }
        } message: { _ in
            Text(alertMessage)
        }
        .sheet(isPresented: $showUpgradePrompt) {
            UpgradePromptView(
                title: "需要升级到专业版",
                message: "AI 简历功能需要专业版订阅才能使用",
                onUpgrade: {
                    showUpgradePrompt = false
                },
                onCancel: {
                    showUpgradePrompt = false
                }
            )
        }
    }

    private var suggestionButtonTitle: String {
        generatedDocument == nil ? "建议补充项" : "查看建议"
    }

    var body: some View {
        NavigationView {
            contentView
        }
        .sheet(isPresented: $showSuggestionsSheet) {
            NavigationView {
                SuggestionListView(
                    suggestions: suggestionsBinding,
                    onAccept: { item in
                        acceptSuggestion(item)
                    },
                    onEdit: { _ in
                    },
                    onReject: { item in
                        rejectSuggestion(item)
                    }
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") {
                            showSuggestionsSheet = false
                        }
                    }
                }
            }
        }
        .sheet(item: $activeTuneTarget) { target in
            NavigationView {
                sectionTuneSheet(for: target)
            }
        }
        .sheet(isPresented: $showGeneratedPreview) {
            generatedPreviewSheet
        }
        .sheet(isPresented: $showTemplateGallery) {
            templateGallerySheet
        }
        .onAppear {
            checkSubscriptionStatus()
            applyInitialModeRules()
            bootstrapLocalData()
            rebuildDiagnosisHighlights()
            refreshRemoteProfile()
            if let initialHistoryRecord, restoredHistoryRecord?.id != initialHistoryRecord.id {
                restoreFromHistory(initialHistoryRecord)
            }
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: currentMode) { mode in
            if mode == .optimizeExisting {
                bootstrapLocalData()
            }
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: dataManager.resumes) { _ in
            if selectedResume == nil {
                bootstrapLocalData()
            }
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: selectedTemplate) { template in
            invalidateStrategyConfirmation()
            updateDocument { document in
                document.currentTemplate = template
            }
        }
        .onChange(of: selectedResumeId) { _ in
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: selectedResumeText) { _ in
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: userProfileManager.jobIntention) { _ in
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
        .onChange(of: careerProfileService.profile.completeness) { _ in
            rebuildDiagnosisHighlights()
            invalidateStrategyConfirmation()
            triggerAutoGenerationIfNeeded()
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(
                            colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(10)
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 4) {
                    Text("AI 简历工作台")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)

                    Text("先看成品模板，再补齐信息，再生成可投递简历。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(3)
                }

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var diagnosisSection: some View {
        WorkspaceSectionCard(
            title: "Agent 诊断",
            subtitle: "先判断当前资料和目标岗位，再决定该优化、重建还是继续补信息。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                diagnosisSummaryBanner

                VStack(spacing: 8) {
                    readinessRow(
                        title: "推荐路径",
                        detail: recommendedPathDescription,
                        isDone: true
                    )

                    readinessRow(
                        title: "目标岗位状态",
                        detail: currentTargetPositionSummary,
                        isDone: hasJobIntentionContent
                    )

                    readinessRow(
                        title: "资料完整度",
                        detail: profileReadinessSummary,
                        isDone: hasCareerProfileContent(careerProfileService.profile) || hasSelectedResumeText
                    )
                }

                if !diagnosisHighlights.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前建议动作")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color.primaryText)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(diagnosisHighlights, id: \.self) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "arrow.up.right.circle.fill")
                                        .foregroundColor(Color.primaryAccent)
                                        .padding(.top, 1)
                                    Text(item)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.primaryText)
                                        .lineSpacing(3)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color(hex: "F8F8F8"))
                        .cornerRadius(10)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var diagnosisConfirmationSection: some View {
        Group {
            if shouldShowDiagnosisConfirmation {
                WorkspaceSectionCard(
                    title: "补充关键信息",
                    subtitle: "资料模糊时先补 1-3 个关键点，后面会按模块生成，避免整份简历写偏。"
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        if !diagnosisQuestions.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(diagnosisQuestions, id: \.self) { question in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "questionmark.circle.fill")
                                            .foregroundColor(Color(hex: "F59E0B"))
                                            .padding(.top, 1)
                                        Text(question)
                                            .font(.system(size: 12))
                                            .foregroundColor(Color.primaryText)
                                            .lineSpacing(3)
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                            .padding(12)
                            .background(Color(hex: "FFF7ED"))
                            .cornerRadius(10)
                        }

                        WorkspaceMultilineField(
                            title: "目标岗位/方向",
                            text: $supplementalTargetRole,
                            minHeight: 58
                        )

                        WorkspaceMultilineField(
                            title: "最想突出的经历或成果",
                            text: $supplementalHighlights,
                            minHeight: 86
                        )

                        WorkspaceMultilineField(
                            title: "不希望 AI 怎么写",
                            text: $supplementalConstraints,
                            minHeight: 70
                        )

                        Button {
                            hasAcknowledgedDiagnosis = true
                            if !supplementalTargetRole.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                !supplementalHighlights.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                !supplementalConstraints.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                isAdvancedStrategyExpanded = true
                                builderNote = mergeSupplementalNote()
                            }
                        } label: {
                            Label("已补充，继续", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.primaryAccent)
                                .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var agentControlCenterSection: some View {
        WorkspaceSectionCard(
            title: "Agent 控制中心",
            subtitle: "把阶段、阻塞项、下一步动作和输出资格收口到同一个总控面板里。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    WorkspaceMetricPill(title: "当前阶段", value: currentAgentStage.title)
                    WorkspaceMetricPill(title: "下一步", value: primaryActionLabel)
                    WorkspaceMetricPill(title: "输出资格", value: exportEligibilityLabel)
                }

                Text(agentCommandDeckSummary)
                    .font(.system(size: 13))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(agentCommandDeckBackground)
                    .cornerRadius(10)

                if !commandDeckHighlights.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(commandDeckHighlights, id: \.self) { item in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "point.forward.to.point.capsulepath")
                                    .foregroundColor(Color.primaryAccent)
                                    .padding(.top, 1)
                                Text(item)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.primaryText)
                                    .lineSpacing(3)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var agentStageSection: some View {
        WorkspaceSectionCard(
            title: "Agent 工作流阶段",
            subtitle: "把当前流程状态收口成明确阶段，避免用户不知道下一步该做什么。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "point.topleft.down.curvedto.point.bottomright.up.fill")
                        .foregroundColor(Color.primaryAccent)
                    Text("当前阶段：\(currentAgentStage.title)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Spacer()
                }

                Text(currentAgentStage.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(4)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(ResumeAgentStage.allCases.enumerated()), id: \.element.id) { index, stage in
                            let isActive = stage == currentAgentStage
                            let isDone = index < currentAgentStageIndex
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Image(systemName: isDone ? "checkmark.circle.fill" : (isActive ? "arrow.triangle.2.circlepath.circle.fill" : "circle"))
                                        .foregroundColor(isDone ? Color(hex: "10B981") : (isActive ? Color.primaryAccent : Color.tertiaryText))
                                    Text(stage.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(isActive ? Color.primaryText : Color.secondaryText)
                                }
                                Text(stage.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.secondaryText)
                                    .lineSpacing(3)
                                    .frame(width: 120, alignment: .leading)
                            }
                            .padding(10)
                            .background(isActive ? Color.primaryAccent.opacity(0.08) : Color(hex: "F8F8F8"))
                            .cornerRadius(10)
                        }
                    }
                    .padding(.vertical, 2)
                }

                Text(agentStageGuidance)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "F8F8F8"))
                    .cornerRadius(10)
            }
        }
        .padding(.horizontal, 16)
    }

    private var agentNextActionSection: some View {
        WorkspaceSectionCard(
            title: "Agent 下一步动作",
            subtitle: "把 reviewer、补全建议和导出门统一成一个持续可见的动作面板。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                let nextActions = agentNextActions

                if nextActions.isEmpty {
                    Text("当前没有额外动作，继续保持现有版本即可。")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: "F8F8F8"))
                        .cornerRadius(10)
                } else {
                    ForEach(nextActions) { action in
                        Button {
                            runAgentNextAction(action)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: action.icon)
                                    .foregroundColor(action.tint)
                                    .frame(width: 18)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(action.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(Color.primaryText)
                                    Text(action.subtitle)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                        .lineSpacing(3)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color.tertiaryText)
                                    .padding(.top, 2)
                            }
                            .padding(12)
                            .background(action.backgroundColor)
                            .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var diagnosisSummaryBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(diagnosisHeadline)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color.primaryText)
            Text(diagnosisSupportingText)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.primaryAccent.opacity(0.08))
        .cornerRadius(10)
    }

    private var templateSelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("选择简历版式")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)

                    Text("这里选的是最终 PDF 的视觉版式和模块组织方式。系统会先给推荐模板，你也可以随时改选。")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(4)
                }
                Spacer()
                Button("看完整模板") {
                    showTemplateGallery = true
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.primaryAccent)
            }

            recommendedTemplateCallout
            currentTemplateHeroCard

            VStack(spacing: 12) {
                ForEach(ResumeTemplate.allCases, id: \.self) { template in
                    ResumeTemplatePreviewCard(
                        template: template,
                        isSelected: selectedTemplate == template
                    ) {
                        selectedTemplate = template
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .accessibilityIdentifier("resume_workspace_template_selection")
    }

    private var recommendedTemplateCallout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles.rectangle.stack")
                    .foregroundColor(Color.primaryAccent)
                Text("系统当前推荐：\(recommendedTemplate.displayName)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Spacer()
                if selectedTemplate != recommendedTemplate {
                    Button("一键切换") {
                        selectedTemplate = recommendedTemplate
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.primaryAccent)
                }
            }

            Text(recommendedTemplateReason)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(hex: "F5F3FF"))
        .cornerRadius(10)
    }

    private var modeSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择生成模式")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Picker("生成模式", selection: $currentMode) {
                Text("优化已有").tag(AIResumeBuilderView.EntryMode.optimizeExisting)
                Text("新建简历").tag(AIResumeBuilderView.EntryMode.createFromProfile)
            }
            .pickerStyle(.segmented)

            Text(AIResumeModePolicy.statusText(for: currentMode))
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            Text(currentMode == .optimizeExisting
                 ? "已切到优化模式：下方会立即显示可优化的简历和优化策略。"
                 : "已切到新建模式：下方会基于职业档案和求职意向生成一份新简历。")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(currentMode == .optimizeExisting ? Color.secondaryAccent : Color.primaryAccent)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((currentMode == .optimizeExisting ? Color.secondaryAccent : Color.primaryAccent).opacity(0.08))
                .cornerRadius(10)
        }
        .padding(.horizontal, 16)
    }

    private var diagnosisHeadline: String {
        if currentMode == .optimizeExisting {
            return hasSelectedResumeText ? "建议优先优化当前简历，再按 reviewer 建议逐轮打磨。" : "当前更适合先选一份可解析的简历，再进入优化链路。"
        }
        if hasCareerProfileContent(careerProfileService.profile) && hasJobIntentionContent {
            return "当前资料已具备首稿生成条件，建议直接生成目标岗位版本。"
        }
        if hasCareerProfileContent(careerProfileService.profile) || hasJobIntentionContent {
            return "已具备部分资料，建议先补齐缺口再生成，首稿质量会更稳。"
        }
        return "当前资料偏少，建议先补职业档案或求职意向，再让 Agent 生成。"
    }

    private var diagnosisSupportingText: String {
        if currentMode == .optimizeExisting {
            return selectedResume == nil ? "你已经切到“优化已有”模式，但还没选中简历。系统无法判断这份简历值不值得救。" : "系统会基于当前简历、目标岗位和模板策略决定保留哪些内容、重写哪些表达。"
        }
        return hasJobIntentionContent ? "系统会优先围绕目标岗位、城市和薪资要求组织首稿，再结合职业档案补齐经历。" : "先补目标岗位后，系统才能更准确判断该强调成果、ATS 关键词还是管理表达。"
    }

    private var currentTargetPositionSummary: String {
        guard let intention = userProfileManager.jobIntention, intention.hasAnyContent else {
            return "未读取到目标岗位，当前只能做泛化简历，命中率会偏低。"
        }

        var parts: [String] = []
        if !intention.position.isEmpty { parts.append("岗位：\(intention.position)") }
        if !intention.workCities.isEmpty { parts.append("城市：\(intention.workCities.joined(separator: "、"))") }
        if !intention.industries.isEmpty { parts.append("行业：\(intention.industries.joined(separator: "、"))") }
        return parts.joined(separator: "｜")
    }

    private var profileReadinessSummary: String {
        let hasProfile = hasCareerProfileContent(careerProfileService.profile)
        let hasResume = hasSelectedResumeText

        switch (hasProfile, hasResume) {
        case (true, true):
            return "职业档案与参考简历都可用，适合直接出首稿并继续打磨。"
        case (true, false):
            return "职业档案可用，但缺少可参考简历；可以新建，但表达细节会更依赖档案质量。"
        case (false, true):
            return "已有简历可参考，但职业档案偏空；建议补教育、项目与技能，避免首稿信息偏薄。"
        case (false, false):
            return "职业档案与参考简历都不充分，建议先补资料。"
        }
    }

    private var recommendedTemplate: ResumeTemplate {
        let position = userProfileManager.jobIntention?.position.lowercased() ?? ""
        let years = careerProfileService.profile.yearsOfExperience

        if years >= 5 || position.contains("负责人") || position.contains("总监") || position.contains("leader") || position.contains("manager") {
            return .senior
        }
        if position.contains("产品") || position.contains("运营") || position.contains("增长") || position.contains("数据") || position.contains("分析") {
            return .internetResults
        }
        if years == 0 || position.contains("实习") || position.contains("校招") || position.contains("应届") {
            return .campus
        }
        return .professional
    }

    private var recommendedTemplateReason: String {
        let position = userProfileManager.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines) ?? "未设置目标岗位"
        switch recommendedTemplate {
        case .professional:
            return "当前岗位目标偏通用，或资料还不足以支撑强定制，先用最稳的通用社招版式收口，避免花哨但不利于投递。当前目标：\(position)。"
        case .internetResults:
            return "当前目标更像结果导向岗位（产品/运营/增长/数据），这类岗位更看重指标、转化和业务贡献，推荐优先展示成果而不是职责。当前目标：\(position)。"
        case .campus:
            return "当前资料更像应届/实习/早期经历场景，教育、校园项目和学习能力需要上移，先用校招版式减少“内容不够写”的空洞感。当前目标：\(position)。"
        case .senior:
            return "当前目标更偏资深岗/管理岗，建议突出角色升级、带队跨度和业务影响，而不是继续按普通执行岗排版。当前目标：\(position)。"
        }
    }

    private var recommendedPathDescription: String {
        if currentMode == .optimizeExisting {
            return hasSelectedResumeText ? "继续优化已有简历：保留已有信息密度高的部分，只重写表达、结构与结果展示。" : "你已选择优化模式，但还没选中有效简历；建议先选简历，或切回新建模式。"
        }
        if hasCareerProfileContent(careerProfileService.profile) && hasJobIntentionContent {
            return "从职业档案新建：当前资料足够支撑面向目标岗位的首稿，适合先生成再微调。"
        }
        return "先补资料再生成：当前资料还不够稳，建议优先补齐目标岗位、项目成果或职业档案。"
    }

    private enum GenerationMaterialQuality {
        case sufficient
        case ambiguous
        case blocked

        var displayName: String {
            switch self {
            case .sufficient:
                return "足够"
            case .ambiguous:
                return "模糊"
            case .blocked:
                return "不足"
            }
        }
    }

    private var generationMaterialQuality: GenerationMaterialQuality {
        guard canGenerate else { return .blocked }

        if currentMode == .optimizeExisting {
            if hasSelectedResumeText && (hasJobIntentionContent || !builderNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                return .sufficient
            }
            return .ambiguous
        }

        if hasCareerProfileContent(careerProfileService.profile) && hasJobIntentionContent {
            return .sufficient
        }
        if hasSelectedResumeText && hasJobIntentionContent {
            return .sufficient
        }
        return .ambiguous
    }

    private var shouldShowDiagnosisConfirmation: Bool {
        generationMaterialQuality == .ambiguous && !hasAcknowledgedDiagnosis && generatedDocument == nil
    }

    private var diagnosisQuestions: [String] {
        var questions: [String] = []
        if !hasJobIntentionContent {
            questions.append("这版简历主要投什么岗位？例如产品经理、iOS 开发、数据分析。")
        }
        if currentMode == .createFromProfile && !hasCareerProfileContent(careerProfileService.profile) {
            questions.append("有没有 1-2 段最能证明能力的项目、实习或工作经历？")
        }
        if currentMode == .optimizeExisting && !hasCareerProfileContent(careerProfileService.profile) {
            questions.append("原简历之外，有没有需要补进去但文件里没写清楚的经历或成果？")
        }
        if selectedResumeText.count < 600 && !hasCareerProfileContent(careerProfileService.profile) {
            questions.append("是否有可量化结果、技术栈、协作对象或交付成果可以补充？")
        }
        if questions.isEmpty {
            questions.append("如果目标岗位、重点经历或禁忌表达有变化，请在这里补一句。")
        }
        return Array(questions.prefix(3))
    }

    private var shouldRequireStrategyConfirmation: Bool {
        generationMaterialQuality == .ambiguous && !hasConfirmedCurrentStrategy
    }

    private var generationReadinessHeadline: String {
        switch generationMaterialQuality {
        case .sufficient:
            return "资料足够，点击生成会直接开始，不打断。"
        case .ambiguous:
            return showStrategyConfirmation ? "资料方向仍有不确定，请先确认生成策略。" : "资料可生成但方向偏模糊，点击生成前会先给你看策略。"
        case .blocked:
            return generationBlockingMessage
        }
    }

    private var generationReadinessIcon: String {
        switch generationMaterialQuality {
        case .sufficient:
            return "checkmark.seal.fill"
        case .ambiguous:
            return "questionmark.diamond.fill"
        case .blocked:
            return "exclamationmark.triangle.fill"
        }
    }

    private var generationReadinessTint: Color {
        switch generationMaterialQuality {
        case .sufficient:
            return Color(hex: "10B981")
        case .ambiguous:
            return Color(hex: "F59E0B")
        case .blocked:
            return Color(hex: "EF4444")
        }
    }

    private var strategyPositioningText: String {
        let target = normalizedString(userProfileManager.jobIntention?.position) ?? "通用求职方向"
        if currentMode == .optimizeExisting {
            return "基于现有简历重排内容，优先让表达更贴近 \(target)。"
        }
        return "基于职业档案生成首版简历，优先面向 \(target) 建立岗位匹配度。"
    }

    private var strategyFocusText: String {
        selectedOptimizeFocus.rawValue + "：\(selectedOptimizeFocus.subtitle)"
    }

    private var strategyRiskText: String {
        if !hasJobIntentionContent {
            return "目标岗位不明确，生成结果会更偏通用稿。建议补求职意向，或在高级策略里写清楚目标。"
        }
        if currentMode == .createFromProfile && !hasCareerProfileContent(careerProfileService.profile) {
            return "职业档案偏空，AI 会更依赖求职意向生成，经历细节可能不足。"
        }
        if currentMode == .optimizeExisting && !hasCareerProfileContent(careerProfileService.profile) {
            return "职业档案偏空，AI 会主要依赖原简历，适合重写表达，但不适合大幅补内容。"
        }
        return "方向基本清楚，按当前策略生成即可；如需更精确，可展开高级策略补一句投递重点。"
    }

    private func mergeSupplementalNote() -> String {
        var parts: [String] = []
        if let existing = normalizedString(builderNote) {
            parts.append(existing)
        }
        if let target = normalizedString(supplementalTargetRole) {
            parts.append("目标岗位/方向：\(target)")
        }
        if let highlights = normalizedString(supplementalHighlights) {
            parts.append("重点突出：\(highlights)")
        }
        if let constraints = normalizedString(supplementalConstraints) {
            parts.append("避免：\(constraints)")
        }
        return parts.joined(separator: "\n")
    }

    private var exportConfidenceTitle: String {
        guard let report = generatedDocument?.reviewerReport else {
            return "还未完成投递前确认"
        }
        switch report.status {
        case .passed:
            return "当前版本已达到可导出状态"
        case .needsRevision:
            return "当前版本仍有投递风险，不建议直接导出"
        case .stale:
            return "内容刚发生变更，建议重新审稿后再导出"
        }
    }

    private var exportConfidenceSummary: String {
        guard let report = generatedDocument?.reviewerReport else {
            return "需要先完成 AI reviewer 审稿，系统才能判断这版简历是否适合投递。"
        }

        let target = userProfileManager.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetText = (target?.isEmpty == false) ? target! : "未设置目标岗位"
        return "目标岗位：\(targetText)｜审稿结论：\(report.status.displayName)｜分数：\(report.score)/100"
    }

    private var exportRiskHighlights: [String] {
        guard let report = generatedDocument?.reviewerReport else {
            return ["还没有 AI reviewer 结论，无法判断当前版本是否适合投递。"]
        }

        if report.status == .passed {
            if report.strengths.isEmpty {
                return ["已通过 reviewer，可继续导出；如要追求更高匹配度，可再补一轮岗位关键词与项目成果。"]
            }
            return Array(report.strengths.prefix(3)).map { "亮点：\($0)" }
        }

        let mustFix = Array(report.mustFix.prefix(3)).map { "风险：\($0)" }
        return mustFix.isEmpty ? ["当前仍需继续优化内容表达与岗位匹配度。"] : mustFix
    }

    private var currentTemplateHeroCard: some View {
        WorkspaceSectionCard(
            title: "当前模板成品效果",
            subtitle: "不是抽象说明，而是你最终简历大概会长成这样。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ResumeTemplateMiniCanvas(template: selectedTemplate)
                        .frame(height: 180)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(selectedTemplate.displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        Text(selectedTemplate.previewHeadline)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(3)

                        Text("适用：\(selectedTemplate.recommendedFor)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.primaryText)
                            .lineSpacing(3)

                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(selectedTemplate.previewSections.prefix(3), id: \.self) { line in
                                HStack(alignment: .top, spacing: 6) {
                                    Circle()
                                        .fill(Color.primaryAccent)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 6)
                                    Text(line)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.primaryText)
                                        .lineSpacing(3)
                                }
                            }
                        }
                    }
                }

                Text(selectedTemplate.previewSnippet)
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .cornerRadius(10)
            }
        }
    }

    private var generationReadinessSection: some View {
        WorkspaceSectionCard(
            title: "生成前检查",
            subtitle: "资料足够时一键生成；资料模糊时先确认方向，避免 AI 写偏。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: generationReadinessIcon)
                        .foregroundColor(generationReadinessTint)
                    Text(generationReadinessHeadline)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Spacer()
                }

                VStack(spacing: 8) {
                    readinessRow(
                        title: currentMode == .optimizeExisting ? "已选择可优化简历" : "职业档案有可用内容",
                        detail: currentMode == .optimizeExisting ? (selectedResume?.name ?? "未选择简历") : (hasCareerProfileContent(careerProfileService.profile) ? "职业档案已读取" : "职业档案仍为空"),
                        isDone: currentMode == .optimizeExisting ? hasSelectedResumeText : hasCareerProfileContent(careerProfileService.profile)
                    )

                    readinessRow(
                        title: currentMode == .optimizeExisting ? "简历文本已解析" : "求职意向已读取",
                        detail: currentMode == .optimizeExisting ? (hasSelectedResumeText ? "已读取简历内容，可直接优化" : "当前简历还没成功解析") : (hasJobIntentionContent ? "目标岗位/城市等信息已读取" : "求职意向为空"),
                        isDone: currentMode == .optimizeExisting ? hasSelectedResumeText : hasJobIntentionContent
                    )

                    readinessRow(
                        title: "模板已确定",
                        detail: selectedTemplate.displayName,
                        isDone: true
                    )
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var strategyConfirmationSection: some View {
        Group {
            if showStrategyConfirmation {
                WorkspaceSectionCard(
                    title: "确认生成方向",
                    subtitle: "资料还不够明确，先确认 AI 准备怎么写；方向没问题再生成。"
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            WorkspaceMetricPill(title: "资料状态", value: generationMaterialQuality.displayName)
                            WorkspaceMetricPill(title: "目标岗位", value: normalizedString(userProfileManager.jobIntention?.position) ?? "未设置")
                            WorkspaceMetricPill(title: "模板", value: selectedTemplate.displayName)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            strategyPreviewRow(title: "推荐路径", detail: recommendedPathDescription)
                            strategyPreviewRow(title: "简历定位", detail: strategyPositioningText)
                            strategyPreviewRow(title: "重点突出", detail: strategyFocusText)
                            strategyPreviewRow(title: "需要注意", detail: strategyRiskText)
                        }

                        HStack(spacing: 10) {
                            Button {
                                isAdvancedStrategyExpanded = true
                            } label: {
                                Label("展开高级策略", systemImage: "slider.horizontal.3")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Color.primaryAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.primaryAccent.opacity(0.08))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(PlainButtonStyle())

                            Button {
                                confirmStrategyAndGenerate()
                            } label: {
                                Label("按这个方向生成", systemImage: "wand.and.stars")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.primaryAccent)
                                    .cornerRadius(10)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func strategyPreviewRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color.secondaryText)
            Text(detail)
                .font(.system(size: 13))
                .foregroundColor(Color.primaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(hex: "F8F8F8"))
        .cornerRadius(10)
    }

    private func readinessRow(title: String, detail: String, isDone: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isDone ? Color(hex: "10B981") : Color.tertiaryText)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
            Spacer()
        }
        .padding(12)
        .background(Color(hex: "F8F8F8"))
        .cornerRadius(10)
    }

    private var careerProfileSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("职业档案（自动读取）")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Spacer()

                if isLoadingRemoteProfile {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }

            Text("自动读取你在职业档案中填写的信息。")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            Text(careerProfileSummary)
                .font(.system(size: 13))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(hex: "F5F5F5"))
                .cornerRadius(8)
        }
        .padding(.horizontal, 16)
    }

    private var jobIntentionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("求职意向（自动读取）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text("自动读取你已设置的目标岗位、城市、行业、薪资等信息。")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            Text(jobIntentionSummary)
                .font(.system(size: 13))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(hex: "F5F5F5"))
                .cornerRadius(8)
        }
        .padding(.horizontal, 16)
    }

    private var resumeSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择要优化的简历")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text("一旦切到“优化已有”，这里立即出现可选简历列表。选择后 AI 会基于它继续对话式优化。")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)

            if dataManager.resumes.isEmpty {
                Text("还没有简历文件。请先上传简历，或者切回“新建简历”模式。")
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(8)
            } else {
                VStack(spacing: 10) {
                    ForEach(dataManager.resumes) { resume in
                        AIResumeSelectionRow(
                            resume: resume,
                            isSelected: selectedResumeId == resume.id
                        ) {
                            selectResume(resume)
                        }
                    }
                }
            }

            if !selectedResumeText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("当前选中简历预览")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryText)

                    Text(String(selectedResumeText.prefix(260)) + (selectedResumeText.count > 260 ? "..." : ""))
                        .font(.system(size: 12))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(hex: "F8F8F8"))
                .cornerRadius(8)
            }
        }
        .padding(.horizontal, 16)
    }

    private var advancedStrategySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isAdvancedStrategyExpanded.toggle()
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(currentMode == .optimizeExisting ? "高级优化策略" : "高级生成策略")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        Text("可选：手动指定优化方向和备注。默认收起，不影响一键生成。")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(4)
                    }
                    Spacer()
                    Image(systemName: isAdvancedStrategyExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                        .foregroundColor(Color.primaryAccent)
                }
                .padding(14)
                .background(Color.secondaryBackground)
                .cornerRadius(14)
            }
            .buttonStyle(PlainButtonStyle())

            if isAdvancedStrategyExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text("优化方向")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.primaryText)

                    ForEach(OptimizeFocus.allCases) { focus in
                        Button(action: {
                            selectedOptimizeFocus = focus
                            hasConfirmedCurrentStrategy = false
                        }) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: selectedOptimizeFocus == focus ? "largecircle.fill.circle" : "circle")
                                    .foregroundColor(selectedOptimizeFocus == focus ? .primaryAccent : .tertiaryText)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(focus.rawValue)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(Color.primaryText)
                                    Text(focus.subtitle)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                }
                                Spacer()
                            }
                            .padding(12)
                            .background(Color(hex: "F8F8F8"))
                            .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("给 AI 的备注")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.primaryText)

                    TextEditor(text: $builderNote)
                        .frame(minHeight: 108)
                        .padding(8)
                        .background(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.black.opacity(0.06), lineWidth: 1)
                        )
                        .cornerRadius(8)
                        .overlay(alignment: .topLeading) {
                            if builderNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(currentMode == .optimizeExisting ? "例如：保留原来产品经历，但要更像资深产品经理；弱化杂项经历；强调增长结果。" : "例如：想投 iOS / PM / 增长岗，希望更专业、更像一页正式简历。")
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.tertiaryText)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 16)
                            }
                        }
                }

                if currentMode == .optimizeExisting, !selectedResumeText.isEmpty {
                    WorkspaceInfoCard(
                        title: "AI 建议的优化切入点",
                        subtitle: "先给用户一个可操作方向，再进入生成与反复修改。",
                        contentText: suggestedOptimizePromptText
                    )
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var qualityGateSection: some View {
        guard let document = generatedDocument else { return AnyView(EmptyView()) }
        let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count
        let qualityScore = qualityGateScore(for: document)

        return AnyView(
            WorkspaceSectionCard(
                title: "生成前质量门",
                subtitle: "不是盲出结果。先做一次结构完整性和风险检查，避免生成不可投递垃圾稿。"
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        WorkspaceMetricPill(title: "质量分", value: "\(qualityScore)")
                        WorkspaceMetricPill(title: "待处理风险", value: "\(pendingCount)")
                        WorkspaceMetricPill(title: "已生成模块", value: "\(document.sections.nonEmptySectionNames.count)")
                    }

                    Text(qualityGateSummary(document: document, pendingCount: pendingCount, score: qualityScore))
                        .font(.system(size: 13))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(4)
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var generatedPreviewEntrySection: some View {
        guard previewPDFURL != nil else { return AnyView(EmptyView()) }
        return AnyView(
            WorkspaceSectionCard(
                title: "成品预览",
                subtitle: "生成后优先进入接近 PDF 的浏览页面，而不是继续看碎片化格子。"
            ) {
                Button(action: { showGeneratedPreview = true }) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("打开 PDF 浏览页")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            Text("在预览页里继续修改或告诉 AI 再改一次")
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "doc.richtext")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryAccent)
                    }
                    .padding(12)
                    .background(Color(hex: "F8F8F8"))
                    .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 16)
        )
    }

    private var generateButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: handleGenerateButtonTap) {
                HStack {
                    if isProcessing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Image(systemName: canGenerate ? "wand.and.stars" : "lock.fill")
                            .font(.system(size: 18))
                    }

                    Text(generateButtonTitle)
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    canGenerate
                    ? LinearGradient(
                        colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    : LinearGradient(
                        colors: [Color.gray.opacity(0.6), Color.gray.opacity(0.6)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(12)
            }
            .disabled(!canGenerate || isProcessing)
            .accessibilityIdentifier("resume_workspace_generate_button")

            if !canGenerate && !isProcessing {
                Text(generationBlockingMessage)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
        }
        .padding(.horizontal, 16)
    }

    private var progressSection: some View {
        WorkspaceSectionCard(
            title: "生成进度",
            subtitle: "不给用户干等，明确告诉他现在卡在哪一步。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if let generationStage {
                    Text(generationStageMessage.isEmpty ? generationStage.rawValue : generationStageMessage)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text(generationStage.detail)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(GenerationStage.allCases) { stage in
                        HStack(spacing: 8) {
                            Image(systemName: iconName(for: stage))
                                .foregroundColor(iconColor(for: stage))
                            Text(stage.rawValue)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Color.primaryText)
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var reviewerGateSection: some View {
        guard let report = generatedDocument?.reviewerReport else { return AnyView(EmptyView()) }
        return AnyView(
            WorkspaceSectionCard(
                title: "AI Reviewer 质量审稿",
                subtitle: "所有简历必须先过 reviewer，才能输出给用户。"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    reviewerStatusBanner(report)

                    HStack(spacing: 12) {
                        WorkspaceMetricPill(title: "审稿分", value: "\(report.score)")
                        WorkspaceMetricPill(title: "状态", value: report.status.displayName)
                        WorkspaceMetricPill(title: "版本", value: "v\(generatedDocument?.version ?? 1)")
                    }

                    Text(report.summary)
                        .font(.system(size: 13))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(4)

                    if !report.mustFix.isEmpty {
                        reviewerListBlock(title: "必须修复", items: report.mustFix, tint: Color(hex: "EF4444"))
                    }
                    if !reviewFixActions(for: report).isEmpty {
                        reviewerFixActionSection(report: report)
                    }
                    if !report.suggestions.isEmpty {
                        reviewerListBlock(title: "进一步建议", items: report.suggestions, tint: Color(hex: "F59E0B"))
                    }
                    if !report.strengths.isEmpty {
                        reviewerListBlock(title: "当前亮点", items: report.strengths, tint: Color(hex: "10B981"))
                    }
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var revisionHistorySection: some View {
        guard let history = generatedDocument?.revisionHistory, !history.isEmpty else { return AnyView(EmptyView()) }
        return AnyView(
            WorkspaceSectionCard(
                title: "多轮优化历史",
                subtitle: "保留每一轮生成、微调、审稿记录，避免改着改着失忆。"
            ) {
                VStack(spacing: 10) {
                    ForEach(Array(history.enumerated()), id: \.element.id) { index, item in
                        revisionHistoryCard(
                            item: item,
                            round: history.count - index,
                            isLatest: index == 0,
                            isApprovedRevision: item.stage == .review && item.summary.contains("已通过")
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var workspaceOverviewSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count
        let exportCount = document.exportHistory.count

        return AnyView(
            VStack(alignment: .leading, spacing: 12) {
                Text("结构化编辑区")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Text("当前模板：\(document.currentTemplate.displayName) · 版本 v\(document.version)")
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)

                HStack(spacing: 12) {
                    WorkspaceMetricPill(title: "模块", value: "\(document.sections.nonEmptySectionNames.count)")
                    WorkspaceMetricPill(title: "待处理建议", value: "\(pendingCount)")
                    WorkspaceMetricPill(title: "导出记录", value: "\(exportCount)")
                }

                Text(document.sections.nonEmptySectionNames.joined(separator: " · "))
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.tertiaryBackground)
            .cornerRadius(12)
            .padding(.horizontal, 16)
            .accessibilityIdentifier("resume_workspace_editor")
        )
    }

    private var basicInfoSection: some View {
        guard generatedDocument != nil else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "基本信息",
                subtitle: "结构化工作台已接入可编辑字段，可直接修改后导出。"
            ) {
                VStack(spacing: 10) {
                    WorkspaceInputField(title: "姓名", text: documentBinding(default: "", get: { $0.sections.basicInfo.name }, set: { $0.sections.basicInfo.name = $1 }))
                    WorkspaceInputField(title: "邮箱", text: documentBinding(default: "", get: { $0.sections.basicInfo.email }, set: { $0.sections.basicInfo.email = $1 }))
                    WorkspaceInputField(title: "电话", text: documentBinding(default: "", get: { $0.sections.basicInfo.phone }, set: { $0.sections.basicInfo.phone = $1 }))
                    WorkspaceInputField(title: "所在地", text: documentBinding(default: "", get: { $0.sections.basicInfo.location }, set: { $0.sections.basicInfo.location = $1 }))
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var educationSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "教育背景",
                subtitle: document.sections.education.items.isEmpty ? "当前没有教育背景，可直接补充。" : "支持直接改学校、学历、专业和描述。"
            ) {
                VStack(spacing: 10) {
                    if document.sections.education.items.isEmpty {
                        emptyWorkspaceText("暂无教育背景，点下方按钮可补一条。")
                    } else {
                        ForEach(document.sections.education.items) { item in
                            VStack(spacing: 8) {
                                WorkspaceInputField(title: "学校", text: educationBinding(for: item.id, default: "", get: { $0.school }, set: { $0.school = $1 }))
                                WorkspaceInputField(title: "学历", text: educationBinding(for: item.id, default: "", get: { $0.degree }, set: { $0.degree = $1 }))
                                WorkspaceInputField(title: "专业", text: educationBinding(for: item.id, default: "", get: { $0.major }, set: { $0.major = $1 }))
                                WorkspaceMultilineField(
                                    title: "描述",
                                    text: educationBinding(for: item.id, default: "", get: { $0.description }, set: { $0.description = $1 }),
                                    minHeight: 72
                                )
                                workspaceActionRow(
                                    primaryTitle: "删除这一段",
                                    primarySystemImage: "trash",
                                    primaryRole: .destructive,
                                    primaryAction: { removeEducationItem(item.id) }
                                )
                            }
                            .padding(12)
                            .background(Color(hex: "F8F8F8"))
                            .cornerRadius(10)
                        }
                    }

                    Button(action: addEducationItem) {
                        Label("新增教育背景", systemImage: "plus.circle")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var summaryEditorSection: some View {
        guard generatedDocument != nil else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "个人简介",
                subtitle: "可以直接微调 AI 生成的摘要，也可以再点一次 AI 微调这一段。"
            ) {
                VStack(spacing: 10) {
                    WorkspaceMultilineField(
                        title: "摘要",
                        text: documentBinding(default: "", get: { $0.sections.summary.content }, set: { $0.sections.summary.content = $1 }),
                        minHeight: 120
                    )
                    workspaceActionRow(
                        primaryTitle: "AI 微调这一段",
                        primarySystemImage: "sparkles",
                        primaryAction: { openTuneSheet(.summary) }
                    )
                    .accessibilityIdentifier("resume_workspace_summary_tune_button")
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var experienceSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "工作经历",
                subtitle: document.sections.workExperience.items.isEmpty ? "当前没有读取到工作经历。" : "已接成可编辑卡片，可逐段微调。"
            ) {
                VStack(spacing: 10) {
                    if document.sections.workExperience.items.isEmpty {
                        emptyWorkspaceText("未读取到工作经历，可在职业档案中补充后重新生成，或先手动补一条。")
                    } else {
                        ForEach(document.sections.workExperience.items) { item in
                            VStack(spacing: 8) {
                                WorkspaceInputField(title: "公司", text: workExperienceBinding(for: item.id, default: "", get: { $0.company }, set: { $0.company = $1 }))
                                WorkspaceInputField(title: "岗位", text: workExperienceBinding(for: item.id, default: "", get: { $0.position }, set: { $0.position = $1 }))
                                Text(formattedDateRange(item.startDate, item.endDate, isCurrent: item.isCurrent))
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                WorkspaceMultilineField(
                                    title: "经历描述",
                                    text: workExperienceBinding(for: item.id, default: "", get: { $0.description }, set: { $0.description = $1 }),
                                    minHeight: 96
                                )
                                workspaceActionRow(
                                    primaryTitle: "AI 微调这段",
                                    primarySystemImage: "sparkles",
                                    primaryAction: { openTuneSheet(.workExperience(item.id)) },
                                    secondaryTitle: "删除",
                                    secondarySystemImage: "trash",
                                    secondaryRole: .destructive,
                                    secondaryAction: { removeWorkExperienceItem(item.id) }
                                )
                            }
                            .padding(12)
                            .background(Color(hex: "F8F8F8"))
                            .cornerRadius(10)
                        }
                    }

                    Button(action: addWorkExperienceItem) {
                        Label("新增工作经历", systemImage: "plus.circle")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var projectsSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "项目经历",
                subtitle: document.sections.projects.items.isEmpty ? "当前没有结构化项目内容。" : "优先展示 AI 重写后的项目成果，并允许继续逐段微调。"
            ) {
                VStack(spacing: 10) {
                    if document.sections.projects.items.isEmpty {
                        emptyWorkspaceText("暂无项目经历，可先手动补一条，再让 AI 帮你润色。")
                    } else {
                        ForEach(document.sections.projects.items) { item in
                            VStack(spacing: 8) {
                                WorkspaceInputField(title: "项目名称", text: projectBinding(for: item.id, default: "", get: { $0.name }, set: { $0.name = $1 }))
                                WorkspaceInputField(title: "角色定位", text: projectBinding(for: item.id, default: "", get: { $0.role }, set: { $0.role = $1 }))
                                WorkspaceMultilineField(
                                    title: "项目描述",
                                    text: projectBinding(for: item.id, default: "", get: { $0.description }, set: { $0.description = $1 }),
                                    minHeight: 96
                                )
                                workspaceActionRow(
                                    primaryTitle: "AI 微调这段",
                                    primarySystemImage: "sparkles",
                                    primaryAction: { openTuneSheet(.project(item.id)) },
                                    secondaryTitle: "删除",
                                    secondarySystemImage: "trash",
                                    secondaryRole: .destructive,
                                    secondaryAction: { removeProjectItem(item.id) }
                                )
                            }
                            .padding(12)
                            .background(Color(hex: "F8F8F8"))
                            .cornerRadius(10)
                        }
                    }

                    Button(action: addProjectItem) {
                        Label("新增项目经历", systemImage: "plus.circle")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var skillsSection: some View {
        guard generatedDocument != nil else {
            return AnyView(EmptyView())
        }

        return AnyView(
            WorkspaceSectionCard(
                title: "技能证书",
                subtitle: "支持直接编辑技能标签，也能让 AI 帮你压缩成更适合投递的表达。"
            ) {
                VStack(spacing: 10) {
                    WorkspaceMultilineField(
                        title: "技能标签（逗号或换行分隔）",
                        text: skillsTextBinding,
                        minHeight: 90
                    )
                    if let skills = generatedDocument?.sections.skills.technicalSkills.flatMap(\.skills), !skills.isEmpty {
                        FlexibleTagView(tags: skills)
                    }
                    workspaceActionRow(
                        primaryTitle: "AI 微调这一段",
                        primarySystemImage: "sparkles",
                        primaryAction: { openTuneSheet(.skills) }
                    )
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var suggestionEntrySection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count
        let resolvedCount = document.suggestedItems.count - pendingCount

        return AnyView(
            WorkspaceSectionCard(
                title: "建议补充项",
                subtitle: "补全缺失信息前，导出会给出风险提醒。"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        WorkspaceMetricPill(title: "待处理", value: "\(pendingCount)")
                        WorkspaceMetricPill(title: "已处理", value: "\(resolvedCount)")
                        Spacer()
                    }

                    if let firstProjectGap = firstPendingProjectSuggestion {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Agent 补全入口")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color.primaryText)

                            Text("当项目经历、量化结果或技术栈不足时，不再只给一条静态建议，而是允许直接进入补全过程。")
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(3)

                            Button {
                                startProjectEnrichmentFlow(for: firstProjectGap)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "message.badge.waveform")
                                        .foregroundColor(.white)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("让 Agent 继续追问并补全项目")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(.white)
                                        Text(firstProjectGap.content)
                                            .font(.system(size: 11))
                                            .foregroundColor(Color.white.opacity(0.9))
                                            .lineLimit(2)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(
                                    LinearGradient(
                                        colors: [Color(hex: "7C3AED"), Color(hex: "DB2777")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(12)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }

                    Button(action: {
                        showSuggestionsSheet = true
                    }) {
                        HStack {
                            Text(pendingCount == 0 ? "查看已处理建议" : "查看 \(pendingCount) 条待处理建议")
                                .font(.system(size: 14, weight: .medium))
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .foregroundColor(.primaryAccent)
                    }
                    .accessibilityIdentifier("resume_workspace_suggestion_button")
                }
            }
            .padding(.horizontal, 16)
        )
    }

    private var exportActionSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        let canOutput = document.reviewerReport?.status.isApprovedForOutput == true
        let isExportStage = currentAgentStage == .export
        let sectionTitle = isExportStage ? "导出完成后动作" : "投递前确认"
        let sectionSubtitle = isExportStage
            ? "导出已完成，当前重点是回看成品、决定是否继续微调，以及是否再次输出最新版本。"
            : "导出前先看这版简历是否适合当前目标岗位，而不只是看能不能导出。"
        let primarySaveTitle = isExportStage ? "重新保存最新文本稿" : "保存文本稿到简历库"
        let primaryExportTitle = isExportStage ? "再次导出 PDF" : "导出 PDF 并保存"

        return AnyView(
            VStack(spacing: 12) {
                if currentAgentStage == .confirm {
                    agentExportClosingSection(canOutput: canOutput)
                }

                WorkspaceSectionCard(
                    title: sectionTitle,
                    subtitle: sectionSubtitle
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(exportConfidenceTitle)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color.primaryText)

                        Text(exportConfidenceSummary)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(4)

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(exportRiskHighlights, id: \.self) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: canOutput ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                        .foregroundColor(canOutput ? Color(hex: "10B981") : Color(hex: "F59E0B"))
                                        .padding(.top, 1)
                                    Text(item)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.primaryText)
                                        .lineSpacing(3)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color(hex: "F8F8F8"))
                        .cornerRadius(10)
                    }
                }

                if isExportStage {
                    WorkspaceSectionCard(
                        title: "导出完成分流",
                        subtitle: "不要让导出完成态退化成单次保存动作；继续改、回看成品、再次导出都应该有明确入口。"
                    ) {
                        VStack(spacing: 10) {
                            Button {
                                runAgentNextAction(
                                    AgentNextAction(
                                        title: "回到工作台继续改",
                                        subtitle: "如果目标岗位、措辞或成品观感还要调整，回到工作台继续最后一轮微调。",
                                        icon: "square.and.pencil",
                                        tint: Color(hex: "2563EB"),
                                        backgroundColor: Color(hex: "EFF6FF"),
                                        kind: .reopenWorkspace
                                    )
                                )
                            } label: {
                                Label("回到工作台继续改", systemImage: "square.and.pencil")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color.primaryAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: "EFF6FF"))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(PlainButtonStyle())

                            Button {
                                showGeneratedPreview = true
                                appendExportConversationMessage(role: .user, text: "我先回看导出成品，再决定是否继续改。")
                                appendExportConversationMessage(role: .agent, text: "已重新打开成品预览，重点检查版式层级、岗位关键词命中和整体投递感。")
                            } label: {
                                Label("重新查看导出成品", systemImage: "doc.text.image")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color(hex: "0F766E"))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: "ECFEFF"))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                } else if !canOutput {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.fill")
                            .foregroundColor(Color(hex: "EF4444"))
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("输出已锁定")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            Text("只有通过 AI reviewer 审稿后，才能保存文本稿或导出 PDF。先处理上面的必须修复项。")
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(3)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(hex: "FEF2F2"))
                    .cornerRadius(10)
                }

                Button(action: {
                    requestExport(.saveDraft)
                }) {
                    Text(canOutput ? primarySaveTitle : "等待 AI reviewer 通过后再保存")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(canOutput ? Color.primaryAccent : Color.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canOutput ? Color.primaryAccent.opacity(0.08) : Color(hex: "F3F4F6"))
                        .cornerRadius(12)
                }
                .disabled(!canOutput)

                Button(action: {
                    requestExport(.exportPDF)
                }) {
                    HStack {
                        Image(systemName: canOutput ? (isExportStage ? "arrow.clockwise.circle.fill" : "doc.richtext") : "lock.doc")
                        Text(canOutput ? primaryExportTitle : "等待 AI reviewer 通过后再导出 PDF")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        canOutput
                        ? LinearGradient(
                            colors: [Color(hex: "7C3AED"), Color(hex: "DB2777")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        : LinearGradient(
                            colors: [Color.gray.opacity(0.6), Color.gray.opacity(0.6)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
                }
                .disabled(!canOutput)
                .accessibilityIdentifier("resume_workspace_export_pdf_button")
            }
            .padding(.horizontal, 16)
        )
    }

    @ViewBuilder
    private func workspaceActionRow(
        primaryTitle: String,
        primarySystemImage: String,
        primaryRole: ButtonRole? = nil,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String? = nil,
        secondarySystemImage: String? = nil,
        secondaryRole: ButtonRole? = nil,
        secondaryAction: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 12) {
            Button(role: primaryRole, action: primaryAction) {
                Label(primaryTitle, systemImage: primarySystemImage)
                    .font(.system(size: 12, weight: .medium))
            }

            if let secondaryTitle, let secondarySystemImage, let secondaryAction {
                Button(role: secondaryRole, action: secondaryAction) {
                    Label(secondaryTitle, systemImage: secondarySystemImage)
                        .font(.system(size: 12, weight: .medium))
                }
            }

            Spacer()
        }
    }

    private func emptyWorkspaceText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundColor(Color.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(hex: "F8F8F8"))
            .cornerRadius(8)
    }

    private var selectedResume: Resume? {
        guard let selectedResumeId else { return nil }
        return dataManager.resumes.first(where: { $0.id == selectedResumeId })
    }

    private var hasSelectedResumeText: Bool {
        !selectedResumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasJobIntentionContent: Bool {
        userProfileManager.jobIntention?.hasAnyContent == true
    }

    private var canGenerate: Bool {
        if currentMode == .optimizeExisting {
            return selectedResumeId != nil && hasSelectedResumeText
        }
        return hasCareerProfileContent(careerProfileService.profile) || hasJobIntentionContent || hasSelectedResumeText
    }

    private var generationBlockingMessage: String {
        if currentMode == .optimizeExisting {
            if selectedResumeId == nil {
                return "当前是“优化已有”模式，请先选择一份要优化的简历。"
            }
            if !hasSelectedResumeText {
                return "已选简历还没有成功解析出文本，请更换可复制文字的 PDF/TXT。"
            }
            return "当前条件已满足，可以直接生成。"
        }

        if hasCareerProfileContent(careerProfileService.profile) || hasJobIntentionContent || hasSelectedResumeText {
            return "当前条件已满足，可以直接生成。"
        }
        return "当前是“新建简历”模式，请先补充职业档案、求职意向，或选择一份简历作为参考。"
    }

    private var generateButtonTitle: String {
        if isProcessing {
            return generationStageMessage.isEmpty ? "正在生成中..." : generationStageMessage
        }
        if canGenerate && shouldRequireStrategyConfirmation {
            return showStrategyConfirmation ? "请先确认生成方向" : "查看生成方向"
        }
        if canGenerate {
            return AIResumeModePolicy.actionTitle(for: currentMode, hasGeneratedResult: generatedDocument != nil)
        }
        if currentMode == .optimizeExisting {
            return selectedResumeId == nil ? "请先选择要优化的简历" : "请更换可解析的简历文件"
        }
        if !hasCareerProfileContent(careerProfileService.profile) && !hasJobIntentionContent {
            return "请先补充职业档案或求职意向"
        }
        return "请先补齐生成所需信息"
    }

    private var careerProfileSummary: String {
        let profile = careerProfileService.profile
        if !hasCareerProfileContent(profile) {
            return "未读取到完整职业档案。你可以先到“职业档案”中补充教育、经历、项目和技能信息。"
        }

        var lines: [String] = []
        if !profile.headline.isEmpty { lines.append("职业定位：\(profile.headline)") }
        if !profile.location.isEmpty { lines.append("工作地点：\(profile.location)") }
        if profile.yearsOfExperience > 0 { lines.append("工作年限：\(profile.yearsOfExperience)年") }
        if !profile.bio.isEmpty { lines.append("个人简介：\(profile.bio)") }

        if !profile.skills.isEmpty {
            let skills = profile.skills.map(\.name).filter { !$0.isEmpty }.prefix(10).joined(separator: "、")
            if !skills.isEmpty {
                lines.append("核心技能：\(skills)")
            }
        }

        if let latestEducation = profile.educations.first {
            var educationParts: [String] = []
            if !latestEducation.school.isEmpty { educationParts.append(latestEducation.school) }
            if !latestEducation.major.isEmpty { educationParts.append(latestEducation.major) }
            if !latestEducation.degreeText.isEmpty { educationParts.append(latestEducation.degreeText) }
            if !educationParts.isEmpty {
                lines.append("教育背景：\(educationParts.joined(separator: " / "))")
            }
        }

        if let latestExperience = profile.experiences.first {
            var experienceParts: [String] = []
            if !latestExperience.company.isEmpty { experienceParts.append(latestExperience.company) }
            if !latestExperience.position.isEmpty { experienceParts.append(latestExperience.position) }
            if !experienceParts.isEmpty {
                lines.append("最近经历：\(experienceParts.joined(separator: " / "))")
            }
        }

        return lines.joined(separator: "\n")
    }

    private var jobIntentionSummary: String {
        guard let intention = userProfileManager.jobIntention, intention.hasAnyContent else {
            return "未读取到求职意向。你可以先到“求职意向”页面完善目标岗位、城市和薪资。"
        }

        var lines: [String] = []
        if !intention.position.isEmpty { lines.append("目标岗位：\(intention.position)") }
        if !intention.workCities.isEmpty { lines.append("目标城市：\(intention.workCities.joined(separator: "、"))") }
        if !intention.industries.isEmpty { lines.append("目标行业：\(intention.industries.joined(separator: "、"))") }
        if intention.salaryRange.min > 0 || intention.salaryRange.max > 0 {
            lines.append("期望薪资：\(intention.salaryRange.displayText)")
        }
        lines.append("经验要求：\(intention.experience.displayName)")
        lines.append("学历要求：\(intention.education.displayName)")
        lines.append("工作类型：\(intention.jobType.displayName)")

        return lines.joined(separator: "\n")
    }

    private var suggestionsBinding: Binding<[SuggestedItem]> {
        Binding(
            get: { generatedDocument?.suggestedItems ?? [] },
            set: { newValue in
                updateDocument { document in
                    document.suggestedItems = newValue
                }
            }
        )
    }

    private var skillsTextBinding: Binding<String> {
        Binding(
            get: {
                generatedDocument?.sections.skills.technicalSkills
                    .flatMap(\.skills)
                    .joined(separator: ", ") ?? ""
            },
            set: { newValue in
                let skills = newValue
                    .split(whereSeparator: { $0 == "," || $0 == "\n" })
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                updateDocument { document in
                    if skills.isEmpty {
                        document.sections.skills.technicalSkills = []
                    } else {
                        document.sections.skills.technicalSkills = [
                            SkillCategory(name: "核心技能", skills: skills)
                        ]
                    }
                }
            }
        )
    }

    private func documentBinding<Value>(
        default defaultValue: Value,
        get: @escaping (ResumeDocument) -> Value,
        set: @escaping (inout ResumeDocument, Value) -> Void
    ) -> Binding<Value> {
        Binding(
            get: {
                generatedDocument.map(get) ?? defaultValue
            },
            set: { newValue in
                updateDocument { document in
                    set(&document, newValue)
                }
            }
        )
    }

    private func educationBinding<Value>(
        for id: UUID,
        default defaultValue: Value,
        get: @escaping (EducationItem) -> Value,
        set: @escaping (inout EducationItem, Value) -> Void
    ) -> Binding<Value> {
        Binding(
            get: {
                guard let item = generatedDocument?.sections.education.items.first(where: { $0.id == id }) else {
                    return defaultValue
                }
                return get(item)
            },
            set: { newValue in
                updateDocument { document in
                    guard let index = document.sections.education.items.firstIndex(where: { $0.id == id }) else { return }
                    set(&document.sections.education.items[index], newValue)
                }
            }
        )
    }

    private func workExperienceBinding<Value>(
        for id: UUID,
        default defaultValue: Value,
        get: @escaping (WorkExperienceItem) -> Value,
        set: @escaping (inout WorkExperienceItem, Value) -> Void
    ) -> Binding<Value> {
        Binding(
            get: {
                guard let item = generatedDocument?.sections.workExperience.items.first(where: { $0.id == id }) else {
                    return defaultValue
                }
                return get(item)
            },
            set: { newValue in
                updateDocument { document in
                    guard let index = document.sections.workExperience.items.firstIndex(where: { $0.id == id }) else { return }
                    set(&document.sections.workExperience.items[index], newValue)
                }
            }
        )
    }

    private func projectBinding<Value>(
        for id: UUID,
        default defaultValue: Value,
        get: @escaping (ResumeProjectEntry) -> Value,
        set: @escaping (inout ResumeProjectEntry, Value) -> Void
    ) -> Binding<Value> {
        Binding(
            get: {
                guard let item = generatedDocument?.sections.projects.items.first(where: { $0.id == id }) else {
                    return defaultValue
                }
                return get(item)
            },
            set: { newValue in
                updateDocument { document in
                    guard let index = document.sections.projects.items.firstIndex(where: { $0.id == id }) else { return }
                    set(&document.sections.projects.items[index], newValue)
                }
            }
        )
    }

    private func updateDocument(_ updates: (inout ResumeDocument) -> Void) {
        guard var document = generatedDocument else { return }
        updates(&document)
        document.touch()
        generatedDocument = document
        currentAgentStage = inferAgentStage(from: document)
        syncExportConversationIfNeeded()
    }

    private var currentAgentStageIndex: Int {
        ResumeAgentStage.allCases.firstIndex(of: currentAgentStage) ?? 0
    }

    private var agentStageGuidance: String {
        switch currentAgentStage {
        case .diagnose:
            return "先把目标岗位和基础资料补齐，否则后面的生成都是泛化稿。"
        case .recommend:
            return "当前已经具备推荐条件，优先确认路径和模板，再开始生成。"
        case .prepare:
            return "资料已接近可用，建议最后确认简历来源、岗位和模板。"
        case .generate:
            return "现在适合直接出首稿，让 Agent 先给你一版结构化结果。"
        case .enrich:
            return "当前首要任务不是导出，而是继续补项目、补量化结果、补技术栈。"
        case .polish:
            return "硬伤已经收口，下一步重点是继续打磨表达和 reviewer 风险项。"
        case .confirm:
            return "当前版本已接近投递状态，导出前再确认亮点、风险和目标岗位匹配。"
        case .export:
            return "当前已满足导出条件，可以输出 PDF 或文本稿。"
        }
    }

    private var primaryActionLabel: String {
        agentNextActions.first?.title ?? "继续当前流程"
    }

    private var exportEligibilityLabel: String {
        generatedDocument?.reviewerReport?.status.isApprovedForOutput == true ? "可导出" : "未解锁"
    }

    private var agentCommandDeckSummary: String {
        switch currentAgentStage {
        case .diagnose:
            return "Agent 判断当前还不适合直接导出，先补齐关键输入，再进入生成阶段。"
        case .recommend:
            return "Agent 已能给出路径与模板建议，现在最值钱的是别犹豫，先收口路径。"
        case .prepare:
            return "已经接近可生成态，剩下主要是把资料和目标岗位最后对齐。"
        case .generate:
            return "现在适合出首稿，不要继续在空白页上打转。先生成，再基于结果修。"
        case .enrich:
            return "当前主任务是补齐能证明能力的内容，尤其是项目背景、职责、动作、结果和技术栈。"
        case .polish:
            return "现在不是大改结构的时候，而是根据 reviewer 风险项精修表达。"
        case .confirm:
            return "当前版本已接近投递态，重点是确认风险、亮点和岗位匹配，而不是无休止继续改。"
        case .export:
            return "输出资格已解锁，当前可以保存文本稿或导出 PDF，并保留导出记录。"
        }
    }

    private var agentCommandDeckBackground: Color {
        switch currentAgentStage {
        case .diagnose, .prepare:
            return Color(hex: "EFF6FF")
        case .recommend, .generate:
            return Color(hex: "F5F3FF")
        case .enrich:
            return Color(hex: "FEF3C7")
        case .polish:
            return Color(hex: "FFF7ED")
        case .confirm:
            return Color(hex: "ECFEFF")
        case .export:
            return Color(hex: "ECFDF5")
        }
    }

    private var commandDeckHighlights: [String] {
        var items: [String] = []
        if let firstAction = agentNextActions.first {
            items.append("优先动作：\(firstAction.title)")
        }
        if let document = generatedDocument {
            let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count
            if pendingCount > 0 {
                items.append("仍有 \(pendingCount) 条建议未处理，继续导出前建议先收口。")
            }
            if let report = document.reviewerReport, !report.mustFix.isEmpty {
                items.append("reviewer 仍有 \(report.mustFix.count) 条必须修复项。")
            }
        }
        if !pendingEnrichmentPrompts.isEmpty {
            items.append("补全过程仍剩 \(pendingEnrichmentPrompts.count) 轮待推进。")
        }
        return items
    }

    private var isEnrichmentFlowActive: Bool {
        enrichmentSuggestionId != nil || !pendingEnrichmentPrompts.isEmpty
    }

    private var shouldKeepPolishConversationVisible: Bool {
        guard !polishConversationMessages.isEmpty else { return false }
        if generatedDocument?.reviewerReport?.status.isApprovedForOutput == true {
            return activeTuneTarget != nil
        }
        return true
    }

    private var shouldKeepExportConversationVisible: Bool {
        !exportConversationMessages.isEmpty && (currentAgentStage == .confirm || currentAgentStage == .export)
    }

    private var isPolishFlowActive: Bool {
        shouldKeepPolishConversationVisible
    }

    private var isExportConversationActive: Bool {
        shouldKeepExportConversationVisible
    }

    private var hasUnifiedConversation: Bool {
        isEnrichmentFlowActive || isPolishFlowActive || isExportConversationActive
    }

    private var activeConversationTitle: String {
        if isEnrichmentFlowActive {
            return "Agent 补全过程主会话"
        }
        if isPolishFlowActive {
            return "Reviewer 修复主会话"
        }
        return currentAgentStage == .export ? "导出完成主会话" : "导出前确认主会话"
    }

    private var activeConversationSubtitle: String {
        if isEnrichmentFlowActive {
            return "把 enrichment 的追问、轮次和下一步动作收进同一条主会话。"
        }
        if isPolishFlowActive {
            return "把 reviewer 驱动的修复、确认和后续动作收进同一条主会话。"
        }
        return currentAgentStage == .export
            ? "把最终输出结果、成品回看和后续动作收进同一条导出完成主会话。"
            : "把 confirm / export 的判断、提醒和最终输出动作收进同一条收尾主会话。"
    }

    private var activeConversationMessages: [EnrichmentConversationMessage] {
        if isEnrichmentFlowActive {
            return enrichmentConversationMessages
        }
        if isPolishFlowActive {
            return polishConversationMessages
        }
        return exportConversationMessages
    }

    private var activeConversationStatusLabel: String {
        if isEnrichmentFlowActive {
            return currentEnrichmentRoundTitle
        }
        if isPolishFlowActive {
            return "待修复 / 待复检"
        }
        return exportEligibilityLabel
    }

    private var activeConversationSummary: String {
        if isEnrichmentFlowActive {
            return currentEnrichmentPromptSummary
        }
        if isPolishFlowActive {
            guard let lastMessage = polishConversationMessages.last else {
                return "当前没有待展示的修复会话。"
            }
            let text = lastMessage.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.count > 88 ? String(text.prefix(88)) + "..." : text
        }
        guard let lastMessage = exportConversationMessages.last else {
            return exportConfidenceSummary
        }
        let text = lastMessage.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count > 88 ? String(text.prefix(88)) + "..." : text
    }

    private var activeConversationPrimaryAction: AgentNextAction? {
        if let firstAction = agentNextActions.first {
            return firstAction
        }
        return nil
    }

    private var enrichmentCompletedRounds: Int {
        max(0, 3 - pendingEnrichmentPrompts.count)
    }

    private var currentEnrichmentRoundTitle: String {
        guard isEnrichmentFlowActive else { return "未启动" }
        if pendingEnrichmentPrompts.isEmpty {
            return "已完成"
        }
        return "第 \(enrichmentCompletedRounds + 1) / 3 轮"
    }

    private var currentEnrichmentPromptSummary: String {
        guard let prompt = pendingEnrichmentPrompts.first else {
            return "补全过程当前没有待执行 prompt。"
        }
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count > 88 ? String(text.prefix(88)) + "..." : text
    }

    private var agentConversationHubSection: some View {
        WorkspaceSectionCard(
            title: activeConversationTitle,
            subtitle: activeConversationSubtitle
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    WorkspaceMetricPill(title: "状态", value: activeConversationStatusLabel)
                    WorkspaceMetricPill(title: "阶段", value: currentAgentStage.title)
                    WorkspaceMetricPill(title: "下一步", value: primaryActionLabel)
                }

                Text(activeConversationSummary)
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(isEnrichmentFlowActive ? Color(hex: "F5F3FF") : Color(hex: "FFF7ED"))
                    .cornerRadius(10)

                conversationSection(
                    title: isEnrichmentFlowActive
                        ? "Agent 主会话流"
                        : (isPolishFlowActive ? "Reviewer 主会话流" : (currentAgentStage == .export ? "导出完成会话流" : "导出确认会话流")),
                    messages: activeConversationMessages
                )

                if isEnrichmentFlowActive {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(enrichmentSteps) { step in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "ellipsis.message.fill")
                                    .foregroundColor(step.isCompleted ? Color(hex: "10B981") : Color(hex: "7C3AED"))
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(step.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color.primaryText)
                                    Text(step.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundColor(Color.secondaryText)
                                        .lineSpacing(3)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(step.isCompleted ? Color(hex: "ECFDF5") : Color(hex: "FAF5FF"))
                            .cornerRadius(10)
                        }
                    }
                }

                if let action = activeConversationPrimaryAction {
                    Button {
                        runAgentNextAction(action)
                    } label: {
                        HStack {
                            Image(systemName: action.icon)
                            Text(action.title)
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        .foregroundColor(.white)
                        .padding(.vertical, 14)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .background(isEnrichmentFlowActive ? Color(hex: "7C3AED") : Color(hex: "F59E0B"))
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var firstPendingProjectSuggestion: SuggestedItem? {
        generatedDocument?.suggestedItems.first(where: {
            $0.status == .pending && ($0.section == .projects || $0.section == .workExperience)
        })
    }

    private var enrichmentSteps: [EnrichmentStep] {
        let prompts = pendingEnrichmentPrompts.isEmpty ? [tuneInstruction].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } : pendingEnrichmentPrompts
        let completedCount = max(0, prompts.count - 1)

        return prompts.enumerated().map { index, prompt in
            EnrichmentStep(
                title: "第 \(index + 1) 轮补全",
                subtitle: enrichmentStepSubtitle(for: prompt),
                prompt: prompt,
                isCompleted: index < completedCount
            )
        }
    }

    private func inferAgentStage(from document: ResumeDocument?) -> ResumeAgentStage {
        guard let document else {
            if !hasJobIntentionContent || (!hasCareerProfileContent(careerProfileService.profile) && !hasSelectedResumeText) {
                return .diagnose
            }
            return canGenerate ? .recommend : .prepare
        }

        if let report = document.reviewerReport {
            if report.status.isApprovedForOutput {
                if previewPDFURL != nil || !document.exportHistory.isEmpty {
                    return .export
                }
                return .confirm
            }
            if !report.mustFix.isEmpty {
                return .polish
            }
        }

        if document.suggestedItems.contains(where: { $0.status == .pending && ($0.section == .projects || $0.section == .workExperience) }) {
            return .enrich
        }

        if document.reviewerReport != nil {
            return .confirm
        }

        return .generate
    }

    private func refreshAgentStage() {
        currentAgentStage = inferAgentStage(from: generatedDocument)
    }

    private func startProjectEnrichmentFlow(for item: SuggestedItem) {
        currentAgentStage = .enrich
        enrichmentSuggestionId = item.id
        pendingEnrichmentPrompts = buildEnrichmentPrompts(for: item)
        enrichmentConversationMessages = buildInitialEnrichmentConversation(for: item, prompts: pendingEnrichmentPrompts)

        showGeneratedPreview = false

        if let relatedId = item.relatedItemId,
           generatedDocument?.sections.projects.items.contains(where: { $0.id == relatedId }) == true {
            tuneInstruction = pendingEnrichmentPrompts.first ?? projectEnrichmentPrompt(for: item)
            activeTuneTarget = .project(relatedId)
            return
        }
        if let relatedId = item.relatedItemId,
           generatedDocument?.sections.workExperience.items.contains(where: { $0.id == relatedId }) == true {
            tuneInstruction = pendingEnrichmentPrompts.first ?? projectEnrichmentPrompt(for: item)
            activeTuneTarget = .workExperience(relatedId)
            return
        }
        if generatedDocument?.sections.projects.items.isEmpty != false {
            addProjectItem()
        }
        if let firstProject = generatedDocument?.sections.projects.items.first {
            tuneInstruction = pendingEnrichmentPrompts.first ?? projectEnrichmentPrompt(for: item)
            activeTuneTarget = .project(firstProject.id)
        }
    }

    private func projectEnrichmentPrompt(for item: SuggestedItem) -> String {
        let target = normalizedString(userProfileManager.jobIntention?.position) ?? "目标岗位"
        return "请把这一段补全成更适合\(target)投递的项目经历。重点处理：\(item.content)。如果缺少信息，请优先补项目背景、个人职责、关键动作、技术栈和量化结果，让表达更像正式投递稿。"
    }

    private func buildEnrichmentPrompts(for item: SuggestedItem) -> [String] {
        let target = normalizedString(userProfileManager.jobIntention?.position) ?? "目标岗位"
        let focus = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            "第一轮：围绕\(target)岗位，把这段经历补到可投递水平。重点处理：\(focus)。必须明确项目/业务背景、你负责的范围、关键动作，以及用了什么技术或方法。",
            "第二轮：继续追问并补齐量化结果。请把影响范围、效率提升、业务指标、规模数据或交付结果写具体；如果拿不到精确数字，也要给出合理量级表达。",
            "第三轮：按 ATS 与招聘者阅读习惯收口。请把关键词、技术栈、 ownership、跨团队协作和最终价值压成更利于投递的正式项目描述。"
        ]
    }

    private func buildInitialEnrichmentConversation(for item: SuggestedItem, prompts: [String]) -> [EnrichmentConversationMessage] {
        var messages: [EnrichmentConversationMessage] = [
            EnrichmentConversationMessage(role: .system, text: "Agent 已接管这段项目/经历补全过程。接下来会按轮次持续追问，不再只是单次润色。"),
            EnrichmentConversationMessage(role: .user, text: "需要重点补强：\(item.content)")
        ]

        if let firstPrompt = prompts.first {
            messages.append(EnrichmentConversationMessage(role: .agent, text: firstPrompt))
        }

        return messages
    }

    private func buildInitialPolishConversation(instruction: String, target: EditorTuneTarget) -> [EnrichmentConversationMessage] {
        [
            EnrichmentConversationMessage(role: .reviewer, text: "Reviewer 已标记当前模块需要修复，请优先处理这一处，不要分心去改其他段落。"),
            EnrichmentConversationMessage(role: .system, text: "当前修复目标：\(target.title)"),
            EnrichmentConversationMessage(role: .agent, text: instruction)
        ]
    }

    private func enrichmentStepSubtitle(for prompt: String) -> String {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count > 34 ? String(text.prefix(34)) + "..." : text
    }

    private struct AgentNextAction: Identifiable {
        enum Kind {
            case enrichProject(SuggestedItem)
            case tune(EditorTuneTarget, String)
            case preview
            case export(WorkspaceExportAction)
            case reopenWorkspace
        }

        let id = UUID()
        let title: String
        let subtitle: String
        let icon: String
        let tint: Color
        let backgroundColor: Color
        let kind: Kind
    }

    private var agentNextActions: [AgentNextAction] {
        var actions: [AgentNextAction] = []

        if let firstProjectGap = firstPendingProjectSuggestion {
            actions.append(
                AgentNextAction(
                    title: "先补项目/经历缺口",
                    subtitle: firstProjectGap.content,
                    icon: "wand.and.stars.inverse",
                    tint: Color(hex: "7C3AED"),
                    backgroundColor: Color(hex: "F5F3FF"),
                    kind: .enrichProject(firstProjectGap)
                )
            )
        }

        if let report = generatedDocument?.reviewerReport,
           let firstFix = reviewFixActions(for: report).first,
           let target = firstFix.target {
            actions.append(
                AgentNextAction(
                    title: firstFix.title,
                    subtitle: firstFix.subtitle,
                    icon: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90",
                    tint: Color(hex: "F59E0B"),
                    backgroundColor: Color(hex: "FFF7ED"),
                    kind: .tune(target, firstFix.presetInstruction)
                )
            )
        }

        if previewPDFURL != nil {
            actions.append(
                AgentNextAction(
                    title: "先看成品预览",
                    subtitle: "不要只盯结构化卡片，先看接近投递态的 PDF 成品。",
                    icon: "doc.text.image",
                    tint: Color(hex: "2563EB"),
                    backgroundColor: Color(hex: "EFF6FF"),
                    kind: .preview
                )
            )
        }

        if currentAgentStage == .export {
            actions.append(
                AgentNextAction(
                    title: "回到工作台继续改",
                    subtitle: "如果目标岗位或表达策略变了，回到结构化工作台继续微调。",
                    icon: "square.and.pencil",
                    tint: Color(hex: "2563EB"),
                    backgroundColor: Color(hex: "EFF6FF"),
                    kind: .reopenWorkspace
                )
            )
            actions.append(
                AgentNextAction(
                    title: "再次导出 PDF",
                    subtitle: "成品已确认后，可直接重新输出最新 PDF。",
                    icon: "arrow.clockwise.circle.fill",
                    tint: Color(hex: "10B981"),
                    backgroundColor: Color(hex: "ECFDF5"),
                    kind: .export(.exportPDF)
                )
            )
        } else if generatedDocument?.reviewerReport?.status.isApprovedForOutput == true {
            actions.append(
                AgentNextAction(
                    title: "当前版本已可导出",
                    subtitle: "reviewer 已通过，可直接保存文本稿或导出 PDF。",
                    icon: "square.and.arrow.up.circle.fill",
                    tint: Color(hex: "10B981"),
                    backgroundColor: Color(hex: "ECFDF5"),
                    kind: .export(.exportPDF)
                )
            )
        }

        return Array(actions.prefix(4))
    }

    private func runAgentNextAction(_ action: AgentNextAction) {
        switch action.kind {
        case .enrichProject(let item):
            startProjectEnrichmentFlow(for: item)
        case .tune(let target, let instruction):
            showGeneratedPreview = false
            pendingEnrichmentPrompts = []
            enrichmentSuggestionId = nil
            enrichmentConversationMessages = []
            tuneInstruction = instruction
            polishConversationMessages = buildInitialPolishConversation(instruction: instruction, target: target)
            activeTuneTarget = target
            currentAgentStage = .polish
        case .preview:
            showGeneratedPreview = true
            if isExportConversationActive || currentAgentStage == .confirm || currentAgentStage == .export {
                appendExportConversationMessage(role: .user, text: "我先打开 PDF 成品预览看一眼。")
                appendExportConversationMessage(role: .agent, text: "已打开 PDF 成品预览，先看版式和投递感，再决定直接导出还是继续微调。")
            }
        case .export(let exportAction):
            requestExport(exportAction)
        case .reopenWorkspace:
            showGeneratedPreview = false
            appendExportConversationMessage(role: .user, text: "我回到工作台继续做最后一轮微调。")
            appendExportConversationMessage(role: .agent, text: "已返回工作台，建议只改目标岗位匹配、关键措辞和成品观感，不要再把主线改散。")
        }
    }

    private func addEducationItem() {
        updateDocument { document in
            document.sections.education.items.append(EducationItem())
        }
    }

    private func removeEducationItem(_ id: UUID) {
        updateDocument { document in
            document.sections.education.items.removeAll { $0.id == id }
        }
    }

    private func addWorkExperienceItem() {
        updateDocument { document in
            document.sections.workExperience.items.append(WorkExperienceItem())
        }
    }

    private func removeWorkExperienceItem(_ id: UUID) {
        updateDocument { document in
            document.sections.workExperience.items.removeAll { $0.id == id }
        }
    }

    private func addProjectItem() {
        updateDocument { document in
            document.sections.projects.items.append(ResumeProjectEntry())
        }
    }

    private func removeProjectItem(_ id: UUID) {
        updateDocument { document in
            document.sections.projects.items.removeAll { $0.id == id }
        }
    }

    private func openTuneSheet(_ target: EditorTuneTarget) {
        guard dataManager.getSubscriptionStatus() else {
            showUpgradePrompt = true
            return
        }
        pendingEnrichmentPrompts = []
        enrichmentSuggestionId = nil
        enrichmentConversationMessages = []
        polishConversationMessages = []
        tuneInstruction = ""
        activeTuneTarget = target
    }

    @ViewBuilder
    private func sectionTuneSheet(for target: EditorTuneTarget) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(target.title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Color.primaryText)

            Text("当前内容")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Color.secondaryText)

            ScrollView {
                Text(currentTuneContent(for: target))
                    .font(.system(size: 13))
                    .foregroundColor(Color.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(hex: "F8F8F8"))
                    .cornerRadius(10)
            }
            .frame(maxHeight: 180)

            if !hasUnifiedConversation {
                if !enrichmentSteps.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Agent 追问补全流程")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color.primaryText)

                        ForEach(enrichmentSteps) { step in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "arrow.triangle.branch")
                                    .foregroundColor(step.isCompleted ? Color(hex: "10B981") : Color.primaryAccent)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(step.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Color.primaryText)
                                    Text(step.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundColor(Color.secondaryText)
                                        .lineSpacing(3)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(step.isCompleted ? Color(hex: "ECFDF5") : Color(hex: "F5F3FF"))
                            .cornerRadius(10)
                        }
                    }
                } else if !polishConversationMessages.isEmpty {
                    polishConversationSection
                }
            }

            WorkspaceMultilineField(
                title: enrichmentSteps.isEmpty ? "告诉 AI 你想怎么改" : "当前这一轮让 Agent 继续追问什么",
                text: $tuneInstruction,
                minHeight: 120
            )

            Button(action: {
                tuneSection(target)
            }) {
                HStack {
                    if isTuningSection {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    }
                    Text(isTuningSection ? "AI 微调中..." : (enrichmentSteps.isEmpty ? "开始微调" : "推进当前这一轮补全"))
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.primaryAccent)
                .cornerRadius(12)
            }
            .disabled(isTuningSection || tuneInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("resume_workspace_section_tune_submit")

            Spacer()
        }
        .padding(16)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") {
                    activeTuneTarget = nil
                }
            }
        }
    }

    private func currentTuneContent(for target: EditorTuneTarget) -> String {
        guard let document = generatedDocument else { return "" }
        switch target {
        case .summary:
            return document.sections.summary.content
        case .workExperience(let id):
            guard let item = document.sections.workExperience.items.first(where: { $0.id == id }) else { return "" }
            return [item.company, item.position, item.description]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: "\n")
        case .project(let id):
            guard let item = document.sections.projects.items.first(where: { $0.id == id }) else { return "" }
            let technologies = item.technologies.joined(separator: "、")
            return [item.name, item.role, item.description, technologies.isEmpty ? nil : "技术栈：\(technologies)"]
                .compactMap { $0 }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: "\n")
        case .skills:
            return document.sections.skills.technicalSkills.flatMap(\.skills).joined(separator: "、")
        }
    }

    private func tuneSection(_ target: EditorTuneTarget) {
        let currentContent = currentTuneContent(for: target).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !currentContent.isEmpty else {
            alertMessage = "当前这一段还没有内容，先补一些基础信息再让 AI 微调。"
            showAlert = true
            return
        }

        isTuningSection = true
        let instruction = tuneInstruction.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            do {
                let optimizedText: String
                if JobPalUITestConfiguration.isResumeFlowEnabled, JobPalUITestConfiguration.shouldMockAIResult {
                    optimizedText = "[Mock AI 微调]\n" + currentContent
                } else {
                    let response = try await AIService.shared.tuneResumeSection(
                        sectionKey: target.sectionKey,
                        sectionContent: currentContent,
                        instruction: instruction,
                        contextText: buildOptimizationInput(),
                        targetJobTitle: normalizedString(userProfileManager.jobIntention?.position),
                        template: selectedTemplate.rawValue,
                        language: "zh",
                        tone: "professional"
                    )
                    optimizedText = response.tunedSection.optimizedText
                }

                await MainActor.run {
                    applyTunedText(optimizedText, to: target)
                    if !polishConversationMessages.isEmpty {
                        polishConversationMessages.append(
                            EnrichmentConversationMessage(
                                role: .user,
                                text: "我已根据 reviewer 要求完成这一轮修复。"
                            )
                        )
                        let reviewOutcome = rerunReviewerAfterEdit(reason: "Reviewer 修复后自动复审")
                        polishConversationMessages.append(
                            EnrichmentConversationMessage(
                                role: .reviewer,
                                text: reviewOutcome.message
                            )
                        )
                        if reviewOutcome.passed {
                            polishConversationMessages.append(
                                EnrichmentConversationMessage(
                                    role: .agent,
                                    text: "当前版本已通过 reviewer 复审，可以进入导出确认或直接输出。"
                                )
                            )
                            enterConfirmStageAfterReviewerPass(trigger: "当前版本已通过 reviewer 复审，接下来进入导出前确认，优先检查成品与最终输出动作。")
                            activeTuneTarget = nil
                        } else {
                            polishConversationMessages.append(
                                EnrichmentConversationMessage(
                                    role: .agent,
                                    text: "reviewer 复审后仍有风险项，继续按主会话给出的下一步动作收口。"
                                )
                            )
                        }
                    }
                    advanceEnrichmentFlowIfNeeded(for: target)
                    if pendingEnrichmentPrompts.isEmpty, polishConversationMessages.isEmpty {
                        currentAgentStage = inferAgentStage(from: generatedDocument)
                    } else if !pendingEnrichmentPrompts.isEmpty {
                        currentAgentStage = .enrich
                    }
                    isTuningSection = false
                    if pendingEnrichmentPrompts.isEmpty {
                        activeTuneTarget = nil
                    }
                }
            } catch let error as AIServiceError {
                await MainActor.run {
                    isTuningSection = false
                    alertMessage = error.errorDescription ?? "AI 微调失败，请稍后重试"
                    showAlert = true
                }
            } catch {
                await MainActor.run {
                    isTuningSection = false
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
        }
    }

    private func applyTunedText(_ text: String, to target: EditorTuneTarget) {
        updateDocument { document in
            switch target {
            case .summary:
                document.sections.summary.content = text
            case .workExperience(let id):
                guard let index = document.sections.workExperience.items.firstIndex(where: { $0.id == id }) else { return }
                document.sections.workExperience.items[index].description = text
            case .project(let id):
                guard let index = document.sections.projects.items.firstIndex(where: { $0.id == id }) else { return }
                document.sections.projects.items[index].description = text
                let inferredTech = extractTechnologyKeywords(from: text)
                if !inferredTech.isEmpty {
                    document.sections.projects.items[index].technologies = mergeUniqueKeywords(existing: document.sections.projects.items[index].technologies, incoming: inferredTech)
                }
            case .skills:
                let skills = text
                    .split(whereSeparator: { $0 == "," || $0 == "、" || $0 == "\n" })
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if skills.isEmpty {
                    document.sections.skills.technicalSkills = []
                } else {
                    document.sections.skills.technicalSkills = [SkillCategory(name: "核心技能", skills: skills)]
                }
            }
        }
    }

    private func advanceEnrichmentFlowIfNeeded(for target: EditorTuneTarget) {
        guard !pendingEnrichmentPrompts.isEmpty else { return }

        enrichmentConversationMessages.append(
            EnrichmentConversationMessage(
                role: .user,
                text: "我已完成当前这一轮补充，继续推进下一轮。"
            )
        )

        pendingEnrichmentPrompts.removeFirst()
        if let nextPrompt = pendingEnrichmentPrompts.first {
            enrichmentConversationMessages.append(
                EnrichmentConversationMessage(
                    role: .agent,
                    text: nextPrompt
                )
            )
            tuneInstruction = nextPrompt
            activeTuneTarget = target
            return
        }

        enrichmentConversationMessages.append(
            EnrichmentConversationMessage(
                role: .agent,
                text: "补全过程已完成，当前这段内容已经过 3 轮收口，可以回到 reviewer / 导出判断。"
            )
        )

        if let suggestionId = enrichmentSuggestionId {
            updateDocument { document in
                guard let index = document.suggestedItems.firstIndex(where: { $0.id == suggestionId }) else { return }
                document.suggestedItems[index].accept()
            }
        }
        enrichmentSuggestionId = nil
        tuneInstruction = ""
    }

    private var enrichmentConversationSection: some View {
        conversationSection(title: "Agent 会话流", messages: enrichmentConversationMessages)
    }

    private var polishConversationSection: some View {
        conversationSection(title: "Reviewer 修复会话", messages: polishConversationMessages)
    }

    private func conversationSection(title: String, messages: [EnrichmentConversationMessage]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.primaryText)

            ForEach(messages) { message in
                VStack(alignment: .leading, spacing: 6) {
                    Text(message.role.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(message.role.tint)
                    Text(message.text)
                        .font(.system(size: 12))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(4)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(message.role.background)
                .cornerRadius(10)
            }
        }
    }

    private func extractTechnologyKeywords(from text: String) -> [String] {
        let candidates = [
            "Swift", "SwiftUI", "UIKit", "Combine", "Core Data", "Realm", "RxSwift", "Objective-C",
            "Python", "Java", "Go", "Rust", "TypeScript", "JavaScript", "Node.js", "React", "Vue",
            "Docker", "Kubernetes", "AWS", "MySQL", "PostgreSQL", "Redis", "Kafka", "gRPC", "GraphQL"
        ]
        let lower = text.lowercased()
        return candidates.filter { lower.contains($0.lowercased()) }
    }

    private func mergeUniqueKeywords(existing: [String], incoming: [String]) -> [String] {
        var merged: [String] = []
        for value in existing + incoming {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if !merged.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                merged.append(trimmed)
            }
        }
        return merged
    }

    private func acceptSuggestion(_ item: SuggestedItem) {
        updateDocument { document in
            guard let index = document.suggestedItems.firstIndex(where: { $0.id == item.id }) else { return }
            document.suggestedItems[index].accept()
        }
    }

    private func rejectSuggestion(_ item: SuggestedItem) {
        updateDocument { document in
            guard let index = document.suggestedItems.firstIndex(where: { $0.id == item.id }) else { return }
            document.suggestedItems[index].reject()
        }
    }

    private func hasCareerProfileContent(_ profile: CareerProfile) -> Bool {
        !profile.headline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !profile.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !profile.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        profile.yearsOfExperience > 0 ||
        !profile.skills.isEmpty ||
        !profile.educations.isEmpty ||
        !profile.experiences.isEmpty ||
        !profile.projects.isEmpty
    }

    private func applyInitialModeRules() {
        if let forcedEntryMode {
            currentMode = forcedEntryMode
        } else if preferredResumeId != nil {
            currentMode = .optimizeExisting
        } else {
            currentMode = selectedResumeId != nil ? .optimizeExisting : .createFromProfile
        }
    }

    private func bootstrapLocalData() {
        guard currentMode == .optimizeExisting else { return }
        guard selectedResume == nil else { return }

        if let preferredResumeId,
           let preferredResume = dataManager.resumes.first(where: { $0.id == preferredResumeId }) {
            selectResume(preferredResume)
            return
        }

        if let defaultResume = dataManager.getDefaultResume() {
            selectResume(defaultResume)
            return
        }

        if let firstResume = dataManager.resumes.first {
            selectResume(firstResume)
        }
    }

    private func rebuildDiagnosisHighlights() {
        var items: [String] = []

        if !hasJobIntentionContent {
            items.append("先补目标岗位、城市或行业偏好，否则 Agent 只能生成泛化版本。")
        }

        if currentMode == .optimizeExisting {
            if selectedResumeId == nil {
                items.append("当前是优化模式，请先选择一份历史简历，系统才能判断保留与重写边界。")
            } else if !hasSelectedResumeText {
                items.append("已选简历尚未解析出文本，建议换成可复制文字的 PDF/TXT。")
            } else {
                items.append("先生成一版优化稿，再根据 reviewer 的必须修复项逐轮收口。")
            }
        } else {
            if !hasCareerProfileContent(careerProfileService.profile) {
                items.append("职业档案仍偏空，建议补最近经历、项目成果和技能关键词，避免首稿信息太薄。")
            }
            if hasCareerProfileContent(careerProfileService.profile) && hasJobIntentionContent {
                items.append("资料已足够，建议直接生成目标岗位版本，再决定是否切到更强结果导向模板。")
            }
        }

        if let document = generatedDocument,
           document.suggestedItems.contains(where: { $0.status == .pending && ($0.section == .projects || $0.section == .workExperience) }) {
            items.append("当前存在项目/经历补全缺口，建议先走 Agent 补全过程，把职责、动作、结果和技术栈补齐。")
        }

        if selectedTemplate != recommendedTemplate {
            items.append("系统更推荐使用“\(recommendedTemplate.displayName)”模板：\(recommendedTemplateReason)")
        }

        diagnosisHighlights = Array(items.prefix(4))
        refreshAgentStage()
    }

    private var templateGallerySheet: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(ResumeTemplate.allCases, id: \.self) { template in
                        ResumeTemplatePreviewCard(
                            template: template,
                            isSelected: selectedTemplate == template
                        ) {
                            selectedTemplate = template
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("模板成品预览", displayMode: .inline)
            .navigationBarItems(trailing: Button("关闭") {
                showTemplateGallery = false
            })
        }
    }

    private func triggerAutoGenerationIfNeeded() {
        guard autoGenerateOnAppear else { return }
        guard restoredHistoryRecord == nil else { return }
        guard !hasAttemptedAutoGeneration else { return }
        guard !isProcessing else { return }
        guard generatedDocument == nil else { return }
        guard dataManager.getSubscriptionStatus() else { return }
        guard canGenerate else { return }
        guard !shouldShowDiagnosisConfirmation else { return }
        guard generationMaterialQuality == .sufficient || hasConfirmedCurrentStrategy else {
            showStrategyConfirmation = true
            return
        }

        hasAttemptedAutoGeneration = true
        generateResume()
    }

    private func refreshRemoteProfile() {
        isLoadingRemoteProfile = true

        Task {
            async let fetchCareerProfile: Void = careerProfileService.fetchProfile()
            async let fetchJobIntention: Void = userProfileManager.loadJobIntentionFromServer()
            _ = await (fetchCareerProfile, fetchJobIntention)

            await MainActor.run {
                isLoadingRemoteProfile = false
            }
        }
    }

    private func checkSubscriptionStatus() {
        if !dataManager.getSubscriptionStatus() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                showUpgradePrompt = true
            }
        }
    }

    private func invalidateStrategyConfirmation() {
        hasConfirmedCurrentStrategy = false
        hasAcknowledgedDiagnosis = false
        if generationMaterialQuality != .ambiguous {
            showStrategyConfirmation = false
        }
    }

    private func handleGenerateButtonTap() {
        guard canGenerate else {
            alertMessage = generationBlockingMessage
            showAlert = true
            return
        }

        if shouldShowDiagnosisConfirmation {
            alertMessage = "资料方向还比较模糊，请先补充 1-3 个关键点，或点击“已补充，继续”确认跳过。"
            showAlert = true
            return
        }

        if shouldRequireStrategyConfirmation {
            withAnimation(.easeInOut(duration: 0.2)) {
                showStrategyConfirmation = true
            }
            return
        }

        showStrategyConfirmation = false
        generateResume()
    }

    private func confirmStrategyAndGenerate() {
        hasConfirmedCurrentStrategy = true
        showStrategyConfirmation = false
        generateResume()
    }

    private func selectResume(_ resume: Resume) {
        selectedResumeId = resume.id

        if let extractedText = ResumeTextExtractor.shared.extractText(from: resume), !extractedText.isEmpty {
            selectedResumeText = extractedText
        } else {
            selectedResumeText = ""
            alertMessage = "无法读取所选简历内容，请确认文件有效（建议使用可复制文字的 PDF/TXT）。"
            showAlert = true
        }
        rebuildDiagnosisHighlights()
        invalidateStrategyConfirmation()
    }

    private func generateResume() {
        guard canGenerate else {
            alertMessage = currentMode == .optimizeExisting
                ? "请先选择一份可解析的简历文件，再执行优化"
                : "请先完善职业档案或求职意向，或选择有效的简历文件"
            showAlert = true
            return
        }

        isProcessing = true
        generationStage = .preparing
        generationStageMessage = "正在准备简历上下文..."
        previewPDFURL = nil
        showGeneratedPreview = false

        Task {
            do {
                let optimizedResume: OptimizedResume
                await MainActor.run {
                    isProcessing = true
                    generationStage = .summary
                    generationStageMessage = "AI 正在生成个人优势..."
                    appendOrUpdateHistoryRecord(status: .processing, optimizedResume: nil, errorMessage: nil, outputResume: nil)
                }

                if JobPalUITestConfiguration.isResumeFlowEnabled, JobPalUITestConfiguration.shouldMockAIResult {
                    optimizedResume = makeUITestOptimizedResume()
                } else {
                    optimizedResume = try await generateResumeBySections()
                }

                var document = buildResumeDocument(from: optimizedResume)
                document.addRevision(
                    ResumeRevisionRecord(
                        stage: .generate,
                        title: currentMode == .optimizeExisting ? "生成优化版简历" : "生成新简历",
                        instruction: normalizedString(builderNote) ?? selectedOptimizeFocus.rawValue,
                        summary: "AI 已生成结构化初稿，准备进入 reviewer 质检。",
                        qualityScore: nil
                    )
                )

                await MainActor.run {
                    generationStage = .reviewing
                    generationStageMessage = "AI reviewer 正在审稿..."
                    currentAgentStage = .generate
                }

                let report = ResumeReviewerService.shared.review(
                    document: document,
                    targetJobTitle: normalizedString(userProfileManager.jobIntention?.position)
                )
                document.setReviewerReport(report)
                document.addRevision(
                    ResumeRevisionRecord(
                        stage: .review,
                        title: "AI Reviewer 自动审稿",
                        instruction: "系统自动复审",
                        summary: report.summary,
                        qualityScore: report.score
                    )
                )

                var previewURL: URL?
                if report.status.isApprovedForOutput {
                    await MainActor.run {
                        generationStage = .rendering
                        generationStageMessage = "正在生成 PDF 预览..."
                    }
                    previewURL = try await PDFExportService.shared.exportToPDF(
                        document: document,
                        template: selectedTemplate
                    )
                }

                await MainActor.run {
                    isProcessing = false
                    generationStage = nil
                    generationStageMessage = ""
                    generatedDocument = document
                    previewPDFURL = previewURL
                    showGeneratedPreview = report.status.isApprovedForOutput && previewURL != nil
                    appendOrUpdateHistoryRecord(status: .success, optimizedResume: optimizedResume, errorMessage: nil, outputResume: nil)
                    refreshAgentStage()
                    if !report.status.isApprovedForOutput {
                        alertMessage = report.mustFix.isEmpty ? report.summary : ([report.summary] + Array(report.mustFix.prefix(3))).joined(separator: "\n")
                        showAlert = true
                    }
                }
            } catch let error as AIServiceError {
                await MainActor.run {
                    isProcessing = false
                    generationStage = nil
                    generationStageMessage = ""
                    appendOrUpdateHistoryRecord(status: .failed, optimizedResume: nil, errorMessage: error.errorDescription ?? "简历生成失败，请稍后重试", outputResume: nil)
                    alertMessage = error.errorDescription ?? "简历生成失败，请稍后重试"
                    showAlert = true
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    generationStage = nil
                    generationStageMessage = ""
                    appendOrUpdateHistoryRecord(status: .failed, optimizedResume: nil, errorMessage: error.localizedDescription, outputResume: nil)
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
        }
    }

    private func buildHistoryRecord(
        status: AIResumeWorkspaceHistoryRecord.Status,
        optimizedResume: OptimizedResume?,
        errorMessage: String?,
        outputResume: Resume?
    ) -> AIResumeWorkspaceHistoryRecord {
        let projectItems = (optimizedResume?.projects ?? []).map {
            AIResumeWorkspaceHistoryRecord.ProjectSnapshot(title: $0.title, content: $0.content)
        }
        let now = Date()
        let summary = optimizedResume?.summary
        let changeSummary = buildChangeSummary(from: optimizedResume)
        let recordId = currentHistoryRecordId ?? UUID()

        return AIResumeWorkspaceHistoryRecord(
            id: recordId,
            createdAt: now,
            updatedAt: now,
            type: currentMode == .optimizeExisting ? .optimize : .create,
            status: status,
            sourceResumeId: selectedResume?.id,
            sourceResumeName: selectedResume?.name,
            targetJobTitle: normalizedString(userProfileManager.jobIntention?.position),
            title: normalizedString(userProfileManager.jobIntention?.position) ?? (currentMode == .optimizeExisting ? "简历优化" : "岗位简历"),
            saveFormat: .pdf,
            summary: summary,
            projects: projectItems,
            skills: optimizedResume?.skills ?? [],
            rawMarkdown: optimizedResume?.rawMarkdown,
            templateName: selectedTemplate.displayName,
            instruction: normalizedString(builderNote) ?? selectedOptimizeFocus.rawValue,
            inputSummary: buildOptimizationInput(),
            previewText: summary,
            changeSummary: changeSummary,
            optimizationMode: optimizationModeForCurrentContext(),
            outputResumeId: outputResume?.id,
            outputResumeName: outputResume?.name,
            outputSnapshot: buildOutputSnapshot(from: optimizedResume),
            isSavedToLibrary: outputResume != nil,
            errorMessage: errorMessage,
            entrySource: restoredHistoryRecord == nil ? .workspaceHome : .historyRetry,
            lastOpenedAt: restoredHistoryRecord != nil ? Date() : nil
        )
    }

    private func appendOrUpdateHistoryRecord(
        status: AIResumeWorkspaceHistoryRecord.Status,
        optimizedResume: OptimizedResume?,
        errorMessage: String?,
        outputResume: Resume?
    ) {
        let record = buildHistoryRecord(
            status: status,
            optimizedResume: optimizedResume,
            errorMessage: errorMessage,
            outputResume: outputResume
        )
        currentHistoryRecordId = record.id

        var records = AIResumeHistoryStore.load()
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            let createdAt = records[index].createdAt
            let updatedRecord = AIResumeWorkspaceHistoryRecord(
                id: record.id,
                createdAt: createdAt,
                updatedAt: Date(),
                type: record.type,
                status: record.status,
                sourceResumeId: record.sourceResumeId,
                sourceResumeName: record.sourceResumeName,
                targetJobTitle: record.targetJobTitle,
                title: record.title,
                saveFormat: record.saveFormat,
                summary: record.summary,
                projects: record.projects,
                skills: record.skills,
                rawMarkdown: record.rawMarkdown,
                templateName: record.templateName,
                instruction: record.instruction,
                inputSummary: record.inputSummary,
                previewText: record.previewText,
                changeSummary: record.changeSummary,
                optimizationMode: record.optimizationMode,
                outputResumeId: record.outputResumeId,
                outputResumeName: record.outputResumeName,
                outputSnapshot: record.outputSnapshot,
                isSavedToLibrary: record.isSavedToLibrary,
                errorMessage: record.errorMessage,
                entrySource: record.entrySource,
                lastOpenedAt: record.lastOpenedAt
            )
            records[index] = updatedRecord
        } else {
            records.insert(record, at: 0)
        }
        if records.count > 50 {
            records = Array(records.prefix(50))
        }
        AIResumeHistoryStore.save(records)
    }

    private func generateResumeBySections() async throws -> OptimizedResume {
        let baseInput = buildOptimizationInput()
        let targetJobTitle = normalizedString(userProfileManager.jobIntention?.position)

        await MainActor.run {
            generationStage = .summary
            generationStageMessage = "AI 正在生成个人优势..."
        }
        let summaryResponse = try await AIService.shared.optimizeResumeWithTemplate(
            resumeText: buildSectionGenerationInput(
                sectionName: "个人优势",
                sectionInstruction: "只生成个人优势摘要。要求 80-120 字，建立岗位匹配度，不要输出完整简历。",
                baseInput: baseInput,
                previousSections: nil
            ),
            targetJobTitle: targetJobTitle,
            template: selectedTemplate.rawValue,
            language: "zh",
            tone: "professional"
        )
        let summaryDraft = summaryResponse.optimizedResume

        await MainActor.run {
            generationStage = .experience
            generationStageMessage = "AI 正在生成经历和项目..."
        }
        let experienceResponse = try await AIService.shared.optimizeResumeWithTemplate(
            resumeText: buildSectionGenerationInput(
                sectionName: "工作经历与项目经历",
                sectionInstruction: "重点生成工作/实习经历和项目经历。每段 2-4 条要点，突出职责、动作、结果。不要编造事实。",
                baseInput: baseInput,
                previousSections: "个人优势：\(summaryDraft.summary ?? "")"
            ),
            targetJobTitle: targetJobTitle,
            template: selectedTemplate.rawValue,
            language: "zh",
            tone: "professional"
        )
        let experienceDraft = experienceResponse.optimizedResume

        await MainActor.run {
            generationStage = .skills
            generationStageMessage = "AI 正在整理技能关键词..."
        }
        let skillsResponse = try await AIService.shared.optimizeResumeWithTemplate(
            resumeText: buildSectionGenerationInput(
                sectionName: "核心技能",
                sectionInstruction: "只整理核心技能、工具、证书和岗位关键词。技能必须能被用户素材或经历支撑，不要硬塞无依据关键词。",
                baseInput: baseInput,
                previousSections: [
                    "个人优势：\(summaryDraft.summary ?? "")",
                    "经历/项目：\((experienceDraft.projects ?? []).map { "\($0.title)：\($0.content)" }.joined(separator: "\n"))"
                ].joined(separator: "\n\n")
            ),
            targetJobTitle: targetJobTitle,
            template: selectedTemplate.rawValue,
            language: "zh",
            tone: "professional"
        )
        let skillsDraft = skillsResponse.optimizedResume

        await MainActor.run {
            generationStage = .finalizing
            generationStageMessage = "AI 正在整合最终简历..."
        }
        let mergedDraft = mergeSectionDrafts(summary: summaryDraft, experience: experienceDraft, skills: skillsDraft)
        let finalResponse = try await AIService.shared.optimizeResumeWithTemplate(
            resumeText: buildFinalizationInput(baseInput: baseInput, mergedDraft: mergedDraft),
            targetJobTitle: targetJobTitle,
            template: selectedTemplate.rawValue,
            language: "zh",
            tone: "professional"
        )

        return mergeSectionDrafts(summary: finalResponse.optimizedResume, experience: mergedDraft, skills: mergedDraft)
    }

    private func buildSectionGenerationInput(sectionName: String, sectionInstruction: String, baseInput: String, previousSections: String?) -> String {
        var sections: [String] = []
        sections.append("【三段式生成：当前模块】\n\(sectionName)")
        sections.append("【模块任务】\n\(sectionInstruction)")
        sections.append("【完整素材与策略】\n\(baseInput)")
        if let previousSections, !previousSections.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append("【已生成模块，避免重复】\n\(previousSections)")
        }
        sections.append("【输出要求】\n仍按接口 JSON 结构返回，但本轮只需重点填充当前模块相关字段；raw_markdown 可包含当前模块草稿。")
        return sections.joined(separator: "\n\n")
    }

    private func buildFinalizationInput(baseInput: String, mergedDraft: OptimizedResume) -> String {
        var sections: [String] = []
        sections.append("【三段式生成：最终整合】")
        sections.append("【完整素材与策略】\n\(baseInput)")
        if let summary = mergedDraft.summary {
            sections.append("【个人优势草稿】\n\(summary)")
        }
        if let projects = mergedDraft.projects, !projects.isEmpty {
            sections.append("【经历/项目草稿】\n\(projects.map { "\($0.title)：\($0.content)" }.joined(separator: "\n"))")
        }
        if let skills = mergedDraft.skills, !skills.isEmpty {
            sections.append("【技能草稿】\n\(skills.joined(separator: "、"))")
        }
        sections.append("【最终整合要求】\n整合成一份完整、统一风格、可投递的正式简历。保留事实边界，不虚构经历和数据。raw_markdown 必须包含完整简历。")
        return sections.joined(separator: "\n\n")
    }

    private func mergeSectionDrafts(summary: OptimizedResume, experience: OptimizedResume, skills: OptimizedResume) -> OptimizedResume {
        let summaryText = normalizedString(summary.summary) ?? normalizedString(experience.summary) ?? normalizedString(skills.summary)
        let projects = mergeProjectItems((summary.projects ?? []) + (experience.projects ?? []) + (skills.projects ?? []))
        let mergedSkills = mergeUniqueKeywords(existing: summary.skills ?? [], incoming: (experience.skills ?? []) + (skills.skills ?? []))
        let rawMarkdown = [
            normalizedString(summary.rawMarkdown),
            normalizedString(experience.rawMarkdown),
            normalizedString(skills.rawMarkdown)
        ]
            .compactMap { $0 }
            .joined(separator: "\n\n")

        return OptimizedResume(
            summary: summaryText,
            projects: projects.isEmpty ? nil : projects,
            skills: mergedSkills.isEmpty ? nil : mergedSkills,
            rawMarkdown: rawMarkdown.isEmpty ? nil : rawMarkdown
        )
    }

    private func mergeProjectItems(_ items: [ProjectItem]) -> [ProjectItem] {
        var results: [ProjectItem] = []
        for item in items {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let content = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty || !content.isEmpty else { continue }
            if let index = results.firstIndex(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
                if content.count > results[index].content.count {
                    results[index] = item
                }
            } else {
                results.append(item)
            }
        }
        return results
    }

    private func buildOutputSnapshot(from optimizedResume: OptimizedResume?) -> AIResumeWorkspaceHistoryRecord.OutputSnapshot? {
        guard let optimizedResume else { return nil }
        let projectHighlights = (optimizedResume.projects ?? []).map(\.title).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let skillKeywords = (optimizedResume.skills ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return AIResumeWorkspaceHistoryRecord.OutputSnapshot(
            markdown: optimizedResume.rawMarkdown,
            summary: normalizedString(optimizedResume.summary),
            projectHighlights: Array(projectHighlights.prefix(5)),
            skillKeywords: Array(skillKeywords.prefix(12))
        )
    }

    private func optimizationModeForCurrentContext() -> AIResumeWorkspaceHistoryRecord.OptimizationMode {
        let target = normalizedString(userProfileManager.jobIntention?.position)
        let note = normalizedString(builderNote)
        let hasTargetedContext = (target != nil && target != "未设置目标岗位") || note != nil
        return hasTargetedContext ? .targeted : .general
    }

    private func buildChangeSummary(from optimizedResume: OptimizedResume?) -> [String] {
        guard let optimizedResume else { return [] }

        var items: [String] = []
        if let summary = normalizedString(optimizedResume.summary) {
            items.append("重写了个人简介，使表达更贴近目标岗位。")
            if !summary.isEmpty {
                items.append("摘要部分已收口为更可投递的短表达。")
            }
        }
        if let projectCount = optimizedResume.projects?.count, projectCount > 0 {
            items.append("补强了 \(projectCount) 段项目/经历描述，突出岗位匹配点。")
        }
        if let skillCount = optimizedResume.skills?.count, skillCount > 0 {
            items.append("整理并强化了 \(skillCount) 个核心技能关键词。")
        }
        if let target = normalizedString(userProfileManager.jobIntention?.position) {
            items.append("整体内容已朝 \(target) 岗位方向做定向调整。")
        }
        return Array(items.prefix(4))
    }

    private func exportOptimizedResumeSnapshot(from document: ResumeDocument) -> OptimizedResume {
        let projectItems = document.sections.projects.items.map {
            ProjectItem(title: $0.name, content: $0.description)
        }
        let skillItems = document.sections.skills.technicalSkills.flatMap(\.skills)
        return OptimizedResume(
            summary: normalizedString(document.sections.summary.content),
            projects: projectItems.isEmpty ? nil : projectItems,
            skills: skillItems.isEmpty ? nil : skillItems,
            rawMarkdown: renderDocumentAsPlainText(document)
        )
    }

    private func restoreFromHistory(_ record: AIResumeWorkspaceHistoryRecord) {
        restoredHistoryRecord = record
        currentHistoryRecordId = nil
        let restored = record.toOptimizedResume()
        generatedDocument = buildResumeDocument(from: restored)
        previewPDFURL = nil
        showGeneratedPreview = false
        if let instruction = normalizedString(record.instruction) {
            builderNote = instruction
        }
        if let templateName = normalizedString(record.templateName),
           let matchedTemplate = ResumeTemplate.allCases.first(where: { $0.displayName == templateName }) {
            selectedTemplate = matchedTemplate
        }
        if record.type == .optimize {
            currentMode = .optimizeExisting
        } else {
            currentMode = .createFromProfile
        }
        refreshAgentStage()
    }

    private func buildOptimizationInput() -> String {
        var sections: [String] = []

        if let resume = selectedResume {
            sections.append("【现有简历（文件：\(resume.name)）】\n\(selectedResumeText)")
        } else if !selectedResumeText.isEmpty {
            sections.append("【现有简历】\n\(selectedResumeText)")
        }

        sections.append("【职业档案】\n\(careerProfileSummary)")
        sections.append("【求职意向】\n\(jobIntentionSummary)")
        sections.append("【版式目标】\n\(selectedTemplate.displayName)\n\(selectedTemplate.previewHeadline)")
        sections.append("【优化方向】\n\(selectedOptimizeFocus.rawValue)：\(selectedOptimizeFocus.subtitle)")
        if let note = normalizedString(builderNote) {
            sections.append("【用户备注】\n\(note)")
        }
        let supplementalNote = mergeSupplementalNote()
        if !supplementalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append("【诊断阶段补充信息】\n\(supplementalNote)")
        }
        if currentMode == .optimizeExisting, !suggestedOptimizePromptText.isEmpty {
            sections.append("【系统建议优化点】\n\(suggestedOptimizePromptText)")
        }

        return sections.joined(separator: "\n\n")
    }

    private func buildResumeDocument(from optimizedResume: OptimizedResume) -> ResumeDocument {
        let profile = careerProfileService.profile
        let intention = userProfileManager.jobIntention

        var document = ResumeDocument()
        document.currentTemplate = selectedTemplate

        let socialLinks = Dictionary(uniqueKeysWithValues: profile.socialLinks.map { ($0.key.lowercased(), $0.value) })
        document.sections.basicInfo = BasicInfoSection(
            name: normalizedString(AuthService.shared.nickname) ?? normalizedString(profile.headline) ?? "未命名候选人",
            email: normalizedString(AuthService.shared.email) ?? "",
            phone: normalizedString(AuthService.shared.phone) ?? "",
            location: normalizedString(profile.location) ?? normalizedString(intention?.workCities.first) ?? "",
            linkedIn: normalizedString(socialLinks["linkedin"]) ?? "",
            github: normalizedString(socialLinks["github"]) ?? "",
            website: normalizedString(socialLinks["website"]) ?? ""
        )

        document.sections.education.items = profile.educations.map { education in
            EducationItem(
                school: education.school,
                degree: education.degreeText.isEmpty ? education.degree : education.degreeText,
                major: education.major,
                startDate: parseYearMonth(education.startDate) ?? Date(),
                endDate: parseYearMonth(education.endDate),
                gpa: "",
                honors: [],
                description: education.description
            )
        }

        document.sections.workExperience.items = profile.experiences.map { experience in
            WorkExperienceItem(
                company: experience.company,
                position: experience.position,
                startDate: parseYearMonth(experience.startDate) ?? Date(),
                endDate: parseYearMonth(experience.endDate),
                isCurrent: experience.isCurrent,
                description: experience.description,
                achievements: experience.achievements
            )
        }

        document.sections.projects.items = buildProjectEntries(profileProjects: profile.projects, optimizedProjects: optimizedResume.projects)

        let skillValues = Array(Set((profile.skills.map(\.name) + (optimizedResume.skills ?? [])).filter { !$0.isEmpty })).sorted()
        if !skillValues.isEmpty {
            document.sections.skills.technicalSkills = [SkillCategory(name: "核心技能", skills: skillValues)]
        }
        document.sections.skills.languages = profile.languages
        document.sections.skills.certifications = profile.certifications.map { certification in
            Certification(name: certification, issuer: "", date: nil, credentialId: "")
        }

        document.sections.summary.content = normalizedString(optimizedResume.summary) ?? normalizedString(profile.bio) ?? ""
        document.sections.summary.highlights = buildSummaryHighlights(from: optimizedResume.projects)
        document.suggestedItems = SuggestionEngine.generateSuggestions(
            for: document,
            targetPosition: normalizedString(intention?.position)
        )
        document.hasUnexportedChanges = true

        return document
    }

    private func buildProjectEntries(
        profileProjects: [Project],
        optimizedProjects: [ProjectItem]?
    ) -> [ResumeProjectEntry] {
        var results: [ResumeProjectEntry] = profileProjects.map { project in
            ResumeProjectEntry(
                name: project.name,
                role: project.role,
                description: project.description,
                technologies: project.techStack,
                startDate: parseYearMonth(project.startDate) ?? Date(),
                endDate: parseYearMonth(project.endDate),
                highlights: project.highlights
            )
        }

        for project in optimizedProjects ?? [] {
            let normalizedName = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalizedName.isEmpty else { continue }
            if results.contains(where: { $0.name == normalizedName }) {
                continue
            }

            results.append(
                ResumeProjectEntry(
                    name: normalizedName,
                    role: "AI 重写",
                    description: project.content,
                    technologies: [],
                    startDate: Date(),
                    endDate: nil,
                    highlights: extractHighlights(from: project.content)
                )
            )
        }

        return results
    }

    private func buildSummaryHighlights(from projects: [ProjectItem]?) -> [String] {
        Array((projects ?? []).map(\.title).prefix(3))
    }

    private func parseYearMonth(_ value: String) -> Date? {
        guard let value = normalizedString(value) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM"
        return formatter.date(from: value)
    }

    private func extractHighlights(from text: String) -> [String] {
        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var confirmPrimaryExportAction: WorkspaceExportAction {
        previewPDFURL != nil ? .exportPDF : .saveDraft
    }

    private func appendExportConversationMessage(role: EnrichmentConversationMessage.Role, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if exportConversationMessages.last?.role == role, exportConversationMessages.last?.text == trimmed {
            return
        }
        exportConversationMessages.append(
            EnrichmentConversationMessage(role: role, text: trimmed)
        )
    }

    private func enterConfirmStageAfterReviewerPass(trigger: String) {
        currentAgentStage = .confirm
        appendExportConversationMessage(role: .system, text: "Reviewer 已通过，Agent 已切入导出前确认阶段。")
        appendExportConversationMessage(role: .agent, text: trigger)
        syncExportConversationIfNeeded()
    }

    private func syncExportConversationIfNeeded() {
        guard currentAgentStage == .confirm || currentAgentStage == .export else {
            exportConversationMessages = []
            return
        }
        guard let document = generatedDocument else {
            exportConversationMessages = []
            return
        }

        var messages: [EnrichmentConversationMessage] = [
            EnrichmentConversationMessage(
                role: .system,
                text: currentAgentStage == .export
                    ? "Agent 已完成最终输出，接下来只处理成品回看、继续微调或再次导出。"
                    : "Agent 已进入导出前确认阶段，接下来只处理投递判断、风险确认和最终输出动作。"
            ),
            EnrichmentConversationMessage(role: .reviewer, text: exportConfidenceSummary)
        ]

        if let firstRisk = exportRiskHighlights.first {
            messages.append(
                EnrichmentConversationMessage(
                    role: .agent,
                    text: "收尾提醒：\(firstRisk)"
                )
            )
        }

        if currentAgentStage == .export {
            messages.append(
                EnrichmentConversationMessage(
                    role: .agent,
                    text: previewPDFURL != nil
                        ? "成品已经落地，建议先回看 PDF 成品，确认视觉、措辞和岗位匹配度，再决定是否继续微调。"
                        : "文本稿已经落地，可以继续生成 PDF 成品，或回到工作台继续做最后一轮打磨。"
                )
            )
        } else if document.reviewerReport?.status.isApprovedForOutput == true {
            messages.append(
                EnrichmentConversationMessage(
                    role: .agent,
                    text: previewPDFURL != nil
                        ? "当前已具备导出条件，建议先看 PDF 成品，再决定直接导出还是继续微调。"
                        : "当前已具备导出条件，可以保存文本稿，或先生成 PDF 成品再做最终确认。"
                )
            )
        } else {
            messages.append(
                EnrichmentConversationMessage(
                    role: .agent,
                    text: "当前仍未解锁输出，请先处理 reviewer 风险项，不要带着问题直接导出。"
                )
            )
        }

        let existingTail = exportConversationMessages.filter { $0.role == .user || ($0.role == .agent && ($0.text.contains("导出已完成") || $0.text.contains("保存已完成") || $0.text.contains("已打开 PDF 成品预览") || $0.text.contains("先回看成品再决定是否继续改"))) || ($0.role == .reviewer && $0.text.contains("仍有待处理建议")) }
        exportConversationMessages = messages + existingTail
    }

    private var agentExportClosingSection: some View {
        agentExportClosingSection(canOutput: generatedDocument?.reviewerReport?.status.isApprovedForOutput == true)
    }

    private func agentExportClosingSection(canOutput: Bool) -> some View {
        WorkspaceSectionCard(
            title: "Agent 收尾动作",
            subtitle: "把 confirm / export 收成一条临门一脚的主会话，不让最后一步重新散掉。"
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    WorkspaceMetricPill(title: "阶段", value: currentAgentStage.title)
                    WorkspaceMetricPill(title: "导出资格", value: exportEligibilityLabel)
                    WorkspaceMetricPill(title: "已导出", value: "\(generatedDocument?.exportHistory.count ?? 0)")
                }

                Text(canOutput
                     ? "当前已进入导出前确认尾声，重点是确认成品、收口风险，然后执行最终输出。"
                     : "当前还不能进入导出尾声，先把 reviewer 风险项处理干净。")
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(canOutput ? Color(hex: "ECFDF5") : Color(hex: "FEF2F2"))
                    .cornerRadius(10)

                if canOutput {
                    HStack(spacing: 10) {
                        Button {
                            showGeneratedPreview = true
                        } label: {
                            Label("先看 PDF 成品", systemImage: "doc.text.image")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color.primaryAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color(hex: "EFF6FF"))
                                .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button {
                            requestExport(confirmPrimaryExportAction)
                        } label: {
                            Label(confirmPrimaryExportAction == .exportPDF ? "直接导出 PDF" : "直接保存文本稿", systemImage: confirmPrimaryExportAction == .exportPDF ? "square.and.arrow.up.circle.fill" : "doc.badge.plus")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    LinearGradient(
                                        colors: [Color(hex: "7C3AED"), Color(hex: "DB2777")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func requestExport(_ action: WorkspaceExportAction) {
        guard let document = generatedDocument else { return }
        guard let report = document.reviewerReport else {
            alertMessage = "当前简历还没有 AI reviewer 结果，请先完成审稿后再输出。"
            showAlert = true
            return
        }
        guard report.status.isApprovedForOutput else {
            let fixes = Array(report.mustFix.prefix(3)).joined(separator: "\n")
            alertMessage = fixes.isEmpty ? "AI reviewer 尚未通过，当前简历不能输出。" : "AI reviewer 尚未通过，当前简历不能输出。\n\n\(fixes)"
            showAlert = true
            return
        }
        let exportGate = ExportManager.shared.checkExportAllowed(suggestions: document.suggestedItems)
        if let warning = exportGate.warning, document.suggestedItems.contains(where: { $0.status == .pending }) {
            appendExportConversationMessage(role: .reviewer, text: warning)
            alertMessage = warning
            pendingExportAction = action
            showExportConfirmation = true
            return
        }
        appendExportConversationMessage(role: .user, text: action == .exportPDF ? "我确认直接导出 PDF。" : "我确认先保存文本稿。")
        executeExport(action)
    }

    private func executeExport(_ action: WorkspaceExportAction) {
        guard let document = generatedDocument else { return }

        Task {
            do {
                switch action {
                case .saveDraft:
                    let savedResume = try createDraftResume(from: document)
                    await MainActor.run {
                        finishSavingResume(savedResume, format: action.format)
                        currentAgentStage = .export
                    }
                case .exportPDF:
                    let url = try await PDFExportService.shared.exportToPDF(
                        document: document,
                        template: selectedTemplate
                    )
                    let savedResume = createPDFResume(from: url)
                    await MainActor.run {
                        finishSavingResume(savedResume, format: action.format)
                        currentAgentStage = .export
                    }
                }
            } catch {
                await MainActor.run {
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
        }
    }

    private func finishSavingResume(_ resume: Resume, format: ExportFormat) {
        guard var document = generatedDocument else { return }

        dataManager.addResume(resume)
        appendOrUpdateHistoryRecord(status: .success, optimizedResume: exportOptimizedResumeSnapshot(from: document), errorMessage: nil, outputResume: resume)

        let fileSize = resume.fileURL.flatMap { url -> Int64? in
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
                return nil
            }
            return attributes[.size] as? Int64
        }
        let record = ExportManager.shared.createExportRecord(
            format: format,
            template: selectedTemplate,
            documentVersion: document.version,
            suggestions: document.suggestedItems,
            filePath: resume.fileURL?.path,
            fileSize: fileSize,
            note: format == .pdf ? "结构化工作台导出 PDF" : "结构化工作台保存文本稿"
        )
        document.addExportRecord(record)
        generatedDocument = document
        currentAgentStage = .export
        appendExportConversationMessage(
            role: .agent,
            text: format == .pdf ? "导出已完成：PDF 已生成并保存，你可以直接回到简历库查看成品。" : "保存已完成：文本稿已进入简历库，可以继续导出 PDF 或回到工作台。"
        )
        appendExportConversationMessage(
            role: .agent,
            text: format == .pdf ? "先回看成品再决定是否继续改；如果目标岗位变化，再补一轮定向微调。" : "建议下一步直接生成 PDF 成品，再做最后一次投递视角检查。"
        )
        syncExportConversationIfNeeded()

        presentationMode.wrappedValue.dismiss()
        onComplete(resume)
    }

    private func createDraftResume(from document: ResumeDocument) throws -> Resume {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        let name = "AI结构化简历 - \(selectedTemplate.displayName) - \(formatter.string(from: timestamp))"
        let content = renderDocumentAsPlainText(document)
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsDirectory.appendingPathComponent("AI_Structured_Resume_\(UUID().uuidString).txt")

        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        return Resume(
            name: name,
            lastUpdated: timestamp,
            fileType: "TXT",
            fileSize: formatFileSize(Int64(content.utf8.count)),
            fileURL: fileURL
        )
    }

    private func createPDFResume(from fileURL: URL) -> Resume {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let fileSize = ((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0) ?? 0

        return Resume(
            name: "AI结构化简历 - \(selectedTemplate.displayName) - \(formatter.string(from: timestamp))",
            lastUpdated: timestamp,
            fileType: "PDF",
            fileSize: formatFileSize(fileSize),
            fileURL: fileURL
        )
    }

    private func renderDocumentAsPlainText(_ document: ResumeDocument) -> String {
        var lines: [String] = []

        lines.append("# \(document.sections.basicInfo.name.isEmpty ? "AI 结构化简历" : document.sections.basicInfo.name)")
        lines.append("")

        let contactParts = [
            document.sections.basicInfo.email,
            document.sections.basicInfo.phone,
            document.sections.basicInfo.location
        ].filter { !$0.isEmpty }
        if !contactParts.isEmpty {
            lines.append(contactParts.joined(separator: " | "))
            lines.append("")
        }

        if !document.sections.summary.content.isEmpty {
            lines.append("## 个人简介")
            lines.append(document.sections.summary.content)
            lines.append("")
        }

        if !document.sections.workExperience.items.isEmpty {
            lines.append("## 工作经历")
            for item in document.sections.workExperience.items {
                lines.append("### \(item.company) · \(item.position)")
                lines.append(formattedDateRange(item.startDate, item.endDate, isCurrent: item.isCurrent))
                if !item.description.isEmpty {
                    lines.append(item.description)
                }
                for achievement in item.achievements where !achievement.isEmpty {
                    lines.append("- \(achievement)")
                }
                lines.append("")
            }
        }

        if !document.sections.projects.items.isEmpty {
            lines.append("## 项目经历")
            for item in document.sections.projects.items {
                lines.append("### \(item.name)")
                if !item.role.isEmpty {
                    lines.append(item.role)
                }
                if !item.description.isEmpty {
                    lines.append(item.description)
                }
                for highlight in item.highlights where !highlight.isEmpty {
                    lines.append("- \(highlight)")
                }
                lines.append("")
            }
        }

        let skills = document.sections.skills.technicalSkills.flatMap(\.skills)
        if !skills.isEmpty {
            lines.append("## 核心技能")
            lines.append(skills.joined(separator: "、"))
            lines.append("")
        }

        lines.append("## 生成上下文")
        lines.append("- 模板类型：\(selectedTemplate.displayName)")
        lines.append("- 求职意向：\(normalizedString(userProfileManager.jobIntention?.position) ?? "未设置")")

        return lines.joined(separator: "\n")
    }

    private func makeUITestOptimizedResume() -> OptimizedResume {
        OptimizedResume(
            summary: "5 年 iOS 与 AI 求职产品经验，擅长把求职流程产品化，并能通过数据驱动优化结果。",
            projects: [
                ProjectItem(
                    title: "AI Resume Workspace",
                    content: "设计模板先行的结构化工作台，支持建议补全、可编辑摘要与 PDF 导出。"
                ),
                ProjectItem(
                    title: "Chat Agent Card Flow",
                    content: "打通欢迎语、阶段建议卡和简历动作卡，让对话可以直接进入执行闭环。"
                )
            ],
            skills: ["Swift", "SwiftUI", "Product Thinking", "Analytics"],
            rawMarkdown: """
            # AI 结构化简历

            ## 个人简介
            5 年 iOS 与 AI 求职产品经验，擅长把求职流程产品化，并能通过数据驱动优化结果。

            ## 项目经历
            - AI Resume Workspace：设计模板先行的结构化工作台，支持建议补全、可编辑摘要与 PDF 导出。
            - Chat Agent Card Flow：打通欢迎语、阶段建议卡和简历动作卡，让对话可以直接进入执行闭环。

            ## 核心技能
            Swift、SwiftUI、Product Thinking、Analytics
            """
        )
    }

    private var suggestedOptimizePromptText: String {
        guard currentMode == .optimizeExisting, !selectedResumeText.isEmpty else {
            return "当前未选择简历，暂时无法给出针对性的优化建议。"
        }

        var suggestions: [String] = []
        if selectedResumeText.count < 600 {
            suggestions.append("当前简历内容偏短，建议优先补齐项目背景、职责范围和结果数据。")
        }
        if !selectedResumeText.contains("%") && !selectedResumeText.contains("万") && !selectedResumeText.contains("人") {
            suggestions.append("结果表达偏弱，建议补充转化率、效率提升、收入/用户增长等量化指标。")
        }
        if selectedResumeText.components(separatedBy: .newlines).count < 8 {
            suggestions.append("结构层次不够明显，建议按个人简介 / 工作经历 / 项目经历 / 技能重新组织。")
        }
        if suggestions.isEmpty {
            suggestions.append("当前简历基础还可以，建议优先做 ATS 关键词对齐和表达压缩，让成品更像正式投递稿。")
        }
        suggestions.append("当前选择的方向是“\(selectedOptimizeFocus.rawValue)” ，AI 会围绕这个方向优先改写。")
        return "• " + suggestions.joined(separator: "\n• ")
    }

    private func qualityGateScore(for document: ResumeDocument) -> Int {
        let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count
        let sectionCount = document.sections.nonEmptySectionNames.count
        let summaryExists = document.sections.summary.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1
        return max(0, min(100, 55 + sectionCount * 8 + summaryExists * 6 - pendingCount * 10))
    }

    private func qualityGateSummary(document: ResumeDocument, pendingCount: Int, score: Int) -> String {
        var notes: [String] = []
        if score >= 85 {
            notes.append("当前结构完整度较高，已接近可投递状态。")
        } else if score >= 70 {
            notes.append("当前已有可用骨架，但还需要继续处理细节风险。")
        } else {
            notes.append("当前质量不稳定，建议继续补齐信息并再次让 AI 改写。")
        }
        if pendingCount > 0 {
            notes.append("还有 \(pendingCount) 条待处理建议，直接导出大概率会继续产出劣质稿。")
        }
        if document.sections.projects.items.isEmpty {
            notes.append("项目经历为空，很多岗位会直接显得信息不足。")
        }
        if document.sections.workExperience.items.isEmpty {
            notes.append("工作经历为空或过弱，需要优先补强。")
        }
        notes.append("后续可继续通过“打开 PDF 浏览页”进行人工校正或给 AI 二次指令。")
        return notes.joined(separator: "\n")
    }

    private var generatedPreviewSheet: some View {
        NavigationView {
            VStack(spacing: 0) {
                if let url = previewPDFURL {
                    QuickLookPreview(url: url)
                        .ignoresSafeArea()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.richtext")
                            .font(.system(size: 40))
                            .foregroundColor(Color.secondaryText)
                        Text("PDF 预览暂不可用")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.background)
                }

                VStack(spacing: 10) {
                    if let report = generatedDocument?.reviewerReport {
                        reviewerPreviewFooter(report)
                    }

                    Button(action: {
                        showGeneratedPreview = false
                    }) {
                        Text("回到工作台继续手动修改")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Color.primaryAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.primaryAccent.opacity(0.08))
                            .cornerRadius(10)
                    }

                    Button(action: {
                        showGeneratedPreview = false
                        activeTuneTarget = .summary
                        tuneInstruction = "请基于当前整份简历继续优化，优先解决版式表达、内容密度和可投递性问题。"
                    }) {
                        Text("给 AI 提意见继续改")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.primaryAccent)
                            .cornerRadius(10)
                    }
                }
                .padding(16)
                .background(Color.background)
            }
            .navigationBarTitle("简历预览", displayMode: .inline)
            .navigationBarItems(trailing: Button("关闭") {
                showGeneratedPreview = false
            })
        }
    }

    private func rerunReviewerAfterEdit(reason: String) -> (passed: Bool, message: String) {
        guard var document = generatedDocument else {
            return (false, "自动复审未执行：当前没有可复审的简历稿。")
        }
        let report = ResumeReviewerService.shared.review(
            document: document,
            targetJobTitle: normalizedString(userProfileManager.jobIntention?.position)
        )
        document.setReviewerReport(report)
        document.addRevision(
            ResumeRevisionRecord(
                stage: .review,
                title: reason,
                instruction: "系统自动复审",
                summary: report.summary,
                qualityScore: report.score
            )
        )
        generatedDocument = document
        refreshAgentStage()

        if report.status.isApprovedForOutput {
            return (true, "Reviewer 复审已通过：当前版本已满足输出条件，可以进入导出确认。")
        }

        let fixes = Array(report.mustFix.prefix(3))
        if fixes.isEmpty {
            return (false, "Reviewer 已重新检查当前版本，但仍未解锁导出，请继续确认剩余风险项。")
        }
        return (false, (["Reviewer 复审后仍需继续修复："] + fixes).joined(separator: "\n"))
    }

    private func iconName(for stage: GenerationStage) -> String {
        guard let generationStage else { return "circle" }
        let all = GenerationStage.allCases
        guard let currentIndex = all.firstIndex(of: generationStage), let stageIndex = all.firstIndex(of: stage) else { return "circle" }
        if stageIndex < currentIndex { return "checkmark.circle.fill" }
        if stageIndex == currentIndex { return "arrow.triangle.2.circlepath.circle.fill" }
        return "circle"
    }

    private func iconColor(for stage: GenerationStage) -> Color {
        guard let generationStage else { return Color.tertiaryText }
        let all = GenerationStage.allCases
        guard let currentIndex = all.firstIndex(of: generationStage), let stageIndex = all.firstIndex(of: stage) else { return Color.tertiaryText }
        if stageIndex < currentIndex { return Color(hex: "10B981") }
        if stageIndex == currentIndex { return Color.primaryAccent }
        return Color.tertiaryText
    }

    private func reviewerStatusBanner(_ report: ResumeReviewerReport) -> some View {
        let config = reviewerBannerConfig(for: report.status)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: config.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(config.tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 4) {
                Text(config.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Text(config.subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
            Spacer()
        }
        .padding(12)
        .background(config.background)
        .cornerRadius(10)
    }

    private func reviewerBannerConfig(for status: ResumeReviewerStatus) -> (title: String, subtitle: String, icon: String, tint: Color, background: Color) {
        switch status {
        case .passed:
            return ("已通过 AI 审稿", "当前内容已达到可输出状态，允许继续预览和导出。", "checkmark.seal.fill", Color(hex: "10B981"), Color(hex: "ECFDF5"))
        case .needsRevision:
            return ("未通过 AI 审稿", "当前还有必须修复项，系统会阻止直接输出，避免把劣质稿给用户。", "exclamationmark.triangle.fill", Color(hex: "EF4444"), Color(hex: "FEF2F2"))
        case .stale:
            return ("内容已变更，等待复审", "上一次审稿结果已经过期，需要重新由 reviewer 检查。", "arrow.triangle.2.circlepath.circle.fill", Color(hex: "6B7280"), Color(hex: "F3F4F6"))
        }
    }

    private func revisionHistoryCard(item: ResumeRevisionRecord, round: Int, isLatest: Bool, isApprovedRevision: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("第 \(round) 轮 · \(item.stage.displayName)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color.primaryAccent)
                        if isLatest {
                            historyBadge("当前版本", tint: Color(hex: "7C3AED"), background: Color(hex: "F3E8FF"))
                        }
                        if isApprovedRevision {
                            historyBadge("已通过", tint: Color(hex: "10B981"), background: Color(hex: "ECFDF5"))
                        }
                    }
                    Text(item.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                }
                Spacer()
                if let score = item.qualityScore {
                    Text("质量分 \(score)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.white)
                        .cornerRadius(8)
                }
            }

            if !item.instruction.isEmpty {
                Text("指令：\(item.instruction)")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(3)
            }

            Text(item.summary)
                .font(.system(size: 12))
                .foregroundColor(Color.primaryText)
                .lineSpacing(3)

            Text(relativeRevisionTime(item.createdAt))
                .font(.system(size: 11))
                .foregroundColor(Color.tertiaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(isLatest ? Color(hex: "FAF5FF") : Color(hex: "F8F8F8"))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isLatest ? Color(hex: "C084FC") : (isApprovedRevision ? Color(hex: "86EFAC") : Color.clear), lineWidth: isLatest || isApprovedRevision ? 1.5 : 0)
        )
        .cornerRadius(10)
    }

    private func historyBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(background)
            .cornerRadius(999)
    }

    private func relativeRevisionTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private struct ReviewFixAction: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let target: EditorTuneTarget?
        let presetInstruction: String
    }

    private func reviewFixActions(for report: ResumeReviewerReport) -> [ReviewFixAction] {
        var actions: [ReviewFixAction] = []
        let mustFix = report.mustFix.joined(separator: "\n")

        if mustFix.contains("个人简介") {
            actions.append(
                ReviewFixAction(
                    title: "去优化个人简介",
                    subtitle: "先把候选人定位、优势和岗位匹配说清楚。",
                    target: .summary,
                    presetInstruction: "请重写个人简介，明确候选人定位、核心优势和与目标岗位的匹配度。"
                )
            )
        }
        if mustFix.contains("工作经历") {
            let target = generatedDocument?.sections.workExperience.items.first.map { EditorTuneTarget.workExperience($0.id) }
            actions.append(
                ReviewFixAction(
                    title: "去补强工作经历",
                    subtitle: "优先补职责范围、业务结果和量化指标。",
                    target: target,
                    presetInstruction: "请强化这段工作经历，补充职责范围、关键动作、业务结果和量化指标。"
                )
            )
        }
        if mustFix.contains("项目经历") {
            let target = generatedDocument?.sections.projects.items.first.map { EditorTuneTarget.project($0.id) }
            actions.append(
                ReviewFixAction(
                    title: "去补项目经历",
                    subtitle: "用项目证明能力，不要只剩抽象描述。",
                    target: target,
                    presetInstruction: "请补强项目经历，增加项目背景、个人职责、关键动作和业务结果。"
                )
            )
        }
        if mustFix.contains("技能") || mustFix.contains("ATS") {
            actions.append(
                ReviewFixAction(
                    title: "去补技能关键词",
                    subtitle: "把核心技能和目标岗位关键词补齐。",
                    target: .skills,
                    presetInstruction: "请补充更贴近目标岗位的技能关键词，并优化技能分组表达。"
                )
            )
        }
        if mustFix.contains("量化") {
            let target = generatedDocument?.sections.workExperience.items.first.map { EditorTuneTarget.workExperience($0.id) }
            actions.append(
                ReviewFixAction(
                    title: "去补量化成果",
                    subtitle: "把结果从空话改成指标。",
                    target: target,
                    presetInstruction: "请把这段经历改成有量化成果的表达，补充增长、效率、成本或规模指标。"
                )
            )
        }
        return deduplicatedFixActions(actions)
    }

    private func deduplicatedFixActions(_ actions: [ReviewFixAction]) -> [ReviewFixAction] {
        var seen: Set<String> = []
        return actions.filter { action in
            guard !seen.contains(action.title) else { return false }
            seen.insert(action.title)
            return true
        }
    }

    private func reviewerFixActionSection(report: ResumeReviewerReport) -> some View {
        let actions = reviewFixActions(for: report)
        return VStack(alignment: .leading, spacing: 8) {
            Text("快速修复入口")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(hex: "2563EB"))

            ForEach(actions) { action in
                Button {
                    showGeneratedPreview = false
                    if let target = action.target {
                        activeTuneTarget = target
                        tuneInstruction = action.presetInstruction
                    } else {
                        alertMessage = "当前还没有可直接微调的目标内容，请先在工作台补齐对应模块。"
                        showAlert = true
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.forward.app")
                            .foregroundColor(Color.primaryAccent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(action.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            Text(action.subtitle)
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(3)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(hex: "EFF6FF"))
                    .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    private func reviewerPreviewFooter(_ report: ResumeReviewerReport) -> some View {
        let config = reviewerBannerConfig(for: report.status)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: config.icon)
                .foregroundColor(config.tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 4) {
                Text(config.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Text(report.status.isApprovedForOutput
                     ? "当前预览已通过审稿，可以继续导出或保存。"
                     : "当前预览仅供检查，尚未满足输出条件，请先返回工作台修正。")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
            Spacer()
        }
        .padding(12)
        .background(config.background)
        .cornerRadius(10)
    }

    private func reviewerListBlock(title: String, items: [String], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(tint)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 6) {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                        .padding(.top, 6)
                    Text(item)
                        .font(.system(size: 12))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(3)
                }
            }
        }
    }

    private func normalizedString(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    private func formattedDateRange(_ startDate: Date, _ endDate: Date?, isCurrent: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        let start = formatter.string(from: startDate)
        if isCurrent {
            return "\(start) - 至今"
        }
        guard let endDate else {
            return start
        }
        return "\(start) - \(formatter.string(from: endDate))"
    }

    private func formatFileSize(_ size: Int64) -> String {
        if size < 1024 {
            return "\(size) B"
        } else if size < 1024 * 1024 {
            let sizeInKB = Double(size) / 1024.0
            return String(format: "%.1f KB", sizeInKB)
        } else {
            let sizeInMB = Double(size) / (1024.0 * 1024.0)
            return String(format: "%.1f MB", sizeInMB)
        }
    }
}

private struct ResumeTemplatePreviewCard: View {
    let template: ResumeTemplate
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    ResumeTemplateMiniCanvas(template: template)
                        .frame(width: 108, height: 152)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(template.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.primaryText)
                                Text(template.previewHeadline)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondaryText)
                                    .lineSpacing(3)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(isSelected ? .primaryAccent : .tertiaryText)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("适用场景")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondaryText)
                            Text(template.recommendedFor)
                                .font(.system(size: 12))
                                .foregroundColor(.primaryText)
                                .lineSpacing(3)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("你最终会看到的效果")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.secondaryText)
                            ForEach(template.previewSections.prefix(3), id: \.self) { line in
                                HStack(alignment: .top, spacing: 6) {
                                    Circle()
                                        .fill(Color.primaryAccent)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 6)
                                    Text(line)
                                        .font(.system(size: 12))
                                        .foregroundColor(.primaryText)
                                        .lineSpacing(3)
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("示例预览")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondaryText)
                    Text(template.previewSnippet)
                        .font(.system(size: 12))
                        .foregroundColor(.primaryText)
                        .lineSpacing(4)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white)
                        .cornerRadius(8)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.primaryAccent.opacity(0.08) : Color(hex: "F5F5F5"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.primaryAccent : Color.clear, lineWidth: 1.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PlainButtonStyle())
    }
}

private struct ResumeTemplateMiniCanvas: View {
    let template: ResumeTemplate

    private var accent: Color {
        switch template {
        case .professional:
            return Color(hex: "6366F1")
        case .internetResults:
            return Color(hex: "EC4899")
        case .campus:
            return Color(hex: "0EA5E9")
        case .senior:
            return Color(hex: "F59E0B")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 6)
                .fill(accent.opacity(0.9))
                .frame(width: template == .senior ? 52 : 42, height: 8)

            HStack(alignment: .top, spacing: 8) {
                if template == .senior {
                    VStack(alignment: .leading, spacing: 6) {
                        pill(width: 34)
                        pill(width: 28)
                        pill(width: 30)
                    }
                    .frame(width: 38)
                }

                VStack(alignment: .leading, spacing: 6) {
                    line(width: 62)
                    line(width: 54)
                    line(width: 68)

                    sectionBlock(rows: template == .campus ? [62, 54, 58, 50] : [64, 58, 52])
                    sectionBlock(rows: template == .internetResults ? [70, 66, 48] : [60, 46, 56])

                    if template != .campus {
                        sectionBlock(rows: template == .professional ? [52, 42] : [58, 44])
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.black.opacity(0.06), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 4)
    }

    private func line(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.black.opacity(0.08))
            .frame(width: width, height: 6)
    }

    private func pill(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(accent.opacity(0.18))
            .frame(width: width, height: 18)
    }

    private func sectionBlock(rows: [CGFloat]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            RoundedRectangle(cornerRadius: 4)
                .fill(accent.opacity(0.18))
                .frame(width: 30, height: 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, rowWidth in
                line(width: rowWidth)
            }
        }
    }
}

private struct AIResumeSelectionRow: View {
    let resume: Resume
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .primaryAccent : .tertiaryText)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(resume.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.primaryText)
                            .lineLimit(1)

                        if resume.isDefault {
                            Text("默认")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primaryAccent.opacity(0.1))
                                .foregroundColor(.primaryAccent)
                                .cornerRadius(4)
                        }
                    }

                    Text("\(resume.fileType.uppercased()) · \(resume.fileSize)")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }

                Spacer()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.primaryAccent.opacity(0.08) : Color(hex: "F5F5F5"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.primaryAccent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

private struct WorkspaceSectionCard<Content: View>: View {
    let title: String
    let subtitle: String
    let content: Content

    init(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text(subtitle)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.tertiaryBackground)
        .cornerRadius(12)
    }
}

private struct WorkspaceInputField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.secondaryText)
            TextField("请输入\(title)", text: $text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

private struct WorkspaceMultilineField: View {
    let title: String
    @Binding var text: String
    let minHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.secondaryText)
            TextEditor(text: $text)
                .frame(minHeight: minHeight)
                .padding(8)
                .background(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.black.opacity(0.06), lineWidth: 1)
                )
                .cornerRadius(8)
        }
    }
}

private struct WorkspaceInfoCard: View {
    let title: String
    let subtitle: String
    let contentText: String

    var bodyView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color.primaryText)

            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }

            Text(contentText)
                .font(.system(size: 13))
                .foregroundColor(Color.primaryText)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(hex: "F8F8F8"))
        .cornerRadius(10)
    }

    var body: some View {
        bodyView
    }
}

private struct WorkspaceMetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color.primaryText)
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Color.secondaryText)
        }
        .frame(minWidth: 72)
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Color(hex: "F8F8F8"))
        .cornerRadius(10)
    }
}

private struct FlexibleTagView: View {
    let tags: [String]

    var body: some View {
        HStack {
            Text(tags.joined(separator: "、"))
                .font(.system(size: 13))
                .foregroundColor(Color.primaryText)
                .lineSpacing(4)
            Spacer()
        }
        .padding(12)
        .background(Color(hex: "F8F8F8"))
        .cornerRadius(10)
    }
}

struct ResumeTemplateBuilderView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeTemplateBuilderView(onComplete: { _ in })
            .environmentObject(DataManager())
    }
}

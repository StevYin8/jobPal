import SwiftUI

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
    @State private var builderNote = ""
    @State private var selectedOptimizeFocus: OptimizeFocus = .balanced
    @State private var previewPDFURL: URL?
    @State private var showGeneratedPreview = false
    @State private var generationStage: GenerationStage?
    @State private var generationStageMessage = ""
    @State private var showTemplateGallery = false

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


    private enum GenerationStage: String, CaseIterable, Identifiable {
        case preparing = "准备上下文"
        case optimizing = "生成首稿"
        case reviewing = "AI 审稿"
        case rendering = "生成预览"

        var id: String { rawValue }

        var detail: String {
            switch self {
            case .preparing:
                return "正在读取职业档案、求职意向和当前简历。"
            case .optimizing:
                return "AI 正在生成结构化简历初稿。"
            case .reviewing:
                return "AI reviewer 正在做质量检验与风险审稿。"
            case .rendering:
                return "正在生成 PDF 预览，马上就能浏览成品。"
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

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    headerSection
                    modeSelectionSection
                    templateSelectionSection
                    generationReadinessSection
                    if currentMode == .optimizeExisting {
                        resumeSelectionSection
                        optimizeStrategySection
                    } else {
                        careerProfileSection
                        jobIntentionSection
                        optimizeStrategySection
                    }
                    generateButton
                    if isProcessing {
                        progressSection
                    }

                    if generatedDocument != nil {
                        reviewerGateSection
                        qualityGateSection
                        revisionHistorySection
                        generatedPreviewEntrySection
                        workspaceOverviewSection
                        basicInfoSection
                        educationSection
                        summaryEditorSection
                        experienceSection
                        projectsSection
                        skillsSection
                        suggestionEntrySection
                        exportActionSection
                    }

                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("AI 简历工作台", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                    onComplete(nil)
                },
                trailing: Button(generatedDocument == nil ? "建议补充项" : "查看建议") {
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
                refreshRemoteProfile()
            }
            .onChange(of: currentMode) { mode in
                if mode == .optimizeExisting {
                    bootstrapLocalData()
                }
            }
            .onChange(of: dataManager.resumes) { _ in
                if selectedResume == nil {
                    bootstrapLocalData()
                }
            }
            .onChange(of: selectedTemplate) { template in
                updateDocument { document in
                    document.currentTemplate = template
                }
            }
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

    private var templateSelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("选择简历版式")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)

                    Text("这里选的是最终 PDF 的视觉版式和模块组织方式。先看成品，再决定用哪套模板。")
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
            subtitle: "明确告诉你为什么现在能生成，或者还差哪一步。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: canGenerate ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(canGenerate ? Color(hex: "10B981") : Color(hex: "F59E0B"))
                    Text(canGenerate ? "当前条件已满足，可以直接生成。" : generationBlockingMessage)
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

    private var optimizeStrategySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(currentMode == .optimizeExisting ? "优化策略" : "生成策略")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text(currentMode == .optimizeExisting ? "你可以先写备注、选优化方向，再生成。生成后还能继续给 AI 提意见反复改。" : "新建简历也支持指定风格方向，避免一次性吐出不可用内容。")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)

            VStack(alignment: .leading, spacing: 8) {
                Text("优化方向")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color.primaryText)

                ForEach(OptimizeFocus.allCases) { focus in
                    Button(action: { selectedOptimizeFocus = focus }) {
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
            Button(action: generateResume) {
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
                HStack {
                    WorkspaceMetricPill(title: "待处理", value: "\(pendingCount)")
                    WorkspaceMetricPill(title: "已处理", value: "\(resolvedCount)")
                    Spacer()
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
                    .padding(.top, 8)
                }
                .accessibilityIdentifier("resume_workspace_suggestion_button")
            }
            .padding(.horizontal, 16)
        )
    }

    private var exportActionSection: some View {
        guard let document = generatedDocument else {
            return AnyView(EmptyView())
        }

        let canOutput = document.reviewerReport?.status.isApprovedForOutput == true

        return AnyView(
            VStack(spacing: 12) {
                if !canOutput {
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
                    Text(canOutput ? "保存文本稿到简历库" : "等待 AI reviewer 通过后再保存")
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
                        Image(systemName: canOutput ? "doc.richtext" : "lock.doc")
                        Text(canOutput ? "导出 PDF 并保存" : "等待 AI reviewer 通过后再导出 PDF")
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

            WorkspaceMultilineField(
                title: "告诉 AI 你想怎么改",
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
                    Text(isTuningSection ? "AI 微调中..." : "开始微调")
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
            return document.sections.workExperience.items.first(where: { $0.id == id })?.description ?? ""
        case .project(let id):
            return document.sections.projects.items.first(where: { $0.id == id })?.description ?? ""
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
                    isTuningSection = false
                    activeTuneTarget = nil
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
        currentMode = selectedResumeId != nil ? .optimizeExisting : .createFromProfile
    }

    private func bootstrapLocalData() {
        guard currentMode == .optimizeExisting else { return }
        guard selectedResume == nil else { return }

        if let defaultResume = dataManager.getDefaultResume() {
            selectResume(defaultResume)
            return
        }

        if let firstResume = dataManager.resumes.first {
            selectResume(firstResume)
        }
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

    private func selectResume(_ resume: Resume) {
        selectedResumeId = resume.id

        if let extractedText = ResumeTextExtractor.shared.extractText(from: resume), !extractedText.isEmpty {
            selectedResumeText = extractedText
        } else {
            selectedResumeText = ""
            alertMessage = "无法读取所选简历内容，请确认文件有效（建议使用可复制文字的 PDF/TXT）。"
            showAlert = true
        }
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
                    generationStage = .optimizing
                    generationStageMessage = currentMode == .optimizeExisting ? "AI 正在优化已有简历..." : "AI 正在生成新简历..."
                }

                if JobPalUITestConfiguration.isResumeFlowEnabled, JobPalUITestConfiguration.shouldMockAIResult {
                    optimizedResume = makeUITestOptimizedResume()
                } else {
                    let response = try await AIService.shared.optimizeResumeWithTemplate(
                        resumeText: buildOptimizationInput(),
                        targetJobTitle: normalizedString(userProfileManager.jobIntention?.position),
                        template: selectedTemplate.rawValue,
                        language: "zh",
                        tone: "professional"
                    )
                    optimizedResume = response.optimizedResume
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
                    alertMessage = error.errorDescription ?? "简历生成失败，请稍后重试"
                    showAlert = true
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    generationStage = nil
                    generationStageMessage = ""
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
        }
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
            alertMessage = warning
            pendingExportAction = action
            showExportConfirmation = true
            return
        }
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
                    }
                case .exportPDF:
                    let url = try await PDFExportService.shared.exportToPDF(
                        document: document,
                        template: selectedTemplate
                    )
                    let savedResume = createPDFResume(from: url)
                    await MainActor.run {
                        finishSavingResume(savedResume, format: action.format)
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

    private func rerunReviewerAfterEdit(reason: String) {
        guard var document = generatedDocument else { return }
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

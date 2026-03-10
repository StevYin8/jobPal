import SwiftUI

struct AIResumeBuilderView: View {
    enum EntryMode {
        case optimizeExisting
        case createFromProfile

        var title: String {
            switch self {
            case .optimizeExisting:
                return "AI 简历优化"
            case .createFromProfile:
                return "AI 新建简历"
            }
        }

        var resumeTitle: String {
            switch self {
            case .optimizeExisting:
                return "现有简历文件（必选）"
            case .createFromProfile:
                return "现有简历文件（可选）"
            }
        }

        var resumeHint: String {
            switch self {
            case .optimizeExisting:
                return "请选择你已经上传的简历文件，AI 会直接基于该文件进行优化"
            case .createFromProfile:
                return "可选：选择现有简历作为参考；不选择也可从职业档案直接生成"
            }
        }
    }

    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var dataManager: DataManager

    @StateObject private var careerProfileService = CareerProfileService.shared
    @StateObject private var userProfileManager = UserProfileManager.shared

    @State private var isProcessing = false
    @State private var isLoadingRemoteProfile = false
    @State private var selectedResumeId: UUID?
    @State private var selectedResumeText = ""
    @State private var selectedTargetJobId: UUID?
    @State private var showAddResumeSheet = false

    @State private var showUpgradePrompt = false
    @State private var showSubscriptionUpgrade = false
    @State private var showAlert = false
    @State private var alertMessage = ""

    @State private var showResultPreview = false
    @State private var generatedOptimizedResume: OptimizedResume?
    @State private var useRawMarkdown = true
    @State private var adoptSummary = true
    @State private var adoptProjects = true
    @State private var adoptSkills = true
    @State private var selectedSaveFormat: AIResumeSaveFormat = .markdown
    @State private var lastInputStats = AIResumeInputStats.empty
    @State private var showAutoSwitchedModeHint = false

    @State private var builderNote = UserDefaults.standard.string(forKey: "ai_resume_builder_note_v1") ?? ""
    @State private var editableDraft = AIResumeEditableDraft()
    @State private var isEditingSectionTitle = false
    @State private var isEditingSummary = false
    @State private var isEditingProjects = false
    @State private var isEditingSkills = false

    @State private var showParseProfileSheet = false
    @State private var parsedProfileDraft: ResumeProfileParseDraft?
    @State private var parseMergeSelection = ResumeProfileMergeSelection()
    @State private var parseEditedHeadline = ""
    @State private var parseEditedBio = ""
    @State private var parseEditedLocation = ""
    @State private var parseEditedSkillsText = ""

    @State private var showHistorySheet = false
    @State private var historyRecords: [AIResumeHistoryRecord] = []

    private let historyStorageKey = "ai_resume_optimization_history_v2"
    private let initialEntryMode: EntryMode
    @State private var currentMode: EntryMode

    var onComplete: (Resume?) -> Void

    init(entryMode: EntryMode = .optimizeExisting, onComplete: @escaping (Resume?) -> Void) {
        self.initialEntryMode = entryMode
        self._currentMode = State(initialValue: entryMode)
        self.onComplete = onComplete
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    taskCardSection
                    inputPreparationSection
                    noteSection
                    resultSection
                }
                .padding(.top, 16)
                .padding(.bottom, 90)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .safeAreaInset(edge: .bottom) {
                fixedActionBar
            }
            .navigationBarTitle("AI 简历助手", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                    onComplete(nil)
                },
                trailing: Button("历史记录") {
                    showHistorySheet = true
                }
            )
            .alert(isPresented: $showAlert) {
                Alert(
                    title: Text("提示"),
                    message: Text(alertMessage),
                    dismissButton: .default(Text("确定"))
                )
            }
            .sheet(isPresented: $showUpgradePrompt) {
                UpgradePromptView(
                    title: "需要升级到专业版",
                    message: "AI 简历功能需要专业版订阅才能使用",
                    onUpgrade: {
                        showUpgradePrompt = false
                        showSubscriptionUpgrade = true
                    },
                    onCancel: {
                        showUpgradePrompt = false
                    }
                )
            }
            .sheet(isPresented: $showSubscriptionUpgrade) {
                NavigationView {
                    SubscriptionUpgradeView()
                        .environmentObject(dataManager)
                }
            }
            .sheet(isPresented: $showResultPreview) {
                resultPreviewSheet
            }
            .sheet(isPresented: $showHistorySheet) {
                historySheet
            }
            .sheet(isPresented: $showAddResumeSheet) {
                AddResumeView(existingResume: nil) { newResume in
                    if let newResume {
                        dataManager.addResume(newResume)
                        selectResume(newResume)
                        parseUploadedResumeForProfile(newResume)
                    }
                }
            }
            .sheet(isPresented: $showParseProfileSheet) {
                parseProfileReviewSheet
            }
            .onAppear {
                checkSubscriptionStatus()
                applyInitialModeRules()
                bootstrapLocalData()
                refreshRemoteProfile()
                loadHistory()
            }
            .onChange(of: dataManager.resumes) { _ in
                if selectedResume == nil {
                    bootstrapLocalData()
                }
                if dataManager.resumes.isEmpty && currentMode != .createFromProfile {
                    currentMode = .createFromProfile
                    showAutoSwitchedModeHint = true
                }
            }
            .onChange(of: selectedResumeId) { newValue in
                currentMode = AIResumeModePolicy.mode(hasSelectedResume: newValue != nil)
            }
            .onChange(of: builderNote) { newValue in
                UserDefaults.standard.set(newValue, forKey: "ai_resume_builder_note_v1")
            }
        }
    }

    private var taskCardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AI 简历助手")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Spacer()
                Text(canGenerate ? "就绪" : "待补充")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(canGenerate ? Color.green : Color(hex: "FF8C42"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((canGenerate ? Color.green : Color(hex: "FF8C42")).opacity(0.12))
                    .cornerRadius(10)
            }

            Text("本次目标：生成结构清晰、可直接投递的岗位定向简历")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)

            Text("当前模式：\(currentMode == .optimizeExisting ? "优化" : "新建") · \(AIResumeModePolicy.statusText(for: currentMode))")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.secondaryAccent)

            HStack(spacing: 10) {
                Button(action: { showAddResumeSheet = true }) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                        Text("上传简历并解析职业档案")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.secondaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.secondaryAccent.opacity(0.12))
                    .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())

                Spacer()
            }

            if showAutoSwitchedModeHint {
                Text("检测到当前无简历文件，已自动切换为「从职业档案新建」模式")
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryAccent)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primaryAccent.opacity(0.08))
                    .cornerRadius(8)
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .cornerRadius(14)
        .padding(.horizontal, 16)
    }

    private var inputPreparationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("输入准备区")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            readinessChipsSection
            targetJobSection
            careerProfileSection
            jobIntentionSection
            resumeSelectionSection
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .cornerRadius(14)
        .padding(.horizontal, 16)
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("需求备注区（可选）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            TextEditor(text: $builderNote)
                .font(.system(size: 14))
                .frame(minHeight: 96)
                .padding(8)
                .background(Color(hex: "F5F5F5"))
                .cornerRadius(10)
                .overlay(alignment: .topLeading) {
                    if builderNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("告诉 AI 你的特别要求（可选）。例如：突出管理经验 / 语气更专业 / 重点投产品经理")
                            .font(.system(size: 13))
                            .foregroundColor(Color.tertiaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                    }
                }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .cornerRadius(14)
        .padding(.horizontal, 16)
    }

    private var resultSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("AI 生成结果区")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            if !canGenerate {
                Text("当前模式未满足生成条件，请先根据上方状态补全必填项。")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "FF8C42"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(hex: "FFF7ED"))
                    .cornerRadius(8)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("本次送模内容统计")
                    .font(.system(size: 13, weight: .medium))
                Text("字符数：\(lastInputStats.inputChars) · 页数：\(lastInputStats.resumePages) · 分段数：\(lastInputStats.inputChunks) · 截断：\(lastInputStats.truncated ? "是" : "否")")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                Text("风险评分：\(String(format: "%.2f", lastInputStats.riskScore))")
                    .font(.system(size: 12))
                    .foregroundColor(lastInputStats.riskScore >= 0.7 ? Color.red : Color.secondaryText)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "F5F5F5"))
            .cornerRadius(8)

            if generatedOptimizedResume == nil {
                Text("尚未生成结果。完成输入后点击底部主按钮生成。")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("结果摘要")
                        .font(.system(size: 13, weight: .medium))
                    Text(editableDraft.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（暂无摘要）" : editableDraft.summary)
                        .font(.system(size: 12))
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(3)
                        .lineLimit(5)

                    HStack(spacing: 10) {
                        Button("查看分段 diff") {
                            showResultPreview = true
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)

                        Button("局部编辑结果") {
                            showResultPreview = true
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: "F8F8F8"))
                .cornerRadius(8)
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .cornerRadius(14)
        .padding(.horizontal, 16)
    }

    private var readinessChipsSection: some View {
        HStack(spacing: 8) {
            if careerProfileMissing {
                NavigationLink(destination: CareerProfileView()) {
                    statusChip("去完善职业档案", color: Color(hex: "F59E0B"))
                }
                .buttonStyle(PlainButtonStyle())
            }

            if jobIntentionMissing {
                NavigationLink(destination: JobIntentionEditView()) {
                    statusChip("去完善求职意向", color: Color(hex: "F59E0B"))
                }
                .buttonStyle(PlainButtonStyle())
            }

            if dataManager.resumes.isEmpty {
                Button(action: {
                    showAddResumeSheet = true
                }) {
                    statusChip("去上传简历", color: Color(hex: "F59E0B"))
                }
            }
        }
    }

    private func statusChip(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.14))
            .cornerRadius(12)
    }

    private var fixedActionBar: some View {
        VStack(spacing: 8) {
            if !generationBlockingReasons.isEmpty {
                Text("生成前请先完善：\(generationBlockingReasons.joined(separator: "；"))")
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button(action: generateResume) {
                    HStack {
                        if isProcessing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        } else {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 18))
                        }

                        Text(isProcessing ? "正在生成中..." : AIResumeModePolicy.actionTitle(for: currentMode, hasGeneratedResult: generatedOptimizedResume != nil))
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

                Button(action: exportPDFDirectly) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.richtext")
                        Text("导出 PDF")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(generatedOptimizedResume == nil ? Color.gray : Color.secondaryAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 14)
                    .background(Color.secondaryAccent.opacity(generatedOptimizedResume == nil ? 0.08 : 0.15))
                    .cornerRadius(12)
                }
                .disabled(generatedOptimizedResume == nil || isProcessing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    private var targetJobSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("目标岗位（可选）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text("可选择已有职位，自动注入岗位名称和 JD 信息进行定向优化")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            if availableTargetJobs.isEmpty {
                Text("暂无可选职位，将按通用模式优化")
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(8)
            } else {
                Menu {
                    Button("不指定目标岗位") {
                        selectedTargetJobId = nil
                    }
                    ForEach(availableTargetJobs) { job in
                        Button("\(job.position) @ \(job.companyName)") {
                            selectedTargetJobId = job.id
                        }
                    }
                } label: {
                    HStack {
                        Text(selectedTargetJobLabel)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(8)
                }

                if let selectedTargetJob {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("已选择：\(selectedTargetJob.position) @ \(selectedTargetJob.companyName)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        Text("JD 注入：\(selectedTargetJob.description?.isEmpty == false ? "是" : "否（将仅注入岗位名称）")")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(hex: "F8F8F8"))
                    .cornerRadius(8)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var careerProfileSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("职业档案（自动读取）")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Spacer()

                if careerProfileMissing {
                    NavigationLink(destination: CareerProfileView()) {
                        Text("去完善职业档案")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.secondaryAccent)
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                if isLoadingRemoteProfile {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }

            Text("自动读取你在职业档案中填写的信息")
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
            HStack {
                Text("求职意向（自动读取）")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Spacer()

                if jobIntentionMissing {
                    NavigationLink(destination: JobIntentionEditView()) {
                        Text("去完善求职意向")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.secondaryAccent)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }

            Text("自动读取你已设置的目标岗位、城市、行业、薪资等信息")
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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("简历选择")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Spacer()

                Button(action: {
                    showAddResumeSheet = true
                }) {
                    Text("去上传简历")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)
                }
            }

            Text("选择“无”将走 AI 新建；选择已有简历将走 AI 优化")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            VStack(spacing: 10) {
                AIResumeBuilderNoneSelectionRow(isSelected: selectedResumeId == nil) {
                    selectNoResume()
                }

                if dataManager.resumes.isEmpty {
                    Text("还没有简历文件。你可以直接基于职业档案新建，也可以先上传简历再优化。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                } else {
                    ForEach(dataManager.resumes) { resume in
                        AIResumeBuilderSelectionRow(
                            resume: resume,
                            isSelected: selectedResumeId == resume.id
                        ) {
                            selectResume(resume)
                        }
                    }
                }
            }

            Text(currentMode == .optimizeExisting ? "将基于该简历进行优化" : "将基于职业档案和求职意向新建简历")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.secondaryAccent)
                .padding(.top, 2)

            if !selectedResumeText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("简历内容预览")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryText)

                    Text(String(selectedResumeText.prefix(220)) + (selectedResumeText.count > 220 ? "..." : ""))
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

    private func diffSection(title: String, original: String, optimized: String, adopted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(adopted ? "已采纳" : "已忽略")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(adopted ? Color.green : Color.secondaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background((adopted ? Color.green : Color.gray).opacity(0.12))
                    .cornerRadius(8)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("原文")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondaryText)
                Text(original.isEmpty ? "（空）" : original)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "F3F4F6"))
            .cornerRadius(8)

            VStack(alignment: .leading, spacing: 4) {
                Text("优化")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color.secondaryText)
                Text(optimized.isEmpty ? "（空）" : optimized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryText)
                    .lineSpacing(3)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "ECFDF5"))
            .cornerRadius(8)
        }
    }

    private var resultPreviewSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("优化结果预览")
                        .font(.system(size: 22, weight: .bold))

                    if let selectedTargetJob {
                        Text("目标岗位：\(selectedTargetJob.position) @ \(selectedTargetJob.companyName)")
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("本次送模内容统计")
                            .font(.system(size: 15, weight: .semibold))
                        Text("字符数：\(lastInputStats.inputChars) · 页数：\(lastInputStats.resumePages) · 分段数：\(lastInputStats.inputChunks) · 截断：\(lastInputStats.truncated ? "是" : "否")")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                        Text("风险评分：\(String(format: "%.2f", lastInputStats.riskScore))")
                            .font(.system(size: 12))
                            .foregroundColor(lastInputStats.riskScore >= 0.7 ? .red : Color.secondaryText)
                    }
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("采纳策略")
                            .font(.system(size: 16, weight: .semibold))
                        Toggle("优先使用完整优化稿（raw markdown）", isOn: $useRawMarkdown)
                            .disabled(generatedOptimizedResume?.rawMarkdown?.isEmpty ?? true)
                        if !useRawMarkdown {
                            Toggle("采纳个人简介", isOn: $adoptSummary)
                            Toggle("采纳项目经历", isOn: $adoptProjects)
                            Toggle("采纳核心技能", isOn: $adoptSkills)
                        }
                    }
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("局部编辑")
                                .font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Button(isEditingSectionTitle ? "完成标题编辑" : "编辑模块标题") {
                                isEditingSectionTitle.toggle()
                                useRawMarkdown = false
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.secondaryAccent)
                        }

                        if isEditingSectionTitle {
                            TextField("简介标题", text: $editableDraft.sectionTitles.summary)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            TextField("项目标题", text: $editableDraft.sectionTitles.projects)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            TextField("技能标题", text: $editableDraft.sectionTitles.skills)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                        }

                        Button(isEditingSummary ? "完成简介编辑" : "编辑个人简介") {
                            isEditingSummary.toggle()
                            useRawMarkdown = false
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)

                        if isEditingSummary {
                            TextEditor(text: $editableDraft.summary)
                                .frame(minHeight: 90)
                                .padding(8)
                                .background(Color(hex: "F5F5F5"))
                                .cornerRadius(8)
                        }

                        Button(isEditingProjects ? "完成项目编辑" : "编辑项目经历") {
                            isEditingProjects.toggle()
                            useRawMarkdown = false
                            if editableDraft.projects.isEmpty,
                               let generatedProjects = generatedOptimizedResume?.projects {
                                editableDraft.projects = generatedProjects.map { AIEditableResumeProject(title: $0.title, content: $0.content) }
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)

                        if isEditingProjects {
                            ForEach($editableDraft.projects) { $project in
                                VStack(spacing: 8) {
                                    TextField("项目标题", text: $project.title)
                                        .textFieldStyle(RoundedBorderTextFieldStyle())
                                    TextEditor(text: $project.content)
                                        .frame(minHeight: 70)
                                        .padding(8)
                                        .background(Color(hex: "F5F5F5"))
                                        .cornerRadius(8)
                                }
                                .padding(.bottom, 6)
                            }

                            Button("新增项目模块") {
                                editableDraft.projects.append(AIEditableResumeProject())
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color.secondaryAccent)
                        }

                        Button(isEditingSkills ? "完成技能编辑" : "编辑核心技能") {
                            isEditingSkills.toggle()
                            useRawMarkdown = false
                            if editableDraft.skillsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               let generatedSkills = generatedOptimizedResume?.skills {
                                editableDraft.skillsText = generatedSkills.joined(separator: "、")
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)

                        if isEditingSkills {
                            TextField("技能（顿号或逗号分隔）", text: $editableDraft.skillsText)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                        }
                    }
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("保存格式")
                            .font(.system(size: 16, weight: .semibold))
                        Picker("保存格式", selection: $selectedSaveFormat) {
                            ForEach(AIResumeSaveFormat.allCases, id: \.self) { format in
                                Text(format.displayName)
                                    .tag(format)
                                    .disabled(!format.isAvailable)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                    .padding(12)
                    .background(Color(hex: "F5F5F5"))
                    .cornerRadius(10)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Diff 视图（原文 vs 优化）")
                            .font(.system(size: 16, weight: .semibold))

                        diffSection(
                            title: "Summary",
                            original: originalSummaryForDiff,
                            optimized: optimizedSummaryForDiff,
                            adopted: useRawMarkdown || adoptSummary
                        )

                        diffSection(
                            title: "Projects",
                            original: originalProjectsForDiff,
                            optimized: optimizedProjectsForDiff,
                            adopted: useRawMarkdown || adoptProjects
                        )

                        diffSection(
                            title: "Skills",
                            original: originalSkillsForDiff,
                            optimized: optimizedSkillsForDiff,
                            adopted: useRawMarkdown || adoptSkills
                        )

                        if useRawMarkdown {
                            diffSection(
                                title: "Full Markdown",
                                original: String(buildOptimizationInput().prefix(400)),
                                optimized: String((generatedOptimizedResume?.rawMarkdown ?? "").prefix(400)),
                                adopted: true
                            )
                        }
                    }
                    .padding(12)
                    .background(Color(hex: "F8F8F8"))
                    .cornerRadius(10)
                }
                .padding(16)
            }
            .navigationBarTitle("结果预览", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    showResultPreview = false
                },
                trailing: Button("保存") {
                    saveGeneratedResume()
                }
                .disabled(!selectedSaveFormat.isAvailable)
            )
        }
    }

    private var historySheet: some View {
        NavigationView {
            List {
                if historyRecords.isEmpty {
                    Text("暂无历史记录")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(historyRecords) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.title)
                                .font(.system(size: 15, weight: .semibold))
                            Text("\(item.createdAtText) · \(item.saveFormat.displayName)")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            HStack {
                                Button("恢复预览") {
                                    restoreFromHistory(item)
                                }
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Color.secondaryAccent)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .onDelete(perform: deleteHistory)
                }
            }
            .navigationBarTitle("历史记录", displayMode: .inline)
            .navigationBarItems(
                leading: Button("关闭") {
                    showHistorySheet = false
                },
                trailing: Button("清空") {
                    historyRecords.removeAll()
                    persistHistory()
                }
                .disabled(historyRecords.isEmpty)
            )
        }
    }

    private var availableTargetJobs: [Job] {
        dataManager.jobs
            .filter { !$0.isArchived }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var selectedTargetJob: Job? {
        guard let selectedTargetJobId else { return nil }
        return availableTargetJobs.first(where: { $0.id == selectedTargetJobId })
    }

    private var selectedTargetJobLabel: String {
        guard let selectedTargetJob else { return "不指定目标岗位（通用优化）" }
        return "\(selectedTargetJob.position) @ \(selectedTargetJob.companyName)"
    }

    private var selectedResume: Resume? {
        guard let selectedResumeId else { return nil }
        return dataManager.resumes.first(where: { $0.id == selectedResumeId })
    }

    private var canGenerate: Bool {
        switch currentMode {
        case .optimizeExisting:
            return selectedResume != nil && !selectedResumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .createFromProfile:
            return hasAnyCreationContext
        }
    }

    private var hasAnyCreationContext: Bool {
        !careerProfileMissing || !jobIntentionMissing || !selectedResumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var careerProfileMissing: Bool {
        !hasCareerProfileContent(careerProfileService.profile)
    }

    private var jobIntentionMissing: Bool {
        !(userProfileManager.jobIntention?.hasAnyContent ?? false)
    }

    private var generationBlockingReasons: [String] {
        var reasons: [String] = []

        if careerProfileMissing {
            reasons.append("职业档案信息不完整，建议先补充。")
        }

        if jobIntentionMissing {
            reasons.append("求职意向缺失，建议先完善目标岗位和城市。")
        }

        switch currentMode {
        case .optimizeExisting:
            if selectedResume == nil || selectedResumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                reasons.append("需要先选择并成功读取一份简历文件。")
            }
        case .createFromProfile:
            if !hasAnyCreationContext {
                reasons.append("至少补充职业档案、求职意向或上传一份可读取简历后再生成。")
            }
        }

        return reasons
    }

    private var originalSummaryForDiff: String {
        if let resume = selectedResume {
            return "来源简历：\(resume.name)"
        }
        return "无现有简历，基于职业档案与求职意向生成"
    }

    private var optimizedSummaryForDiff: String {
        generatedOptimizedResume?.summary ?? "（无）"
    }

    private var originalProjectsForDiff: String {
        selectedResumeText.isEmpty ? "（无可提取项目文本）" : String(selectedResumeText.prefix(180))
    }

    private var optimizedProjectsForDiff: String {
        guard let projects = generatedOptimizedResume?.projects, !projects.isEmpty else { return "（无）" }
        return projects.map { "\($0.title)：\($0.content)" }.joined(separator: "\n")
    }

    private var originalSkillsForDiff: String {
        let skills = careerProfileService.profile.skills.map(\.name).filter { !$0.isEmpty }
        return skills.isEmpty ? "（无）" : skills.joined(separator: "、")
    }

    private var optimizedSkillsForDiff: String {
        let skills = generatedOptimizedResume?.skills ?? []
        return skills.isEmpty ? "（无）" : skills.joined(separator: "、")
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

    private func bootstrapLocalData() {
        if let selectedResumeId,
           dataManager.resumes.contains(where: { $0.id == selectedResumeId }) {
            return
        }

        selectNoResume()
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

    private func applyInitialModeRules() {
        currentMode = initialEntryMode
        selectNoResume()
        if dataManager.resumes.isEmpty {
            currentMode = .createFromProfile
            showAutoSwitchedModeHint = true
        }
    }

    private func selectNoResume() {
        selectedResumeId = nil
        selectedResumeText = ""
        currentMode = .createFromProfile
    }

    private func selectResume(_ resume: Resume) {
        selectedResumeId = resume.id
        currentMode = .optimizeExisting

        let fileExtension = resume.fileURL?.pathExtension.lowercased() ?? ""
        if !fileExtension.isEmpty && !ResumeTextExtractor.isSupportedForAI(fileExtension: fileExtension) {
            selectedResumeText = ""
            alertMessage = "当前仅支持 PDF / TXT 参与 AI 优化。请上传可解析格式文件。"
            showAlert = true
            return
        }

        if let extractedText = ResumeTextExtractor.shared.extractText(from: resume), !extractedText.isEmpty {
            selectedResumeText = extractedText
        } else {
            selectedResumeText = ""
            alertMessage = "无法读取所选简历内容，请确认文件有效（建议使用可复制文字的 PDF/TXT）。"
            showAlert = true
        }
    }

    private func generateResume() {
        let generateStart = Date()
        guard canGenerate else {
            alertMessage = generationBlockingReasons.first ?? "请先完善必要信息后再生成"
            showAlert = true
            AIResumeTelemetry.shared.record(stage: "precheck", durationMs: 0, errorCode: "PRECHECK_MISSING_REQUIRED")
            return
        }

        isProcessing = true
        AIResumeTelemetry.shared.record(stage: "precheck", durationMs: 0, errorCode: nil)

        Task {
            do {
                let extractStart = Date()
                let payload = buildOptimizationPayload()
                await MainActor.run {
                    lastInputStats = payload.stats
                }
                AIResumeTelemetry.shared.record(stage: "resume_extract", durationMs: Int(Date().timeIntervalSince(extractStart) * 1000), errorCode: nil)

                if payload.stats.riskScore >= 0.95 {
                    throw AIServiceError.invalidInput("检测到高风险输入，请清理异常指令文本后重试")
                }

                let apiStart = Date()
                let response = try await AIService.shared.optimizeResume(
                    resumeText: payload.prompt,
                    targetJobTitle: normalizedString(selectedTargetJob?.position) ?? normalizedString(userProfileManager.jobIntention?.position),
                    targetJdText: normalizedString(selectedTargetJob?.description),
                    language: "zh",
                    tone: "professional"
                )
                AIResumeTelemetry.shared.record(stage: "api_roundtrip", durationMs: Int(Date().timeIntervalSince(apiStart) * 1000), errorCode: nil)

                let validateStart = Date()
                var optimized = response.optimizedResume

                if !isOptimizedOutputValid(optimized) {
                    AIResumeTelemetry.shared.record(stage: "result_validate", durationMs: Int(Date().timeIntervalSince(validateStart) * 1000), errorCode: "OUTPUT_SCHEMA_INVALID")

                    let retryApiStart = Date()
                    let retryResponse = try await AIService.shared.optimizeResume(
                        resumeText: payload.prompt + "\n\n【输出要求】请确保返回完整结构，至少包含 raw_markdown 或 summary/projects/skills 三者中的两个。",
                        targetJobTitle: normalizedString(selectedTargetJob?.position) ?? normalizedString(userProfileManager.jobIntention?.position),
                        targetJdText: normalizedString(selectedTargetJob?.description),
                        language: "zh",
                        tone: "professional"
                    )
                    AIResumeTelemetry.shared.record(stage: "api_roundtrip_retry", durationMs: Int(Date().timeIntervalSince(retryApiStart) * 1000), errorCode: nil)

                    if isOptimizedOutputValid(retryResponse.optimizedResume) {
                        optimized = retryResponse.optimizedResume
                    } else {
                        optimized = buildFallbackOptimizedResume()
                        AIResumeTelemetry.shared.record(stage: "result_validate", durationMs: Int(Date().timeIntervalSince(validateStart) * 1000), errorCode: "OUTPUT_FALLBACK_USED")
                    }
                }

                await MainActor.run {
                    generatedOptimizedResume = optimized
                    editableDraft = AIResumeEditableDraft(optimized: optimized)
                    useRawMarkdown = !(optimized.rawMarkdown?.isEmpty ?? true)
                    adoptSummary = optimized.summary?.isEmpty == false
                    adoptProjects = !(optimized.projects?.isEmpty ?? true)
                    adoptSkills = !(optimized.skills?.isEmpty ?? true)
                    selectedSaveFormat = .markdown
                    isProcessing = false
                    showResultPreview = true
                }

                AIResumeTelemetry.shared.record(stage: "preview_render", durationMs: Int(Date().timeIntervalSince(generateStart) * 1000), errorCode: nil)
            } catch let error as AIServiceError {
                let mappedError = mapGenerationErrorCode(error)
                AIResumeTelemetry.shared.record(stage: "api_roundtrip", durationMs: Int(Date().timeIntervalSince(generateStart) * 1000), errorCode: mappedError)

                await MainActor.run {
                    isProcessing = false
                    alertMessage = error.errorDescription ?? "简历优化失败，请稍后重试"
                    showAlert = true
                    if error.isRateLimitError || error.isPermissionDeniedError {
                        showUpgradePrompt = true
                    }
                }
            } catch {
                AIResumeTelemetry.shared.record(stage: "api_roundtrip", durationMs: Int(Date().timeIntervalSince(generateStart) * 1000), errorCode: "NETWORK_TIMEOUT")
                await MainActor.run {
                    isProcessing = false
                    alertMessage = error.localizedDescription
                    showAlert = true
                }
            }
        }
    }

    private func buildOptimizationInput() -> String {
        buildOptimizationPayload().prompt
    }

    private func buildOptimizationPayload() -> AIResumeInputPayload {
        let cleanedResume = sanitizeInputText(selectedResumeText)
        let chunks = AIResumeInputChunkPolicy.splitText(cleanedResume)
        let usedChunks = Array(chunks.prefix(AIResumeInputChunkPolicy.maxChunks))
        let truncated = chunks.count > AIResumeInputChunkPolicy.maxChunks

        let resumePages = selectedResume.map { ResumeTextExtractor.shared.estimatedPageCount(from: $0) } ?? 0
        let riskSource = [cleanedResume, normalizedString(selectedTargetJob?.description) ?? ""].joined(separator: "\n")
        let riskScore = AIResumeInputSecurityPolicy.riskScore(in: riskSource)

        var sections: [String] = []
        sections.append("【模式】\n\(currentMode == .optimizeExisting ? "优化已有简历" : "从职业档案新建简历")")

        if let resume = selectedResume, !cleanedResume.isEmpty {
            let chunkBody = usedChunks.enumerated().map { index, chunk in
                "[Chunk \(index + 1)/\(usedChunks.count)]\n\(chunk)"
            }.joined(separator: "\n\n")
            sections.append("【现有简历（文件：\(resume.name)）】\n\(chunkBody)")
        } else if !cleanedResume.isEmpty {
            sections.append("【现有简历】\n\(cleanedResume)")
        } else if currentMode == .createFromProfile {
            sections.append("【现有简历】\n当前用户暂无可读取简历文件，请基于职业档案与求职意向生成首版简历。")
        }

        sections.append("【职业档案】\n\(careerProfileSummary)")
        sections.append("【求职意向】\n\(jobIntentionSummary)")

        if let note = normalizedString(builderNote) {
            sections.append("【需求备注】\n\(sanitizeInputText(note))")
        }

        if let selectedTargetJob {
            sections.append("【目标岗位】\n职位：\(selectedTargetJob.position)\n公司：\(selectedTargetJob.companyName)\n地点：\(selectedTargetJob.location ?? "未提供")\n薪资：\(selectedTargetJob.salary)")
            if let jd = normalizedString(selectedTargetJob.description) {
                sections.append("【目标岗位JD】\n\(sanitizeInputText(jd))")
            }
        }

        sections.append("【送模统计】\ninput_chars=\(cleanedResume.count)\ninput_chunks=\(usedChunks.count)\ntruncated=\(truncated)\nresume_pages=\(resumePages)\nrisk_score=\(String(format: "%.2f", riskScore))")

        let stats = AIResumeInputStats(
            inputChars: cleanedResume.count,
            inputChunks: usedChunks.count,
            truncated: truncated,
            resumePages: resumePages,
            riskScore: riskScore
        )

        return AIResumeInputPayload(prompt: sections.joined(separator: "\n\n"), stats: stats)
    }

    private func sanitizeInputText(_ text: String) -> String {
        let withoutControlChars = text.unicodeScalars.filter {
            if CharacterSet.controlCharacters.contains($0) {
                return $0 == "\n" || $0 == "\t"
            }
            return true
        }
        return String(String.UnicodeScalarView(withoutControlChars)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isOptimizedOutputValid(_ optimized: OptimizedResume) -> Bool {
        if let raw = normalizedString(optimized.rawMarkdown), !raw.isEmpty {
            return true
        }

        var validModuleCount = 0
        if let summary = normalizedString(optimized.summary), !summary.isEmpty {
            validModuleCount += 1
        }
        if let projects = optimized.projects, !projects.isEmpty {
            validModuleCount += 1
        }
        if let skills = optimized.skills, !skills.isEmpty {
            validModuleCount += 1
        }

        return validModuleCount >= 2
    }

    private func buildFallbackOptimizedResume() -> OptimizedResume {
        let profileHeadline = normalizedString(careerProfileService.profile.headline) ?? "候选人"
        let intentionPosition = normalizedString(userProfileManager.jobIntention?.position) ?? "目标岗位"
        let fallbackSummary = "\(profileHeadline) 方向，面向 \(intentionPosition) 进行首版简历生成。建议后续结合真实项目成果进一步增强量化结果。"

        let fallbackProjects = [
            ProjectItem(
                title: "项目经历（待补充）",
                content: "请补充与你目标岗位最相关的 1-2 个项目，建议包含：背景、你的职责、可量化成果。"
            )
        ]

        let fallbackSkills = ["沟通协作", "问题拆解", "持续学习"]

        let fallbackMarkdown = """
        # AI 生成简历（兜底稿）

        ## 个人简介
        \(fallbackSummary)

        ## 项目经历
        ### 项目经历（待补充）
        请补充与你目标岗位最相关的 1-2 个项目，建议包含：背景、你的职责、可量化成果。

        ## 核心技能
        \(fallbackSkills.joined(separator: "、"))
        """

        return OptimizedResume(
            summary: fallbackSummary,
            projects: fallbackProjects,
            skills: fallbackSkills,
            rawMarkdown: fallbackMarkdown
        )
    }

    private func mapGenerationErrorCode(_ error: AIServiceError) -> String {
        switch error {
        case .rateLimitExceeded:
            return "RATE_LIMIT_EXCEEDED"
        case .permissionDenied:
            return "PERMISSION_DENIED"
        case .invalidInput:
            return "INVALID_INPUT"
        case .modelError:
            return "MODEL_ERROR"
        case .outputSchemaInvalid:
            return "OUTPUT_SCHEMA_INVALID"
        case .outputEmpty:
            return "OUTPUT_EMPTY"
        case .outputParseFailed:
            return "OUTPUT_PARSE_FAILED"
        case .networkError:
            return "NETWORK_TIMEOUT"
        case .decodingError, .invalidResponse:
            return "OUTPUT_PARSE_FAILED"
        case .serverError:
            return "MODEL_ERROR"
        case .unknown:
            return "UNKNOWN"
        }
    }

    private func buildAdoptedResumeTextPreview() -> String {
        guard let optimized = generatedOptimizedResume else { return "暂无可预览内容" }
        return buildAdoptedResumeText(from: optimized, generatedAt: Date(), formatter: DateFormatter())
    }

    private func saveGeneratedResume() {
        guard let generatedOptimizedResume else {
            alertMessage = "没有可保存的优化结果"
            showAlert = true
            AIResumeTelemetry.shared.record(stage: "save_file", durationMs: 0, errorCode: "OUTPUT_EMPTY")
            return
        }

        guard selectedSaveFormat.isAvailable else {
            alertMessage = "当前格式暂不支持，请选择 Markdown 或 TXT"
            showAlert = true
            AIResumeTelemetry.shared.record(stage: "save_file", durationMs: 0, errorCode: "SAVE_FORMAT_UNAVAILABLE")
            return
        }

        let saveStart = Date()
        do {
            let generatedResume = try createGeneratedResume(from: generatedOptimizedResume)
            appendHistoryRecord(from: generatedOptimizedResume)
            AIResumeTelemetry.shared.record(stage: "save_file", durationMs: Int(Date().timeIntervalSince(saveStart) * 1000), errorCode: nil)
            showResultPreview = false
            presentationMode.wrappedValue.dismiss()
            onComplete(generatedResume)
        } catch {
            AIResumeTelemetry.shared.record(stage: "save_file", durationMs: Int(Date().timeIntervalSince(saveStart) * 1000), errorCode: "SAVE_IO_ERROR")
            alertMessage = error.localizedDescription
            showAlert = true
        }
    }

    private func createGeneratedResume(from optimizedResume: OptimizedResume) throws -> Resume {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        let name = "AI优化简历 - \(formatter.string(from: timestamp))"
        let content = buildAdoptedResumeText(from: optimizedResume, generatedAt: timestamp, formatter: formatter)

        if selectedSaveFormat == .pdf {
            let pdfDocument = buildPDFDocument(fileName: "AI_Resume_\(UUID().uuidString)")
            guard let pdfURL = AIResumePDFTemplateService.shared.generatePDF(document: pdfDocument) else {
                throw NSError(domain: "AIResumeBuilder", code: 1001, userInfo: [NSLocalizedDescriptionKey: "PDF 导出失败，请稍后重试"])
            }

            return Resume(
                name: name,
                lastUpdated: timestamp,
                fileType: "PDF",
                fileSize: PDFExportService.shared.getFileSize(at: pdfURL),
                fileURL: pdfURL
            )
        }

        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let ext = AIResumeSaveFormatPolicy.fileExtension(for: selectedSaveFormat)
        let fileType = AIResumeSaveFormatPolicy.fileTypeLabel(for: selectedSaveFormat)
        let fileName = "AI_Resume_\(UUID().uuidString).\(ext)"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)

        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        return Resume(
            name: name,
            lastUpdated: timestamp,
            fileType: fileType,
            fileSize: formatFileSize(Int64(content.utf8.count)),
            fileURL: fileURL
        )
    }

    private func buildAdoptedResumeText(from optimizedResume: OptimizedResume, generatedAt: Date, formatter: DateFormatter) -> String {
        if useRawMarkdown,
           let rawMarkdown = normalizedString(optimizedResume.rawMarkdown),
           !rawMarkdown.isEmpty,
           !editableDraft.hasStructuredContent {
            return rawMarkdown
        }

        var lines: [String] = []
        lines.append("# AI 简历")
        lines.append("")

        let summaryTitle = editableDraft.sectionTitles.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "个人简介" : editableDraft.sectionTitles.summary
        let projectTitle = editableDraft.sectionTitles.projects.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "项目经历" : editableDraft.sectionTitles.projects
        let skillsTitle = editableDraft.sectionTitles.skills.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "核心技能" : editableDraft.sectionTitles.skills

        if adoptSummary {
            let summary = normalizedString(editableDraft.summary) ?? normalizedString(optimizedResume.summary)
            if let summary, !summary.isEmpty {
                lines.append("## \(summaryTitle)")
                lines.append(summary)
                lines.append("")
            }
        }

        if adoptProjects {
            let projects = !editableDraft.projects.isEmpty
                ? editableDraft.projects.map { ProjectItem(title: $0.title, content: $0.content) }
                : (optimizedResume.projects ?? [])
            if !projects.isEmpty {
                lines.append("## \(projectTitle)")
                for project in projects {
                    let title = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let content = project.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    lines.append("### \(title.isEmpty ? "项目" : title)")
                    lines.append(content)
                    lines.append("")
                }
            }
        }

        if adoptSkills {
            let skills = !editableDraft.skills.isEmpty ? editableDraft.skills : (optimizedResume.skills ?? [])
            if !skills.isEmpty {
                lines.append("## \(skillsTitle)")
                lines.append(skills.joined(separator: "、"))
                lines.append("")
            }
        }

        lines.append("## 生成上下文")
        if let resume = selectedResume {
            lines.append("- 来源简历：\(resume.name)")
        } else {
            lines.append("- 来源：职业档案新建")
        }
        if let selectedTargetJob {
            lines.append("- 目标岗位：\(selectedTargetJob.position) @ \(selectedTargetJob.companyName)")
        } else {
            lines.append("- 目标岗位：\(normalizedString(userProfileManager.jobIntention?.position) ?? "未设置")")
        }
        if let note = normalizedString(builderNote) {
            lines.append("- 备注：\(note)")
        }
        lines.append("- 生成时间：\(formatter.string(from: generatedAt))")
        lines.append("- 保存格式：\(selectedSaveFormat.displayName)")

        return lines.joined(separator: "\n")
    }

    private func exportPDFDirectly() {
        guard generatedOptimizedResume != nil else {
            alertMessage = "请先生成内容后再导出 PDF"
            showAlert = true
            return
        }

        selectedSaveFormat = .pdf
        saveGeneratedResume()
    }

    private func buildPDFDocument(fileName: String) -> AIResumePDFDocument {
        let auth = AuthService.shared
        let candidateName = normalizedString(auth.nickname) ?? normalizedString(userProfileManager.userName) ?? "候选人"
        let contactLine = [auth.phone, auth.email]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        let targetTitle = selectedTargetJob.map { "\($0.position) @ \($0.companyName)" } ?? (normalizedString(userProfileManager.jobIntention?.position) ?? "目标岗位")

        let summary = normalizedString(editableDraft.summary)
            ?? normalizedString(generatedOptimizedResume?.summary)
            ?? normalizedString(careerProfileService.profile.bio)
            ?? ""

        let projectItems: [String] = {
            if !editableDraft.projects.isEmpty {
                return editableDraft.projects.map { item in
                    let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let content = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    return "\(title.isEmpty ? "项目" : title)：\(content)"
                }
            }
            if let projects = generatedOptimizedResume?.projects, !projects.isEmpty {
                return projects.map { "\($0.title)：\($0.content)" }
            }
            return careerProfileService.profile.projects.prefix(3).map { project in
                let role = project.role.trimmingCharacters(in: .whitespacesAndNewlines)
                if role.isEmpty {
                    return project.name
                }
                return "\(project.name)（\(role)）"
            }
        }()

        let experienceItems = careerProfileService.profile.experiences.prefix(4).map { exp in
            let company = exp.company.trimmingCharacters(in: .whitespacesAndNewlines)
            let role = exp.position.trimmingCharacters(in: .whitespacesAndNewlines)
            let desc = exp.description.trimmingCharacters(in: .whitespacesAndNewlines)
            return [company, role, desc].filter { !$0.isEmpty }.joined(separator: " · ")
        }

        let educationItems = careerProfileService.profile.educations.prefix(3).map { edu in
            [edu.school, edu.major, edu.degreeText].filter { !$0.isEmpty }.joined(separator: " · ")
        }

        return AIResumePDFDocument(
            fileName: fileName,
            candidateName: candidateName,
            targetTitle: targetTitle,
            contactLine: contactLine,
            summaryTitle: editableDraft.sectionTitles.summary,
            summary: summary,
            experienceItems: experienceItems,
            projectTitle: editableDraft.sectionTitles.projects,
            projectItems: projectItems,
            skillsTitle: editableDraft.sectionTitles.skills,
            skillsLine: editableDraft.skills.joined(separator: "、"),
            educationItems: educationItems
        )
    }

    private func parseUploadedResumeForProfile(_ resume: Resume) {
        guard let text = ResumeTextExtractor.shared.extractText(from: resume), !text.isEmpty else { return }

        let draft = ResumeProfileParser.parse(text: text, sourceResumeName: resume.name)
        guard !draft.isEmpty else { return }

        parsedProfileDraft = draft
        parseMergeSelection = ResumeProfileMergeSelection.recommended(current: careerProfileService.profile, draft: draft)
        parseEditedHeadline = draft.headline
        parseEditedBio = draft.bio
        parseEditedLocation = draft.location
        parseEditedSkillsText = draft.skills.joined(separator: "、")
        showParseProfileSheet = true
    }

    private func applyParsedProfileDraft() {
        guard var draft = parsedProfileDraft else { return }
        draft.headline = parseEditedHeadline.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.bio = parseEditedBio.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.location = parseEditedLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.skills = parseEditedSkillsText
            .replacingOccurrences(of: "、", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let merged = ResumeProfileParser.merge(draft: draft, into: careerProfileService.profile, selection: parseMergeSelection)
        careerProfileService.profile = merged
        careerProfileService.saveToLocal()
        Task { _ = await careerProfileService.saveProfile() }

        showParseProfileSheet = false
    }

    private var parseProfileReviewSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let draft = parsedProfileDraft {
                        Text("已从简历《\(draft.sourceResumeName)》解析职业档案（\(draft.languageHint)）")
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)

                        if !draft.contactSummary.isEmpty {
                            Text("基础信息：\(draft.contactSummary.joined(separator: " · "))")
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        }

                        Group {
                            Toggle("应用基础信息（标题/简介/地点）", isOn: $parseMergeSelection.applyBasicInfo)
                            TextField("职业标题", text: $parseEditedHeadline)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            TextField("所在城市", text: $parseEditedLocation)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            TextEditor(text: $parseEditedBio)
                                .frame(minHeight: 80)
                                .padding(8)
                                .background(Color(hex: "F5F5F5"))
                                .cornerRadius(8)
                        }

                        Group {
                            Toggle("应用技能补充", isOn: $parseMergeSelection.applySkills)
                            TextField("技能（用顿号或逗号分隔）", text: $parseEditedSkillsText)
                                .textFieldStyle(RoundedBorderTextFieldStyle())

                            Toggle("应用教育经历补充（\(draft.educations.count) 条）", isOn: $parseMergeSelection.applyEducations)
                            Toggle("应用工作经历补充（\(draft.experiences.count) 条）", isOn: $parseMergeSelection.applyExperiences)
                            Toggle("应用项目经历补充（\(draft.projects.count) 条）", isOn: $parseMergeSelection.applyProjects)
                        }
                    } else {
                        Text("暂无可确认的解析结果")
                            .foregroundColor(Color.secondaryText)
                    }
                }
                .padding(16)
            }
            .navigationBarTitle("解析职业档案确认", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    showParseProfileSheet = false
                },
                trailing: Button("保存") {
                    applyParsedProfileDraft()
                }
                .disabled(parsedProfileDraft == nil)
            )
        }
    }

    private func appendHistoryRecord(from optimizedResume: OptimizedResume) {
        let projectItems = (optimizedResume.projects ?? []).map {
            AIResumeHistoryRecord.ProjectSnapshot(title: $0.title, content: $0.content)
        }

        let record = AIResumeHistoryRecord(
            id: UUID(),
            createdAt: Date(),
            title: selectedTargetJob?.position ?? normalizedString(userProfileManager.jobIntention?.position) ?? "通用优化",
            saveFormat: selectedSaveFormat,
            summary: optimizedResume.summary,
            projects: projectItems,
            skills: optimizedResume.skills ?? [],
            rawMarkdown: optimizedResume.rawMarkdown
        )

        historyRecords.insert(record, at: 0)
        if historyRecords.count > 30 {
            historyRecords = Array(historyRecords.prefix(30))
        }
        persistHistory()
    }

    private func restoreFromHistory(_ record: AIResumeHistoryRecord) {
        let restored = record.toOptimizedResume()
        generatedOptimizedResume = restored
        editableDraft = AIResumeEditableDraft(optimized: restored)
        selectedSaveFormat = record.saveFormat
        useRawMarkdown = !(record.rawMarkdown?.isEmpty ?? true)
        adoptSummary = !(record.summary?.isEmpty ?? true)
        adoptProjects = !record.projects.isEmpty
        adoptSkills = !record.skills.isEmpty
        showHistorySheet = false
        showResultPreview = true
    }

    private func deleteHistory(at offsets: IndexSet) {
        historyRecords.remove(atOffsets: offsets)
        persistHistory()
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: historyStorageKey) else { return }
        do {
            historyRecords = try JSONDecoder().decode([AIResumeHistoryRecord].self, from: data)
        } catch {
            historyRecords = []
        }
    }

    private func persistHistory() {
        do {
            let data = try JSONEncoder().encode(historyRecords)
            UserDefaults.standard.set(data, forKey: historyStorageKey)
        } catch {
            print("⚠️ failed to persist AI resume history: \(error)")
        }
    }

    private func normalizedString(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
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

private struct AIResumeBuilderSelectionRow: View {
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

private struct AIResumeBuilderNoneSelectionRow: View {
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .primaryAccent : .tertiaryText)

                VStack(alignment: .leading, spacing: 3) {
                    Text("不使用现有简历（新建）")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Text("基于职业档案与求职意向直接生成")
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

private struct AIResumeHistoryRecord: Codable, Identifiable {
    struct ProjectSnapshot: Codable {
        let title: String
        let content: String
    }

    let id: UUID
    let createdAt: Date
    let title: String
    let saveFormat: AIResumeSaveFormat
    let summary: String?
    let projects: [ProjectSnapshot]
    let skills: [String]
    let rawMarkdown: String?

    var createdAtText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: createdAt)
    }

    func toOptimizedResume() -> OptimizedResume {
        OptimizedResume(
            summary: summary,
            projects: projects.map { ProjectItem(title: $0.title, content: $0.content) },
            skills: skills,
            rawMarkdown: rawMarkdown
        )
    }
}

private struct AIResumeTelemetryEvent: Codable {
    let ts: Date
    let stage: String
    let durationMs: Int
    let errorCode: String?
}

private final class AIResumeTelemetry {
    static let shared = AIResumeTelemetry()
    private let storageKey = "ai_resume_generate_stage_events_v1"

    private init() {}

    func record(stage: String, durationMs: Int, errorCode: String?) {
        var events = loadEvents()
        let event = AIResumeTelemetryEvent(ts: Date(), stage: stage, durationMs: durationMs, errorCode: errorCode)
        events.insert(event, at: 0)
        if events.count > 200 {
            events = Array(events.prefix(200))
        }
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadEvents() -> [AIResumeTelemetryEvent] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([AIResumeTelemetryEvent].self, from: data)) ?? []
    }
}

struct AIResumeBuilderView_Previews: PreviewProvider {
    static var previews: some View {
        AIResumeBuilderView(entryMode: .optimizeExisting, onComplete: { _ in })
            .environmentObject(DataManager())
    }
}

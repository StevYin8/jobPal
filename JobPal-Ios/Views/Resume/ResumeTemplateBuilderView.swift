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
    
    @State private var showUpgradePrompt = false
    @State private var showAlert = false
    @State private var alertMessage = ""

    var onComplete: (Resume?) -> Void

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    headerSection
                    templateSelectionSection
                    careerProfileSection
                    jobIntentionSection
                    resumeSelectionSection
                    generateButton
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("AI 简历工作台", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                    onComplete(nil)
                },
                trailing: Button("历史记录") {
                    // TODO: 历史记录页
                }
                .disabled(true)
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
                        // TODO: 导航到订阅页面
                    },
                    onCancel: {
                        showUpgradePrompt = false
                    }
                )
            }
            .onAppear {
                checkSubscriptionStatus()
                bootstrapLocalData()
                refreshRemoteProfile()
            }
            .onChange(of: dataManager.resumes) { _ in
                if selectedResume == nil {
                    bootstrapLocalData()
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AI 简历工作台")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(Color.primaryText)

            Text("模板先行、结构化生成、可补全项目经历、可持续编辑、可切换模板、可反复导出 PDF")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var templateSelectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("选择简历模板")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text("先选择模板，再准备内容，AI 会按模板结构生成简历")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(ResumeTemplate.allCases, id: \.self) { template in
                    ResumeTemplateCard(
                        template: template,
                        isSelected: selectedTemplate == template
                    ) {
                        selectedTemplate = template
                    }
                }
            }
            .padding(.horizontal, -8)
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
            Text("求职意向（自动读取）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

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
            Text("现有简历文件（可选）")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text("可选择已有简历文件作为内容来源，也可以从零开始创建")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)

            if dataManager.resumes.isEmpty {
                Text("还没有简历文件，将基于职业档案和求职意向创建新简历")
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

    private var generateButton: some View {
        Button(action: generateResume) {
            HStack {
                if isProcessing {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 18))
                }

                Text(isProcessing ? "正在生成中..." : "生成简历")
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
        .padding(.horizontal, 16)
    }

    private var selectedResume: Resume? {
        guard let selectedResumeId else { return nil }
        return dataManager.resumes.first(where: { $0.id == selectedResumeId })
    }

    private var canGenerate: Bool {
        !careerProfileSummary.contains("未读取到完整职业档案") || 
        !jobIntentionSummary.contains("未读取到求职意向") ||
        (!selectedResumeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
        guard selectedResume == nil else { return }

        if let defaultResume = dataManager.getDefaultResume() {
            selectResume(defaultResume)
            return
        }

        if let firstResume = dataManager.resumes.first {
            selectResume(firstResume)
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
            alertMessage = "请先完善职业档案或求职意向，或选择有效的简历文件"
            showAlert = true
            return
        }

        isProcessing = true

        Task {
            do {
                let response = try await AIService.shared.optimizeResumeWithTemplate(
                    resumeText: buildOptimizationInput(),
                    targetJobTitle: normalizedString(userProfileManager.jobIntention?.position),
                    template: selectedTemplate.rawValue,
                    language: "zh",
                    tone: "professional"
                )

                let generatedResume = try createGeneratedResume(from: response.optimizedResume)

                await MainActor.run {
                    isProcessing = false
                    presentationMode.wrappedValue.dismiss()
                    onComplete(generatedResume)
                }
            } catch let error as AIServiceError {
                await MainActor.run {
                    isProcessing = false
                    alertMessage = error.errorDescription ?? "简历生成失败，请稍后重试"
                    showAlert = true
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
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
        } else {
            sections.append("【现有简历】\n\(selectedResumeText)")
        }

        sections.append("【职业档案】\n\(careerProfileSummary)")
        sections.append("【求职意向】\n\(jobIntentionSummary)")

        return sections.joined(separator: "\n\n")
    }

    private func createGeneratedResume(from optimizedResume: OptimizedResume) throws -> Resume {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        let name = "AI生成简历 - \(selectedTemplate.displayName) - \(formatter.string(from: timestamp))"
        let content = buildOptimizedResumeText(from: optimizedResume, generatedAt: timestamp, formatter: formatter)

        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileName = "AI_Resume_\(UUID().uuidString).txt"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)

        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        return Resume(
            name: name,
            lastUpdated: timestamp,
            fileType: "TXT",
            fileSize: formatFileSize(Int64(content.utf8.count)),
            fileURL: fileURL
        )
    }

    private func buildOptimizedResumeText(from optimizedResume: OptimizedResume, generatedAt: Date, formatter: DateFormatter) -> String {
        if let rawMarkdown = normalizedString(optimizedResume.rawMarkdown), !rawMarkdown.isEmpty {
            return rawMarkdown
        }

        var lines: [String] = []
        lines.append("# AI 生成简历")
        lines.append("")

        if let summary = normalizedString(optimizedResume.summary), !summary.isEmpty {
            lines.append("## 个人简介")
            lines.append(summary)
            lines.append("")
        }

        if let projects = optimizedResume.projects, !projects.isEmpty {
            lines.append("## 项目经历")
            for project in projects {
                lines.append("### \(project.title)")
                lines.append(project.content)
                lines.append("")
            }
        }

        if let skills = optimizedResume.skills, !skills.isEmpty {
            lines.append("## 核心技能")
            lines.append(skills.joined(separator: "、"))
            lines.append("")
        }

        lines.append("## 生成上下文")
        lines.append("- 模板类型：\(selectedTemplate.displayName)")
        if let resume = selectedResume {
            lines.append("- 来源简历：\(resume.name)")
        }
        lines.append("- 求职意向：\(normalizedString(userProfileManager.jobIntention?.position) ?? "未设置")")
        lines.append("- 生成时间：\(formatter.string(from: generatedAt))")

        return lines.joined(separator: "\n")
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

private struct ResumeTemplateCard: View {
    let template: ResumeTemplate
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(isSelected ? .primaryAccent : .tertiaryText)
                    
                    Text(template.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primaryText)
                    
                    Spacer()
                }
                
                Text(template.description)
                    .font(.system(size: 12))
                    .foregroundColor(.secondaryText)
                    .lineLimit(2)
                
                Spacer()
                
                HStack {
                    ForEach(template.tags.prefix(2), id: \.self) { tag in
                        Text(tag)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primaryAccent.opacity(0.1))
                            .foregroundColor(.primaryAccent)
                            .cornerRadius(4)
                    }
                    Spacer()
                }
            }
            .padding(12)
            .frame(height: 120)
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

struct ResumeTemplateBuilderView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeTemplateBuilderView(onComplete: { _ in })
            .environmentObject(DataManager())
    }
}
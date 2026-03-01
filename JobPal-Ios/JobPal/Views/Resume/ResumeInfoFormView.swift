//
//  ResumeInfoFormView.swift
//  JobPal
//
//  简历信息收集表单，用于从头制作简历或优化现有简历
//

import SwiftUI

struct ResumeInfoFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    // 表单数据
    @State private var personalInfo = PersonalInfo()
    @State private var jobIntention = JobIntention()
    @State private var workExperiences: [WorkExperience] = []
    @State private var educationExperiences: [EducationExperience] = []
    @State private var projects: [Project] = []
    @State private var skills: [String] = []
    
    // UI 状态
    @State private var isProcessing = false
    @State private var errorMessage: String?
    @State private var showSuccessAlert = false
    
    // 模式：true 为从头制作，false 为优化现有简历
    let isCreatingNew: Bool
    // 如果是优化模式，传入现有的简历文本
    let existingResumeText: String?
    
    // 用于预览生成的简历内容
    @State private var generatedResumeContent: String?
    
    var body: some View {
        NavigationStack {
            Form {
                Section("个人信息") {
                    TextField("姓名", text: $personalInfo.name)
                        .autocapitalization(.words)
                    
                    TextField("电话", text: $personalInfo.phone)
                        .keyboardType(.phonePad)
                        .textInputAutocorrectionDisabled()
                    
                    TextField("邮箱", text: $personalInfo.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocorrectionDisabled()
                    
                    TextField("所在城市", text: $personalInfo.location)
                        .autocapitalization(.words)
                }
                
                Section("求职意向") {
                    TextField("期望职位", text: $jobIntention.targetPosition)
                        .autocapitalization(.words)
                    
                    TextField("期望薪资", text: $jobIntention.expectedSalary)
                        .placeholder("例如：20K-30K")
                    
                    TextField("工作城市", text: $jobIntention.workCities.joined(separator: "、"))
                        .disabled(true) // 使用专门的选择器
                        .onTapGesture {
                            // TODO: 实现城市选择器
                        }
                    
                    Picker("工作经验", selection: $jobIntention.experienceLevel) {
                        ForEach(ExperienceLevel.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    
                    Picker("学历要求", selection: $jobIntention.educationLevel) {
                        ForEach(EducationLevel.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                }
                
                Section("工作经历") {
                    ForEach(workExperiences.indices, id: \.self) { index in
                        WorkExperienceRow(
                            experience: $workExperiences[index],
                            onDelete: {
                                workExperiences.remove(at: index)
                            }
                        )
                    }
                    
                    Button("添加工作经历") {
                        workExperiences.append(WorkExperience())
                    }
                    .foregroundColor(.primaryAccent)
                }
                
                Section("教育经历") {
                    ForEach(educationExperiences.indices, id: \.self) { index in
                        EducationExperienceRow(
                            experience: $educationExperiences[index],
                            onDelete: {
                                educationExperiences.remove(at: index)
                            }
                        )
                    }
                    
                    Button("添加教育经历") {
                        educationExperiences.append(EducationExperience())
                    }
                    .foregroundColor(.primaryAccent)
                }
                
                Section("项目经历") {
                    ForEach(projects.indices, id: \.self) { index in
                        ProjectRow(
                            project: $projects[index],
                            onDelete: {
                                projects.remove(at: index)
                            }
                        )
                    }
                    
                    Button("添加项目经历") {
                        projects.append(Project())
                    }
                    .foregroundColor(.primaryAccent)
                }
                
                Section("专业技能") {
                    TagsInputView(tags: $skills, placeholder: "输入技能后按回车")
                }
                
                if let content = generatedResumeContent {
                    Section("简历预览") {
                        ScrollView {
                            Text(content)
                                .font(.system(size: 14))
                                .foregroundColor(.primaryText)
                                .textSelection(.enabled)
                        }
                        .frame(height: 200)
                    }
                }
            }
            .navigationTitle(isCreatingNew ? "制作简历" : "优化简历")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isProcessing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .primaryAccent))
                    } else {
                        Button(isCreatingNew ? "生成简历" : "优化简历") {
                            generateResume()
                        }
                        .disabled(!canGenerateResume)
                    }
                }
            }
            .alert("错误", isPresented: .constant(errorMessage != nil)) {
                Button("确定") {
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("简历已生成", isPresented: $showSuccessAlert) {
                Button("保存到简历管理") {
                    saveGeneratedResume()
                    dismiss()
                }
                Button("重新生成") {
                    showSuccessAlert = false
                    generatedResumeContent = nil
                }
            } message: {
                Text("AI 已根据您提供的信息生成了简历初稿。")
            }
        }
    }
    
    private var canGenerateResume: Bool {
        !personalInfo.name.isEmpty && 
        !jobIntention.targetPosition.isEmpty
    }
    
    private func generateResume() {
        guard canGenerateResume else {
            errorMessage = "请至少填写姓名和期望职位"
            return
        }
        
        isProcessing = true
        errorMessage = nil
        
        // 构建简历文本
        let resumeBuilder = ResumeStringBuilder()
        let resumeText = resumeBuilder.buildResumeText(
            personalInfo: personalInfo,
            jobIntention: jobIntention,
            workExperiences: workExperiences,
            educationExperiences: educationExperiences,
            projects: projects,
            skills: skills
        )
        
        Task {
            do {
                let aiService = AIService.shared
                
                // 如果是优化模式且有现有简历，使用优化 API
                if !isCreatingNew, let existingText = existingResumeText {
                    let response = try await aiService.optimizeResume(
                        resumeText: existingText,
                        targetJobTitle: jobIntention.targetPosition,
                        targetJdText: nil,
                        language: "zh",
                        tone: "professional"
                    )
                    
                    // 使用 AI 优化后的简历内容
                    if let rawMarkdown = response.optimizedResume.rawMarkdown {
                        await MainActor.run {
                            generatedResumeContent = rawMarkdown
                            isProcessing = false
                            showSuccessAlert = true
                        }
                    } else {
                        // 如果没有 rawMarkdown，构建基础内容
                        let basicContent = buildBasicResumeContent()
                        await MainActor.run {
                            generatedResumeContent = basicContent
                            isProcessing = false
                            showSuccessAlert = true
                        }
                    }
                } else {
                    // 从头制作模式，直接使用构建的内容
                    let basicContent = buildBasicResumeContent()
                    await MainActor.run {
                        generatedResumeContent = basicContent
                        isProcessing = false
                        showSuccessAlert = true
                    }
                }
            } catch {
                await MainActor.run {
                    errorMessage = "生成简历失败：\(error.localizedDescription)"
                    isProcessing = false
                }
            }
        }
    }
    
    private func buildBasicResumeContent() -> String {
        let builder = ResumeStringBuilder()
        return builder.buildResumeText(
            personalInfo: personalInfo,
            jobIntention: jobIntention,
            workExperiences: workExperiences,
            educationExperiences: educationExperiences,
            projects: projects,
            skills: skills
        )
    }
    
    private func saveGeneratedResume() {
        guard let content = generatedResumeContent else { return }
        
        // 生成 PDF
        let title = "AI简历_\(DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .none))"
        if let url = PDFExportService.shared.generatePDF(from: content, title: title) {
            let fileSize = PDFExportService.shared.getFileSize(at: url)
            let resume = Resume(
                name: title,
                lastUpdated: Date(),
                fileType: "PDF",
                fileSize: fileSize,
                fileURL: url
            )
            dataManager.addResume(resume)
        }
    }
}

// MARK: - Experience Rows

struct WorkExperienceRow: View {
    @Binding var experience: WorkExperience
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("公司名称", text: $experience.companyName)
                .autocapitalization(.words)
            
            TextField("职位", text: $experience.position)
                .autocapitalization(.words)
            
            HStack {
                DatePicker("开始时间", selection: $experience.startDate, displayedComponents: [.date])
                DatePicker("结束时间", selection: $experience.endDate, displayedComponents: [.date])
            }
            
            Toggle("至今", isOn: $experience.isCurrent)
            
            TextEditor(text: $experience.description)
                .frame(height: 80)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.divider, lineWidth: 1)
                )
                .padding(.vertical, 4)
            
            HStack {
                Spacer()
                Button("删除") {
                    onDelete()
                }
                .foregroundColor(.red)
            }
        }
        .padding(.vertical, 4)
    }
}

struct EducationExperienceRow: View {
    @Binding var experience: EducationExperience
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("学校名称", text: $experience.schoolName)
                .autocapitalization(.words)
            
            TextField("专业", text: $experience.major)
                .autocapitalization(.words)
            
            Picker("学历", selection: $experience.degree) {
                ForEach(EducationLevel.allCases, id: \.self) { level in
                    Text(level.displayName).tag(level)
                }
            }
            
            DatePicker("毕业时间", selection: $experience.graduationDate, displayedComponents: [.date])
            
            HStack {
                Spacer()
                Button("删除") {
                    onDelete()
                }
                .foregroundColor(.red)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ProjectRow: View {
    @Binding var project: Project
    let onDelete: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("项目名称", text: $project.name)
                .autocapitalization(.words)
            
            TextField("担任角色", text: $project.role)
                .autocapitalization(.words)
            
            TextEditor(text: $project.description)
                .frame(height: 60)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.divider, lineWidth: 1)
                )
                .padding(.vertical, 4)
            
            TagsInputView(tags: $project.technologies, placeholder: "技术栈")
            
            HStack {
                Spacer()
                Button("删除") {
                    onDelete()
                }
                .foregroundColor(.red)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Tags Input View

struct TagsInputView: View {
    @Binding var tags: [String]
    let placeholder: String
    
    @State private var newTag = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(placeholder, text: $newTag, onCommit: addTag)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            
            if !tags.isEmpty {
                WrapHStack(spacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        HStack {
                            Text(tag)
                            Button {
                                removeTag(tag)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundColor(.secondaryText)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.tertiaryBackground)
                        .cornerRadius(12)
                    }
                }
            }
        }
    }
    
    private func addTag() {
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tag.isEmpty && !tags.contains(tag) {
            tags.append(tag)
            newTag = ""
        }
    }
    
    private func removeTag(_ tag: String) {
        tags.removeAll { $0 == tag }
    }
}

// MARK: - Wrap HStack

struct WrapHStack<Content: View>: View {
    let spacing: CGFloat
    let alignment: VerticalAlignment
    let content: () -> Content
    
    init(spacing: CGFloat = 8, alignment: VerticalAlignment = .top, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.alignment = alignment
        self.content = content
    }
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: spacing, alignment: alignment) {
                    content()
                }
                .frame(maxWidth: geometry.size.width)
            }
        }
    }
}

// MARK: - Resume String Builder

class ResumeStringBuilder {
    func buildResumeText(
        personalInfo: PersonalInfo,
        jobIntention: JobIntention,
        workExperiences: [WorkExperience],
        educationExperiences: [EducationExperience],
        projects: [Project],
        skills: [String]
    ) -> String {
        var lines: [String] = []
        
        // 个人信息
        if !personalInfo.name.isEmpty {
            lines.append("# \(personalInfo.name)")
            var contactInfo: [String] = []
            if !personalInfo.phone.isEmpty {
                contactInfo.append("📱 \(personalInfo.phone)")
            }
            if !personalInfo.email.isEmpty {
                contactInfo.append("📧 \(personalInfo.email)")
            }
            if !personalInfo.location.isEmpty {
                contactInfo.append("📍 \(personalInfo.location)")
            }
            if !contactInfo.isEmpty {
                lines.append(contactInfo.joined(separator: " | "))
            }
            lines.append("")
        }
        
        // 求职意向
        if !jobIntention.targetPosition.isEmpty {
            lines.append("## 求职意向")
            lines.append("- **期望职位**: \(jobIntention.targetPosition)")
            if !jobIntention.expectedSalary.isEmpty {
                lines.append("- **期望薪资**: \(jobIntention.expectedSalary)")
            }
            if !jobIntention.workCities.isEmpty {
                lines.append("- **工作城市**: \(jobIntention.workCities.joined(separator: "、"))")
            }
            lines.append("- **工作经验**: \(jobIntention.experienceLevel.displayName)")
            lines.append("- **学历要求**: \(jobIntention.educationLevel.displayName)")
            lines.append("")
        }
        
        // 工作经历
        if !workExperiences.isEmpty {
            lines.append("## 工作经历")
            for exp in workExperiences {
                if exp.companyName.isEmpty && exp.position.isEmpty { continue }
                lines.append("### \(exp.companyName) - \(exp.position)")
                let startDate = formatDate(exp.startDate)
                let endDate = exp.isCurrent ? "至今" : formatDate(exp.endDate)
                lines.append("\(startDate) - \(endDate)")
                if !exp.description.isEmpty {
                    lines.append(exp.description)
                }
                lines.append("")
            }
        }
        
        // 教育经历
        if !educationExperiences.isEmpty {
            lines.append("## 教育经历")
            for edu in educationExperiences {
                if edu.schoolName.isEmpty { continue }
                lines.append("### \(edu.schoolName)")
                lines.append("\(edu.major) | \(edu.degree.displayName)")
                lines.append("毕业时间: \(formatDate(edu.graduationDate))")
                lines.append("")
            }
        }
        
        // 项目经历
        if !projects.isEmpty {
            lines.append("## 项目经历")
            for project in projects {
                if project.name.isEmpty { continue }
                lines.append("### \(project.name)")
                if !project.role.isEmpty {
                    lines.append("担任角色: \(project.role)")
                }
                if !project.description.isEmpty {
                    lines.append(project.description)
                }
                if !project.technologies.isEmpty {
                    lines.append("技术栈: \(project.technologies.joined(separator: ", "))")
                }
                lines.append("")
            }
        }
        
        // 专业技能
        if !skills.isEmpty {
            lines.append("## 专业技能")
            for skill in skills {
                lines.append("- \(skill)")
            }
            lines.append("")
        }
        
        return lines.joined(separator: "\n")
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        return formatter.string(from: date)
    }
}

#Preview {
    ResumeInfoFormView(isCreatingNew: true, existingResumeText: nil)
        .environmentObject(DataManager())
}
import SwiftUI

struct CareerProfileView: View {
    @StateObject private var service = CareerProfileService.shared
    @State private var isLoading = true
    @State private var exportURL: URL?
    @State private var showExportPreview = false
    @State private var showExportAlert = false
    @State private var exportAlertMessage = ""
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: Color.primaryAccent))
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        // 完整度卡片
                        completenessCard
                        
                        // 基本信息
                        basicInfoSection
                        
                        // 教育经历
                        educationSection
                        
                        // 工作经历
                        experienceSection
                        
                        // 项目经历
                        projectSection

                        // 技能
                        skillsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 100)
                }
            }
        }
        .navigationTitle("career.profile.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: exportCareerProfileResume) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                }
                .accessibilityLabel("导出简历")
            }
        }
        .sheet(isPresented: $showExportPreview, onDismiss: {
            exportURL = nil
        }) {
            if let url = exportURL {
                CareerProfileResumePreviewView(fileURL: url)
            }
        }
        .alert("导出简历", isPresented: $showExportAlert) {
            Button(LocalizedStrings.commonOK.localized, role: .cancel) {}
        } message: {
            Text(exportAlertMessage)
        }
        .onAppear {
            loadProfile()
        }
        .refreshOnLanguageChange()
    }
    
    private func loadProfile() {
        isLoading = true
        Task {
            await service.fetchProfile()
            await MainActor.run {
                isLoading = false
            }
        }
    }

    private func exportCareerProfileResume() {
        guard service.profile.completeness > 0 else {
            exportAlertMessage = "职业档案还没有可导出的内容，请先补充基本信息、经历或技能。"
            showExportAlert = true
            return
        }

        guard let url = CareerProfilePDFService.shared.generatePDF(from: service.profile) else {
            exportAlertMessage = "PDF 生成失败，请稍后重试。"
            showExportAlert = true
            return
        }

        exportURL = url
        showExportPreview = true
    }
    
    // MARK: - 完整度卡片
    private var completenessCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(service.profile.headline.isEmpty ? "完善你的职业档案" : service.profile.headline)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color.primaryText)
                        .lineLimit(2)

                    Text(summaryLine)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineLimit(2)
                    
                    HStack(alignment: .bottom, spacing: 2) {
                        Text("\(service.profile.completeness)")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(Color.primaryAccent)
                        
                        Text("%")
                            .font(.system(size: 18))
                            .foregroundColor(Color.primaryAccent)
                            .padding(.bottom, 6)
                    }
                }
                
                Spacer()
                
                // 圆形进度
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.2), lineWidth: 8)
                        .frame(width: 70, height: 70)
                    
                    Circle()
                        .trim(from: 0, to: CGFloat(service.profile.completeness) / 100)
                        .stroke(Color.primaryAccent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .frame(width: 70, height: 70)
                        .rotationEffect(.degrees(-90))
                    
                    Text("\(service.profile.completeness)%")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color.primaryAccent)
                }
            }

            HStack(spacing: 10) {
                compactStat(title: "教育", value: "\(service.profile.educations.count)")
                compactStat(title: "工作", value: "\(service.profile.experiences.count)")
                compactStat(title: "项目", value: "\(service.profile.projects.count)")
                compactStat(title: "技能", value: "\(service.profile.skills.count)")
            }

            Button(action: exportCareerProfileResume) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.richtext")
                    Text("预览并导出 PDF 简历")
                        .font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Color.primaryAccent)
                .cornerRadius(12)
            }
            .buttonStyle(PlainButtonStyle())

            Text(completeTip)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color.secondaryBackground, Color.primaryAccent.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.primaryAccent.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(18)
    }
    
    private var completeTip: String {
        let profile = service.profile
        if profile.completeness >= 80 {
            return "career.tip.excellent".localized
        }
        if profile.skills.isEmpty {
            return "career.tip.add_skills".localized
        }
        if profile.experiences.isEmpty {
            return "career.tip.add_experience".localized
        }
        if profile.educations.isEmpty {
            return "career.tip.add_education".localized
        }
        if profile.headline.isEmpty {
            return "career.tip.add_headline".localized
        }
        return "career.tip.continue".localized
    }

    private var summaryLine: String {
        var parts: [String] = []
        if !service.profile.location.isEmpty { parts.append(service.profile.location) }
        if service.profile.yearsOfExperience > 0 { parts.append("\(service.profile.yearsOfExperience) 年经验") }
        if !service.profile.bio.isEmpty { parts.append(service.profile.bio) }
        return parts.isEmpty ? "补充经历后，JobPal 会帮你生成更完整的简历和求职画像。" : parts.joined(separator: " · ")
    }

    private func compactStat(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color.primaryText)
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.background.opacity(0.72))
        .cornerRadius(12)
    }
    
    // MARK: - 基本信息
    private var basicInfoSection: some View {
        NavigationLink(destination: BasicInfoEditView()) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("📝")
                        .font(.system(size: 24))
                    
                    Text("career.basic_info.title".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                }
                
                if !service.profile.headline.isEmpty || !service.profile.location.isEmpty || service.profile.yearsOfExperience > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        if !service.profile.headline.isEmpty {
                            infoRow(label: "career.basic_info.headline".localized, value: service.profile.headline)
                        }
                        if !service.profile.location.isEmpty {
                            infoRow(label: "career.basic_info.location".localized, value: service.profile.location)
                        }
                        if service.profile.yearsOfExperience > 0 {
                            let yearsText = service.profile.yearsOfExperience >= 20 ? "20+" : "\(service.profile.yearsOfExperience)"
                            infoRow(label: "career.basic_info.years".localized, value: yearsText + " " + "career.basic_info.years_unit".localized)
                        }
                    }
                } else {
                    Text("career.basic_info.empty".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(Color.tertiaryText)
                .frame(width: 70, alignment: .leading)
            
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .lineLimit(1)
        }
    }
    
    // MARK: - 技能
    private var skillsSection: some View {
        NavigationLink(destination: SkillsEditView()) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("💡")
                        .font(.system(size: 24))
                    
                    Text("career.skills.title".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    if !service.profile.skills.isEmpty {
                        Text("\(service.profile.skills.count)" + "career.skills.count_unit".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.tertiaryText)
                    }
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                }
                
                if !service.profile.skills.isEmpty {
                    FlowLayout(spacing: CGFloat(6)) {
                        ForEach(service.profile.skills.prefix(6)) { skill in
                            Text(skill.name)
                                .font(.system(size: 12))
                                .foregroundColor(Color.primaryAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.primaryAccent.opacity(0.1))
                                .cornerRadius(12)
                        }
                        
                        if service.profile.skills.count > 6 {
                            Text("+\(service.profile.skills.count - 6)")
                                .font(.system(size: 12))
                                .foregroundColor(Color.tertiaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.tertiaryBackground)
                                .cornerRadius(12)
                        }
                    }
                } else {
                    Text("career.skills.empty".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - 教育经历
    private var educationSection: some View {
        NavigationLink(destination: EducationListView()) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("🎓")
                        .font(.system(size: 24))
                    
                    Text("career.education.title".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    if !service.profile.educations.isEmpty {
                        Text("\(service.profile.educations.count)" + "career.education.count_unit".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.tertiaryText)
                    }
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                }
                
                if !service.profile.educations.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(service.profile.educations.prefix(2)) { edu in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(edu.school)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color.primaryText)
                                        .lineLimit(1)
                                    
                                    HStack(spacing: 4) {
                                        if !edu.major.isEmpty {
                                            Text(edu.major)
                                                .font(.system(size: 12))
                                                .foregroundColor(Color.secondaryText)
                                        }
                                        if !edu.degree.isEmpty {
                                            Text("· \(edu.degreeText)")
                                                .font(.system(size: 12))
                                                .foregroundColor(Color.secondaryText)
                                        }
                                    }
                                }
                                
                                Spacer()
                                
                                Text(edu.dateRangeText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.tertiaryText)
                            }
                            .padding(.vertical, 10)
                            
                            if edu.id != service.profile.educations.prefix(2).last?.id {
                                Divider()
                            }
                        }
                    }
                } else {
                    Text("career.education.empty".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - 工作经历
    private var experienceSection: some View {
        NavigationLink(destination: ExperienceListView()) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("💼")
                        .font(.system(size: 24))
                    
                    Text("career.experience.title".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    if !service.profile.experiences.isEmpty {
                        Text("\(service.profile.experiences.count)" + "career.experience.count_unit".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.tertiaryText)
                    }
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                }
                
                if !service.profile.experiences.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(service.profile.experiences.prefix(2)) { exp in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(exp.company)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color.primaryText)
                                        .lineLimit(1)
                                    
                                    Text(exp.position)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                }
                                
                                Spacer()
                                
                                Text(exp.dateRangeText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.tertiaryText)
                            }
                            .padding(.vertical, 10)
                            
                            if exp.id != service.profile.experiences.prefix(2).last?.id {
                                Divider()
                            }
                        }
                    }
                } else {
                    Text("career.experience.empty".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - 项目经历
    private var projectSection: some View {
        NavigationLink(destination: ProjectListView()) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("🚀")
                        .font(.system(size: 24))
                    
                    Text("career.project.title".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    if !service.profile.projects.isEmpty {
                        Text("\(service.profile.projects.count)" + "career.project.count_unit".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.tertiaryText)
                    }
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                }
                
                if !service.profile.projects.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(service.profile.projects.prefix(2)) { proj in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(proj.name)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color.primaryText)
                                        .lineLimit(1)
                                    
                                    if !proj.role.isEmpty {
                                        Text(proj.role)
                                            .font(.system(size: 12))
                                            .foregroundColor(Color.secondaryText)
                                    }
                                }
                                
                                Spacer()
                                
                                Text(proj.dateRangeText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.tertiaryText)
                            }
                            .padding(.vertical, 10)
                            
                            if proj.id != service.profile.projects.prefix(2).last?.id {
                                Divider()
                            }
                        }
                    }
                } else {
                    Text("career.project.empty".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct CareerProfileResumePreviewView: View {
    let fileURL: URL

    @Environment(\.presentationMode) private var presentationMode
    @State private var showShareSheet = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                QuickLookPreview(url: fileURL)
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    Button(action: {
                        showShareSheet = true
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("分享或保存 PDF")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.primaryAccent)
                        .cornerRadius(14)
                    }

                    Text("请先确认排版和内容，再保存到文件或发送给招聘方。")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(16)
                .background(Color.background)
            }
            .navigationTitle("简历预览")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button(LocalizedStrings.commonCancel.localized) {
                    presentationMode.wrappedValue.dismiss()
                }
            )
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: [fileURL])
        }
    }
}

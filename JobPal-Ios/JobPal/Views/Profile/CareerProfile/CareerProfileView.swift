import SwiftUI

struct CareerProfileView: View {
    @StateObject private var service = CareerProfileService.shared
    @State private var isLoading = true
    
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
                        
                        // 技能
                        skillsSection
                        
                        // 教育经历
                        educationSection
                        
                        // 工作经历
                        experienceSection
                        
                        // 项目经历
                        projectSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 100)
                }
            }
        }
        .navigationTitle("career.profile.title".localized)
        .navigationBarTitleDisplayMode(.inline)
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
    
    // MARK: - 完整度卡片
    private var completenessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("career.completeness.title".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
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
                    
                    Text(completenessEmoji)
                        .font(.system(size: 24))
                }
            }
            
            Text(completeTip)
                .font(.system(size: 13))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    private var completenessEmoji: String {
        let score = service.profile.completeness
        if score >= 80 { return "🎉" }
        if score >= 60 { return "👍" }
        if score >= 40 { return "💪" }
        return "✨"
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

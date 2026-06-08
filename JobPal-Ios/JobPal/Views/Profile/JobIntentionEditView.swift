//
//  JobIntentionEditView.swift
//  JobPal
//
//  求职名片编辑页面 - iOS 高级设计风格
//

import SwiftUI

struct JobIntentionEditView: View {
    @Environment(\.presentationMode) var presentationMode
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject private var profileManager = UserProfileManager.shared
    
    // 表单状态
    @State private var jobType: JobType = .fullTime
    @State private var workCities: [String] = []
    @State private var desiredPosition: String = ""
    @State private var salaryRange: SalaryRange = SalaryRange()
    @State private var industries: [String] = []
    @State private var experience: WorkExperience = .junior  // 工作经验
    @State private var education: EducationLevel = .bachelor  // 学历要求
    
    // 弹窗状态
    @State private var showCitySheet = false
    @State private var showIndustrySheet = false
    @State private var pendingWorkCities: [String] = []
    @State private var pendingIndustries: [String] = []
    @State private var customCityInput = ""
    @State private var customIndustryInput = ""
    
    // 加载状态
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var showLoginSheet = false
    @State private var showLoginRequiredAlert = false
    @State private var showSaveErrorAlert = false
    @State private var saveErrorMessage = ""
    
    // 动画状态
    @State private var cardScale: CGFloat = 0.95
    @State private var cardOpacity: Double = 0
    
    private let themeColor = Color(hex: "007AFF")
    
    var body: some View {
        ZStack {
            // 渐变背景
            backgroundGradient
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    // 顶部名片预览
                    businessCardPreview
                        .scaleEffect(cardScale)
                        .opacity(cardOpacity)
                    
                    // 编辑表单区域
                    formSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            
            // 底部保存按钮
            VStack {
                Spacer()
                saveButton
            }
        }
        .navigationTitle("job.intention.card.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showLoginSheet) {
            LoginView()
        }
        .sheet(isPresented: $showCitySheet) {
            CitySelectionSheet(
                selectedCities: $pendingWorkCities,
                customInput: $customCityInput,
                onConfirm: {
                    workCities = pendingWorkCities
                    showCitySheet = false
                },
                onDismiss: { showCitySheet = false }
            )
        }
        .sheet(isPresented: $showIndustrySheet) {
            IndustrySelectionSheet(
                selectedIndustries: $pendingIndustries,
                customInput: $customIndustryInput,
                onConfirm: {
                    industries = pendingIndustries
                    showIndustrySheet = false
                },
                onDismiss: { showIndustrySheet = false }
            )
        }
        .onAppear {
            loadData()
            // 如果已登录，从服务器加载最新数据
            if AuthService.shared.isLoggedIn {
                Task {
                    await loadFromServer()
                }
            }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                cardScale = 1.0
                cardOpacity = 1.0
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDidLogin)) { _ in
            Task {
                await loadFromServer()
            }
        }
        .alert("job.intention.login.required.title".localized, isPresented: $showLoginRequiredAlert) {
            Button("login.button".localized) {
                showLoginSheet = true
            }
            Button("common.cancel".localized, role: .cancel) {}
        } message: {
            Text("job.intention.login.required.message".localized)
        }
        .alert("job.intention.save.failed.title".localized, isPresented: $showSaveErrorAlert) {
            Button("common.ok".localized) {}
        } message: {
            Text(saveErrorMessage)
        }
    }
    
    // MARK: - Background
    
    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(hex: colorScheme == .dark ? "1C1C1E" : "F2F2F7"),
                Color(hex: colorScheme == .dark ? "000000" : "FFFFFF")
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
    
    // MARK: - Business Card Preview
    
    private var businessCardPreview: some View {
        VStack(spacing: 0) {
            // 名片主体
            VStack(alignment: .leading, spacing: 16) {
                // 顶部装饰条
                HStack {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            LinearGradient(
                                colors: [themeColor, Color(hex: "5856D6")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 40, height: 4)
                    Spacer()
                    
                    // 名片图标
                    Image(systemName: "person.crop.rectangle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(themeColor.opacity(0.6))
                }
                
                // 期望职位
                VStack(alignment: .leading, spacing: 8) {
                    if desiredPosition.isEmpty {
                        Text("job.intention.position.unset".localized)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color.tertiaryText)
                    } else {
                        Text(desiredPosition)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color.primaryText)
                            .lineLimit(2)
                    }
                    
                    // 求职类型徽章
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: "34C759"))
                            .frame(width: 6, height: 6)
                        Text(jobType.displayName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                    }
                }
                
                // 分隔线
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                    .padding(.vertical, 4)
                
                // 标签区域
                if hasAnyTags {
                    VStack(alignment: .leading, spacing: 12) {
                        // 工作经验标签（重要，放在最前面）
                        tagRow(
                            icon: "clock.badge.checkmark.fill",
                            iconColor: Color(hex: "FF2D55"),
                            tags: [experience.displayName],
                            tagColor: Color(hex: "FF2D55")
                        )
                        
                        // 学历标签（紧跟工作经验）
                        tagRow(
                            icon: "graduationcap.fill",
                            iconColor: Color(hex: "007AFF"),
                            tags: [education.displayName],
                            tagColor: Color(hex: "007AFF")
                        )
                        
                        // 城市标签
                        if !workCities.isEmpty {
                            tagRow(
                                icon: "mappin.circle.fill",
                                iconColor: Color(hex: "5856D6"),
                                tags: workCities,
                                tagColor: Color(hex: "5856D6")
                            )
                        }
                        
                        // 薪资标签
                        if salaryRange.min > 0 || salaryRange.max > 0 || (salaryRange.min == 0 && salaryRange.max == 0) {
                            tagRow(
                                icon: "yensign.circle.fill",
                                iconColor: Color(hex: "34C759"),
                                tags: [salaryRange.displayText],
                                tagColor: Color(hex: "34C759")
                            )
                        }
                        
                        // 行业标签
                        if !industries.isEmpty {
                            tagRow(
                                icon: "building.2.fill",
                                iconColor: Color(hex: "FF9500"),
                                tags: industries,
                                tagColor: Color(hex: "FF9500")
                            )
                        }
                    }
                } else {
                    // 空状态提示
                    HStack(spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 14))
                            .foregroundColor(Color(hex: "FFD60A"))
                        Text("job.intention.preview.hint".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.tertiaryText)
                    }
                    .padding(.vertical, 8)
                }
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.secondaryBackground)
                    .shadow(color: Color.black.opacity(0.08), radius: 20, x: 0, y: 8)
            )
        }
    }
    
    private func tagRow(icon: String, iconColor: Color, tags: [String], tagColor: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(iconColor)
                .frame(width: 20)
            
            FlowLayout(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    Text(tag)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(tagColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(tagColor.opacity(0.12))
                        .cornerRadius(8)
                }
            }
        }
    }
    
    private var hasAnyTags: Bool {
        // 工作经验总是有值，所以始终显示标签区域
        true
    }
    
    // MARK: - Form Section
    
    private var formSection: some View {
        VStack(spacing: 20) {
            // 期望职位
            FormCard(title: "job.intention.position".localized, icon: "briefcase.fill", iconColor: themeColor) {
                TextField("job.intention.position.placeholder".localized, text: $desiredPosition)
                    .font(.system(size: 16))
                    .padding(16)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(12)
            }
            
            // 工作经验（重要，放在前面）
            FormCard(title: "job.intention.experience".localized, icon: "clock.badge.checkmark", iconColor: Color(hex: "FF2D55")) {
                experienceContent
            }
            
            // 学历要求（紧跟工作经验）
            FormCard(title: "job.intention.education".localized, icon: "graduationcap", iconColor: Color(hex: "007AFF")) {
                educationContent
            }
            
            // 工作城市
            FormCard(
                title: "job.intention.cities".localized,
                icon: "mappin.and.ellipse",
                iconColor: Color(hex: "5856D6"),
                badge: "\(workCities.count)/\(JobIntentionPresets.maxCities)"
            ) {
                citiesContent
            }
            
            // 期望薪资
            FormCard(title: "job.intention.salary".localized, icon: "yensign.circle", iconColor: Color(hex: "34C759")) {
                salaryContent
            }
            
            // 期望行业
            FormCard(
                title: "job.intention.industry".localized,
                icon: "building.2",
                iconColor: Color(hex: "FF9500"),
                badge: "\(industries.count)/\(JobIntentionPresets.maxIndustries)"
            ) {
                industriesContent
            }
            
            // 求职类型
            FormCard(title: "job.intention.type".localized, icon: "person.badge.clock", iconColor: Color(hex: "AF52DE")) {
                jobTypeContent
            }
        }
    }
    
    // MARK: - Experience Content
    
    private var experienceContent: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 10) {
            ForEach(WorkExperience.allCases, id: \.self) { exp in
                ExperienceChip(
                    experience: exp,
                    isSelected: experience == exp,
                    onTap: {
                        withAnimation(.spring(response: 0.3)) {
                            experience = exp
                        }
                    }
                )
            }
        }
    }
    
    // MARK: - Education Content
    
    private var educationContent: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 10) {
            ForEach(EducationLevel.allCases, id: \.self) { edu in
                EducationChip(
                    education: edu,
                    isSelected: education == edu,
                    onTap: {
                        withAnimation(.spring(response: 0.3)) {
                            education = edu
                        }
                    }
                )
            }
        }
    }
    
    // MARK: - Cities Content
    
    private var citiesContent: some View {
        FlowLayout(spacing: 10) {
            ForEach(workCities, id: \.self) { city in
                SelectedTagChip(
                    text: city,
                    color: Color(hex: "5856D6"),
                    onRemove: { workCities.removeAll { $0 == city } }
                )
            }
            
            if workCities.count < JobIntentionPresets.maxCities {
                AddChipButton {
                    pendingWorkCities = workCities
                    customCityInput = ""
                    showCitySheet = true
                }
            }
        }
    }
    
    // MARK: - Salary Content
    
    private var salaryContent: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 10) {
            ForEach(SalaryRange.presets, id: \.min) { range in
                SalaryChip(
                    range: range,
                    isSelected: salaryRange == range,
                    onTap: {
                        withAnimation(.spring(response: 0.3)) {
                            salaryRange = range
                        }
                    }
                )
            }
        }
    }
    
    // MARK: - Industries Content
    
    private var industriesContent: some View {
        FlowLayout(spacing: 10) {
            ForEach(industries, id: \.self) { industry in
                SelectedTagChip(
                    text: industry,
                    color: Color(hex: "FF9500"),
                    onRemove: { industries.removeAll { $0 == industry } }
                )
            }
            
            if industries.count < JobIntentionPresets.maxIndustries {
                AddChipButton {
                    pendingIndustries = industries
                    customIndustryInput = ""
                    showIndustrySheet = true
                }
            }
        }
    }
    
    // MARK: - Job Type Content
    
    private var jobTypeContent: some View {
        HStack(spacing: 10) {
            ForEach(JobType.allCases, id: \.self) { type in
                JobTypeChip(
                    type: type,
                    isSelected: jobType == type,
                    onTap: {
                        withAnimation(.spring(response: 0.3)) {
                            jobType = type
                        }
                    }
                )
            }
        }
    }
    
    // MARK: - Save Button
    
    private var saveButton: some View {
        Button(action: saveData) {
            HStack(spacing: 8) {
                if isSaving {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                }
                Text(isSaving ? "common.saving".localized : "profile.save.button".localized)
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                LinearGradient(
                    colors: [themeColor, Color(hex: "5856D6")],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .cornerRadius(16)
            .shadow(color: themeColor.opacity(0.4), radius: 12, x: 0, y: 6)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 34)
        .background(
            LinearGradient(
                colors: [
                    Color(hex: colorScheme == .dark ? "000000" : "FFFFFF").opacity(0),
                    Color(hex: colorScheme == .dark ? "000000" : "FFFFFF")
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 120)
            .allowsHitTesting(false)
        )
        .disabled(isSaving)
        .opacity(isSaving ? 0.75 : 1)
    }
    
    // MARK: - Data Methods
    
    private func loadData() {
        if let intention = profileManager.jobIntention {
            jobType = intention.jobType
            workCities = intention.workCities
            desiredPosition = intention.position
            salaryRange = intention.salaryRange
            industries = intention.industries
            experience = intention.experience
            education = intention.education
        }
        pendingWorkCities = workCities
        pendingIndustries = industries
    }
    
    private func loadFromServer() async {
        isLoading = true
        await profileManager.loadJobIntentionFromServer()
        await MainActor.run {
            // 重新加载数据到表单
            if let intention = profileManager.jobIntention {
                jobType = intention.jobType
                workCities = intention.workCities
                desiredPosition = intention.position
                salaryRange = intention.salaryRange
                industries = intention.industries
                experience = intention.experience
                education = intention.education
                pendingWorkCities = workCities
                pendingIndustries = industries
            }
            isLoading = false
        }
    }
    
    private func saveData() {
        guard AuthService.shared.isLoggedIn else {
            showLoginRequiredAlert = true
            return
        }

        let intention = JobIntention(
            id: profileManager.jobIntention?.id ?? UUID(),
            jobType: jobType,
            workCities: workCities,
            position: desiredPosition,
            salaryRange: salaryRange,
            industries: industries,
            experience: experience,
            education: education,
            createdAt: profileManager.jobIntention?.createdAt ?? Date(),
            updatedAt: Date()
        )

        isSaving = true
        Task {
            do {
                try await profileManager.saveJobIntentionToServerThenLocal(intention)
                await MainActor.run {
                    isSaving = false

                    // 触觉反馈
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()

                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    saveErrorMessage = error.localizedDescription
                    showSaveErrorAlert = true
                }
            }
        }
    }
}


// MARK: - Form Card Component

struct FormCard<Content: View>: View {
    let title: String
    let icon: String
    let iconColor: Color
    var badge: String? = nil
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(iconColor)
                    
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                }
                
                Spacer()
                
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.tertiaryBackground)
                        .cornerRadius(6)
                }
            }
            
            content
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
    }
}

// MARK: - Selected Tag Chip

struct SelectedTagChip: View {
    let text: String
    let color: Color
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(color)
            
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(color.opacity(0.6))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(color.opacity(0.12))
        .cornerRadius(12)
    }
}


// MARK: - Add Chip Button

struct AddChipButton: View {
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                Text("job.intention.add".localized)
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundColor(Color.secondaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.tertiaryBackground)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.divider, lineWidth: 1)
            )
        }
    }
}

// MARK: - Salary Chip

struct SalaryChip: View {
    let range: SalaryRange
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            Text(range.displayText)
                .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : Color.primaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Group {
                        if isSelected {
                            LinearGradient(
                                colors: [Color(hex: "34C759"), Color(hex: "30D158")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            Color.tertiaryBackground
                        }
                    }
                )
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
                )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Job Type Chip

struct JobTypeChip: View {
    let type: JobType
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            Text(type.displayName)
                .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : Color.primaryText)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    Group {
                        if isSelected {
                            LinearGradient(
                                colors: [Color(hex: "AF52DE"), Color(hex: "BF5AF2")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            Color.tertiaryBackground
                        }
                    }
                )
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
                )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Experience Chip

struct ExperienceChip: View {
    let experience: WorkExperience
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            Text(experience.displayName)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : Color.primaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Group {
                        if isSelected {
                            LinearGradient(
                                colors: [Color(hex: "FF2D55"), Color(hex: "FF375F")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            Color.tertiaryBackground
                        }
                    }
                )
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
                )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Education Chip

struct EducationChip: View {
    let education: EducationLevel
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            Text(education.displayName)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : Color.primaryText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Group {
                        if isSelected {
                            LinearGradient(
                                colors: [Color(hex: "007AFF"), Color(hex: "0A84FF")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } else {
                            Color.tertiaryBackground
                        }
                    }
                )
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? Color.clear : Color.divider, lineWidth: 1)
                )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}


// MARK: - City Selection Sheet

struct CitySelectionSheet: View {
    @Binding var selectedCities: [String]
    @Binding var customInput: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    
    private let themeColor = Color(hex: "5856D6")
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 自定义输入
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15))
                            .foregroundColor(Color.tertiaryText)
                        
                        TextField("job.intention.city.input.placeholder".localized, text: $customInput)
                            .font(.system(size: 16))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(12)
                    
                    Button(action: addCustomCity) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(customInput.isEmpty || selectedCities.count >= JobIntentionPresets.maxCities ? Color.tertiaryText : themeColor)
                    }
                    .disabled(customInput.isEmpty || selectedCities.count >= JobIntentionPresets.maxCities)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                
                // 已选城市
                if !selectedCities.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("job.intention.selected.cities".localized)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        FlowLayout(spacing: 10) {
                            ForEach(selectedCities, id: \.self) { city in
                                SelectedCityChip(city: city, color: themeColor) {
                                    selectedCities.removeAll { $0 == city }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                
                // 热门城市
                VStack(alignment: .leading, spacing: 12) {
                    Text("job.intention.popular.cities".localized)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.horizontal, 20)
                    
                    ScrollView {
                        FlowLayout(spacing: 10) {
                            ForEach(JobIntentionPresets.cities, id: \.self) { city in
                                CityOptionChip(
                                    city: city,
                                    isSelected: selectedCities.contains(city),
                                    color: themeColor
                                ) {
                                    toggleCity(city)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 100)
                    }
                }
                
                Spacer()
            }
            .overlay(alignment: .bottom) {
                confirmButton
            }
            .navigationTitle("job.intention.select.cities".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text("\(selectedCities.count)/\(JobIntentionPresets.maxCities)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(themeColor)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(Color.tertiaryText)
                    }
                }
            }
        }
    }
    
    private var confirmButton: some View {
        Button(action: onConfirm) {
            Text("job.intention.confirm".localized)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(themeColor)
                .cornerRadius(16)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 34)
        .background(Color.secondaryBackground.opacity(0.95))
    }
    
    private func addCustomCity() {
        let city = customInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !city.isEmpty && !selectedCities.contains(city) && selectedCities.count < JobIntentionPresets.maxCities {
            selectedCities.append(city)
            customInput = ""
        }
    }
    
    private func toggleCity(_ city: String) {
        if selectedCities.contains(city) {
            selectedCities.removeAll { $0 == city }
        } else if selectedCities.count < JobIntentionPresets.maxCities {
            selectedCities.append(city)
        }
    }
}


// MARK: - City Chips

struct SelectedCityChip: View {
    let city: String
    let color: Color
    let onRemove: () -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Text(city)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
            
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(color)
        .cornerRadius(20)
    }
}

struct CityOptionChip: View {
    let city: String
    let isSelected: Bool
    let color: Color
    let onTap: () -> Void
    
    /// 是否为远程选项（使用特殊样式）
    private var isRemoteOption: Bool {
        city == "远程"
    }
    
    /// 远程选项使用绿色
    private var effectiveColor: Color {
        isRemoteOption ? Color(hex: "34C759") : color
    }
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                // 远程选项显示图标
                if isRemoteOption {
                    Image(systemName: "house.fill")
                        .font(.system(size: 11))
                }
                Text(city)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
            }
            .foregroundColor(isSelected ? .white : (isRemoteOption ? effectiveColor : Color.primaryText))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(isSelected ? effectiveColor : (isRemoteOption ? effectiveColor.opacity(0.12) : Color.tertiaryBackground))
            .cornerRadius(20)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(isRemoteOption && !isSelected ? effectiveColor.opacity(0.3) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Industry Selection Sheet

struct IndustrySelectionSheet: View {
    @Binding var selectedIndustries: [String]
    @Binding var customInput: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    
    private let themeColor = Color(hex: "FF9500")
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 自定义输入
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15))
                            .foregroundColor(Color.tertiaryText)
                        
                        TextField("job.intention.industry.input.placeholder".localized, text: $customInput)
                            .font(.system(size: 16))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(12)
                    
                    Button(action: addCustomIndustry) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(customInput.isEmpty || selectedIndustries.count >= JobIntentionPresets.maxIndustries ? Color.tertiaryText : themeColor)
                    }
                    .disabled(customInput.isEmpty || selectedIndustries.count >= JobIntentionPresets.maxIndustries)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                
                // 已选行业
                if !selectedIndustries.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("job.intention.selected.industries".localized)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        FlowLayout(spacing: 10) {
                            ForEach(selectedIndustries, id: \.self) { industry in
                                SelectedCityChip(city: industry, color: themeColor) {
                                    selectedIndustries.removeAll { $0 == industry }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                
                // 热门行业
                VStack(alignment: .leading, spacing: 12) {
                    Text("job.intention.popular.industries".localized)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.horizontal, 20)
                    
                    ScrollView {
                        FlowLayout(spacing: 10) {
                            ForEach(JobIntentionPresets.industries, id: \.self) { industry in
                                CityOptionChip(
                                    city: industry,
                                    isSelected: selectedIndustries.contains(industry),
                                    color: themeColor
                                ) {
                                    toggleIndustry(industry)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 100)
                    }
                }
                
                Spacer()
            }
            .overlay(alignment: .bottom) {
                Button(action: onConfirm) {
                    Text("job.intention.confirm".localized)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(themeColor)
                        .cornerRadius(16)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 34)
                .background(Color.secondaryBackground.opacity(0.95))
            }
            .navigationTitle("job.intention.select.industries".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text("\(selectedIndustries.count)/\(JobIntentionPresets.maxIndustries)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(themeColor)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(Color.tertiaryText)
                    }
                }
            }
        }
    }
    
    private func addCustomIndustry() {
        let industry = customInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !industry.isEmpty && !selectedIndustries.contains(industry) && selectedIndustries.count < JobIntentionPresets.maxIndustries {
            selectedIndustries.append(industry)
            customInput = ""
        }
    }
    
    private func toggleIndustry(_ industry: String) {
        if selectedIndustries.contains(industry) {
            selectedIndustries.removeAll { $0 == industry }
        } else if selectedIndustries.count < JobIntentionPresets.maxIndustries {
            selectedIndustries.append(industry)
        }
    }
}

#Preview {
    NavigationView {
        JobIntentionEditView()
    }
}

import SwiftUI
import AuthenticationServices

struct ProfileView: View {
    @EnvironmentObject var dataManager: DataManager
//    @EnvironmentObject var themeManager: ThemeManager
    @ObservedObject private var profileManager = UserProfileManager.shared
    @ObservedObject private var authService = AuthService.shared
    
    @State private var showingEditProfile = false
    @State private var showingLogin = false
    @State private var showingLogoutAlert = false
    
    // 求职记录统计数据
    @State private var appliedCount = 0
    @State private var interviewingCount = 2
    @State private var offerCount = 0
    
    var body: some View {
        if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
            PublicTrackProfileView()
                .environmentObject(dataManager)
        } else {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            ScrollView {
                VStack(spacing: 6) {
                    // 页面标题
                    HStack {
                        Text(LocalizedStrings.profileTitle.localized)
                            .font(.system(size: 22, weight: .bold))
                        
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    
                    // 用户信息模块
                    userInfoSection

                    // 求职工具区域
                    VStack(spacing: 5) {
                        Text("profile.tools".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                        
                        if TrackerFeatureFlags.careerProfile { NavigationLink(destination: CareerProfileView()) {
                            SettingsRowWithSubtitle(
                                icon: "person.text.rectangle",
                                iconColor: Color(hex: "007AFF"),
                                title: "career.profile.title".localized,
                                subtitle: "career.profile.subtitle".localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        }
                        
                        if TrackerFeatureFlags.mbti { NavigationLink(destination: MBTITestEntryView()) {
                            SettingsRowWithSubtitle(
                                icon: "puzzlepiece.extension",
                                iconColor: Color(hex: "FF8C42"),
                                title: "mbti.entry.title".localized,
                                subtitle: "mbti.entry.subtitle".localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        }
                        
                        NavigationLink(destination: ResumeManagementView()) {
                            SettingsRowWithSubtitle(
                                icon: "doc.text",
                                iconColor: Color.secondaryAccent,
                                title: LocalizedStrings.profileResumeManagement.localized,
                                subtitle: "profile.resume.subtitle".localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        NavigationLink(destination: JobArchiveView().environmentObject(dataManager)) {
                            SettingsRowWithSubtitle(
                                icon: "archivebox",
                                iconColor: Color(hex: "AF52DE"),
                                title: "profile.job.archive.tool".localized,
                                subtitle: "profile.job.archive.subtitle".localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())

                        if TrackerFeatureFlags.releaseCAdvancedOrganization {
                            NavigationLink(destination: WorkflowManagementView().environmentObject(dataManager)) {
                                SettingsRowWithSubtitle(
                                    icon: "point.3.connected.trianglepath.dotted",
                                    iconColor: Color(hex: "5856D6"),
                                    title: "workflow.title".localized,
                                    subtitle: "workflow.subtitle".localized
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.vertical, 8)
                    
                    // 设置区域
                    VStack(spacing: 5) {
                        Text(LocalizedStrings.profileSettings.localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)

                        if TrackerFeatureFlags.emailConnections {
                            NavigationLink(destination: MailConnectionsView().environmentObject(dataManager)) {
                                SettingsRow(
                                    icon: "envelope.badge",
                                    iconColor: Color(hex: "007AFF"),
                                    title: "mail.connections.title".localized
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        
                        NavigationLink(destination: DataImportExportView().environmentObject(dataManager)) {
                            SettingsRow(
                                icon: "arrow.up.arrow.down.circle",
                                iconColor: Color(hex: "FF6B35"),
                                title: LocalizedStrings.profileDataSync.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        NavigationLink(destination: LanguageSettingsView().environmentObject(LanguageManager.shared)) {
                            SettingsRow(
                                icon: "globe",
                                iconColor: Color(hex: "5AC8FA"),
                                title: LocalizedStrings.profileLanguageSettings.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        NavigationLink(destination: AppearanceSettingsView().environmentObject(ThemeManager.shared)) {
                            SettingsRow(
                                icon: "paintbrush.fill",
                                iconColor: Color(hex: "9B59B6"),
                                title: LocalizedStrings.appearanceSettings.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
//                        NavigationLink(destination: NotificationSettingsView()) {
//                            SettingsRow(
//                                icon: "bell",
//                                iconColor: Color.warning,
//                                title: "通知设置"
//                            )
//                        }
//                        
//                        NavigationLink(destination: HelpAndFeedbackView()) {
//                            SettingsRow(
//                            icon: "questionmark.circle",
//                                iconColor: Color.secondaryAccent,
//                            title: "帮助与反馈"
//                        )
//                        }
                            

                        }
                        .padding(.vertical, 8)
                        
                        // 订阅状态区域
                        VStack(spacing: 5) {
                            Text(LocalizedStrings.profileSubscriptionManagement.localized)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                            
                                                    NavigationLink(destination: SubscriptionUpgradeView().environmentObject(dataManager)) {
                            SettingsRow(
                                icon: "crown.fill",
                                iconColor: Color(hex: "FFD700"),
                                title: LocalizedStrings.profileUpgradeSubscription.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        #if DEBUG
                        NavigationLink(destination: StoreKitTestView().environmentObject(dataManager)) {
                            SettingsRow(
                                icon: "hammer.fill",
                                iconColor: Color(hex: "FF6B6B"),
                                title: "StoreKit 测试"
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        #endif
                        }
                        .padding(.vertical, 8)
                        
                        // 服务条款区域
                        VStack(spacing: 5) {
                            Text(LocalizedStrings.profileServiceTerms.localized)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                            
                            Button(action: {
                                openURL("https://stevyin.com/jobpal/privacy")
                            }) {
                                SettingsRow(
                                    icon: "lock.shield",
                                    iconColor: Color(hex: "34C759"),
                                    title: LocalizedStrings.profilePrivacyPolicy.localized
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            Button(action: {
                                openURL("https://stevyin.com/jobpal/terms")
                            }) {
                                SettingsRow(
                                    icon: "doc.text.below.ecg",
                                    iconColor: Color(hex: "FF9500"),
                                    title: LocalizedStrings.profileUserAgreement.localized
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            NavigationLink(destination: AboutUsView()) {
                                SettingsRow(
                                icon: "info.circle",
                                iconColor: Color(hex: "8E8E93"),
                                title: LocalizedStrings.profileAboutUs.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.vertical, 8)
                    .padding(.top, 8)
                    
                    // 退出登录按钮（仅登录后显示）
                    if authService.isLoggedIn {
                        logoutSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 120) // 增加底部padding给TabBar留空间
            }
        }
        .sheet(isPresented: $showingEditProfile) {
            EditProfileView()
        }
        .sheet(isPresented: $showingLogin) {
            LoginView()
        }
        .onAppear {
            updateJobStatistics()
            // 进入我的页面时自动刷新用户状态和求职意向
            if authService.isLoggedIn {
                Task {
                    // 刷新用户状态（包括 Pro 状态）
                    await authService.refreshUserStatus()
                    // 刷新求职意向
                    await profileManager.loadJobIntentionFromServer()
                }
            }
        }
        .onReceive(dataManager.$jobs) { _ in
            updateJobStatistics()
        }
        .refreshOnLanguageChange()
        }
    }
    
    // 打开外部链接的方法
    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }

    // 用户信息部分
    private var userInfoSection: some View {
        VStack(spacing: 12) {
            // 用户名片卡
            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    // 用户头像 - 点击进入账号设置
                    if authService.isLoggedIn {
                        NavigationLink(destination: AccountSettingsView()) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: "E1F0FF"))
                                    .frame(width: 56, height: 56)
                                
                                Text(String(displayName.prefix(1)))
                                    .font(.system(size: 28, weight: .medium))
                                    .foregroundColor(Color.secondaryAccent)
                            }
                            .overlay(
                                Circle()
                                    .stroke(Color(hex: "C7E2FF"), lineWidth: 2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        ZStack {
                            Circle()
                                .fill(Color(hex: "E1F0FF"))
                                .frame(width: 56, height: 56)
                            
                            Text(String(displayName.prefix(1)))
                                .font(.system(size: 28, weight: .medium))
                                .foregroundColor(Color.secondaryAccent)
                        }
                        .overlay(
                            Circle()
                                .stroke(Color(hex: "C7E2FF"), lineWidth: 2)
                        )
                    }
                    
                    // 用户信息 - 点击进入账号设置
                    if authService.isLoggedIn {
                        NavigationLink(destination: AccountSettingsView()) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Text(displayName)
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color.primaryText)
                                    
                                    // 版本标签
                                    UserVersionTag(isSubscriptionActive: dataManager.isSubscriptionActive)
                                }
                                
                                Text("login.status.logged.in".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color(hex: "34C759"))
                            }
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(displayName)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(Color.primaryText)
                                
                                // 版本标签
                                UserVersionTag(isSubscriptionActive: dataManager.isSubscriptionActive)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // 编辑按钮或登录按钮
                    if authService.isLoggedIn {
                        NavigationLink(destination: AccountSettingsView()) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 20))
                                .foregroundColor(Color.tertiaryText)
                                .padding(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                    } else {
                        Button(action: {
                            showingLogin = true
                        }) {
                            Text("login.button".localized)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                                .background(Color(hex: "007AFF"))
                                .cornerRadius(16)
                        }
                    }
                }
                
                // 求职意向区域 - 与鸿蒙版本保持一致
                jobIntentionSection
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // 显示名称
    private var displayName: String {
        if authService.isLoggedIn {
            return authService.displayName
        }
        // 未登录时显示"未名"，不显示缓存的用户名
        return "user.default.name".localized
    }
    
    // 求职意向区域 - 与鸿蒙版本保持一致
    @State private var showJobIntentionEdit = false
    
    private var jobIntentionSection: some View {
        Group {
            if profileManager.hasJobIntention, let intention = profileManager.jobIntention {
                // 已设置求职意向 - 显示名片，点击可编辑
                NavigationLink(destination: JobIntentionEditView()) {
                    VStack(alignment: .leading, spacing: 0) {
                        // 第一行：期望职位 + 箭头
                        HStack(spacing: 8) {
                            Text("🎯")
                                .font(.system(size: 20))
                            
                            Text(intention.position.isEmpty ? "job.intention.position.unset".localized : intention.position)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(intention.position.isEmpty ? Color.tertiaryText : Color.primaryText)
                                .lineLimit(1)
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14))
                                .foregroundColor(Color.tertiaryText)
                        }
                        .padding(.top, 16)
                        
                        // 第二行：核心标签（经验、学历、薪资、工作类型、行业）
                        if hasJobIntentionTags(intention) {
                            JobIntentionTagsFlowLayout(spacing: 8) {
                                // 工作经验标签
                                JobIntentionTag(text: intention.experience.displayName, color: Color(hex: "FF2D55"))
                                
                                // 学历标签
                                JobIntentionTag(text: intention.education.displayName, color: Color(hex: "007AFF"))
                                
                                // 薪资标签
                                JobIntentionTag(text: intention.salaryRange.displayText, color: Color(hex: "34C759"))
                                
                                // 求职类型标签
                                JobIntentionTag(text: intention.jobType.displayName, color: Color(hex: "FF9500"))
                                
                                // 行业标签
                                ForEach(intention.industries, id: \.self) { industry in
                                    JobIntentionTag(text: industry, color: Color(hex: "FF9500"))
                                }
                            }
                            .padding(.top, 10)
                        }
                        
                        // 第三行：城市偏好（左下角，和发现页面保持一致）
                        if !intention.workCities.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.secondaryText)
                                
                                Text(formatCitiesForProfile(intention.workCities))
                                    .font(.system(size: 13))
                                    .foregroundColor(Color.secondaryText)
                                    .lineLimit(1)
                            }
                            .padding(.top, 8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                // 未设置求职意向 - 显示引导
                NavigationLink(destination: JobIntentionEditView()) {
                    HStack(spacing: 12) {
                        Text("🎯")
                            .font(.system(size: 24))
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("job.intention.setup.title".localized)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color.primaryText)
                            
                            Text("job.intention.setup.subtitle".localized)
                                .font(.system(size: 13))
                                .foregroundColor(Color.tertiaryText)
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14))
                            .foregroundColor(Color.tertiaryText)
                    }
                    .padding(.top, 16)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
    
    private func hasJobIntentionTags(_ intention: JobIntention) -> Bool {
        // 工作经验总是有值，所以始终显示标签区域
        true
    }
    
    // 格式化城市显示（和发现页面保持一致）
    private func formatCitiesForProfile(_ cities: [String]) -> String {
        if cities.count <= 3 {
            return cities.joined(separator: " · ")
        } else {
            return cities.prefix(3).joined(separator: " · ") + " 等\(cities.count)个城市"
        }
    }
    
    // 退出登录区域
    private var logoutSection: some View {
        VStack(spacing: 0) {
            Button(action: {
                showingLogoutAlert = true
            }) {
                Text("login.logout".localized)
                    .font(.system(size: 16))
                    .foregroundColor(Color(hex: "FF3B30"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
            }
            
            Text("profile.complete.info.hint".localized)
                .font(.system(size: 12))
                .foregroundColor(Color.tertiaryText)
                .padding(.top, 16)
        }
        .padding(.vertical, 8)
        .alert("login.logout.confirm.title".localized, isPresented: $showingLogoutAlert) {
            Button("common.cancel".localized, role: .cancel) { }
            Button("login.logout".localized, role: .destructive) {
                authService.logout()
            }
        } message: {
            Text("login.logout.confirm.message".localized)
        }
    }
    
    // 求职记录部分 - 重新设计
    private var jobRecordSection: some View {
        VStack(spacing: 0) {
            // 标题行
            HStack {
                Text("profile.job.archive".localized)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                NavigationLink(destination: JobArchiveView().environmentObject(dataManager)) {
                    Text(LocalizedStrings.profileViewAll.localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.primaryAccent)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            
            // 数据展示 - 显示归档统计
            HStack(spacing: 0) {
                JobStatusItem(
                    count: dataManager.getFinalStatusJobs().count,
                    label: "jobarchive.total".localized
                )
                
                Divider()
                    .frame(height: 30)
                
                JobStatusItem(
                    count: dataManager.getFinalStatusJobs().filter { $0.status == .offer }.count,
                    label: "jobarchive.offered".localized
                )
                
                Divider()
                    .frame(height: 30)
                
                JobStatusItem(
                    count: dataManager.getFinalStatusJobs().filter { $0.status == .rejected }.count,
                    label: "jobarchive.rejected".localized
                )
            }
            .padding(.bottom, 16)
        }
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    // 更新求职统计数据
    private func updateJobStatistics() {
        appliedCount = dataManager.getJobCount(forStatus: .applied)
        interviewingCount = dataManager.getJobCount(forStatus: .interviewing)
        offerCount = dataManager.getJobCount(forStatus: .offer)
    }
}

// 新的求职状态项目组件
struct JobStatusItem: View {
    var count: Int
    var label: String
    
    var body: some View {
        VStack(spacing: 6) {
            Text("\(count)")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
        }
    }

// 求职记录详情页 - 简化列表视图
struct JobRecordDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var searchText = ""
    @State private var selectedStatus: JobStatus? = nil
    @State private var sortOption: SortOption = .dateDescending
    
    enum SortOption: String, CaseIterable {
        case dateDescending = "date.descending"
        case dateAscending = "date.ascending"
        case companyName = "company.name"
        case status = "status"
        
        var displayName: String {
            switch self {
            case .dateDescending:
                return "job.record.sort.date.descending".localized
            case .dateAscending:
                return "job.record.sort.date.ascending".localized
            case .companyName:
                return "job.record.sort.company".localized
            case .status:
                return "job.record.sort.status".localized
            }
        }
    }
    
    var filteredJobs: [Job] {
        var jobs = dataManager.jobs
        
        // 状态筛选
        if let status = selectedStatus {
            jobs = jobs.filter { $0.status == status }
        }
        
        // 搜索过滤
        if !searchText.isEmpty {
            jobs = jobs.filter {
                $0.companyName.lowercased().contains(searchText.lowercased()) ||
                $0.position.lowercased().contains(searchText.lowercased())
            }
        }
        
        // 排序
        switch sortOption {
        case .dateDescending:
            jobs = jobs.sorted { ($0.applicationDate ?? Date.distantPast) > ($1.applicationDate ?? Date.distantPast) }
        case .dateAscending:
            jobs = jobs.sorted { ($0.applicationDate ?? Date.distantPast) < ($1.applicationDate ?? Date.distantPast) }
        case .companyName:
            jobs = jobs.sorted { $0.companyName < $1.companyName }
        case .status:
            jobs = jobs.sorted { $0.status.rawValue < $1.status.rawValue }
        }
        
        // 置顶的职位优先
        return jobs.sorted { job1, job2 in
            if job1.isPinned != job2.isPinned {
                return job1.isPinned && !job2.isPinned
            }
            return false
        }
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            VStack(spacing: 0) {
                // 搜索栏
                SearchBarView(text: $searchText, placeholder: LocalizedStrings.dashboardSearch.localized)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .padding(.top, 8)
                
                // 筛选和排序栏
                HStack(spacing: 12) {
                    // 状态筛选
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            FilterTagView(title: LocalizedStrings.dashboardAll.localized, isActive: selectedStatus == nil) {
                                selectedStatus = nil
                            }
                            
                            ForEach(JobStatus.allCases) { status in
                                FilterTagView(title: status.displayName, isActive: selectedStatus == status) {
                                    selectedStatus = status
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    
                    // 排序按钮
                    Menu {
                        ForEach(SortOption.allCases, id: \.self) { option in
                            Button(action: {
                                sortOption = option
                            }) {
                                HStack {
                                    Text(option.displayName)
                                    if sortOption == option {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                            .padding(8)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(8)
                    }
                }
                .padding(.bottom, 8)
                
                // 统计信息
                if !dataManager.jobs.isEmpty {
                    HStack(spacing: 16) {
                        StatItem(count: dataManager.jobs.count, label: "job.record.total".localized)
                        StatItem(count: dataManager.getJobCount(forStatus: .applied), label: LocalizedStrings.profileApplied.localized)
                        StatItem(count: dataManager.getJobCount(forStatus: .interviewing), label: LocalizedStrings.profileInterviewed.localized)
                        StatItem(count: dataManager.getJobCount(forStatus: .offer), label: LocalizedStrings.profileOffered.localized)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                
                // 职位列表
                if filteredJobs.isEmpty {
                    // 空状态
                    VStack(spacing: 16) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 50))
                            .foregroundColor(Color.secondaryText)
                        
                        Text("job.record.no.results".localized)
                            .font(.system(size: 16))
                            .foregroundColor(Color.secondaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 100)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(filteredJobs) { job in
                                NavigationLink(destination: JobDetailView(job: job).environmentObject(dataManager)) {
                                    SimpleJobRowView(job: job)
                                }
                                .buttonStyle(PlainButtonStyle())
                                
                                if job.id != filteredJobs.last?.id {
                                    Divider()
                                        .background(Color.divider)
                                        .padding(.leading, 16)
                                }
                            }
                        }
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 100)
                    }
                }
            }
        }
        .navigationTitle(LocalizedStrings.jobRecordTitle.localized)
        .refreshOnLanguageChange()
    }
}

// 简化的职位列表项
struct SimpleJobRowView: View {
    var job: Job
    
    var body: some View {
        HStack(spacing: 12) {
            // 状态指示器
            Circle()
                .fill(job.status.color)
                .frame(width: 8, height: 8)
            
            // 公司和职位信息
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if job.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                    }
                    
                    Text(job.companyName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                }
                
                Text(job.position)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
            
            // 状态标签和日期
            VStack(alignment: .trailing, spacing: 4) {
                // 状态标签
                Text(job.status.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(job.status.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(job.status.color.opacity(0.1))
                    .cornerRadius(8)
                
                // 申请日期
                if let appDate = job.applicationDate {
                    Text(formatDate(appDate))
                        .font(.system(size: 12))
                        .foregroundColor(Color.tertiaryText)
                }
            }
            
            // 右箭头
            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
            formatter.dateFormat = "MM月dd日"
        } else {
            formatter.dateFormat = "MMM dd"
        }
        return formatter.string(from: date)
    }
}

// 统计项组件
struct StatItem: View {
    var count: Int
    var label: String
    
    var body: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Color.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondaryBackground)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.divider, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
}

// 设置行
struct SettingsRow: View {
    var icon: String
    var iconColor: Color
    var title: String
    
    var body: some View {
        HStack {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 32, height: 32)
                
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(iconColor)
            }
            
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(Color.primaryText)
                .padding(.leading, 12)
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(Color.secondaryBackground)
        .cornerRadius(10)
    }
}

// 带副标题的设置行
struct SettingsRowWithSubtitle: View {
    var icon: String
    var iconColor: Color
    var title: String
    var subtitle: String
    
    var body: some View {
        HStack {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 32, height: 32)
                
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(iconColor)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(Color.primaryText)
                
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
            }
            .padding(.leading, 12)
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(Color.secondaryBackground)
        .cornerRadius(10)
    }
}

struct EditProfileView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject private var profileManager = UserProfileManager.shared
    @ObservedObject private var authService = AuthService.shared
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 16) {
                        // 头像和登录状态
                        userHeaderSection
                        
                        // 基本信息
                        basicInfoSection
                        
                        // 联系方式
                        contactInfoSection
                        
                        // 退出登录按钮
                        if authService.isLoggedIn {
                            logoutButton
                        }
                        
                        // 提示文字
                        Text("profile.complete.info.hint".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.tertiaryText)
                            .padding(.top, 8)
                    }
                    .padding(16)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitle("profile.account.settings".localized, displayMode: .inline)
            .navigationBarItems(
                leading: Button(action: {
                    presentationMode.wrappedValue.dismiss()
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                }
            )
        }
    }
    
    // MARK: - User Header Section
    private var userHeaderSection: some View {
        VStack(spacing: 12) {
            // 头像
            ZStack {
                Circle()
                    .fill(Color(hex: "007AFF"))
                    .frame(width: 70, height: 70)
                
                Text(displayInitial)
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(.white)
            }
            
            // 用户名
            Text(displayName)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(Color.primaryText)
            
            // 登录状态
            if authService.isLoggedIn {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                    Text("login.status.logged.in".localized)
                        .font(.system(size: 13))
                }
                .foregroundColor(Color(hex: "34C759"))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(hex: "34C759").opacity(0.1))
                .cornerRadius(4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(12)
    }
    
    // MARK: - Basic Info Section
    private var basicInfoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("profile.basic.info".localized)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.secondaryText)
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
            
            VStack(spacing: 0) {
                // 用户名
                NavigationLink(destination: EditFieldView(
                    title: "profile.username".localized,
                    field: .username,
                    value: authService.nickname ?? profileManager.userName
                )) {
                    SettingItemRow(
                        title: "profile.username".localized,
                        value: authService.nickname ?? profileManager.userName
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
            .background(Color(UIColor.systemBackground))
            .cornerRadius(12)
        }
    }
    
    // MARK: - Contact Info Section
    private var contactInfoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("profile.contact.info".localized)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.secondaryText)
                .padding(.horizontal, 4)
                .padding(.bottom, 8)
            
            VStack(spacing: 0) {
                // 手机号
                NavigationLink(destination: EditFieldView(
                    title: "profile.phone".localized,
                    field: .phone,
                    value: authService.phone ?? ""
                )) {
                    SettingItemRow(
                        title: "profile.phone".localized,
                        value: formatPhone(authService.phone)
                    )
                }
                .buttonStyle(PlainButtonStyle())
                
                Divider()
                    .padding(.leading, 16)
                
                // 邮箱
                NavigationLink(destination: EditFieldView(
                    title: "profile.email".localized,
                    field: .email,
                    value: ""  // TODO: 从服务器获取
                )) {
                    SettingItemRow(
                        title: "profile.email".localized,
                        value: "profile.not.set".localized
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
            .background(Color(UIColor.systemBackground))
            .cornerRadius(12)
        }
    }
    
    // MARK: - Logout Button
    private var logoutButton: some View {
        Button(action: {
            authService.logout()
            presentationMode.wrappedValue.dismiss()
        }) {
            Text("login.logout".localized)
                .font(.system(size: 16))
                .foregroundColor(Color(hex: "FF3B30"))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(12)
        }
        .padding(.top, 8)
    }
    
    // MARK: - Helpers
    private var displayName: String {
        if let nickname = authService.nickname, !nickname.isEmpty {
            return nickname
        }
        if !profileManager.userName.isEmpty {
            return profileManager.userName
        }
        return "user.default.name".localized
    }
    
    private var displayInitial: String {
        let name = displayName
        if let first = name.first {
            return String(first).uppercased()
        }
        return "👤"
    }
    
    private func formatPhone(_ phone: String?) -> String {
        guard let phone = phone, phone.count == 11 else {
            return "profile.not.set".localized
        }
        let start = phone.prefix(3)
        let end = phone.suffix(4)
        return "\(start)****\(end)"
    }
}

// MARK: - Setting Item Row
struct SettingItemRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(Color.primaryText)
                .frame(width: 80, alignment: .leading)
            
            Spacer()
            
            Text(value.isEmpty ? "profile.not.set".localized : value)
                .font(.system(size: 16))
                .foregroundColor(value.isEmpty || value == "profile.not.set".localized ? Color.tertiaryText : Color.primaryText)
                .lineLimit(1)
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
                .padding(.leading, 8)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }
}

// MARK: - Edit Field View
enum EditFieldType {
    case username
    case phone
    case email
}

struct EditFieldView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var profileManager = UserProfileManager.shared
    
    let title: String
    let field: EditFieldType
    @State private var inputValue: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    
    init(title: String, field: EditFieldType, value: String) {
        self.title = title
        self.field = field
        self._inputValue = State(initialValue: value)
    }
    
    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                // 输入框
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                    
                    TextField(placeholderText, text: $inputValue)
                        .font(.system(size: 16))
                        .padding(16)
                        .background(Color(UIColor.systemBackground))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color(UIColor.separator), lineWidth: 1)
                        )
                        .keyboardType(keyboardType)
                        .autocapitalization(field == .email ? .none : .words)
                        .disabled(field == .phone) // 手机号不可编辑
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                
                // 错误信息
                if let error = errorMessage {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(Color(hex: "FF3B30"))
                        .padding(.horizontal, 16)
                }
                
                // 提示信息
                if field == .phone {
                    Text("profile.phone.cannot.edit".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.horizontal, 16)
                }
                
                Spacer()
                
                // 保存按钮
                if field != .phone {
                    Button(action: saveField) {
                        HStack {
                            if isSaving {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            }
                            Text("profile.save.button".localized)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(isSaving ? Color.gray : Color(hex: "007AFF"))
                        .cornerRadius(12)
                    }
                    .disabled(isSaving)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 34)
                }
            }
        }
        .navigationBarTitle(title, displayMode: .inline)
    }
    
    private var placeholderText: String {
        switch field {
        case .username:
            return "profile.username.placeholder".localized
        case .phone:
            return "profile.phone.placeholder".localized
        case .email:
            return "profile.email.placeholder".localized
        }
    }
    
    private var keyboardType: UIKeyboardType {
        switch field {
        case .username:
            return .default
        case .phone:
            return .phonePad
        case .email:
            return .emailAddress
        }
    }
    
    private func saveField() {
        guard !inputValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "profile.field.empty.error".localized
            return
        }
        
        isSaving = true
        errorMessage = nil
        
        Task {
            do {
                switch field {
                case .username:
                    try await updateUsername(inputValue)
                case .email:
                    try await updateEmail(inputValue)
                case .phone:
                    break // 手机号不可编辑
                }
                
                await MainActor.run {
                    isSaving = false
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func updateUsername(_ name: String) async throws {
        // 更新本地
        profileManager.userName = name
        
        // 如果已登录，同步到服务器
        if authService.isLoggedIn, let token = authService.token {
            let url = URL(string: "http://120.55.96.42:8000/api/auth/user/profile")!
            var request = URLRequest(url: url)
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            
            let body = ["nickname": name]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            
            let (_, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                await MainActor.run {
                    authService.nickname = name
                }
            }
        }
    }
    
    private func updateEmail(_ email: String) async throws {
        // 验证邮箱格式
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format: "SELF MATCHES %@", emailRegex)
        guard emailPredicate.evaluate(with: email) else {
            throw NSError(domain: "", code: 0, userInfo: [NSLocalizedDescriptionKey: "profile.email.invalid".localized])
        }
        
        // 如果已登录，同步到服务器
        if authService.isLoggedIn, let token = authService.token {
            let url = URL(string: "http://120.55.96.42:8000/api/auth/user/profile")!
            var request = URLRequest(url: url)
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            
            let body = ["email": email]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            
            let (_, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                await MainActor.run {
                    authService.email = email
                }
            }
        }
    }
}

// 用户版本标签组件
struct UserVersionTag: View {
    let isSubscriptionActive: Bool
    
    var body: some View {
        HStack(spacing: 3) {
            if isSubscriptionActive {
                // Pro版标签 - 金色设计
                Image(systemName: "crown.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Color(hex: "FFD700"))
                
                Text(LocalizedStrings.profileProVersion.localized)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(hex: "FFD700"))
            } else {
                // 免费版标签
                Text(LocalizedStrings.profileFreeVersion.localized)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(hex: "999999"))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSubscriptionActive ? 
                    Color(hex: "FFD700").opacity(0.1) : 
                    Color(hex: "F0F0F0")
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isSubscriptionActive ? Color(hex: "FFD700").opacity(0.3) : Color.clear, lineWidth: 1)
        )
    }
}

// 求职意向标签组件 - 与鸿蒙版本保持一致
struct JobIntentionTag: View {
    let text: String
    let color: Color
    
    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.1))
            .cornerRadius(12)
    }
}

// 求职意向标签流式布局
struct JobIntentionTagsFlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        
        for (index, subview) in subviews.enumerated() {
            if index < result.positions.count {
                subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                          y: bounds.minY + result.positions[index].y),
                              proposal: .unspecified)
            }
        }
    }
    
    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var totalWidth: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            
            positions.append(CGPoint(x: currentX, y: currentY))
            
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
        }
        
        totalHeight = currentY + lineHeight
        
        return (CGSize(width: totalWidth, height: totalHeight), positions)
    }
}

// 兼容旧版本的求职意向标签展示组件
struct JobIntentionTagView: View {
    let intention: JobIntention
    
    var body: some View {
        HStack(spacing: 4) {
            Text(intention.position)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Color.primaryText)
            
            if !intention.expectedSalary.isEmpty {
                Text("·")
                    .foregroundColor(Color.tertiaryText)
                
                Text(intention.expectedSalary)
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryAccent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.tertiaryBackground)
        .cornerRadius(8)
    }
}

// JobIntentionFlowLayout 用于自动换行的标签布局（求职意向专用）
struct JobIntentionFlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        
        for (index, subview) in subviews.enumerated() {
            if index < result.positions.count {
                subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                          y: bounds.minY + result.positions[index].y),
                              proposal: .unspecified)
            }
        }
    }
    
    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var totalWidth: CGFloat = 0
        
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            
            positions.append(CGPoint(x: currentX, y: currentY))
            
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
        }
        
        totalHeight = currentY + lineHeight
        
        return (CGSize(width: totalWidth, height: totalHeight), positions)
    }
}

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        ProfileView()
            .environmentObject(DataManager())
            .environmentObject(ThemeManager.shared)
    }
} 

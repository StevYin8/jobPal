import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var dataManager: DataManager
//    @EnvironmentObject var themeManager: ThemeManager
    @ObservedObject private var profileManager = UserProfileManager.shared
    
    @State private var showingEditProfile = false
    
    // 求职记录统计数据
    @State private var appliedCount = 0
    @State private var interviewingCount = 2
    @State private var offerCount = 0
    
    var body: some View {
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
                    
                    // 求职记录模块 - 修改为新的样式
                    jobRecordSection
                    
                    // 求职工具区域
                    VStack(spacing: 5) {
                        Text("profile.tools".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                        
                        NavigationLink(destination: MBTITestEntryView()) {
                            SettingsRowWithSubtitle(
                                icon: "puzzlepiece.extension",
                                iconColor: Color(hex: "FF8C42"),
                                title: "mbti.entry.title".localized,
                                subtitle: "mbti.entry.subtitle".localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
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
                        
                        NavigationLink(destination: ResumeManagementView()) {
                            SettingsRow(
                                icon: "doc.text",
                                iconColor: Color.secondaryAccent,
                                title: LocalizedStrings.profileResumeManagement.localized
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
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
                                openURL("https://v0-stev-yin-portfolio.vercel.app/jobpal/privacy")
                            }) {
                                SettingsRow(
                                    icon: "lock.shield",
                                    iconColor: Color(hex: "34C759"),
                                    title: LocalizedStrings.profilePrivacyPolicy.localized
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            Button(action: {
                                openURL("https://v0-stev-yin-portfolio.vercel.app/jobpal/terms")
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
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 120) // 增加底部padding给TabBar留空间
            }
        }
        .sheet(isPresented: $showingEditProfile) {
            EditProfileView()
        }
        .onAppear {
            updateJobStatistics()
        }
        .onReceive(dataManager.$jobs) { _ in
            updateJobStatistics()
        }
        .refreshOnLanguageChange()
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
            HStack(spacing: 16) {
                // 用户头像
                ZStack {
                    Circle()
                        .fill(Color(hex: "E1F0FF"))
                        .frame(width: 80, height: 80)
                    
                    Text(String(profileManager.displayName.prefix(1)))
                        .font(.system(size: 36, weight: .medium))
                        .foregroundColor(Color.secondaryAccent)
                }
                .overlay(
                    Circle()
                        .stroke(Color(hex: "C7E2FF"), lineWidth: 2)
                )
                
                // 用户信息
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(profileManager.displayName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        
                        // 版本标签
                        UserVersionTag(isSubscriptionActive: dataManager.isSubscriptionActive)
                    }
                    
                    Text(profileManager.userTitle.isEmpty ? "profile.job.title.placeholder".localized : profileManager.userTitle)
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                // 编辑按钮
                Button(action: {
                    showingEditProfile = true
                }) {
                    Text(LocalizedStrings.profileEdit.localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.tertiaryBackground)
                        .cornerRadius(16)
                }
            }
            
            // 求职意向展示
            if profileManager.hasJobIntentions {
                Divider()
                    .padding(.horizontal, 4)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("profile.job.intention.title".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                    
                    JobIntentionFlowLayout(spacing: 8) {
                        ForEach(profileManager.validJobIntentions) { intention in
                            JobIntentionTagView(intention: intention)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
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
    
    @State private var tempUserName: String = ""
    @State private var tempUserTitle: String = ""
    @State private var tempJobIntentions: [JobIntention] = []
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(LocalizedStrings.profilePersonalInfo.localized)) {
                    TextField(LocalizedStrings.profileName.localized, text: $tempUserName)
                    TextField(LocalizedStrings.profileJobTitle.localized, text: $tempUserTitle)
                }
                
                // 求职意向部分
                Section(header: jobIntentionHeader) {
                    if tempJobIntentions.isEmpty {
                        Text("profile.job.intention.empty".localized)
                            .foregroundColor(Color.secondaryText)
                            .font(.system(size: 14))
                    } else {
                        ForEach($tempJobIntentions) { $intention in
                            JobIntentionRowView(
                                intention: $intention,
                                onDelete: {
                                    withAnimation {
                                        tempJobIntentions.removeAll { $0.id == intention.id }
                                    }
                                }
                            )
                        }
                    }
                }
                
                Section {
                    Button(LocalizedStrings.profileSaveButton.localized) {
                        // 过滤掉无效的意向
                        let validIntentions = tempJobIntentions.filter { $0.isValid }
                        profileManager.updateProfile(name: tempUserName, title: tempUserTitle, intentions: validIntentions)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .foregroundColor(Color(hex: "007AFF"))
                }
            }
            .navigationBarTitle(LocalizedStrings.profileEditProfile.localized, displayMode: .inline)
            .navigationBarItems(
                leading: Button(LocalizedStrings.profileCancelButton.localized) {
                    presentationMode.wrappedValue.dismiss()
                }
            )
            .onAppear {
                tempUserName = profileManager.userName
                tempUserTitle = profileManager.userTitle
                tempJobIntentions = profileManager.jobIntentions
            }
        }
    }
    
    // 求职意向标题栏（包含添加按钮）
    private var jobIntentionHeader: some View {
        HStack {
            Text("profile.job.intention.title".localized)
            Spacer()
            Button(action: {
                withAnimation {
                    tempJobIntentions.append(JobIntention.empty())
                }
            }) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color.primaryAccent)
            }
        }
    }
}

// 求职意向行组件
struct JobIntentionRowView: View {
    @Binding var intention: JobIntention
    var onDelete: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("profile.job.intention.position.placeholder".localized, text: $intention.position)
                    .font(.system(size: 16))
                
                Button(action: onDelete) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(Color.error)
                }
            }
            
            HStack {
                Image(systemName: "yensign.circle")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                
                TextField("profile.job.intention.salary.placeholder".localized, text: $intention.expectedSalary)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
        }
        .padding(.vertical, 4)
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

// 求职意向标签展示组件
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

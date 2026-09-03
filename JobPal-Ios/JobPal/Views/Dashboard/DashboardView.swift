import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var mailManager = MailTrackingManager.shared
    @State private var searchText = ""
    @State private var selectedStatus: JobStatus? = nil
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false
    @State private var showingAddJobView = false
    @State private var selectedJobId: UUID? = nil  // 用于控制导航的职位ID
    @State private var isShowingJobDetail = false  // 控制是否显示职位详情
    @State private var showingCalendarView = false  // 控制日历视图显示
    
    // 面试提醒状态
    private enum InterviewAlertLevel {
        case none       // 无面试
        case upcoming   // 未来3天有面试（橙色）
        case today      // 今天有面试（红色）
        
        var color: Color {
            switch self {
            case .none: return .clear
            case .upcoming: return .orange
            case .today: return .red
            }
        }
    }
    
    // 计算面试提醒级别
    private var interviewAlertLevel: InterviewAlertLevel {
        let interviews = dataManager.getActiveInterviews()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        var hasToday = false
        var hasUpcoming = false
        
        for interview in interviews {
            let interviewDay = calendar.startOfDay(for: interview.date)
            let daysDiff = calendar.dateComponents([.day], from: today, to: interviewDay).day ?? 0
            
            if daysDiff == 0 {
                hasToday = true
                break // 今天有面试，直接返回最高优先级
            } else if daysDiff > 0 && daysDiff <= 3 {
                hasUpcoming = true
            }
        }
        
        if hasToday { return .today }
        if hasUpcoming { return .upcoming }
        return .none
    }
    
    var filteredJobs: [Job] {
        var jobs = dataManager.jobs
        
        // 过滤已归档的职位（首页不显示已归档的职位）
        jobs = jobs.filter { !$0.isArchived }
        
        // 过滤状态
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
        
        // 排序：置顶优先 > 状态节点排序 > 相同状态按创建时间排序（先添加的在前）
        return jobs.sorted { job1, job2 in
            // 1. 首先按置顶状态排序
            if job1.isPinned != job2.isPinned {
                return job1.isPinned && !job2.isPinned
            }
            
            // 2. 按状态节点排序（进度越高越靠前）
            let statusOrder: [JobStatus] = [.offer, .interviewing, .applied, .wishlist, .rejected]
            let order1 = statusOrder.firstIndex(of: job1.status) ?? statusOrder.count
            let order2 = statusOrder.firstIndex(of: job2.status) ?? statusOrder.count
            if order1 != order2 {
                return order1 < order2
            }
            
            // 3. 相同状态按创建时间排序（先添加的在前）
            return job1.createdAt < job2.createdAt
        }
    }
    
    // 检查是否有最近面试（排除已归档职位的面试）
    var hasRecentInterviews: Bool {
        return !dataManager.getActiveInterviews().isEmpty
    }
    
    var body: some View {
        if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
            PublicTrackDashboardView()
                .environmentObject(dataManager)
        } else {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            VStack(spacing: 0) {
                if dataManager.migrationRecoveryError != nil {
                    Label("数据升级备份失败，已保留旧数据且暂停迁移；请先在“我的 > 数据同步”导出备份。", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundColor(.red)
                        .padding(12)
                        .background(Color.red.opacity(0.08))
                        .cornerRadius(10)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                // 示例数据横幅
                if dataManager.hasSampleData() {
                    SampleDataBanner(onClear: {
                        withAnimation {
                            dataManager.clearSampleData()
                        }
                    })
                    .padding(.top, 8)
                }

                if let item = dataManager.pendingShareImports.first {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("待导入的职位").font(.headline)
                            Text(item.url?.host ?? item.text ?? "分享内容").font(.caption).lineLimit(1)
                        }
                        Spacer()
                        Button("忽略") { dataManager.discardShareImport(item) }
                        Button("导入") { dataManager.acceptShareImport(item) }.buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                if TrackerFeatureFlags.emailConnections,
                   !mailManager.connections.isEmpty || !mailManager.pendingCandidates.isEmpty {
                    NavigationLink(destination: PendingMailCandidatesView().environmentObject(dataManager)) {
                        HStack(spacing: 12) {
                            Image(systemName: mailManager.isSyncing ? "arrow.triangle.2.circlepath" : "envelope.badge")
                                .foregroundColor(.accentColor)
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("mail.pending.card.title".localized).font(.headline).foregroundColor(.primary)
                                Text(mailManager.pendingCandidates.isEmpty ? "mail.pending.card.synced".localized : String(format: "mail.pending.card.count".localized, mailManager.pendingCandidates.count))
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            if !mailManager.pendingCandidates.isEmpty {
                                Text("\(mailManager.pendingCandidates.count)")
                                    .font(.caption.bold()).foregroundColor(.white)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color.accentColor).clipShape(Capsule())
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }

                // 搜索栏和日历按钮
                HStack(spacing: 12) {
                    SearchBarView(text: $searchText, placeholder: LocalizedStrings.dashboardSearch.localized)
                    
                    calendarButton
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .padding(.top, dataManager.hasSampleData() ? 0 : 8)
                
                // 过滤标签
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
                    .padding(.bottom, 8)
                }
                

                
                // 职位列表或空状态
                if dataManager.jobs.isEmpty {
                    // 空状态视图
                    EmptyStateView(showingUpgradePrompt: $showingUpgradePrompt, showingAddJobView: $showingAddJobView)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: dataManager.jobs.isEmpty)
                } else if filteredJobs.isEmpty {
                    // 搜索无结果视图
                    NoSearchResultsView(searchText: searchText, selectedStatus: selectedStatus)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: filteredJobs.isEmpty)
                } else {
                    // 职位列表
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(filteredJobs) { job in
                                JobCardView(job: job, onSelectDetail: { selectedJob in
                                    // 在 DashboardView 级别控制导航
                                    selectedJobId = selectedJob.id
                                    isShowingJobDetail = true
                                })
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 100) // 底部增加更多padding给TabBar留空间
                        .animation(.easeInOut(duration: 0.2), value: filteredJobs.count)
                    }
                    .refreshable {
                        guard TrackerFeatureFlags.emailConnections else { return }
                        await mailManager.syncAll(jobs: dataManager.jobs, isPro: dataManager.isSubscriptionActive)
                    }
                }
            }
        }
        // 全局 NavigationLink，不受 filteredJobs 变化影响
        .background(
            NavigationLink(
                destination: Group {
                    if let jobId = selectedJobId,
                       let job = dataManager.getJob(byId: jobId) {
                        JobDetailView(job: job)
                            .environmentObject(dataManager)
                    }
                },
                isActive: $isShowingJobDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
        .overlay(
            // 添加职位按钮
            Button(action: {
                // 检查免费版限制
                if !dataManager.canAddNewJob() {
                    showingUpgradePrompt = true
                    return
                }
                showingAddJobView = true
            }) {
                AddButtonView()
            }
            .padding(.trailing, 20)
            .padding(.bottom, 120), // 增加底部padding避免被TabBar遮挡
            alignment: .bottomTrailing
        )
        .sheet(isPresented: $showingAddJobView) {
            NavigationView {
                AddJobView()
                    .environmentObject(dataManager)
            }
        }
        .sheet(isPresented: $showingSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
            }
        }
        .overlay(
            showingUpgradePrompt ? 
            UpgradePromptView(
                title: LocalizedStrings.upgradePromptTitle.localized,
                message: LocalizedStrings.upgradePromptMessageJob.localized,
                onUpgrade: {
                    showingUpgradePrompt = false
                    showingSubscriptionUpgrade = true
                },
                onCancel: {
                    showingUpgradePrompt = false
                }
            ) : nil
        )
        .navigationBarHidden(true)
        .fullScreenCover(isPresented: $showingCalendarView) {
            CalendarView()
                .environmentObject(dataManager)
        }
        .refreshOnLanguageChange()
        }
    }
    
    // 日历按钮（带提醒圆点）
    private var calendarButton: some View {
        Button(action: {
            showingCalendarView = true
        }) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "calendar")
                    .font(.system(size: 20))
                    .foregroundColor(Color.primaryText)
                
                // 提醒圆点
                if interviewAlertLevel != .none {
                    Circle()
                        .fill(interviewAlertLevel.color)
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -2)
                }
            }
            .frame(width: 40, height: 40)
            .background(Color.divider)
            .cornerRadius(10)
        }
    }
}

// 空状态视图
struct EmptyStateView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingUpgradePrompt: Bool
    @Binding var showingAddJobView: Bool
    
    var body: some View {
        VStack(spacing: 24) {
            // 插图
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 60))
                .foregroundColor(Color(hex: "0088FF"))
                .padding(.bottom, 8)
            
            // 文本内容
            VStack(spacing: 12) {
                Text(LocalizedStrings.dashboardEmpty.localized)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Text(LocalizedStrings.dashboardEmptySubtitle.localized)
                    .font(.system(size: 16))
                    .foregroundColor(Color.secondaryText)
                    .multilineTextAlignment(.center)
            }
            
            // 发现职位按钮
            Button(action: {
                // 切换到发现 tab
                NavigationCoordinator.shared.selectedTab = 1
            }) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18))
                    
                    Text(LocalizedStrings.dashboardExploreJobs.localized)
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(height: 48)
                .frame(minWidth: 200)
                .background(Color(hex: "0088FF"))
                .cornerRadius(24)
                .padding(.top, 16)
                .shadow(color: Color(hex: "0088FF").opacity(0.3), radius: 8, x: 0, y: 4)
            }
            
            // // 免费版限制提示
            // if !dataManager.isSubscriptionActive {
            //     VStack(spacing: 12) {
            //         HStack {
            //             Image(systemName: "crown.fill")
            //                 .font(.system(size: 16))
            //                 .foregroundColor(Color(hex: "FFD700"))
                        
            //             Text("免费版可创建3个求职记录")
            //                 .font(.system(size: 14, weight: .medium))
            //                 .foregroundColor(Color.primaryText)
            //         }
                    
            //         NavigationLink(destination: SubscriptionUpgradeView()) {
            //             Text("升级Pro版解锁无限记录")
            //                 .font(.system(size: 13))
            //                 .foregroundColor(Color(hex: "0088FF"))
            //         }
            //     }
            //     .padding(.top, 24)
            // }
            
            // 指引箭头和文本
            // VStack(alignment: .center) {
            //     Text("或点击右下角的按钮")
            //         .font(.system(size: 14))
            //         .foregroundColor(Color.gray)
            //         .padding(.top, 24)
                
            //     // 使用GeometryReader获取屏幕尺寸，以便更准确地定位箭头
            //     GeometryReader { geometry in
            //         ZStack {
            //             // 修改虚线路径，使其从水平线居中开始
            //             Path { path in
            //                 // 起点位于文字正下方居中位置
            //                 let startX = geometry.size.width * 0.5
            //                 let startY = 10.0
            //                 path.move(to: CGPoint(x: startX, y: startY))
                            
            //                 // 曲线延伸到右下角，接近"+"号按钮
            //                 let endX = geometry.size.width * 0.9 // 调整终点的X坐标，更接近"+"号按钮
            //                 let endY = geometry.size.height * 0.82 // 调整终点的Y坐标，更接近"+"号按钮
            //                 path.addCurve(
            //                     to: CGPoint(x: endX, y: endY),
            //                     control1: CGPoint(x: startX + (endX - startX) * 0.3, y: startY + (endY - startY) * 0.3),
            //                     control2: CGPoint(x: startX + (endX - startX) * 0.7, y: startY + (endY - startY) * 0.7)
            //                 )
            //             }
            //             .stroke(Color(hex: "0088FF"), style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
                        
            //             // 直接使用箭头图标，不带圆形背景
            //             Image(systemName: "arrow.left")
            //                 .font(.system(size: 22, weight: .bold))
            //                 .foregroundColor(Color(hex: "0088FF"))
            //                 .rotationEffect(.degrees(-125)) // 调整旋转角度，使箭头指向"+"号按钮
            //                 .position(x: geometry.size.width * 0.9, y: geometry.size.height * 0.82)
            //         }
            //     }
            //     .frame(height: 300) // 增加高度以确保虚线和箭头完全显示
            // }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// 搜索无结果视图
struct NoSearchResultsView: View {
    var searchText: String
    var selectedStatus: JobStatus?
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(Color.gray.opacity(0.6))
                .padding(.bottom, 8)
            
            Text(LocalizedStrings.dashboardNoResults.localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            Text(getNoResultsMessage())
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private func getNoResultsMessage() -> String {
        if !searchText.isEmpty {
            return LocalizedStrings.dashboardNoResults.localized
        } else if let status = selectedStatus {
            return "dashboard.no.results.status".localized(with: status.displayName)
        } else {
            return "dashboard.no.results.try".localized
        }
    }
}

struct SearchBarView: View {
    @Binding var text: String
    var placeholder: String
    
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)
                .padding(.leading, 8)
            
            TextField(placeholder, text: $text)
                .padding(.vertical, 12)
            
            if !text.isEmpty {
                Button(action: {
                    text = ""
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                }
                .padding(.trailing, 8)
            }
        }
        .background(Color.divider)
        .cornerRadius(10)
    }
}

struct FilterTagView: View {
    var title: String
    var isActive: Bool
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isActive ? Color.primaryAccent : Color.secondaryBackground)
                .foregroundColor(isActive ? .white : Color.primaryText)
                .cornerRadius(30)
                .overlay(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(isActive ? Color.clear : Color.divider, lineWidth: 1)
                )
                .shadow(color: isActive ? Color.primaryAccent.opacity(0.3) : Color.black.opacity(0.05), radius: isActive ? 4 : 2, x: 0, y: isActive ? 2 : 1)
        }
    }
}

struct JobCardView: View {
    var job: Job
    var onSelectDetail: ((Job) -> Void)?  // 可选的回调，用于在 DashboardView 级别控制导航
    @EnvironmentObject var dataManager: DataManager
    @State private var offset: CGFloat = 0
    @State private var showingActionButtons = false
    @State private var showingActionSheet = false
    @State private var showingEditView = false
    @State private var showingArchiveStatusSelection = false
    @State private var showingArchiveConfirmation = false
    
    private let buttonWidth: CGFloat = 80
    private let totalButtonsWidth: CGFloat = 320 // 4个按钮 * 80
    
    var body: some View {
        ZStack {
            actionButtonsBackgroundView
            mainContentView
        }
        .cornerRadius(12)
        .clipped()
        .confirmationDialog(LocalizedStrings.dashboardSelectAction.localized, isPresented: $showingActionSheet, titleVisibility: .visible) {
            Button(job.isPinned ? LocalizedStrings.dashboardUnpin.localized : LocalizedStrings.dashboardPin.localized) {
                pinJob()
            }
            Button(LocalizedStrings.dashboardEdit.localized) {
                editJob()
            }
            Button("dashboard.archive".localized) {
                archiveJob()
            }
            Button(LocalizedStrings.dashboardDelete.localized, role: .destructive) {
                deleteJob()
            }
            Button(LocalizedStrings.dashboardCancel.localized, role: .cancel) {
                // 取消操作
            }
        } message: {
            Text("\(job.companyName) - \(job.position)")
        }
        .confirmationDialog("dashboard.archive.status.select.title".localized, isPresented: $showingArchiveStatusSelection, titleVisibility: .visible) {
            Button("status.offer".localized) {
                archiveJobWithStatus(.offer)
            }
            Button("status.rejected".localized) {
                archiveJobWithStatus(.rejected)
            }
            Button("dashboard.cancel".localized, role: .cancel) {
                // 取消操作
            }
        } message: {
            Text("dashboard.archive.status.select.message".localized)
        }
        .alert("dashboard.archive.confirm.title".localized, isPresented: $showingArchiveConfirmation) {
            Button("common.cancel".localized, role: .cancel) { }
            Button("dashboard.archive.confirm.button".localized, role: .destructive) {
                confirmArchiveJob()
            }
        } message: {
            Text("dashboard.archive.confirm.message".localized)
        }
        .background(
            NavigationLink(destination: AddJobView(job: job).environmentObject(dataManager), isActive: $showingEditView) {
                EmptyView()
            }
            .hidden()
        )
    }
    
    // MARK: - Private Methods
    
    private func resetPosition() {
        withAnimation(.easeOut(duration: 0.25)) {
            offset = 0
            showingActionButtons = false
        }
    }
    
    private func pinJob() {
        var updatedJob = job
        updatedJob.isPinned = !job.isPinned
        dataManager.updateJob(updatedJob)
    }
    
    private func editJob() {
        showingEditView = true
    }
    
    private func deleteJob() {
        dataManager.deleteJob(job)
    }
    
    private func archiveJob() {
        // 显示归档确认提示
        showingArchiveConfirmation = true
    }
    
    private func confirmArchiveJob() {
        // 确认归档
        dataManager.archiveJob(job)
        withAnimation {
            resetPosition()
        }
    }
    
    private func archiveJobWithStatus(_ status: JobStatus) {
        var updatedJob = job
        updatedJob.status = status
        dataManager.archiveJob(updatedJob)
        withAnimation {
            resetPosition()
        }
    }
    
    // MARK: - 子视图
    
    private var actionButtonsBackgroundView: some View {
        HStack(spacing: 0) {
            Spacer()
            archiveButton
            pinButton
            editButton
            deleteButton
        }
    }
    
    private var archiveButton: some View {
        Button(action: {
            archiveJob()
        }) {
            VStack(spacing: 4) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                
                Text("dashboard.archive".localized)
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color(hex: "8E8E93"))
    }
    
    private var pinButton: some View {
        Button(action: {
            pinJob()
            withAnimation {
                resetPosition()
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: job.isPinned ? "pin.slash.fill" : "pin.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                
                Text(job.isPinned ? LocalizedStrings.dashboardUnpin.localized : LocalizedStrings.dashboardPin.localized)
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.orange)
    }
    
    private var editButton: some View {
        Button(action: {
            editJob()
            withAnimation {
                resetPosition()
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                
                Text(LocalizedStrings.dashboardEdit.localized)
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.blue)
    }
    
    private var deleteButton: some View {
        Button(action: {
            deleteJob()
            withAnimation {
                resetPosition()
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                
                Text(LocalizedStrings.dashboardDelete.localized)
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.red)
    }
    
    private var mainContentView: some View {
        cardContentView
            .contentShape(Rectangle())
            .offset(x: offset)
            .simultaneousGesture(swipeGesture) // 使用 simultaneousGesture 允许 ScrollView 同时处理垂直滚动
            .onTapGesture {
                if showingActionButtons {
                    // 如果操作按钮显示中，收起按钮
                    withAnimation {
                        resetPosition()
                    }
                } else {
                    // 否则跳转到详情页
                    onSelectDetail?(job)
                }
            }
    }
    
    private var cardContentView: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerView
            progressView
            recentInterviewView
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private var headerView: some View {
        HStack {
            companyInfoView
            Spacer()
            menuButton
        }
    }
    
    private var companyInfoView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if job.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                }
                
                Text(job.companyName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Color.primaryText)
            }
            
            Text(job.position)
                .font(.system(size: 16))
                .foregroundColor(Color.secondaryText)
        }
    }
    
    private var menuButton: some View {
        Button(action: {
            showingActionSheet = true
        }) {
            Image(systemName: "ellipsis")
                .font(.system(size: 20))
                .foregroundColor(.gray)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var progressView: some View {
        UnifiedProgressTrackView(status: job.status, job: job)
            .environmentObject(dataManager)
    }
    
    @ViewBuilder
    private var recentInterviewView: some View {
        // 从 dataManager 获取最新的面试数据，确保状态同步
        let interviews = dataManager.getInterviews(forJobId: job.id)
        if !interviews.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(LocalizedStrings.dashboardRecentInterview.localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                if let latestInterview = interviews.sorted(by: { $0.date > $1.date }).first {
                    InterviewItemView(interview: latestInterview)
                }
            }
        }
    }
    
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 30) // 增加最小距离，避免与 ScrollView 冲突
            .onChanged { value in
                // 只允许水平向左滑动，并且水平位移必须明显大于垂直位移
                let horizontalAmount = abs(value.translation.width)
                let verticalAmount = abs(value.translation.height)
                
                // 只有当水平滑动距离是垂直滑动距离的2倍以上时，才认为是水平滑动
                if value.translation.width < -20 && horizontalAmount > verticalAmount * 2 {
                    withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.9)) {
                        let newOffset = min(0, max(-totalButtonsWidth, value.translation.width))
                        offset = newOffset
                    }
                }
            }
            .onEnded { value in
                withAnimation(.easeOut(duration: 0.25)) {
                    // 只有在明确向左滑动且距离足够时才显示按钮
                    if value.translation.width < -50 && offset < -totalButtonsWidth / 3 {
                        offset = -totalButtonsWidth
                        showingActionButtons = true
                    } else {
                        resetPosition()
                    }
                }
            }
    }
    
    @ViewBuilder
    private var actionSheetButtons: some View {
        Button(job.isPinned ? LocalizedStrings.dashboardUnpin.localized : LocalizedStrings.dashboardPin.localized) {
            pinJob()
        }
        
        Button(LocalizedStrings.dashboardEdit.localized) {
            editJob()
        }
        
        Button("dashboard.archive".localized) {
            archiveJob()
        }
        
        Button(LocalizedStrings.dashboardDelete.localized, role: .destructive) {
            deleteJob()
        }
        
        Button(LocalizedStrings.dashboardCancel.localized, role: .cancel) {
            // 取消操作
        }
    }
}

struct InterviewItemView: View {
    var interview: Interview
    
    var body: some View {
        HStack(spacing: 12) {
            // 面试类型图标
            ZStack {
                Circle()
                    .fill(Color(hex: "0088FF"))
                    .frame(width: 32, height: 32)
                
                Image(systemName: getTypeIcon())
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
            }
            
            // 面试信息
            VStack(alignment: .leading, spacing: 2) {
                Text(getDisplayTypeName())
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Text(formatInterviewDateTime())
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
            
            // 状态标签
            getStatusBadge()
        }
        .padding(.vertical, 8)
    }
    
    // 获取显示的面试类型名称
    private func getDisplayTypeName() -> String {
        if !interview.customTypeName.isEmpty {
            return interview.customTypeName
        }
        return interview.type.displayName
    }
    
    // 根据面试类型返回图标
    private func getTypeIcon() -> String {
        switch interview.type {
        case .phone:
            return "phone.fill"
        case .video:
            return "video.fill"
        case .onsite:
            return "person.fill"
        case .ability:
            return "laptopcomputer"
        case .culture:
            return "person.2.fill"
        }
    }
    
    // 格式化面试日期时间
    private func formatInterviewDateTime() -> String {
        let dateComponents = interview.shortDate.split(separator: "/")
        if dateComponents.count >= 2 {
            let month = String(dateComponents[0])
            let day = String(dateComponents[1])
            
            // 使用本地化的日期格式
            let actualLanguage = LanguageManager.shared.actualLanguage
            if actualLanguage == .chinese {
            return "\(month)月\(day)日 \(interview.startTime) - \(interview.endTime)"
            } else {
                return "\(month)/\(day) \(interview.startTime) - \(interview.endTime)"
            }
        }
        return "\(interview.shortDate) \(interview.startTime) - \(interview.endTime)"
    }
    
    // 获取状态标签 - 有结果时优先显示结果
    @ViewBuilder
    private func getStatusBadge() -> some View {
        // 优先显示面试结果
        if interview.result != .none {
            Text(interview.result.displayName)
                .font(.system(size: 12))
                .foregroundColor(interview.result.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(interview.result.color.opacity(0.1))
                .cornerRadius(12)
        } else {
            // 没有结果时显示状态，使用统一的颜色定义
            Text(interview.status.displayName)
                .font(.system(size: 12))
                .foregroundColor(interview.status.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(interview.status.color.opacity(0.1))
                .cornerRadius(12)
        }
    }
}

struct AddButtonView: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(hex: "0088FF"))
                .frame(width: 50, height: 50)
                .shadow(color: Color(hex: "0088FF").opacity(0.4), radius: 4, x: 0, y: 4)
            
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}



// String扩展，用于日期格式化
extension String {
    func paddingToLeft(upTo length: Int, using element: Character) -> String {
        return String(repeating: element, count: Swift.max(0, length - count)) + self
    }
}

struct DashboardView_Previews: PreviewProvider {
    static var previews: some View {
        DashboardView()
            .environmentObject(DataManager())
    }
} 

struct ProgressTrackView: View {
    var status: JobStatus
    
    // 所有可能的状态
    let allStatuses: [JobStatus] = [.wishlist, .applied, .interviewing, .offer, .rejected]
    
    // 当前状态的索引
    var currentIndex: Int {
        allStatuses.firstIndex(of: status) ?? 0
    }
    
    var body: some View {
        VStack(spacing: 4) {
            // 进度节点和线条
            ZStack(alignment: .leading) {
                // 背景线条
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: 1)
                
                // 完成的线条
                Rectangle()
                    .fill(Color(hex: "4CAF50"))
                    .frame(width: getProgressWidth(), height: 1)
                
                // 节点
                HStack(spacing: 0) {
                    ForEach(allStatuses.indices, id: \.self) { index in
                        if index > 0 {
                            Spacer()
                        }
                        
                        Circle()
                            .fill(getNodeColor(for: index))
                            .frame(width: 16, height: 16)
                    }
                }
            }
            .frame(height: 16)
            
            // 标签
            HStack(spacing: 0) {
                ForEach(allStatuses.indices, id: \.self) { index in
                    if index > 0 {
                        Spacer()
                    }
                    
                    Text(getShortStatusName(for: allStatuses[index]))
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
            }
        }
    }
    
    // 获取进度宽度
    private func getProgressWidth() -> CGFloat {
        let totalNodes = CGFloat(allStatuses.count)
        let spaceBetweenNodes = CGFloat(1) / (totalNodes - 1)
        
        if currentIndex == 0 {
            return 0
        } else if status == .rejected {
            // 如果是中止状态，显示半程进度
            return UIScreen.main.bounds.width - 32 - 32 // 屏幕宽度减去外边距和内边距
        } else {
            return spaceBetweenNodes * CGFloat(currentIndex) * (UIScreen.main.bounds.width - 32 - 32)
        }
    }
    
    // 获取节点颜色
    private func getNodeColor(for index: Int) -> Color {
        if index < currentIndex {
            return Color(hex: "4CAF50") // 已完成
        } else if index == currentIndex {
            return status == .rejected ? Color.red : Color(hex: "0088FF") // 当前
        } else {
            return Color.gray.opacity(0.3) // 未完成
        }
    }
    
    // 获取状态简称
    private func getShortStatusName(for status: JobStatus) -> String {
        return status.shortName
    }
}

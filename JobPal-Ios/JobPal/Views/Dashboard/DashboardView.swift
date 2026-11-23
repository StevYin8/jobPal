import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var mailManager = MailTrackingManager.shared
    @State private var searchText = ""
    @State private var selectedStatus: JobStatus? = nil
    @State private var recordConfirmation: JobRecordConfirmation?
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
    
    private var activeJobs: [Job] { dataManager.jobs.filter { !$0.isArchived } }

    var filteredJobs: [Job] {
        var jobs = activeJobs
        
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
            
            GeometryReader { viewport in
            ScrollView {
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

                if nextInterview != nil {
                    companionCard
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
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
                statusFilters
                

                
                // 职位列表或空状态
                if activeJobs.isEmpty {
                    EmptyStateView(showingUpgradePrompt: $showingUpgradePrompt, showingAddJobView: $showingAddJobView,
                                   compactLayout: viewport.size.height < 560, hasArchivedJobs: !dataManager.jobs.isEmpty)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: activeJobs.isEmpty)
                } else if filteredJobs.isEmpty {
                    // 搜索无结果视图
                    NoSearchResultsView(searchText: searchText, selectedStatus: selectedStatus)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: filteredJobs.isEmpty)
                } else {
                    // The header, search and records share one vertical scroll area.
                        LazyVStack(spacing: 16) {
                            ForEach(filteredJobs) { job in
                                JobCardView(job: job, onSelectDetail: { selectedJob in
                                    // 在 DashboardView 级别控制导航
                                    selectedJobId = selectedJob.id
                                    isShowingJobDetail = true
                                }, onArchive: { recordConfirmation = .archive(job.id) },
                                   onDelete: { recordConfirmation = .delete(job.id) })
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                        .animation(.easeInOut(duration: 0.2), value: filteredJobs.count)
                }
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
        .alert(recordConfirmation?.title ?? "", isPresented: Binding(get: { recordConfirmation != nil }, set: { if !$0 { recordConfirmation = nil } }), presenting: recordConfirmation) { action in
            Button(action.buttonTitle, role: action.role) { action.perform(using: dataManager) }
                .accessibilityIdentifier("tracker.record.confirm")
            Button("common.cancel".localized, role: .cancel) { }
        } message: { action in Text(action.message) }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    if dataManager.canAddNewJob() { showingAddJobView = true }
                    else { showingUpgradePrompt = true }
                } label: {
                    Label("jojo.add.record".localized, systemImage: "plus")
                }
                .accessibilityIdentifier("tracker.add")
            }
        }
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
        .navigationTitle("jojo.home.title".localized)
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showingCalendarView) {
            CalendarView()
                .environmentObject(dataManager)
        }
        .refreshOnLanguageChange()
        }
    }
    
    private var nextInterview: Interview? {
        dataManager.getActiveInterviews()
            .filter { ($0.status == .scheduled || $0.status == .rescheduled) && $0.date >= Calendar.current.startOfDay(for: Date()) }
            .min { $0.date < $1.date }
    }

    @ViewBuilder
    private var statusFilters: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Picker("dashboard.filter.status".localized, selection: $selectedStatus) {
                Text(LocalizedStrings.dashboardAll.localized).tag(nil as JobStatus?)
                ForEach(JobStatus.allCases) { status in
                    Text(status.displayName).tag(Optional(status))
                }
            }
            .pickerStyle(.menu)
            .font(.body)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .accessibilityIdentifier("tracker.status.filter")
        } else {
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
        }
    }

    private var companionCard: some View {
        JoJoCompanionCard(
            pose: nextInterview == nil ? .welcome : .thinking,
            title: (nextInterview == nil ? "jojo.companion.title" : "jojo.interview.title").localized,
            message: nextInterview.map { String(format: "jojo.interview.message".localized, $0.date.formatted(date: .abbreviated, time: .shortened)) } ?? "jojo.companion.message".localized,
            actionTitle: (nextInterview == nil ? "jojo.add.record" : "jojo.view.interviews").localized
        ) {
            if nextInterview != nil { showingCalendarView = true }
            else if dataManager.canAddNewJob() { showingAddJobView = true }
            else { showingUpgradePrompt = true }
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
            .frame(width: 44, height: 44)
            .background(Color.jojoSurface)
            .cornerRadius(10)
        }
    }
}

// 空状态视图
struct EmptyStateView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var showingUpgradePrompt: Bool
    @Binding var showingAddJobView: Bool
    var compactLayout = false
    var hasArchivedJobs = false

    var body: some View {
            VStack(spacing: compactLayout ? 16 : 20) {
                JoJoIllustration(pose: .welcome, size: compactLayout ? 104 : 144)
                Text((hasArchivedJobs ? "jojo.empty.archived.title" : "jojo.empty.title").localized)
                    .font(.title2.bold())
                    .foregroundStyle(Color.primaryText)
                    .multilineTextAlignment(.center)
                Text((hasArchivedJobs ? "jojo.empty.archived.message" : "jojo.empty.message").localized)
                    .font(.body)
                    .foregroundStyle(Color.secondaryText)
                    .multilineTextAlignment(.center)
                Button {
                    if dataManager.canAddNewJob() {
                        showingAddJobView = true
                    } else {
                        showingUpgradePrompt = true
                    }
                } label: {
                    Label("jojo.add.record".localized, systemImage: "plus")
                        .foregroundStyle(Color.primaryButtonText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(.primaryAccent)
                .accessibilityIdentifier("tracker.empty.add")
            }
            .padding(compactLayout ? 20 : 24)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focused: Bool
    @Binding var text: String
    var placeholder: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                Text(placeholder)
                    .font(.body)
                    .foregroundStyle(Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            searchField
        }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.secondaryText)
                .padding(.leading, 8)
                .accessibilityHidden(true)
            
            TextField(placeholder, text: $text,
                      prompt: Text(dynamicTypeSize.isAccessibilitySize ? "" : placeholder)
                        .foregroundColor(.secondaryText))
                .font(.body)
                .accessibilityIdentifier("tracker.search")
                .accessibilityLabel(placeholder)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit { focused = false }
                .padding(.vertical, 12)
            
            if !text.isEmpty {
                Button(action: {
                    text = ""
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.gray)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("dashboard.search.clear".localized)
                .accessibilityIdentifier("tracker.search.clear")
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
                .font(.subheadline)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(isActive ? Color.primaryAccent : Color.secondaryBackground, in: Capsule())
                .foregroundStyle(isActive ? Color.primaryButtonText : Color.primaryText)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// 确认弹窗由页面统一持有目标 ID，避免列表行重建后执行到另一条记录。
enum JobRecordConfirmation: Identifiable {
    case archive(UUID), restore(UUID), delete(UUID)

    var id: String {
        switch self {
        case .archive(let id): return "archive.\(id)"
        case .restore(let id): return "restore.\(id)"
        case .delete(let id): return "delete.\(id)"
        }
    }

    var title: String {
        switch self {
        case .archive: return "dashboard.archive.confirm.title".localized
        case .restore: return "jobarchive.restore.title".localized
        case .delete: return "common.delete.title".localized
        }
    }
    var message: String {
        switch self {
        case .archive: return "dashboard.archive.confirm.message".localized
        case .restore: return "jobarchive.restore.message".localized
        case .delete: return "jobarchive.delete.message".localized
        }
    }
    var buttonTitle: String {
        switch self {
        case .archive: return "dashboard.archive.confirm.button".localized
        case .restore: return "jobarchive.restore.confirm".localized
        case .delete: return "common.delete".localized
        }
    }
    var role: ButtonRole? {
        if case .delete = self { return .destructive }
        return nil
    }
    func perform(using manager: DataManager) {
        switch self {
        case .archive(let id):
            if let job = manager.getJob(byId: id) { manager.archiveJob(job) }
        case .restore(let id):
            if let job = manager.getJob(byId: id) { manager.unarchiveJob(job) }
        case .delete(let id): manager.deleteJob(withId: id)
        }
    }

}

struct JobRecordActions: View {
    struct Action {
        let title: String
        var role: ButtonRole?
        let perform: () -> Void
    }

    let job: Job
    var showsSummary = true
    let actions: [Action]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isPresented = false
    @State private var selectedAction: (() -> Void)?

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            trigger.sheet(isPresented: $isPresented, onDismiss: performSelection) {
                NavigationStack {
                    List {
                        Section {
                            ForEach(actions, id: \.title) { action in
                                Button(action.title, role: action.role) {
                                    selectedAction = action.perform
                                    isPresented = false
                                }
                            }
                        } header: {
                            Text(job.companyName)
                                .font(.headline)
                                .textCase(nil)
                        }
                    }
                    .navigationTitle(LocalizedStrings.dashboardSelectAction.localized)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("common.cancel".localized) { isPresented = false }
                        }
                    }
                }
            }
        } else {
            trigger.confirmationDialog(LocalizedStrings.dashboardSelectAction.localized,
                                       isPresented: $isPresented, titleVisibility: .visible) {
                ForEach(actions, id: \.title) { action in
                    Button(action.title, role: action.role, action: action.perform)
                }
                Button("common.cancel".localized, role: .cancel) { }
            } message: {
                if showsSummary { Text("\(job.companyName) · \(job.position)") }
            }
        }
    }

    private var trigger: some View {
        Button { isPresented = true } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(String(format: "jojo.record.actions".localized, job.companyName))
        .accessibilityIdentifier("tracker.job.actions.\(job.id)")
    }

    private func performSelection() {
        let action = selectedAction
        selectedAction = nil
        action?()
    }
}

/// 首页与归档共用的记录摘要，不将阶段节点伪装为可点击控件。
struct JobRecordSummary: View {
    let job: Job
    var showTrack = true

    private var stageName: String {
        if let workflow = CustomWorkflowManager.shared.workflow(id: job.customWorkflowID),
           let stage = workflow.stages.first(where: { $0.id == job.customStageID }) {
            return stage.name
        }
        return job.detailedStage.displayName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if job.isPinned {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(Color.primaryAccent)
                        .accessibilityLabel("dashboard.pin".localized)
                }
                Text(job.companyName)
                    .font(.headline)
                    .foregroundStyle(Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(job.position)
                .font(.body)
                .foregroundStyle(Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if showTrack { StageTrack(job: job, stage: job.detailedStage, customStageID: job.customStageID) }
            Text(stageName)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.primaryAccent)
            Text((job.applicationDate ?? job.createdAt).formatted(date: .abbreviated, time: .omitted))
                .font(.caption).foregroundStyle(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct JobCardView: View {
    let job: Job
    var onSelectDetail: ((Job) -> Void)?
    let onArchive: () -> Void
    let onDelete: () -> Void
    @EnvironmentObject private var dataManager: DataManager
    @State private var showingEdit = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button { onSelectDetail?(job) } label: {
                VStack(alignment: .leading, spacing: 16) {
                    JobRecordSummary(job: job)
                    if let next = dataManager.getInterviews(forJobId: job.id)
                        .filter({ $0.status == .scheduled || $0.status == .rescheduled })
                        .sorted(by: { $0.date < $1.date }).first {
                        Label(next.date.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tracker.job.open.\(job.id)")
            JobRecordActions(job: job, actions: [
                .init(title: (job.isPinned ? LocalizedStrings.dashboardUnpin : LocalizedStrings.dashboardPin).localized) {
                    guard var current = dataManager.getJob(byId: job.id) else { return }
                    current.isPinned.toggle()
                    dataManager.updateJob(current)
                },
                .init(title: LocalizedStrings.dashboardEdit.localized) { showingEdit = true },
                .init(title: "dashboard.archive".localized, perform: onArchive),
                .init(title: LocalizedStrings.dashboardDelete.localized, role: .destructive, perform: onDelete)
            ])
        }
        .padding(16)
        .background(Color.secondaryBackground, in: RoundedRectangle(cornerRadius: 16))
        .sheet(isPresented: $showingEdit) {
            NavigationView { AddJobView(job: job).environmentObject(dataManager) }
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

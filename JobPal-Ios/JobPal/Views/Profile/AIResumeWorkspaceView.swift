import SwiftUI

struct AIResumeWorkspaceView: View {
    @EnvironmentObject private var dataManager: DataManager

    let preferredResume: Resume?
    let entryMode: AIResumeBuilderView.EntryMode

    @State private var historyRecords: [AIResumeWorkspaceHistoryRecord] = []
    @State private var selectedResumeForOptimization: Resume?
    @State private var selectedHistoryRecord: AIResumeWorkspaceHistoryRecord?
    @State private var historyViewRecord: AIResumeWorkspaceHistoryRecord?
    @State private var historyRoute: WorkspaceRoute?
    @State private var showSubscriptionUpgrade = false
    @State private var showUpgradePrompt = false
    @State private var showDeleteConfirmation = false
    @State private var pendingDeleteRecord: AIResumeWorkspaceHistoryRecord?
    @State private var activeExportRecord: AIResumeWorkspaceHistoryRecord?

    private let workspaceGradient = [Color(hex: "7C3AED"), Color(hex: "DB2777")]

    init(
        preferredResume: Resume? = nil,
        entryMode: AIResumeBuilderView.EntryMode = .createFromProfile
    ) {
        self.preferredResume = preferredResume
        self.entryMode = entryMode
    }

    private enum WorkspaceRoute: Hashable, Identifiable {
        case history
        case createBuilder
        case optimizeBuilder(UUID?)
        case viewHistoryRecord(UUID)
        case retryHistoryRecord(UUID)

        var id: String {
            switch self {
            case .history:
                return "history"
            case .createBuilder:
                return "createBuilder"
            case .optimizeBuilder(let id):
                return "optimizeBuilder_\(id?.uuidString ?? "none")"
            case .viewHistoryRecord(let id):
                return "viewHistoryRecord_\(id.uuidString)"
            case .retryHistoryRecord(let id):
                return "retryHistoryRecord_\(id.uuidString)"
            }
        }
    }

    private var currentTargetPosition: String {
        let position = UserProfileManager.shared.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return position.isEmpty ? "未设置目标岗位" : position
    }

    private var recentRecords: [AIResumeWorkspaceHistoryRecord] {
        Array(historyRecords.prefix(5))
    }

    private var isProUnlocked: Bool {
        dataManager.getSubscriptionStatus()
    }

    private var recentSuccessCount: Int {
        historyRecords.filter { $0.status == .success }.count
    }

    private var optimizeActionSubtitle: String {
        if let preferredResume {
            return "当前将基于 \(preferredResume.name) 直接进入优化流程"
        }
        if let defaultResume = dataManager.getDefaultResume() ?? dataManager.resumes.first {
            return "默认优先使用 \(defaultResume.name)，你也可以稍后切换"
        }
        return "选择你已有的简历，AI 会直接生成优化版本"
    }

    private var membershipBadgeText: String {
        isProUnlocked ? "专业版可用" : "升级后可无限优化"
    }

    private var bodyBackground: some View {
        LinearGradient(
            colors: [Color.background, Color.white],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var quickInsightsSection: some View {
        VStack(spacing: 12) {
            sectionHeader(
                title: "工作台概览",
                subtitle: "把简历生成、优化与历史沉淀放在同一个地方管理。"
            )

            HStack(spacing: 12) {
                workspaceInsightCard(
                    title: "当前默认简历",
                    value: dataManager.getDefaultResume()?.name ?? preferredResume?.name ?? "尚未设置",
                    icon: "doc.text.fill",
                    tint: Color(hex: "2563EB")
                )

                workspaceInsightCard(
                    title: "会员状态",
                    value: isProUnlocked ? "专业版已解锁" : "免费版",
                    icon: isProUnlocked ? "crown.fill" : "lock.fill",
                    tint: isProUnlocked ? Color(hex: "F59E0B") : Color(hex: "64748B")
                )
            }
        }
    }

    var body: some View {
        contentView
            .background(bodyBackground)
            .background(navigationLinks)
            .navigationTitle("AI简历助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("历史记录") {
                        historyRoute = .history
                    }
                }
            }
            .sheet(isPresented: $showSubscriptionUpgrade) {
                NavigationView {
                    SubscriptionUpgradeView()
                        .environmentObject(dataManager)
                }
            }
            .sheet(item: $activeExportRecord) { record in
                NavigationView {
                    AIResumeHistoryExportView(record: record)
                }
            }
            .overlay {
                if showUpgradePrompt {
                    UpgradePromptView(
                        title: LocalizedStrings.upgradePromptTitle.localized,
                        message: "upgrade.prompt.message.resume".localized,
                        onUpgrade: {
                            showUpgradePrompt = false
                            showSubscriptionUpgrade = true
                        },
                        onCancel: {
                            showUpgradePrompt = false
                        }
                    )
                }
            }
            .alert("删除这条历史记录？", isPresented: $showDeleteConfirmation, presenting: pendingDeleteRecord) { record in
                Button("删除", role: .destructive) {
                    historyRecords.removeAll { $0.id == record.id }
                    AIResumeHistoryStore.save(historyRecords)
                    pendingDeleteRecord = nil
                }
                Button("取消", role: .cancel) {
                    pendingDeleteRecord = nil
                }
            } message: { _ in
                Text("只删除这次 AI 任务记录，不会删除已保存到简历库的版本或导出文件。")
            }
            .onAppear {
                loadHistory()
                selectedResumeForOptimization = preferredResume
                if entryMode == .optimizeExisting, preferredResume != nil, historyRoute == nil {
                    historyRoute = .optimizeBuilder(preferredResume?.id)
                }
            }
    }

    private var contentView: some View {
        ScrollView {
            VStack(spacing: 18) {
                headerCard
                quickInsightsSection
                actionCards
                recentHistorySection
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI简历助手")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                    Text("更像一个稳定的简历工作区，而不是一次性弹窗工具。")
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.9))
                        .lineSpacing(3)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                    Text(membershipBadgeText)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.16))
                        .cornerRadius(999)
                }
            }

            HStack(spacing: 10) {
                workspaceStat(title: "历史版本", value: "\(historyRecords.count)", helper: "持续沉淀")
                workspaceStat(title: "已完成", value: "\(recentSuccessCount)", helper: "可回看")
                workspaceStat(title: "目标岗位", value: currentTargetPosition, helper: "当前偏好")
            }

            HStack(spacing: 8) {
                workspacePill(icon: "wand.and.stars", text: "结果优先")
                workspacePill(icon: "clock.arrow.circlepath", text: "历史可追溯")
                workspacePill(icon: "doc.text.magnifyingglass", text: "继续优化")
            }
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: workspaceGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(24)
        .shadow(color: Color(hex: "7C3AED").opacity(0.2), radius: 18, x: 0, y: 10)
    }

    private var actionCards: some View {
        VStack(spacing: 14) {
            sectionHeader(
                title: "开始新的简历动作",
                subtitle: "两条主路径都收口到同一个正式工作区。"
            )

            workspaceActionCard(
                title: "优化已有简历",
                subtitle: optimizeActionSubtitle,
                buttonTitle: preferredResume == nil ? "选择简历并开始" : "继续优化",
                accent: Color(hex: "7C3AED"),
                systemImage: "wand.and.stars.inverse",
                highlights: ["自动读取当前简历", "生成更适配岗位的表达", "保留历史版本方便回退"]
            ) {
                guard isProUnlocked else {
                    showUpgradePrompt = true
                    return
                }
                selectedResumeForOptimization = preferredResume ?? dataManager.getDefaultResume() ?? dataManager.resumes.first
                historyRoute = .optimizeBuilder(selectedResumeForOptimization?.id)
            }

            workspaceActionCard(
                title: "新建岗位简历",
                subtitle: "基于职业档案和求职意向，直接生成一版可投递简历",
                buttonTitle: "立即生成",
                accent: Color(hex: "0EA5E9"),
                systemImage: "doc.badge.plus",
                highlights: ["自动吸收职业档案", "适配目标岗位方向", "生成后继续补全与打磨"]
            ) {
                guard isProUnlocked else {
                    showUpgradePrompt = true
                    return
                }
                selectedResumeForOptimization = nil
                historyRoute = .createBuilder
            }
        }
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(
                title: "最近记录",
                subtitle: recentRecords.isEmpty ? "这里会沉淀你生成或优化过的简历版本。" : "最近 5 条记录支持快速回看与继续优化。"
            ) {
                Button("查看全部历史") {
                    historyRoute = .history
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color.primaryAccent)
            }

            if recentRecords.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(Color.primaryAccent)
                    Text("你还没有 AI 简历记录")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text("完成第一次生成或优化后，结果会自动保存在这里，方便你回看、对比和继续打磨。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Color.secondaryBackground)
                .cornerRadius(18)
            } else {
                VStack(spacing: 12) {
                    ForEach(recentRecords) { record in
                        workspaceHistoryCard(record)
                    }
                }
            }
        }
    }

    private var navigationLinks: some View {
        Group {
            NavigationLink(
                destination: historyDestination,
                isActive: routeBinding(matches: { route in
                    if case .history = route {
                        return true
                    }
                    return false
                })
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: createBuilderDestination,
                isActive: routeBinding(matches: { route in
                    if case .createBuilder = route {
                        return true
                    }
                    return false
                })
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: optimizeBuilderDestination,
                isActive: routeBinding(matches: { route in
                    if case .optimizeBuilder = route {
                        return true
                    }
                    return false
                })
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: historyRecordDestination,
                isActive: routeBinding(matches: { route in
                    if case .viewHistoryRecord = route {
                        return true
                    }
                    return false
                }, onDeactivate: {
                    historyViewRecord = nil
                    loadHistory()
                })
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: retryHistoryRecordDestination,
                isActive: routeBinding(matches: { route in
                    if case .retryHistoryRecord = route {
                        return true
                    }
                    return false
                }, onDeactivate: {
                    selectedHistoryRecord = nil
                    loadHistory()
                })
            ) {
                EmptyView()
            }
            .hidden()
        }
    }

    private var historyDestination: some View {
        AIResumeHistoryView(
            records: $historyRecords,
            onOpenRecord: { record in
                historyViewRecord = record
                historyRoute = .viewHistoryRecord(record.id)
            },
            onContinueOptimize: { record in
                historyViewRecord = nil
                selectedHistoryRecord = record
                selectedResumeForOptimization = resumeForRecord(record)
                historyRoute = .retryHistoryRecord(record.id)
            },
            onExportRecord: { record in
                activeExportRecord = record
            },
            onDeleteRecord: { record in
                pendingDeleteRecord = record
                showDeleteConfirmation = true
            }
        )
        .environmentObject(dataManager)
    }

    private var createBuilderDestination: some View {
        ResumeTemplateBuilderView(
            preferredResume: nil,
            entryMode: .createFromProfile,
            autoGenerateOnAppear: true,
            onComplete: { _ in
                loadHistory()
                historyRoute = nil
            }
        )
        .environmentObject(dataManager)
    }

    private var optimizeBuilderDestination: some View {
        ResumeTemplateBuilderView(
            preferredResume: selectedResumeForOptimization,
            entryMode: .optimizeExisting,
            autoGenerateOnAppear: true,
            onComplete: { _ in
                loadHistory()
                historyRoute = nil
            }
        )
        .environmentObject(dataManager)
    }

    private var historyRecordDestination: some View {
        ResumeTemplateBuilderView(
            preferredResume: historyViewRecord.flatMap { resumeForRecord($0) },
            entryMode: historyViewRecord?.type == .optimize ? .optimizeExisting : .createFromProfile,
            autoGenerateOnAppear: false,
            initialHistoryRecord: historyViewRecord,
            onComplete: { _ in
                loadHistory()
                historyRoute = nil
            }
        )
        .environmentObject(dataManager)
        .onDisappear {
            historyViewRecord = nil
            loadHistory()
        }
    }

    private var retryHistoryRecordDestination: some View {
        ResumeTemplateBuilderView(
            preferredResume: selectedResumeForOptimization,
            entryMode: selectedHistoryRecord?.type == .optimize ? .optimizeExisting : .createFromProfile,
            autoGenerateOnAppear: true,
            initialHistoryRecord: selectedHistoryRecord,
            onComplete: { _ in
                loadHistory()
                historyRoute = nil
            }
        )
        .environmentObject(dataManager)
        .onDisappear {
            selectedHistoryRecord = nil
            loadHistory()
        }
    }

    private func routeBinding(
        matches: @escaping (WorkspaceRoute) -> Bool,
        onDeactivate: @escaping () -> Void = {}
    ) -> Binding<Bool> {
        Binding(
            get: {
                guard let historyRoute else { return false }
                return matches(historyRoute)
            },
            set: { isActive in
                guard !isActive, let historyRoute, matches(historyRoute) else { return }
                self.historyRoute = nil
                onDeactivate()
            }
        )
    }

    private func resumeForId(_ id: UUID?) -> Resume? {
        guard let id else { return nil }
        return dataManager.resumes.first(where: { $0.id == id })
    }

    private func resumeForRecord(_ record: AIResumeWorkspaceHistoryRecord) -> Resume? {
        resumeForId(record.sourceResumeId)
    }

    private func loadHistory() {
        historyRecords = AIResumeHistoryStore.load()
    }

    private func workspaceStat(title: String, value: String, helper: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            Text(helper)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.12))
        .cornerRadius(14)
    }

    private func workspacePill(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.12))
        .cornerRadius(999)
    }

    private func sectionHeader<Trailing: View>(title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .lineSpacing(3)
            }
            Spacer()
            trailing()
        }
    }

    private func workspaceInsightCard(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(tint.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(tint)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.secondaryText)
                Text(value)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
    }

    private func workspaceHistoryCard(_ record: AIResumeWorkspaceHistoryRecord) -> some View {
        Button(action: {
            selectedHistoryRecord = record
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 8) {
                        Circle()
                            .fill(record.tintColor)
                            .frame(width: 12, height: 12)
                        Rectangle()
                            .fill(record.tintColor.opacity(0.2))
                            .frame(width: 2)
                    }
                    .frame(height: 44)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(record.typeText)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(record.tintColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(record.tintColor.opacity(0.12))
                                .cornerRadius(999)

                            Text(record.statusText)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(record.statusTintColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(record.statusTintColor.opacity(0.1))
                                .cornerRadius(999)

                            if let savedBadgeText = record.savedBadgeText {
                                Text(savedBadgeText)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(Color(hex: "2563EB"))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color(hex: "EFF6FF"))
                                    .cornerRadius(999)
                            }

                            Spacer()
                            Text(record.createdAtText)
                                .font(.system(size: 11))
                                .foregroundColor(Color.tertiaryText)
                        }

                        Text(record.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .multilineTextAlignment(.leading)

                        Text(record.recordSubtitle)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(3)
                            .multilineTextAlignment(.leading)

                        if !record.changeSummaryPreview.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(record.changeSummaryPreview, id: \.self) { item in
                                    HStack(alignment: .top, spacing: 8) {
                                        Circle()
                                            .fill(Color.primaryAccent)
                                            .frame(width: 5, height: 5)
                                            .padding(.top, 6)
                                        Text(item)
                                            .font(.system(size: 12))
                                            .foregroundColor(Color.secondaryText)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                            }
                        }
                    }
                }

                HStack(spacing: 10) {
                    workspaceSecondaryAction(title: "查看结果", icon: "doc.text.magnifyingglass") {
                        historyViewRecord = record
                        historyRoute = .viewHistoryRecord(record.id)
                    }
                    workspaceSecondaryAction(title: record.status == .failed ? "重试生成" : "继续优化", icon: record.status == .failed ? "arrow.clockwise.circle" : "arrow.clockwise") {
                        selectedHistoryRecord = record
                        selectedResumeForOptimization = resumeForRecord(record)
                        historyRoute = .retryHistoryRecord(record.id)
                    }
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.black.opacity(0.04), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func workspaceSecondaryAction(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(Color.primaryAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Color.primaryAccent.opacity(0.08))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func workspaceActionCard(title: String, subtitle: String, buttonTitle: String, accent: Color, systemImage: String, highlights: [String], action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(accent.opacity(0.12))
                        .frame(width: 46, height: 46)
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(accent)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(3)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(highlights, id: \.self) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(accent)
                            .padding(.top, 2)
                        Text(item)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                }
            }

            Button(action: action) {
                HStack {
                    Text(buttonTitle)
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .padding(.horizontal, 14)
                .background(accent)
                .cornerRadius(14)
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
    }
}

struct AIResumeHistoryView: View {
    @Binding var records: [AIResumeWorkspaceHistoryRecord]
    let onOpenRecord: (AIResumeWorkspaceHistoryRecord) -> Void
    let onContinueOptimize: (AIResumeWorkspaceHistoryRecord) -> Void
    let onExportRecord: (AIResumeWorkspaceHistoryRecord) -> Void
    let onDeleteRecord: (AIResumeWorkspaceHistoryRecord) -> Void

    private var groupedRecords: [(String, [AIResumeWorkspaceHistoryRecord])] {
        let grouped = Dictionary(grouping: records) { record in
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy年MM月dd日"
            return formatter.string(from: record.createdAt)
        }
        return grouped
            .map { ($0.key, $0.value.sorted { $0.createdAt > $1.createdAt }) }
            .sorted { lhs, rhs in
                (lhs.1.first?.createdAt ?? .distantPast) > (rhs.1.first?.createdAt ?? .distantPast)
            }
    }

    var body: some View {
        List {
            if records.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(Color.primaryAccent)
                    Text("暂无历史记录")
                        .font(.system(size: 18, weight: .semibold))
                    Text("你生成或优化过的简历版本会保存在这里，方便之后回看、继续优化或清理旧版本。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(4)
                }
                .padding(.vertical, 16)
                .listRowBackground(Color.clear)
            } else {
                ForEach(groupedRecords, id: \.0) { section in
                    Section {
                        ForEach(section.1) { record in
                            historyListCard(record)
                                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        onDeleteRecord(record)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text(section.0)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color.secondaryText)
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle("历史记录")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func historyListCard(_ record: AIResumeWorkspaceHistoryRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: { onOpenRecord(record) }) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(record.typeText)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(record.tintColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(record.tintColor.opacity(0.12))
                            .cornerRadius(999)
                        Text(record.statusText)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(record.statusTintColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(record.statusTintColor.opacity(0.12))
                            .cornerRadius(999)
                        if let savedBadgeText = record.savedBadgeText {
                            Text(savedBadgeText)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Color(hex: "2563EB"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(hex: "EFF6FF"))
                                .cornerRadius(999)
                        }
                        Spacer()
                        Text(record.createdAtText)
                            .font(.system(size: 11))
                            .foregroundColor(Color.tertiaryText)
                    }

                    Text(record.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                        .multilineTextAlignment(.leading)

                    Text(record.recordSubtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(3)
                        .multilineTextAlignment(.leading)

                    if !record.changeSummaryPreview.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(record.changeSummaryPreview, id: \.self) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    Circle()
                                        .fill(Color.primaryAccent)
                                        .frame(width: 5, height: 5)
                                        .padding(.top, 6)
                                    Text(item)
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                }
                            }
                        }
                    }
                }
            }
            .buttonStyle(PlainButtonStyle())

            HStack(spacing: 10) {
                historyGhostButton(title: "查看结果", icon: "doc.text.magnifyingglass") {
                    onOpenRecord(record)
                }
                historyGhostButton(title: record.status == .failed ? "重试生成" : "继续优化", icon: record.status == .failed ? "arrow.clockwise.circle" : "arrow.clockwise") {
                    onContinueOptimize(record)
                }
                if record.supportsDirectExport {
                    historyGhostButton(title: "导出", icon: "square.and.arrow.up") {
                        onExportRecord(record)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.black.opacity(0.04), lineWidth: 1)
        )
    }

    private func historyGhostButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(Color.primaryAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(Color.primaryAccent.opacity(0.08))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct AIResumeHistoryExportView: View {
    let record: AIResumeWorkspaceHistoryRecord
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var exportFileType = "Markdown"

    var body: some View {
        Group {
            if let exportURL {
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.green)
                    Text("历史结果已准备好")
                        .font(.system(size: 18, weight: .semibold))
                    Text("已生成可分享的\(exportFileType)文件，你可以直接发送、保存或交给他人预览。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                    ShareLink(item: exportURL) {
                        Label("分享导出文件", systemImage: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(24)
            } else if let exportError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.orange)
                    Text("导出失败")
                        .font(.system(size: 18, weight: .semibold))
                    Text(exportError)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
            } else {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在生成可分享的历史记录文件...")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .task {
                    await exportRecord()
                }
            }
        }
        .navigationTitle("导出历史结果")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") {
                    dismiss()
                }
            }
        }
    }

    @MainActor
    private func exportRecord() async {
        guard let exportMarkdown = record.exportMarkdown, !exportMarkdown.isEmpty else {
            exportError = "当前历史记录没有可导出的正文内容。"
            return
        }

        do {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let timestamp = formatter.string(from: Date())

            if let pdfURL = buildPDFExportIfPossible(fileName: "AI_History_\(timestamp)") {
                exportFileType = "PDF"
                exportURL = pdfURL
                return
            }

            let fileURL = documentsDirectory.appendingPathComponent("AI_History_\(timestamp).md")
            try exportMarkdown.write(to: fileURL, atomically: true, encoding: .utf8)
            exportFileType = "Markdown"
            exportURL = fileURL
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func buildPDFExportIfPossible(fileName: String) -> URL? {
        let body = record.exportMarkdown?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !body.isEmpty else { return nil }

        let html = """
        <html>
        <head>
          <meta charset=\"utf-8\">
          <style>
            body { font-family: -apple-system, BlinkMacSystemFont, 'PingFang SC', 'Helvetica Neue', sans-serif; padding: 32px 28px; color: #0F172A; line-height: 1.7; }
            h1 { font-size: 24px; margin-bottom: 8px; }
            .meta { color: #475569; font-size: 13px; margin-bottom: 24px; }
            .badge { display: inline-block; padding: 4px 10px; border-radius: 999px; background: #F3E8FF; color: #6D28D9; font-size: 12px; font-weight: 600; margin-right: 8px; }
            pre { white-space: pre-wrap; word-break: break-word; font-family: inherit; font-size: 14px; background: #F8FAFC; padding: 18px; border-radius: 14px; }
          </style>
        </head>
        <body>
          <div class=\"badge\">AI 简历历史结果</div>
          <h1>\(escapedHTML(record.title))</h1>
          <div class=\"meta\">\(escapedHTML(record.createdAtText)) · \(escapedHTML(record.typeText)) · \(escapedHTML(record.statusText))</div>
          <pre>\(escapedHTML(body))</pre>
        </body>
        </html>
        """

        let formatter = UIMarkupTextPrintFormatter(markupText: html)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)

        let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let printable = page.insetBy(dx: 20, dy: 20)
        renderer.setValue(page, forKey: "paperRect")
        renderer.setValue(printable, forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, .zero, nil)
        for index in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: index, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }

        let url = documentsDirectory.appendingPathComponent("\(fileName).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func escapedHTML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}

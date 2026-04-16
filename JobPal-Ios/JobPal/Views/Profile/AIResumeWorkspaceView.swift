import SwiftUI

struct AIResumeWorkspaceView: View {
    @EnvironmentObject private var dataManager: DataManager

    let preferredResume: Resume?
    let entryMode: AIResumeBuilderView.EntryMode

    @State private var historyRecords: [AIResumeWorkspaceHistoryRecord] = []
    @State private var selectedResumeForOptimization: Resume?
    @State private var routeToCreateBuilder = false
    @State private var routeToOptimizeBuilder = false
    @State private var selectedHistoryRecord: AIResumeWorkspaceHistoryRecord?
    @State private var showHistoryPage = false
    @State private var showUpgradePrompt = false
    @State private var showSubscriptionUpgrade = false

    init(
        preferredResume: Resume? = nil,
        entryMode: AIResumeBuilderView.EntryMode = .createFromProfile
    ) {
        self.preferredResume = preferredResume
        self.entryMode = entryMode
    }

    private var currentTargetPosition: String {
        let position = UserProfileManager.shared.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return position.isEmpty ? "未设置目标岗位" : position
    }

    private var recentRecords: [AIResumeWorkspaceHistoryRecord] {
        Array(historyRecords.prefix(5))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard
                actionCards
                recentHistorySection
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationTitle("AI简历助手")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("历史记录") {
                    showHistoryPage = true
                }
            }
        }
        .background(navigationLinks)
        .sheet(isPresented: $showSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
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
        .onAppear {
            loadHistory()
            selectedResumeForOptimization = preferredResume
            if entryMode == .optimizeExisting, preferredResume != nil, !routeToOptimizeBuilder {
                routeToOptimizeBuilder = true
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("AI简历助手")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                    Text("一键生成、优化、管理你的简历版本")
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.92))
                }
                Spacer()
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
            }

            HStack(spacing: 10) {
                workspaceStat(title: "最近记录", value: "\(historyRecords.count)")
                workspaceStat(title: "目标岗位", value: currentTargetPosition)
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color(hex: "8B5CF6"), Color(hex: "EC4899")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(18)
    }

    private var actionCards: some View {
        VStack(spacing: 12) {
            workspaceActionCard(
                title: "优化已有简历",
                subtitle: preferredResume == nil ? "选择你已有的简历，AI 会直接生成优化版本" : "当前将基于指定简历直接进入优化流程",
                buttonTitle: preferredResume == nil ? "选择简历并开始" : "继续优化",
                accent: Color(hex: "7C3AED"),
                systemImage: "wand.and.stars.inverse"
            ) {
                guard dataManager.getSubscriptionStatus() else {
                    showUpgradePrompt = true
                    return
                }
                selectedResumeForOptimization = preferredResume ?? dataManager.getDefaultResume() ?? dataManager.resumes.first
                routeToOptimizeBuilder = true
            }

            workspaceActionCard(
                title: "新建岗位简历",
                subtitle: "基于职业档案和求职意向，直接生成一版可投递简历",
                buttonTitle: "立即生成",
                accent: Color(hex: "0EA5E9"),
                systemImage: "doc.badge.plus"
            ) {
                guard dataManager.getSubscriptionStatus() else {
                    showUpgradePrompt = true
                    return
                }
                selectedResumeForOptimization = nil
                routeToCreateBuilder = true
            }
        }
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("最近记录")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                Spacer()
                Button("查看全部历史") {
                    showHistoryPage = true
                }
                .font(.system(size: 13, weight: .medium))
            }

            if recentRecords.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("你还没有 AI 简历记录")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Text("现在就生成一版岗位简历，或优化你已有的简历")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.tertiaryBackground)
                .cornerRadius(14)
            } else {
                VStack(spacing: 10) {
                    ForEach(recentRecords) { record in
                        Button(action: {
                            selectedHistoryRecord = record
                        }) {
                            HStack(alignment: .top, spacing: 12) {
                                Circle()
                                    .fill(record.type == .optimize ? Color(hex: "8B5CF6") : Color(hex: "0EA5E9"))
                                    .frame(width: 10, height: 10)
                                    .padding(.top, 5)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(record.typeText) · \(record.title)")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(Color.primaryText)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(record.statusText)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(record.status == .success ? Color(hex: "10B981") : Color(hex: "F59E0B"))
                                    }

                                    Text(record.targetJobTitle ?? (record.sourceResumeName ?? "通用简历"))
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                        .lineLimit(2)

                                    Text(record.createdAtText)
                                        .font(.system(size: 11))
                                        .foregroundColor(Color.tertiaryText)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(14)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    private var navigationLinks: some View {
        ZStack {
            NavigationLink(
                destination: AIResumeHistoryView(
                    records: $historyRecords,
                    onOpenRecord: { record in
                        selectedHistoryRecord = record
                    },
                    onContinueOptimize: { record in
                        selectedResumeForOptimization = resumeForRecord(record)
                        if record.type == .optimize {
                            routeToOptimizeBuilder = true
                        } else {
                            routeToCreateBuilder = true
                        }
                    }
                ),
                isActive: $showHistoryPage
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: ResumeTemplateBuilderView(
                    preferredResume: nil,
                    entryMode: .createFromProfile,
                    autoGenerateOnAppear: true,
                    onComplete: { _ in
                        loadHistory()
                    }
                )
                .environmentObject(dataManager),
                isActive: $routeToCreateBuilder
            ) {
                EmptyView()
            }
            .hidden()

            NavigationLink(
                destination: ResumeTemplateBuilderView(
                    preferredResume: selectedResumeForOptimization,
                    entryMode: .optimizeExisting,
                    autoGenerateOnAppear: true,
                    onComplete: { _ in
                        loadHistory()
                    }
                )
                .environmentObject(dataManager),
                isActive: $routeToOptimizeBuilder
            ) {
                EmptyView()
            }
            .hidden()

            if let selectedHistoryRecord {
                NavigationLink(
                    destination: ResumeTemplateBuilderView(
                        preferredResume: resumeForRecord(selectedHistoryRecord),
                        entryMode: selectedHistoryRecord.type == .optimize ? .optimizeExisting : .createFromProfile,
                        autoGenerateOnAppear: false,
                        initialHistoryRecord: selectedHistoryRecord,
                        onComplete: { _ in
                            loadHistory()
                        }
                    )
                    .environmentObject(dataManager),
                    isActive: Binding(
                        get: { self.selectedHistoryRecord != nil },
                        set: { isActive in
                            if !isActive {
                                self.selectedHistoryRecord = nil
                                loadHistory()
                            }
                        }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            }
        }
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

    private func workspaceStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.12))
        .cornerRadius(12)
    }

    private func workspaceActionCard(title: String, subtitle: String, buttonTitle: String, accent: Color, systemImage: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(accent.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(systemName: systemImage)
                        .foregroundColor(accent)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineSpacing(3)
                }
            }

            Button(action: action) {
                Text(buttonTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(accent)
                    .cornerRadius(12)
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
    }
}

struct AIResumeHistoryView: View {
    @Binding var records: [AIResumeWorkspaceHistoryRecord]
    let onOpenRecord: (AIResumeWorkspaceHistoryRecord) -> Void
    let onContinueOptimize: (AIResumeWorkspaceHistoryRecord) -> Void

    var body: some View {
        List {
            if records.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("暂无历史记录")
                        .font(.system(size: 16, weight: .semibold))
                    Text("你生成或优化过的简历版本会保存在这里")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(.vertical, 12)
            } else {
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 10) {
                        Button(action: { onOpenRecord(record) }) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(record.typeText) · \(record.title)")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(Color.primaryText)
                                    Spacer()
                                    Text(record.statusText)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(record.status == .success ? Color(hex: "10B981") : Color(hex: "F59E0B"))
                                }
                                Text(record.sourceResumeName ?? record.targetJobTitle ?? "基于职业档案")
                                    .font(.system(size: 13))
                                    .foregroundColor(Color.secondaryText)
                                Text(record.createdAtText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.tertiaryText)
                            }
                        }
                        .buttonStyle(PlainButtonStyle())

                        HStack(spacing: 10) {
                            Button("查看结果") { onOpenRecord(record) }
                                .font(.system(size: 13, weight: .medium))
                            Button("继续优化") { onContinueOptimize(record) }
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundColor(Color.primaryAccent)
                    }
                    .padding(.vertical, 6)
                }
                .onDelete { offsets in
                    AIResumeHistoryStore.delete(at: offsets, from: &records)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle("历史记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}

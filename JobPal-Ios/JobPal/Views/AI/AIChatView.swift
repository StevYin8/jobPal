//
//  AIChatView.swift
//  JobPal
//
//  AI Chat Assistant View - Modern Design
//

import SwiftUI
import Combine
import UIKit

struct PresentedJobDetail: Identifiable, Equatable {
    let jobId: Int
    let id = UUID()
}

enum AIChatSheetRoute: Identifiable, Equatable {
    case subscription
    case history
    case share(URL)
    case addInterview
    case login
    case aiConsent
    case personaSelection
    case memory

    var id: String {
        switch self {
        case .subscription:
            return "subscription"
        case .history:
            return "history"
        case .share(let url):
            return "share-\(url.absoluteString)"
        case .addInterview:
            return "addInterview"
        case .login:
            return "login"
        case .aiConsent:
            return "aiConsent"
        case .personaSelection:
            return "personaSelection"
        case .memory:
            return "memory"
        }
    }
}

enum AIChatAlertRoute: Identifiable, Equatable {
    case help
    case clearConfirmation
    case exportSuccess
    case exportError

    var id: String {
        switch self {
        case .help:
            return "help"
        case .clearConfirmation:
            return "clearConfirmation"
        case .exportSuccess:
            return "exportSuccess"
        case .exportError:
            return "exportError"
        }
    }
}

struct AIChatCardActionPresentationState: Equatable {
    var showCardActionConfirm = false
    var pendingCardAction: AIAgentAction?
    var pendingCardActionPrompt = ""
    var showAddResumeSheet = false
    var showAIResumeBuilderSheet = false
    var pendingUploadedResumeId: UUID?
    var pendingAutoParseAfterUpload = false
    var pendingAutoGenerateAfterUpload = false
    var presentedJobDetail: PresentedJobDetail?
    var lastViewedJobId: Int?

    mutating func reset(keepingJobDetail: Bool = false) {
        showCardActionConfirm = false
        pendingCardAction = nil
        pendingCardActionPrompt = ""

        showAddResumeSheet = false
        showAIResumeBuilderSheet = false
        pendingUploadedResumeId = nil
        pendingAutoParseAfterUpload = false
        pendingAutoGenerateAfterUpload = false

        if !keepingJobDetail {
            presentedJobDetail = nil
            lastViewedJobId = nil
        }
    }

    mutating func presentConfirmation(for action: AIAgentAction, prompt: String) {
        pendingCardAction = action
        pendingCardActionPrompt = prompt
        showCardActionConfirm = true
    }

    mutating func clearConfirmation() {
        showCardActionConfirm = false
        pendingCardAction = nil
        pendingCardActionPrompt = ""
    }

    mutating func prepareResumeFlow(selectedResumeId: UUID?, autoParseAfterUpload: Bool, autoGenerateAfterUpload: Bool) {
        pendingUploadedResumeId = selectedResumeId
        pendingAutoParseAfterUpload = autoParseAfterUpload
        pendingAutoGenerateAfterUpload = autoGenerateAfterUpload
        showAIResumeBuilderSheet = selectedResumeId != nil
        showAddResumeSheet = selectedResumeId == nil
    }

    mutating func continueResumeFlow(with uploadedResumeId: UUID) {
        pendingUploadedResumeId = uploadedResumeId
        showAddResumeSheet = false
        showAIResumeBuilderSheet = true
    }

    mutating func finishResumeFlow(selectedResumeId: UUID?, keepSelectedResume: Bool) {
        showAddResumeSheet = false
        showAIResumeBuilderSheet = false
        pendingAutoParseAfterUpload = false
        pendingAutoGenerateAfterUpload = false
        pendingUploadedResumeId = keepSelectedResume ? selectedResumeId : nil
    }

    mutating func presentJobDetail(jobId: Int) {
        lastViewedJobId = jobId
        presentedJobDetail = PresentedJobDetail(jobId: jobId)
    }

    mutating func finishViewedJobDetail() {
        lastViewedJobId = nil
    }
}

struct AIChatView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject var viewModel: AIChatViewModel
    @ObservedObject private var navigationCoordinator = NavigationCoordinator.shared
    @ObservedObject private var authService = AuthService.shared
    @State private var activeAlert: AIChatAlertRoute?
    @State private var activeSheet: AIChatSheetRoute?
    @State private var cardActionPresentationState = AIChatCardActionPresentationState()
    @State private var interviewInputText = ""
    @State private var interviewInputImages: [UIImage] = []
    @State private var interviewSelectedJob: Job? = nil
    @State private var hasCheckedConsent = false
    @State private var hasPerformedInitialScroll = false
    @State private var userIsReviewingHistory = false
    @FocusState private var isInputFocused: Bool
    
    // Support both external and internal ViewModel initialization
    init(viewModel: AIChatViewModel? = nil) {
        self._viewModel = ObservedObject(wrappedValue: viewModel ?? AIChatViewModel())
    }
    
    // MARK: - Current Theme
    private var currentTheme: AIThemeConfig {
        viewModel.selectedPersona.themeConfig
    }
    
    var body: some View {
        if dataManager.currentMode == .publicTrack {
            PublicTrackAIView()
                .environmentObject(dataManager)
        } else {
        // 如果未登录，显示登录提示界面
        if !authService.isLoggedIn {
            loginPromptView
        } else if !dataManager.aiConsent {
            // 如果未同意 AI 条款，显示同意提示界面
            aiConsentRequiredView
        } else {
            mainChatView
        }
        }
    }
    
    // MARK: - Login Prompt View
    
    private var loginPromptView: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                Spacer()
                
                // AI图标
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "0088FF"), Color(hex: "00D4FF")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 80, height: 80)
                    
                    Image(systemName: "sparkles")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundColor(.white)
                }
                .shadow(color: Color(hex: "0088FF").opacity(0.3), radius: 12, x: 0, y: 4)
                
                VStack(spacing: 12) {
                    Text("ai.login.required.title".localized)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.primaryText)
                    
                    Text("ai.login.required.message".localized)
                        .font(.system(size: 16))
                        .foregroundColor(.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                }
                
                // 登录按钮
                Button {
                    activeSheet = .login
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "person.circle.fill")
                            .font(.system(size: 18))
                        Text("login.button".localized)
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "0088FF"), Color(hex: "007AFF")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(12)
                    .shadow(color: Color(hex: "0088FF").opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .padding(.horizontal, 32)
                .padding(.top, 8)
                
                Spacer()
            }
        }
        .navigationBarHidden(true)
    }
    
    // MARK: - AI Consent Required View
    
    private var aiConsentRequiredView: some View {
        AIConsentRequiredView {
            activeSheet = .aiConsent
        }
        .navigationBarHidden(true)
    }
    
    // MARK: - Main Chat View
    
    private var mainChatView: some View {
        VStack(spacing: 0) {
            // Header with gradient
            headerView
            
            // Scene shortcuts with modern pills
            // 本期暂不提供此功能
            // sceneShortcutsView
            
            // Messages list
            messagesListView
            
            // Modern input area
            inputAreaView
        }
        .background(
            ZStack {
                Color.background
                // Subtle persona-themed background gradient
                LinearGradient(
                    colors: [
                        currentTheme.primaryColor.opacity(0.03),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .center
                )
            }
        )
        .environment(\.aiTheme, currentTheme)
        .animation(.easeInOut(duration: currentTheme.transitionDuration), value: viewModel.selectedPersona)
        .navigationBarHidden(true)
        .onAppear {
            hasPerformedInitialScroll = false
            viewModel.setDataManager(dataManager)
            Task {
                await viewModel.fetchUsageInfo()
            }
            // Check for pending JD match context
            if navigationCoordinator.shouldProcessJDMatch,
               let context = navigationCoordinator.pendingJDMatchContext {
                viewModel.processJDMatchContext(context)
                navigationCoordinator.clearPendingContext()
            } else {
                // 没有待处理的 JD 匹配，显示开场白
                viewModel.onTabAppear()
            }
        }
        .onChange(of: navigationCoordinator.shouldProcessJDMatch) { shouldProcess in
            // Handle JD match context when navigated from JobDetailView
            if shouldProcess, let context = navigationCoordinator.pendingJDMatchContext {
                viewModel.processJDMatchContext(context)
                navigationCoordinator.clearPendingContext()
            }
        }
        .onDisappear {
            // 离开页面时处理临时开场白并保存
            viewModel.onTabDisappear()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            // App 进入后台时保存当前状态（继续后台输出）
            viewModel.saveMessages()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
            // App 即将终止时保存
            viewModel.saveMessages()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // App 回到前台时，如果流式已完成，保存消息
            viewModel.saveMessages()
        }
        .onChange(of: viewModel.pendingApplyURL?.absoluteString) { value in
            guard let value, let url = URL(string: value) else { return }
            openURL(url)
            viewModel.clearPendingApplyURL()
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .help:
                return Alert(
                    title: Text("ai.help.title".localized),
                    message: Text("ai.help.message".localized),
                    dismissButton: .cancel(Text("common.ok".localized))
                )
            case .clearConfirmation:
                return Alert(
                    title: Text("ai.clear.confirm.title".localized),
                    message: Text("ai.clear.confirm.message".localized),
                    primaryButton: .destructive(Text("ai.clear.confirm.delete".localized)) {
                        viewModel.clearMessages()
                    },
                    secondaryButton: .cancel(Text("ai.clear.confirm.cancel".localized))
                )
            case .exportSuccess:
                return Alert(
                    title: Text("ai.export.success.title".localized),
                    message: Text("ai.export.success.message".localized),
                    dismissButton: .cancel(Text("common.ok".localized))
                )
            case .exportError:
                return Alert(
                    title: Text("ai.export.error.title".localized),
                    message: Text("ai.export.error.message".localized),
                    dismissButton: .cancel(Text("common.ok".localized))
                )
            }
        }
        .overlay {
            if viewModel.showUpgradePrompt {
                UpgradePromptView(
                    title: "ai.upgrade.title".localized,
                    message: "ai.upgrade.message".localized,
                    onUpgrade: {
                        viewModel.showUpgradePrompt = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            activeSheet = .subscription
                        }
                    },
                    onCancel: {
                        viewModel.showUpgradePrompt = false
                    }
                )
            }
        }
        .sheet(item: $activeSheet) { route in
            switch route {
            case .subscription:
                NavigationView {
                    SubscriptionUpgradeView()
                        .environmentObject(dataManager)
                }
            case .history:
                ChatHistorySheet(
                    viewModel: viewModel,
                    isPresented: Binding(
                        get: { activeSheet == .history },
                        set: { newValue in
                            if !newValue, activeSheet == .history {
                                activeSheet = nil
                            }
                        }
                    )
                )
            case .share(let url):
                ShareSheet(items: [url])
            case .addInterview:
                AddInterviewInputSheet(
                    resultText: $interviewInputText,
                    resultImages: $interviewInputImages,
                    resultJob: $interviewSelectedJob
                ) {
                    handleAddInterviewSubmit()
                }
                .environmentObject(dataManager)
            case .login:
                LoginView()
            case .aiConsent:
                AIConsentView { agreed in
                    if !agreed {
                        hasCheckedConsent = true
                    }
                }
                .environmentObject(dataManager)
            case .personaSelection:
                AIPersonaSelectionView(
                    viewModel: viewModel,
                    isPresented: Binding(
                        get: { activeSheet == .personaSelection },
                        set: { newValue in
                            if !newValue, activeSheet == .personaSelection {
                                activeSheet = nil
                            }
                        }
                    )
                )
            case .memory:
                JojoMemoryView()
            }
        }
        .sheet(isPresented: Binding(
            get: { cardActionPresentationState.showAddResumeSheet },
            set: { newValue in
                if !newValue {
                    cardActionPresentationState.showAddResumeSheet = false
                }
            }
        )) {
            AddResumeView(existingResume: nil) { newResume in
                handleAddResumeCompletion(newResume)
            }
        }
        .sheet(isPresented: Binding(
            get: { cardActionPresentationState.showAIResumeBuilderSheet },
            set: { newValue in
                if !newValue {
                    cardActionPresentationState.showAIResumeBuilderSheet = false
                }
            }
        )) {
            AIResumeBuilderView(
                entryMode: AIResumeModePolicy.mode(hasSelectedResume: cardActionPresentationState.pendingUploadedResumeId != nil),
                preferredResumeId: cardActionPresentationState.pendingUploadedResumeId,
                autoParseAfterAppear: cardActionPresentationState.pendingAutoParseAfterUpload,
                autoGenerateAfterAppear: cardActionPresentationState.pendingAutoGenerateAfterUpload,
                onComplete: { optimizedResume in
                    handleResumeBuilderCompletion(optimizedResume)
                },
                onProfileParsed: { parsedResume in
                    handleResumeProfileParseCompletion(parsedResume)
                }
            )
            .environmentObject(dataManager)
        }
        .sheet(item: Binding(
            get: { cardActionPresentationState.presentedJobDetail },
            set: { newValue in
                cardActionPresentationState.presentedJobDetail = newValue
            }
        ), onDismiss: handleJobDetailDismissed) { detail in
            NavigationView {
                JobListingDetailView(jobId: detail.jobId)
                    .environmentObject(dataManager)
            }
        }
        .alert("确认执行", isPresented: Binding(
            get: { cardActionPresentationState.showCardActionConfirm },
            set: { newValue in
                if !newValue {
                    clearPendingCardActionConfirmation()
                }
            }
        )) {
            Button("取消", role: .cancel) {
                clearPendingCardActionConfirmation()
            }
            Button("确认") {
                confirmPendingCardAction()
            }
        } message: {
            Text(cardActionPresentationState.pendingCardActionPrompt)
        }
    }
    
    // MARK: - Header View
    
    private var headerView: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                Circle()
                    .fill(currentTheme.avatarGradient)
                    .frame(width: 34, height: 34)
                Image(systemName: viewModel.selectedPersona.icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
            }
            .shadow(color: currentTheme.primaryColor.opacity(0.16), radius: 4, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(viewModel.headerModeTitle)
                        .font(.system(size: 17, weight: .semibold, design: currentTheme.fontStyle.design))
                        .foregroundColor(.primaryText)

                    Text(viewModel.softHeaderModel.tag)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(currentTheme.primaryColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(currentTheme.primaryColor.opacity(0.08))
                        .cornerRadius(9)

                    ThemedPersonaBadge(persona: viewModel.selectedPersona, theme: currentTheme)
                }

                Text(viewModel.headerSubtitle)
                    .font(.system(size: 11, weight: .medium, design: currentTheme.fontStyle.design))
                    .foregroundColor(.secondaryText)
                    .lineSpacing(1)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
            
            Menu {
                if !viewModel.isPro {
                    Button {
                        if viewModel.hasReachedLimit {
                            viewModel.showUpgradePrompt = true
                        }
                    } label: {
                        Label(viewModel.usageBadgeText, systemImage: viewModel.hasReachedLimit ? "exclamationmark.circle.fill" : "sparkle")
                    }
                }

                Button {
                    activeSheet = .personaSelection
                } label: {
                    Label("ai.persona.select".localized, systemImage: "person.crop.circle")
                }

                Button {
                    activeSheet = .memory
                } label: {
                    Label("Jojo 记忆星图", systemImage: "brain.head.profile")
                }
                
                Divider()
                
                Button {
                    viewModel.startNewSession()
                    userIsReviewingHistory = false
                } label: {
                    Label("ai.new.chat".localized, systemImage: "plus.bubble")
                }
                
                Button {
                    activeSheet = .history
                    userIsReviewingHistory = false
                } label: {
                    Label("ai.history".localized, systemImage: "clock.arrow.circlepath")
                }
                
                Divider()
                
                Button(role: .destructive) {
                    activeAlert = .clearConfirmation
                } label: {
                    Label("ai.clear.history".localized, systemImage: "trash")
                }
                
                Divider()
                
                Button {
                    activeAlert = .help
                } label: {
                    Label("ai.help.title".localized, systemImage: "questionmark.circle")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
                    .foregroundColor(.secondaryText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            ZStack {
                Color.secondaryBackground
                currentTheme.headerGradient.opacity(0.38)
            }
            .shadow(color: currentTheme.primaryColor.opacity(0.05), radius: 5, x: 0, y: 2)
        )
    }
    
    // MARK: - Usage Badge
    
    private var usageBadge: some View {
        Button {
            if viewModel.hasReachedLimit {
                viewModel.showUpgradePrompt = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: viewModel.hasReachedLimit ? "exclamationmark.circle.fill" : "sparkle")
                    .font(.system(size: 10, weight: .medium))
                
                if viewModel.hasReachedLimit {
                    Text("ai.upgrade.pro".localized)
                        .font(.system(size: 11, weight: .medium))
                } else if viewModel.isPro {
                    Text("∞")
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    Text("\(viewModel.remainingCalls)")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(viewModel.hasReachedLimit ? Color.warning.opacity(0.15) : Color.primaryAccent.opacity(0.12))
            )
            .foregroundColor(viewModel.hasReachedLimit ? .warning : .primaryAccent)
        }
    }
    
    // MARK: - Scene Shortcuts
    
    private var sceneShortcutsView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ChatSceneType.allCases.filter { $0 != .general }) { scene in
                    ThemedSceneButton(
                        scene: scene,
                        isSelected: viewModel.selectedScene == scene,
                        theme: currentTheme
                    ) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            if scene == .addInterview {
                                // 点击添加面试时弹出输入弹框
                                activeSheet = .addInterview
                            } else {
                                viewModel.selectScene(scene)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color.secondaryBackground.opacity(0.95))
    }
    
    // MARK: - Add Interview Handler
    
    private func handleAddInterviewSubmit() {
        guard let job = interviewSelectedJob else { return }
        guard !interviewInputText.isEmpty || !interviewInputImages.isEmpty else { return }
        
        // 构建发送给 AI 的消息，包含关联职位信息
        var message = "ai.add.interview.prompt".localized
        message += "\n\n" + String(format: "ai.add.interview.job.info".localized, job.position, job.companyName)
        
        if !interviewInputText.isEmpty {
            message += "\n\n" + "ai.add.interview.content".localized + "\n" + interviewInputText
        }
        
        // 如果有图片，添加提示（当前版本不支持图片识别，但保留结构以便将来扩展）
        if !interviewInputImages.isEmpty {
            message += "\n\n" + String(format: "ai.add.interview.images.attached".localized, interviewInputImages.count)
        }
        
        // 设置场景并发送消息
        viewModel.selectedScene = .addInterview
        viewModel.inputText = message
        viewModel.sendMessage()
        
        // 清空输入
        interviewInputText = ""
        interviewInputImages = []
        interviewSelectedJob = nil
    }
    
    private func handleCardAction(_ action: AIAgentAction) {
        if shouldUseNativeConfirm(for: action) {
            updateCardActionPresentationState { state in
                state.presentConfirmation(for: action, prompt: confirmationPrompt(for: action))
            }
            return
        }
        performCardAction(action)
    }

    private func shouldUseNativeConfirm(for action: AIAgentAction) -> Bool {
        guard action.confirmRequired, action.payload["confirmed"] != "1" else { return false }
        return action.actionType == .optimizeResume || action.actionType == .parseResumeProfile
    }

    private func confirmationPrompt(for action: AIAgentAction) -> String {
        switch action.actionType {
        case .optimizeResume:
            return "将进入简历优化流程，是否继续？"
        case .parseResumeProfile:
            return "将进入职业档案解析流程，是否继续？"
        default:
            return "是否继续执行该操作？"
        }
    }

    private func currentCardActionPresentationState() -> AIChatCardActionPresentationState {
        cardActionPresentationState
    }

    private func applyCardActionPresentationState(_ state: AIChatCardActionPresentationState) {
        cardActionPresentationState = state
    }

    private func updateCardActionPresentationState(
        _ mutate: (inout AIChatCardActionPresentationState) -> Void
    ) {
        var state = currentCardActionPresentationState()
        mutate(&state)
        applyCardActionPresentationState(state)
    }

    private func resetCardActionPresentationState(keepingJobDetail: Bool = false) {
        updateCardActionPresentationState { state in
            state.reset(keepingJobDetail: keepingJobDetail)
        }
    }

    private func performCardAction(_ action: AIAgentAction) {
        var state = currentCardActionPresentationState()
        state.reset(keepingJobDetail: action.actionType == .viewJobDetail)

        switch action.actionType {
        case .optimizeResume, .parseResumeProfile:
            handleResumeCardAction(action, state: &state)
        case .viewJobDetail:
            handleJobDetailCardAction(action, state: &state)
        default:
            handleDefaultCardAction(action, state: &state)
        }

        applyCardActionPresentationState(state)
    }

    private func handleResumeCardAction(_ action: AIAgentAction, state: inout AIChatCardActionPresentationState) {
        viewModel.handleAgentCardAction(action)

        let selectedResumeId: UUID?
        if let resumeId = action.payload["resume_id"],
           let uuid = UUID(uuidString: resumeId),
           let resume = dataManager.getResume(byId: uuid) {
            selectedResumeId = resume.id
        } else {
            selectedResumeId = dataManager.resumes
                .sorted(by: { $0.lastUpdated > $1.lastUpdated })
                .first?
                .id
        }

        state.prepareResumeFlow(
            selectedResumeId: selectedResumeId,
            autoParseAfterUpload: action.actionType == .parseResumeProfile,
            autoGenerateAfterUpload: action.actionType == .optimizeResume
        )
    }

    private func handleAddResumeCompletion(_ newResume: Resume?) {
        guard let newResume else {
            finalizeResumeBuilderPresentation(keepSelectedResume: false)
            return
        }

        dataManager.addResume(newResume)
        updateCardActionPresentationState { state in
            state.continueResumeFlow(with: newResume.id)
        }
    }

    private func handleResumeBuilderCompletion(_ optimizedResume: Resume?) {
        if let optimizedResume {
            dataManager.addResume(optimizedResume)
            viewModel.handleResumeBuilderCompletion(savedResume: optimizedResume)
            finalizeResumeBuilderPresentation(selectedResumeId: optimizedResume.id, keepSelectedResume: true)
        } else {
            finalizeResumeBuilderPresentation(keepSelectedResume: false)
        }
    }

    private func handleResumeProfileParseCompletion(_ parsedResume: Resume?) {
        viewModel.handleResumeProfileParseCompletion(sourceResume: parsedResume)
        finalizeResumeBuilderPresentation(selectedResumeId: parsedResume?.id, keepSelectedResume: parsedResume != nil)
    }

    private func finalizeResumeBuilderPresentation(selectedResumeId: UUID? = nil, keepSelectedResume: Bool) {
        updateCardActionPresentationState { state in
            state.finishResumeFlow(selectedResumeId: selectedResumeId, keepSelectedResume: keepSelectedResume)
        }
    }

    private func clearPendingCardActionConfirmation() {
        updateCardActionPresentationState { state in
            state.clearConfirmation()
        }
    }

    private func confirmPendingCardAction() {
        guard var action = cardActionPresentationState.pendingCardAction else {
            clearPendingCardActionConfirmation()
            return
        }

        action.payload["confirmed"] = "1"
        clearPendingCardActionConfirmation()
        performCardAction(action)
    }

    private func handleJobDetailCardAction(_ action: AIAgentAction, state: inout AIChatCardActionPresentationState) {
        guard let jobId = viewModel.beginViewingJobDetail(with: action) else {
            state.reset()
            return
        }
        state.presentJobDetail(jobId: jobId)
    }

    private func handleDefaultCardAction(_ action: AIAgentAction, state: inout AIChatCardActionPresentationState) {
        _ = state
        viewModel.handleAgentCardAction(action)
    }

    private func handleJobDetailDismissed() {
        guard let jobId = cardActionPresentationState.lastViewedJobId else { return }
        viewModel.finishViewingJobDetail(jobId: jobId)
        updateCardActionPresentationState { state in
            state.finishViewedJobDetail()
        }
    }

    private func shouldAutoScroll(forStreaming: Bool = false) -> Bool {
        if viewModel.messages.isEmpty { return true }
        if !hasPerformedInitialScroll { return true }
        if forStreaming {
            return !userIsReviewingHistory
        }
        return !userIsReviewingHistory
    }

    // MARK: - Messages List
    
    private var messagesListView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    // Welcome message if empty
                    if viewModel.messages.isEmpty {
                        welcomeView
                            .id("welcome-bottom-anchor")
                    }
                    ForEach(viewModel.messages) { message in
                        MessageBubbleWrapper(
                            message: message,
                            onRetry: {
                                viewModel.retryMessage(message.id)
                            },
                            onExportPDF: { content in
                                exportToPDF(content: content)
                            },
                            onSaveToResume: { content in
                                saveToResume(content: content)
                            },
                            onCardAction: { action in
                                handleCardAction(action)
                            },
                            onFollowUpTap: { suggestion in
                                viewModel.sendQuickAction(suggestion)
                                userIsReviewingHistory = false
                            }
                        )
                        .id(message.id)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("chat-bottom-anchor")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .simultaneousGesture(
                TapGesture()
                    .onEnded {
                        dismissKeyboard()
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        if abs(value.translation.height) > 4 {
                            dismissKeyboard()
                        }
                        if value.translation.height > 8 {
                            userIsReviewingHistory = true
                        } else if value.translation.height < -20 {
                            userIsReviewingHistory = false
                        }
                    }
            )
            .scrollDismissesKeyboard(.immediately)
            .onAppear {
                DispatchQueue.main.async {
                    scrollToBottom(using: proxy, animated: false)
                    hasPerformedInitialScroll = true
                    userIsReviewingHistory = false
                }
            }
            .onChange(of: viewModel.messages.count) { _ in
                guard shouldAutoScroll() else { return }
                scrollToBottom(using: proxy, animated: hasPerformedInitialScroll)
            }
            .onChange(of: viewModel.messages.last?.content) { newValue in
                if let lastMessage = viewModel.messages.last,
                   lastMessage.status == .streaming,
                   newValue != nil,
                   shouldAutoScroll(forStreaming: true) {
                    scrollToBottom(using: proxy, animated: false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if userIsReviewingHistory && !viewModel.messages.isEmpty {
                    Button {
                        userIsReviewingHistory = false
                        scrollToBottom(using: proxy, animated: true)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 14))
                            Text("回到底部")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.72))
                        .cornerRadius(18)
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 12)
                }
            }
        }
    }
    
    private func scrollToBottom(using proxy: ScrollViewProxy, animated: Bool) {
        let action = {
            proxy.scrollTo("chat-bottom-anchor", anchor: .bottom)
        }

        if animated {
            withAnimation(.easeOut(duration: 0.28)) {
                action()
            }
        } else {
            action()
        }
    }

    // MARK: - Welcome View
    
    private var welcomeView: some View {
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: currentTheme.avatarGradientColors.map { $0.opacity(0.25) },
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 28, height: 28)

                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(currentTheme.primaryColor)
            }

            VStack(alignment: .leading, spacing: 0) {
                MarkdownTextView(
                    viewModel.selectedPersona.getWelcomeMessage(userStage: viewModel.currentJobStage.rawValue)
                )
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(currentTheme.bubbleBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: currentTheme.bubbleStyle.cornerRadius)
                        .stroke(currentTheme.bubbleBorderColor, lineWidth: currentTheme.bubbleStyle.borderWidth)
                )
                .cornerRadius(currentTheme.bubbleStyle.cornerRadius)
                .cornerRadius(4, corners: [.topLeft, .topRight, .bottomRight])
                .shadow(
                    color: currentTheme.bubbleShadow,
                    radius: currentTheme.bubbleStyle.shadowRadius,
                    x: 0,
                    y: 2
                )
            }

            Spacer(minLength: 20)
        }
        .padding(.top, 10)
    }

    private var firstEntryWelcomeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(viewModel.currentPersonaModeSubtitle)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !viewModel.emptyStateTips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(viewModel.emptyStateTips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(currentTheme.primaryColor)
                                .padding(.top, 2)

                            Text(tip)
                                .font(.system(size: 12, weight: .medium, design: currentTheme.fontStyle.design))
                                .foregroundColor(.secondaryText)
                                .lineSpacing(2)
                        }
                    }
                }
                .padding(.horizontal, 2)
            }

            quickActionSection(viewModel.modeQuickActions)
        }
    }

    private var workingStatusCard: some View {
        HStack(alignment: .center, spacing: 10) {
            ModernLoadingDots()
            Text(viewModel.workingStatusText)
                .font(.system(size: 12, weight: .medium, design: currentTheme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineSpacing(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(currentTheme.primaryColor.opacity(0.07))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(currentTheme.primaryColor.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(14)
    }

    private func primaryRecommendationCard(_ model: AIPrimaryRecommendationCardModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("当前更适合先做这一步")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(currentTheme.primaryColor)

            Text(model.title)
                .font(.system(size: 17, weight: .semibold, design: currentTheme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineLimit(2)

            Text(model.reason)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !model.evidence.isEmpty {
                evidenceSection(title: "推荐依据", items: model.evidence)
            }

            HStack(spacing: 8) {
                Button {
                    viewModel.sendQuickAction(model.primaryCTA)
                } label: {
                    Text(model.primaryCTA)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(currentTheme.avatarGradient)
                        .cornerRadius(12)
                }

                if let secondary = model.secondaryCTA {
                    Button {
                        viewModel.sendQuickAction(secondary)
                    } label: {
                        Text(secondary)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.secondaryBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.divider.opacity(0.45), lineWidth: 1)
                            )
                            .cornerRadius(12)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(currentTheme.primaryColor.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func continuationCard(_ model: AITaskContinuationCardModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("接着上次往下走")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondaryText)

            if let checkpoint = model.checkpoint {
                Text(checkpoint)
                    .font(.system(size: 12, weight: .semibold, design: currentTheme.fontStyle.design))
                    .foregroundColor(currentTheme.primaryColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(currentTheme.primaryColor.opacity(0.08))
                    .cornerRadius(10)
            }

            Text(model.title)
                .font(.system(size: 15, weight: .semibold, design: currentTheme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineLimit(2)

            Text(model.summary)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            Text(model.reason)
                .font(.system(size: 12))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !model.evidence.isEmpty {
                evidenceSection(title: "为什么建议继续", items: model.evidence)
            }

            Button {
                viewModel.sendQuickAction(model.cta)
            } label: {
                Text(model.cta)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(currentTheme.primaryColor)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.divider.opacity(0.45), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private var judgementSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(viewModel.judgementSuggestions.prefix(2), id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(currentTheme.primaryColor.opacity(0.18))
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)

                    Text(item)
                        .font(.system(size: 12, weight: .medium, design: currentTheme.fontStyle.design))
                        .foregroundColor(.secondaryText)
                        .lineSpacing(2)
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private func evidenceSection(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondaryText)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(currentTheme.primaryColor.opacity(0.22))
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)

                    Text(item)
                        .font(.system(size: 12, weight: .medium, design: currentTheme.fontStyle.design))
                        .foregroundColor(.secondaryText)
                        .lineSpacing(2)
                }
            }
        }
        .padding(.top, 2)
    }

    private var errorRecoveryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(viewModel.errorRecoveryTitle)
                .font(.system(size: 15, weight: .semibold, design: currentTheme.fontStyle.design))
                .foregroundColor(.primaryText)

            Text(viewModel.errorRecoveryMessage)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            HStack(spacing: 8) {
                Button {
                    if viewModel.hasReachedLimit {
                        viewModel.showUpgradePrompt = true
                    } else if let lastUserMessage = viewModel.messages.last(where: { $0.role == .user }) {
                        viewModel.inputText = lastUserMessage.content
                    }
                } label: {
                    Text(viewModel.hasReachedLimit ? "去升级" : "重试刚才的问题")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(currentTheme.avatarGradient)
                        .cornerRadius(12)
                }

                if !viewModel.hasReachedLimit {
                    Button {
                        isInputFocused = true
                    } label: {
                        Text("换个说法继续")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.secondaryBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.divider.opacity(0.45), lineWidth: 1)
                            )
                            .cornerRadius(12)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.orange.opacity(0.22), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func quickActionSection(_ actions: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(actions, id: \.self) { chip in
                    Button {
                        viewModel.sendQuickAction(chip)
                    } label: {
                        Text(chip)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primaryText)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Color.secondaryBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(Color.divider.opacity(0.45), lineWidth: 1)
                            )
                            .cornerRadius(11)
                    }
                }
            }
            .padding(.horizontal, 1)
        }
    }
    
    // MARK: - Input Area
    
    private var inputAreaView: some View {
        VStack(spacing: 0) {
            if let scene = viewModel.selectedScene {
                HStack(spacing: 6) {
                    Image(systemName: scene.icon)
                        .font(.system(size: 11))
                    Text(scene.displayName)
                        .font(.system(size: 12, weight: currentTheme.fontStyle.weight, design: currentTheme.fontStyle.design))

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            viewModel.selectedScene = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(.secondaryText)
                    }
                }
                .foregroundColor(currentTheme.primaryColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(currentTheme.primaryColor.opacity(0.08))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(alignment: .bottom, spacing: 10) {
                ThemedInputField(
                    text: $viewModel.inputText,
                    placeholder: viewModel.suggestedPromptPlaceholder,
                    isFocused: _isInputFocused,
                    isLoading: viewModel.isLoading,
                    theme: currentTheme
                )

                Button {
                    if viewModel.isLoading {
                        viewModel.cancelStreaming()
                    } else {
                        viewModel.sendMessage()
                        isInputFocused = false
                        userIsReviewingHistory = false
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                viewModel.canSendMessage || viewModel.isLoading
                                    ? LinearGradient(colors: currentTheme.avatarGradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [Color.tertiaryBackground, Color.tertiaryBackground], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .frame(width: 36, height: 36)

                        Image(systemName: viewModel.isLoading ? "stop.fill" : "arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(viewModel.canSendMessage || viewModel.isLoading ? .white : .tertiaryText)
                    }
                    .shadow(
                        color: viewModel.canSendMessage || viewModel.isLoading ? currentTheme.primaryColor.opacity(0.3) : Color.clear,
                        radius: 4, x: 0, y: 2
                    )
                }
                .disabled(!viewModel.canSendMessage && !viewModel.isLoading)
                .animation(.spring(response: 0.3), value: viewModel.canSendMessage)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(Color.secondaryBackground)
    }

    private func dismissKeyboard() {
        guard isInputFocused else { return }
        isInputFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    
    
    private var collapsedQuickActionBar: some View {
        Menu {
            ForEach(viewModel.compactInputActions, id: \.self) { action in
                Button(action) {
                    viewModel.sendQuickAction(action)
                    isInputFocused = false
                    userIsReviewingHistory = false
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(currentTheme.primaryColor)
                Text(viewModel.collapsedQuickEntryTitle)
                    .font(.system(size: 12, weight: .semibold, design: currentTheme.fontStyle.design))
                    .foregroundColor(.primaryText)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.tertiaryBackground)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    
    private func exportToPDF(content: String) {
        if let url = PDFExportService.shared.generatePDF(from: content, title: "AI_Resume_\(formattedDate())") {
            activeSheet = .share(url)
        } else {
            activeAlert = .exportError
        }
    }
    
    private func saveToResume(content: String) {
        let title = "AI简历_\(formattedDate())"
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
            activeAlert = .exportSuccess
        } else {
            activeAlert = .exportError
        }
    }
    
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter.string(from: Date())
    }
}

struct AIChatWelcomeSectionView: View {
    @ObservedObject var viewModel: AIChatViewModel
    let theme: AIThemeConfig
    let isInputFocused: () -> Void
    let sendQuickAction: (String) -> Void
    let openUpgrade: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if viewModel.shouldShowErrorRecovery {
                AIChatRecoveryCardView(
                    title: viewModel.errorRecoveryTitle,
                    message: viewModel.errorRecoveryMessage,
                    isLimited: viewModel.hasReachedLimit,
                    primaryAction: {
                        if viewModel.hasReachedLimit {
                            openUpgrade()
                        } else if let lastUserMessage = viewModel.messages.last(where: { $0.role == .user }) {
                            viewModel.inputText = lastUserMessage.content
                        }
                    },
                    secondaryAction: {
                        isInputFocused()
                    }
                )
            }

            if viewModel.pageState == .streamingReply {
                AIChatWorkingStatusCardView(text: viewModel.workingStatusText, theme: theme)
            }

            switch viewModel.pageState {
            case .emptyColdStart:
                firstEntrySection
            case .continuationReady:
                if let continuation = viewModel.continuationCardModel {
                    continuationCard(continuation)
                }
                judgementSuggestionsSection
            case .readyToAdvance, .errorRecovery, .limitedState:
                if let primary = viewModel.primaryTaskCardModel {
                    primaryRecommendationCard(primary)
                }
                if let continuation = viewModel.continuationCardModel {
                    continuationCard(continuation)
                }
                judgementSuggestionsSection
                quickActionSection(viewModel.visibleTaskQuickActions)
            case .activeConversation, .streamingReply:
                EmptyView()
            }
        }
    }

    private var firstEntrySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(viewModel.currentPersonaModeSubtitle)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !viewModel.emptyStateTips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(viewModel.emptyStateTips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(theme.primaryColor)
                                .padding(.top, 2)

                            Text(tip)
                                .font(.system(size: 12, weight: .medium, design: theme.fontStyle.design))
                                .foregroundColor(.secondaryText)
                                .lineSpacing(2)
                        }
                    }
                }
                .padding(.horizontal, 2)
            }

            quickActionSection(viewModel.modeQuickActions)
        }
    }

    private var judgementSuggestionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(viewModel.judgementSuggestions, id: \.self) { suggestion in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(theme.primaryColor.opacity(0.18))
                        .frame(width: 7, height: 7)
                        .padding(.top, 6)

                    Text(suggestion)
                        .font(.system(size: 12, weight: .medium, design: theme.fontStyle.design))
                        .foregroundColor(.secondaryText)
                        .lineSpacing(2)
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private func primaryRecommendationCard(_ model: AIPrimaryRecommendationCardModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("当前更适合先做这一步")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(theme.primaryColor)

            Text(model.title)
                .font(.system(size: 17, weight: .semibold, design: theme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineLimit(2)

            Text(model.reason)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !model.evidence.isEmpty {
                evidenceSection(title: "推荐依据", items: model.evidence)
            }

            HStack(spacing: 8) {
                Button {
                    sendQuickAction(model.primaryCTA)
                } label: {
                    Text(model.primaryCTA)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(theme.avatarGradient)
                        .cornerRadius(12)
                }

                if let secondary = model.secondaryCTA {
                    Button {
                        sendQuickAction(secondary)
                    } label: {
                        Text(secondary)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.primaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.secondaryBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.divider.opacity(0.45), lineWidth: 1)
                            )
                            .cornerRadius(12)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(theme.primaryColor.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func continuationCard(_ model: AITaskContinuationCardModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("接着上次往下走")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondaryText)

            if let checkpoint = model.checkpoint {
                Text(checkpoint)
                    .font(.system(size: 12, weight: .semibold, design: theme.fontStyle.design))
                    .foregroundColor(theme.primaryColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.primaryColor.opacity(0.08))
                    .cornerRadius(10)
                    .lineLimit(1)
            }

            Text(model.title)
                .font(.system(size: 15, weight: .semibold, design: theme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineLimit(2)

            Text(model.summary)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            Text(model.reason)
                .font(.system(size: 12))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            if !model.evidence.isEmpty {
                evidenceSection(title: "为什么建议继续", items: model.evidence)
            }

            Button {
                sendQuickAction(model.cta)
            } label: {
                Text(model.cta)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.primaryColor)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.divider.opacity(0.45), lineWidth: 1)
        )
        .cornerRadius(16)
    }

    private func evidenceSection(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondaryText)

            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(theme.primaryColor.opacity(0.22))
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)

                    Text(item)
                        .font(.system(size: 12, weight: .medium, design: theme.fontStyle.design))
                        .foregroundColor(.secondaryText)
                        .lineSpacing(2)
                        .lineLimit(1)
                }
            }
        }
        .padding(.top, 2)
    }

    private func quickActionSection(_ actions: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(actions, id: \.self) { action in
                    Button(action) {
                        sendQuickAction(action)
                    }
                    .font(.system(size: 12, weight: .medium, design: theme.fontStyle.design))
                    .foregroundColor(.primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.tertiaryBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.divider.opacity(0.40), lineWidth: 1)
                    )
                    .cornerRadius(10)
                }
            }
            .padding(.horizontal, 1)
        }
    }
}

struct AIChatWorkingStatusCardView: View {
    let text: String
    let theme: AIThemeConfig

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ModernLoadingDots()
            Text(text)
                .font(.system(size: 12, weight: .medium, design: theme.fontStyle.design))
                .foregroundColor(.primaryText)
                .lineSpacing(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(theme.primaryColor.opacity(0.07))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(theme.primaryColor.opacity(0.12), lineWidth: 1)
        )
        .cornerRadius(14)
    }
}

struct AIChatRecoveryCardView: View {
    let title: String
    let message: String
    let isLimited: Bool
    let primaryAction: () -> Void
    let secondaryAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.primaryText)

            Text(message)
                .font(.system(size: 13))
                .foregroundColor(.secondaryText)
                .lineSpacing(2)

            HStack(spacing: 8) {
                Button(action: primaryAction) {
                    Text(isLimited ? "去升级" : "重试刚才的问题")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "4F8CFF"), Color(hex: "6F5CFF")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                }

                if !isLimited {
                    Button(action: secondaryAction) {
                        Text("换个说法继续")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color.secondaryBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.divider.opacity(0.45), lineWidth: 1)
                            )
                            .cornerRadius(12)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.secondaryBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.orange.opacity(0.22), lineWidth: 1)
        )
        .cornerRadius(16)
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Jojo Memory View

struct JojoMemoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var memories: [AIMemoryTraceItem] = []
    @State private var selectedMemoryId: String?
    @State private var hoveredMemoryId: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var editingMemory: AIMemoryTraceItem?
    @State private var editText = ""
    @State private var showClearConfirmation = false

    private var selectedMemory: AIMemoryTraceItem? {
        memories.first { $0.id == selectedMemoryId } ?? memories.first
    }

    var body: some View {
        ZStack {
            memoryBackground

            VStack(spacing: 0) {
                memoryHeader
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                GeometryReader { geometry in
                    ZStack {
                        MemoryConstellationView(
                            memories: memories,
                            selectedMemoryId: selectedMemoryId,
                            hoveredMemoryId: hoveredMemoryId,
                            onSelect: { memory in
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                                    selectedMemoryId = memory.id
                                }
                            },
                            onHover: { memoryId in
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
                                    hoveredMemoryId = memoryId
                                }
                            }
                        )
                        .frame(width: geometry.size.width, height: geometry.size.height)

                        if isLoading {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.2)
                        }

                        if !isLoading, memories.isEmpty {
                            emptyMemoryState
                        }
                    }
                }

                if let selectedMemory {
                    memoryDetailPanel(selectedMemory)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await loadMemories()
        }
        .sheet(item: $editingMemory) { memory in
            NavigationView {
                VStack(spacing: 12) {
                    TextEditor(text: $editText)
                        .font(.system(size: 15))
                        .padding(10)
                        .frame(minHeight: 180)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(12)

                    Text("编辑后的内容会作为 Jojo 后续推荐和对话判断的长期依据。")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.58))
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer()
                }
                .padding()
                .background(Color(hex: "07111F").ignoresSafeArea())
                .navigationTitle("编辑记忆")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") {
                            editingMemory = nil
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            Task { await saveEditedMemory(memory) }
                        }
                    }
                }
            }
        }
        .alert("清空 Jojo 记忆？", isPresented: $showClearConfirmation) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                Task { await clearMemories() }
            }
        } message: {
            Text("这会归档当前所有 Jojo 长期记忆和候选记忆，后续推荐会重新学习。")
        }
    }

    private var memoryBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "020713"),
                    Color(hex: "081426"),
                    Color(hex: "0B1022")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [Color.cyan.opacity(0.24), Color.clear],
                center: .center,
                startRadius: 10,
                endRadius: 360
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [Color.purple.opacity(0.20), Color.clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 300
            )
            .ignoresSafeArea()
        }
    }

    private var memoryHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Jojo 记忆星图")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)

                Text("长期目标、偏好、技能和候选记忆会围绕 Jojo 自组织。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2)
            }

            Spacer()

            Button {
                showClearConfirmation = true
            } label: {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white.opacity(0.78))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .disabled(memories.isEmpty)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white.opacity(0.82))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
        }
    }

    private var emptyMemoryState: some View {
        VStack(spacing: 14) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 42, weight: .light))
                .foregroundColor(.cyan.opacity(0.9))

            Text("Jojo 还没有长期记忆")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)

            Text("当你告诉 Jojo 目标、偏好，或确认候选记忆后，星图会慢慢长出来。")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
        }
    }

    private func memoryDetailPanel(_ memory: AIMemoryTraceItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(memoryColor(for: memory).opacity(0.85))
                    .frame(width: 12, height: 12)
                    .shadow(color: memoryColor(for: memory).opacity(0.65), radius: 8)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(memoryTitle(memory))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)

                    Text(memorySubtitle(memory))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.58))
                }

                Spacer()

                Text(memory.status == "candidate" ? "候选" : "长期")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(memory.status == "candidate" ? .yellow : .cyan)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background((memory.status == "candidate" ? Color.yellow : Color.cyan).opacity(0.12))
                    .cornerRadius(999)
            }

            Text(memory.value ?? "暂无内容")
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.86))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            if let reason = memory.decisionReason, !reason.isEmpty {
                Text(reason)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.54))
                    .lineSpacing(3)
            }

            HStack(spacing: 10) {
                if memory.status == "candidate", let memoryId = memory.memoryId {
                    memoryActionButton("保存", icon: "checkmark.circle.fill", color: .cyan) {
                        Task { await approveMemory(memoryId) }
                    }
                }

                memoryActionButton("编辑", icon: "square.and.pencil", color: .white) {
                    editingMemory = memory
                    editText = memory.value ?? ""
                }

                if let memoryId = memory.memoryId {
                    memoryActionButton("删除", icon: "trash", color: .red) {
                        Task { await deleteMemory(memoryId) }
                    }
                }
            }
        }
        .padding(15)
        .background(.ultraThinMaterial)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.cyan.opacity(0.18), lineWidth: 1)
        )
        .cornerRadius(18)
        .shadow(color: Color.cyan.opacity(0.12), radius: 20, x: 0, y: -4)
    }

    private func memoryActionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        let isNeutral = title == "编辑"
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(isNeutral ? .white.opacity(0.82) : color)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(color.opacity(isNeutral ? 0.08 : 0.14))
            .cornerRadius(999)
        }
        .buttonStyle(.plain)
    }

    private func loadMemories() async {
        isLoading = true
        errorMessage = nil
        do {
            let loaded = try await AIChatService.shared.fetchAgentMemories(includeCandidates: true)
            await MainActor.run {
                memories = loaded
                selectedMemoryId = selectedMemoryId ?? loaded.first?.id
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func approveMemory(_ memoryId: String) async {
        do {
            if let updated = try await AIChatService.shared.updateAgentMemoryStatus(memoryId: memoryId, status: "active") {
                replaceMemory(updated)
            } else {
                await loadMemories()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveEditedMemory(_ memory: AIMemoryTraceItem) async {
        guard let memoryId = memory.memoryId else { return }
        do {
            if let updated = try await AIChatService.shared.updateAgentMemory(memoryId: memoryId, patch: ["value": editText]) {
                replaceMemory(updated)
            } else {
                await loadMemories()
            }
            editingMemory = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteMemory(_ memoryId: String) async {
        do {
            try await AIChatService.shared.deleteAgentMemory(memoryId: memoryId)
            memories.removeAll { $0.memoryId == memoryId }
            selectedMemoryId = memories.first?.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func clearMemories() async {
        do {
            try await AIChatService.shared.clearAgentMemories()
            memories = []
            selectedMemoryId = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func replaceMemory(_ memory: AIMemoryTraceItem) {
        if let index = memories.firstIndex(where: { $0.memoryId == memory.memoryId }) {
            memories[index] = memory
        } else {
            memories.insert(memory, at: 0)
        }
        selectedMemoryId = memory.id
    }

    private func memoryTitle(_ memory: AIMemoryTraceItem) -> String {
        let type = memory.resolvedType.replacingOccurrences(of: "_", with: " ")
        let key = memory.key?.replacingOccurrences(of: "_", with: " ")
        return [type, key].compactMap { $0 }.joined(separator: " · ")
    }

    private func memorySubtitle(_ memory: AIMemoryTraceItem) -> String {
        var parts: [String] = []
        if let source = memory.source {
            parts.append(source == "explicit_user_request" ? "用户明确告诉 Jojo" : "Jojo 推断")
        }
        if let confidence = memory.confidence {
            parts.append("置信度 \(Int((confidence * 100).rounded()))%")
        }
        if memory.appliesToRecommendations == false {
            parts.append("暂不用于推荐")
        }
        if let scope = memory.scope, !scope.isEmpty {
            parts.append(scope == "career" ? "求职范围" : scope)
        }
        if let useCount = memory.useCount, useCount > 0 {
            parts.append("已调用 \(useCount) 次")
        }
        return parts.isEmpty ? "Jojo 长期记忆" : parts.joined(separator: " · ")
    }
}

private struct MemoryConstellationView: View {
    let memories: [AIMemoryTraceItem]
    let selectedMemoryId: String?
    let hoveredMemoryId: String?
    let onSelect: (AIMemoryTraceItem) -> Void
    let onHover: (String?) -> Void

    var body: some View {
        TimelineView(.animation) { timeline in
            GeometryReader { geometry in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height * 0.46)
                let nodes = memoryNodes(in: geometry.size, time: time)

                ZStack {
                    Canvas { context, size in
                        drawOrbitGrid(context: context, center: center, size: size, time: time)
                        for node in nodes {
                            var path = Path()
                            path.move(to: center)
                            path.addLine(to: node.point)
                            context.stroke(
                                path,
                                with: .linearGradient(
                                    Gradient(colors: [Color.cyan.opacity(0.35), node.color.opacity(0.22)]),
                                    startPoint: center,
                                    endPoint: node.point
                                ),
                                lineWidth: node.isHighlighted ? 1.4 : 0.7
                            )
                        }
                    }

                    jojoCore(time: time)
                        .position(center)

                    ForEach(nodes) { node in
                        Button {
                            onSelect(node.memory)
                        } label: {
                            memoryNodeView(node)
                        }
                        .buttonStyle(.plain)
                        .position(node.point)
                        .onHover { hovering in
                            onHover(hovering ? node.memory.id : nil)
                        }
                    }
                }
            }
        }
    }

    private func memoryNodes(in size: CGSize, time: TimeInterval) -> [MemoryVisualNode] {
        guard !memories.isEmpty else { return [] }
        let center = CGPoint(x: size.width / 2, y: size.height * 0.46)
        let minSide = min(size.width, size.height)
        let baseRadius = max(92, minSide * 0.22)
        let maxRadius = max(baseRadius + 42, minSide * 0.38)

        return memories.enumerated().map { index, memory in
            let ratio = Double(index) / Double(max(memories.count, 1))
            let angle = ratio * Double.pi * 2 + Double(index % 3) * 0.36 + sin(time * 0.08) * 0.18
            let orbit = baseRadius + (Double(index % 4) / 3.0) * (maxRadius - baseRadius)
            let drift = sin(time * 0.65 + Double(index) * 0.9) * 10
            let radius = orbit + drift
            let x = center.x + cos(angle + time * 0.035) * radius
            let y = center.y + sin(angle + time * 0.028) * radius * 0.72
            let isHighlighted = selectedMemoryId == memory.id || hoveredMemoryId == memory.id
            return MemoryVisualNode(
                id: memory.id,
                memory: memory,
                point: CGPoint(x: x, y: y),
                color: memoryColor(for: memory),
                isHighlighted: isHighlighted,
                phase: time + Double(index) * 0.7
            )
        }
    }

    private func drawOrbitGrid(context: GraphicsContext, center: CGPoint, size: CGSize, time: TimeInterval) {
        for index in 0..<4 {
            let radius = CGFloat(90 + index * 58) + CGFloat(sin(time * 0.25 + Double(index)) * 3)
            let rect = CGRect(
                x: center.x - radius,
                y: center.y - radius * 0.72,
                width: radius * 2,
                height: radius * 1.44
            )
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(Color.cyan.opacity(0.05 + Double(index) * 0.018)),
                lineWidth: 1
            )
        }

        for index in 0..<36 {
            let x = CGFloat((index * 83) % max(Int(size.width), 1))
            let y = CGFloat((index * 139) % max(Int(size.height), 1))
            let opacity = 0.18 + sin(time + Double(index)) * 0.08
            let rect = CGRect(x: x, y: y, width: 1.4, height: 1.4)
            context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(opacity)))
        }
    }

    private func jojoCore(time: TimeInterval) -> some View {
        ZStack {
            Circle()
                .fill(Color.cyan.opacity(0.14))
                .frame(width: 118, height: 118)
                .scaleEffect(1 + sin(time * 1.4) * 0.035)
                .blur(radius: 2)

            Circle()
                .stroke(Color.cyan.opacity(0.42), lineWidth: 1.5)
                .frame(width: 92, height: 92)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white, Color.cyan.opacity(0.85), Color.blue.opacity(0.28)],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 48
                    )
                )
                .frame(width: 70, height: 70)
                .shadow(color: Color.cyan.opacity(0.72), radius: 24)

            VStack(spacing: 2) {
                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .bold))
                Text("jojo")
                    .font(.system(size: 12, weight: .black))
            }
            .foregroundColor(Color(hex: "07111F"))
        }
    }

    private func memoryNodeView(_ node: MemoryVisualNode) -> some View {
        let scale = node.isHighlighted ? 1.32 : 1 + sin(node.phase * 1.2) * 0.045
        return VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(node.color.opacity(0.22))
                    .frame(width: 58, height: 58)
                    .blur(radius: 1.2)

                Circle()
                    .fill(node.color.opacity(0.95))
                    .frame(width: 32, height: 32)
                    .shadow(color: node.color.opacity(0.65), radius: node.isHighlighted ? 18 : 10)

                Image(systemName: icon(for: node.memory))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: "07111F"))
            }

            Text(label(for: node.memory))
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(node.isHighlighted ? 0.95 : 0.72))
                .lineLimit(1)
                .frame(width: 86)
        }
        .scaleEffect(scale)
    }

    private func label(for memory: AIMemoryTraceItem) -> String {
        if let key = memory.key, !key.isEmpty {
            return key.replacingOccurrences(of: "_", with: " ")
        }
        return memory.resolvedType
    }

    private func icon(for memory: AIMemoryTraceItem) -> String {
        switch memory.resolvedType {
        case "goal":
            return "scope"
        case "preference":
            return "slider.horizontal.3"
        case "skill":
            return "bolt.fill"
        case "conversation_summary":
            return "text.bubble.fill"
        default:
            return memory.status == "candidate" ? "questionmark" : "circle.grid.cross"
        }
    }
}

private struct MemoryVisualNode: Identifiable {
    let id: String
    let memory: AIMemoryTraceItem
    let point: CGPoint
    let color: Color
    let isHighlighted: Bool
    let phase: TimeInterval
}

private func memoryColor(for memory: AIMemoryTraceItem) -> Color {
    if memory.status == "candidate" {
        return Color.yellow
    }
    switch memory.resolvedType {
    case "goal":
        return Color.cyan
    case "preference":
        return Color.purple
    case "skill":
        return Color.green
    case "profile":
        return Color.blue
    case "conversation_summary":
        return Color.orange
    default:
        return Color(hex: "8BE9FF")
    }
}

// MARK: - Modern Scene Button

struct ModernSceneButton: View {
    let scene: ChatSceneType
    let isSelected: Bool
    let action: () -> Void
    
    @Environment(\.aiTheme) private var theme
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: scene.icon)
                    .font(.system(size: 10, weight: .medium))
                Text(scene.displayName)
                    .font(.system(size: 12, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Group {
                    if isSelected {
                        LinearGradient(
                            colors: theme.avatarGradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.tertiaryBackground
                    }
                }
            )
            .foregroundColor(isSelected ? .white : .primaryText)
            .cornerRadius(theme.buttonStyle.cornerRadius)
            .shadow(color: isSelected ? theme.primaryColor.opacity(0.25) : Color.clear, radius: 3, x: 0, y: 1)
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Themed Scene Button

struct ThemedSceneButton: View {
    let scene: ChatSceneType
    let isSelected: Bool
    let theme: AIThemeConfig
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: scene.icon)
                    .font(.system(size: 10, weight: .medium))
                Text(scene.displayName)
                    .font(.system(size: 12, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Group {
                    if isSelected {
                        LinearGradient(
                            colors: theme.avatarGradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.tertiaryBackground
                    }
                }
            )
            .foregroundColor(isSelected ? .white : .primaryText)
            .cornerRadius(theme.buttonStyle.cornerRadius)
            .shadow(color: isSelected ? theme.primaryColor.opacity(0.25) : Color.clear, radius: 3, x: 0, y: 1)
        }
        .buttonStyle(ScaleButtonStyle())
    }
}

// MARK: - Scale Button Style

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Modern Message Bubble

struct ModernMessageBubble: View {
    let message: ChatMessage
    let onRetry: () -> Void
    var onExportPDF: ((String) -> Void)?
    var onSaveToResume: ((String) -> Void)?
    var onCardAction: ((AIAgentAction) -> Void)?
    var onFollowUpTap: ((String) -> Void)?
    
    @Environment(\.aiTheme) private var theme
    
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.role == .user {
                Spacer(minLength: 60)
            } else {
                // AI Avatar with themed gradient
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: theme.avatarGradientColors.map { $0.opacity(0.25) },
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 28, height: 28)
                    
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.primaryColor)
                }
            }
            
            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
                // Message content
                if message.status == .streaming && message.content.isEmpty {
                    // Modern loading indicator with theme
                    HStack(spacing: 8) {
                        ThemedLoadingDots(theme: theme)
                        Text("ai.thinking".localized)
                            .font(.system(size: 13, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
                            .foregroundColor(theme.bubbleSecondaryTextColor)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(theme.bubbleBackgroundColor)
                    .cornerRadius(theme.bubbleStyle.cornerRadius)
                } else {
                    // Message bubble with themed style for AI
                    if message.role == .assistant {
                        VStack(alignment: .leading, spacing: 6) {
                            MarkdownTextView(message.content)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(theme.bubbleBackgroundColor)
                            .overlay(
                                RoundedRectangle(cornerRadius: theme.bubbleStyle.cornerRadius)
                                    .stroke(theme.bubbleBorderColor, lineWidth: theme.bubbleStyle.borderWidth)
                            )
                            .cornerRadius(theme.bubbleStyle.cornerRadius)
                            .cornerRadius(4, corners: [.topLeft, .topRight, .bottomRight])
                            .shadow(
                                color: theme.bubbleShadow,
                                radius: theme.bubbleStyle.shadowRadius,
                                x: 0,
                                y: 2
                            )
                            .contextMenu {
                                Button {
                                    UIPasteboard.general.string = message.content
                                } label: {
                                    Label("ai.copy".localized, systemImage: "doc.on.doc")
                                }
                                
                                Button {
                                    onExportPDF?(message.content)
                                } label: {
                                    Label("ai.export.pdf".localized, systemImage: "square.and.arrow.up")
                                }
                                
                                Button {
                                    onSaveToResume?(message.content)
                                } label: {
                                    Label("ai.save.to.resume".localized, systemImage: "doc.badge.plus")
                                }
                            }
                        }
                    } else {
                        // User message with themed primary color
                        Text(message.content)
                            .font(theme.messageFont)
                            .foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                LinearGradient(
                                    colors: theme.avatarGradientColors,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(theme.bubbleStyle.cornerRadius)
                            .cornerRadius(theme.bubbleStyle.cornerRadius, corners: [.topLeft, .topRight, .bottomLeft])
                    }
                }
                
                // Status indicators
                if case .failed(let errorMsg) = message.status {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                        Text(errorMsg)
                            .font(.system(size: 12))
                        Button {
                            onRetry()
                        } label: {
                            Text("ai.retry".localized)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(theme.primaryColor)
                        }
                    }
                    .foregroundColor(.error)
                    .padding(.top, 4)
                }
                
                if message.status == .streaming && !message.content.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.5)
                            .tint(theme.primaryColor)
                        Text("ai.generating".localized)
                            .font(.system(size: 11, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
                            .foregroundColor(.secondaryText)
                    }
                    .padding(.top, 2)
                }
            }
            
            if message.role == .assistant {
                Spacer(minLength: 20)
            }
        }
    }
}

// MARK: - Agent Card View

struct AIAgentCardView: View {
    let card: AIAgentCard
    let onAction: (AIAgentAction) -> Void

    @State private var textValues: [String: String]
    @State private var singleValues: [String: String]
    @State private var multiValues: [String: Set<String>]
    @State private var sliderValues: [String: Double]

    init(card: AIAgentCard, onAction: @escaping (AIAgentAction) -> Void) {
        self.card = card
        self.onAction = onAction

        let fields = card.formFields ?? []
        _textValues = State(
            initialValue: Dictionary(uniqueKeysWithValues: fields.compactMap { field in
                guard field.fieldType == .text else { return nil }
                return (field.fieldId, field.textValue ?? "")
            })
        )
        _singleValues = State(
            initialValue: Dictionary(uniqueKeysWithValues: fields.compactMap { field in
                guard field.fieldType == .radio else { return nil }
                return (field.fieldId, field.selectedValue ?? "")
            })
        )
        _multiValues = State(
            initialValue: Dictionary(uniqueKeysWithValues: fields.compactMap { field in
                guard field.fieldType == .multiSelect else { return nil }
                return (field.fieldId, Set(field.selectedValues))
            })
        )
        _sliderValues = State(
            initialValue: Dictionary(uniqueKeysWithValues: fields.compactMap { field in
                guard field.fieldType == .slider else { return nil }
                return (field.fieldId, field.sliderValue ?? field.minValue ?? 0)
            })
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(card.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primaryText)

            if let subtitle = card.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.secondaryText)
            }

            if !card.isCollapsed, let body = card.body, !body.isEmpty {
                Text(body)
                    .font(.system(size: 12))
                    .foregroundColor(.secondaryText)
                    .lineSpacing(3)
            }

            if let status = card.status, !status.isEmpty {
                Text(status)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondaryAccent)
            }

            if !card.isCollapsed, let formFields = card.formFields, !formFields.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(formFields) { field in
                        formFieldView(field)
                    }
                }
                .padding(.top, 2)
            }

            if !card.isCollapsed && !card.buttons.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(card.buttons) { button in
                        Button(button.title) {
                            onAction(resolvedAction(for: button.action))
                        }
                        .disabled(button.isDisabled || isSubmitDisabled(for: button.action))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(button.isDisabled ? .tertiaryText : .secondaryAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((button.isDisabled ? Color.tertiaryText : Color.secondaryAccent).opacity(0.10))
                        .cornerRadius(8)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "F7F7F8"))
        .cornerRadius(10)
    }

    @ViewBuilder
    private func formFieldView(_ field: AIAgentFormField) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(field.label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.primaryText)

            switch field.fieldType {
            case .text:
                TextField(field.placeholder ?? "请输入", text: Binding(
                    get: { textValues[field.fieldId] ?? "" },
                    set: { textValues[field.fieldId] = $0 }
                ))
                .textFieldStyle(.roundedBorder)
            case .radio:
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(field.options) { option in
                        Button {
                            singleValues[field.fieldId] = option.value
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: singleValues[field.fieldId] == option.value ? "largecircle.fill.circle" : "circle")
                                Text(option.label)
                                    .font(.system(size: 12))
                                Spacer()
                            }
                            .foregroundColor(.primaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            case .multiSelect:
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(field.options) { option in
                        Button {
                            var selected = multiValues[field.fieldId] ?? []
                            if selected.contains(option.value) {
                                selected.remove(option.value)
                            } else {
                                selected.insert(option.value)
                            }
                            multiValues[field.fieldId] = selected
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: (multiValues[field.fieldId] ?? []).contains(option.value) ? "checkmark.square.fill" : "square")
                                Text(option.label)
                                    .font(.system(size: 12))
                                Spacer()
                            }
                            .foregroundColor(.primaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            case .slider:
                let minValue = field.minValue ?? 0
                let maxValue = field.maxValue ?? max(minValue, 100)
                let step = field.step ?? 1
                let sliderBinding = Binding(
                    get: { sliderValues[field.fieldId] ?? field.sliderValue ?? minValue },
                    set: { sliderValues[field.fieldId] = $0 }
                )

                VStack(alignment: .leading, spacing: 6) {
                    Slider(value: sliderBinding, in: minValue...maxValue, step: step)
                    Text("当前：\(Int(sliderBinding.wrappedValue))K")
                        .font(.system(size: 11))
                        .foregroundColor(.secondaryText)
                }
            }
        }
    }

    private func resolvedAction(for action: AIAgentAction) -> AIAgentAction {
        guard let formFields = card.formFields, !formFields.isEmpty else { return action }

        var mergedPayload = action.payload
        for field in formFields {
            switch field.fieldType {
            case .text:
                mergedPayload[field.fieldId] = textValues[field.fieldId]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            case .radio:
                mergedPayload[field.fieldId] = singleValues[field.fieldId] ?? ""
            case .multiSelect:
                let values = Array(multiValues[field.fieldId] ?? []).sorted()
                mergedPayload[field.fieldId] = values.joined(separator: ",")
            case .slider:
                if let value = sliderValues[field.fieldId] {
                    mergedPayload[field.fieldId] = String(Int(value))
                }
            }
        }

        return AIAgentAction(
            actionType: action.actionType,
            cardType: action.cardType,
            payload: mergedPayload,
            confirmRequired: action.confirmRequired,
            successCallback: action.successCallback,
            errorCallback: action.errorCallback
        )
    }

    private func isSubmitDisabled(for action: AIAgentAction) -> Bool {
        guard action.actionType == .submitForm, let formFields = card.formFields else { return false }
        return formFields.contains { field in
            guard field.required else { return false }
            switch field.fieldType {
            case .text:
                return (textValues[field.fieldId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .radio:
                return (singleValues[field.fieldId] ?? "").isEmpty
            case .multiSelect:
                return (multiValues[field.fieldId] ?? []).isEmpty
            case .slider:
                return sliderValues[field.fieldId] == nil
            }
        }
    }
}

// MARK: - Corner Radius Extension

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// MARK: - Modern Input Field

struct ModernInputField: View {
    @Binding var text: String
    let placeholder: String
    @FocusState var isFocused: Bool
    let isLoading: Bool
    
    @Environment(\.aiTheme) private var theme
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 15, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
                        .foregroundColor(.tertiaryText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                
                TextEditor(text: $text)
                    .font(.system(size: 15, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
                    .focused($isFocused)
                    .frame(minHeight: 36, maxHeight: 80)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .scrollContentBackground(.hidden)
                    .disabled(isLoading)
            }
        }
        .background(Color.tertiaryBackground)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(isFocused ? theme.primaryColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.2), value: isFocused)
    }
}

// MARK: - Themed Input Field

struct ThemedInputField: View {
    @Binding var text: String
    let placeholder: String
    @FocusState var isFocused: Bool
    let isLoading: Bool
    let theme: AIThemeConfig
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField(
                placeholder,
                text: $text,
                axis: .vertical
            )
            .font(.system(size: 15, weight: theme.fontStyle.weight, design: theme.fontStyle.design))
            .focused($isFocused)
            .lineLimit(1...4)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .disabled(isLoading)
        }
        .frame(minHeight: 40)
        .background(Color.tertiaryBackground)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(isFocused ? theme.primaryColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.2), value: isFocused)
    }
}

// MARK: - Modern Loading Dots

struct ModernLoadingDots: View {
    @State private var animationPhase = 0
    @State private var timerSubscription: AnyCancellable?
    @Environment(\.aiTheme) private var theme
    
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(theme.primaryColor)
                    .frame(width: 7, height: 7)
                    .scaleEffect(animationPhase == index ? 1.2 : 0.8)
                    .opacity(animationPhase == index ? 1 : 0.4)
            }
        }
        .onAppear {
            // Start timer only when visible
            timerSubscription = Timer.publish(every: 0.35, on: .main, in: .common)
                .autoconnect()
                .sink { _ in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        animationPhase = (animationPhase + 1) % 3
                    }
                }
        }
        .onDisappear {
            // Stop timer when not visible to save resources
            timerSubscription?.cancel()
            timerSubscription = nil
        }
    }
}

// MARK: - Themed Loading Dots

struct ThemedLoadingDots: View {
    let theme: AIThemeConfig
    @State private var animationPhase = 0
    @State private var timerSubscription: AnyCancellable?
    
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(theme.primaryColor)
                    .frame(width: 7, height: 7)
                    .scaleEffect(animationPhase == index ? 1.2 : 0.8)
                    .opacity(animationPhase == index ? 1 : 0.4)
            }
        }
        .onAppear {
            // Start timer only when visible
            timerSubscription = Timer.publish(every: 0.35, on: .main, in: .common)
                .autoconnect()
                .sink { _ in
                    withAnimation(.easeInOut(duration: 0.25)) {
                        animationPhase = (animationPhase + 1) % 3
                    }
                }
        }
        .onDisappear {
            // Stop timer when not visible to save resources
            timerSubscription?.cancel()
            timerSubscription = nil
        }
    }
}

// MARK: - Themed Persona Badge

struct ThemedPersonaBadge: View {
    let persona: AIPersonaType
    let theme: AIThemeConfig
    
    var body: some View {
        HStack(spacing: 4) {
            Text(theme.badgeIcon)
                .font(.system(size: 10))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(theme.primaryColor.opacity(0.15))
        )
    }
}

// MARK: - Legacy Components (kept for compatibility)

struct SceneButton: View {
    let scene: ChatSceneType
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        ModernSceneButton(scene: scene, isSelected: isSelected, action: action)
    }
}

struct MessageBubbleView: View {
    let message: ChatMessage
    let onRetry: () -> Void
    
    var body: some View {
        ModernMessageBubble(message: message, onRetry: onRetry)
    }
}

// MARK: - Message Bubble Wrapper

struct MessageBubbleWrapper: View {
    let message: ChatMessage
    let onRetry: () -> Void
    var onExportPDF: ((String) -> Void)?
    var onSaveToResume: ((String) -> Void)?
    var onCardAction: ((AIAgentAction) -> Void)?
    var onFollowUpTap: ((String) -> Void)?

    var body: some View {
        ModernMessageBubble(
            message: message,
            onRetry: onRetry,
            onExportPDF: onExportPDF,
            onSaveToResume: onSaveToResume,
            onCardAction: onCardAction,
            onFollowUpTap: onFollowUpTap
        )
    }
}

struct MessageInputField: View {
    @Binding var text: String
    let placeholder: String
    @FocusState var isFocused: Bool
    let isLoading: Bool
    
    var body: some View {
        ModernInputField(text: $text, placeholder: placeholder, isFocused: _isFocused, isLoading: isLoading)
    }
}

struct FollowUpSuggestionsView: View {
    let suggestions: [String]
    let onTap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        onTap(suggestion)
                    } label: {
                        Text(suggestion)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondaryText)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.secondaryBackground.opacity(0.88))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.divider.opacity(0.38), lineWidth: 1)
                            )
                            .cornerRadius(10)
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }
}

struct LoadingDotsView: View {
    var body: some View {
        ModernLoadingDots()
    }
}

// MARK: - Chat History Sheet

struct ChatHistorySheet: View {
    @ObservedObject var viewModel: AIChatViewModel
    @Binding var isPresented: Bool
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.sortedSessions.isEmpty {
                    // 空状态
                    VStack(spacing: 16) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 50))
                            .foregroundColor(.secondaryText)
                        
                        Text("ai.history.empty".localized)
                            .font(.system(size: 16))
                            .foregroundColor(.secondaryText)
                        
                        Text("ai.history.empty.hint".localized)
                            .font(.system(size: 14))
                            .foregroundColor(.tertiaryText)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(viewModel.sortedSessions) { session in
                            ChatHistoryRow(session: session)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    viewModel.loadSession(session)
                                    isPresented = false
                                }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                let session = viewModel.sortedSessions[index]
                                viewModel.deleteSession(session)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("ai.history.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("common.close".localized) {
                        isPresented = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.startNewSession()
                        isPresented = false
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ChatHistoryRow: View {
    let session: ChatSession
    
    private var personaTheme: AIThemeConfig {
        session.personaType.themeConfig
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.title.isEmpty ? "ai.history.untitled".localized : session.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.primaryText)
                    .lineLimit(1)
                
                Spacer()
                
                Text(formatDate(session.updatedAt))
                    .font(.system(size: 12))
                    .foregroundColor(.tertiaryText)
            }
            
            HStack(spacing: 8) {
                // 人格标签
                HStack(spacing: 4) {
                    Text(personaTheme.badgeIcon)
                        .font(.system(size: 10))
                    Text(session.personaType.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(personaTheme.primaryColor)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(personaTheme.primaryColor.opacity(0.12))
                )
                
                Text("\(session.messages.count) " + "ai.history.messages".localized)
                    .font(.system(size: 13))
                    .foregroundColor(.secondaryText)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(.tertiaryText)
            }
        }
        .padding(.vertical, 4)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        let calendar = Calendar.current
        
        if calendar.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else if calendar.isDateInYesterday(date) {
            return "ai.history.yesterday".localized
        } else {
            formatter.dateFormat = "MM-dd"
        }
        
        return formatter.string(from: date)
    }
}

// MARK: - Preview

struct AIChatView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            AIChatView()
                .environmentObject(DataManager())
        }
    }
}

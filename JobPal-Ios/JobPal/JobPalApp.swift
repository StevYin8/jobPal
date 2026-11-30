//
//  JobPalApp.swift
//  JobPal
//
//  Created by 尹少军 on 2025/4/14.
//

import SwiftUI

@main
struct JobPalApp: App {
    // 注册 AppDelegate 以支持后台同步和远程通知
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    @StateObject private var dataManager = DataManager()
    @StateObject private var languageManager = LanguageManager.shared
    @StateObject private var themeManager = ThemeManager.shared
    @StateObject private var cloudKitSyncManager = CloudKitSyncManager.shared
    @ObservedObject private var authService = AuthService.shared
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(dataManager)
                .environmentObject(languageManager)
                .environment(\.locale, Locale(identifier: languageManager.actualLanguage.rawValue))
                .environmentObject(themeManager)
                .environmentObject(cloudKitSyncManager)
                .preferredColorScheme(themeManager.preferredColorScheme)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    // 应用激活时检查 iCloud 状态
                    cloudKitSyncManager.checkiCloudAvailability()
                    dataManager.reloadShareImports()
                    dataManager.revalidateNextActionNotifications()
                    Task { await dataManager.storeKitManager?.updatePurchasedProducts() }
                    if TrackerFeatureFlags.emailConnections, !MailTrackingManager.shared.connections.isEmpty {
                        Task {
                            await MailTrackingManager.shared.syncAll(jobs: dataManager.jobs)
                        }
                    }
                }
                .onOpenURL { url in
                    guard url.scheme == "jobpal", url.host == "import" else { return }
                    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                    let sharedURL = components?.queryItems?.first(where: { $0.name == "url" }).flatMap { $0.value }.flatMap(URL.init(string:))
                    let text = components?.queryItems?.first(where: { $0.name == "text" })?.value
                    try? ShareImportQueue.enqueue(ShareImportItem(url: sharedURL, text: text))
                    dataManager.reloadShareImports()
                }
        }
    }
}

// MARK: - Root View (离线优先，不强制登录)
struct RootView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared
    
    // 是否需要显示引导页
    @State private var needsOnboarding: Bool
    @State private var addingFirstJob = false
    // 登录后是否显示加载测试数据的提示
    @State private var showSampleDataPrompt = false
    
    init() {
        let hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        let isUITestMode = JobPalUITestConfiguration.isEnabled

        _needsOnboarding = State(initialValue: isUITestMode ? false : !hasCompletedOnboarding)
    }
    
    var body: some View {
        Group {
            if needsOnboarding {
                if TrackerFeatureFlags.publicTrack {
                    OnboardingFlowView { needsOnboarding = false }
                } else {
                    TrackerFirstUseView(skip: finishTrackerOnboarding, addJob: {
                        finishTrackerOnboarding()
                        addingFirstJob = dataManager.localReadErrors.isEmpty && dataManager.canAddNewJob()
                    }, sample: dataManager.localReadErrors.isEmpty && dataManager.jobs.isEmpty ? {
                        finishTrackerOnboarding()
                        showSampleDataPrompt = true
                    } : nil)
                }
            } else {
                // 本地记录无需账号即可使用
                MainTabView()
                    .alert("onboarding.sample.data.title".localized, isPresented: $showSampleDataPrompt) {
                        Button("onboarding.load.sample".localized) {
                            if dataManager.localReadErrors.isEmpty && dataManager.jobs.isEmpty { dataManager.loadSampleData() }
                        }
                        Button("onboarding.start.fresh".localized, role: .cancel) { }
                    } message: {
                        Text("onboarding.sample.data.message".localized)
                    }
            }
        }
        .sheet(isPresented: $addingFirstJob) {
            NavigationView { AddJobView() }
        }
        .onAppear {
            JobPalUITestConfiguration.bootstrapIfNeeded(dataManager: dataManager)
        }
    }

    private func finishTrackerOnboarding() {
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        NavigationCoordinator.shared.selectedTab = 0
        needsOnboarding = false
    }
}

enum JobPalUITestConfiguration {
    private static var didBootstrap = false

    static var isEnabled: Bool {
        #if DEBUG
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("-jobpal-ui-test-mode") ||
            processInfo.environment["JOBPAL_UI_TEST_MODE"] == "1"
        #else
        return false
        #endif
    }

    static var isResumeFlowEnabled: Bool {
        let processInfo = ProcessInfo.processInfo
        return isEnabled && (
            processInfo.arguments.contains("-jobpal-ui-test-resume-flow") ||
            processInfo.environment["JOBPAL_UI_TEST_RESUME_FLOW"] == "1"
        )
    }

    static var shouldMockAIResult: Bool {
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("-jobpal-ui-test-fake-result") ||
            processInfo.environment["JOBPAL_UI_TEST_FAKE_RESULT"] == "1"
    }

    static var startTab: Int? {
        let rawValue = ProcessInfo.processInfo.environment["JOBPAL_UI_TEST_START_TAB"]?.lowercased()
        switch rawValue {
        case "profile":
            return 4
        case "ai", "explore":
            return 0
        case "analytics":
            return 3
        case "home":
            return 0
        default:
            return nil
        }
    }

    static func bootstrapIfNeeded(dataManager: DataManager) {
        guard isEnabled, !didBootstrap else { return }
        didBootstrap = true

        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")

        let authService = AuthService.shared
        authService.isLoggedIn = true
        authService.isPro = true
        authService.nickname = "UI Test"
        authService.phone = "18800000000"

        dataManager.isSubscriptionActive = true
        dataManager.aiConsent = true

        seedCareerProfileIfNeeded()
        seedJobIntentionIfNeeded()
        seedResumeIfNeeded(using: dataManager)

        if let startTab {
            DispatchQueue.main.async {
                NavigationCoordinator.shared.selectedTab = startTab
            }
        }
    }

    private static func seedCareerProfileIfNeeded() {
        let service = CareerProfileService.shared
        if hasCareerProfileContent(service.profile) {
            return
        }

        var profile = service.profile
        profile.headline = "iOS Product Engineer"
        profile.bio = "5 年 iOS 与求职产品经验，擅长 AI 体验、数据驱动优化与跨团队协作。"
        profile.location = "上海"
        profile.yearsOfExperience = 5
        profile.skills = [
            Skill(name: "Swift", level: 4, category: "language"),
            Skill(name: "SwiftUI", level: 4, category: "framework"),
            Skill(name: "Product Strategy", level: 4, category: "general")
        ]

        var experience = Experience()
        experience.company = "JobPal"
        experience.position = "iOS Engineer"
        experience.startDate = "2023-01"
        experience.endDate = ""
        experience.isCurrent = true
        experience.description = "负责 AI 求职助手、简历体验与核心增长链路。"
        profile.experiences = [experience]

        var project = Project()
        project.name = "AI Resume Assistant"
        project.role = "Owner"
        project.startDate = "2025-10"
        project.endDate = "2026-03"
        project.description = "重构 AI 简历新建/优化流程并打通 PDF 导出。"
        project.techStack = ["SwiftUI", "UIKit", "PDFKit"]
        profile.projects = [project]

        service.profile = profile
        service.saveToLocal()
    }

    private static func hasCareerProfileContent(_ profile: CareerProfile) -> Bool {
        !profile.headline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !profile.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !profile.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            profile.yearsOfExperience > 0 ||
            !profile.skills.isEmpty ||
            !profile.educations.isEmpty ||
            !profile.experiences.isEmpty ||
            !profile.projects.isEmpty
    }

    private static func seedResumeIfNeeded(using dataManager: DataManager) {
        if dataManager.resumes.contains(where: { $0.name == "UI Test Resume" }) {
            return
        }

        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }

        let sampleText = """
        UI Test Resume
        Email: ui-test@jobpal.ai
        Phone: +86 13800000000
        Location: Shanghai
        Summary: Product-minded iOS engineer with 5 years of experience shipping AI features.
        Skills: Swift, SwiftUI, Product Strategy, Analytics
        Experience
        JobPal
        Senior iOS Engineer
        2023-01 - Present
        Built AI resume and job search experiences for job seekers.
        Project Experience
        Resume PDF Export
        Owner
        2025-12 - 2026-03
        Designed a production-ready resume PDF template.
        """

        let fileURL = documentsDirectory.appendingPathComponent("jobpal-ui-test-resume.txt")
        do {
            try sampleText.write(to: fileURL, atomically: true, encoding: .utf8)
            let resume = Resume(
                name: "UI Test Resume",
                lastUpdated: Date(),
                fileType: "TXT",
                fileSize: formattedFileSize(for: sampleText),
                fileURL: fileURL
            )
            dataManager.addResume(resume)
        } catch {
            print("❌ Failed to seed UI test resume: \(error)")
        }
    }

    private static func formattedFileSize(for content: String) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(content.utf8.count))
    }

    private static func seedJobIntentionIfNeeded() {
        let manager = UserProfileManager.shared
        if manager.jobIntention?.hasAnyContent == true {
            return
        }

        let intention = JobIntention(
            jobType: .fullTime,
            workCities: ["上海", "远程"],
            position: "iOS 产品工程师",
            salaryRange: SalaryRange(min: 30, max: 45),
            industries: ["互联网/IT"],
            experience: .senior,
            education: .bachelor
        )
        manager.setJobIntention(intention, syncToServer: false)
    }
}

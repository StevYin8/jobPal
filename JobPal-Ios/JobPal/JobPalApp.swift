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
                .environmentObject(themeManager)
                .environmentObject(cloudKitSyncManager)
                .preferredColorScheme(themeManager.preferredColorScheme)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    // 应用激活时检查 iCloud 状态
                    cloudKitSyncManager.checkiCloudAvailability()
                }
        }
    }
}

// MARK: - Root View (控制登录流程)
struct RootView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared
    
    // 是否需要显示引导页
    @State private var needsOnboarding: Bool
    // 是否需要显示登录页
    @State private var needsLogin: Bool
    // 登录后是否显示加载测试数据的提示
    @State private var showSampleDataPrompt = false
    
    init() {
        let hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        let isLoggedIn = AuthService.shared.isLoggedIn
        
        _needsOnboarding = State(initialValue: !hasCompletedOnboarding)
        _needsLogin = State(initialValue: !isLoggedIn)
    }
    
    var body: some View {
        Group {
            if needsOnboarding {
                // 显示引导页
                OnboardingFlowView(
                    onComplete: {
                        needsOnboarding = false
                        // 引导完成后检查是否需要登录
                        if !authService.isLoggedIn {
                            needsLogin = true
                        }
                    }
                )
                .environmentObject(dataManager)
            } else if needsLogin {
                // 显示登录页（全屏，不可跳过）
                MandatoryLoginView(
                    onLoginSuccess: { isNewUser in
                        needsLogin = false
                        // 如果是新用户（没有数据），显示加载测试数据的提示
                        if isNewUser && dataManager.jobs.isEmpty {
                            showSampleDataPrompt = true
                        }
                    }
                )
                .environmentObject(dataManager)
            } else {
                // 已登录，显示主界面
                MainTabView()
                    .alert("onboarding.sample.data.title".localized, isPresented: $showSampleDataPrompt) {
                        Button("onboarding.load.sample".localized) {
                            dataManager.loadSampleData()
                        }
                        Button("onboarding.start.fresh".localized, role: .cancel) { }
                    } message: {
                        Text("onboarding.sample.data.message".localized)
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userDidLogout)) { _ in
            // 用户登出时，需要重新登录
            needsLogin = true
        }
    }
}

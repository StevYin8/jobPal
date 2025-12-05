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
    
    var body: some Scene {
        WindowGroup {
            MainTabView()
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

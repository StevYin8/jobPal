//
//  JobPalApp.swift
//  JobPal
//
//  Created by 尹少军 on 2025/4/14.
//

import SwiftUI

@main
struct JobPalApp: App {
    @StateObject private var dataManager = DataManager()
    @StateObject private var languageManager = LanguageManager.shared
    @StateObject private var themeManager = ThemeManager.shared
    
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(dataManager)
                .environmentObject(languageManager)
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.preferredColorScheme)
        }
    }
}

//
//  LanguageManager.swift
//  JobPal
//
//  Language management for the app
//

import Foundation
import SwiftUI

class LanguageManager: ObservableObject {
    static let shared = LanguageManager()
    
    // 支持的语言
    enum Language: String, CaseIterable {
        case system = "system"
        case chinese = "zh-Hans"
        case english = "en"
        
        var displayName: String {
            switch self {
            case .system:
                return LanguageManager.shared.localizedString("language.system")
            case .chinese:
                return "中文"
            case .english:
                return "English"
            }
        }
        
        var code: String {
            return self.rawValue
        }
    }
    
    // 当前语言
    @Published var currentLanguage: Language {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: "AppLanguage")
            updateBundle()
        }
    }
    
    // 用于本地化的bundle
    var bundle: Bundle = Bundle.main
    
    // 获取实际使用的语言（处理"跟随系统"的情况）
    var actualLanguage: Language {
        if currentLanguage == .system {
            let systemLanguage = Locale.current.languageCode ?? "en"
            return systemLanguage.hasPrefix("zh") ? .chinese : .english
        }
        return currentLanguage
    }
    
    init() {
        // 从UserDefaults加载保存的语言设置
        if let savedLanguage = UserDefaults.standard.string(forKey: "AppLanguage"),
           let language = Language(rawValue: savedLanguage) {
            self.currentLanguage = language
        } else {
            // 默认使用"跟随系统"
            self.currentLanguage = .system
        }
        updateBundle()
    }
    
    private func updateBundle() {
        // 获取实际要使用的语言
        let languageToUse = actualLanguage
        
        if let path = Bundle.main.path(forResource: languageToUse.rawValue, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            self.bundle = bundle
        } else {
            self.bundle = Bundle.main
        }
        
        // 发送通知以更新所有视图
        NotificationCenter.default.post(name: NSNotification.Name("LanguageChanged"), object: nil)
    }
    
    func localizedString(_ key: String) -> String {
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

// 扩展String，方便使用本地化
extension String {
    var localized: String {
        return LanguageManager.shared.localizedString(self)
    }
    
    func localized(with arguments: CVarArg...) -> String {
        return String(format: LanguageManager.shared.localizedString(self), arguments: arguments)
    }
}


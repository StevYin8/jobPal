//
//  ThemeManager.swift
//  JobPal
//
//  Created on 2025/1/XX.
//

import SwiftUI

enum ColorSchemeOption: String, CaseIterable {
    case system = "system"
    case light = "light"
    case dark = "dark"
    
    var displayName: String {
        switch self {
        case .system:
            return LocalizedStrings.appearanceSystem.localized
        case .light:
            return LocalizedStrings.appearanceLight.localized
        case .dark:
            return LocalizedStrings.appearanceDark.localized
        }
    }
    
    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

class ThemeManager: ObservableObject {
    static let shared = ThemeManager()
    
    @Published var colorSchemeOption: ColorSchemeOption {
        didSet {
            UserDefaults.standard.set(colorSchemeOption.rawValue, forKey: "colorSchemeOption")
        }
    }
    
    private init() {
        if let savedOption = UserDefaults.standard.string(forKey: "colorSchemeOption"),
           let option = ColorSchemeOption(rawValue: savedOption) {
            self.colorSchemeOption = option
        } else {
            self.colorSchemeOption = .system
        }
    }
    
    var preferredColorScheme: ColorScheme? {
        return colorSchemeOption.colorScheme
    }
}


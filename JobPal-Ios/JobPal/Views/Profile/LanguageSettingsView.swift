//
//  LanguageSettingsView.swift
//  JobPal
//
//  Language settings view
//

import SwiftUI

struct LanguageSettingsView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @State private var refreshTrigger = UUID()
    
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                TrackerChildHeader(title: LocalizedStrings.languageSettings.localized, back: { dismiss() }) {}
                ForEach(LanguageManager.Language.allCases, id: \.self) { language in
                    Button(action: {
                        withAnimation {
                            languageManager.currentLanguage = language
                            // 触发视图刷新
                            refreshTrigger = UUID()
                        }
                    }) {
                        TrackerChoiceRow(title: language.displayName, selected: languageManager.currentLanguage == language)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(languageManager.currentLanguage == language ? .isSelected : [])
                    .accessibilityIdentifier("tracker.language.\(language.rawValue)")
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .id(refreshTrigger)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LanguageChanged"))) { _ in
            refreshTrigger = UUID()
        }
    }
}

struct LanguageSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            LanguageSettingsView()
                .environmentObject(LanguageManager.shared)
        }
    }
}


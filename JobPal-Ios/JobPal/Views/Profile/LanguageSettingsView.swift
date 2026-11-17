//
//  LanguageSettingsView.swift
//  JobPal
//
//  Language settings view
//

import SwiftUI

struct LanguageSettingsView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @Environment(\.presentationMode) var presentationMode
    @State private var refreshTrigger = UUID()
    
    var body: some View {
        List {
            Section(header: Text(LocalizedStrings.languageSelectLanguage.localized)) {
                ForEach(LanguageManager.Language.allCases, id: \.self) { language in
                    Button(action: {
                        withAnimation {
                            languageManager.currentLanguage = language
                            // 触发视图刷新
                            refreshTrigger = UUID()
                        }
                    }) {
                        HStack {
                            Text(language.displayName)
                                .foregroundColor(Color.primaryText)
                            
                            Spacer()
                            
                            if languageManager.currentLanguage == language {
                                Image(systemName: "checkmark")
                                    .foregroundColor(Color.primaryAccent)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityAddTraits(languageManager.currentLanguage == language ? .isSelected : [])
                    .accessibilityIdentifier("tracker.language.\(language.rawValue)")
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(LocalizedStrings.languageSettings.localized)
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


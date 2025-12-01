//
//  AppearanceSettingsView.swift
//  JobPal
//
//  Created on 2025/1/XX.
//

import SwiftUI

struct AppearanceSettingsView: View {
    @EnvironmentObject var themeManager: ThemeManager
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            ScrollView {
                VStack(spacing: 16) {
                    // 标题
                    HStack {
                        Text(LocalizedStrings.appearanceSettings.localized)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
                    
                    // 外观模式选择
                    VStack(spacing: 0) {
                        ForEach(ColorSchemeOption.allCases, id: \.self) { option in
                            Button(action: {
                                themeManager.colorSchemeOption = option
                            }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(option.displayName)
                                            .font(.system(size: 16))
                                            .foregroundColor(Color.primaryText)
                                        
                                        if option == .system {
                                            Text("appearance.system.description".localized)
                                                .font(.system(size: 13))
                                                .foregroundColor(Color.secondaryText)
                                        }
                                    }
                                    
                                    Spacer()
                                    
                                    if themeManager.colorSchemeOption == option {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundColor(Color.primaryAccent)
                                    }
                                }
                                .padding(.vertical, 16)
                                .padding(.horizontal, 16)
                                .background(Color.secondaryBackground)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            if option != ColorSchemeOption.allCases.last {
                                Divider()
                                    .background(Color.divider)
                                    .padding(.leading, 16)
                            }
                        }
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    
                    // 说明文字
                    Text("appearance.description".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                .padding(.bottom, 120)
            }
        }
        .navigationBarTitle(LocalizedStrings.appearanceSettings.localized, displayMode: .inline)
        .refreshOnLanguageChange()
    }
}

struct AppearanceSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            AppearanceSettingsView()
                .environmentObject(ThemeManager.shared)
        }
    }
}


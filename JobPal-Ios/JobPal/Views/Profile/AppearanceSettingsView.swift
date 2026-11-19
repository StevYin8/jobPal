import SwiftUI

struct AppearanceSettingsView: View {
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        List {
            Section {
                ForEach(ColorSchemeOption.allCases, id: \.self) { option in
                    Button { themeManager.colorSchemeOption = option } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(option.displayName).foregroundStyle(Color.primaryText)
                                if option == .system {
                                    Text("appearance.system.description".localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                                }
                            }
                            Spacer()
                            if themeManager.colorSchemeOption == option {
                                Image(systemName: "checkmark").foregroundStyle(Color.primaryAccent)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityAddTraits(themeManager.colorSchemeOption == option ? .isSelected : [])
                    .accessibilityIdentifier("tracker.appearance.\(option.rawValue)")
                }
            } footer: { Text("appearance.description".localized) }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.background)
        .navigationTitle(LocalizedStrings.appearanceSettings.localized)
        .navigationBarTitleDisplayMode(.inline)
        .refreshOnLanguageChange()
    }
}

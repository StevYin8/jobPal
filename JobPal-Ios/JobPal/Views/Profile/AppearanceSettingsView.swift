import SwiftUI

struct AppearanceSettingsView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                TrackerChildHeader(title: LocalizedStrings.appearanceSettings.localized, back: { dismiss() }) {}
                ForEach(ColorSchemeOption.allCases, id: \.self) { option in
                    Button { themeManager.colorSchemeOption = option } label: {
                        TrackerChoiceRow(title: option.displayName, selected: themeManager.colorSchemeOption == option)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(themeManager.colorSchemeOption == option ? .isSelected : [])
                    .accessibilityIdentifier("tracker.appearance.\(option.rawValue)")
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .refreshOnLanguageChange()
    }
}

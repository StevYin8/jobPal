import SwiftUI

enum TrackerLayout {
    static let inset: CGFloat = 20

    static var canvas: Color { color("F5F8FD", dark: "111824") }
    static var sheet: Color { canvas }
    static var divider: Color { color("E0E8F4", dark: "35435A") }
    static var panel: Color { color("E5F0FF", dark: "1C3658") }
    static var panelBorder: Color { divider }
    static var control: Color { color("EAF0F9", dark: "233145") }
    static var label: Color { color("4D607B", dark: "B1C3DA") }
    static var blue: Color { color("075AC9", dark: "86BAFF") }
    static var accent: Color { color("075DDB", dark: "166DE0") }
    static var ink: Color { color("101C33", dark: "F3F7FF") }

    static var paper: Color { color("FFFFFF", dark: "1B2739") }

    static func color(_ light: String, dark: String) -> Color {
        Color(UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

struct TrackerHeader<Actions: View>: View {
    let title: String
    var brand: Bool = false
    @ViewBuilder var actions: Actions
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 36.0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if brand {
                HStack(spacing: 8) {
                    TrackerBrandMark(size: 25)
                    Text(verbatim: "JobPal").font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.label)
                }
                .accessibilityHidden(true)
            }
            HStack(alignment: .bottom, spacing: 6) {
                Text(title)
                    .font(.system(size: titleSize, weight: .bold))
                    .tracking(-1.3)
                    .foregroundStyle(TrackerLayout.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("tracker.screen.title")
                    .frame(maxWidth: .infinity, alignment: .leading)
                actions
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 17)
    }
}

struct TrackerChildHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var showsBack = true
    var backIdentifier = "BackButton"
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 3) {
            if showsBack {
                TrackerIconButton(symbol: "chevron.left", title: "common.back".localized, action: back)
                    .accessibilityIdentifier(backIdentifier)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            VStack(spacing: 1) {
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(TrackerLayout.label) }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TrackerLayout.label)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("tracker.screen.title")
            }
            .frame(maxWidth: .infinity)
            trailing
                .frame(minWidth: 44, alignment: .trailing)
        }
        .frame(minHeight: 53)
    }
}

struct TrackerIconButton: View {
    enum Style { case soft, primary, plain }
    let symbol: String
    let title: String
    var style: Style = .soft
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(style == .primary ? Color.white : TrackerLayout.blue)
                .frame(width: 44, height: 44)
                .background(style == .primary ? TrackerLayout.accent : style == .soft ? TrackerLayout.paper : .clear, in: Circle())
                .overlay(Circle().strokeBorder(style == .soft ? TrackerLayout.divider : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct TrackerSectionHeading<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(TrackerLayout.ink)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing.font(.subheadline.weight(.semibold)).tint(TrackerLayout.blue)
        }
        .frame(minHeight: 26)
    }
}

struct TrackerRow: View {
    let title: String
    let symbol: String
    var subtitle: String? = nil
    var value: String? = nil
    var showsChevron = true
    var height: CGFloat = 55
    var showsDivider = true

    var body: some View {
        HStack(spacing: 11) {
            JobSearchRowIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.ink)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.footnote).foregroundStyle(TrackerLayout.label)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value).font(.caption).monospacedDigit().foregroundStyle(TrackerLayout.label)
                    .multilineTextAlignment(.trailing)
            }
            if showsChevron { TrackerChevron() }
        }
        .padding(.vertical, 6)
        .frame(minHeight: height)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if showsDivider { TrackerLayout.divider.frame(height: 1).allowsHitTesting(false) }
        }
    }
}

struct TrackerChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(TrackerLayout.color("657B92", dark: "A9BDD6"))
            .accessibilityHidden(true)
    }
}

struct TrackerFormAction: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(TrackerLayout.accent, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(TrackerPressStyle())
    }
}

struct TrackerSheetHeader: View {
    let title: String
    var cancelIdentifier = ""
    var fill = TrackerLayout.canvas
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.title3.bold()).foregroundStyle(TrackerLayout.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            TrackerIconButton(symbol: "xmark", title: "common.cancel".localized, action: close)
                .accessibilityIdentifier(cancelIdentifier)
        }
        .padding(.horizontal, TrackerLayout.inset)
        .padding(.vertical, 8)
        .background(fill)
    }
}

struct TrackerSheetForm<Fields: View, Footer: View>: View {
    let title: String
    var cancelIdentifier = ""
    let close: () -> Void
    @ViewBuilder var fields: Fields
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            TrackerSheetHeader(title: title, cancelIdentifier: cancelIdentifier, fill: TrackerLayout.sheet, close: close)
                .padding(.top, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { fields }
                    .padding(.horizontal, TrackerLayout.inset)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
                .padding(.horizontal, TrackerLayout.inset)
                .padding(.vertical, 10)
        }
        .background(TrackerLayout.sheet.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }
}

struct TrackerFormField<Control: View>: View {
    let title: String
    @ViewBuilder var control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(TrackerLayout.label)
                .accessibilityHidden(true)
            control.modifier(TrackerFieldStyle())
        }
    }
}

struct TrackerFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(TrackerLayout.color("F8FBFF", dark: "203246"), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(TrackerLayout.divider).allowsHitTesting(false))
    }
}

struct TrackerChoiceRow: View {
    let title: String
    var symbol: String? = nil
    let selected: Bool

    var body: some View {
        HStack(spacing: 9) {
            if let symbol {
                Image(systemName: symbol).foregroundStyle(TrackerLayout.blue)
                    .frame(width: 21).accessibilityHidden(true)
            }
            Text(title).foregroundStyle(TrackerLayout.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if selected {
                Image(systemName: "checkmark").foregroundStyle(TrackerLayout.blue).accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 10)
        .frame(minHeight: 45)
        .background(selected ? TrackerLayout.panel : TrackerLayout.canvas, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(TrackerLayout.divider))
        .contentShape(Rectangle())
    }
}

struct TrackerTabBar: View {
    @ObservedObject var navigation: NavigationCoordinator
    @ObservedObject var mail: MailTrackingManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 0) {
            item(0, "review.tab.jobs", "briefcase", identifier: "house")
            if TrackerFeatureFlags.localMailImport { item(NavigationCoordinator.mailTab, "mail.tab", "envelope", identifier: "tray") }
            item(3, "tracker.design.analytics.tab", "chart.bar")
            item(4, LocalizedStrings.tabProfile, "person.crop.circle", identifier: "person")
        }
        .padding(5)
        .background {
            RoundedRectangle(cornerRadius: 29)
                .fill(reduceTransparency ? AnyShapeStyle(TrackerLayout.paper) : AnyShapeStyle(.regularMaterial))
                .overlay(RoundedRectangle(cornerRadius: 29).fill(TrackerLayout.paper.opacity(reduceTransparency ? 0 : 0.72)))
                .overlay(RoundedRectangle(cornerRadius: 29).strokeBorder(TrackerLayout.divider.opacity(0.7)))
                .shadow(color: Color.black.opacity(0.13), radius: 12, y: 5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 3)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tracker.tabs")
    }

    private func item(_ index: Int, _ label: String, _ symbol: String, identifier: String? = nil) -> some View {
        let selected = navigation.selectedTab == index
        let unread = index == NavigationCoordinator.mailTab && !mail.pendingCandidates.isEmpty
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) { navigation.selectedTab = index }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: selected ? .semibold : .regular))
                    .overlay(alignment: .topTrailing) {
                        if unread {
                            Circle().fill(Color.primaryAccent).frame(width: 6, height: 6)
                                .overlay(Circle().strokeBorder(TrackerLayout.canvas, lineWidth: 1))
                                .offset(x: 3)
                        }
                    }
                Text(label.localized).font(.caption.weight(selected ? .semibold : .medium))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 53)
            .foregroundStyle(selected ? TrackerLayout.blue : TrackerLayout.label)
            .background(selected ? TrackerLayout.panel : .clear, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.localized)
        .accessibilityValue(unread ? String(format: "mail.pending.card.count".localized, mail.pendingCandidates.count) : "")
        .accessibilityIdentifier("tracker.tab.\(identifier ?? symbol)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TrackerRootPage: ViewModifier {
    let showsTabBar: Bool
    @ObservedObject private var navigation = NavigationCoordinator.shared
    @ObservedObject private var mail = MailTrackingManager.shared

    func body(content: Content) -> some View {
        content
            .background(TrackerLayout.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showsTabBar { TrackerTabBar(navigation: navigation, mail: mail) }
            }
            .toolbar(.hidden, for: .navigationBar)
    }
}


struct TrackerPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!isEnabled ? 0.48 : configuration.isPressed ? 0.8 : 1)
    }
}

struct TrackerBrandMark: View {
    let size: CGFloat

    var body: some View {
        Image("JobPalBrand")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.26))
            .accessibilityHidden(true)
    }
}

struct TrackerPaper: ViewModifier {
    var radius: CGFloat = 19

    func body(content: Content) -> some View {
        content
            .background(TrackerLayout.paper, in: RoundedRectangle(cornerRadius: radius))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(TrackerLayout.divider).allowsHitTesting(false))
    }
}

struct TrackerFormIntro: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2.weight(.medium)).foregroundStyle(TrackerLayout.blue)
                .frame(width: 53, height: 53)
                .background(TrackerLayout.panel, in: RoundedRectangle(cornerRadius: 17))
                .accessibilityHidden(true)
            Text(title).font(.title.bold()).foregroundStyle(TrackerLayout.ink).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.subheadline).foregroundStyle(TrackerLayout.label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

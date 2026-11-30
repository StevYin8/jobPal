import SwiftUI
import StoreKit

struct SubscriptionUpgradeView: View {
    @EnvironmentObject private var dataManager: DataManager

    var body: some View {
        Group {
            if let store = dataManager.storeKitManager {
                ProPurchaseView(store: store)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("pro.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct ProUpgradeSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SubscriptionUpgradeView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.done".localized) { dismiss() }
                    }
                }
        }
    }
}

private struct ProPurchaseView: View {
    @ObservedObject var store: StoreKitManager
    @State private var restoring = false
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ProMembershipHero()
                benefits
                purchaseArea
            }
            .frame(maxWidth: 540)
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .task {
            if store.lifetimeProProduct == nil { await store.loadProducts() }
        }
        .alert("pro.title".localized, isPresented: Binding(
            get: { message != nil }, set: { if !$0 { message = nil } }
        )) {
            Button("common.done".localized, role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("pro.features.title".localized)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                benefit("jobs", symbol: "briefcase")
                benefitDivider
                benefit("resumes", symbol: "doc.on.doc")
                benefitDivider
                benefit("workflows", symbol: "point.topleft.down.to.point.bottomright.curvepath")
                benefitDivider
                benefit("analytics", symbol: "chart.bar.xaxis")
            }
            .padding(.horizontal, 14)
            .background(TrackerLayout.paper, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(TrackerLayout.divider))
        }
        .foregroundStyle(TrackerLayout.ink)
    }

    private var benefitDivider: some View {
        Rectangle()
            .fill(TrackerLayout.divider)
            .frame(height: 1)
            .padding(.leading, 46)
            .accessibilityHidden(true)
    }

    private func benefit(_ feature: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            JobSearchRowIcon(symbol: symbol)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            VStack(alignment: .leading, spacing: 3) {
                Text("pro.feature.\(feature)".localized)
                    .font(.subheadline.weight(.semibold))
                Text("pro.feature.\(feature).detail".localized)
                    .font(.footnote)
                    .foregroundStyle(TrackerLayout.label)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 11)
    }

    private var purchaseArea: some View {
        VStack(spacing: 6) {
            purchaseControl

            if !store.hasAnyProSubscription {
                Text("pro.purchase.lifetime".localized)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(TrackerLayout.label)
            }

            if store.hasMonthlyPro || store.hasQuarterlyPro || store.hasYearlyPro,
               let url = store.getSubscriptionManagementURL() {
                Link("pro.manage.subscription".localized, destination: url)
                    .frame(minHeight: 44)
            }

            Button {
                restoring = true
                Task {
                    let restored = await store.restorePurchases()
                    message = restored
                        ? (store.hasAnyProSubscription ? "pro.restore.success".localized : "pro.restore.empty".localized)
                        : "pro.restore.failed".localized
                    restoring = false
                }
            } label: {
                HStack(spacing: 8) {
                    if restoring { ProgressView().accessibilityHidden(true) }
                    Text("pro.restore".localized)
                }
                .frame(minHeight: 44)
            }
            .disabled(restoring || store.isPurchasing)
            .accessibilityIdentifier("tracker.pro.restore")

            Text("pro.purchase.description".localized)
                .font(.caption)
                .foregroundStyle(TrackerLayout.label)
        }
        .font(.subheadline.weight(.semibold))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .tint(TrackerLayout.blue)
    }

    @ViewBuilder private var purchaseControl: some View {
        if store.hasLifetimePro {
            entitlementStatus("pro.active", symbol: "checkmark.seal.fill")
                .accessibilityIdentifier("tracker.pro.active")
        } else if store.hasAnyProSubscription {
            entitlementStatus("pro.legacy.active", symbol: "checkmark.seal")
        } else if store.isLoading || !store.hasLoadedEntitlements {
            ProgressView("pro.loading".localized)
                .frame(minHeight: 54)
        } else if let product = store.lifetimeProProduct {
            Button {
                Task {
                    if !(await store.purchase(product)), let detail = store.errorMessage {
                        message = detail == "pro.purchase.pending".localized ? detail : "pro.purchase.failed".localized
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    if store.isPurchasing {
                        ProgressView()
                            .tint(.white)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: "sparkle")
                            .accessibilityHidden(true)
                    }
                    Text(String(format: "pro.purchase.button".localized, product.displayPrice))
                        .monospacedDigit()
                }
            }
            .buttonStyle(ProPurchaseButtonStyle())
            .disabled(store.isPurchasing || restoring)
            .accessibilityIdentifier("tracker.pro.buy")
        } else {
            Text("pro.unavailable".localized).foregroundStyle(TrackerLayout.label)
            Button {
                Task { await store.loadProducts() }
            } label: {
                Text("pro.retry".localized).frame(minHeight: 44)
            }
            .disabled(restoring)
        }
    }

    private func entitlementStatus(_ key: String, symbol: String) -> some View {
        Label(key.localized, systemImage: symbol)
            .font(.headline)
            .foregroundStyle(TrackerLayout.blue)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(TrackerLayout.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ProPurchaseButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                RoundedRectangle(cornerRadius: 16).fill(
                    LinearGradient(colors: [Color(hex: "0864DE"), Color(hex: "163BA4")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            }
            .opacity(isEnabled && !configuration.isPressed ? 1 : 0.62)
    }
}

private struct ProMembershipHero: View {
    private let gold = Color(hex: "FFE3A8")

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("pro.title".localized)
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)
            Text("pro.hero.subtitle".localized)
                .font(.subheadline)
                .foregroundStyle(Color(hex: "D6E6FF"))
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
        .padding(.top, 112)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [Color(hex: "091631"), Color(hex: "122D65"), Color(hex: "2058B4")],
                               startPoint: .bottomLeading, endPoint: .topTrailing)
                RadialGradient(colors: [Color(hex: "65A4FF").opacity(0.46), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 200)
                ornament
            }
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(.white.opacity(0.16))
                .allowsHitTesting(false)
        }
    }

    private var ornament: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(0..<4) { index in
                Ellipse()
                    .strokeBorder(gold.opacity(index == 0 ? 0.48 : 0.19), lineWidth: 0.75)
                    .frame(width: 176 + CGFloat(index) * 29, height: 52 + CGFloat(index) * 25)
                    .rotationEffect(.degrees(-26))
                    .frame(width: 242, height: 150)
                    .offset(x: 24, y: -12)
            }

            memberCard
                .rotationEffect(.degrees(-12))
                .padding(.top, 22)
                .padding(.trailing, 33)

            Image(systemName: "sparkle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(gold)
                .position(x: 76, y: 38)
            Image(systemName: "sparkle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(gold.opacity(0.8))
                .position(x: 223, y: 103)
        }
        .frame(width: 252, height: 150)
    }

    private var memberCard: some View {
        let card = RoundedRectangle(cornerRadius: 12)
        return ZStack(alignment: .bottomTrailing) {
            card.fill(
                LinearGradient(colors: [Color(hex: "C5DAFF"), Color(hex: "427AD4"), Color(hex: "122957")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Circle()
                .strokeBorder(gold.opacity(0.5), lineWidth: 1)
                .frame(width: 72)
                .offset(x: 21, y: 30)
            Circle()
                .strokeBorder(gold.opacity(0.25), lineWidth: 1)
                .frame(width: 97)
                .offset(x: 33, y: 42)
            Image(systemName: "briefcase.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(gold)
                .shadow(color: Color(hex: "102451").opacity(0.5), radius: 3, y: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 134, height: 78)
        .clipShape(card)
        .overlay {
            card.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.9), gold.opacity(0.58), .white.opacity(0.15)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .shadow(color: Color(hex: "050F27").opacity(0.56), radius: 9, x: 1, y: 7)
    }
}

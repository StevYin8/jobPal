import SwiftUI
import StoreKit

struct SubscriptionUpgradeView: View {
    @EnvironmentObject private var dataManager: DataManager
    var body: some View {
        Group {
            if let store = dataManager.storeKitManager { MembershipPurchaseView(store: store) }
            else { ProgressView("billing.loading".localized) }
        }
    }
}

private struct MembershipPurchaseView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: StoreKitManager
    @State private var selectedID = StoreKitManager.monthlyProProductID
    @State private var working = false
    @State private var message: String?
    @State private var showingRedeem = false
    @State private var code = ""
    @State private var redeemError: String?
    @State private var failedLink: URL?
    @State private var membershipName: String?
    @State private var expiration: Date?
    private var plans: [(String, String)] { [
        (StoreKitManager.monthlyProProductID, "subscription.monthly"),
        (StoreKitManager.quarterlyProProductID, "subscription.quarterly"),
        (StoreKitManager.yearlyProProductID, "subscription.yearly"),
        (StoreKitManager.lifetimeProProductID, "subscription.lifetime")
    ] }
    private var selected: Product? { store.products.first { $0.id == selectedID } }
    private var busy: Bool { working || store.isPurchasing || store.isLoading }
    private var hasLifetime: Bool {
        store.hasLifetimePro || (AuthService.shared.isPro && ["lifetime", "lifetime_pro"].contains(AuthService.shared.proType ?? ""))
    }

    var body: some View {
        Form {
            Section {
                Text((dataManager.isSubscriptionActive ? "subscription.pro.title" : "subscription.upgrade.title").localized).font(.title2.bold())
                Text("billing.features".localized).foregroundStyle(Color.secondaryText)
                Text(String(format: "billing.free.limits".localized, MembershipPolicy.freeActiveJobLimit,
                            MembershipPolicy.freeInterviewLimitPerJob, MembershipPolicy.freeResumeLimit)).font(.subheadline)
                if dataManager.isSubscriptionActive { Text("billing.membership.active".localized).foregroundStyle(Color.primaryAccent) }
                if let membershipName { Text(membershipName).font(.headline) }
                if let expiration {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("billing.expiration".localized).font(.caption).foregroundStyle(Color.secondaryText)
                        Text(expiration.formatted(date: .abbreviated, time: .shortened)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if hasLifetime { Text("billing.lifetime.active".localized).foregroundStyle(Color.secondaryText) }
            }
            Section("subscription.select.plan".localized) {
                if store.isLoading { ProgressView("billing.loading".localized).accessibilityIdentifier("tracker.billing.loading") }
                ForEach(plans, id: \.0) { id, title in
                    let product = store.products.first { $0.id == id }
                    Button { selectedID = id } label: {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(product?.displayName ?? title.localized).font(.headline)
                                Text(product?.displayPrice ?? "billing.product.unavailable".localized)
                                    .font(.title3.bold()).foregroundStyle(Color.primaryAccent)
                                    .accessibilityIdentifier("tracker.billing.price." + id)
                                if let product { Text(period(product)).font(.subheadline).foregroundStyle(Color.secondaryText) }
                            }
                            Spacer(minLength: 0)
                            if selectedID == id { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(busy || product == nil)
                    .accessibilityAddTraits(selectedID == id ? .isSelected : [])
                    .accessibilityIdentifier("tracker.billing.plan." + id)
                }
                if let error = store.productLoadError { Text(error).foregroundStyle(Color.secondaryText) }
                if plans.contains(where: { id, _ in !store.products.contains { $0.id == id } }) {
                    Button("billing.retry".localized) { Task { await store.loadProducts() } }
                        .disabled(busy).accessibilityIdentifier("tracker.billing.retry")
                }
                Button("subscription.upgrade.now".localized) { purchase() }
                    .disabled(busy || hasLifetime || selected == nil || store.purchasedProductIDs.contains(selectedID))
                    .accessibilityIdentifier("tracker.billing.purchase")
                Text("billing.purchase.explanation".localized).font(.footnote).foregroundStyle(Color.secondaryText)
            }
            Section {
                Button("subscription.restore.purchase".localized) { restore() }.disabled(busy).accessibilityIdentifier("tracker.billing.restore")
                Button("billing.manage".localized) { manageSubscriptions() }.disabled(busy).accessibilityIdentifier("tracker.billing.manage")
                Button("subscription.redeem.entry".localized) {
                    if AuthService.shared.isLoggedIn { code = ""; redeemError = nil; showingRedeem = true }
                    else { message = "billing.redeem.account".localized }
                }.disabled(busy)
                if working { ProgressView("subscription.processing".localized) }
            }
            Section {
                legal("subscription.renewal.agreement", path: "subscription")
                legal("subscription.user.agreement", path: "terms")
                legal("subscription.privacy.policy", path: "privacy")
            }
        }
        .scrollContentBackground(.hidden).background(Color.background)
        .safeAreaInset(edge: .top) {
            HStack { Spacer(); Button("common.done".localized) { dismiss() }
                .frame(minWidth: 44, minHeight: 44).disabled(working || store.isPurchasing)
                .accessibilityIdentifier("tracker.billing.close") }.padding(.horizontal).background(Color.background)
        }
        .interactiveDismissDisabled(working || store.isPurchasing)
        .task { if store.products.isEmpty && !store.isLoading { await store.loadProducts() } }
        .onReceive(store.$purchasedProductIDs) { _ in Task { await refreshMembership() } }
        .onReceive(AuthService.shared.$isPro) { _ in Task { await refreshMembership() } }
        .alert("subscription.nav.title.upgrade".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("common.ok".localized) { message = nil }
        } message: { Text(message ?? "") }
        .alert("about.link.failed.title".localized, isPresented: Binding(get: { failedLink != nil }, set: { if !$0 { failedLink = nil } }), presenting: failedLink) { link in
            Button("about.link.copy".localized) { UIPasteboard.general.url = link }
            Button("common.cancel".localized, role: .cancel) { }
        } message: { _ in Text("about.link.failed.message".localized) }
        .sheet(isPresented: $showingRedeem) {
            NavigationStack {
                Form {
                    TextField("subscription.redeem.entry".localized, text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("subscription.redeem.confirm".localized) { redeem() }
                        .disabled(working || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if working { ProgressView() }
                }
                .navigationTitle("subscription.redeem.nav.title".localized)
                .toolbar { ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) { showingRedeem = false }.disabled(working)
                } }
                .interactiveDismissDisabled(working)
                .alert("common.error".localized, isPresented: Binding(get: { redeemError != nil }, set: { if !$0 { redeemError = nil } })) {
                    Button("common.ok".localized) { redeemError = nil }
                } message: { Text(redeemError ?? "") }
            }
        }
    }

    private func period(_ product: Product) -> String {
        guard let value = product.subscription?.subscriptionPeriod else { return "subscription.one.time".localized }
        let key: String
        switch value.unit {
        case .day: key = "billing.period.days"
        case .week: key = "billing.period.weeks"
        case .month: key = "billing.period.months"
        case .year: key = "billing.period.years"
        @unknown default: return "billing.period.store".localized
        }
        return String(format: key.localized, value.value)
    }
    private func purchase() {
        guard !busy, !hasLifetime, let product = selected else { return }
        working = true; store.clearPurchaseOutcome()
        Task { @MainActor in
            defer { working = false }
            let success = await store.purchase(product)
            if success { message = "billing.purchase.confirmed".localized }
            else if store.purchaseOutcome == .pending { message = "billing.purchase.pending".localized }
            else if store.purchaseOutcome != .cancelled { message = store.errorMessage ?? "subscription.purchase.failed.title".localized }
        }
    }
    @MainActor
    private func refreshMembership() async {
        let type = await store.getCurrentSubscriptionType() ?? (AuthService.shared.isPro ? AuthService.shared.proType : nil)
        let names = ["monthly": "subscription.monthly", "monthly_pro": "subscription.monthly",
                     "quarterly": "subscription.quarterly", "quarterly_pro": "subscription.quarterly",
                     "yearly": "subscription.yearly", "yearly_pro": "subscription.yearly",
                     "lifetime": "subscription.lifetime", "lifetime_pro": "subscription.lifetime"]
        membershipName = type.flatMap { names[$0]?.localized }
        expiration = await store.getSubscriptionExpirationDate() ?? (AuthService.shared.isPro ? AuthService.shared.proExpireAt : nil)
    }
    private func restore() {
        guard !busy else { return }
        working = true
        Task { @MainActor in
            defer { working = false }
            if await store.restorePurchases() { message = (store.hasAnyProSubscription ? "billing.restore.active" : "subscription.restore.no.purchases").localized }
            else { message = store.errorMessage ?? "subscription.restore.failed".localized }
        }
    }
    private func manageSubscriptions() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
            message = "billing.manage.unavailable".localized; return
        }
        working = true
        Task { @MainActor in
            defer { working = false }
            do { try await AppStore.showManageSubscriptions(in: scene) }
            catch { message = error.localizedDescription }
        }
    }
    private func redeem() {
        guard !working else { return }
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                let result = try await AuthService.shared.redeemCode(code)
                await store.forceRefreshSubscriptionStatus()
                dataManager.isSubscriptionActive = result.is_pro || store.hasAnyProSubscription
                showingRedeem = false; message = result.message
            } catch { redeemError = error.localizedDescription }
        }
    }
    private func legal(_ title: String, path: String) -> some View {
        Button(title.localized) {
            let url = URL(string: "https://stevyin.com/jobpal/" + path)!
            UIApplication.shared.open(url) { opened in if !opened { failedLink = url } }
        }
    }
}

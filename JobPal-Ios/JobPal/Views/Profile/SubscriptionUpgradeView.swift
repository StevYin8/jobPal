import SwiftUI
import StoreKit

struct SubscriptionUpgradeView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @State private var selectedPlan: SubscriptionPlan = .monthly
    @State private var showingPurchaseAlert = false
    @State private var showingCancelAlert = false
    @State private var showingRestoreAlert = false
    @State private var showingRealCancelAlert = false
    @State private var restoreMessage = ""
    @State private var isRestoringPurchases = false
    @State private var isCancellingSubscription = false
    @State private var isSwitchingSubscription = false
    @State private var purchaseAlertTitle = ""
    @State private var purchaseAlertMessage = ""
    @State private var showingRedeemSheet = false
    @State private var redeemCodeInput = ""
    @State private var isRedeemingCode = false
    
    // 当前订阅信息
    @State private var currentSubscriptionType: String? = nil
    @State private var subscriptionExpirationDate: Date? = nil
    @State private var currentMembershipSource: String = "storekit"
    
    enum SubscriptionPlan: String, CaseIterable {
        case monthly
        case quarterly
        case yearly
        case lifetime
        
        var displayName: String {
            switch self {
            case .monthly:
                return "subscription.monthly".localized
            case .quarterly:
                return "subscription.quarterly".localized
            case .yearly:
                return "subscription.yearly".localized
            case .lifetime:
                return "subscription.lifetime".localized
            }
        }
        
        var price: String {
            switch self {
            case .monthly:
                return "¥28"
            case .quarterly:
                return "¥48"
            case .yearly:
                return "¥128"
            case .lifetime:
                return "¥398"
            }
        }
        
        var originalPrice: String? {
            switch self {
            case .monthly:
                return nil
            case .quarterly:
                return "¥84"
            case .yearly:
                return "¥336"
            case .lifetime:
                return "¥598"
            }
        }
        
        var discount: String? {
            switch self {
            case .monthly:
                return nil
            case .quarterly:
                return "subscription.save".localized(with: "36")
            case .yearly:
                return "subscription.save".localized(with: "208")
            case .lifetime:
                return "subscription.limited.offer".localized
            }
        }
        
        var period: String {
            switch self {
            case .monthly:
                return "subscription.per.month".localized
            case .quarterly:
                return "subscription.per.3months".localized
            case .yearly:
                return "subscription.per.year".localized
            case .lifetime:
                return "subscription.one.time".localized
            }
        }
        
        var productID: String {
            switch self {
            case .monthly:
                return "com.jobpal.monthly.pro"
            case .quarterly:
                return "com.jobpal.quarterly.pro"
            case .yearly:
                return "com.jobpal.yearly.pro"
            case .lifetime:
                return "com.jobpal.lifetime.pro"
            }
        }
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 顶部标题区域
                VStack(spacing: 12) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 50))
                        .foregroundColor(Color(hex: "FFD700"))
                    
                    if dataManager.isSubscriptionActive {
                        Text("subscription.pro.title".localized)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("subscription.pro.thank.you".localized)
                            .font(.system(size: 16))
                            .foregroundColor(Color.secondaryText)
                    } else {
                        Text("subscription.upgrade.title".localized)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("subscription.upgrade.subtitle".localized)
                            .font(.system(size: 16))
                            .foregroundColor(Color.secondaryText)
                    }
                }
                .padding(.top, 20)
                
                // 当前订阅状态（如果已订阅）
                if dataManager.isSubscriptionActive {
                    currentSubscriptionSection
                    // 新增：切换后但未生效的订阅提示
                    if let currentType = currentSubscriptionType,
                       currentType == "monthly_pro",
                       selectedPlan == .quarterly {
                        Text("subscription.quarterly.note".localized)
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 20)
                    }
                }
                
                // 功能对比
                VStack(spacing: 0) {
                    Text("subscription.comparison".localized)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                    
                    VStack(spacing: 0) {
                        FeatureComparisonRow(
                            feature: "subscription.feature".localized,
                            freeValue: "subscription.free".localized,
                            proValue: "subscription.pro".localized,
                            isHighlighted: true
                        )
                        FeatureComparisonRow(
                            feature: "subscription.job.records".localized,
                            freeValue: "subscription.job.limit".localized,
                            proValue: "subscription.job.unlimited".localized,
                        )
                        
                        FeatureComparisonRow(
                            feature: "subscription.interview.records".localized,
                            freeValue: "subscription.interview.limit".localized,
                            proValue: "subscription.interview.unlimited".localized
                        )
                        
                        FeatureComparisonRow(
                            feature: "subscription.resume.management".localized,
                            freeValue: "subscription.resume.limit".localized,
                            proValue: "subscription.resume.unlimited".localized
                        )

                        FeatureComparisonRow(
                            feature: "subscription.database.sync".localized,
                            freeValue: "subscription.database.sync.free".localized,
                            proValue: "subscription.database.sync.pro".localized
                        )
                        
                        FeatureComparisonRow(
                            feature: "subscription.data.export".localized,
                            freeValue: "subscription.data.export.not.supported".localized,
                            proValue: "subscription.data.export.supported".localized
                        )
                        
                        FeatureComparisonRow(
                            feature: "subscription.ai.assistant".localized,
                            freeValue: "subscription.ai.limit".localized,
                            proValue: "subscription.ai.unlimited".localized,
                            isAIFeature: true
                        )
                        
                        FeatureComparisonRow(
                            feature: "subscription.ai.parsing".localized,
                            freeValue: "subscription.ai.parsing.not.supported".localized,
                            proValue: "subscription.ai.parsing.supported".localized,
                            isLast: true,
                            isAIFeature: true
                        )
                        
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                }
                
                // 订阅计划选择（只有已激活的终身会员才隐藏此部分）
                if !(dataManager.isSubscriptionActive && currentSubscriptionType == "lifetime_pro") {
                    VStack(spacing: 12) {
                        Text("subscription.select.plan".localized)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        
                        VStack(spacing: 12) {
                            ForEach(SubscriptionPlan.allCases, id: \.self) { plan in
                                SubscriptionPlanRow(
                                    plan: plan,
                                    isSelected: selectedPlan == plan,
                                    onSelect: {
                                        selectedPlan = plan
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                
                // 升级/管理按钮
                if dataManager.isSubscriptionActive {
                    VStack(spacing: 16) {
                        subscriptionManagementSection
                        
                        // 四个小按钮（已订阅用户也显示）
                        footerButtonsSection
                    }
                    .padding(.bottom, 30)
                } else {
                    VStack(spacing: 16) {
                        Button(action: {
                            purchaseSelectedPlan()
                        }) {
                            HStack {
                                if dataManager.storeKitManager.isPurchasing {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .foregroundColor(.white)
                                } else {
                            Text("subscription.upgrade.now".localized)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                }
                            }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color(hex: "007AFF"))
                                .cornerRadius(12)
                        }
                        .disabled(dataManager.storeKitManager.isPurchasing)
                        .padding(.horizontal, 20)
                        
                        // 四个小按钮
                        footerButtonsSection
                    }
                    .padding(.bottom, 30)
                }
            }
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(dataManager.isSubscriptionActive ? "subscription.nav.title.active".localized : "subscription.nav.title.upgrade".localized)
        .onAppear {
            loadCurrentSubscriptionInfo()
        }
        .alert(purchaseAlertTitle, isPresented: $showingPurchaseAlert) {
            Button("common.ok".localized) { }
        } message: {
            Text(purchaseAlertMessage)
        }
        .alert("subscription.cancel.title".localized, isPresented: $showingCancelAlert) {
            Button("subscription.cancel.confirm".localized, role: .destructive) {
                dataManager.deactivateSubscription()
            }
            Button("subscription.cancel.keep".localized, role: .cancel) { }
        } message: {
            Text("subscription.cancel.message".localized)
        }
        .alert("subscription.restore.title".localized, isPresented: $showingRestoreAlert) {
            Button("common.ok".localized) { }
        } message: {
            Text(restoreMessage)
        }
        .alert("subscription.real.cancel.title".localized, isPresented: $showingRealCancelAlert) {
            Button("subscription.real.cancel.confirm".localized, role: .destructive) {
                realCancelSubscription()
            }
            Button("common.cancel".localized, role: .cancel) { }
        } message: {
            Text("subscription.real.cancel.message".localized)
        }
        .sheet(isPresented: $showingRedeemSheet) {
            redeemCodeSheet
        }
    }
    
    // 当前订阅状态区域
    private var currentSubscriptionSection: some View {
        VStack(spacing: 16) {
            Text("subscription.current.status".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(Color(hex: "34C759"))
                    
                                         VStack(alignment: .leading, spacing: 4) {
                        Text("\("subscription.pro.title".localized) - \(membershipDisplayName)")
                             .font(.system(size: 16, weight: .semibold))
                             .foregroundColor(Color.primaryText)
                         
                        if let expirationDate = subscriptionExpirationDate, currentSubscriptionType != "lifetime_pro" {
                            Text("subscription.valid.until".localized(with: formatDate(expirationDate)))
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        } else {
                            Text("subscription.permanent".localized)
                             .font(.system(size: 14))
                             .foregroundColor(Color.secondaryText)
                        }
                        
                        Text(currentMembershipSource == "redeem" ? "subscription.source.redeem".localized : "subscription.source.storekit".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                     }
                     
                     Spacer()
                    
                    // 刷新按钮
                    Button(action: {
                        Task {
                            await refreshSubscriptionStatus()
                        }
                    }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16))
                            .foregroundColor(Color(hex: "007AFF"))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
            }
            .padding(.horizontal, 20)
        }
    }
    
    // 订阅管理区域
    private var subscriptionManagementSection: some View {
        VStack(spacing: 16) {
            Text("subscription.management".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            
            VStack(spacing: 12) {
                // 切换订阅计划或显示已开通状态
                Button(action: {
                    if !isCurrentPlan(selectedPlan) && !isUpgradeBlocked(to: selectedPlan) && !isSwitchingSubscription {
                        // 直接调用StoreKit接口进行订阅切换
                        performSubscriptionSwitch()
                    }
                }) {
                    HStack {
                        if isSwitchingSubscription {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: getButtonTextColor()))
                                .scaleEffect(0.8)
                        }
                        Text(isSwitchingSubscription ? "subscription.processing".localized : getSubscriptionButtonText())
                        .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(getButtonTextColor())
                    }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                    .background(isSwitchingSubscription ? Color.gray.opacity(0.6) : getButtonBackgroundColor())
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                            .stroke(getButtonBorderColor(), lineWidth: 1)
                        )
                        .cornerRadius(12)
                }
                .disabled(isButtonDisabled(for: selectedPlan) || isSwitchingSubscription)
                .padding(.horizontal, 20)
                
                // 移除：取消订阅按钮组（三个退款相关按钮已删除）
            }
            .padding(.horizontal, 20)
        }
    }
    
    // 生成订阅按钮文字
    private func getSubscriptionButtonText() -> String {
        if isCurrentPlan(selectedPlan) {
            return "subscription.activated".localized
        } else if isUpgradeBlocked(to: selectedPlan) {
            return "subscription.lifetime.success".localized
        } else {
            // 检查是否有当前订阅来决定显示文字
            if dataManager.isSubscriptionActive {
            return "subscription.switch.to".localized(with: selectedPlan.displayName)
            } else {
                return "subscription.purchase".localized(with: selectedPlan.displayName)
            }
        }
    }
    
    // 检查是否阻止升级（终身会员不能降级到月度/季度）
    private func isUpgradeBlocked(to plan: SubscriptionPlan) -> Bool {
        guard let currentType = currentSubscriptionType else { return false }
        
        // 如果当前是终身会员，不允许切换到月度或季度
        if currentType == "lifetime_pro" && (plan == .monthly || plan == .quarterly || plan == .yearly) {
            return true
        }
        
        return false
    }
    
    // 检查按钮是否应该被禁用
    private func isButtonDisabled(for plan: SubscriptionPlan) -> Bool {
        return isCurrentPlan(plan) || isUpgradeBlocked(to: plan)
    }
    
    // 获取按钮文字颜色
    private func getButtonTextColor() -> Color {
        if isCurrentPlan(selectedPlan) {
            return Color(hex: "34C759") // 绿色 - 已开通
        } else if isUpgradeBlocked(to: selectedPlan) {
            return Color.gray // 灰色 - 被阻止
        } else {
            return Color(hex: "007AFF") // 蓝色 - 可升级
        }
    }
    
    // 获取按钮背景颜色
    private func getButtonBackgroundColor() -> Color {
        if isCurrentPlan(selectedPlan) {
            return Color(hex: "34C759").opacity(0.1) // 绿色背景
        } else if isUpgradeBlocked(to: selectedPlan) {
            return Color.gray.opacity(0.1) // 灰色背景
        } else {
            return Color(hex: "007AFF").opacity(0.1) // 蓝色背景
        }
    }
    
    // 获取按钮边框颜色
    private func getButtonBorderColor() -> Color {
        if isCurrentPlan(selectedPlan) {
            return Color(hex: "34C759") // 绿色边框
        } else if isUpgradeBlocked(to: selectedPlan) {
            return Color.gray // 灰色边框
        } else {
            return Color(hex: "007AFF") // 蓝色边框
        }
    }
    
    // 底部四个小按钮区域
    private var footerButtonsSection: some View {
        HStack(spacing: 0) {
            FooterButton(title: "subscription.renewal.agreement".localized) {
                openURL("https://stevyin.com/jobpal/subscription")
            }
            
            Text("|")
                .foregroundColor(Color.gray.opacity(0.5))
                .font(.system(size: 12))
            
            FooterButton(title: "subscription.user.agreement".localized) {
                openURL("https://stevyin.com/jobpal/terms")
            }
            
            Text("|")
                .foregroundColor(Color.gray.opacity(0.5))
                .font(.system(size: 12))
            
            FooterButton(title: "subscription.privacy.policy".localized) {
                openURL("https://stevyin.com/jobpal/privacy")
            }
            
            Text("|")
                .foregroundColor(Color.gray.opacity(0.5))
                .font(.system(size: 12))
            
            FooterButton(title: "subscription.redeem.entry".localized) {
                redeemCodeInput = ""
                showingRedeemSheet = true
            }
            
            Text("|")
                .foregroundColor(Color.gray.opacity(0.5))
                .font(.system(size: 12))
            
            FooterButton(title: "subscription.restore.purchase".localized) {
                restorePurchases()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }
    
    // 打开外部链接
    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
    
    // 恢复购买功能
    private func restorePurchases() {
        isRestoringPurchases = true
        
        Task {
            let success = await dataManager.storeKitManager.restorePurchases()
            
            await MainActor.run {
            isRestoringPurchases = false
            
                if success {
                    if dataManager.storeKitManager.hasLifetimePro {
                        restoreMessage = "subscription.restore.success.lifetime".localized
                    } else {
                        restoreMessage = "subscription.restore.no.purchases".localized
                    }
                } else {
                    restoreMessage = dataManager.storeKitManager.errorMessage ?? "subscription.restore.failed".localized
                }
                
                showingRestoreAlert = true
            }
        }
    }
    
    // 购买或切换选中的计划
    private func purchaseSelectedPlan() {
        Task {
            let success: Bool
            let isSubscriptionSwitch = await dataManager.storeKitManager.hasActiveSubscription()
            
            if isSubscriptionSwitch {
                // 如果用户已有订阅，使用切换方法
                switch selectedPlan {
                case .monthly:
                    success = await dataManager.storeKitManager.switchToMonthlyPro()
                case .quarterly:
                    success = await dataManager.storeKitManager.switchToQuarterlyPro()
                case .yearly:
                    success = await dataManager.storeKitManager.switchToYearlyPro()
                case .lifetime:
                    success = await dataManager.storeKitManager.upgradeToLifetimePro()
                }
            } else {
                // 如果是首次购买，使用普通购买方法
                switch selectedPlan {
                case .monthly:
                    success = await dataManager.storeKitManager.purchaseMonthlyPro()
                case .quarterly:
                    success = await dataManager.storeKitManager.purchaseQuarterlyPro()
                case .yearly:
                    success = await dataManager.storeKitManager.purchaseYearlyPro()
                case .lifetime:
                    success = await dataManager.storeKitManager.purchaseLifetimePro()
                }
            }
            
            await MainActor.run {
                if success {
                    if isSubscriptionSwitch {
                        purchaseAlertTitle = "subscription.switch.success.title".localized
                        purchaseAlertMessage = "subscription.switch.success.message".localized(with: selectedPlan.displayName)
                    } else {
                        purchaseAlertTitle = "subscription.purchase.success.title".localized
                        purchaseAlertMessage = "subscription.purchase.success.message".localized
                    }
                    
                    // 购买成功后重新加载订阅信息
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        loadCurrentSubscriptionInfo()
                    }
                } else {
                    purchaseAlertTitle = isSubscriptionSwitch ? "subscription.switch.failed.title".localized : "subscription.purchase.failed.title".localized
                    purchaseAlertMessage = dataManager.storeKitManager.errorMessage ?? "subscription.switch.failed.message".localized
                }
                showingPurchaseAlert = true
            }
        }
    }
    
    // 购买终身Pro版（保留兼容性）
    private func purchaseLifetimePro() {
        selectedPlan = .lifetime
        purchaseSelectedPlan()
    }
}

// 底部小按钮组件
struct FooterButton: View {
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.gray)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct FeatureComparisonRow: View {
    let feature: String
    let freeValue: String
    let proValue: String
    var isHighlighted: Bool = false
    var isLast: Bool = false
    var isAIFeature: Bool = false
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 4) {
                    Text(feature)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    if isAIFeature {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(hex: "667EEA"), Color(hex: "764BA2")]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                HStack(spacing: 20) {
                    Text(freeValue)
                        .font(.system(size: 14))
                        .foregroundColor(Color.primaryText)
                        .frame(width: 80)
                    
                    Text(proValue)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Color(hex: "007AFF"))
                        .frame(width: 80)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 20)
            .background(isHighlighted ? Color(hex: "007AFF").opacity(0.05) : Color.clear)
            
            if !isLast {
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                    .padding(.horizontal, 20)
            }
        }
    }
}

struct SubscriptionPlanRow: View {
    let plan: SubscriptionUpgradeView.SubscriptionPlan
    let isSelected: Bool
    let onSelect: () -> Void
    @EnvironmentObject var dataManager: DataManager
    
    var body: some View {
        Button(action: onSelect) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(plan.displayName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    
                    HStack(spacing: 8) {
                        // 显示StoreKit的真实价格或fallback价格
                        Text(displayPrice)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: "007AFF"))
                        
                        // 显示订阅周期
                        Text(plan.period)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                        
                        if let originalPrice = plan.originalPrice {
                            Text(originalPrice)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .strikethrough()
                        }
                        
                        if let discount = plan.discount {
                            Text(discount)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color(hex: "FF3B30"))
                                .cornerRadius(4)
                        }
                    }
                }
                
                Spacer()
                
                ZStack {
                    Circle()
                        .stroke(isSelected ? Color(hex: "007AFF") : Color.gray.opacity(0.3), lineWidth: 2)
                        .frame(width: 24, height: 24)
                    
                    if isSelected {
                        Circle()
                            .fill(Color(hex: "007AFF"))
                            .frame(width: 14, height: 14)
                    }
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color(hex: "007AFF") : Color.clear, lineWidth: 2)
            )
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var displayPrice: String {
        // 尝试从StoreKit获取真实价格
        let product: Product?
        switch plan {
        case .monthly:
            product = dataManager.storeKitManager.monthlyProProduct
        case .quarterly:
            product = dataManager.storeKitManager.quarterlyProProduct
        case .yearly:
            product = dataManager.storeKitManager.yearlyProProduct
        case .lifetime:
            product = dataManager.storeKitManager.lifetimeProProduct
        }
        
        if let storeKitProduct = product {
            return storeKitProduct.displayPrice
        }
        // 否则使用默认价格
        return plan.price
    }
}

// MARK: - Helper Methods
extension SubscriptionUpgradeView {
    /// 格式化日期显示
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        // 使用当前语言环境
        formatter.locale = Locale.current
        // 根据语言环境设置日期格式
        if Locale.current.languageCode == "zh" {
            formatter.dateFormat = "yyyy年M月d日"
        } else {
            formatter.dateFormat = "MMM d, yyyy"
        }
        return formatter.string(from: date)
    }
    
    /// 加载当前订阅信息
    private func loadCurrentSubscriptionInfo() {
        Task {
            let authService = AuthService.shared
            let hasRedeemMembership = authService.isPro && !hasValidStoreKitMembership
            
            if hasRedeemMembership {
                await MainActor.run {
                    self.currentSubscriptionType = membershipTypeToStoreKitDisplayType(authService.proType)
                    self.subscriptionExpirationDate = authService.proExpireAt
                    self.currentMembershipSource = "redeem"
                }
                return
            }
            
            if let subscriptionType = await dataManager.storeKitManager.getCurrentSubscriptionType() {
                await MainActor.run {
                    self.currentSubscriptionType = subscriptionType
                    self.currentMembershipSource = "storekit"
                }
            } else {
                await MainActor.run {
                    self.currentSubscriptionType = authService.isPro ? membershipTypeToStoreKitDisplayType(authService.proType) : nil
                    self.currentMembershipSource = authService.isPro ? "redeem" : "storekit"
                }
            }
            
            let expirationDate = await dataManager.storeKitManager.getSubscriptionExpirationDate()
            await MainActor.run {
                self.subscriptionExpirationDate = expirationDate ?? authService.proExpireAt
            }
        }
    }
    
    private var membershipDisplayName: String {
        if let currentSubscriptionType {
            return dataManager.storeKitManager.displaySubscriptionTypeName(currentSubscriptionType) ?? currentSubscriptionType
        }
        if let proType = AuthService.shared.proType {
            return dataManager.storeKitManager.displaySubscriptionTypeName(membershipTypeToStoreKitDisplayType(proType)) ?? proType
        }
        return "Unknown"
    }
    
    private var hasValidStoreKitMembership: Bool {
        dataManager.storeKitManager.hasAnyProSubscription || dataManager.isSubscriptionActive && currentMembershipSource == "storekit"
    }
    
    private func membershipTypeToStoreKitDisplayType(_ proType: String?) -> String? {
        switch proType {
        case "monthly":
            return "monthly_pro"
        case "quarterly":
            return "quarterly_pro"
        case "yearly":
            return "yearly_pro"
        case "lifetime":
            return "lifetime_pro"
        default:
            return nil
        }
    }
    
    private var redeemCodeSheet: some View {
        NavigationView {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("subscription.redeem.title".localized)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    Text("subscription.redeem.subtitle".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                TextField("subscription.redeem.placeholder".localized, text: $redeemCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled(true)
                    .padding()
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                
                Button(action: {
                    redeemMembershipCode()
                }) {
                    HStack {
                        if isRedeemingCode {
                            ProgressView()
                                .scaleEffect(0.8)
                                .foregroundColor(.white)
                        } else {
                            Text("subscription.redeem.confirm".localized)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(redeemCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRedeemingCode ? Color.gray : Color(hex: "007AFF"))
                    .cornerRadius(12)
                }
                .disabled(redeemCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRedeemingCode)
                
                Spacer()
            }
            .padding(20)
            .navigationTitle("subscription.redeem.nav.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel".localized) {
                        showingRedeemSheet = false
                    }
                }
            }
        }
    }
    
    private func redeemMembershipCode() {
        let code = redeemCodeInput
        isRedeemingCode = true
        
        Task {
            do {
                let result = try await AuthService.shared.redeemCode(code)
                await dataManager.storeKitManager.forceRefreshSubscriptionStatus()
                
                await MainActor.run {
                    isRedeemingCode = false
                    showingRedeemSheet = false
                    purchaseAlertTitle = "subscription.redeem.success.title".localized
                    purchaseAlertMessage = result.message
                    dataManager.isSubscriptionActive = result.is_pro || dataManager.storeKitManager.hasAnyProSubscription
                    loadCurrentSubscriptionInfo()
                    showingPurchaseAlert = true
                }
            } catch {
                await MainActor.run {
                    isRedeemingCode = false
                    purchaseAlertTitle = "subscription.redeem.failed.title".localized
                    purchaseAlertMessage = error.localizedDescription
                    showingPurchaseAlert = true
                }
            }
        }
    }
    
    private func isCurrentPlan(_ plan: SubscriptionPlan) -> Bool {
        guard let currentType = currentSubscriptionType else { return false }
        
        switch plan {
        case .monthly:
            return currentType == "monthly_pro"
        case .quarterly:
            return currentType == "quarterly_pro"
        case .yearly:
            return currentType == "yearly_pro"
        case .lifetime:
            return currentType == "lifetime_pro"
        }
    }
    
    
    /// 真实取消订阅（申请退款）
    private func realCancelSubscription() {
        isCancellingSubscription = true
        
        Task {
            let success = await dataManager.storeKitManager.cancelCurrentSubscription()
            
            await MainActor.run {
                isCancellingSubscription = false
                
                if success {
                    purchaseAlertTitle = "subscription.refund.submitted.title".localized
                    purchaseAlertMessage = "subscription.refund.submitted.message".localized
                    showingPurchaseAlert = true
                    
                    // 刷新订阅信息
                    loadCurrentSubscriptionInfo()
                } else {
                    purchaseAlertTitle = "subscription.refund.failed.title".localized
                    purchaseAlertMessage = "subscription.refund.failed.message".localized
                    showingPurchaseAlert = true
                }
            }
        }
    }
    
    /// 执行订阅切换（真实调用StoreKit接口）
    private func performSubscriptionSwitch() {
        Task {
            await MainActor.run {
                isSwitchingSubscription = true
            }
            
            let success: Bool
            
            switch selectedPlan {
            case .monthly:
                success = await dataManager.storeKitManager.switchToMonthlyPro()
            case .quarterly:
                success = await dataManager.storeKitManager.switchToQuarterlyPro()
            case .yearly:
                success = await dataManager.storeKitManager.switchToYearlyPro()
            case .lifetime:
                // 终身订阅需要特殊处理：先付费激活，然后自动退款之前的订阅
                success = await performLifetimeUpgradeWithRefund()
            }
            
            await MainActor.run {
                isSwitchingSubscription = false
                
                if success {
                    purchaseAlertTitle = "subscription.switch.success.title".localized
                    purchaseAlertMessage = selectedPlan == .lifetime ? 
                        "subscription.lifetime.upgrade.success".localized : 
                        "subscription.switch.message".localized(with: selectedPlan.displayName)
                    
                    // 切换成功后，延迟1.5秒再刷新订阅信息，确保StoreKit同步
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        await refreshSubscriptionStatusWithRetry()
                    }
                } else {
                    purchaseAlertTitle = "subscription.switch.failed.title".localized
                    purchaseAlertMessage = "subscription.switch.failed.message".localized
                }
                
                showingPurchaseAlert = true
            }
        }
    }
    
    /// 处理终身订阅升级，包含自动退款逻辑
    private func performLifetimeUpgradeWithRefund() async -> Bool {
        // 第一步：激活终身订阅
        let lifetimeSuccess = await dataManager.storeKitManager.upgradeToLifetimePro()
        
        if lifetimeSuccess {
            // 第二步：后台自动处理之前订阅的退款（只退款自动续订订阅，不包括终身订阅）
            Task.detached { [weak dataManager] in
                _ = await dataManager?.storeKitManager.cancelSubscriptionSubscriptionsOnly()
                print("终身订阅激活后，自动处理之前自动续订订阅的退款")
            }
        }
        
        return lifetimeSuccess
    }
    
    /// 优化的订阅状态刷新，减少重试次数且不隐藏当前状态
    private func refreshSubscriptionStatusWithRetry() async {
        let maxRetries = 2  // 减少重试次数
        let retryInterval: TimeInterval = 1.0  // 缩短重试间隔
        
        for attempt in 1...maxRetries {
            print("尝试刷新订阅状态 (第\(attempt)次)")
            
            // 强制重新检查StoreKit状态
            await dataManager.storeKitManager.forceRefreshSubscriptionStatus()
            
            // 刷新UI状态 - 但不隐藏当前状态
            await MainActor.run {
                loadCurrentSubscriptionInfo()
            }
            
            // 快速验证状态是否正确
            let expectedType = selectedPlan.rawValue
            let isMatched = await dataManager.storeKitManager.verifySubscriptionType(expectedType)
            
            if isMatched {
                print("✅ 订阅状态已正确同步: \(expectedType)")
                break
            } else if attempt < maxRetries {
                // 只在非最后一次重试时等待
                try? await Task.sleep(nanoseconds: UInt64(retryInterval * 1_000_000_000))
            } else {
                print("⚠️ 订阅状态可能需要更多时间同步")
                await MainActor.run {
                    // 添加友好提示，但不隐藏当前状态
                    purchaseAlertMessage += "subscription.status.update.hint".localized
                }
            }
        }
    }
    
    /// 手动刷新订阅状态
    private func refreshSubscriptionStatus() async {
        print("🔄 手动刷新订阅状态")
        
        // 使用强制刷新方法清除缓存
        await dataManager.storeKitManager.forceRefreshSubscriptionStatus()
        
        // 刷新UI状态
        await MainActor.run {
            loadCurrentSubscriptionInfo()
        }
        
        print("✅ 手动刷新完成")
    }
    

}

struct SubscriptionUpgradeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            SubscriptionUpgradeView()
                .environmentObject(DataManager())
        }
    }
} 
 

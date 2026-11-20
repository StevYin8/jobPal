import Foundation
import StoreKit
import Combine
import os.log

// 创建专用的日志记录器，用于在 Release 版本中也能查看日志
private let storeKitLog = OSLog(subsystem: Bundle.main.bundleIdentifier ?? "com.stev.dev.JobPal", category: "StoreKit")

@MainActor
class StoreKitManager: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    @Published var products: [Product] = []
    @Published var purchasedProductIDs: Set<String> = []
    @Published var isPurchasing = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    enum PurchaseOutcome { case none, purchased, cancelled, pending, failed }
    @Published private(set) var purchaseOutcome: PurchaseOutcome = .none
    @Published private(set) var productLoadError: String?
    private var productRequestID: UUID?
    func clearPurchaseOutcome() { purchaseOutcome = .none; errorMessage = nil }
    
    // MARK: - Product IDs
    // 注意：这里使用你要求的Product ID，但通常应该与Bundle Identifier匹配
    // 如果在App Store Connect中配置的Product ID不同，请相应修改
    static let lifetimeProProductID = "com.jobpal.lifetime.pro"
    static let monthlyProProductID = "com.jobpal.monthly.pro"
    static let quarterlyProProductID = "com.jobpal.quarterly.pro"
    static let yearlyProProductID = "com.jobpal.yearly.pro"
    
    // 所有产品ID
    private let productIDs: Set<String> = [
        StoreKitManager.lifetimeProProductID,
        StoreKitManager.monthlyProProductID,
        StoreKitManager.quarterlyProProductID,
        StoreKitManager.yearlyProProductID
    ]
    
    // MARK: - Transaction Updates
    private var updateListenerTask: Task<Void, Error>? = nil
    
    override init() {
        super.init()
        
        os_log("StoreKitManager 初始化", log: storeKitLog, type: .info)
        os_log("配置的产品IDs: 终身=%{public}@, 月度=%{public}@, 季度=%{public}@, 年度=%{public}@", 
               log: storeKitLog, type: .info,
               StoreKitManager.lifetimeProProductID,
               StoreKitManager.monthlyProProductID,
               StoreKitManager.quarterlyProProductID,
               StoreKitManager.yearlyProProductID)
        
        // 启动交易监听器
        updateListenerTask = listenForTransactions()
        
        // 加载产品
        Task {
            await loadProducts()
            await updatePurchasedProducts()
        }
    }
    
    deinit {
        updateListenerTask?.cancel()
    }
    
    // MARK: - Product Loading
    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        productLoadError = nil
        let requestID = UUID()
        productRequestID = requestID
        let timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled, let self, self.productRequestID == requestID else { return }
            self.productRequestID = nil
            self.isLoading = false
            self.productLoadError = "billing.products.failed".localized
        }
        defer { timeout.cancel() }
        
        os_log("开始加载产品, 请求数量: %d", log: storeKitLog, type: .info, productIDs.count)
        os_log("请求的产品IDs: %{public}@", log: storeKitLog, type: .info, productIDs.map { $0 }.joined(separator: ", "))
        
        do {
            let products = try await Product.products(for: productIDs)
            guard productRequestID == requestID else { return }
            productRequestID = nil
            
            // 检查缺失的产品
            let loadedIDs = Set(products.map { $0.id })
            let missingIDs = productIDs.subtracting(loadedIDs)
            
            await MainActor.run {
                self.products = products.sorted { $0.displayPrice < $1.displayPrice }
                self.isLoading = false
                if products.isEmpty { self.productLoadError = "billing.products.unavailable".localized }
            }
            
            os_log("成功加载 %d/%d 个产品", log: storeKitLog, type: .info, products.count, productIDs.count)
            for product in products {
                os_log("产品: %{public}@ - %{public}@ - %{public}@", log: storeKitLog, type: .info, 
                       product.id, product.displayName, product.displayPrice)
            }
            
            if !missingIDs.isEmpty {
                os_log("未找到的产品: %{public}@", log: storeKitLog, type: .error, missingIDs.map { $0 }.joined(separator: ", "))
            }
            
        } catch {
            guard productRequestID == requestID else { return }
            productRequestID = nil
            await MainActor.run {
                self.errorMessage = "加载产品失败: \(error.localizedDescription)"
                self.productLoadError = "billing.products.failed".localized
                self.isLoading = false
            }
            os_log("加载产品失败: %{public}@", log: storeKitLog, type: .error, error.localizedDescription)
            os_log("错误类型: %{public}@", log: storeKitLog, type: .error, String(describing: type(of: error)))
        }
    }
    
    // MARK: - Purchase
    func purchase(_ product: Product) async -> Bool {
        guard !isPurchasing else { return false }
        purchaseOutcome = .none
        isPurchasing = true
        errorMessage = nil
        
        do {
            let result = try await product.purchase()
            
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                
                // 先把当前这笔真实成交 transaction 直接同步到后端，避免只依赖 currentEntitlements 漏掉延后生效的订阅切换订单
                await syncTransactionsToServer([transaction])
                
                // 更新购买状态
                await updatePurchasedProducts()
                
                // 再补一次当前权益全量同步，做状态兜底
                await syncPurchasesToServer()
                
                // 完成交易
                await transaction.finish()
                
                await MainActor.run {
                    self.isPurchasing = false
                }
                
                print("购买成功: \(product.displayName)")
                purchaseOutcome = .purchased
                return true
                
            case .userCancelled:
                await MainActor.run {
                    self.isPurchasing = false
                }
                print("用户取消购买")
                purchaseOutcome = .cancelled
                return false
                
            case .pending:
                await MainActor.run {
                    self.isPurchasing = false
                    self.errorMessage = "billing.purchase.pending".localized
                    self.purchaseOutcome = .pending
                }
                print("购买待处理")
                return false
                
            @unknown default:
                await MainActor.run {
                    self.isPurchasing = false
                    self.errorMessage = "未知购买结果"
                    self.purchaseOutcome = .failed
                }
                return false
            }
            
        } catch {
            await MainActor.run {
                self.isPurchasing = false
                self.errorMessage = "购买失败: \(error.localizedDescription)"
                self.purchaseOutcome = .failed
            }
            print("购买失败: \(error)")
            return false
        }
    }
    
    // MARK: - Restore Purchases
    func restorePurchases() async -> Bool {
        errorMessage = nil
        
        do {
            try await AppStore.sync()
            guard await updatePurchasedProducts() else { return false }
            
            // 恢复后同步到服务器
            await syncPurchasesToServer()
            
            print("恢复购买成功")
            return true
            
        } catch {
            await MainActor.run {
                self.errorMessage = "恢复购买失败: \(error.localizedDescription)"
            }
            print("恢复购买失败: \(error)")
            return false
        }
    }
    
    // MARK: - Transaction Verification
    func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }
    
    // MARK: - Update Purchased Products
    @discardableResult
    func updatePurchasedProducts(forceRefresh: Bool = false) async -> Bool {
        var purchasedIDs: Set<String> = []
        var verificationFailed = false
        
        print("=== updatePurchasedProducts 开始更新 (forceRefresh: \(forceRefresh)) ===")
        
        
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                print("更新产品: 产品=\(transaction.productID), 类型=\(transaction.productType), 购买时间=\(transaction.purchaseDate)")
                
                // 只处理我们的产品
                if productIDs.contains(transaction.productID) {
                    // 对于非消耗性产品（终身订阅），直接添加
                    if transaction.productType == .nonConsumable {
                        purchasedIDs.insert(transaction.productID)
                        print("添加非消耗性产品: \(transaction.productID)")
                    }
                    // 对于自动续订订阅，检查是否还在有效期内
                    else if transaction.productType == .autoRenewable {
                        // 在测试环境中，我们暂时也添加，但在生产环境中应该检查有效期
                        purchasedIDs.insert(transaction.productID)
                        print("添加自动续订订阅: \(transaction.productID)")
                    }
                }
                
            } catch {
                print("验证交易失败: \(error)")
                verificationFailed = true
            }
        }
        guard !verificationFailed else {
            errorMessage = "billing.verification.failed".localized
            return false
        }
        
        await MainActor.run {
            self.purchasedProductIDs = purchasedIDs
        }
        
        print("已购买的产品: \(purchasedIDs)")
        print("=== updatePurchasedProducts 更新完成 ===")
        return true
    }
    
    // MARK: - Transaction Listener
    private func listenForTransactions() -> Task<Void, Error> {
        return Task.detached { [weak self] in
            guard let self = self else { return }
            
            for await result in Transaction.updates {
                do {
                    let transaction = try await self.checkVerified(result)
                    
                    // 交易流更新时优先同步当前 transaction，避免升级/降级产生的非 entitlement 交易丢单
                    await self.syncTransactionsToServer([transaction])
                    await self.updatePurchasedProducts()
                    await self.syncPurchasesToServer()
                    
                    await transaction.finish()
                    
                } catch {
                    print("交易更新失败: \(error)")
                }
            }
        }
    }
    
    // MARK: - Convenience Methods
    
    /// 检查是否已购买终身Pro版
    var hasLifetimePro: Bool {
        purchasedProductIDs.contains(StoreKitManager.lifetimeProProductID)
    }
    
    /// 检查是否已购买月度Pro版
    var hasMonthlyPro: Bool {
        purchasedProductIDs.contains(StoreKitManager.monthlyProProductID)
    }
    
    /// 检查是否已购买季度Pro版
    var hasQuarterlyPro: Bool {
        purchasedProductIDs.contains(StoreKitManager.quarterlyProProductID)
    }
    
    /// 检查是否已购买年度Pro版
    var hasYearlyPro: Bool {
        purchasedProductIDs.contains(StoreKitManager.yearlyProProductID)
    }
    
    /// 检查是否有任何Pro订阅
    var hasAnyProSubscription: Bool {
        hasLifetimePro || hasMonthlyPro || hasQuarterlyPro || hasYearlyPro
    }
    
    /// 获取当前订阅类型（基于最新交易和订阅状态）
    func getCurrentSubscriptionType() async -> String? {
        print("=== getCurrentSubscriptionType 开始检查 ===")
        
        // 收集所有有效的交易
        var allTransactions: [(productID: String, productType: Product.ProductType, purchaseDate: Date, expirationDate: Date?)] = []
        
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                print("检查交易: 产品=\(transaction.productID), 类型=\(transaction.productType), 购买时间=\(transaction.purchaseDate), 过期时间=\(transaction.expirationDate?.description ?? "无")")
                
                // 只处理我们的产品
                if productIDs.contains(transaction.productID) {
                    allTransactions.append((
                        productID: transaction.productID,
                        productType: transaction.productType,
                        purchaseDate: transaction.purchaseDate,
                        expirationDate: transaction.expirationDate
                    ))
                }
            } catch {
                print("验证交易失败: \(error)")
            }
        }
        
        // 优先判断终身订阅
        if let _ = allTransactions.first(where: { $0.productID == StoreKitManager.lifetimeProProductID }) {
            return "lifetime_pro"
        }
        
        // 过滤掉已过期的订阅（expirationDate < 当前时间）
        let now = Date()
        let validSubscriptions = allTransactions.filter {
            $0.productType == .autoRenewable && ($0.expirationDate == nil || $0.expirationDate! > now)
        }
        
        // 没有有效订阅
        guard !validSubscriptions.isEmpty else {
            print("❌ 没有找到任何有效订阅")
            return nil
        }
        
        // 按有效期排序，选 expirationDate 最大的那条（即未来生效的季度Pro优先）
        let sortedByExpiration = validSubscriptions.sorted {
            ($0.expirationDate ?? Date.distantPast) > ($1.expirationDate ?? Date.distantPast)
        }
        let latest = sortedByExpiration.first!
        print("✅ 选择有效期最长的交易: \(latest.productID)")
        
        switch latest.productID {
        case StoreKitManager.monthlyProProductID:
            return "monthly_pro"
        case StoreKitManager.quarterlyProProductID:
            return "quarterly_pro"
        case StoreKitManager.yearlyProProductID:
            return "yearly_pro"
        default:
            return nil
        }
    }
    
    /// 获取当前订阅类型的中文显示名称
    func getCurrentSubscriptionDisplayName() async -> String? {
        let currentType = await getCurrentSubscriptionType()
        return displaySubscriptionTypeName(currentType)
    }
    
    /// 将英文订阅类型标识符转换为中文显示名称
    func displaySubscriptionTypeName(_ subscriptionType: String?) -> String? {
        guard let subscriptionType = subscriptionType else { return nil }
        
        switch subscriptionType {
        case "lifetime_pro":
            return "subscription.lifetime".localized
        case "monthly_pro":
            return "subscription.monthly".localized
        case "quarterly_pro":
            return "subscription.quarterly".localized
        case "yearly_pro":
            return "subscription.yearly".localized
        default:
            return subscriptionType
        }
    }
    
    /// 获取当前订阅类型（同步版本，用于向后兼容）
    var currentSubscriptionType: String? {
        if hasLifetimePro {
            return "subscription.lifetime".localized
        } else if hasYearlyPro {
            return "subscription.yearly".localized
        } else if hasQuarterlyPro {
            return "subscription.quarterly".localized
        } else if hasMonthlyPro {
            return "subscription.monthly".localized
        }
        return nil
    }
    
    /// 获取订阅有效期（基于当前有效的订阅）
    func getSubscriptionExpirationDate() async -> Date? {
        // 首先检查终身订阅
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                if transaction.productID == StoreKitManager.lifetimeProProductID {
                    return nil // 终身订阅永久有效
                }
            } catch {
                print("验证交易失败: \(error)")
            }
        }
        
        // 然后检查自动续订订阅，找到最高级别的有效订阅
        var activeSubscriptions: [(productID: String, purchaseDate: Date, expirationDate: Date?)] = []
        
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                
                // 只处理自动续订订阅
                if transaction.productType == .autoRenewable && 
                   (transaction.productID == StoreKitManager.monthlyProProductID || 
                    transaction.productID == StoreKitManager.quarterlyProProductID ||
                    transaction.productID == StoreKitManager.yearlyProProductID) {
                    
                    activeSubscriptions.append((
                        productID: transaction.productID,
                        purchaseDate: transaction.purchaseDate,
                        expirationDate: transaction.expirationDate
                    ))
                }
            } catch {
                print("获取交易信息失败: \(error)")
            }
        }
        
        // 如果没有有效订阅，返回nil
        guard !activeSubscriptions.isEmpty else { return nil }
        
        // 打印调试信息
        print("getSubscriptionExpirationDate - 找到 \(activeSubscriptions.count) 个有效订阅:")
        for sub in activeSubscriptions {
            print("- 产品: \(sub.productID), 购买时间: \(sub.purchaseDate), 过期时间: \(sub.expirationDate?.description ?? "无")")
        }
        
        // 按订阅级别排序：年度 > 季度 > 月度，然后按购买时间排序
        let sortedSubscriptions = activeSubscriptions.sorted { sub1, sub2 in
            // 首先按产品级别排序（年度优先于季度优先于月度）
            func subscriptionLevel(_ productID: String) -> Int {
                switch productID {
                case StoreKitManager.yearlyProProductID: return 3
                case StoreKitManager.quarterlyProProductID: return 2
                default: return 1
                }
            }
            let level1 = subscriptionLevel(sub1.productID)
            let level2 = subscriptionLevel(sub2.productID)
            
            if level1 != level2 {
                return level1 > level2
            }
            
            // 如果级别相同，按购买时间排序（最新的优先）
            return sub1.purchaseDate > sub2.purchaseDate
        }
        
        // 返回最高级别订阅的有效期
        guard let activeSubscription = sortedSubscriptions.first else { return nil }
        
        // 优先使用StoreKit提供的过期时间
        if let expirationDate = activeSubscription.expirationDate {
            return expirationDate
        }
        
        // 如果没有过期时间，根据产品类型计算
        switch activeSubscription.productID {
        case StoreKitManager.monthlyProProductID:
            return Calendar.current.date(byAdding: .month, value: 1, to: activeSubscription.purchaseDate)
        case StoreKitManager.quarterlyProProductID:
            return Calendar.current.date(byAdding: .month, value: 3, to: activeSubscription.purchaseDate)
        case StoreKitManager.yearlyProProductID:
            return Calendar.current.date(byAdding: .year, value: 1, to: activeSubscription.purchaseDate)
        default:
            return nil
        }
    }
    
    /// 获取终身Pro产品
    var lifetimeProProduct: Product? {
        products.first { $0.id == StoreKitManager.lifetimeProProductID }
    }
    
    /// 获取月度Pro产品
    var monthlyProProduct: Product? {
        products.first { $0.id == StoreKitManager.monthlyProProductID }
    }
    
    /// 获取季度Pro产品
    var quarterlyProProduct: Product? {
        products.first { $0.id == StoreKitManager.quarterlyProProductID }
    }
    
    /// 获取年度Pro产品
    var yearlyProProduct: Product? {
        products.first { $0.id == StoreKitManager.yearlyProProductID }
    }
    
    /// 购买终身Pro版
    func purchaseLifetimePro() async -> Bool {
        guard let product = lifetimeProProduct else {
            await MainActor.run {
                self.errorMessage = "产品未找到，请重新加载"
            }
            return false
        }
        
        return await purchase(product)
    }
    
    /// 购买月度Pro版
    func purchaseMonthlyPro() async -> Bool {
        guard let product = monthlyProProduct else {
            await MainActor.run {
                self.errorMessage = "产品未找到，请重新加载"
            }
            return false
        }
        
        return await purchase(product)
    }
    
    /// 购买季度Pro版
    func purchaseQuarterlyPro() async -> Bool {
        guard let product = quarterlyProProduct else {
            await MainActor.run {
                self.errorMessage = "产品未找到，请重新加载"
            }
            return false
        }
        
        return await purchase(product)
    }
    
    /// 购买年度Pro版
    func purchaseYearlyPro() async -> Bool {
        guard let product = yearlyProProduct else {
            await MainActor.run {
                self.errorMessage = "产品未找到，请重新加载"
            }
            return false
        }
        
        return await purchase(product)
    }
    
    // MARK: - 订阅升级/降级方法
    
    /// 切换到不同的订阅类型（升级或降级）
    func switchSubscription(to targetProduct: Product) async -> Bool {
        do {
            // 获取当前有效的订阅
            guard let currentSubscription = await getCurrentActiveSubscription() else {
                // 如果没有当前订阅，直接购买新订阅
                return await purchase(targetProduct)
            }
            
            // 检查是否为同一产品
            if currentSubscription.productID == targetProduct.id {
                await MainActor.run {
                    self.errorMessage = "您已经是该订阅类型"
                }
                return false
            }
            
            // 使用StoreKit 2的购买方法，系统会自动处理订阅切换
            return await purchase(targetProduct)
            
        } catch {
            await MainActor.run {
                self.errorMessage = "订阅切换失败: \(error.localizedDescription)"
            }
            print("订阅切换错误: \(error)")
            return false
        }
    }
    
    /// 获取当前活跃的订阅交易
    private func getCurrentActiveSubscription() async -> Transaction? {
        do {
            // 获取所有当前有效权益
            for await result in Transaction.currentEntitlements {
                let transaction = try checkVerified(result)
                
                // 只返回自动续订订阅产品（排除非消耗性产品如终身订阅）
                if transaction.productType == .autoRenewable {
                    return transaction
                }
            }
            return nil
        } catch {
            print("获取当前订阅失败: \(error)")
            return nil
        }
    }
    
    /// 切换到月度Pro版
    func switchToMonthlyPro() async -> Bool {
        print("🔄 [StoreKit] 尝试切换到月度订阅")
        print("🔄 [StoreKit] 当前已加载产品数量: \(products.count)")
        
        // 如果产品未加载，尝试重新加载
        if products.isEmpty {
            print("⚠️ [StoreKit] 产品列表为空，尝试重新加载...")
            await loadProducts()
        }
        
        guard let product = monthlyProProduct else {
            print("❌ [StoreKit] 月度产品未找到!")
            print("❌ [StoreKit] 已加载的产品IDs: \(products.map { $0.id })")
            await MainActor.run {
                self.errorMessage = "月度产品未找到"
            }
            return false
        }
        print("✅ [StoreKit] 找到月度产品: \(product.id)")
        return await switchSubscription(to: product)
    }
    
    /// 切换到季度Pro版
    func switchToQuarterlyPro() async -> Bool {
        print("🔄 [StoreKit] 尝试切换到季度订阅")
        print("🔄 [StoreKit] 当前已加载产品数量: \(products.count)")
        
        // 如果产品未加载，尝试重新加载
        if products.isEmpty {
            print("⚠️ [StoreKit] 产品列表为空，尝试重新加载...")
            await loadProducts()
        }
        
        guard let product = quarterlyProProduct else {
            print("❌ [StoreKit] 季度产品未找到!")
            print("❌ [StoreKit] 已加载的产品IDs: \(products.map { $0.id })")
            await MainActor.run {
                self.errorMessage = "季度产品未找到"
            }
            return false
        }
        print("✅ [StoreKit] 找到季度产品: \(product.id)")
        return await switchSubscription(to: product)
    }
    
    /// 切换到年度Pro版
    func switchToYearlyPro() async -> Bool {
        print("🔄 [StoreKit] 尝试切换到年度订阅")
        print("🔄 [StoreKit] 当前已加载产品数量: \(products.count)")
        
        // 如果产品未加载，尝试重新加载
        if products.isEmpty {
            print("⚠️ [StoreKit] 产品列表为空，尝试重新加载...")
            await loadProducts()
        }
        
        guard let product = yearlyProProduct else {
            print("❌ [StoreKit] 年度产品未找到!")
            print("❌ [StoreKit] 已加载的产品IDs: \(products.map { $0.id })")
            await MainActor.run {
                self.errorMessage = "年度产品未找到"
            }
            return false
        }
        print("✅ [StoreKit] 找到年度产品: \(product.id)")
        return await switchSubscription(to: product)
    }
    
    /// 升级到终身Pro版
    func upgradeToLifetimePro() async -> Bool {
        guard let product = lifetimeProProduct else {
            await MainActor.run {
                self.errorMessage = "终身产品未找到"
            }
            return false
        }
        
        // 对于终身订阅，我们需要特殊处理
        // 因为这是从自动续订订阅切换到非消耗性产品
        return await purchase(product)
    }
    
    /// 检查用户是否有活跃的订阅
    func hasActiveSubscription() async -> Bool {
        do {
            for await result in Transaction.currentEntitlements {
                let transaction = try checkVerified(result)
                // 检查是否有任何有效的订阅（包括自动续订订阅和非消耗性产品）
                if productIDs.contains(transaction.productID) {
                    return true
                }
            }
            return false
        } catch {
            print("检查订阅状态时出错: \(error)")
            return false
        }
    }
    
    // MARK: - 订阅管理方法
    
    /// 真正取消当前用户的订阅（通过StoreKit退款机制）
    func cancelCurrentSubscription() async -> Bool {
        do {
            // 获取当前用户的所有交易
            var currentEntitlements: [Transaction] = []
            for await result in Transaction.currentEntitlements {
                let transaction = try checkVerified(result)
                currentEntitlements.append(transaction)
            }
            
            if currentEntitlements.isEmpty {
                await MainActor.run {
                    self.errorMessage = "没有找到需要取消的订阅"
                }
                return false
            }
            
            // 对所有有效交易申请退款
            var refundSuccess = false
            for transaction in currentEntitlements {
                let refundResult = await requestRefund(for: transaction)
                if refundResult {
                    refundSuccess = true
                }
            }
            
            if refundSuccess {
                // 刷新购买状态
                await updatePurchasedProducts()
                await MainActor.run {
                    self.errorMessage = nil
                }
            }
            
            return refundSuccess
            
        } catch {
            await MainActor.run {
                self.errorMessage = "取消订阅时发生错误: \(error.localizedDescription)"
            }
            print("取消订阅错误: \(error)")
            return false
        }
    }
    
    /// 只取消自动续订订阅（月度/季度/年度），不包括终身订阅
    /// 用于终身订阅升级时自动退款之前的订阅
    func cancelSubscriptionSubscriptionsOnly() async -> Bool {
        do {
            // 获取当前用户的自动续订订阅交易
            var subscriptionTransactions: [Transaction] = []
            for await result in Transaction.currentEntitlements {
                let transaction = try checkVerified(result)
                // 只处理自动续订订阅，排除终身订阅（非消耗性产品）
                if transaction.productType == .autoRenewable &&
                   (transaction.productID == StoreKitManager.monthlyProProductID ||
                    transaction.productID == StoreKitManager.quarterlyProProductID ||
                    transaction.productID == StoreKitManager.yearlyProProductID) {
                    subscriptionTransactions.append(transaction)
                }
            }
            
            if subscriptionTransactions.isEmpty {
                print("没有找到需要取消的自动续订订阅")
                return true // 没有需要取消的订阅，视为成功
            }
            
            print("找到 \(subscriptionTransactions.count) 个自动续订订阅需要退款")
            
            // 对自动续订订阅申请退款
            var refundSuccess = false
            for transaction in subscriptionTransactions {
                print("正在退款订阅: \(transaction.productID)")
                let refundResult = await requestRefund(for: transaction)
                if refundResult {
                    refundSuccess = true
                    print("订阅 \(transaction.productID) 退款成功")
                } else {
                    print("订阅 \(transaction.productID) 退款失败")
                }
            }
            
            if refundSuccess {
                // 刷新购买状态
                await updatePurchasedProducts()
                await MainActor.run {
                    self.errorMessage = nil
                }
                print("自动续订订阅退款处理完成")
            }
            
            return refundSuccess
            
        } catch {
            print("取消自动续订订阅错误: \(error)")
            return false
        }
    }
    
    /// 申请特定交易的退款
    private func requestRefund(for transaction: Transaction) async -> Bool {
        do {
            // 获取当前的窗口场景
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
                print("无法获取窗口场景，退款申请失败: \(transaction.productID)")
                return false
            }
            
            let refundRequestStatus = try await transaction.beginRefundRequest(in: windowScene)
            
            switch refundRequestStatus {
            case .success:
                print("退款申请成功: \(transaction.productID)")
                return true
            case .userCancelled:
                print("用户取消了退款申请: \(transaction.productID)")
                return false
            @unknown default:
                print("未知的退款状态: \(transaction.productID)")
                return false
            }
        } catch {
            print("退款申请失败: \(transaction.productID), 错误: \(error)")
            return false
        }
    }
    
    /// 获取订阅管理URL（用户可以在此取消订阅）
    func getSubscriptionManagementURL() -> URL? {
        // iOS 15+ 可以使用这个URL让用户管理订阅
        if #available(iOS 15.0, *) {
            return URL(string: "https://apps.apple.com/account/subscriptions")
        } else {
            return URL(string: "https://buy.itunes.apple.com/WebObjects/MZFinance.woa/wa/manageSubscriptions")
        }
    }
    
    /// 检查订阅是否可以取消
    func canCancelSubscription() async -> Bool {
        do {
            for await result in Transaction.currentEntitlements {
                _ = try checkVerified(result)
                // 如果有任何有效的交易，就可以尝试取消
                return true
            }
            return false
        } catch {
            print("检查订阅状态时出错: \(error)")
            return false
        }
    }
    
    // MARK: - 状态刷新和验证方法
    
    /// 强制刷新订阅状态（清除缓存并重新获取）
    func forceRefreshSubscriptionStatus() async {
        print("🔄 开始强制刷新订阅状态")
        
        // 清除本地缓存
        await MainActor.run {
            self.purchasedProductIDs.removeAll()
        }
        
        // 等待短暂时间让StoreKit状态稳定
        try? await Task.sleep(nanoseconds: 500_000_000) // 0.5秒
        
        // 重新获取最新状态
        await updatePurchasedProducts(forceRefresh: true)
        
        print("✅ 强制刷新订阅状态完成")
    }
    
    /// 验证当前订阅类型是否匹配期望类型
    func verifySubscriptionType(_ expectedType: String) async -> Bool {
        print("🔍 验证订阅类型，期望: \(expectedType)")
        
        let currentType = await getCurrentSubscriptionType()
        let currentDisplayName = await getCurrentSubscriptionDisplayName()
        
        print("当前订阅类型 (英文): \(currentType ?? "无")")
        print("当前订阅类型 (中文): \(currentDisplayName ?? "无")")
        
        // 同时检查英文标识符和中文显示名称
        let isMatched = (currentType == expectedType) || (currentDisplayName == expectedType)
        
        print(isMatched ? "✅ 订阅类型匹配" : "❌ 订阅类型不匹配")
        return isMatched
    }
    
    /// 调试方法：打印当前所有交易信息
    func debugCurrentTransactions() async {
        print("=== 调试：当前所有交易信息 ===")
        
        var transactionCount = 0
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                transactionCount += 1
                
                print("交易 \(transactionCount):")
                print("  产品ID: \(transaction.productID)")
                print("  产品类型: \(transaction.productType)")
                print("  购买时间: \(transaction.purchaseDate)")
                print("  过期时间: \(transaction.expirationDate?.description ?? "无")")
                print("  交易ID: \(transaction.id)")
                print("---")
            } catch {
                print("验证交易失败: \(error)")
            }
        }
        
        if transactionCount == 0 {
            print("❌ 没有找到任何有效交易")
        } else {
            print("✅ 总共找到 \(transactionCount) 个有效交易")
        }
        
        print("=== 调试信息结束 ===")
    }
    
    // MARK: - 测试方法（本地状态清除）
    
    /// 测试用：取消终身会员订阅（仅清除本地状态）
    /// 注意：这只是测试方法，不会影响实际的StoreKit交易
    func cancelLifetimeProForTesting() async {
        await MainActor.run {
            // 从已购买产品中移除终身Pro版
            self.purchasedProductIDs.remove(StoreKitManager.lifetimeProProductID)
            print("测试：已取消终身Pro版订阅（仅本地状态）")
        }
    }
    
    /// 测试用：取消所有订阅（仅清除本地状态）
    func cancelAllSubscriptionsForTesting() async {
        await MainActor.run {
            // 清除所有已购买产品
            self.purchasedProductIDs.removeAll()
            print("测试：已取消所有订阅（仅本地状态）")
        }
    }
    
    // MARK: - Server Sync
    
    private func buildTransactionPayload(from transaction: Transaction) -> [String: Any] {
        var txDict: [String: Any] = [
            "transaction_id": String(transaction.id),
            "original_transaction_id": transaction.originalID != transaction.id ? String(transaction.originalID) : NSNull(),
            "product_id": transaction.productID,
            "purchase_date": Int(transaction.purchaseDate.timeIntervalSince1970 * 1000),
            "environment": transaction.environment == .sandbox ? "Sandbox" : "Production"
        ]
        
        if let expirationDate = transaction.expirationDate {
            txDict["expires_date"] = Int(expirationDate.timeIntervalSince1970 * 1000)
        }
        
        return txDict
    }
    
    private func applyServerSyncResult(_ result: SyncPurchaseResponse) async {
        if result.success {
            print("[购买同步] 同步成功! is_pro=\(result.isPro), pro_type=\(result.proType ?? "nil")")
            await MainActor.run {
                AuthService.shared.isPro = result.isPro
            }
        } else {
            print("[购买同步] 同步失败: \(result.message)")
        }
    }
    
    /// 同步指定交易到服务器，解决 currentEntitlements 无法覆盖延后生效订阅切换交易的问题
    func syncTransactionsToServer(_ transactions: [Transaction]) async {
        guard AuthService.shared.isLoggedIn, AuthService.shared.token != nil else {
            print("[购买同步] 用户未登录，跳过指定交易同步")
            return
        }
        
        let payloads = transactions
            .filter { productIDs.contains($0.productID) }
            .map { buildTransactionPayload(from: $0) }
        
        guard !payloads.isEmpty else {
            print("[购买同步] 指定交易中没有 JobPal 商品，跳过")
            return
        }
        
        print("[购买同步] 开始同步指定交易，共 \(payloads.count) 条")
        
        do {
            let result = try await sendPurchasesToServer(transactions: payloads)
            await applyServerSyncResult(result)
        } catch {
            print("[购买同步] 指定交易同步出错: \(error)")
        }
    }
    
    /// 同步购买信息到服务器
    func syncPurchasesToServer() async {
        // 检查用户是否已登录
        guard AuthService.shared.isLoggedIn, AuthService.shared.token != nil else {
            print("[购买同步] 用户未登录，跳过同步")
            return
        }
        
        print("[购买同步] 开始同步购买信息到服务器...")
        
        // 收集所有当前有效的交易
        var transactions: [[String: Any]] = []
        
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try checkVerified(result)
                
                // 只处理我们的产品
                if productIDs.contains(transaction.productID) {
                    transactions.append(buildTransactionPayload(from: transaction))
                    print("[购买同步] 收集交易: \(transaction.productID)")
                }
            } catch {
                print("[购买同步] 验证交易失败: \(error)")
            }
        }
        
        if transactions.isEmpty {
            print("[购买同步] 没有需要同步的交易")
            return
        }
        
        print("[购买同步] 共收集 \(transactions.count) 个交易，开始上传...")
        
        // 发送到服务器
        do {
            let result = try await sendPurchasesToServer(transactions: transactions)
            await applyServerSyncResult(result)
        } catch {
            print("[购买同步] 同步出错: \(error)")
        }
    }
    
    /// 发送购买信息到服务器
    private func sendPurchasesToServer(transactions: [[String: Any]]) async throws -> SyncPurchaseResponse {
        let apiBase = "http://120.55.96.42:8000/api"
        let url = URL(string: "\(apiBase)/payment/apple/sync-purchase")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        if let token = AuthService.shared.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        let body: [String: Any] = ["transactions": transactions]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StoreError.syncFailed
        }
        
        if httpResponse.statusCode != 200 {
            print("[购买同步] 服务器返回错误: \(httpResponse.statusCode)")
            if let responseStr = String(data: data, encoding: .utf8) {
                print("[购买同步] 响应内容: \(responseStr)")
            }
            throw StoreError.syncFailed
        }
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(SyncPurchaseResponse.self, from: data)
    }
}

// MARK: - Sync Response Model
struct SyncPurchaseResponse: Codable {
    let success: Bool
    let message: String
    let isPro: Bool
    let proType: String?
    let proExpireAt: String?
    let syncedTransactions: Int
}

// MARK: - Store Errors
enum StoreError: Error, LocalizedError {
    case failedVerification
    case productNotFound
    case purchaseFailed
    case syncFailed
    
    var errorDescription: String? {
        switch self {
        case .failedVerification:
            return "交易验证失败"
        case .productNotFound:
            return "产品未找到"
        case .purchaseFailed:
            return "购买失败"
        case .syncFailed:
            return "同步购买信息失败"
        }
    }
}

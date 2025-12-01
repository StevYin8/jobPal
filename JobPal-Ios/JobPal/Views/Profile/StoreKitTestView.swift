import SwiftUI
import StoreKit

struct StoreKitTestView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    var body: some View {
        NavigationView {
            List {
                Section("产品信息") {
                    if dataManager.storeKitManager?.isLoading == true {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("加载产品中...")
                                .foregroundColor(.gray)
                        }
                    } else if let products = dataManager.storeKitManager?.products, !products.isEmpty {
                        ForEach(products, id: \.id) { product in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(product.displayName)
                                    .font(.headline)
                                Text("ID: \(product.id)")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Text("价格: \(product.displayPrice)")
                                    .font(.subheadline)
                                    .foregroundColor(.blue)
                                Text(product.description)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    } else {
                        Text("未找到产品")
                            .foregroundColor(.gray)
                    }
                }
                
                Section("购买状态") {
                    HStack {
                        Text("终身Pro版状态:")
                        Spacer()
                        Text(dataManager.storeKitManager?.hasLifetimePro == true ? "已购买" : "未购买")
                            .foregroundColor(dataManager.storeKitManager?.hasLifetimePro == true ? .green : .red)
                    }
                    
                    HStack {
                        Text("订阅状态:")
                        Spacer()
                        Text(dataManager.isSubscriptionActive ? "已激活" : "未激活")
                            .foregroundColor(dataManager.isSubscriptionActive ? .green : .red)
                    }
                }
                
                Section("操作") {
                    Button("重新加载产品") {
                        Task {
                            await dataManager.storeKitManager?.loadProducts()
                        }
                    }
                    
                    Button("购买终身Pro版") {
                        Task {
                            let success = await dataManager.storeKitManager?.purchaseLifetimePro() ?? false
                            await MainActor.run {
                                alertMessage = success ? "购买成功！" : "购买失败或取消"
                                showingAlert = true
                            }
                        }
                    }
                    .disabled(dataManager.storeKitManager?.isPurchasing == true)
                    
                    Button("恢复购买") {
                        Task {
                            let success = await dataManager.storeKitManager?.restorePurchases() ?? false
                            await MainActor.run {
                                alertMessage = success ? "恢复成功！" : "恢复失败"
                                showingAlert = true
                            }
                        }
                    }
                }
                
                Section("订阅切换测试") {
                    Button("切换到月度Pro版") {
                        Task {
                            let success = await dataManager.storeKitManager?.switchToMonthlyPro() ?? false
                            await MainActor.run {
                                alertMessage = success ? "切换到月度Pro版成功！" : "切换失败"
                                showingAlert = true
                            }
                        }
                    }
                    .disabled(dataManager.storeKitManager?.isPurchasing == true)
                    
                    Button("切换到季度Pro版") {
                        Task {
                            let success = await dataManager.storeKitManager?.switchToQuarterlyPro() ?? false
                            await MainActor.run {
                                alertMessage = success ? "切换到季度Pro版成功！" : "切换失败"
                                showingAlert = true
                            }
                        }
                    }
                    .disabled(dataManager.storeKitManager?.isPurchasing == true)
                    
                    Button("升级到终身Pro版") {
                        Task {
                            let success = await dataManager.storeKitManager?.upgradeToLifetimePro() ?? false
                            await MainActor.run {
                                alertMessage = success ? "升级到终身Pro版成功！" : "升级失败"
                                showingAlert = true
                            }
                        }
                    }
                    .disabled(dataManager.storeKitManager?.isPurchasing == true)
                }
                
                Section("真实取消订阅") {
                    Button("申请退款并取消订阅") {
                        Task {
                            let success = await dataManager.storeKitManager?.cancelCurrentSubscription() ?? false
                            await MainActor.run {
                                if success {
                                    alertMessage = "退款申请已提交，订阅将被取消"
                                } else {
                                    alertMessage = "退款申请失败或被取消"
                                }
                                showingAlert = true
                            }
                        }
                    }
                    .foregroundColor(.red)
                    
                    Button("前往App Store管理订阅") {
                        if let url = dataManager.storeKitManager?.getSubscriptionManagementURL() {
                            UIApplication.shared.open(url)
                        }
                    }
                    .foregroundColor(.blue)
                }
                
                Section("测试功能（仅本地状态）") {
                    Button("取消终身会员订阅（本地）") {
                        Task {
                            await dataManager.storeKitManager?.cancelLifetimeProForTesting()
                            await MainActor.run {
                                alertMessage = "已取消终身会员订阅（仅本地状态）"
                                showingAlert = true
                            }
                        }
                    }
                    .foregroundColor(.orange)
                    
                    Button("取消所有订阅（本地）") {
                        Task {
                            await dataManager.storeKitManager?.cancelAllSubscriptionsForTesting()
                            await MainActor.run {
                                alertMessage = "已取消所有订阅（仅本地状态）"
                                showingAlert = true
                            }
                        }
                    }
                    .foregroundColor(.orange)
                }
                
                Section("错误信息") {
                    if let errorMessage = dataManager.storeKitManager?.errorMessage {
                        Text(errorMessage)
                            .foregroundColor(.red)
                    } else {
                        Text("无错误")
                            .foregroundColor(.gray)
                    }
                }
                
                Section("已购买产品") {
                    if let purchasedIDs = dataManager.storeKitManager?.purchasedProductIDs, !purchasedIDs.isEmpty {
                        ForEach(Array(purchasedIDs), id: \.self) { productID in
                            Text(productID)
                                .font(.caption)
                        }
                    } else {
                        Text("无已购买产品")
                            .foregroundColor(.gray)
                    }
                }
            }
            .navigationTitle("StoreKit 测试")
            .alert("提示", isPresented: $showingAlert) {
                Button("确定") { }
            } message: {
                Text(alertMessage)
            }
        }
    }
}

struct StoreKitTestView_Previews: PreviewProvider {
    static var previews: some View {
        StoreKitTestView()
            .environmentObject(DataManager())
    }
} 
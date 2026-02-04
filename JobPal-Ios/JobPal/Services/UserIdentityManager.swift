import Foundation
import Security

/// 管理匿名用户身份的单例类
/// 使用 Keychain 安全存储用户 ID，确保卸载重装后仍能保持身份
class UserIdentityManager {
    static let shared = UserIdentityManager()
    
    private let keychainKey = "JobPal_AnonymousUserID"
    private let serviceName = "com.jobpal.useridentity"
    
    /// 当前用户的匿名 ID
    var anonymousUserId: String {
        if let existingId = getFromKeychain() {
            return existingId
        }
        
        // 生成新的 UUID 并保存
        let newId = UUID().uuidString
        saveToKeychain(newId)
        return newId
    }
    
    /// 当前 App 版本号
    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    
    /// 当前 App Build 号
    var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
    
    private init() {}
    
    // MARK: - Request Headers
    
    /// 为请求添加认证头
    /// 优先级：Authorization (Bearer token) > X-User-Id
    /// 登录后使用 token 识别用户，未登录时使用设备 UUID
    func addAuthHeaders(to request: inout URLRequest) {
        // 1. 如果已登录，添加 Bearer token
        if let token = AuthService.shared.token, AuthService.shared.isLoggedIn {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        // 2. 始终添加 X-User-Id 作为 fallback
        request.setValue(anonymousUserId, forHTTPHeaderField: "X-User-Id")
        
        // 3. 添加 App 版本
        request.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
    }
    
    // MARK: - Keychain Operations
    
    private func saveToKeychain(_ value: String) {
        let data = value.data(using: .utf8)!
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: keychainKey,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        
        // 先删除已存在的
        SecItemDelete(query as CFDictionary)
        
        // 添加新的
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            print("⚠️ Failed to save user ID to Keychain: \(status)")
        }
    }
    
    private func getFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: keychainKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecSuccess,
           let data = result as? Data,
           let value = String(data: data, encoding: .utf8) {
            return value
        }
        
        return nil
    }
    
    /// 重置用户 ID（仅用于调试）
    func resetUserId() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: keychainKey
        ]
        SecItemDelete(query as CFDictionary)
    }
}

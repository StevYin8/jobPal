//
//  AuthService.swift
//  JobPal
//
//  Manages user authentication state and login/logout operations
//

import Foundation
import AuthenticationServices

class AuthService: ObservableObject {
    static let shared = AuthService()
    
    // MARK: - Storage Keys
    private let isLoggedInKey = "auth_is_logged_in"
    private let tokenKey = "auth_token"
    private let userIdKey = "auth_user_id"
    private let phoneKey = "auth_phone"
    private let nicknameKey = "auth_nickname"
    private let emailKey = "auth_email"
    private let appleUserIdKey = "auth_apple_user_id"
    private let isProKey = "auth_is_pro"
    private let deviceIdKey = "auth_device_id"
    
    // MARK: - Device ID (风控用)
    /// 获取设备ID，如果不存在则生成一个新的并持久化
    var deviceId: String {
        if let existingId = UserDefaults.standard.string(forKey: deviceIdKey) {
            return existingId
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: deviceIdKey)
        return newId
    }
    
    // MARK: - Published Properties
    @Published var isLoggedIn: Bool {
        didSet {
            UserDefaults.standard.set(isLoggedIn, forKey: isLoggedInKey)
        }
    }
    
    @Published var token: String? {
        didSet {
            if let token = token {
                UserDefaults.standard.set(token, forKey: tokenKey)
            } else {
                UserDefaults.standard.removeObject(forKey: tokenKey)
            }
        }
    }
    
    @Published var userId: Int? {
        didSet {
            if let userId = userId {
                UserDefaults.standard.set(userId, forKey: userIdKey)
            } else {
                UserDefaults.standard.removeObject(forKey: userIdKey)
            }
        }
    }
    
    @Published var phone: String? {
        didSet {
            if let phone = phone {
                UserDefaults.standard.set(phone, forKey: phoneKey)
            } else {
                UserDefaults.standard.removeObject(forKey: phoneKey)
            }
        }
    }
    
    @Published var nickname: String? {
        didSet {
            if let nickname = nickname {
                UserDefaults.standard.set(nickname, forKey: nicknameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: nicknameKey)
            }
        }
    }
    
    @Published var email: String? {
        didSet {
            if let email = email {
                UserDefaults.standard.set(email, forKey: emailKey)
            } else {
                UserDefaults.standard.removeObject(forKey: emailKey)
            }
        }
    }
    
    @Published var appleUserId: String? {
        didSet {
            if let appleUserId = appleUserId {
                UserDefaults.standard.set(appleUserId, forKey: appleUserIdKey)
            } else {
                UserDefaults.standard.removeObject(forKey: appleUserIdKey)
            }
        }
    }
    
    @Published var isPro: Bool {
        didSet {
            UserDefaults.standard.set(isPro, forKey: isProKey)
        }
    }
    
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    
    // MARK: - API Configuration
    private let apiBase = "http://120.55.96.42:8000/api"
    
    // MARK: - Initialization
    private init() {
        self.isLoggedIn = UserDefaults.standard.bool(forKey: isLoggedInKey)
        self.token = UserDefaults.standard.string(forKey: tokenKey)
        self.userId = UserDefaults.standard.object(forKey: userIdKey) as? Int
        self.phone = UserDefaults.standard.string(forKey: phoneKey)
        self.nickname = UserDefaults.standard.string(forKey: nicknameKey)
        self.email = UserDefaults.standard.string(forKey: emailKey)
        self.appleUserId = UserDefaults.standard.string(forKey: appleUserIdKey)
        self.isPro = UserDefaults.standard.bool(forKey: isProKey)
    }
    
    // MARK: - Display Name
    var displayName: String {
        if let nickname = nickname, !nickname.isEmpty {
            return nickname
        }
        return "user.default.name".localized
    }
    
    // MARK: - Check Phone Exists
    func checkPhoneExists(phone: String) async throws -> Bool {
        guard isValidPhone(phone) else {
            throw AuthError.invalidPhone
        }
        
        let url = URL(string: "\(apiBase)/auth/check-phone?phone=\(phone)")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.networkError
        }
        
        let result = try JSONDecoder().decode(CheckPhoneResponse.self, from: data)
        return result.exists
    }
    
    // MARK: - Send Verification Code
    func sendVerificationCode(phone: String) async throws {
        guard isValidPhone(phone) else {
            throw AuthError.invalidPhone
        }
        
        let url = URL(string: "\(apiBase)/auth/send-code")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(deviceId, forHTTPHeaderField: "X-Device-ID")  // 风控：携带设备指纹
        request.timeoutInterval = 10
        
        let body = ["phone": phone]
        request.httpBody = try JSONEncoder().encode(body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode == 429 {
            throw AuthError.rateLimited
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.sendCodeFailed
        }
    }
    
    // MARK: - Login with Verification Code
    func loginWithCode(phone: String, code: String) async throws {
        guard isValidPhone(phone) else {
            throw AuthError.invalidPhone
        }
        
        guard code.count == 6 else {
            throw AuthError.invalidCode
        }
        
        let url = URL(string: "\(apiBase)/auth/login")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        
        let body: [String: Any] = [
            "phone": phone,
            "code": code,
            "platform": "ios",
            "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.loginFailed
        }
        
        let loginResult = try JSONDecoder().decode(LoginResult.self, from: data)
        await handleLoginSuccess(loginResult)
    }
    
    // MARK: - Login with Password
    func loginWithPassword(phone: String, password: String) async throws {
        guard isValidPhone(phone) else {
            throw AuthError.invalidPhone
        }
        
        guard password.count >= 6 else {
            throw AuthError.invalidPassword
        }
        
        let url = URL(string: "\(apiBase)/auth/phone-login")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        
        let body: [String: Any] = [
            "phone": phone,
            "password": password,
            "platform": "ios",
            "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.loginFailed
        }
        
        let loginResult = try JSONDecoder().decode(LoginResult.self, from: data)
        await handleLoginSuccess(loginResult)
    }
    
    // MARK: - Register with Password
    func registerWithPassword(phone: String, password: String, nickname: String?, email: String?) async throws {
        guard isValidPhone(phone) else {
            throw AuthError.invalidPhone
        }
        
        guard password.count >= 6 else {
            throw AuthError.invalidPassword
        }
        
        let url = URL(string: "\(apiBase)/auth/phone-register")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        
        var body: [String: Any] = [
            "phone": phone,
            "password": password,
            "platform": "ios",
            "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        ]
        
        if let nickname = nickname, !nickname.isEmpty {
            body["nickname"] = nickname
        }
        if let email = email, !email.isEmpty {
            body["email"] = email
        }
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                if errorResponse.detail.contains("已注册") || errorResponse.detail.contains("请直接登录") {
                    throw AuthError.phoneAlreadyRegistered
                }
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.registerFailed
        }
        
        let loginResult = try JSONDecoder().decode(LoginResult.self, from: data)
        await handleLoginSuccess(loginResult)
    }
    
    // MARK: - Apple Sign In
    func handleAppleSignIn(credential: ASAuthorizationAppleIDCredential) async throws {
        let userIdentifier = credential.user
        let identityToken = credential.identityToken
        let authorizationCode = credential.authorizationCode
        
        // 获取用户信息（仅首次登录时有值）
        let fullName = credential.fullName
        let email = credential.email
        
        let url = URL(string: "\(apiBase)/auth/apple-login")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        
        var body: [String: Any] = [
            "apple_user_id": userIdentifier,
            "platform": "ios",
            "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        ]
        
        if let identityToken = identityToken,
           let tokenString = String(data: identityToken, encoding: .utf8) {
            body["identity_token"] = tokenString
        }
        
        if let authorizationCode = authorizationCode,
           let codeString = String(data: authorizationCode, encoding: .utf8) {
            body["authorization_code"] = codeString
        }
        
        if let givenName = fullName?.givenName {
            body["given_name"] = givenName
        }
        if let familyName = fullName?.familyName {
            body["family_name"] = familyName
        }
        if let email = email {
            body["email"] = email
        }
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.appleSignInFailed
        }
        
        let loginResult = try JSONDecoder().decode(LoginResult.self, from: data)
        
        // 保存 Apple User ID
        await MainActor.run {
            self.appleUserId = userIdentifier
        }
        
        await handleLoginSuccess(loginResult)
    }
    
    // MARK: - Handle Login Success
    @MainActor
    private func handleLoginSuccess(_ result: LoginResult) {
        self.isLoggedIn = true
        self.token = result.token
        self.userId = result.user_id
        self.phone = result.phone
        self.nickname = result.nickname
        self.email = result.email
        self.isPro = result.is_pro
        
        // 更新 UserProfileManager - 先清空再设置新值
        UserProfileManager.shared.userName = result.nickname ?? ""
        UserProfileManager.shared.userTitle = ""
        
        // 处理求职意向 - 从登录响应中获取
        if let intentionDetail = result.job_intention_detail {
            let intention = JobIntention(
                jobType: JobType(rawValue: intentionDetail.job_type ?? "full_time") ?? .fullTime,
                workCities: intentionDetail.work_cities ?? [],
                position: intentionDetail.position ?? "",
                salaryRange: SalaryRange(
                    min: intentionDetail.salary_min ?? 0,
                    max: intentionDetail.salary_max ?? 0
                ),
                industries: intentionDetail.industries ?? []
            )
            // 直接设置，不触发同步（因为数据来自服务器）
            UserProfileManager.shared.setJobIntention(intention, syncToServer: false)
        } else {
            // 如果服务器没有求职意向数据，清空本地
            UserProfileManager.shared.clearJobIntention(syncToServer: false)
        }
        
        self.errorMessage = nil
        
        // 发送登录成功通知，让 DataManager 从服务器加载数据
        NotificationCenter.default.post(name: .userDidLogin, object: nil)
    }
    
    // MARK: - Logout
    @MainActor
    func logout() {
        isLoggedIn = false
        token = nil
        userId = nil
        phone = nil
        nickname = nil
        email = nil
        appleUserId = nil
        isPro = false
        errorMessage = nil
        
        // 清空 UserProfileManager 的缓存
        UserProfileManager.shared.reset()
        
        // 发送登出通知
        NotificationCenter.default.post(name: .userDidLogout, object: nil)
    }
    
    // MARK: - Validation
    private func isValidPhone(_ phone: String) -> Bool {
        // 中国11位手机号验证
        let phoneRegex = "^1[3-9]\\d{9}$"
        let phonePredicate = NSPredicate(format: "SELF MATCHES %@", phoneRegex)
        return phonePredicate.evaluate(with: phone)
    }
    
    // MARK: - Change Password
    func changePassword(code: String, newPassword: String) async throws {
        guard let phone = self.phone else {
            throw AuthError.invalidPhone
        }
        
        guard let token = self.token else {
            throw AuthError.networkError
        }
        
        let url = URL(string: "\(apiBase)/auth/change-password")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        let body: [String: Any] = [
            "phone": phone,
            "code": code,
            "new_password": newPassword
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.serverError("修改密码失败")
        }
    }
    
    // MARK: - Update Nickname
    func updateNickname(_ newNickname: String) async throws {
        guard let token = self.token else {
            throw AuthError.networkError
        }
        
        let url = URL(string: "\(apiBase)/auth/user/profile")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        let body: [String: Any] = ["nickname": newNickname]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.serverError("更新用户名失败")
        }
        
        await MainActor.run {
            self.nickname = newNickname
            UserProfileManager.shared.userName = newNickname
        }
    }
    
    // MARK: - Update Email
    func updateEmail(_ newEmail: String?) async throws {
        guard let token = self.token else {
            throw AuthError.networkError
        }
        
        let url = URL(string: "\(apiBase)/auth/user/profile")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        let body: [String: Any] = ["email": newEmail ?? ""]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.serverError("更新邮箱失败")
        }
        
        await MainActor.run {
            self.email = newEmail
        }
    }
    
    // MARK: - Update Phone
    func updatePhone(newPhone: String, code: String) async throws {
        guard let token = self.token else {
            throw AuthError.networkError
        }
        
        guard isValidPhone(newPhone) else {
            throw AuthError.invalidPhone
        }
        
        guard code.count == 6 else {
            throw AuthError.invalidCode
        }
        
        let url = URL(string: "\(apiBase)/auth/update-phone")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        let body: [String: Any] = [
            "new_phone": newPhone,
            "code": code
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AuthError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw AuthError.serverError(errorResponse.detail)
            }
            throw AuthError.serverError("更新手机号失败")
        }
        
        await MainActor.run {
            self.phone = newPhone
        }
    }
}

// MARK: - Error Types
enum AuthError: LocalizedError {
    case invalidPhone
    case invalidCode
    case invalidPassword
    case networkError
    case rateLimited
    case sendCodeFailed
    case loginFailed
    case registerFailed
    case phoneAlreadyRegistered
    case appleSignInFailed
    case serverError(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidPhone:
            return "请输入正确的11位中国手机号"
        case .invalidCode:
            return "login.error.invalid.code".localized
        case .invalidPassword:
            return "login.error.invalid.password".localized
        case .networkError:
            return "login.error.network".localized
        case .rateLimited:
            return "login.error.rate.limited".localized
        case .sendCodeFailed:
            return "login.error.send.code.failed".localized
        case .loginFailed:
            return "login.error.login.failed".localized
        case .registerFailed:
            return "login.error.register.failed".localized
        case .phoneAlreadyRegistered:
            return "login.error.phone.registered".localized
        case .appleSignInFailed:
            return "login.error.apple.failed".localized
        case .serverError(let message):
            return message
        }
    }
}

// MARK: - Response Models
struct LoginResult: Codable {
    let success: Bool
    let message: String
    let user_id: Int
    let phone: String?
    let nickname: String?
    let email: String?
    let is_pro: Bool
    let token: String
    let job_intention_detail: JobIntentionDetail?
}

struct JobIntentionDetail: Codable {
    let job_type: String?
    let work_cities: [String]?
    let position: String?
    let salary_min: Int?
    let salary_max: Int?
    let custom_salary: String?
    let industries: [String]?
}

struct ErrorResponse: Codable {
    let detail: String
}

struct CheckPhoneResponse: Codable {
    let exists: Bool
    let phone: String
}


// MARK: - Notification Names
extension Notification.Name {
    static let userDidLogin = Notification.Name("userDidLogin")
    static let userDidLogout = Notification.Name("userDidLogout")
}

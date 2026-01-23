//
//  MandatoryLoginView.swift
//  JobPal
//
//  强制登录视图 - 用户必须登录才能使用 App
//

import SwiftUI
import AuthenticationServices

struct MandatoryLoginView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    
    let onLoginSuccess: (_ isNewUser: Bool) -> Void
    
    @State private var showPhoneLogin = false
    @State private var isAgreementChecked = false
    @State private var showAgreementAlert = false
    
    // 判断是否是网络错误
    private var isNetworkError: Bool {
        guard let msg = authService.errorMessage else { return false }
        return msg.contains("网络") || msg.contains("连接") || msg.contains("network") || msg.contains("Internet")
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                if showPhoneLogin {
                    MandatoryPhoneLoginView(
                        onBack: {
                            showPhoneLogin = false
                        },
                        onLoginSuccess: { isNewUser in
                            onLoginSuccess(isNewUser)
                        }
                    )
                } else {
                    loginSelectionView
                }
            }
        }
    }
    
    // MARK: - Login Selection View
    private var loginSelectionView: some View {
        VStack(spacing: 0) {
            Spacer()
            
            // App Logo
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: [Color(hex: "007AFF"), Color(hex: "AF52DE")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "briefcase.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.white)
            }
            .padding(.bottom, 24)
            
            // 标题
            Text("login.welcome.title".localized)
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(Color.primaryText)
                .padding(.bottom, 8)
            
            Text("login.welcome.subtitle".localized)
                .font(.system(size: 15))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
                .padding(.bottom, 40)
            
            // 错误信息（可点击关闭）
            if let errorMessage = authService.errorMessage {
                Button(action: {
                    withAnimation(.easeOut(duration: 0.2)) {
                        authService.errorMessage = nil
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 14))
                        Text(errorMessage)
                            .font(.system(size: 13))
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Color(hex: "FF3B30").opacity(0.6))
                    }
                    .foregroundColor(Color(hex: "FF3B30"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(hex: "FF3B30").opacity(0.1))
                    .cornerRadius(8)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            
            // Apple 登录按钮
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                handleAppleSignIn(result: result)
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            .cornerRadius(25)
            .disabled(!isAgreementChecked)
            .opacity(isAgreementChecked ? 1.0 : 0.6)
            .padding(.horizontal, 24)
            
            // 分隔线
            HStack {
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                    .frame(maxWidth: 80)
                
                Text("login.or".localized)
                    .font(.system(size: 13))
                    .foregroundColor(Color.tertiaryText)
                    .padding(.horizontal, 16)
                
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                    .frame(maxWidth: 80)
            }
            .padding(.vertical, 24)
            
            // 手机号登录按钮
            Button(action: {
                authService.errorMessage = nil
                showPhoneLogin = true
            }) {
                Text("login.phone.button".localized)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(hex: "007AFF"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color(hex: "E1F0FF"))
                    .cornerRadius(25)
            }
            .padding(.horizontal, 24)
            
            // 加载指示器
            if authService.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("login.loading".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(.top, 20)
            }
            
            Spacer()
            
            // 协议勾选
            agreementSection
                .padding(.bottom, 40)
        }
        .padding(.horizontal, 24)
        .alert("login.agreement.required.title".localized, isPresented: $showAgreementAlert) {
            Button("common.ok".localized, role: .cancel) { }
        } message: {
            Text("login.agreement.required.message".localized)
        }
        .onAppear {
            authService.errorMessage = nil
        }
        // 监听网络恢复，自动清除网络错误
        .onReceive(NotificationCenter.default.publisher(for: .networkDidReconnect)) { _ in
            if isNetworkError {
                withAnimation(.easeOut(duration: 0.2)) {
                    authService.errorMessage = nil
                }
            }
        }
    }
    
    // MARK: - Agreement Section
    private var agreementSection: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: {
                isAgreementChecked.toggle()
            }) {
                Image(systemName: isAgreementChecked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(isAgreementChecked ? Color(hex: "007AFF") : Color.tertiaryText)
            }
            
            (Text("login.agreement.prefix".localized)
                .foregroundColor(Color.tertiaryText)
            +
            Text("login.user.agreement".localized)
                .foregroundColor(Color(hex: "007AFF"))
            +
            Text("login.agreement.and".localized)
                .foregroundColor(Color.tertiaryText)
            +
            Text("login.privacy.policy".localized)
                .foregroundColor(Color(hex: "007AFF")))
                .font(.system(size: 12))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    
    // MARK: - Apple Sign In Handler
    private func handleAppleSignIn(result: Result<ASAuthorization, Error>) {
        if !isAgreementChecked {
            showAgreementAlert = true
            return
        }
        
        switch result {
        case .success(let authorization):
            if let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential {
                Task {
                    await MainActor.run {
                        authService.isLoading = true
                    }
                    do {
                        try await authService.handleAppleSignIn(credential: appleIDCredential)
                        await MainActor.run {
                            authService.isLoading = false
                            // Apple 登录成功，检查是否是新用户
                            let isNewUser = dataManager.jobs.isEmpty
                            onLoginSuccess(isNewUser)
                        }
                    } catch {
                        await MainActor.run {
                            authService.isLoading = false
                            authService.errorMessage = error.localizedDescription
                        }
                    }
                }
            }
        case .failure(let error):
            if (error as NSError).code != ASAuthorizationError.canceled.rawValue {
                authService.errorMessage = "login.error.apple.failed".localized
            }
        }
    }
}


// MARK: - Mandatory Phone Login View
struct MandatoryPhoneLoginView: View {
    let onBack: () -> Void
    let onLoginSuccess: (_ isNewUser: Bool) -> Void
    
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    
    @State private var phoneInput = ""
    @State private var passwordInput = ""
    @State private var passwordConfirmInput = ""
    @State private var verificationCode = ""
    @State private var isCodeMode = true
    @State private var isRegisterMode = false
    @State private var registerNickname = ""
    @State private var registerEmail = ""
    @State private var countdown = 0
    @State private var isAgreementChecked = false
    @State private var showAgreementAlert = false
    @State private var showPhoneExistsAlert = false
    @State private var isCodeVerified = false
    
    @State private var countdownTimer: Timer?
    
    // 用于判断是否是网络错误
    private var isNetworkError: Bool {
        guard let msg = authService.errorMessage else { return false }
        return msg.contains("网络") || msg.contains("连接") || msg.contains("network") || msg.contains("Internet")
    }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 错误信息（可点击关闭）
                    if let errorMessage = authService.errorMessage {
                        Button(action: {
                            withAnimation(.easeOut(duration: 0.2)) {
                                authService.errorMessage = nil
                            }
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.circle.fill")
                                    .font(.system(size: 14))
                                Text(errorMessage)
                                    .font(.system(size: 13))
                                    .multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(Color(hex: "FF3B30").opacity(0.6))
                            }
                            .foregroundColor(Color(hex: "FF3B30"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(hex: "FF3B30").opacity(0.1))
                            .cornerRadius(8)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.top, 16)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    
                    // 注册模式下的额外字段
                    if isRegisterMode {
                        nicknameField
                        emailField
                    }
                    
                    // 手机号输入
                    phoneField
                    
                    // 验证码输入
                    if isRegisterMode || isCodeMode {
                        codeField
                    }
                    
                    // 密码输入
                    if isRegisterMode || !isCodeMode {
                        passwordField
                    }
                    
                    // 确认密码
                    if isRegisterMode {
                        confirmPasswordField
                    }
                    
                    // 登录/注册按钮
                    submitButton
                    
                    // 切换验证码/密码登录
                    if !isRegisterMode {
                        toggleModeButton
                    }
                    
                    // 切换登录/注册
                    toggleRegisterButton
                    
                    Spacer(minLength: 40)
                    
                    // 协议勾选
                    agreementSection
                        .padding(.bottom, 40)
                }
                .padding(.horizontal, 24)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                    }
                }
            }
            .onAppear {
                authService.errorMessage = nil
            }
            .onDisappear {
                countdownTimer?.invalidate()
                authService.errorMessage = nil
            }
            // 监听网络恢复，自动清除网络错误
            .onReceive(NotificationCenter.default.publisher(for: .networkDidReconnect)) { _ in
                if isNetworkError {
                    withAnimation(.easeOut(duration: 0.2)) {
                        authService.errorMessage = nil
                    }
                }
            }
            // 监听输入变化，清除错误消息（提升用户体验）
            .onChange(of: phoneInput) { _ in
                if authService.errorMessage != nil && !authService.isLoading {
                    authService.errorMessage = nil
                }
            }
            .onChange(of: verificationCode) { newValue in
                // 保留原有的验证码改变逻辑
                if isRegisterMode && isCodeVerified && newValue != verificationCode {
                    isCodeVerified = false
                }
                // 清除错误消息
                if authService.errorMessage != nil && !authService.isLoading {
                    authService.errorMessage = nil
                }
            }
            .onChange(of: passwordInput) { _ in
                if authService.errorMessage != nil && !authService.isLoading {
                    authService.errorMessage = nil
                }
            }
            .alert("login.agreement.required.title".localized, isPresented: $showAgreementAlert) {
                Button("common.ok".localized, role: .cancel) { }
            } message: {
                Text("login.agreement.required.message".localized)
            }
            .alert("该手机号已注册", isPresented: $showPhoneExistsAlert) {
                Button("去登录", role: .cancel) {
                    resetToLoginMode()
                }
            } message: {
                Text("该手机号已经注册，请直接登录")
            }
        }
    }
    
    private var navigationTitle: String {
        if isRegisterMode {
            return "login.register.title".localized
        }
        return isCodeMode ? "login.code.title".localized : "login.password.title".localized
    }
    
    // MARK: - Form Fields
    
    private var nicknameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.nickname".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                Text("login.optional".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
            }
            
            TextField("login.nickname.placeholder".localized, text: $registerNickname)
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(UIColor.separator), lineWidth: 1)
                )
        }
        .padding(.top, 20)
    }
    
    private var emailField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.email".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                Text("login.optional".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
            }
            
            TextField("login.email.placeholder".localized, text: $registerEmail)
                .font(.system(size: 16))
                .keyboardType(.emailAddress)
                .autocapitalization(.none)
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(UIColor.separator), lineWidth: 1)
                )
        }
        .padding(.top, 16)
    }
    
    private var phoneField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.phone".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                if isRegisterMode {
                    Text("login.required".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "FF3B30"))
                }
            }
            
            HStack(spacing: 0) {
                Text("+86")
                    .font(.system(size: 16))
                    .foregroundColor(Color.primaryText)
                    .padding(.leading, 16)
                
                Rectangle()
                    .fill(Color(UIColor.separator))
                    .frame(width: 1, height: 24)
                    .padding(.horizontal, 12)
                
                TextField("login.phone.placeholder".localized, text: $phoneInput)
                    .font(.system(size: 16))
                    .keyboardType(.phonePad)
            }
            .frame(height: 50)
            .background(Color(UIColor.systemBackground))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color(UIColor.separator), lineWidth: 1)
            )
        }
        .padding(.top, isRegisterMode ? 16 : 20)
    }
    
    private var codeField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.code".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                if isRegisterMode {
                    Text("login.required".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "FF3B30"))
                }
            }
            
            HStack(spacing: 12) {
                HStack {
                    TextField("login.code.placeholder".localized, text: $verificationCode)
                        .font(.system(size: 16))
                        .keyboardType(.numberPad)
                        .disabled(isRegisterMode && isCodeVerified)
                        .onChange(of: verificationCode) { _ in
                            if isRegisterMode && isCodeVerified {
                                isCodeVerified = false
                            }
                        }
                    
                    if isRegisterMode && isCodeVerified {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(Color(hex: "34C759"))
                            .font(.system(size: 20))
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isRegisterMode && isCodeVerified ? Color(hex: "34C759") : Color(UIColor.separator), lineWidth: 1)
                )
                
                Button(action: {
                    if isRegisterMode {
                        if countdown > 0 {
                            return
                        } else if verificationCode.count == 6 && !isCodeVerified {
                            verifyCode()
                        } else {
                            sendCode()
                        }
                    } else {
                        sendCode()
                    }
                }) {
                    Text(getCodeButtonText())
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(getCodeButtonTextColor())
                        .padding(.horizontal, 16)
                        .frame(height: 50)
                        .background(getCodeButtonBackground())
                        .cornerRadius(10)
                }
                .disabled(getCodeButtonDisabled())
            }
            
            if !isRegisterMode {
                Text("login.auto.register.hint".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
                    .padding(.top, 8)
            }
        }
        .padding(.top, 16)
    }
    
    private var passwordField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.password".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                if isRegisterMode {
                    Text("login.required".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "FF3B30"))
                }
            }
            
            SecureField(isRegisterMode ? "login.password.set.placeholder".localized : "login.password.placeholder".localized, text: $passwordInput)
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(UIColor.separator), lineWidth: 1)
                )
            
            if isRegisterMode {
                VStack(alignment: .leading, spacing: 4) {
                    Text("密码要求：")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                    
                    passwordRequirementRow("至少8个字符", isMet: passwordInput.count >= 8)
                    passwordRequirementRow("至少一个大写字母", isMet: passwordInput.range(of: "[A-Z]", options: .regularExpression) != nil)
                    passwordRequirementRow("至少一个数字", isMet: passwordInput.range(of: "[0-9]", options: .regularExpression) != nil)
                    passwordRequirementRow("至少一个特殊字符", isMet: passwordInput.range(of: "[!@#$%^&*(),.?\":{}|<>\\[\\]\\-_=+;'\\\\`~]", options: .regularExpression) != nil)
                }
                .padding(.top, 8)
            }
        }
        .padding(.top, 16)
    }
    
    private var confirmPasswordField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("login.password.confirm".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                Text("login.required".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "FF3B30"))
            }
            
            SecureField("login.password.confirm.placeholder".localized, text: $passwordConfirmInput)
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(UIColor.separator), lineWidth: 1)
                )
            
            if !passwordConfirmInput.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: passwordInput == passwordConfirmInput ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(passwordInput == passwordConfirmInput ? Color(hex: "34C759") : Color(hex: "FF3B30"))
                        .font(.system(size: 12))
                    Text(passwordInput == passwordConfirmInput ? "密码匹配" : "密码不匹配")
                        .font(.system(size: 12))
                        .foregroundColor(passwordInput == passwordConfirmInput ? Color(hex: "34C759") : Color(hex: "FF3B30"))
                }
                .padding(.top, 4)
            }
        }
        .padding(.top, 16)
    }
    
    private var submitButton: some View {
        Button(action: handleSubmit) {
            HStack(spacing: 8) {
                if authService.isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                }
                Text(authService.isLoading ? "login.processing".localized : (isRegisterMode ? "login.register.button".localized : "login.submit.button".localized))
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                Group {
                    if authService.isLoading || !isSubmitEnabled {
                        Color.gray
                    } else {
                        LinearGradient(
                            gradient: Gradient(colors: [Color(hex: "007AFF"), Color(hex: "0056CC")]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                }
            )
            .cornerRadius(25)
            .shadow(color: (authService.isLoading || !isSubmitEnabled) ? .clear : Color(hex: "007AFF").opacity(0.3), radius: 8, x: 0, y: 4)
        }
        .disabled(authService.isLoading || !isSubmitEnabled)
        .padding(.top, 32)
    }
    
    private var toggleModeButton: some View {
        Button(action: {
            isCodeMode.toggle()
            authService.errorMessage = nil
            verificationCode = ""
            passwordInput = ""
        }) {
            Text(isCodeMode ? "login.use.password".localized : "login.use.code".localized)
                .font(.system(size: 14))
                .foregroundColor(Color(hex: "007AFF"))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }
    
    private var toggleRegisterButton: some View {
        HStack(spacing: 4) {
            Text(isRegisterMode ? "login.has.account".localized : "login.no.account".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
            
            Button(action: {
                isRegisterMode.toggle()
                authService.errorMessage = nil
                if !isRegisterMode {
                    resetToLoginMode()
                }
                verificationCode = ""
                passwordInput = ""
                countdown = 0
                countdownTimer?.invalidate()
            }) {
                Text(isRegisterMode ? "login.go.login".localized : "login.go.register".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: "007AFF"))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
    }
    
    private var agreementSection: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: {
                isAgreementChecked.toggle()
            }) {
                Image(systemName: isAgreementChecked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(isAgreementChecked ? Color(hex: "007AFF") : Color.tertiaryText)
            }
            
            (Text("login.agreement.prefix".localized)
                .foregroundColor(Color.tertiaryText)
            +
            Text("login.user.agreement".localized)
                .foregroundColor(Color(hex: "007AFF"))
            +
            Text("login.agreement.and".localized)
                .foregroundColor(Color.tertiaryText)
            +
            Text("login.privacy.policy".localized)
                .foregroundColor(Color(hex: "007AFF")))
                .font(.system(size: 12))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    
    // MARK: - Helper Methods
    
    private var isSubmitEnabled: Bool {
        if isRegisterMode {
            return isCodeVerified && isPasswordValid && passwordInput == passwordConfirmInput && isAgreementChecked
        } else if isCodeMode {
            return !phoneInput.isEmpty && verificationCode.count == 6 && isAgreementChecked
        } else {
            return !phoneInput.isEmpty && !passwordInput.isEmpty && isAgreementChecked
        }
    }
    
    private var isPasswordValid: Bool {
        return passwordInput.count >= 8 &&
               passwordInput.range(of: "[A-Z]", options: .regularExpression) != nil &&
               passwordInput.range(of: "[0-9]", options: .regularExpression) != nil &&
               passwordInput.range(of: "[!@#$%^&*(),.?\":{}|<>\\[\\]\\-_=+;'\\\\`~]", options: .regularExpression) != nil
    }
    
    private func passwordRequirementRow(_ text: String, isMet: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 12))
                .foregroundColor(isMet ? Color(hex: "34C759") : Color.tertiaryText)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(isMet ? Color(hex: "34C759") : Color.tertiaryText)
        }
    }
    
    private func resetToLoginMode() {
        registerNickname = ""
        registerEmail = ""
        passwordConfirmInput = ""
        isCodeMode = true
        isCodeVerified = false
        countdown = 0
        countdownTimer?.invalidate()
        authService.errorMessage = nil
    }
    
    private func getCodeButtonText() -> String {
        if countdown > 0 {
            return "\(countdown)s"
        }
        if isRegisterMode && verificationCode.count == 6 && !isCodeVerified {
            return "login.verify.code".localized
        }
        return "login.send.code".localized
    }
    
    private func getCodeButtonTextColor() -> Color {
        if countdown > 0 || (phoneInput.count != 11) {
            return Color.tertiaryText
        }
        if isRegisterMode && verificationCode.count == 6 && !isCodeVerified {
            return .white
        }
        return Color(hex: "007AFF")
    }
    
    private func getCodeButtonBackground() -> Color {
        if countdown > 0 || (phoneInput.count != 11) {
            return Color(UIColor.systemGray5)
        }
        if isRegisterMode && verificationCode.count == 6 && !isCodeVerified {
            return Color(hex: "007AFF")
        }
        return Color(hex: "E1F0FF")
    }
    
    private func getCodeButtonDisabled() -> Bool {
        if countdown > 0 {
            return true
        }
        if isRegisterMode && verificationCode.count == 6 && !isCodeVerified {
            return false
        }
        return phoneInput.count != 11
    }
    
    // MARK: - Actions
    
    private func sendCode() {
        guard phoneInput.count == 11 else {
            authService.errorMessage = "请输入正确的11位手机号"
            return
        }
        
        Task {
            do {
                try await authService.sendVerificationCode(phone: phoneInput)
                await MainActor.run {
                    countdown = 60
                    startCountdown()
                }
            } catch {
                await MainActor.run {
                    authService.errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func verifyCode() {
        guard verificationCode.count == 6 else {
            authService.errorMessage = "请输入6位验证码"
            return
        }
        
        // 注册模式下验证验证码
        isCodeVerified = true
    }
    
    private func startCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            if countdown > 0 {
                countdown -= 1
            } else {
                timer.invalidate()
            }
        }
    }
    
    private func handleSubmit() {
        if !isAgreementChecked {
            showAgreementAlert = true
            return
        }
        
        Task {
            await MainActor.run {
                authService.isLoading = true
            }
            
            do {
                if isRegisterMode {
                    // 注册
                    try await authService.registerWithPassword(
                        phone: phoneInput,
                        password: passwordInput,
                        nickname: registerNickname.isEmpty ? nil : registerNickname,
                        email: registerEmail.isEmpty ? nil : registerEmail
                    )
                    await MainActor.run {
                        authService.isLoading = false
                        onLoginSuccess(true) // 新注册用户
                    }
                } else if isCodeMode {
                    // 验证码登录
                    try await authService.loginWithCode(phone: phoneInput, code: verificationCode)
                    await MainActor.run {
                        authService.isLoading = false
                        onLoginSuccess(false) // 老用户
                    }
                } else {
                    // 密码登录
                    try await authService.loginWithPassword(phone: phoneInput, password: passwordInput)
                    await MainActor.run {
                        authService.isLoading = false
                        onLoginSuccess(false) // 老用户
                    }
                }
            } catch AuthError.phoneAlreadyRegistered {
                await MainActor.run {
                    authService.isLoading = false
                    showPhoneExistsAlert = true
                }
            } catch {
                await MainActor.run {
                    authService.isLoading = false
                    authService.errorMessage = error.localizedDescription
                }
            }
        }
    }
}

#Preview {
    MandatoryLoginView(onLoginSuccess: { _ in })
        .environmentObject(DataManager())
}

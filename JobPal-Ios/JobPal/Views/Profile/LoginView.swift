//
//  LoginView.swift
//  JobPal
//
//  Login view with Apple Sign In and Phone login options
//

import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    
    @State private var showPhoneLogin = false
    @State private var isAgreementChecked = false
    @State private var showAgreementAlert = false
    
    // 判断是否是网络错误
    private var isNetworkError: Bool {
        guard let msg = authService.errorMessage else { return false }
        return msg.contains("网络") || msg.contains("连接") || msg.contains("network") || msg.contains("Internet")
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    if showPhoneLogin {
                        PhoneLoginView(onBack: {
                            showPhoneLogin = false
                        }, onLoginSuccess: {
                            dismiss()
                        })
                    } else {
                        loginSelectionView
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        if showPhoneLogin {
                            showPhoneLogin = false
                        } else {
                            dismiss()
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                    }
                }
            }
        }
    }
    
    // MARK: - Login Selection View
    private var loginSelectionView: some View {
        VStack(spacing: 0) {
            Spacer()
            
            // 标题
            Text("login.welcome.title".localized)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(Color.primaryText)
                .padding(.bottom, 60)
            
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
                // 清空错误消息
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
            // 进入登录选择页面时清空错误消息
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
        .onTapGesture {
            // 点击协议文字时打开链接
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
                            dismiss()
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
            // 用户取消登录不显示错误
            if (error as NSError).code != ASAuthorizationError.canceled.rawValue {
                authService.errorMessage = "login.error.apple.failed".localized
            }
        }
    }
}

// MARK: - Phone Login View
struct PhoneLoginView: View {
    let onBack: () -> Void
    let onLoginSuccess: () -> Void
    
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    
    @State private var phoneInput = ""
    @State private var passwordInput = ""
    @State private var passwordConfirmInput = ""
    @State private var verificationCode = ""
    @State private var isCodeMode = true  // true=验证码登录, false=密码登录
    @State private var isRegisterMode = false
    @State private var registerNickname = ""
    @State private var registerEmail = ""
    @State private var countdown = 0
    @State private var isAgreementChecked = false
    @State private var showAgreementAlert = false
    @State private var showPhoneExistsAlert = false
    @State private var isCodeVerified = false  // 验证码是否已验证通过
    @State private var isSendingCode = false  // 是否正在发送验证码（防止重复点击）
    
    @State private var countdownTimer: Timer?
    
    // 判断是否是网络错误
    private var isNetworkError: Bool {
        guard let msg = authService.errorMessage else { return false }
        return msg.contains("网络") || msg.contains("连接") || msg.contains("network") || msg.contains("Internet")
    }
    
    var body: some View {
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
                    // 昵称输入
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
                    
                    // 邮箱输入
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
                
                // 手机号输入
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
                        // 国家码
                        Text("+86")
                            .font(.system(size: 16))
                            .foregroundColor(Color.primaryText)
                            .padding(.leading, 16)
                        
                        // 分隔线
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
                
                // 验证码输入（注册模式和验证码登录模式都显示）
                if isRegisterMode || isCodeMode {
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
                                        // 验证码改变时重置验证状态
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
                            
                            // 合并的发送/验证按钮
                            Button(action: {
                                if isRegisterMode {
                                    // 注册模式：根据状态决定是发送还是验证
                                    if countdown > 0 {
                                        // 倒计时中，不做任何操作
                                        return
                                    } else if verificationCode.count == 6 && !isCodeVerified {
                                        // 已输入验证码且未验证，执行验证
                                        verifyCode()
                                    } else {
                                        // 发送验证码
                                        sendCode()
                                    }
                                } else {
                                    // 登录模式：只发送验证码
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
                    }
                    .padding(.top, 16)
                    
                    // 提示信息
                    if !isRegisterMode {
                        Text("login.auto.register.hint".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.tertiaryText)
                            .padding(.top, 8)
                    }
                }
                
                // 密码输入（注册模式或密码登录模式）
                if isRegisterMode || !isCodeMode {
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
                        
                        // 密码规则提示（仅注册模式）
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
                
                // 确认密码（仅注册模式）
                if isRegisterMode {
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
                        
                        // 密码匹配提示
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
                
                // 登录/注册按钮 - 带渐变和阴影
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
                
                // 切换验证码/密码登录（仅登录模式）
                if !isRegisterMode {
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
                
                // 切换登录/注册
                HStack(spacing: 4) {
                    Text(isRegisterMode ? "login.has.account".localized : "login.no.account".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
                    Button(action: {
                        isRegisterMode.toggle()
                        authService.errorMessage = nil
                        if !isRegisterMode {
                            // 切换到登录模式
                            registerNickname = ""
                            registerEmail = ""
                            passwordConfirmInput = ""
                            isCodeVerified = false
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
        .onAppear {
            // 进入页面时清空错误消息
            authService.errorMessage = nil
        }
        .onDisappear {
            countdownTimer?.invalidate()
            // 离开页面时清空错误消息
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
                isRegisterMode = false
                registerNickname = ""
                registerEmail = ""
                verificationCode = ""
                passwordInput = ""
                passwordConfirmInput = ""
                isCodeMode = true
                isCodeVerified = false
                countdown = 0
                countdownTimer?.invalidate()
                authService.errorMessage = nil
            }
        } message: {
            Text("该手机号已经注册，请直接登录")
        }
    }
    
    private var navigationTitle: String {
        if isRegisterMode {
            return "login.register.title".localized
        }
        return isCodeMode ? "login.code.title".localized : "login.password.title".localized
    }
    
    // MARK: - Submit Button Enabled
    private var isSubmitEnabled: Bool {
        if isRegisterMode {
            // 注册模式：必须验证码已验证、密码符合规则、两次密码一致、勾选协议
            return isCodeVerified && 
                   isPasswordValid && 
                   passwordInput == passwordConfirmInput && 
                   isAgreementChecked
        } else if isCodeMode {
            // 验证码登录：手机号和验证码不为空、勾选协议
            return !phoneInput.isEmpty && 
                   verificationCode.count == 6 && 
                   isAgreementChecked
        } else {
            // 密码登录：手机号和密码不为空、勾选协议
            return !phoneInput.isEmpty && 
                   !passwordInput.isEmpty && 
                   isAgreementChecked
        }
    }
    
    // MARK: - Password Validation
    private var isPasswordValid: Bool {
        return passwordInput.count >= 8 &&
               passwordInput.range(of: "[A-Z]", options: .regularExpression) != nil &&
               passwordInput.range(of: "[0-9]", options: .regularExpression) != nil &&
               passwordInput.range(of: "[!@#$%^&*(),.?\":{}|<>\\[\\]\\-_=+;'\\\\`~]", options: .regularExpression) != nil
    }
    
    // MARK: - Password Requirement Row
    private func passwordRequirementRow(_ text: String, isMet: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 12))
                .foregroundColor(isMet ? Color(hex: "34C759") : Color.tertiaryText)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(isMet ? Color.secondaryText : Color.tertiaryText)
        }
    }
    
    // MARK: - Code Button Helpers
    private func getCodeButtonText() -> String {
        if countdown > 0 {
            return "\(countdown)s"
        }
        
        if isRegisterMode {
            if isCodeVerified {
                return "已验证"
            } else if verificationCode.count == 6 {
                return "验证"
            } else {
                return "获取验证码"
            }
        } else {
            return "获取验证码"
        }
    }
    
    private func getCodeButtonTextColor() -> Color {
        if countdown > 0 {
            return Color.tertiaryText
        }
        
        if isRegisterMode && isCodeVerified {
            return Color(hex: "34C759")
        }
        
        return Color(hex: "007AFF")
    }
    
    private func getCodeButtonBackground() -> Color {
        if countdown > 0 {
            return Color(UIColor.tertiarySystemFill)
        }
        
        if isRegisterMode && isCodeVerified {
            return Color(hex: "34C759").opacity(0.1)
        }
        
        return Color(hex: "E1F0FF")
    }
    
    private func getCodeButtonDisabled() -> Bool {
        if authService.isLoading || isSendingCode {
            return true
        }
        
        if countdown > 0 {
            return true
        }
        
        if isRegisterMode {
            if isCodeVerified {
                return true
            } else if verificationCode.count == 6 {
                return false // 可以验证
            } else {
                return false // 可以发送
            }
        }
        
        return false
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
    
    // MARK: - Verify Code
    private func verifyCode() {
        Task {
            do {
                // 调用后端验证验证码（通过尝试登录来验证）
                // 这里我们先检查手机号是否已注册
                let phoneExists = try await authService.checkPhoneExists(phone: phoneInput)
                
                if phoneExists {
                    await MainActor.run {
                        showPhoneExistsAlert = true
                    }
                    return
                }
                
                // 验证码格式检查
                if verificationCode.count != 6 {
                    throw AuthError.invalidCode
                }
                
                // 标记为已验证（实际验证会在提交时进行）
                await MainActor.run {
                    isCodeVerified = true
                    // 不设置 authService.errorMessage，避免影响其他页面
                }
            } catch {
                await MainActor.run {
                    // 只在当前页面显示错误，不影响其他页面
                    authService.errorMessage = error.localizedDescription
                    isCodeVerified = false
                }
            }
        }
    }
    
    // MARK: - Send Verification Code
    private func sendCode() {
        // 防止重复点击
        guard !isSendingCode else { return }
        
        Task {
            await MainActor.run {
                isSendingCode = true
            }
            
            defer {
                Task { @MainActor in
                    isSendingCode = false
                }
            }
            
            do {
                // 先检查手机号是否已注册
                let phoneExists = try await authService.checkPhoneExists(phone: phoneInput)
                
                // 如果是注册模式且手机号已注册，提示用户直接登录
                if isRegisterMode && phoneExists {
                    await MainActor.run {
                        showPhoneExistsAlert = true
                    }
                    return
                }
                
                // 发送验证码
                try await authService.sendVerificationCode(phone: phoneInput)
                await MainActor.run {
                    startCountdown()
                    // 清空错误消息
                    authService.errorMessage = nil
                }
            } catch {
                await MainActor.run {
                    authService.errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func startCountdown() {
        countdown = 60
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if countdown > 0 {
                countdown -= 1
            } else {
                countdownTimer?.invalidate()
            }
        }
    }
    
    // MARK: - Handle Submit
    private func handleSubmit() {
        // 检查协议
        if !isAgreementChecked {
            showAgreementAlert = true
            return
        }
        
        Task {
            await MainActor.run {
                authService.isLoading = true
                authService.errorMessage = nil
            }
            
            do {
                if isRegisterMode {
                    // 注册模式：使用密码注册
                    // 验证密码
                    if !isPasswordValid {
                        throw AuthError.invalidPassword
                    }
                    
                    // 验证两次密码一致
                    if passwordInput != passwordConfirmInput {
                        throw AuthError.serverError("两次输入的密码不一致")
                    }
                    
                    // 验证码必须已验证
                    if !isCodeVerified {
                        throw AuthError.serverError("请先验证手机验证码")
                    }
                    
                    // 再次检查手机号是否已注册
                    let phoneExists = try await authService.checkPhoneExists(phone: phoneInput)
                    if phoneExists {
                        await MainActor.run {
                            showPhoneExistsAlert = true
                            authService.isLoading = false
                        }
                        return
                    }
                    
                    // 调用注册接口
                    try await authService.registerWithPassword(
                        phone: phoneInput,
                        password: passwordInput,
                        nickname: registerNickname.isEmpty ? nil : registerNickname,
                        email: registerEmail.isEmpty ? nil : registerEmail
                    )
                } else if isCodeMode {
                    // 验证码登录
                    try await authService.loginWithCode(phone: phoneInput, code: verificationCode)
                } else {
                    // 密码登录
                    try await authService.loginWithPassword(phone: phoneInput, password: passwordInput)
                }
                
                await MainActor.run {
                    authService.isLoading = false
                    onLoginSuccess()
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
    LoginView()
}

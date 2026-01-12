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
    
    @State private var showPhoneLogin = false
    @State private var isAgreementChecked = false
    @State private var showAgreementAlert = false
    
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
            
            // 错误信息
            if let errorMessage = authService.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "FF3B30"))
                    .padding(.bottom, 16)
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
    
    @State private var countdownTimer: Timer?
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // 错误信息 - 带图标和背景
                if let errorMessage = authService.errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 14))
                        Text(errorMessage)
                            .font(.system(size: 13))
                    }
                    .foregroundColor(Color(hex: "FF3B30"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "FF3B30").opacity(0.1))
                    .cornerRadius(8)
                    .padding(.top, 16)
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
                
                // 验证码或密码输入
                if !isRegisterMode && isCodeMode {
                    // 验证码输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("login.code".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        
                        HStack(spacing: 12) {
                            TextField("login.code.placeholder".localized, text: $verificationCode)
                                .font(.system(size: 16))
                                .keyboardType(.numberPad)
                                .padding(.horizontal, 16)
                                .frame(height: 50)
                                .background(Color(UIColor.systemBackground))
                                .cornerRadius(10)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color(UIColor.separator), lineWidth: 1)
                                )
                            
                            Button(action: sendCode) {
                                Text(countdown > 0 ? "\(countdown)s" : "login.send.code".localized)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(countdown > 0 ? Color.tertiaryText : Color(hex: "007AFF"))
                                    .padding(.horizontal, 16)
                                    .frame(height: 50)
                                    .background(countdown > 0 ? Color(UIColor.tertiarySystemFill) : Color(hex: "E1F0FF"))
                                    .cornerRadius(10)
                            }
                            .disabled(countdown > 0 || authService.isLoading)
                        }
                    }
                    .padding(.top, 16)
                    
                    // 未注册自动注册提示
                    Text("login.auto.register.hint".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.top, 8)
                } else {
                    // 密码输入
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
                            if authService.isLoading {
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
                    .shadow(color: authService.isLoading ? .clear : Color(hex: "007AFF").opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .disabled(authService.isLoading)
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
                            registerNickname = ""
                            registerEmail = ""
                            passwordConfirmInput = ""
                            isCodeMode = true
                        } else {
                            isCodeMode = false
                            verificationCode = ""
                        }
                    }) {
                        Text(isRegisterMode ? "login.go.login".localized : "login.go.register".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color(hex: "007AFF"))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                
                Spacer(minLength: 40)
                
                // 协议勾选（仅登录模式）
                if !isRegisterMode {
                    agreementSection
                        .padding(.bottom, 40)
                }
            }
            .padding(.horizontal, 24)
        }
        .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            countdownTimer?.invalidate()
        }
        .alert("login.agreement.required.title".localized, isPresented: $showAgreementAlert) {
            Button("common.ok".localized, role: .cancel) { }
        } message: {
            Text("login.agreement.required.message".localized)
        }
    }
    
    private var navigationTitle: String {
        if isRegisterMode {
            return "login.register.title".localized
        }
        return isCodeMode ? "login.code.title".localized : "login.password.title".localized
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
    
    // MARK: - Send Verification Code
    private func sendCode() {
        Task {
            do {
                try await authService.sendVerificationCode(phone: phoneInput)
                await MainActor.run {
                    startCountdown()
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
        // 登录模式下检查协议
        if !isRegisterMode && !isAgreementChecked {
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
                    // 验证确认密码
                    if passwordInput != passwordConfirmInput {
                        throw AuthError.serverError("login.error.password.mismatch".localized)
                    }
                    try await authService.registerWithPassword(
                        phone: phoneInput,
                        password: passwordInput,
                        nickname: registerNickname.isEmpty ? nil : registerNickname,
                        email: registerEmail.isEmpty ? nil : registerEmail
                    )
                } else if isCodeMode {
                    try await authService.loginWithCode(phone: phoneInput, code: verificationCode)
                } else {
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
                    
                    // 如果手机号已注册，自动切换到登录模式
                    if case AuthError.phoneAlreadyRegistered = error {
                        isRegisterMode = false
                        passwordConfirmInput = ""
                        registerNickname = ""
                        registerEmail = ""
                    }
                }
            }
        }
    }
}

#Preview {
    LoginView()
}

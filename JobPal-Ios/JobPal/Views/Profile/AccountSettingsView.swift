import SwiftUI

struct AccountSettingsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject private var authService = AuthService.shared
    
    @State private var showingChangePassword = false
    @State private var showingLogoutAlert = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 用户头像和名称
                userHeaderSection
                
                // 基本信息
                VStack(alignment: .leading, spacing: 8) {
                    Text("account.settings.basic.info".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.leading, 16)
                    
                    VStack(spacing: 0) {
                        AccountInfoRow(
                            title: "account.settings.username".localized,
                            value: authService.nickname ?? "account.settings.not.set".localized
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 联系方式
                VStack(alignment: .leading, spacing: 8) {
                    Text("account.settings.contact.info".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.leading, 16)
                    
                    VStack(spacing: 0) {
                        AccountInfoRow(
                            title: "account.settings.phone".localized,
                            value: maskedPhone
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        AccountInfoRow(
                            title: "account.settings.email".localized,
                            value: authService.email ?? "account.settings.not.set".localized,
                            valueColor: authService.email == nil ? Color.tertiaryText : Color.primaryText
                        )
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 安全设置
                VStack(alignment: .leading, spacing: 8) {
                    Text("account.settings.security".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                        .padding(.leading, 16)
                    
                    VStack(spacing: 0) {
                        Button(action: {
                            showingChangePassword = true
                        }) {
                            HStack {
                                Text("account.settings.change.password".localized)
                                    .font(.system(size: 16))
                                    .foregroundColor(Color.primaryText)
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.tertiaryText)
                            }
                            .padding(16)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 退出登录
                Button(action: {
                    showingLogoutAlert = true
                }) {
                    Text("login.logout".localized)
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "FF3B30"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                
                Text("profile.complete.info.hint".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
                    .padding(.top, 8)
                
                Spacer()
            }
            .padding(.top, 16)
        }
        .background(Color.background.ignoresSafeArea())
        .navigationBarTitle("account.settings.title".localized, displayMode: .inline)
        .sheet(isPresented: $showingChangePassword) {
            ChangePasswordView()
        }
        .alert("login.logout.confirm.title".localized, isPresented: $showingLogoutAlert) {
            Button("common.cancel".localized, role: .cancel) { }
            Button("login.logout".localized, role: .destructive) {
                authService.logout()
                dismiss()
            }
        } message: {
            Text("login.logout.confirm.message".localized)
        }
    }
    
    // 用户头像和名称
    private var userHeaderSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: "E1F0FF"))
                    .frame(width: 80, height: 80)
                
                Text(String((authService.nickname ?? "U").prefix(1)))
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(Color.secondaryAccent)
            }
            .overlay(
                Circle()
                    .stroke(Color(hex: "C7E2FF"), lineWidth: 3)
            )
            
            Text(authService.nickname ?? "account.settings.not.set".localized)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "34C759"))
                
                Text("login.status.logged.in".localized)
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "34C759"))
            }
        }
        .padding(.vertical, 20)
    }
    
    // 脱敏手机号
    private var maskedPhone: String {
        guard let phone = authService.phone, phone.count >= 7 else {
            return "account.settings.not.set".localized
        }
        let start = phone.prefix(3)
        let end = phone.suffix(4)
        return "\(start)****\(end)"
    }
}

// 账号信息行
struct AccountInfoRow: View {
    var title: String
    var value: String
    var valueColor: Color = Color.primaryText
    
    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(Color.primaryText)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 15))
                .foregroundColor(valueColor)
            
            Image(systemName: "chevron.right")
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
                .padding(.leading, 4)
        }
        .padding(16)
    }
}

// 修改密码页面
struct ChangePasswordView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject private var authService = AuthService.shared
    
    @State private var verificationCode = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isCodeSent = false
    @State private var countdown = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showSuccessAlert = false
    
    // 密码显示/隐藏
    @State private var showNewPassword = false
    @State private var showConfirmPassword = false
    
    // 密码验证状态
    private var hasMinLength: Bool { newPassword.count >= 8 }
    private var hasUppercase: Bool { newPassword.range(of: "[A-Z]", options: .regularExpression) != nil }
    private var hasNumber: Bool { newPassword.range(of: "[0-9]", options: .regularExpression) != nil }
    private var hasSpecialChar: Bool { newPassword.range(of: "[!@#$%^&*(),.?\":{}|<>\\[\\]\\-_=+;'\\\\`~]", options: .regularExpression) != nil }
    private var passwordsMatch: Bool { !newPassword.isEmpty && newPassword == confirmPassword }
    private var isPasswordValid: Bool { hasMinLength && hasUppercase && hasNumber && hasSpecialChar }
    private var canSubmit: Bool { verificationCode.count == 6 && isPasswordValid && passwordsMatch && !isLoading }
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // 提示信息
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(Color.secondaryAccent)
                        
                        Text("change.password.hint".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(4)
                    }
                    .padding(16)
                    .background(Color(hex: "E1F0FF"))
                    .cornerRadius(12)
                    
                    // 验证码输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("change.password.verification.code".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        HStack(spacing: 12) {
                            TextField("change.password.enter.code".localized, text: $verificationCode)
                                .keyboardType(.numberPad)
                                .padding()
                                .background(Color.tertiaryBackground)
                                .cornerRadius(8)
                                .onChange(of: verificationCode) { newValue in
                                    if newValue.count > 6 {
                                        verificationCode = String(newValue.prefix(6))
                                    }
                                }
                            
                            Button(action: sendCode) {
                                Text(countdown > 0 ? "\(countdown)s" : "change.password.send.code".localized)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(countdown > 0 ? Color.gray : Color.secondaryAccent)
                                    .cornerRadius(8)
                            }
                            .disabled(countdown > 0 || isLoading)
                        }
                    }
                    
                    // 新密码输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("change.password.new.password".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        HStack {
                            if showNewPassword {
                                TextField("change.password.enter.new".localized, text: $newPassword)
                            } else {
                                SecureField("change.password.enter.new".localized, text: $newPassword)
                            }
                            
                            Button(action: { showNewPassword.toggle() }) {
                                Image(systemName: showNewPassword ? "eye.slash" : "eye")
                                    .foregroundColor(Color.tertiaryText)
                            }
                        }
                        .padding()
                        .background(Color.tertiaryBackground)
                        .cornerRadius(8)
                    }
                    
                    // 密码要求提示
                    VStack(alignment: .leading, spacing: 8) {
                        Text("change.password.requirements".localized)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        PasswordRequirementRow(
                            text: "change.password.req.length".localized,
                            isMet: hasMinLength
                        )
                        PasswordRequirementRow(
                            text: "change.password.req.uppercase".localized,
                            isMet: hasUppercase
                        )
                        PasswordRequirementRow(
                            text: "change.password.req.number".localized,
                            isMet: hasNumber
                        )
                        PasswordRequirementRow(
                            text: "change.password.req.special".localized,
                            isMet: hasSpecialChar
                        )
                    }
                    .padding(12)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(8)
                    
                    // 确认密码输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("change.password.confirm.password".localized)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.secondaryText)
                        
                        HStack {
                            if showConfirmPassword {
                                TextField("change.password.enter.confirm".localized, text: $confirmPassword)
                            } else {
                                SecureField("change.password.enter.confirm".localized, text: $confirmPassword)
                            }
                            
                            Button(action: { showConfirmPassword.toggle() }) {
                                Image(systemName: showConfirmPassword ? "eye.slash" : "eye")
                                    .foregroundColor(Color.tertiaryText)
                            }
                        }
                        .padding()
                        .background(Color.tertiaryBackground)
                        .cornerRadius(8)
                        
                        // 密码匹配提示
                        if !confirmPassword.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: passwordsMatch ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundColor(passwordsMatch ? Color(hex: "34C759") : Color(hex: "FF3B30"))
                                
                                Text(passwordsMatch ? "change.password.match".localized : "change.password.not.match".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(passwordsMatch ? Color(hex: "34C759") : Color(hex: "FF3B30"))
                            }
                        }
                    }
                    
                    // 错误信息
                    if let error = errorMessage {
                        Text(error)
                            .font(.system(size: 14))
                            .foregroundColor(Color(hex: "FF3B30"))
                            .padding(.horizontal)
                    }
                    
                    // 提交按钮
                    Button(action: changePassword) {
                        HStack {
                            if isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            }
                            Text("change.password.submit".localized)
                                .font(.system(size: 16, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(canSubmit ? Color.secondaryAccent : Color.gray)
                        .cornerRadius(12)
                    }
                    .disabled(!canSubmit)
                    .padding(.top, 8)
                    
                    Spacer()
                }
                .padding(20)
            }
            .background(Color.background.ignoresSafeArea())
            .navigationBarTitle("change.password.title".localized, displayMode: .inline)
            .navigationBarItems(
                leading: Button("common.cancel".localized) {
                    dismiss()
                }
            )
            .alert("change.password.success.title".localized, isPresented: $showSuccessAlert) {
                Button("common.ok".localized) {
                    dismiss()
                }
            } message: {
                Text("change.password.success.message".localized)
            }
        }
    }
    
    private func sendCode() {
        guard let phone = authService.phone else { return }
        
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                try await authService.sendVerificationCode(phone: phone)
                await MainActor.run {
                    isCodeSent = true
                    countdown = 60
                    isLoading = false
                    startCountdown()
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
    
    private func startCountdown() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            if countdown > 0 {
                countdown -= 1
            } else {
                timer.invalidate()
            }
        }
    }
    
    private func changePassword() {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                try await authService.changePassword(code: verificationCode, newPassword: newPassword)
                await MainActor.run {
                    isLoading = false
                    showSuccessAlert = true
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
}

// 密码要求行
struct PasswordRequirementRow: View {
    var text: String
    var isMet: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isMet ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 14))
                .foregroundColor(isMet ? Color(hex: "34C759") : Color.tertiaryText)
            
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(isMet ? Color.primaryText : Color.tertiaryText)
        }
    }
}

struct AccountSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            AccountSettingsView()
        }
    }
}

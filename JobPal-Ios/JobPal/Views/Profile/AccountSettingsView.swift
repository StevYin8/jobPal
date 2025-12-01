import SwiftUI

struct AccountSettingsView: View {
    @State private var email = "zhang.san@example.com"
    @State private var phone = "186****5678"
    @State private var password = "••••••••"
    @State private var notificationEmail = true
    @State private var loginHistory = true
    
    @State private var showingChangeEmail = false
    @State private var showingChangePhone = false
    @State private var showingChangePassword = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 基本信息
                VStack(alignment: .leading, spacing: 8) {
                    Text("账号信息")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        SettingRow(
                            title: "邮箱",
                            value: email,
                            action: {
                                showingChangeEmail = true
                            }
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        SettingRow(
                            title: "手机号",
                            value: phone,
                            action: {
                                showingChangePhone = true
                            }
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        SettingRow(
                            title: "密码",
                            value: password,
                            action: {
                                showingChangePassword = true
                            }
                        )
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 安全设置
                VStack(alignment: .leading, spacing: 8) {
                    Text("安全设置")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        ToggleSettingRow(
                            title: "通过邮箱接收通知",
                            subtitle: "关键通知和安全警报将发送到您的邮箱",
                            isOn: $notificationEmail
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        ToggleSettingRow(
                            title: "记录登录历史",
                            subtitle: "检测到异常登录时发送通知",
                            isOn: $loginHistory
                        )
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 账号操作
                VStack(alignment: .leading, spacing: 8) {
                    Text("账号操作")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        SettingRow(
                            title: "导出账号数据",
                            value: "",
                            showArrow: true,
                            action: {
                                // 导出数据操作
                            }
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        SettingRow(
                            title: "删除账号",
                            value: "",
                            showArrow: true,
                            textColor: .red,
                            action: {
                                // 删除账号操作
                            }
                        )
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                Spacer()
            }
            .padding(.top, 16)
        }
        .background(Color(hex: "F7F7F7").edgesIgnoringSafeArea(.all))
        .navigationBarTitle("账号设置", displayMode: .inline)
        .sheet(isPresented: $showingChangeEmail) {
            ChangeEmailView(currentEmail: email)
        }
        .sheet(isPresented: $showingChangePhone) {
            ChangePhoneView(currentPhone: phone)
        }
        .sheet(isPresented: $showingChangePassword) {
            ChangePasswordView()
        }
    }
}

struct SettingRow: View {
    var title: String
    var value: String
    var showArrow: Bool = true
    var textColor: Color = .black
    var action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(textColor)
                
                Spacer()
                
                Text(value)
                    .font(.system(size: 15))
                    .foregroundColor(.gray)
                
                if showArrow {
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "C0C0C0"))
                        .padding(.leading, 4)
                }
            }
            .padding(16)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct ToggleSettingRow: View {
    var title: String
    var subtitle: String
    @Binding var isOn: Bool
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.black)
                
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: Color(hex: "007AFF")))
        }
        .padding(16)
    }
}

struct ChangeEmailView: View {
    @Environment(\.presentationMode) var presentationMode
    var currentEmail: String
    
    @State private var newEmail = ""
    @State private var verificationCode = ""
    @State private var isRequested = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Text("当前邮箱: \(currentEmail)")
                    .font(.system(size: 15))
                    .foregroundColor(.gray)
                    .padding(.bottom, 8)
                
                VStack(spacing: 16) {
                    TextField("新邮箱地址", text: $newEmail)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    
                    HStack(spacing: 12) {
                        TextField("验证码", text: $verificationCode)
                            .padding()
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(8)
                        
                        Button(action: {
                            isRequested = true
                            // 模拟请求验证码
                        }) {
                            Text(isRequested ? "已发送" : "获取验证码")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(isRequested ? Color.gray : Color(hex: "007AFF"))
                                .cornerRadius(8)
                        }
                        .disabled(isRequested)
                    }
                }
                
                Spacer()
            }
            .padding(20)
            .navigationBarTitle("修改邮箱", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("保存") {
                    // 保存新邮箱
                    presentationMode.wrappedValue.dismiss()
                }
                .disabled(newEmail.isEmpty || verificationCode.isEmpty)
            )
        }
    }
}

struct ChangePhoneView: View {
    @Environment(\.presentationMode) var presentationMode
    var currentPhone: String
    
    @State private var newPhone = ""
    @State private var verificationCode = ""
    @State private var isRequested = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Text("当前手机号: \(currentPhone)")
                    .font(.system(size: 15))
                    .foregroundColor(.gray)
                    .padding(.bottom, 8)
                
                VStack(spacing: 16) {
                    TextField("新手机号", text: $newPhone)
                        .keyboardType(.phonePad)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    
                    HStack(spacing: 12) {
                        TextField("验证码", text: $verificationCode)
                            .keyboardType(.numberPad)
                            .padding()
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(8)
                        
                        Button(action: {
                            isRequested = true
                            // 模拟请求验证码
                        }) {
                            Text(isRequested ? "已发送" : "获取验证码")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(isRequested ? Color.gray : Color(hex: "007AFF"))
                                .cornerRadius(8)
                        }
                        .disabled(isRequested)
                    }
                }
                
                Spacer()
            }
            .padding(20)
            .navigationBarTitle("修改手机号", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("保存") {
                    // 保存新手机号
                    presentationMode.wrappedValue.dismiss()
                }
                .disabled(newPhone.isEmpty || verificationCode.isEmpty)
            )
        }
    }
}

struct ChangePasswordView: View {
    @Environment(\.presentationMode) var presentationMode
    
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                VStack(spacing: 16) {
                    SecureField("当前密码", text: $currentPassword)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    
                    SecureField("新密码", text: $newPassword)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    
                    SecureField("确认新密码", text: $confirmPassword)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                }
                
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "999999"))
                        .frame(width: 24)
                    
                    Text("密码至少包含8个字符，且必须包含字母和数字")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .lineSpacing(4)
                }
                .padding(.vertical, 8)
                
                Spacer()
            }
            .padding(20)
            .navigationBarTitle("修改密码", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("保存") {
                    // 保存新密码
                    presentationMode.wrappedValue.dismiss()
                }
                .disabled(currentPassword.isEmpty || newPassword.isEmpty || confirmPassword.isEmpty || newPassword != confirmPassword)
            )
        }
    }
}

struct AccountSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        AccountSettingsView()
    }
} 
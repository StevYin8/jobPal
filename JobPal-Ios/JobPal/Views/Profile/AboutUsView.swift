import SwiftUI

struct AboutUsView: View {
    // 从 Info.plist 配置文件中读取版本号和构建号
    let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    
    @State private var showingLicenses = false
    @State private var showingEmailAlert = false
    @State private var emailAlertMessage = ""
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // App Logo
                VStack(spacing: 12) {
                    Image(systemName: "briefcase.fill")
                        .font(.system(size: 60))
                        .foregroundColor(Color(hex: "007AFF"))
                        .frame(width: 100, height: 100)
                        .background(Color(hex: "E1F0FF"))
                        .cornerRadius(24)
                        .padding(.bottom, 8)
                    
                    Text("JobPal")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    Text("about.version".localized(with: appVersion, buildNumber))
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                
                // 关于我们信息
                VStack(alignment: .leading, spacing: 16) {
                    Text("about.description.1".localized)
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(6)
                    
                    Text("about.description.2".localized)
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(6)
                    
                    Text("about.description.3".localized)
                        .foregroundColor(Color.primaryText)
                        .lineSpacing(6)
                }
                .padding(16)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
                .padding(.horizontal, 16)
                
                // 功能亮点
                VStack(alignment: .leading, spacing: 16) {
                    Text("about.features.title".localized)
                        .font(.system(size: 18, weight: .semibold))
                        .padding(.horizontal, 16)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        compactFeatureRow(
                            icon: "sparkles",
                            color: Color(hex: "5856D6"),
                            title: "about.feature.ai".localized,
                            description: "about.feature.ai.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "target",
                            color: Color(hex: "007AFF"),
                            title: "about.feature.jd.match".localized,
                            description: "about.feature.jd.match.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "list.bullet.clipboard",
                            color: Color(hex: "007AFF"),
                            title: "about.feature.job.tracking".localized,
                            description: "about.feature.job.tracking.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "person.fill.questionmark",
                            color: Color(hex: "FF9500"),
                            title: "about.feature.interview".localized,
                            description: "about.feature.interview.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "chart.bar",
                            color: Color(hex: "34C759"),
                            title: "about.feature.analytics".localized,
                            description: "about.feature.analytics.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "doc.text",
                            color: Color(hex: "AF52DE"),
                            title: "about.feature.resume".localized,
                            description: "about.feature.resume.desc".localized
                        )
                        
                        Divider()
                        
                        compactFeatureRow(
                            icon: "arrow.triangle.2.circlepath",
                            color: Color(hex: "FF6B35"),
                            title: "about.feature.cross.platform".localized,
                            description: "about.feature.cross.platform.desc".localized
                        )
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 16)
                
                // 联系我们
                VStack(alignment: .leading, spacing: 16) {
                    Text("about.contact.title".localized)
                        .font(.system(size: 18, weight: .semibold))
                        .padding(.horizontal, 16)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        Button(action: {
                            openEmailApp("contact@stevyin.com")
                        }) {
                        compactContactRow(
                            icon: "envelope",
                            title: "about.contact.email".localized,
                            value: "contact@stevyin.com"
                        )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        Divider()
                        
                        // compactContactRow(
                        //     icon: "globe",
                        //     title: "官方网站",
                        //     value: "www.jobpal.com"
                        // )
                        
                        Divider()
                        
                        Button(action: {
                            openURL("https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8?xsec_token=YBBAZr5TpADz0Bp4-jdYindsiJZXjVDQ4UswwsjOGXIYY=&xsec_source=app_share&xhsshare=CopyLink&appuid=5f128dcf00000000010053d8&apptime=1751873555&share_id=8f5c92dbf13d43b594db3da0045bac93")
                        }) {
                        compactContactRow(
                            icon: "redNote",
                            title: "about.contact.xiaohongshu".localized,
                            value: "StevYin"
                        )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                
                // 法律信息
                // VStack {
                //     Button(action: {
                //         // 查看用户协议
                //     }) {
                //         Text("用户协议")
                //             .font(.system(size: 16))
                //             .foregroundColor(Color(hex: "007AFF"))
                //             .padding(.vertical, 6)
                //     }
                    
                //     Button(action: {
                //         // 查看隐私政策
                //     }) {
                //         Text("隐私政策")
                //             .font(.system(size: 16))
                //             .foregroundColor(Color(hex: "007AFF"))
                //             .padding(.vertical, 6)
                //     }
                    
                //     Button(action: {
                //         showingLicenses = true
                //     }) {
                //         Text("开源许可")
                //             .font(.system(size: 16))
                //             .foregroundColor(Color(hex: "007AFF"))
                //             .padding(.vertical, 6)
                //     }
                // }
                .padding(.top, 16)
                .padding(.bottom, 32)
                
                Text("about.copyright".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .padding(.bottom, 24)
            }
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationBarTitle("about.title".localized, displayMode: .inline)
        .sheet(isPresented: $showingLicenses) {
            LicensesView()
        }
        .alert("about.email.alert".localized, isPresented: $showingEmailAlert) {
            Button(LocalizedStrings.commonOK.localized) { }
        } message: {
            Text(emailAlertMessage)
        }
    }
    
    // 打开外部链接的方法
    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
    
    // 打开邮件应用的方法
    private func openEmailApp(_ email: String) {
        let mailtoString = "mailto:\(email)"
        print("尝试打开邮件: \(mailtoString)")
        
        guard let url = URL(string: mailtoString) else {
            print("邮件URL创建失败")
            return
        }
        
        if UIApplication.shared.canOpenURL(url) {
            print("可以打开邮件应用，正在跳转...")
            UIApplication.shared.open(url) { success in
                print("邮件应用打开结果: \(success)")
                if !success {
                    DispatchQueue.main.async {
                        UIPasteboard.general.string = email
                        emailAlertMessage = "about.email.copied".localized(with: email)
                        showingEmailAlert = true
                    }
                }
            }
        } else {
            print("无法打开邮件应用，可能未安装或配置邮件应用")
            // 备用方案：尝试复制邮箱地址到剪贴板
            UIPasteboard.general.string = email
            emailAlertMessage = "about.email.no.app".localized(with: email)
            showingEmailAlert = true
            print("已复制邮箱地址到剪贴板: \(email)")
        }
    }
    
    func featureRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(color)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
        }
        .padding(16)
    }
    
    func compactFeatureRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(color)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
    }
    
    func contactRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color(hex: "F5F5F5"))
                    .frame(width: 40, height: 40)
                
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "666666"))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Text(value)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
        }
        .padding(16)
    }
    
    func compactContactRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color(hex: "F5F5F5"))
                    .frame(width: 40, height: 40)
                
                if icon == "redNote" {
                    Image("redNote")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 18))
                        .foregroundColor(Color(hex: "666666"))
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Text(value)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
    }
}

struct LicensesView: View {
    let licenses = [
        ("SwiftUI", "Copyright © 2019 Apple Inc. All rights reserved."),
        ("Alamofire", "Copyright (c) 2014-2021 Alamofire Software Foundation (http://alamofire.org/)"),
        ("Kingfisher", "Copyright (c) 2019 Wei Wang"),
        ("SwiftyJSON", "Copyright (c) 2017 Ruoyu Fu")
    ]
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("JobPal 使用了以下开源软件：")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                    
                    ForEach(licenses, id: \.0) { license in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(license.0)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(license.1)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(4)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 24)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("开源许可", displayMode: .inline)
            .navigationBarItems(trailing: Button("关闭") {
                // 关闭当前视图
            })
        }
    }
}

struct AboutUsView_Previews: PreviewProvider {
    static var previews: some View {
        AboutUsView()
    }
} 

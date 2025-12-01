import SwiftUI

struct PrivacySettingsView: View {
    @AppStorage("locationTracking") private var locationTracking = false
    @AppStorage("dataCollection") private var dataCollection = true
    @AppStorage("personalized") private var personalized = true
    @AppStorage("profileVisibility") private var profileVisibility = "所有人可见"
    @AppStorage("resumeVisibility") private var resumeVisibility = "仅对我投递的公司可见"
    
    let visibilityOptions = ["所有人可见", "仅对我投递的公司可见", "完全隐藏"]
    
    @State private var showingVisibilityPicker = false
    @State private var showingResumeVisibilityPicker = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 数据隐私设置
                VStack(alignment: .leading, spacing: 8) {
                    Text("数据隐私")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        TogglePrivacyRow(
                            title: "位置跟踪",
                            subtitle: "允许应用使用您的位置信息推荐附近工作",
                            isOn: $locationTracking
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        TogglePrivacyRow(
                            title: "数据收集",
                            subtitle: "收集使用数据以改进应用体验",
                            isOn: $dataCollection
                        )
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        TogglePrivacyRow(
                            title: "个性化推荐",
                            subtitle: "根据您的简历和搜索记录推荐职位",
                            isOn: $personalized
                        )
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 可见性设置
                VStack(alignment: .leading, spacing: 8) {
                    Text("可见性设置")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        Button(action: {
                            showingVisibilityPicker = true
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("个人资料可见性")
                                        .font(.system(size: 16))
                                        .foregroundColor(.black)
                                    
                                    Text("控制谁可以看到您的个人信息")
                                        .font(.system(size: 13))
                                        .foregroundColor(.gray)
                                }
                                
                                Spacer()
                                
                                Text(profileVisibility)
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                                
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "C0C0C0"))
                                    .padding(.leading, 4)
                            }
                            .padding(16)
                        }
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        Button(action: {
                            showingResumeVisibilityPicker = true
                        }) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("简历可见性")
                                        .font(.system(size: 16))
                                        .foregroundColor(.black)
                                    
                                    Text("控制谁可以看到您的简历")
                                        .font(.system(size: 13))
                                        .foregroundColor(.gray)
                                }
                                
                                Spacer()
                                
                                Text(resumeVisibility)
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                                
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "C0C0C0"))
                                    .padding(.leading, 4)
                            }
                            .padding(16)
                        }
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 数据管理
                VStack(alignment: .leading, spacing: 8) {
                    Text("数据管理")
                        .font(.system(size: 16, weight: .semibold))
                        .padding(.leading, 16)
                        .padding(.bottom, 4)
                    
                    VStack(spacing: 0) {
                        Button(action: {
                            // 处理清除搜索记录
                        }) {
                            HStack {
                                Text("清除搜索记录")
                                    .font(.system(size: 16))
                                    .foregroundColor(.black)
                                
                                Spacer()
                                
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "C0C0C0"))
                            }
                            .padding(16)
                        }
                        
                        Divider()
                            .padding(.leading, 16)
                        
                        Button(action: {
                            // 处理清除浏览历史
                        }) {
                            HStack {
                                Text("清除浏览历史")
                                    .font(.system(size: 16))
                                    .foregroundColor(.black)
                                
                                Spacer()
                                
                                Image(systemName: "chevron.forward")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "C0C0C0"))
                            }
                            .padding(16)
                        }
                    }
                    .background(Color.white)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                }
                
                // 隐私政策链接
                Button(action: {
                    // 处理查看隐私政策
                }) {
                    Text("查看隐私政策")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "007AFF"))
                        .padding(16)
                }
                .padding(.top, 16)
                
                Spacer()
            }
            .padding(.top, 16)
        }
        .background(Color(hex: "F7F7F7").edgesIgnoringSafeArea(.all))
        .navigationBarTitle("隐私设置", displayMode: .inline)
        .actionSheet(isPresented: $showingVisibilityPicker) {
            ActionSheet(
                title: Text("个人资料可见性"),
                buttons: visibilityOptions.map { option in
                    .default(Text(option)) {
                        profileVisibility = option
                    }
                } + [.cancel()]
            )
        }
        .actionSheet(isPresented: $showingResumeVisibilityPicker) {
            ActionSheet(
                title: Text("简历可见性"),
                buttons: visibilityOptions.map { option in
                    .default(Text(option)) {
                        resumeVisibility = option
                    }
                } + [.cancel()]
            )
        }
    }
}

struct TogglePrivacyRow: View {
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

struct PrivacySettingsView_Previews: PreviewProvider {
    static var previews: some View {
        PrivacySettingsView()
    }
} 
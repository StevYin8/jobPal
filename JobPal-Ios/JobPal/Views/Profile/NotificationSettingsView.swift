import SwiftUI

struct NotificationSettingsView: View {
    @AppStorage("notifyJobReminders") private var notifyJobReminders = true
    @AppStorage("notifyInterviewReminders") private var notifyInterviewReminders = true
    @AppStorage("notifyDeadlineReminders") private var notifyDeadlineReminders = true
    @AppStorage("notifyNewJobMatches") private var notifyNewJobMatches = false
    @AppStorage("notifyTips") private var notifyTips = true
    @AppStorage("notifyUpdates") private var notifyUpdates = true
    
    @State private var showingPermissionAlert = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 面试通知区块
                NotificationSection(
                    title: "求职提醒",
                    items: [
                        NotificationItem(
                            title: "职位申请提醒",
                            subtitle: "在职位申请截止前收到提醒",
                            icon: "paperplane.fill",
                            iconColor: Color(hex: "007AFF"),
                            isEnabled: $notifyJobReminders
                        ),
                        NotificationItem(
                            title: "面试提醒",
                            subtitle: "在面试前12小时和30分钟收到提醒",
                            icon: "person.fill.questionmark",
                            iconColor: Color(hex: "FF9500"),
                            isEnabled: $notifyInterviewReminders
                        ),
                        NotificationItem(
                            title: "重要截止日提醒",
                            subtitle: "提醒即将截止的offer和需要回复的事项",
                            icon: "calendar.badge.clock",
                            iconColor: Color(hex: "FF3B30"),
                            isEnabled: $notifyDeadlineReminders
                        )
                    ]
                )
                
                // 其他通知区块
                // NotificationSection(
                //     title: "信息与更新",
                //     items: [
                //         NotificationItem(
                //             title: "匹配职位推送",
                //             subtitle: "接收与您技能和偏好匹配的新职位推送",
                //             icon: "sparkles",
                //             iconColor: Color(hex: "FF9500"),
                //             isEnabled: $notifyNewJobMatches
                //         ),
                //         NotificationItem(
                //             title: "求职技巧",
                //             subtitle: "接收求职技巧和行业最佳实践的推送",
                //             icon: "lightbulb.fill",
                //             iconColor: Color(hex: "34C759"),
                //             isEnabled: $notifyTips
                //         ),
                //         NotificationItem(
                //             title: "应用更新",
                //             subtitle: "接收应用新功能和版本更新的推送",
                //             icon: "bell.badge",
                //             iconColor: Color(hex: "5856D6"),
                //             isEnabled: $notifyUpdates
                //         )
                //     ]
                // )
                
                // 通知权限提示
                Button(action: {
                    showingPermissionAlert = true
                }) {
                    HStack {
                        Image(systemName: "info.circle")
                            .font(.system(size: 16))
                            .foregroundColor(Color(hex: "999999"))
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("找不到通知？")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.black)
                            
                            Text("请确保在系统设置中允许JobPal发送通知")
                                .font(.system(size: 13))
                                .foregroundColor(Color(hex: "999999"))
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 14))
                            .foregroundColor(Color(hex: "C0C0C0"))
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 16)
                .alert(isPresented: $showingPermissionAlert) {
                    Alert(
                        title: Text("通知权限"),
                        message: Text("需要在系统设置中允许JobPal发送通知。是否前往设置？"),
                        primaryButton: .default(Text("前往设置")) {
                            // 实际应用中这里应该跳转到系统设置
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        },
                        secondaryButton: .cancel(Text("稍后再说"))
                    )
                }
                
                Spacer()
            }
            .padding(.top, 16)
        }
        .background(Color(hex: "F7F7F7").edgesIgnoringSafeArea(.all))
        .navigationBarTitle("通知设置", displayMode: .inline)
    }
}

struct NotificationSection: View {
    var title: String
    var items: [NotificationItem]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .padding(.leading, 16)
                .padding(.bottom, 8)
            
            VStack(spacing: 0) {
                ForEach(0..<items.count, id: \.self) { index in
                    items[index]
                    
                    if index < items.count - 1 {
                        Divider()
                            .padding(.leading, 64)
                    }
                }
            }
            .background(Color.white)
            .cornerRadius(12)
            .padding(.horizontal, 16)
        }
        .padding(.top, 8)
    }
}

struct NotificationItem: View {
    var title: String
    var subtitle: String
    var icon: String
    var iconColor: Color
    @Binding var isEnabled: Bool
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(iconColor)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.black)
                
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "999999"))
                    .lineLimit(1)
            }
            
            Spacer()
            
            Toggle("", isOn: $isEnabled)
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: Color(hex: "007AFF")))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
}

// 为了预览，模拟UIApplication
extension UIApplication {
    static var openSettingsURLString: String {
        return UIApplication.openSettingsURLString
    }
}

struct NotificationSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NotificationSettingsView()
    }
} 

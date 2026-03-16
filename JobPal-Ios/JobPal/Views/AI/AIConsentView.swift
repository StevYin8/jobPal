//
//  AIConsentView.swift
//  JobPal
//
//  AI 功能使用同意视图
//

import SwiftUI

struct AIConsentView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    let onConsent: (Bool) -> Void
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // 标题和说明
                    VStack(alignment: .leading, spacing: 12) {
                        Text("AI 功能使用说明")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.primaryText)
                        
                        Text("本应用使用 AI 功能需要将您的数据发送至第三方服务进行处理。")
                            .font(.system(size: 15))
                            .foregroundColor(.secondaryText)
                            .lineSpacing(4)
                    }
                    .padding(.top, 8)
                    
                    // AI 服务提供商信息卡片
                    VStack(alignment: .leading, spacing: 16) {
                        // 服务提供商
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 16))
                                .foregroundColor(.accentColor)
                            Text("AI 服务提供商：")
                                .font(.system(size: 15))
                                .foregroundColor(.secondaryText)
                            Text("阿里云通义千问")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.accentColor)
                        }
                        
                        Divider()
                        
                        // 发送的数据
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondaryText)
                                Text("发送的数据包括：")
                                    .font(.system(size: 15))
                                    .foregroundColor(.secondaryText)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                dataItem("简历文本内容")
                                dataItem("职位描述文本")
                                dataItem("面试通知文本")
                                dataItem("AI 对话内容和历史记录")
                                dataItem("职位匹配分析请求")
                            }
                            .padding(.leading, 24)
                        }
                        
                        Divider()
                        
                        // 数据安全说明
                        VStack(alignment: .leading, spacing: 8) {
                            securityItem(icon: "lock.shield", text: "数据传输采用 HTTPS 加密")
                            securityItem(icon: "checkmark.shield", text: "根据阿里云服务协议，您的数据不会被用于模型训练")
                            securityItem(icon: "hand.raised", text: "仅在您使用 AI 功能时才发送相关数据")
                        }
                    }
                    .padding(16)
                    .background(Color.cardBackground)
                    .cornerRadius(12)
                    
                    // 重要提示
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 14))
                            .foregroundColor(.secondaryText)
                        Text("您可以随时在设置中撤销此同意并禁用 AI 功能。")
                            .font(.system(size: 13))
                            .foregroundColor(.tertiaryText)
                            .lineSpacing(4)
                    }
                    .padding(12)
                    .background(Color.secondaryBackground)
                    .cornerRadius(8)
                    
                    Spacer(minLength: 20)
                    
                    // 按钮
                    VStack(spacing: 12) {
                        Button {
                            Task { @MainActor in
                                _ = await dataManager.setAIConsentWithServerSync(true)
                                onConsent(true)
                                dismiss()
                            }
                        } label: {
                            Text("同意并继续")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color.accentColor)
                                .cornerRadius(12)
                        }
                        
                        Button {
                            onConsent(false)
                            dismiss()
                        } label: {
                            Text("不同意")
                                .font(.system(size: 17))
                                .foregroundColor(.secondaryText)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color.cardBackground)
                                .cornerRadius(12)
                        }
                    }
                }
                .padding(20)
            }
            .background(Color.background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
    }
    
    // MARK: - Helper Views
    
    private func dataItem(_ text: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.secondaryText)
                .frame(width: 4, height: 4)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.secondaryText)
        }
    }
    
    private func securityItem(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(.green)
                .frame(width: 20)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.secondaryText)
        }
    }
}

// MARK: - Preview

struct AIConsentView_Previews: PreviewProvider {
    static var previews: some View {
        AIConsentView { agreed in
            print("User \(agreed ? "agreed" : "declined")")
        }
        .environmentObject(DataManager())
    }
}

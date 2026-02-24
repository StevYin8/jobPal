//
//  AIConsentRequiredView.swift
//  JobPal
//
//  AI 功能需要同意条款的提示视图
//

import SwiftUI

struct AIConsentRequiredView: View {
    let onRequestConsent: () -> Void
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            
            // AI 图标
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.gray.opacity(0.2), Color.gray.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 80, height: 80)
                
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(.secondaryText)
            }
            
            // 提示文本
            VStack(spacing: 12) {
                Text("需要您的同意")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.primaryText)
                
                Text("使用 AI 功能前，请先阅读并同意 AI 数据使用条款。")
                    .font(.system(size: 16))
                    .foregroundColor(.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 32)
            }
            
            // 说明卡片
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.accentColor)
                    Text("关于 AI 功能")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primaryText)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    featureItem(icon: "sparkles", text: "AI 简历优化建议")
                    featureItem(icon: "doc.text.magnifyingglass", text: "职位描述智能解析")
                    featureItem(icon: "chart.bar.doc.horizontal", text: "简历职位匹配分析")
                    featureItem(icon: "calendar.badge.clock", text: "面试通知智能提取")
                    featureItem(icon: "bubble.left.and.bubble.right", text: "AI 求职助手对话")
                }
                
                Divider()
                    .padding(.vertical, 4)
                
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 14))
                        .foregroundColor(.green)
                    Text("数据安全加密传输")
                        .font(.system(size: 13))
                        .foregroundColor(.secondaryText)
                }
            }
            .padding(16)
            .background(Color.cardBackground)
            .cornerRadius(12)
            .padding(.horizontal, 32)
            
            // 同意按钮
            Button {
                onRequestConsent()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                    Text("查看并同意条款")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Color.accentColor)
                .cornerRadius(12)
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.background.ignoresSafeArea())
    }
    
    // MARK: - Helper Views
    
    private func featureItem(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(.accentColor)
                .frame(width: 20)
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(.secondaryText)
        }
    }
}

// MARK: - Preview

struct AIConsentRequiredView_Previews: PreviewProvider {
    static var previews: some View {
        AIConsentRequiredView {
            print("Request consent")
        }
    }
}

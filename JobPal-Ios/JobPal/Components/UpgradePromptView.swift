import SwiftUI

struct UpgradePromptView: View {
    let title: String
    let message: String
    let onUpgrade: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        ZStack {
            // 全屏背景遮罩 - 点击关闭
            Color.black.opacity(0.4)
                .ignoresSafeArea(.all)
                .onTapGesture {
                    onCancel()
                }
            
            // 居中弹窗
            VStack(spacing: 24) {
                // 图标
                ZStack {
                    Circle()
                        .fill(Color(hex: "FFD700").opacity(0.15))
                        .frame(width: 64, height: 64)
                    
                    Image(systemName: "crown.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(Color(hex: "FFD700"))
                }
                
                // 标题和描述
                VStack(spacing: 16) {
                    Text(title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                        .multilineTextAlignment(.center)
                        .lineLimit(nil)
                    
                    Text(message)
                        .font(.system(size: 16))
                        .foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineLimit(nil)
                        .lineSpacing(2)
                }
                
                // 按钮组
                VStack(spacing: 12) {
                    // 升级按钮
                    Button(action: onUpgrade) {
                        Text("ai.upgrade.button".localized)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                LinearGradient(
                                    gradient: Gradient(colors: [Color(hex: "FFD700"), Color(hex: "FFA500")]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(12)
                    }
                    
                    // 取消按钮
                    Button(action: onCancel) {
                        Text("ai.upgrade.later".localized)
                            .font(.system(size: 16))
                            .foregroundColor(Color.secondaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                    }
                }
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.15), radius: 20, x: 0, y: 8)
            )
            .padding(.horizontal, 40)
            .frame(maxWidth: 360)
            .onTapGesture {
                // 阻止点击弹窗内容区域时关闭弹窗
                // 这个空闲的onTapGesture会拦截点击事件
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct UpgradePromptView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            UpgradePromptView(
                title: "升级到Pro版",
                message: "免费版最多添加3个求职记录。升级到Pro版即可无限制添加求职记录，并享受更多高级功能。",
                onUpgrade: {},
                onCancel: {}
            )
            .previewDevice("iPhone 16 Pro Max")
            .previewDisplayName("iPhone 16 Pro Max")
            
            UpgradePromptView(
                title: "升级到Pro版",
                message: "免费版最多添加3个求职记录。升级到Pro版即可无限制添加求职记录，并享受更多高级功能。",
                onUpgrade: {},
                onCancel: {}
            )
            .previewDevice("iPhone SE (3rd generation)")
            .previewDisplayName("iPhone SE (3rd generation)")
        }
    }
} 

import SwiftUI
import UIKit

// 按钮按压效果样式
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct TextFieldAlert: View {
    @Binding var isPresented: Bool
    @Binding var text: String
    let title: String
    let message: String
    let confirmAction: () -> Void
    
    // 跟踪临时文本值
    @State private var tempText: String = ""
    @State private var keyboardHeight: CGFloat = 0
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // 弹窗内容
                VStack(spacing: 0) {
                    // 标题区域
                    VStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primary)
                            .padding(.top, 24)
                        
                        Text(message)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                    }
                    
                    // 输入框
                    VStack(spacing: 5) {
                        TextField("", text: $tempText)
                            .font(.system(size: 17))
                            .padding(.vertical, 12)
                            .padding(.horizontal, 16)
                            .background(Color(UIColor.systemGray6))
                            .cornerRadius(10)
                            .autocapitalization(.none)
                            .onChange(of: tempText) { _ in
                                // 可以添加验证逻辑
                            }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                    
                    Divider()
                    
                    // 按钮区域
                    HStack(spacing: 0) {
                        // 取消按钮
                        Button(action: {
                            hideKeyboard()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                isPresented = false
                            }
                        }) {
                            Text("取消")
                                .font(.system(size: 17))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .foregroundColor(Color.primary.opacity(0.8))
                        }
                        .buttonStyle(PressableButtonStyle())
                        
                        Divider()
                            .frame(height: 50)
                        
                        // 确定按钮
                        Button(action: {
                            // 处理确认操作
                            hideKeyboard()
                            
                            // 显式捕获值
                            let finalText = tempText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !finalText.isEmpty {
                                // 设置最终文本值
                                text = finalText
                                
                                // 延迟调用确认操作和关闭弹窗
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    // 调用确认操作
                                    confirmAction()
                                    
                                    // 关闭弹窗
                                    isPresented = false
                                }
                            }
                        }) {
                            Text("确定")
                                .font(.system(size: 17, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .foregroundColor(Color.blue)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                    .frame(height: 50)
                }
                .frame(width: min(UIScreen.main.bounds.width - 60, 320))
                .background(Color(UIColor.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Color.black.opacity(0.15), radius: 16, x: 0, y: 6)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2 - (keyboardHeight > 0 ? keyboardHeight/3 : 0))
                .animation(.easeOut(duration: 0.2), value: keyboardHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                // 设置初始值
                self.tempText = text
                
                // 当视图出现时自动聚焦输入框
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    UIApplication.shared.sendAction(#selector(UIResponder.becomeFirstResponder), to: nil, from: nil, for: nil)
                }
                
                // 注册键盘显示和隐藏的通知
                NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { notification in
                    if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                        keyboardHeight = keyboardFrame.height
                    }
                }
                
                NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
                    keyboardHeight = 0
                }
            }
            .onDisappear {
                // 取消键盘通知观察
                NotificationCenter.default.removeObserver(self)
            }
        }
        .edgesIgnoringSafeArea(.all)
    }
    
    // 隐藏键盘的辅助方法
    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// 预览
struct TextFieldAlert_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            Color.gray.opacity(0.3)
                .edgesIgnoringSafeArea(.all)
            
            TextFieldAlert(
                isPresented: .constant(true),
                text: .constant(""),
                title: "自定义面试类型",
                message: "请输入新的面试类型名称",
                confirmAction: {}
            )
        }
        .preferredColorScheme(.light)
    }
} 
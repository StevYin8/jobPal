import SwiftUI

struct HelpAndFeedbackView: View {
    @State private var feedbackText = ""
    @State private var feedbackType = "功能建议"
    @State private var showingSubmitMessage = false
    
    let feedbackTypes = ["功能建议", "问题反馈", "使用疑问", "其他"]
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 意见反馈
                VStack(alignment: .leading, spacing: 12) {
                    Text("意见反馈")
                        .font(.system(size: 18, weight: .semibold))
                    
                    VStack(alignment: .leading, spacing: 16) {
                        // 反馈类型选择
                        VStack(alignment: .leading, spacing: 8) {
                            Text("反馈类型")
                                .font(.system(size: 15))
                                .foregroundColor(.gray)
                            
                            HStack {
                                ForEach(feedbackTypes, id: \.self) { type in
                                    Button(action: {
                                        feedbackType = type
                                    }) {
                                        Text(type)
                                            .font(.system(size: 14))
                                            .foregroundColor(feedbackType == type ? .white : .black)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(feedbackType == type ? Color(hex: "007AFF") : Color(hex: "F5F5F5"))
                                            .cornerRadius(16)
                                    }
                                }
                                
                                Spacer()
                            }
                        }
                        
                        // 反馈内容
                        VStack(alignment: .leading, spacing: 8) {
                            Text("反馈内容")
                                .font(.system(size: 15))
                                .foregroundColor(.gray)
                            
                            TextEditor(text: $feedbackText)
                                .frame(height: 120)
                                .padding(8)
                                .background(Color(hex: "F5F5F5"))
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color(hex: "E0E0E0"), lineWidth: 1)
                                )
                        }
                        
                        // 提交按钮
                        Button(action: {
                            showingSubmitMessage = true
                        }) {
                            Text("提交反馈")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(feedbackText.isEmpty ? Color.gray : Color(hex: "007AFF"))
                                .cornerRadius(12)
                        }
                        .disabled(feedbackText.isEmpty)
                        .alert(isPresented: $showingSubmitMessage) {
                            Alert(
                                title: Text("提交成功"),
                                message: Text("感谢您的反馈，我们将尽快处理并回复"),
                                dismissButton: .default(Text("确定")) {
                                    feedbackText = ""
                                }
                            )
                        }
                    }
                    .padding(16)
                    .background(Color.white)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .padding(.top, 16)
        }
        .background(Color(hex: "F7F7F7").edgesIgnoringSafeArea(.all))
        .navigationBarTitle("帮助与反馈", displayMode: .inline)
    }
}



struct HelpAndFeedbackView_Previews: PreviewProvider {
    static var previews: some View {
        HelpAndFeedbackView()
    }
} 

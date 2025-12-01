import SwiftUI

/// 用于 AddJobView 的 AI 解析视图
/// 解析完成后直接填充到表单字段
struct AIParseForAddJobView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = AIViewModel()
    
    // 绑定到 AddJobView 的字段
    @Binding var companyName: String
    @Binding var position: String
    @Binding var salary: String
    @Binding var location: String
    @Binding var description: String
    
    @State private var jdText = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 输入区域
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 说明文字
                        Text("粘贴职位描述（JD）文本，AI 将自动提取信息并填充到表单")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top)
                        
                        // 文本输入框
                        ZStack(alignment: .topLeading) {
                            if jdText.isEmpty {
                                Text("在此粘贴 JD 内容...\n\n例如：\n职位：高级后端工程师\n公司：字节跳动\n地点：北京\n薪资：40-60K\n要求：5年以上开发经验...")
                                    .foregroundColor(.gray.opacity(0.5))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                            }
                            
                            TextEditor(text: $jdText)
                                .padding(12)
                                .opacity(jdText.isEmpty ? 0.25 : 1)
                        }
                        .frame(minHeight: 250)
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .padding(.horizontal)
                        
                        // 提示
                        VStack(alignment: .leading, spacing: 8) {
                            Label("支持从 Boss直聘、猎聘、智联等平台复制", systemImage: "doc.on.clipboard")
                            Label("解析后自动填充公司、职位、薪资等信息", systemImage: "checkmark.circle")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                    }
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: parseAndFill) {
                        HStack {
                            if viewModel.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text("智能解析并填充")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(jdText.isEmpty ? Color.gray : Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(jdText.isEmpty || viewModel.isLoading)
                }
                .padding()
                .background(Color(.systemBackground))
            }
            .navigationTitle("AI 智能解析")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .alert("今日 AI 使用已达上限", isPresented: $viewModel.showRateLimitAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("免费版每日可使用 20 次 AI 功能，明天再试或升级 Pro 版本。")
            }
            .alert("错误", isPresented: $viewModel.showError) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
        }
    }
    
    private func parseAndFill() {
        Task {
            await viewModel.parseJD(jdText: jdText)
            
            if let parsed = viewModel.parsedJD {
                // 填充解析结果到表单
                if let jobTitle = parsed.jobTitle, !jobTitle.isEmpty {
                    position = jobTitle
                }
                if let company = parsed.companyName, !company.isEmpty {
                    companyName = company
                }
                if let salaryRange = parsed.salaryRange, !salaryRange.isEmpty {
                    salary = salaryRange
                }
                if let loc = parsed.location, !loc.isEmpty {
                    location = loc
                }
                if let rawText = parsed.rawTextCleaned, !rawText.isEmpty {
                    description = rawText
                }
                
                // 关闭视图
                dismiss()
            }
        }
    }
}

#Preview {
    AIParseForAddJobView(
        companyName: .constant(""),
        position: .constant(""),
        salary: .constant(""),
        location: .constant(""),
        description: .constant("")
    )
}

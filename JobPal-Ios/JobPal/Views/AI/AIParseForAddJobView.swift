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
    @Binding var jobUrl: String
    
    @State private var jdText = ""
    @State private var isProcessing = false  // 防重复点击
    
    /// 检测输入是否为 URL
    private var isInputURL: Bool {
        let trimmed = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else { return false }
        return url.scheme == "http" || url.scheme == "https"
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 输入区域
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 说明文字
                        Text("粘贴职位描述（JD）文本或职位链接，AI 将自动提取信息并填充到表单")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top)
                        
                        // 文本输入框
                        ZStack(alignment: .topLeading) {
                            if jdText.isEmpty {
                                Text("粘贴职位链接或 JD 文本")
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
                        
                        // 简洁提示
                        if isInputURL {
                            Label("检测到链接，将从网页获取信息", systemImage: "globe")
                                .font(.caption)
                                .foregroundColor(.blue)
                                .padding(.horizontal)
                        }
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
                    .disabled(jdText.isEmpty || viewModel.isLoading || isProcessing)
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
        // 防止重复点击
        guard !isProcessing else { return }
        isProcessing = true
        
        Task {
            defer { isProcessing = false }
            
            // 根据输入类型选择解析方式
            if isInputURL {
                let url = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
                await viewModel.parseJDFromURL(url: url)
            } else {
                await viewModel.parseJD(jdText: jdText)
            }
            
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
                // 填充职位链接
                if let sourceUrl = parsed.sourceUrl, !sourceUrl.isEmpty {
                    jobUrl = sourceUrl
                } else if isInputURL {
                    // 如果是 URL 输入但解析结果没有 source_url，使用输入的 URL
                    jobUrl = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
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
        description: .constant(""),
        jobUrl: .constant("")
    )
}

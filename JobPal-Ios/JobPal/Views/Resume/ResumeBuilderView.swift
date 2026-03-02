import SwiftUI
import Combine

struct ResumeBuilderView: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var dataManager: DataManager
    
    @State private var isLoading = false
    @State private var isProcessing = false
    @State private var hasUserInfo = false
    @State private var hasResumeInfo = false
    @State private var hasJobIntent = false
    @State private var showUpgradePrompt = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    
    // 用户输入数据
    @State private var personalInfo = ""
    @State private var resumeContent = ""
    @State private var jobIntent = ""
    
    var onComplete: (Resume?) -> Void
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 24) {
                    // 标题
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AI 简历制作/优化")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("根据您的个人信息、现有简历和求职意向，AI 将为您生成优化的简历")
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    
                    // 个人信息输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("个人信息")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("姓名、联系方式、教育背景、工作经验等基本信息")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                        
                        TextEditor(text: $personalInfo)
                            .frame(minHeight: 100)
                            .padding(8)
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal, 16)
                    
                    // 简历内容输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("现有简历内容（可选）")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("如果您已有简历，可以粘贴内容让AI进行优化")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                        
                        TextEditor(text: $resumeContent)
                            .frame(minHeight: 100)
                            .padding(8)
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal, 16)
                    
                    // 求职意向输入
                    VStack(alignment: .leading, spacing: 8) {
                        Text("求职意向")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        
                        Text("目标职位、行业、公司类型、期望薪资等")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                        
                        TextEditor(text: $jobIntent)
                            .frame(minHeight: 80)
                            .padding(8)
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(8)
                    }
                    .padding(.horizontal, 16)
                    
                    // 生成按钮
                    Button(action: {
                        generateResume()
                    }) {
                        HStack {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 18))
                            
                            Text("生成优化简历")
                                .font(.system(size: 16, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            isProcessing ? Color.gray.opacity(0.6) : 
                            LinearGradient(
                                colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                        .opacity(isProcessing ? 0.7 : 1.0)
                    }
                    .disabled(isProcessing || !canGenerate())
                    .padding(.horizontal, 16)
                    
                    Spacer()
                }
                .padding(.top, 16)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("AI 简历助手", displayMode: .inline)
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                    onComplete(nil)
                },
                trailing: Button("历史记录") {
                    // TODO: 显示历史生成记录
                }
                .disabled(true)
            )
            .alert(isPresented: $showAlert) {
                Alert(
                    title: Text("提示"),
                    message: Text(alertMessage),
                    dismissButton: .default(Text("确定"))
                )
            }
            .sheet(isPresented: $showUpgradePrompt) {
                UpgradePromptView(
                    title: "需要升级到专业版",
                    message: "AI 简历功能需要专业版订阅才能使用",
                    onUpgrade: {
                        showUpgradePrompt = false
                        // TODO: 导航到订阅页面
                    },
                    onCancel: {
                        showUpgradePrompt = false
                    }
                )
            }
            .onAppear {
                checkSubscriptionStatus()
                validateInput()
            }
            .onChange(of: personalInfo) { _ in validateInput() }
            .onChange(of: resumeContent) { _ in validateInput() }
            .onChange(of: jobIntent) { _ in validateInput() }
        }
    }
    
    private func canGenerate() -> Bool {
        return !personalInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
               !jobIntent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private func validateInput() {
        hasUserInfo = !personalInfo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        hasResumeInfo = !resumeContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        hasJobIntent = !jobIntent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private func checkSubscriptionStatus() {
        // 检查是否为付费用户
        if !dataManager.getSubscriptionStatus() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                showUpgradePrompt = true
            }
        }
    }
    
    private func generateResume() {
        guard canGenerate() else {
            alertMessage = "请至少填写个人信息和求职意向"
            showAlert = true
            return
        }
        
        isProcessing = true
        
        // 模拟 AI 处理过程
        DispatchQueue.global(qos: .userInitiated).async {
            // 这里应该调用实际的 AI API
            // 暂时模拟处理过程
            Thread.sleep(forTimeInterval: 2.0)
            
            DispatchQueue.main.async {
                // 创建生成的简历
                let generatedResume = createGeneratedResume()
                self.isProcessing = false
                self.presentationMode.wrappedValue.dismiss()
                self.onComplete(generatedResume)
            }
        }
    }
    
    private func createGeneratedResume() -> Resume {
        let timestamp = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let name = "AI优化简历 - \(formatter.string(from: timestamp))"
        
        // 创建临时文件存储生成的简历内容
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileName = "AI_Resume_\(UUID().uuidString).txt"
        let fileURL = documentsDirectory.appendingPathComponent(fileName)
        
        let resumeContent = """
        # \(name)
        
        ## 个人信息
        \(personalInfo)
        
        ## 求职意向
        \(jobIntent)
        
        ## AI 优化建议
        - 根据目标职位优化了关键词
        - 调整了经历描述的重点
        - 增强了量化成果的展示
        - 优化了整体结构和排版
        
        生成时间: \(formatter.string(from: timestamp))
        """
        
        do {
            try resumeContent.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            print("Error saving generated resume: \(error)")
        }
        
        return Resume(
            name: name,
            lastUpdated: timestamp,
            fileType: "TXT",
            fileSize: formatFileSize(Int64(resumeContent.count)),
            fileURL: fileURL
        )
    }
    
    private func formatFileSize(_ size: Int64) -> String {
        if size < 1024 {
            return "\(size) B"
        } else if size < 1024 * 1024 {
            let sizeInKB = Double(size) / 1024.0
            return String(format: "%.1f KB", sizeInKB)
        } else {
            let sizeInMB = Double(size) / (1024.0 * 1024.0)
            return String(format: "%.1f MB", sizeInMB)
        }
    }
}

struct ResumeBuilderView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeBuilderView(onComplete: { _ in })
            .environmentObject(DataManager.shared)
    }
}
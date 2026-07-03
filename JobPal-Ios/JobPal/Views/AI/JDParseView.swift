import SwiftUI

/// JD 智能解析视图
struct JDParseView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var viewModel = AIViewModel()
    
    @State private var jdText = ""
    @State private var showingResult = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 输入区域
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 说明文字
                        Text("粘贴职位描述（JD）文本，AI 将自动提取职位信息")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top)
                        
                        // 文本输入框
                        TextEditor(text: $jdText)
                            .frame(minHeight: 200)
                            .padding(12)
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                            .padding(.horizontal)
                        
                        // 提示
                        VStack(alignment: .leading, spacing: 8) {
                            Label("支持从 Boss直聘、猎聘、智联等平台复制", systemImage: "info.circle")
                            Label("解析后可直接创建职位记录", systemImage: "plus.circle")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                    }
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: parseJD) {
                        HStack {
                            if viewModel.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text("智能解析")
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
            .navigationTitle("AI 解析 JD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingResult) {
                if let parsed = viewModel.parsedJD {
                    JDParseResultView(parsedJD: parsed) { job in
                        dataManager.addJob(job)
                        dismiss()
                    }
                }
            }
            .alert("今日 AI 使用已达上限", isPresented: $viewModel.showRateLimitAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("免费版每月可使用 15 次基础 AI 对话；智能解析 JD 是 Pro 功能。")
            }
            .alert("错误", isPresented: $viewModel.showError) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
        }
    }
    
    private func parseJD() {
        Task {
            await viewModel.parseJD(jdText: jdText)
            if viewModel.parsedJD != nil {
                showingResult = true
            }
        }
    }
}

/// JD 解析结果视图
struct JDParseResultView: View {
    @Environment(\.dismiss) private var dismiss
    let parsedJD: JDParseResponse
    let onCreateJob: (Job) -> Void
    
    @State private var jobTitle: String = ""
    @State private var companyName: String = ""
    @State private var location: String = ""
    @State private var salary: String = ""
    @State private var description: String = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("职位名称", text: $jobTitle)
                    TextField("公司名称", text: $companyName)
                    TextField("工作地点", text: $location)
                    TextField("薪资范围", text: $salary)
                }
                
                if let requirements = parsedJD.requirements, !requirements.isEmpty {
                    Section("职位要求") {
                        ForEach(requirements, id: \.self) { req in
                            Text("• \(req)")
                                .font(.subheadline)
                        }
                    }
                }
                
                if let responsibilities = parsedJD.responsibilities, !responsibilities.isEmpty {
                    Section("工作职责") {
                        ForEach(responsibilities, id: \.self) { resp in
                            Text("• \(resp)")
                                .font(.subheadline)
                        }
                    }
                }
                
                if let tags = parsedJD.tags, !tags.isEmpty {
                    Section("技能标签") {
                        FlowLayout(spacing: 8) {
                            ForEach(tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.accentColor.opacity(0.1))
                                    .foregroundColor(.accentColor)
                                    .cornerRadius(12)
                            }
                        }
                    }
                }
                
                Section("职位描述") {
                    TextEditor(text: $description)
                        .frame(minHeight: 100)
                }
            }
            .navigationTitle("解析结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("创建职位") {
                        createJob()
                    }
                    .disabled(jobTitle.isEmpty || companyName.isEmpty)
                }
            }
            .onAppear {
                // 预填数据
                jobTitle = parsedJD.jobTitle ?? ""
                companyName = parsedJD.companyName ?? ""
                location = parsedJD.location ?? ""
                salary = parsedJD.salaryRange ?? ""
                description = parsedJD.rawTextCleaned ?? ""
            }
        }
    }
    
    private func createJob() {
        let job = Job(
            companyName: companyName,
            position: jobTitle,
            status: .wishlist,
            salary: salary,
            location: location.isEmpty ? nil : location,
            description: description.isEmpty ? nil : description
        )
        onCreateJob(job)
        dismiss()
    }
}

/// 流式布局（用于标签展示）
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(in: proposal.width ?? 0, subviews: subviews, spacing: spacing)
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(in: bounds.width, subviews: subviews, spacing: spacing)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                      y: bounds.minY + result.positions[index].y),
                         proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var positions: [CGPoint] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var x: CGFloat = 0
            var y: CGFloat = 0
            var rowHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if x + size.width > maxWidth && x > 0 {
                    x = 0
                    y += rowHeight + spacing
                    rowHeight = 0
                }
                
                positions.append(CGPoint(x: x, y: y))
                rowHeight = max(rowHeight, size.height)
                x += size.width + spacing
                
                self.size.width = max(self.size.width, x)
            }
            
            self.size.height = y + rowHeight
        }
    }
}

#Preview {
    JDParseView()
        .environmentObject(DataManager())
}

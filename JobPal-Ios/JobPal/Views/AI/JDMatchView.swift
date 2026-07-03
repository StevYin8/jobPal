import SwiftUI

/// JD 匹配分析视图
struct JDMatchView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var viewModel = AIViewModel()
    
    let job: Job
    @State private var selectedResumeId: UUID?
    @State private var resumeText: String = ""
    @State private var showingResult = false
    @State private var extractedJDFromImage: String = "" // OCR 提取的 JD 文字
    @State private var isExtractingOCR = false // OCR 提取中
    @State private var ocrError: String? = nil // OCR 错误信息
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // 职位信息
                        VStack(alignment: .leading, spacing: 8) {
                            Text("分析职位")
                                .font(.headline)
                            
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(job.position)
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                    Text(job.companyName)
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if !job.salary.isEmpty {
                                    Text(job.salary)
                                        .font(.subheadline)
                                        .foregroundColor(.accentColor)
                                }
                            }
                            .padding()
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                        }
                        .padding(.horizontal)
                        
                        // 选择简历
                        VStack(alignment: .leading, spacing: 8) {
                            Text("选择简历")
                                .font(.headline)
                            
                            if dataManager.resumes.isEmpty {
                                Text("暂无简历，请先上传简历")
                                    .foregroundColor(.secondary)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(12)
                            } else {
                                ForEach(dataManager.resumes) { resume in
                                    ResumeSelectionRow(
                                        resume: resume,
                                        isSelected: selectedResumeId == resume.id
                                    ) {
                                        selectedResumeId = resume.id
                                        loadResumeText(resume)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        
                        // 简历预览（如果有文本）
                        if !resumeText.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("简历内容预览")
                                    .font(.headline)
                                
                                Text(resumeText.prefix(200) + (resumeText.count > 200 ? "..." : ""))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(12)
                            }
                            .padding(.horizontal)
                        }
                        
                        // 匹配模式提示
                        VStack(alignment: .leading, spacing: 8) {
                            Text("分析模式")
                                .font(.headline)
                            
                            HStack(spacing: 8) {
                                Image(systemName: matchModeIcon)
                                    .foregroundColor(matchModeColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(matchModeTitle)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                    Text(matchModeDescription)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding()
                            .background(matchModeColor.opacity(0.1))
                            .cornerRadius(12)
                            
                            // OCR 提取状态
                            if isExtractingOCR {
                                HStack {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                    Text("正在从图片提取职位信息...")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.top, 4)
                            }
                            
                            if let error = ocrError {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.orange)
                                    .padding(.top, 4)
                            }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.vertical)
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: analyzeMatch) {
                        HStack {
                            if viewModel.isLoading || isExtractingOCR {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "chart.bar.doc.horizontal")
                            }
                            Text(分析模式ButtonText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(canAnalyze ? Color.accentColor : Color.gray)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(!canAnalyze || viewModel.isLoading || isExtractingOCR)
                }
                .padding()
                .background(Color(.systemBackground))
            }
            .navigationTitle("AI 匹配分析")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingResult) {
                if let result = viewModel.matchResult {
                    JDMatchResultView(result: result, job: job)
                }
            }
            .alert("今日 AI 使用已达上限", isPresented: $viewModel.showRateLimitAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("免费版每月可使用 15 次基础 AI 对话；JD 匹配分析是 Pro 功能。")
            }
            .alert("错误", isPresented: $viewModel.showError) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
            .onAppear {
                // 默认选择默认简历或第一份简历
                if let defaultResume = dataManager.getDefaultResume() {
                    selectedResumeId = defaultResume.id
                    loadResumeText(defaultResume)
                } else if let firstResume = dataManager.resumes.first {
                    selectedResumeId = firstResume.id
                    loadResumeText(firstResume)
                }
            }
        }
    }
    
    // MARK: - 匹配模式计算
    
    /// 当前匹配模式
    private var currentMatchMode: JDMatchMode {
        // 第一级：有文字版职位描述
        if let jdText = job.description, !jdText.isEmpty {
            return .full
        }
        
        // 第二级：有职位链接
        if let url = job.jobUrl, !url.isEmpty {
            return .url
        }
        
        // 第三级：有图片版职位描述，已提取文字
        if !extractedJDFromImage.isEmpty {
            return .full
        }
        
        // 第三级：有图片版职位描述，未提取（需要 OCR）
        if let paths = job.descriptionImagePaths, !paths.isEmpty {
            return .full // 会在 analyzeMatch 中触发 OCR
        }
        
        // 第四级：没有职位信息，使用推断模式
        return .infer
    }
    
    /// 是否需要 OCR 提取
    private var needsOCRExtraction: Bool {
        job.description == nil || job.description!.isEmpty
            && (job.jobUrl == nil || job.jobUrl!.isEmpty)
            && extractedJDFromImage.isEmpty
            && job.descriptionImagePaths != nil
            && !job.descriptionImagePaths!.isEmpty
    }
    
    /// 是否可以分析
    private var canAnalyze: Bool {
        // 只要有简历就可以分析（因为有推断模式保底）
        selectedResumeId != nil && !resumeText.isEmpty
    }
    
    /// 匹配模式图标
    private var matchModeIcon: String {
        switch currentMatchMode {
        case .full:
            if needsOCRExtraction {
                return "doc.text.image"
            }
            return "doc.text.fill"
        case .url:
            return "link"
        case .infer:
            return "sparkles"
        }
    }
    
    /// 匹配模式颜色
    private var matchModeColor: Color {
        switch currentMatchMode {
        case .full: return .green
        case .url: return .blue
        case .infer: return .orange
        }
    }
    
    /// 匹配模式标题
    private var matchModeTitle: String {
        switch currentMatchMode {
        case .full:
            if needsOCRExtraction {
                return "图片 OCR 识别模式"
            }
            return "完整 JD 匹配模式"
        case .url:
            return "链接获取模式"
        case .infer:
            return "AI 推断模式"
        }
    }
    
    /// 匹配模式描述
    private var matchModeDescription: String {
        switch currentMatchMode {
        case .full:
            if needsOCRExtraction {
                return "将从职位图片中提取文字后分析"
            }
            return "使用完整的职位描述进行精准匹配"
        case .url:
            return "将从职位链接获取 JD 后分析"
        case .infer:
            return "根据职位、公司、薪资等信息推断市场常见要求"
        }
    }
    
    /// 分析按钮文字
    private var 分析模式ButtonText: String {
        if needsOCRExtraction {
            return "提取并分析"
        }
        return "分析匹配度"
    }
    
    private func loadResumeText(_ resume: Resume) {
        // 使用 ResumeTextExtractor 从简历文件提取文本
        if let extractedText = ResumeTextExtractor.shared.extractText(from: resume) {
            resumeText = extractedText
        } else {
            // 提取失败时清空文本
            resumeText = ""
            print("⚠️ Failed to extract text from resume: \(resume.name)")
        }
    }
    
    private func analyzeMatch() {
        Task {
            var jdText: String? = job.description
            var matchMode = currentMatchMode
            
            // 如果需要 OCR 提取
            if needsOCRExtraction, let paths = job.descriptionImagePaths, !paths.isEmpty {
                isExtractingOCR = true
                ocrError = nil
                
                // 异步提取图片文字
                if let extracted = await ImageTextExtractor.shared.extractTextAsync(from: paths) {
                    extractedJDFromImage = extracted
                    jdText = extracted
                    matchMode = .full
                    print("✅ OCR 提取成功: \(extracted.prefix(100))...")
                } else {
                    ocrError = "图片文字提取失败，将使用 AI 推断模式"
                    matchMode = .infer
                    print("⚠️ OCR 提取失败，回退到推断模式")
                }
                
                isExtractingOCR = false
            }
            
            // 根据模式调用 API
            switch matchMode {
            case .full:
                guard let text = jdText, !text.isEmpty else {
                    // 如果仍然没有 JD，回退到推断模式
                    await performInferMatch()
                    return
                }
                await viewModel.matchJD(
                    resumeText: resumeText,
                    jdText: text,
                    jobTitle: job.position,
                    companyName: job.companyName,
                    matchMode: .full
                )
                
            case .url:
                guard let url = job.jobUrl, !url.isEmpty else {
                    await performInferMatch()
                    return
                }
                await viewModel.matchJD(
                    resumeText: resumeText,
                    jdUrl: url,
                    jobTitle: job.position,
                    companyName: job.companyName,
                    matchMode: .url
                )
                
            case .infer:
                await performInferMatch()
            }
            
            if viewModel.matchResult != nil {
                showingResult = true
            }
        }
    }
    
    /// 执行推断匹配
    private func performInferMatch() async {
        await viewModel.matchJD(
            resumeText: resumeText,
            jobTitle: job.position,
            companyName: job.companyName,
            location: job.location,
            salary: job.salary.isEmpty ? nil : job.salary,
            matchMode: .infer
        )
    }
}

/// 简历选择行
struct ResumeSelectionRow: View {
    let resume: Resume
    let isSelected: Bool
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? .accentColor : .gray)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(resume.name)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    Text(resume.fileType.uppercased() + " • " + resume.fileSize)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                if resume.isDefault {
                    Text("默认")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.1))
                        .foregroundColor(.accentColor)
                        .cornerRadius(4)
                }
            }
            .padding()
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color(.systemGray6))
            .cornerRadius(12)
        }
    }
}

/// JD 匹配结果视图
struct JDMatchResultView: View {
    @Environment(\.dismiss) private var dismiss
    let result: JDMatchResponse
    let job: Job
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // 分数展示
                    VStack(spacing: 8) {
                        ZStack {
                            Circle()
                                .stroke(Color.gray.opacity(0.2), lineWidth: 12)
                                .frame(width: 120, height: 120)
                            
                            Circle()
                                .trim(from: 0, to: CGFloat(result.score) / 100)
                                .stroke(result.levelColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .frame(width: 120, height: 120)
                                .rotationEffect(.degrees(-90))
                            
                            VStack(spacing: 2) {
                                Text("\(result.score)")
                                    .font(.system(size: 36, weight: .bold))
                                Text("分")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Text(result.levelText)
                            .font(.headline)
                            .foregroundColor(result.levelColor)
                    }
                    .padding(.top)
                    
                    // 职位信息
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(job.position)
                                .font(.headline)
                            Text(job.companyName)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)
                    
                    // 总结
                    if let summary = result.summary, !summary.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("AI 总结", systemImage: "text.quote")
                                .font(.headline)
                            Text(summary)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    // 优势亮点
                    if !result.highlights.isEmpty {
                        MatchSection(
                            title: "优势亮点",
                            icon: "checkmark.circle.fill",
                            iconColor: .green,
                            items: result.highlights
                        )
                    }
                    
                    // 不足之处
                    if !result.gaps.isEmpty {
                        MatchSection(
                            title: "不足之处",
                            icon: "exclamationmark.triangle.fill",
                            iconColor: .orange,
                            items: result.gaps
                        )
                    }
                    
                    // 简历优化建议
                    if !result.suggestionsForResume.isEmpty {
                        MatchSection(
                            title: "简历优化建议",
                            icon: "pencil.circle.fill",
                            iconColor: .blue,
                            items: result.suggestionsForResume
                        )
                    }
                    
                    // 求职建议
                    if !result.suggestionsForDecision.isEmpty {
                        MatchSection(
                            title: "求职建议",
                            icon: "lightbulb.fill",
                            iconColor: .yellow,
                            items: result.suggestionsForDecision
                        )
                    }
                }
                .padding(.bottom, 32)
            }
            .navigationTitle("匹配分析结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
}

/// 匹配结果分区
struct MatchSection: View {
    let title: String
    let icon: String
    let iconColor: Color
    let items: [String]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundColor(iconColor)
            
            VStack(alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .foregroundColor(.secondary)
                        Text(item)
                            .font(.subheadline)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }
}

#Preview {
    JDMatchView(job: Job(
        companyName: "字节跳动",
        position: "高级后端工程师",
        salary: "40-60K",
        description: "负责后端系统开发..."
    ))
    .environmentObject(DataManager())
}

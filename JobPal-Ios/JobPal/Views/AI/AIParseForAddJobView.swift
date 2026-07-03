import SwiftUI
import PhotosUI
import UIKit

/// 输入模式枚举
enum AIParseInputMode: String, CaseIterable {
    case text = "文字"
    case image = "图片"
}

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
    
    // 图片描述相关
    @Binding var descriptionImages: [UIImage]
    @Binding var descriptionType: DescriptionType
    
    @State private var jdText = ""
    @State private var isProcessing = false  // 防重复点击
    @State private var inputMode: AIParseInputMode = .text
    
    // 图片选择相关 - 支持多选
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var isExtractingText = false
    
    private let maxImageCount = 5
    
    /// 检测输入是否为 URL
    private var isInputURL: Bool {
        let trimmed = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else { return false }
        return url.scheme == "http" || url.scheme == "https"
    }
    
    /// 是否可以解析
    private var canParse: Bool {
        switch inputMode {
        case .text:
            return !jdText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image:
            return !selectedImages.isEmpty
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 模式选择器
                inputModeSelector
                    .padding(.top, 16)
                    .padding(.horizontal)
                
                // 内容区域
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if inputMode == .text {
                            textInputView
                        } else {
                            imageInputView
                        }
                    }
                    .padding(.top, 16)
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: parseAndFill) {
                        HStack {
                            if viewModel.isLoading || isExtractingText {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text(statusText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(canParse && !viewModel.isLoading && !isExtractingText ? Color.accentColor : Color.gray)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(!canParse || viewModel.isLoading || isProcessing || isExtractingText)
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
                Text("免费版每月可使用 15 次基础 AI 对话；智能解析 JD 是 Pro 功能。")
            }
            .alert("错误", isPresented: $viewModel.showError) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
        }
    }
    
    /// 状态文字
    private var statusText: String {
        if isExtractingText {
            return "识别图片中..."
        } else if viewModel.isLoading {
            return "解析中..."
        } else {
            return "智能解析并填充"
        }
    }
    
    /// 模式选择器
    private var inputModeSelector: some View {
        HStack(spacing: 0) {
            ForEach(AIParseInputMode.allCases, id: \.self) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        inputMode = mode
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .text ? "text.alignleft" : "photo")
                        Text(mode.rawValue)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(inputMode == mode ? .white : .primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(inputMode == mode ? Color.accentColor : Color.clear)
                    )
                }
            }
        }
        .padding(4)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    /// 文字输入视图
    private var textInputView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("粘贴职位描述或链接，AI 将自动提取信息")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            // 文本输入框
            ZStack(alignment: .topLeading) {
                if jdText.isEmpty {
                    Text("粘贴职位链接或 JD 文本...")
                        .foregroundColor(.gray.opacity(0.5))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                }
                
                TextEditor(text: $jdText)
                    .padding(12)
                    .opacity(jdText.isEmpty ? 0.25 : 1)
            }
            .frame(minHeight: 300)
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
            
            // 链接提示
            if isInputURL {
                Label("检测到链接，将从网页获取信息", systemImage: "globe")
                    .font(.caption)
                    .foregroundColor(.blue)
                    .padding(.horizontal)
            }
        }
    }
    
    /// 图片输入视图
    private var imageInputView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("上传职位截图，AI 自动识别并提取信息")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(selectedImages.count)/\(maxImageCount)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            
            // 图片选择区域
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    // 已选图片
                    ForEach(0..<selectedImages.count, id: \.self) { index in
                        ZStack(alignment: .topTrailing) {
                            // 序号标签
                            ZStack(alignment: .topLeading) {
                                Image(uiImage: selectedImages[index])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 140, height: 180)
                                    .clipped()
                                    .cornerRadius(12)
                                
                                // 序号
                                Text("\(index + 1)")
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor)
                                    .clipShape(Circle())
                                    .offset(x: 8, y: 8)
                            }
                            
                            // 删除按钮
                            Button {
                                _ = withAnimation {
                                    selectedImages.remove(at: index)
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .shadow(color: .black.opacity(0.3), radius: 2)
                            }
                            .offset(x: -8, y: 8)
                        }
                    }
                    
                    // 添加图片按钮
                    if selectedImages.count < maxImageCount {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: maxImageCount - selectedImages.count,
                            matching: .images
                        ) {
                            VStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.system(size: 32, weight: .light))
                                Text("添加")
                                    .font(.subheadline)
                            }
                            .foregroundColor(.secondary)
                            .frame(width: 140, height: 180)
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                                    .foregroundColor(.gray.opacity(0.5))
                            )
                        }
                        .onChange(of: selectedPhotoItems) { newItems in
                            Task { await loadSelectedPhotos(newItems) }
                        }
                    }
                }
                .padding(.horizontal)
            }
            
            // 提示文字
            if selectedImages.isEmpty {
                Text("支持从招聘软件截图，最多可上传 \(maxImageCount) 张")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .padding(.horizontal)
            } else {
                Text("点击图片右上角 × 可删除")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .padding(.horizontal)
            }
        }
    }
    
    private func parseAndFill() {
        // 防止重复点击
        guard !isProcessing else { return }
        isProcessing = true
        
        Task {
            defer { isProcessing = false }
            
            // 根据输入模式选择解析方式
            switch inputMode {
            case .text:
                if isInputURL {
                    let url = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
                    await viewModel.parseJDFromURL(url: url)
                } else {
                    await viewModel.parseJD(jdText: jdText)
                }
                
            case .image:
                // 先提取图片文字，再解析
                let extractedText = await extractTextFromImages()
                guard !extractedText.isEmpty else {
                    await MainActor.run {
                        viewModel.errorMessage = "未能从图片中识别到文字"
                        viewModel.showError = true
                    }
                    return
                }
                await viewModel.parseJD(jdText: extractedText)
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
                } else if isInputURL && inputMode == .text {
                    // 如果是 URL 输入但解析结果没有 source_url，使用输入的 URL
                    jobUrl = jdText.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                
                // 如果是图片模式，将图片传递给职位描述
                if inputMode == .image && !selectedImages.isEmpty {
                    descriptionImages = selectedImages
                    descriptionType = .images
                }
                
                // 关闭视图
                dismiss()
            }
        }
    }
    
    /// 加载选中的多张图片
    private func loadSelectedPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        
        for item in items {
            do {
                if let data = try await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        if selectedImages.count < maxImageCount {
                            selectedImages.append(image)
                        }
                    }
                }
            } catch {
                print("⚠️ 加载图片失败: \(error)")
            }
        }
        
        // 清空选择器
        await MainActor.run {
            selectedPhotoItems = []
        }
    }
    
    /// 使用 Vision OCR 从图片提取文字，返回合并后的文本
    private func extractTextFromImages() async -> String {
        guard !selectedImages.isEmpty else { return "" }
        
        await MainActor.run { isExtractingText = true }
        
        var extractedTexts: [String] = []
        
        for image in selectedImages {
            if let text = await ImageTextExtractor.shared.extractTextAsync(from: image), !text.isEmpty {
                extractedTexts.append(text)
            }
        }
        
        await MainActor.run { isExtractingText = false }
        
        return extractedTexts.joined(separator: "\n\n")
    }
}

#Preview {
    AIParseForAddJobView(
        companyName: .constant(""),
        position: .constant(""),
        salary: .constant(""),
        location: .constant(""),
        description: .constant(""),
        jobUrl: .constant(""),
        descriptionImages: .constant([]),
        descriptionType: .constant(.text)
    )
}

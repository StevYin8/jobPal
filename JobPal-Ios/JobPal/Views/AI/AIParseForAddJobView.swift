import SwiftUI
import PhotosUI
import UIKit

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
    
    // 图片选择相关
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImages: [UIImage] = []
    @State private var isExtractingText = false
    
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
                        
                        // 图片上传区域
                        VStack(alignment: .leading, spacing: 12) {
                            Text("或上传职位截图")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            // 已选图片预览
                            if !selectedImages.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(selectedImages.indices, id: \.self) { index in
                                            ZStack(alignment: .topTrailing) {
                                                Image(uiImage: selectedImages[index])
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 120, height: 160)
                                                    .clipped()
                                                    .cornerRadius(8)
                                                
                                                Button {
                                                    selectedImages.remove(at: index)
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .font(.title3)
                                                        .foregroundColor(.white)
                                                        .shadow(radius: 2)
                                                }
                                                .padding(4)
                                            }
                                        }
                                        
                                        // 添加更多图片按钮
                                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                            VStack {
                                                Image(systemName: "plus")
                                                    .font(.title2)
                                                Text("添加")
                                                    .font(.caption)
                                            }
                                            .foregroundColor(.secondary)
                                            .frame(width: 80, height: 100)
                                            .background(Color(.systemGray6))
                                            .cornerRadius(8)
                                        }
                                    }
                                }
                                
                                // OCR识别按钮
                                Button {
                                    Task { await extractTextFromImages() }
                                } label: {
                                    HStack {
                                        if isExtractingText {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle())
                                        } else {
                                            Image(systemName: "text.viewfinder")
                                        }
                                        Text(isExtractingText ? "识别中..." : "识别图片文字")
                                    }
                                    .font(.subheadline)
                                    .foregroundColor(.blue)
                                }
                                .disabled(isExtractingText)
                                .padding(.top, 4)
                            } else {
                                // 上传图片按钮
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    VStack(spacing: 12) {
                                        Image(systemName: "photo.on.rectangle.angled")
                                            .font(.system(size: 32))
                                            .foregroundColor(.secondary)
                                        Text("点击选择职位截图")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                        Text("支持从招聘软件截图")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 32)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                                            .foregroundColor(.gray.opacity(0.5))
                                    )
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }
                }
                .onChange(of: selectedPhotoItem) { _, newValue in
                    Task { await loadSelectedPhoto(newValue) }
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
    
    /// 加载选中的图片
    private func loadSelectedPhoto(_ item: PhotosPickerItem?) async {
        guard let item = item else { return }
        
        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    selectedImages.append(image)
                    selectedPhotoItem = nil
                }
            }
        } catch {
            print("⚠️ 加载图片失败: \(error)")
        }
    }
    
    /// 使用 Vision OCR 从图片提取文字
    private func extractTextFromImages() async {
        guard !selectedImages.isEmpty else { return }
        
        await MainActor.run { isExtractingText = true }
        
        var extractedTexts: [String] = []
        
        for image in selectedImages {
            if let text = await ImageTextExtractor.shared.extractTextAsync(from: image), !text.isEmpty {
                extractedTexts.append(text)
            }
        }
        
        await MainActor.run {
            isExtractingText = false
            
            if !extractedTexts.isEmpty {
                let combinedText = extractedTexts.joined(separator: "\n\n")
                // 将识别的文字填充到输入框
                if jdText.isEmpty {
                    jdText = combinedText
                } else {
                    jdText += "\n\n" + combinedText
                }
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

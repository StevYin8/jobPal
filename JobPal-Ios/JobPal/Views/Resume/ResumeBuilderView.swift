//
//  ResumeBuilderView.swift
//  JobPal
//
//  简历制作和优化主视图
//

import SwiftUI

struct ResumeBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    // 模式：从头制作或优化现有简历
    let mode: ResumeBuilderMode
    // 如果是优化模式，传入现有的简历
    let existingResume: Resume?
    
    @StateObject private var viewModel = ResumeBuilderViewModel()
    @State private var isProcessing = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showSuccess = false
    @State private var generatedResumeContent: String = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 顶部标题区域
                headerView
                
                // 表单内容
                if viewModel.isLoading {
                    ProgressView("正在生成简历...")
                        .progressViewStyle(CircularProgressViewStyle(tint: .primaryAccent))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        ResumeInfoFormView(
                            resumeInfo: $viewModel.resumeInfo,
                            isOptimizing: mode == .optimize
                        )
                        .padding()
                    }
                }
                
                // 底部操作按钮
                actionButton
            }
            .background(Color.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                    .foregroundColor(.secondaryText)
                }
            }
            .alert("错误", isPresented: $showError) {
                Button("确定") {
                    showError = false
                }
            } message: {
                Text(errorMessage)
            }
            .alert("简历生成成功", isPresented: $showSuccess) {
                Button("保存到简历管理") {
                    saveGeneratedResume()
                    dismiss()
                }
                Button("预览") {
                    // TODO: 实现预览功能
                }
            } message: {
                Text("AI 已根据您的信息生成了优化的简历内容。")
            }
            .onAppear {
                setupInitialData()
            }
        }
    }
    
    // MARK: - Subviews
    
    private var headerView: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "4F46E5"), Color(hex: "7C3AED")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode == .create ? "从头制作简历" : "优化现有简历")
                        .font(.headline)
                        .foregroundColor(.primaryText)
                    
                    Text(mode == .create ? "填写基本信息，AI 将为您生成专业简历" : "基于现有简历进行智能优化")
                        .font(.subheadline)
                        .foregroundColor(.secondaryText)
                }
            }
            
            if mode == .optimize, let resume = existingResume {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(resume.name)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.primaryText)
                        
                        Text("\(resume.fileType.uppercased()) • \(resume.fileSize)")
                            .font(.caption)
                            .foregroundColor(.secondaryText)
                    }
                    
                    Spacer()
                    
                    if resume.isDefault {
                        Text("默认")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primaryAccent.opacity(0.1))
                            .foregroundColor(.primaryAccent)
                            .cornerRadius(4)
                    }
                }
                .padding()
                .background(Color.tertiaryBackground)
                .cornerRadius(12)
            }
        }
        .padding()
        .background(Color.secondaryBackground)
    }
    
    private var actionButton: some View {
        Button(action: generateResume) {
            HStack {
                if isProcessing {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: "wand.and.stars")
                }
                Text(mode == .create ? "生成简历" : "优化简历")
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                Group {
                    if canGenerate {
                        LinearGradient(
                            colors: [Color(hex: "4F46E5"), Color(hex: "7C3AED")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.gray.opacity(0.5)
                    }
                }
            )
            .foregroundColor(.white)
            .cornerRadius(12)
        }
        .disabled(!canGenerate || isProcessing)
        .padding()
    }
    
    // MARK: - Computed Properties
    
    private var title: String {
        mode == .create ? "制作简历" : "优化简历"
    }
    
    private var canGenerate: Bool {
        !viewModel.resumeInfo.basicInfo.name.isEmpty &&
        !viewModel.resumeInfo.basicInfo.position.isEmpty
    }
    
    // MARK: - Logic
    
    private func setupInitialData() {
        if mode == .optimize, let resume = existingResume {
            // 提取现有简历内容用于优化
            Task {
                if let extractedText = ResumeTextExtractor.shared.extractText(from: resume) {
                    await MainActor.run {
                        viewModel.resumeInfo.existingResumeContent = extractedText
                    }
                }
            }
        }
    }
    
    private func generateResume() {
        guard canGenerate else { return }
        
        isProcessing = true
        showError = false
        
        Task {
            do {
                let content = try await viewModel.generateResume()
                await MainActor.run {
                    generatedResumeContent = content
                    showSuccess = true
                    isProcessing = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    showError = true
                    isProcessing = false
                }
            }
        }
    }
    
    private func saveGeneratedResume() {
        let title = "AI简历_\(formattedDate())"
        if let url = PDFExportService.shared.generatePDF(from: generatedResumeContent, title: title) {
            let fileSize = PDFExportService.shared.getFileSize(at: url)
            let resume = Resume(
                name: title,
                lastUpdated: Date(),
                fileType: "PDF",
                fileSize: fileSize,
                fileURL: url
            )
            dataManager.addResume(resume)
        }
    }
    
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter.string(from: Date())
    }
}

// MARK: - Resume Builder Mode

enum ResumeBuilderMode {
    case create  // 从头制作
    case optimize // 优化现有
}

// MARK: - Preview

struct ResumeBuilderView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeBuilderView(mode: .create, existingResume: nil)
            .environmentObject(DataManager())
    }
}
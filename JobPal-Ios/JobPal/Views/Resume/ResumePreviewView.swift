//
//  ResumePreviewView.swift
//  JobPal
//
//  简历预览视图
//

import SwiftUI

struct ResumePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    let resumeContent: String
    let isOptimized: Bool
    let originalResume: Resume?
    
    @State private var isSaving = false
    @State private var showSaveSuccess = false
    @State private var showSaveError = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // 标题
                    if isOptimized {
                        Text("优化后的简历")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.primaryText)
                    } else {
                        Text("生成的简历")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.primaryText)
                    }
                    
                    // 预览内容
                    MarkdownTextView(resumeContent)
                        .padding()
                        .background(Color.tertiaryBackground)
                        .cornerRadius(12)
                        .frame(maxWidth: .infinity)
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle(isOptimized ? "简历预览" : "简历预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                    .foregroundColor(.secondaryText)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        saveResume()
                    }
                    .disabled(isSaving)
                }
            }
            .alert("保存成功", isPresented: $showSaveSuccess) {
                Button("确定") {
                    dismiss()
                }
            } message: {
                Text("简历已保存到简历管理")
            }
            .alert("保存失败", isPresented: $showSaveError) {
                Button("确定") {}
            } message: {
                Text("无法保存简历，请重试")
            }
        }
    }
    
    private func saveResume() {
        isSaving = true
        
        Task {
            do {
                // 生成 PDF
                let title = isOptimized ? "优化简历_\(formattedDate())" : "新简历_\(formattedDate())"
                guard let pdfURL = PDFExportService.shared.generatePDF(from: resumeContent, title: title) else {
                    throw NSError(domain: "PDFExport", code: 1, userInfo: [NSLocalizedDescriptionKey: "PDF生成失败"])
                }
                
                // 获取文件大小
                let fileSize = PDFExportService.shared.getFileSize(at: pdfURL)
                
                // 创建 Resume 对象
                let newResume = Resume(
                    name: title,
                    lastUpdated: Date(),
                    fileType: "PDF",
                    fileSize: fileSize,
                    fileURL: pdfURL
                )
                
                // 保存到数据管理器
                await MainActor.run {
                    dataManager.addResume(newResume)
                    showSaveSuccess = true
                }
            } catch {
                await MainActor.run {
                    showSaveError = true
                }
            }
            
            await MainActor.run {
                isSaving = false
            }
        }
    }
    
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter.string(from: Date())
    }
}

#Preview {
    ResumePreviewView(
        resumeContent: "# 张三\n\n**前端工程师**\n\n- 3年工作经验\n- 熟练掌握 React、Vue\n- 有良好的团队协作能力",
        isOptimized: false,
        originalResume: nil
    )
    .environmentObject(DataManager())
}
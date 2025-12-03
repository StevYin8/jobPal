//
//  ResumeSelectionSheet.swift
//  JobPal
//
//  Resume selection sheet for JD match analysis
//

import SwiftUI

/// Sheet for selecting a resume to analyze against a job
struct ResumeSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    let job: Job
    let onSelect: (Resume, String) -> Void  // Returns resume and extracted text
    
    @State private var selectedResumeId: UUID?
    @State private var isExtracting = false
    @State private var extractionError: String?
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // AI分析标题区域
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .cornerRadius(8)
                        
                        Text("AI分析岗位匹配度")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.primaryText)
                    }
                    
                    Text("AI将分析您的简历与该岗位的匹配程度，并给出优化建议")
                        .font(.caption)
                        .foregroundColor(.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .padding(.horizontal)
                .background(Color.tertiaryBackground)
                
                // Job info header
                jobInfoHeader
                    .padding()
                    .background(Color.tertiaryBackground)
                
                if dataManager.resumes.isEmpty {
                    emptyStateView
                } else {
                    resumeListView
                }
                
                Spacer()
                
                // Action button
                actionButton
                    .padding()
            }
            .background(Color.background)
            .navigationTitle("选择简历")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                    .foregroundColor(.secondaryText)
                }
            }
            .alert("提取失败", isPresented: .constant(extractionError != nil)) {
                Button("确定") {
                    extractionError = nil
                }
            } message: {
                Text(extractionError ?? "")
            }
            .onAppear {
                // Default select the default resume or first one
                if let defaultResume = dataManager.getDefaultResume() {
                    selectedResumeId = defaultResume.id
                } else if let first = dataManager.resumes.first {
                    selectedResumeId = first.id
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    private var jobInfoHeader: some View {
        HStack(spacing: 12) {
            // Company avatar
            ZStack {
                Circle()
                    .fill(Color.primaryAccent.opacity(0.15))
                    .frame(width: 44, height: 44)
                
                Text(String(job.companyName.prefix(1)))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primaryAccent)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(job.position)
                    .font(.headline)
                    .foregroundColor(.primaryText)
                Text(job.companyName)
                    .font(.subheadline)
                    .foregroundColor(.secondaryText)
            }
            
            Spacer()
            
            if !job.salary.isEmpty {
                Text(job.salary)
                    .font(.subheadline)
                    .foregroundColor(.primaryAccent)
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
            
            Image(systemName: "doc.text")
                .font(.system(size: 48))
                .foregroundColor(.tertiaryText)
            
            Text("暂无简历")
                .font(.headline)
                .foregroundColor(.primaryText)
            
            Text("请先在「我的」页面上传简历")
                .font(.subheadline)
                .foregroundColor(.secondaryText)
            
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
    
    private var resumeListView: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("选择用于匹配分析的简历")
                    .font(.subheadline)
                    .foregroundColor(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 16)
                
                ForEach(dataManager.resumes) { resume in
                    ResumeOptionRow(
                        resume: resume,
                        isSelected: selectedResumeId == resume.id
                    ) {
                        selectedResumeId = resume.id
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 16)
        }
    }
    
    private var actionButton: some View {
        Button(action: startAnalysis) {
            HStack {
                if isExtracting {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: "wand.and.stars")
                }
                Text("开始 AI 分析")
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                Group {
                    if canAnalyze {
                        LinearGradient(
                            colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        LinearGradient(
                            colors: [Color.gray, Color.gray],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                }
            )
            .foregroundColor(.white)
            .cornerRadius(12)
        }
        .disabled(!canAnalyze || isExtracting)
    }
    
    // MARK: - Logic
    
    private var canAnalyze: Bool {
        selectedResumeId != nil && !dataManager.resumes.isEmpty
    }
    
    private func startAnalysis() {
        guard let resumeId = selectedResumeId,
              let resume = dataManager.resumes.first(where: { $0.id == resumeId }) else {
            return
        }
        
        isExtracting = true
        
        // Extract resume text
        DispatchQueue.global(qos: .userInitiated).async {
            let extractedText = ResumeTextExtractor.shared.extractText(from: resume)
            
            DispatchQueue.main.async {
                isExtracting = false
                
                if let text = extractedText, !text.isEmpty {
                    dismiss()
                    onSelect(resume, text)
                } else {
                    extractionError = "无法提取简历内容，请确保简历文件有效"
                }
            }
        }
    }
}

// MARK: - Resume Option Row

struct ResumeOptionRow: View {
    let resume: Resume
    let isSelected: Bool
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                // Selection indicator
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(isSelected ? .primaryAccent : .tertiaryText)
                
                // Resume icon
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.tertiaryBackground)
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: resume.fileType.lowercased() == "pdf" ? "doc.fill" : "doc.text.fill")
                        .foregroundColor(.primaryAccent)
                }
                
                // Resume info
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(resume.name)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(.primaryText)
                            .lineLimit(1)
                        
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
                    
                    Text("\(resume.fileType.uppercased()) • \(resume.fileSize)")
                        .font(.caption)
                        .foregroundColor(.secondaryText)
                }
                
                Spacer()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isSelected ? Color.primaryAccent.opacity(0.08) : Color.secondaryBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.primaryAccent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    ResumeSelectionSheet(job: Job(
        companyName: "字节跳动",
        position: "高级后端工程师",
        salary: "40-60K"
    )) { resume, text in
        print("Selected: \(resume.name), text length: \(text.count)")
    }
    .environmentObject(DataManager())
}

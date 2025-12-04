//
//  AddInterviewInputSheet.swift
//  JobPal
//
//  添加面试输入弹框 - 支持文字和图片输入，带 Tab 切换
//

import SwiftUI
import PhotosUI

enum InterviewInputTab: Int, CaseIterable {
    case text = 0
    case image = 1
    
    var title: String {
        switch self {
        case .text: return "ai.add.interview.tab.text".localized
        case .image: return "ai.add.interview.tab.image".localized
        }
    }
    
    var icon: String {
        switch self {
        case .text: return "text.alignleft"
        case .image: return "photo"
        }
    }
}

struct AddInterviewInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    
    @Binding var resultText: String
    @Binding var resultImages: [UIImage]
    @Binding var resultJob: Job?
    let onConfirm: () -> Void
    
    @State private var selectedTab: InterviewInputTab = .text
    @State private var inputText: String = ""
    @State private var selectedJob: Job? = nil
    @State private var showJobPicker: Bool = false
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var isLoadingImages: Bool = false
    
    private var canSubmit: Bool {
        guard selectedJob != nil else { return false }
        switch selectedTab {
        case .text:
            return !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image:
            return !selectedImages.isEmpty
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Tab 切换
                tabSwitcher
                
                // 可滚动内容
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 关联职位（必填）
                        jobSelectionSection
                        
                        // 根据 Tab 显示不同内容
                        if selectedTab == .text {
                            textTabContent
                        } else {
                            imageTabContent
                        }
                    }
                    .padding(.bottom, 20)
                }
                
                // 底部按钮
                submitButtonSection
            }
            .navigationTitle("ai.add.interview.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(leading: cancelButton)
            .sheet(isPresented: $showJobPicker) {
                JobPickerSheet(selectedJob: $selectedJob)
                    .environmentObject(dataManager)
            }
        }
    }
    
    // MARK: - 取消按钮
    private var cancelButton: some View {
        Button("common.cancel".localized) {
            dismiss()
        }
    }
    
    // MARK: - Tab 切换器
    private var tabSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(InterviewInputTab.allCases, id: \.rawValue) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                        Text(tab.title)
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(selectedTab == tab ? Color.accentColor : Color.clear)
                    .foregroundColor(selectedTab == tab ? .white : .primary)
                }
            }
        }
        .background(Color(.systemGray5))
        .cornerRadius(10)
        .padding(.horizontal)
        .padding(.top, 12)
    }
    
    // MARK: - 关联职位选择
    private var jobSelectionSection: some View {
        Button {
            showJobPicker = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ai.add.interview.related.job".localized)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let job = selectedJob {
                        Text("\(job.position) @ \(job.companyName)")
                            .font(.subheadline)
                            .foregroundColor(.primary)
                    } else {
                        Text("ai.add.interview.select.job".localized)
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                }
                Spacer()
                Image(systemName: "link")
                    .foregroundColor(.accentColor)
            }
            .padding()
            .background(Color.accentColor.opacity(0.1))
            .cornerRadius(12)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - 文字 Tab 内容
    private var textTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 说明文字
            Text("ai.add.interview.text.hint".localized)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            // 文本输入框
            ZStack(alignment: .topLeading) {
                if inputText.isEmpty {
                    Text("ai.add.interview.text.placeholder".localized)
                        .font(.body)
                        .foregroundColor(Color.gray)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
                
                TextEditor(text: $inputText)
                    .font(.body)
                    .frame(minHeight: 180)
                    .padding(8)
                    .scrollContentBackground(.hidden)
            }
            .background(Color(.systemGray6))
            .cornerRadius(12)
            .padding(.horizontal)
            
            // 示例提示
            exampleSection
        }
    }
    
    // MARK: - 图片 Tab 内容
    private var imageTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 说明文字
            HStack {
                Text("ai.add.interview.image.hint".localized)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(selectedImages.count)/5")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            
            // 图片网格
            imageGridSection
            
            // 提示文字
            Text("ai.add.interview.image.support".localized)
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal)
        }
    }
    
    // MARK: - 图片网格
    private let imageSize: CGFloat = 100
    
    private var imageGridSection: some View {
        LazyVGrid(columns: [
            GridItem(.fixed(imageSize), spacing: 12),
            GridItem(.fixed(imageSize), spacing: 12),
            GridItem(.fixed(imageSize), spacing: 12)
        ], spacing: 12) {
            // 添加按钮
            if selectedImages.count < 5 {
                PhotosPicker(
                    selection: $selectedItems,
                    maxSelectionCount: 5 - selectedImages.count,
                    matching: .images
                ) {
                    VStack(spacing: 8) {
                        if isLoadingImages {
                            ProgressView()
                        } else {
                            Image(systemName: "plus")
                                .font(.title)
                            Text("ai.add.interview.add".localized)
                                .font(.subheadline)
                        }
                    }
                    .foregroundColor(.gray)
                    .frame(width: imageSize, height: imageSize)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                            .foregroundColor(.gray.opacity(0.5))
                    )
                }
                .disabled(isLoadingImages)
                .onChange(of: selectedItems) { items in
                    loadImages(from: items)
                }
            }
            
            // 已选图片
            ForEach(0..<selectedImages.count, id: \.self) { idx in
                makeImagePreview(at: idx)
            }
        }
        .padding(.horizontal)
    }
    
    private func makeImagePreview(at index: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            Image(uiImage: selectedImages[index])
                .resizable()
                .scaledToFill()
                .frame(width: imageSize, height: imageSize)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            
            Button(action: { removeImage(at: index) }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.white)
                    .shadow(color: Color.black.opacity(0.3), radius: 2)
            }
            .offset(x: 6, y: -6)
        }
    }
    
    private func removeImage(at index: Int) {
        guard index < selectedImages.count else { return }
        withAnimation(.spring(response: 0.3)) {
            selectedImages.remove(at: index)
        }
    }
    
    // MARK: - 示例提示
    private var exampleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ai.add.interview.example.title".localized)
                .font(.caption)
                .fontWeight(.medium)
            
            Text("ai.add.interview.example.content".localized)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineSpacing(4)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }
    
    // MARK: - 提交按钮区域
    private var submitButtonSection: some View {
        VStack(spacing: 0) {
            Divider()
            
            Button(action: submitContent) {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                    Text("ai.add.interview.start".localized)
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(canSubmit ? Color.accentColor : Color.gray.opacity(0.5))
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .disabled(!canSubmit)
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Color(.systemBackground))
    }
    
    // MARK: - Methods
    
    private func loadImages(from items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        
        isLoadingImages = true
        
        Task {
            var newImages: [UIImage] = []
            
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    if let compressed = compressImage(image, maxSize: 1024) {
                        newImages.append(compressed)
                    }
                }
            }
            
            await MainActor.run {
                let total = selectedImages + newImages
                selectedImages = Array(total.prefix(5))
                selectedItems = []
                isLoadingImages = false
            }
        }
    }
    
    private func compressImage(_ image: UIImage, maxSize: CGFloat) -> UIImage? {
        let size = image.size
        let ratio = min(maxSize / size.width, maxSize / size.height)
        
        if ratio >= 1 { return image }
        
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return result
    }
    
    private func submitContent() {
        resultText = inputText
        resultImages = selectedImages
        resultJob = selectedJob
        dismiss()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            onConfirm()
        }
    }
}

// MARK: - 职位选择器

struct JobPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @Binding var selectedJob: Job?
    
    var body: some View {
        NavigationView {
            List {
                if dataManager.jobs.isEmpty {
                    Text("ai.add.interview.no.jobs".localized)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(dataManager.jobs) { job in
                        Button {
                            selectedJob = job
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(job.position)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                    Text(job.companyName)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if selectedJob?.id == job.id {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.accentColor)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("ai.add.interview.select.job.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("common.cancel".localized) {
                dismiss()
            })
        }
    }
}

// MARK: - Preview

#Preview {
    AddInterviewInputSheet(
        resultText: .constant(""),
        resultImages: .constant([]),
        resultJob: .constant(nil),
        onConfirm: { print("Confirmed!") }
    )
    .environmentObject(DataManager())
}

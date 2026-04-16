import SwiftUI
import UniformTypeIdentifiers
import MobileCoreServices
import QuickLook
import WebKit
import PDFKit

// MARK: - Resume Management View
/// 简历管理主视图，包含简历列表、添加、预览和AI优化功能
struct ResumeManagementView: View {
    @EnvironmentObject var dataManager: DataManager
    
    @State private var isAddingResume = false
    @State private var selectedResumeForOptimization: Resume? = nil
    @State private var selectedResumeForWorkspace: Resume? = nil
    @State private var selectedResume: Resume? = nil
    @State private var showPreview = false
    @State private var previewURL: URL? = nil
    @State private var showNoFileAlert = false
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false

    private var latestResume: Resume? {
        dataManager.resumes.sorted { $0.lastUpdated > $1.lastUpdated }.first
    }

    private var aiEntryTitle: String {
        "简历 Agent"
    }

    private var aiEntrySubtitle: String {
        "分析你的资料，帮你定制更适合目标岗位的专业简历"
    }

    private var aiEntryStatusSummary: [(String, String)] {
        [
            ("最近版本", latestResume?.name ?? "还没有生成结果"),
            ("目标岗位", currentTargetPosition),
            ("当前状态", currentAgentStatus)
        ]
    }

    private var currentTargetPosition: String {
        let position = UserProfileManager.shared.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return position.isEmpty ? "未设置目标岗位" : position
    }

    private var currentAgentStatus: String {
        if dataManager.resumes.isEmpty {
            return "建议先做一次诊断并生成首稿"
        }
        if dataManager.getSubscriptionStatus() {
            return "可继续优化已有简历或新建投递版"
        }
        return "当前为免费版，AI 定制与导出需要专业版"
    }

    private var aiEntryBadgeText: String {
        dataManager.getSubscriptionStatus() ? "专业版工作台" : "免费版可体验"
    }

    private var aiEntryHighlights: [String] {
        [
            latestResume == nil ? "还没有最近版本，建议先生成首稿" : "最近版本可随时继续优化",
            currentTargetPosition,
            dataManager.getSubscriptionStatus() ? "已解锁 AI 定制与导出" : "升级后解锁完整 AI 能力"
        ]
    }
    
    // 获取应用沙盒文档目录
    let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    
    // 升级提示弹窗
    @ViewBuilder
    private var upgradePromptOverlay: some View {
        UpgradePromptView(
            title: LocalizedStrings.upgradePromptTitle.localized,
            message: "upgrade.prompt.message.resume".localized,
            onUpgrade: {
                showingUpgradePrompt = false
                showingSubscriptionUpgrade = true
            },
            onCancel: {
                showingUpgradePrompt = false
            }
        )
    }
    
    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 顶部说明
                    VStack(alignment: .leading, spacing: 8) {
                        Text("resume.management.title".localized)
                            .font(.system(size: 22, weight: .bold))
                            .padding(.bottom, 4)
                        
                        Text("resume.management.subtitle".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    
                    // AI 入口：收口为结果导向的简历 Agent 主入口
                    NavigationLink(destination: AIResumeWorkspaceView(
                        preferredResume: nil,
                        entryMode: .createFromProfile
                    )
                    .environmentObject(dataManager)) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(alignment: .top, spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(Color.white.opacity(0.16))
                                        .frame(width: 46, height: 46)
                                    Image(systemName: "wand.and.stars.inverse")
                                        .font(.system(size: 18, weight: .semibold))
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 8) {
                                        Text(aiEntryTitle)
                                            .font(.system(size: 19, weight: .bold))
                                        Text(aiEntryBadgeText)
                                            .font(.system(size: 11, weight: .semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(Color.white.opacity(0.14))
                                            .cornerRadius(999)
                                    }
                                    Text(aiEntrySubtitle)
                                        .font(.system(size: 13))
                                        .opacity(0.92)
                                        .lineSpacing(3)
                                }

                                Spacer()

                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.system(size: 20, weight: .semibold))
                                    .opacity(0.95)
                            }

                            VStack(spacing: 10) {
                                ForEach(aiEntryStatusSummary, id: \.0) { item in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(item.0)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.88))
                                            .frame(width: 60, alignment: .leading)
                                        Text(item.1)
                                            .font(.system(size: 12))
                                            .foregroundColor(.white)
                                            .lineLimit(2)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.12))
                                    .cornerRadius(10)
                                }
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(aiEntryHighlights, id: \.self) { item in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.white)
                                            .padding(.top, 2)
                                        Text(item)
                                            .font(.system(size: 12))
                                            .foregroundColor(.white.opacity(0.92))
                                    }
                                }
                            }
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "7C3AED"), Color(hex: "DB2777")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(20)
                        .shadow(color: Color(hex: "A855F7").opacity(0.22), radius: 14, x: 0, y: 10)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.horizontal, 16)
                    .accessibilityIdentifier("resume_management_ai_workspace_button")
                    
                    // 简历列表
                    if !dataManager.resumes.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(dataManager.resumes) { resume in
                                ResumeRow(
                                    resume: resume,
                                    onPreview: {
                                        selectedResume = resume
                                        if let fileURL = resume.fileURL {
                                            previewURL = fileURL
                                            showPreview = true
                                        } else {
                                            showNoFileAlert = true
                                        }
                                    },
                                    onOptimize: {
                                        if !dataManager.getSubscriptionStatus() {
                                            showingUpgradePrompt = true
                                            return
                                        }
                                        selectedResumeForWorkspace = resume
                                        selectedResumeForOptimization = resume
                                    },
                                    onEdit: {
                                        selectedResume = resume
                                        isAddingResume = true
                                    },
                                    onSetDefault: {
                                        dataManager.setDefaultResume(id: resume.id)
                                    },
                                    onDelete: {
                                        dataManager.deleteResume(withId: resume.id)
                                    }
                                )
                                
                                if dataManager.resumes.last?.id != resume.id {
                                    Divider()
                                        .padding(.leading, 76)
                                }
                            }
                        }
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                    }
                    
                    // 添加简历按钮
                    Button(action: {
                        // 检查免费版限制
                        if !dataManager.canAddNewResume() {
                            showingUpgradePrompt = true
                            return
                        }
                        
                        selectedResume = nil
                        isAddingResume = true
                    }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                            
                            Text("resume.management.add.button".localized)
                                .font(.system(size: 16, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.primaryAccent)
                        .cornerRadius(12)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, dataManager.resumes.isEmpty ? 16 : 8)
                    
                    // 使用贴士
                    VStack(alignment: .leading, spacing: 12) {
                        Text("resume.management.tips.title".localized)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "lightbulb.fill")
                                .font(.system(size: 16))
                                .foregroundColor(Color(hex: "FF9500"))
                                .frame(width: 24)
                            
                            Text("resume.management.tips.1".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(4)
                        }
                        
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "lightbulb.fill")
                                .font(.system(size: 16))
                                .foregroundColor(Color(hex: "FF9500"))
                                .frame(width: 24)
                            
                            Text("resume.management.tips.2".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .lineSpacing(4)
                        }
                    }
                    .padding(16)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationBarTitle("resume.management.title".localized, displayMode: .inline)
            .sheet(isPresented: $isAddingResume) {
                AddResumeView(existingResume: selectedResume) { newResume in
                    if let resume = newResume {
                        if selectedResume != nil {
                            // 更新现有简历
                            dataManager.updateResume(resume)
                        } else {
                            // 添加新简历
                            dataManager.addResume(resume)
                        }
                    }
                }
            }
            if let selectedResumeForWorkspace {
                NavigationLink(
                    destination: AIResumeWorkspaceView(
                        preferredResume: selectedResumeForWorkspace,
                        entryMode: .optimizeExisting
                    )
                    .environmentObject(dataManager),
                    isActive: Binding(
                        get: { self.selectedResumeForWorkspace != nil },
                        set: { isActive in
                            if !isActive {
                                self.selectedResumeForWorkspace = nil
                            }
                        }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            }
            if let selectedResumeForOptimization {
                NavigationLink(
                    destination: AIResumeWorkspaceView(
                        preferredResume: selectedResumeForOptimization,
                        entryMode: .optimizeExisting
                    )
                    .environmentObject(dataManager),
                    isActive: Binding(
                        get: { self.selectedResumeForOptimization != nil },
                        set: { isActive in
                            if !isActive {
                                self.selectedResumeForOptimization = nil
                            }
                        }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            }
        }
        .sheet(isPresented: $showPreview, onDismiss: {
            // 清理状态
            previewURL = nil
        }) {
            if let url = previewURL {
                ResumePreviewView(
                    fileURL: url,
                    resume: selectedResume,
                    onDelete: {
                        if let resume = selectedResume {
                            dataManager.deleteResume(withId: resume.id)
                        }
                    },
                    onReplace: {
                        if let _ = selectedResume {
                            isAddingResume = true
                        }
                    }
                )
            }
        }
        .alert(isPresented: $showNoFileAlert) {
            Alert(
                title: Text("resume.management.no.file".localized),
                message: Text("resume.management.no.file.message".localized),
                dismissButton: .default(Text(LocalizedStrings.commonOK.localized))
            )
        }
        .sheet(isPresented: $showingSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
            }
        }
        .onAppear {
            // 重置状态，确保没有残留的 sheet 状态
            showPreview = false
            previewURL = nil
            print("ResumeManagementView loaded - AI button should be visible!") // 调试日志
        }
        .overlay {
            if showingUpgradePrompt {
                upgradePromptOverlay
            }
        }
    }
}

// MARK: - Resume Preview View
// 修改简历预览视图，增加返回按钮
struct ResumePreviewView: View {
    var fileURL: URL
    var resume: Resume?
    var onDelete: (() -> Void)?
    var onReplace: (() -> Void)?
    
    @Environment(\.presentationMode) var presentationMode
    @State private var fileExists = false
    @State private var showingDeleteConfirm = false
    
    init(fileURL: URL, resume: Resume? = nil, onDelete: (() -> Void)? = nil, onReplace: (() -> Void)? = nil) {
        self.fileURL = fileURL
        self.resume = resume
        self.onDelete = onDelete
        self.onReplace = onReplace
    }
    
    var body: some View {
        VStack {
            if fileExists {
                QuickLookPreview(url: fileURL)
                    .ignoresSafeArea()
                    .overlay(
                        VStack {
                            HStack {
                                Button(action: {
                                    presentationMode.wrappedValue.dismiss()
                                }) {
                                    Text("resume.management.done".localized)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(Color.black.opacity(0.6))
                                        .cornerRadius(20)
                                }
                                .padding([.top, .leading], 16)
                                
                                Spacer()
                            }
                            Spacer()
                        }
                    )
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 48))
                        .foregroundColor(Color.secondaryText)
                    
                    Text("resume.management.file.not.exist".localized)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text("resume.management.file.moved".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
                    // 操作按钮组
                    VStack(spacing: 12) {
                        // 更换文件按钮
                        if onReplace != nil {
                            Button(action: {
                                presentationMode.wrappedValue.dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                    onReplace?()
                                }
                            }) {
                                HStack {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                    Text("resume.management.replace.file".localized)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                            }
                        }
                        
                        // 删除简历按钮
                        if onDelete != nil {
                            Button(action: {
                                showingDeleteConfirm = true
                            }) {
                                HStack {
                                    Image(systemName: "trash")
                                    Text("resume.management.delete".localized)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.red.opacity(0.1))
                                .foregroundColor(.red)
                                .cornerRadius(8)
                            }
                        }
                        
                        // 返回按钮
                        Button("resume.management.done".localized) {
                            presentationMode.wrappedValue.dismiss()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 40)
                    .padding(.top, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(UIColor.systemBackground))
                .alert(isPresented: $showingDeleteConfirm) {
                    Alert(
                        title: Text("resume.management.delete.confirm.title".localized),
                        message: Text("resume.management.delete.confirm.message".localized),
                        primaryButton: .destructive(Text("resume.management.delete".localized)) {
                            presentationMode.wrappedValue.dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                onDelete?()
                            }
                        },
                        secondaryButton: .cancel()
                    )
                }
            }
        }
        .onAppear {
            // 检查文件是否存在
            fileExists = FileManager.default.fileExists(atPath: fileURL.path)
            print("检查文件存在性: \(fileURL.path) - 存在: \(fileExists)")
        }
    }
}

// MARK: - QuickLook Preview
// QuickLook预览
struct QuickLookPreview: UIViewControllerRepresentable {
    var url: URL
    
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        
        // 设置预览控制器的外观
        controller.navigationController?.navigationBar.isHidden = true
        
        return controller
    }
    
    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        // 刷新数据源
        uiViewController.reloadData()
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
        let parent: QuickLookPreview
        
        init(_ parent: QuickLookPreview) {
            self.parent = parent
        }
        
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            return 1
        }
        
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            print("预览文件: \(parent.url.path)")
            return parent.url as QLPreviewItem
        }
        
        // 禁用编辑功能
        func previewController(_ controller: QLPreviewController, editingModeFor previewItem: QLPreviewItem) -> QLPreviewItemEditingMode {
            return .disabled
        }
    }
}

// MARK: - Resume Row
struct ResumeRow: View {
    var resume: Resume
    var onPreview: () -> Void
    var onOptimize: () -> Void
    var onEdit: () -> Void
    var onSetDefault: () -> Void
    var onDelete: () -> Void
    
    @State private var thumbnailImage: UIImage? = nil
    
    var body: some View {
        HStack(spacing: 16) {
            // 可点击区域：缩略图 + 文件信息
            HStack(spacing: 16) {
                // 文件缩略图
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(hex: "E9F0FC"))
                        .frame(width: 52, height: 68)
                    
                    if let thumbnail = thumbnailImage {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 52, height: 68)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        VStack(spacing: 3) {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 20))
                                .foregroundColor(Color(hex: "4A86E8"))
                            
                            Text(resume.fileType)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color(hex: "4A86E8"))
                        }
                    }
                }
                .onAppear {
                    loadThumbnail()
                }
                
                // 文件信息
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(resume.name)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        
                        if resume.isDefault {
                            Text("resume.management.default".localized)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: "007AFF"))
                                .cornerRadius(4)
                        }
                    }
                    
                    Text("resume.management.last.updated".localized(with: formatDate(resume.lastUpdated)))
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onPreview()
            }
            
            Spacer()
            
            Menu {
                Button(action: onPreview) {
                    Label("resume.management.preview".localized, systemImage: "eye")
                }

                Button(action: onOptimize) {
                    Label("优化简历", systemImage: "sparkles.rectangle.stack")
                }
                
                Button(action: onEdit) {
                    Label("resume.management.edit".localized, systemImage: "pencil")
                }
                
                Button(action: onSetDefault) {
                    Label("resume.management.set.default".localized, systemImage: "checkmark.circle")
                }
                
                Divider()
                
                Button(role: .destructive, action: onDelete) {
                    Label("resume.management.delete".localized, systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "8E8E93"))
                    .rotationEffect(.degrees(90))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
    
    func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if LanguageManager.shared.currentLanguage == .chinese {
        formatter.dateFormat = "yyyy年MM月dd日"
        } else {
            formatter.dateFormat = "MMM dd, yyyy"
        }
        return formatter.string(from: date)
    }
    
    private func loadThumbnail() {
        guard let fileURL = resume.fileURL else { return }
        
        DispatchQueue.global(qos: .userInitiated).async {
            var thumbnail: UIImage? = nil
            
            if fileURL.pathExtension.lowercased() == "pdf" {
                // PDF 缩略图
                if let pdfDocument = PDFDocument(url: fileURL),
                   let pdfPage = pdfDocument.page(at: 0) {
                    let pageRect = pdfPage.bounds(for: .mediaBox)
                    let scale: CGFloat = 52.0 / pageRect.width
                    let scaledSize = CGSize(width: 52, height: pageRect.height * scale)
                    
                    let renderer = UIGraphicsImageRenderer(size: scaledSize)
                    thumbnail = renderer.image { context in
                        UIColor.white.setFill()
                        context.fill(CGRect(origin: .zero, size: scaledSize))
                        
                        context.cgContext.translateBy(x: 0, y: scaledSize.height)
                        context.cgContext.scaleBy(x: scale, y: -scale)
                        pdfPage.draw(with: .mediaBox, to: context.cgContext)
                    }
                }
            }
            
            DispatchQueue.main.async {
                self.thumbnailImage = thumbnail
            }
        }
    }
}

// MARK: - Add Resume View
struct AddResumeView: View {
    @Environment(\.presentationMode) var presentationMode
    
    @State private var resumeName = ""
    @State private var isShowingDocumentPicker = false
    @State private var selectedFileURL: URL? = nil
    @State private var selectedFileSize = ""
    @State private var selectedFileType = ""
    @State private var savedFileURL: URL? = nil
    @State private var showAlert = false
    @State private var alertMessage = ""
    
    var existingResume: Resume?
    var onComplete: (Resume?) -> Void
    
    init(existingResume: Resume? = nil, onComplete: @escaping (Resume?) -> Void) {
        self.existingResume = existingResume
        self.onComplete = onComplete
        
        // 初始化状态变量
        _resumeName = State(initialValue: existingResume?.name ?? "")
        _selectedFileSize = State(initialValue: existingResume?.fileSize ?? "")
        _selectedFileType = State(initialValue: existingResume?.fileType ?? "")
        _selectedFileURL = State(initialValue: existingResume?.fileURL)
        _savedFileURL = State(initialValue: existingResume?.fileURL)
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 表单内容
                VStack(spacing: 20) {
                    TextField("resume.management.name".localized, text: $resumeName)
                        .padding()
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    
                    // 文件选择
                    Button(action: {
                        isShowingDocumentPicker = true
                    }) {
                        HStack {
                            Image(systemName: "doc.badge.plus")
                                .font(.system(size: 20))
                            
                            Text(selectedFileURL == nil ? "resume.management.select.file".localized : selectedFileURL!.lastPathComponent)
                                .font(.system(size: 16))
                                .lineLimit(1)
                            
                            Spacer()
                            
                            if selectedFileURL != nil {
                                Text("\(selectedFileType) · \(selectedFileSize)")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color.secondaryText)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color(hex: "F5F5F5"))
                        .cornerRadius(8)
                    }
                    .foregroundColor(.primary)
                    
                    Spacer()
                }
                .padding(20)
            }
            .navigationBarTitle("resume.management.add.title".localized, displayMode: .inline)
            .navigationBarItems(
                leading: Button(LocalizedStrings.commonCancel.localized) {
                    presentationMode.wrappedValue.dismiss()
                    onComplete(nil)
                },
                trailing: Button(LocalizedStrings.commonSave.localized) {
                    // 验证是否有文件
                    if let _ = savedFileURL ?? selectedFileURL {
                        let newResume = existingResume != nil 
                            ? Resume(
                                id: existingResume!.id,
                                name: resumeName.isEmpty ? "未命名简历" : resumeName,
                                lastUpdated: Date(),
                                fileType: selectedFileType.isEmpty ? "PDF" : selectedFileType,
                                fileSize: selectedFileSize,
                                fileURL: savedFileURL ?? selectedFileURL
                              )
                            : Resume(
                                name: resumeName.isEmpty ? "未命名简历" : resumeName,
                                lastUpdated: Date(),
                                fileType: selectedFileType.isEmpty ? "PDF" : selectedFileType,
                                fileSize: selectedFileSize,
                                fileURL: savedFileURL ?? selectedFileURL
                              )
                        
                        presentationMode.wrappedValue.dismiss()
                        onComplete(newResume)
                    } else {
                        // 显示错误提示
                        alertMessage = "resume.management.select.file.prompt".localized
                        showAlert = true
                    }
                }
                .disabled(selectedFileURL == nil)
            )
            .sheet(isPresented: $isShowingDocumentPicker) {
                DocumentPicker(
                    selectedFileURL: $selectedFileURL, 
                    selectedFileSize: $selectedFileSize,
                    selectedFileType: $selectedFileType,
                    savedFileURL: $savedFileURL
                )
            }
            .alert(isPresented: $showAlert) {
                Alert(
                    title: Text("resume.management.alert.title".localized),
                    message: Text(alertMessage),
                    dismissButton: .default(Text(LocalizedStrings.commonOK.localized))
                )
            }
            .onAppear {
                // 添加通知监听器，接收文件选择的通知
                NotificationCenter.default.addObserver(forName: NSNotification.Name("ResumeFileSelected"), object: nil, queue: .main) { notification in
                    if let fileName = notification.userInfo?["fileName"] as? String {
                        resumeName = fileName
                    }
                }
            }
            .onDisappear {
                // 移除通知监听器
                NotificationCenter.default.removeObserver(NSNotification.Name("ResumeFileSelected"))
            }
        }
    }
}

// MARK: - Document Picker
// 文档选择器
struct DocumentPicker: UIViewControllerRepresentable {
    @Binding var selectedFileURL: URL?
    @Binding var selectedFileSize: String
    @Binding var selectedFileType: String
    @Binding var savedFileURL: URL?
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        // 根据iOS版本使用不同的初始化方法
        let picker: UIDocumentPickerViewController
        
        if #available(iOS 16.0, *) {
            // FR-04 方案B：上传阶段仅允许可解析类型（PDF/TXT）
            let supportedTypes: [UTType] = [.pdf, .plainText]
            picker = UIDocumentPickerViewController(forOpeningContentTypes: supportedTypes)
        } else {
            // iOS 15使用UTI字符串
            let documentTypes = [
                "com.adobe.pdf",    // PDF
                "public.plain-text" // TXT
            ]
            picker = UIDocumentPickerViewController(documentTypes: documentTypes, in: .open)
        }
        
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: DocumentPicker
        
        init(_ parent: DocumentPicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            
            // 设置文件URL
            parent.selectedFileURL = url
            
            // 获取文件类型
            let fileExtension = url.pathExtension.uppercased()
            parent.selectedFileType = fileExtension
            
            // 复制文件到应用沙盒中
            do {
                let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                // 使用UUID生成唯一文件名，避免文件名冲突
                let uniqueFileName = UUID().uuidString + "-" + url.lastPathComponent
                let destinationURL = documentsDirectory.appendingPathComponent(uniqueFileName)
                
                // 如果文件已存在，先删除
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                
                // 获取文件的安全书签访问权限
                let shouldStopAccessing = url.startAccessingSecurityScopedResource()
                
                // 读取文件内容
                let fileData = try Data(contentsOf: url)
                
                // 释放安全书签访问权限
                if shouldStopAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
                
                // 将文件内容写入应用沙盒
                try fileData.write(to: destinationURL)
                
                // 从复制后的文件获取准确的文件大小
                let fileSize = Int64(fileData.count)
                parent.selectedFileSize = formatFileSize(fileSize)
                
                // 更新选择的URL为复制后的目标URL
                parent.selectedFileURL = destinationURL
                parent.savedFileURL = destinationURL
                
                // 获取文件名（不含后缀）作为简历名称
                let fileName = url.deletingPathExtension().lastPathComponent
                NotificationCenter.default.post(name: NSNotification.Name("ResumeFileSelected"), object: nil, userInfo: ["fileName": fileName])
            } catch {
                print("Error copying file to app directory: \(error)")
                // 如果复制失败，至少保存原始URL
                parent.savedFileURL = url
                parent.selectedFileSize = "未知"
                
                // 获取文件名（不含后缀）作为简历名称
                let fileName = url.deletingPathExtension().lastPathComponent
                NotificationCenter.default.post(name: NSNotification.Name("ResumeFileSelected"), object: nil, userInfo: ["fileName": fileName])
            }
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
}

// MARK: - UTType Extensions
// 支持旧版本iOS的UTType扩展
extension UTType {
    static var docx: UTType {
        UTType(importedAs: "org.openxmlformats.wordprocessingml.document")
    }
    
    static var doc: UTType {
        UTType(importedAs: "com.microsoft.word.doc")
    }
}

// MARK: - Previews
struct ResumeManagementView_Previews: PreviewProvider {
    static var previews: some View {
        ResumeManagementView()
    }
}

import SwiftUI
import UniformTypeIdentifiers

// MARK: - 完整导出数据结构

/// 导出数据的根结构
struct CompleteExportData: Codable {
    let version: String // 数据版本，用于向后兼容
    let exportDate: Date
    let jobs: [ExportableJob]
    let interviews: [Interview]
    let resumes: [ExportableResume]
    let chatSessions: [ChatSession]
    var mbtiResults: [MBTIResult] = []
    
    static let currentVersion = "2.1"
    
    init(jobs: [ExportableJob], interviews: [Interview], resumes: [ExportableResume], chatSessions: [ChatSession], mbtiResults: [MBTIResult] = []) {
        self.version = Self.currentVersion
        self.exportDate = Date()
        self.jobs = jobs
        self.interviews = interviews
        self.resumes = resumes
        self.chatSessions = chatSessions
        self.mbtiResults = mbtiResults
    }
}

/// 可导出的职位（包含图片数据）
struct ExportableJob: Codable {
    let job: Job
    let descriptionImagesData: [String]? // Base64 编码的图片数据
    
    init(from job: Job) {
        self.job = job
        // 加载并编码图片
        if let imagePaths = job.descriptionImagePaths, !imagePaths.isEmpty {
            let images = JobDescriptionImageManager.shared.loadImages(fromPaths: imagePaths)
            self.descriptionImagesData = images.compactMap { image in
                image.jpegData(compressionQuality: 0.7)?.base64EncodedString()
            }
        } else {
            self.descriptionImagesData = nil
        }
    }
    
    /// 导入时恢复图片并返回更新后的 Job
    func toJobWithRestoredImages() -> Job {
        var restoredJob = job
        
        // 如果有图片数据，恢复图片
        if let imagesData = descriptionImagesData, !imagesData.isEmpty {
            var images: [UIImage] = []
            for base64String in imagesData {
                if let data = Data(base64Encoded: base64String),
                   let image = UIImage(data: data) {
                    images.append(image)
                }
            }
            
            if !images.isEmpty {
                // 保存图片并获取新路径
                let newPaths = JobDescriptionImageManager.shared.saveImages(images, forJobId: restoredJob.id)
                restoredJob.descriptionImagePaths = newPaths
            }
        }
        
        return restoredJob
    }
}

/// 可导出的简历（包含文件数据）
struct ExportableResume: Codable {
    let resume: Resume
    let fileData: String? // Base64 编码的文件数据
    let originalFileName: String?
    
    init(from resume: Resume) {
        self.resume = resume
        
        // 加载并编码简历文件
        if let fileURL = resume.fileURL,
           FileManager.default.fileExists(atPath: fileURL.path),
           let data = try? Data(contentsOf: fileURL) {
            self.fileData = data.base64EncodedString()
            self.originalFileName = fileURL.lastPathComponent
        } else {
            self.fileData = nil
            self.originalFileName = nil
        }
    }
    
    /// 导入时恢复文件并返回更新后的 Resume
    func toResumeWithRestoredFile() -> Resume {
        var restoredResume = resume
        
        // 如果有文件数据，恢复文件
        if let base64Data = fileData,
           let data = Data(base64Encoded: base64Data),
           let fileName = originalFileName {
            // 获取 Documents 目录
            if let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                // 生成唯一文件名避免冲突
                let uniqueFileName = "\(restoredResume.id.uuidString)_\(fileName)"
                let fileURL = documentsDirectory.appendingPathComponent(uniqueFileName)
                
                do {
                    try data.write(to: fileURL)
                    restoredResume.fileURL = fileURL
                } catch {
                    print("恢复简历文件失败: \(error)")
                }
            }
        }
        
        return restoredResume
    }
}

// MARK: - DataImportExportView

struct DataImportExportView: View {
    @EnvironmentObject var dataManager: DataManager
    @EnvironmentObject var cloudKitSyncManager: CloudKitSyncManager
    @ObservedObject private var databaseSyncManager = DatabaseSyncManager.shared
    @State private var showingImportPicker = false

    @State private var showingAlert = false
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @State private var isExporting = false
    @State private var isImporting = false
    
    // 升级提示弹窗
    @ViewBuilder
    private var upgradePromptOverlay: some View {
        UpgradePromptView(
            title: LocalizedStrings.upgradePromptTitle.localized,
            message: "upgrade.prompt.message.data".localized,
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
                VStack(spacing: 20) {
                    // iCloud 同步区域
                    iCloudSyncSection
                    
                    // 数据库同步区域
                    databaseSyncSection
                    
                    // 手动导入导出标题
                    VStack(spacing: 8) {
                        Text("data.sync.manual.title".localized)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        
                        Text("data.sync.manual.subtitle".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                    }
                    .padding(.top, 8)
                    
                    // 导出数据区域
                    VStack(spacing: 16) {
                        Text("data.export.title".localized)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        
                        VStack(spacing: 12) {
                            // 导出说明
                            Text("data.export.subtitle".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                            
                            // 导出按钮
                            Button(action: {
                                // 检查免费版限制
                                if !dataManager.canUseDataImportExport() {
                                    showingUpgradePrompt = true
                                    return
                                }
                                exportData()
                            }) {
                                HStack {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                    
                                    Text("data.export.button".localized)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color(hex: "007AFF"))
                                .cornerRadius(12)
                            }
                            .disabled(isExporting || dataManager.jobs.isEmpty)
                            .opacity(dataManager.jobs.isEmpty ? 0.6 : 1.0)
                            .padding(.horizontal, 20)
                            
                            if dataManager.jobs.isEmpty {
                                Text("data.export.no.data".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.secondaryText)
                                    .padding(.horizontal, 20)
                            }
                        }
                        .padding(.vertical, 16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                    }
                    
                    // 导入数据区域
                    VStack(spacing: 16) {
                        Text("data.import.title".localized)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        
                        VStack(spacing: 12) {
                            // 导入说明
                            Text("data.import.subtitle".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                            
                            // 导入按钮
                            Button(action: {
                                // 检查免费版限制
                                if !dataManager.canUseDataImportExport() {
                                    showingUpgradePrompt = true
                                    return
                                }
                                showingImportPicker = true
                            }) {
                                HStack {
                                    Image(systemName: "square.and.arrow.down")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white)
                                    
                                    Text("data.import.button".localized)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(Color(hex: "34C759"))
                                .cornerRadius(12)
                            }
                            .disabled(isImporting)
                            .padding(.horizontal, 20)
                        }
                        .padding(.vertical, 16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                    }
                    
                    // 支持格式说明
                    VStack(spacing: 12) {
                        Text("data.format.title".localized)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                        
                        VStack(spacing: 8) {
                            FormatInfoRow(
                                icon: "doc.text",
                                title: "data.format.json".localized,
                                description: "data.format.json.desc".localized,
                                fileExtension: ".json"
                            )
                        }
                        .padding(.vertical, 16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                    }
                    
                    Spacer(minLength: 20)
                }
                .padding(.top, 16)
            }
            .background(Color.background.edgesIgnoringSafeArea(.all))
            .navigationTitle("data.sync.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImportResult(result)
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button(LocalizedStrings.commonOK.localized) { }
            } message: {
                Text(alertMessage)
            }
            .sheet(isPresented: $showingSubscriptionUpgrade) {
                NavigationView {
                    SubscriptionUpgradeView()
                        .environmentObject(dataManager)
                }
            }
            
            // 升级提示弹窗
            if showingUpgradePrompt {
                upgradePromptOverlay
            }
        }
    }
    
    // MARK: - 数据库同步区域
    private var databaseSyncSection: some View {
        VStack(spacing: 16) {
            Text("data.sync.database.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            
            VStack(spacing: 12) {
                // 数据库同步说明
                Text("data.sync.database.subtitle".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                
                // 登录提示
                if !AuthService.shared.isLoggedIn {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("data.sync.database.login.required".localized)
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                    }
                    .padding(.horizontal, 20)
                }
                
                // 数据库同步开关
                HStack {
                    // 数据库图标
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(hex: "34C759").opacity(0.15))
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: "server.rack")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(Color(hex: "34C759"))
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("data.sync.database.label".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        
                        // 同步状态
                        if databaseSyncManager.isSyncing {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("data.sync.database.syncing".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.secondaryText)
                            }
                        } else if let lastSync = databaseSyncManager.lastSyncDate {
                            Text("data.sync.database.last.sync".localized(with: formatSyncDate(lastSync)))
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        } else if dataManager.databaseSyncEnabled {
                            Text("data.sync.database.never".localized)
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        }
                    }
                    
                    Spacer()
                    
                    // 开关
                    Toggle("", isOn: Binding(
                        get: { dataManager.databaseSyncEnabled },
                        set: { newValue in
                            // 只有在打开同步时才检查
                            if newValue {
                                // 检查会员状态
                                if !dataManager.canUseDataImportExport() {
                                    showingUpgradePrompt = true
                                    return
                                }
                                
                                // 检查登录状态
                                if !AuthService.shared.isLoggedIn {
                                    showAlert("data.sync.database.error".localized, "data.sync.database.login.required".localized)
                                    return
                                }
                            }
                            
                            dataManager.databaseSyncEnabled = newValue
                            if newValue {
                                triggerDatabaseSync()
                            }
                        }
                    ))
                    .toggleStyle(SwitchToggleStyle(tint: Color(hex: "34C759")))
                    .labelsHidden()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                
                // 同步按钮组
                if dataManager.databaseSyncEnabled {
                    HStack(spacing: 12) {
                        // 同步按钮
                        Button(action: {
                            triggerDatabaseSync()
                        }) {
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 14, weight: .medium))
                                Text("data.sync.database.sync.now".localized)
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundColor(Color(hex: "34C759"))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 16)
                            .background(Color(hex: "34C759").opacity(0.1))
                            .cornerRadius(8)
                        }
                        .disabled(databaseSyncManager.isSyncing)
                        .opacity(databaseSyncManager.isSyncing ? 0.5 : 1.0)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .padding(.vertical, 16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
            .padding(.horizontal, 16)
        }
    }
    
    // MARK: - iCloud 同步区域
    private var iCloudSyncSection: some View {
        VStack(spacing: 16) {
            Text("data.sync.icloud.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            
            VStack(spacing: 12) {
                // iCloud 同步说明
                Text("data.sync.icloud.subtitle".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                
                // iCloud 可用性提示
                if !cloudKitSyncManager.iCloudAvailable && dataManager.iCloudSyncEnabled {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Text("data.sync.icloud.unavailable".localized)
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                    }
                    .padding(.horizontal, 20)
                }
                
                // iCloud 开关
                HStack {
                    // iCloud 图标
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(hex: "007AFF").opacity(0.15))
                            .frame(width: 40, height: 40)
                        
                        Image(systemName: "icloud.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(Color(hex: "007AFF"))
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("iCloud")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        
                        // 同步状态
                        if cloudKitSyncManager.isSyncing {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("data.sync.icloud.syncing".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(Color.secondaryText)
                            }
                        } else if let lastSync = cloudKitSyncManager.lastSyncDate {
                            Text("data.sync.icloud.last.sync".localized(with: formatSyncDate(lastSync)))
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        } else if dataManager.iCloudSyncEnabled {
                            Text("data.sync.icloud.never".localized)
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        }
                    }
                    
                    Spacer()
                    
                    // 开关
                    Toggle("", isOn: Binding(
                        get: { dataManager.iCloudSyncEnabled },
                        set: { newValue in
                            // 只有在打开同步时才检查会员状态
                            if newValue && !dataManager.canUseDataImportExport() {
                                showingUpgradePrompt = true
                                return
                            }
                            
                            // 检查 iCloud 可用性（仅在打开时）
                            if newValue && !cloudKitSyncManager.iCloudAvailable {
                                showAlert("data.sync.icloud.error".localized, "data.sync.icloud.unavailable".localized)
                                return
                            }
                            
                            dataManager.iCloudSyncEnabled = newValue
                            if newValue {
                                triggerSync()
                            }
                        }
                    ))
                    .toggleStyle(SwitchToggleStyle(tint: Color(hex: "007AFF")))
                    .labelsHidden()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                
                // 同步按钮组
                if dataManager.iCloudSyncEnabled {
                    HStack(spacing: 12) {
                        // 双向同步按钮
                        Button(action: {
                            triggerSync()
                        }) {
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 14, weight: .medium))
                                Text("data.sync.icloud.sync.now".localized)
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundColor(Color(hex: "007AFF"))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 16)
                            .background(Color(hex: "007AFF").opacity(0.1))
                            .cornerRadius(8)
                        }
                        .disabled(cloudKitSyncManager.isSyncing)
                        .opacity(cloudKitSyncManager.isSyncing ? 0.5 : 1.0)
                        
                        // // 强制上传按钮（用本地覆盖云端）
                        // Button(action: {
                        //     triggerForceUpload()
                        // }) {
                        //     HStack {
                        //         Image(systemName: "icloud.and.arrow.up")
                        //             .font(.system(size: 14, weight: .medium))
                        //         Text("强制上传")
                        //             .font(.system(size: 14, weight: .medium))
                        //     }
                        //     .foregroundColor(Color(hex: "FF9500"))
                        //     .padding(.vertical, 8)
                        //     .padding(.horizontal, 16)
                        //     .background(Color(hex: "FF9500").opacity(0.1))
                        //     .cornerRadius(8)
                        // }
                        // .disabled(cloudKitSyncManager.isSyncing)
                        // .opacity(cloudKitSyncManager.isSyncing ? 0.5 : 1.0)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            }
            .padding(.vertical, 16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
            .padding(.horizontal, 16)
        }
    }
    
    // 格式化同步日期
    private func formatSyncDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    // 触发同步
    private func triggerSync() {
        dataManager.performFullSync { result in
            switch result {
            case .success(let syncResult):
                // 计算总上传和下载数量
                let totalUploaded = syncResult.uploadedJobsCount + 
                                   syncResult.uploadedInterviewsCount + 
                                   syncResult.uploadedResumesCount +
                                   syncResult.uploadedChatSessionsCount +
                                   syncResult.uploadedMBTIResultsCount
                let totalDownloaded = syncResult.downloadedJobs.count + 
                                     syncResult.downloadedInterviews.count + 
                                     syncResult.downloadedResumes.count +
                                     syncResult.downloadedChatSessions.count +
                                     syncResult.downloadedMBTIResults.count
                let message = String(format: "data.sync.icloud.success.message".localized,
                                    totalUploaded,
                                    totalDownloaded)
                showAlert("data.sync.icloud.success".localized, message)
            case .failure(let error):
                showAlert("data.sync.icloud.error".localized, error.localizedDescription)
            }
        }
    }
    
    // 触发数据库同步
    private func triggerDatabaseSync() {
        dataManager.performDatabaseSync { result in
            switch result {
            case .success(let syncResult):
                let totalUploaded = syncResult.uploadedJobsCount + 
                                   syncResult.uploadedInterviewsCount + 
                                   syncResult.uploadedResumesCount +
                                   syncResult.uploadedChatSessionsCount +
                                   syncResult.uploadedMBTIResultsCount
                let totalDownloaded = syncResult.downloadedJobs.count + 
                                     syncResult.downloadedInterviews.count + 
                                     syncResult.downloadedResumes.count +
                                     syncResult.downloadedChatSessions.count +
                                     syncResult.downloadedMBTIResults.count
                let message = String(format: "data.sync.database.success.message".localized,
                                    totalUploaded,
                                    totalDownloaded)
                showAlert("data.sync.database.success".localized, message)
            case .failure(let error):
                showAlert("data.sync.database.error".localized, error.localizedDescription)
            }
        }
    }
    
    // 强制上传（用本地覆盖云端）
    private func triggerForceUpload() {
        dataManager.forceUploadToCloud { result in
            switch result {
            case .success(let syncResult):
                let totalUploaded = syncResult.uploadedJobsCount + 
                                   syncResult.uploadedInterviewsCount + 
                                   syncResult.uploadedResumesCount +
                                   syncResult.uploadedChatSessionsCount +
                                   syncResult.uploadedMBTIResultsCount
                let deletedCount = syncResult.deletedRecordIDs.count
                let message = "已上传 \(totalUploaded) 条数据，删除云端 \(deletedCount) 条垃圾数据"
                showAlert("强制上传成功", message)
            case .failure(let error):
                showAlert("强制上传失败", error.localizedDescription)
            }
        }
    }
    
    // 处理导入结果
    private func handleImportResult(_ result: Result<[URL], Error>) {
        isImporting = true
        
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                showAlert("data.import.failed".localized, "data.import.no.file".localized)
                isImporting = false
                return
            }
            
            importData(from: url)
            
        case .failure(let error):
            showAlert("data.import.failed".localized, "data.import.failed.message".localized(with: error.localizedDescription))
            isImporting = false
        }
    }
    
    // 导入数据
    private func importData(from url: URL) {
        do {
            guard url.startAccessingSecurityScopedResource() else {
                showAlert("data.import.failed".localized, "data.import.failed.message".localized(with: "Cannot access file"))
                isImporting = false
                return
            }
            
            defer { url.stopAccessingSecurityScopedResource() }
            
            let data = try Data(contentsOf: url)
            let fileExtension = url.pathExtension.lowercased()
            
            switch fileExtension {
            case "json":
                try importJSONData(data)
            default:
                showAlert("data.import.failed".localized, "data.import.unsupported".localized)
                isImporting = false
                return
            }
            
            showAlert("data.import.success".localized, "data.import.success.message".localized)
            
        } catch {
            showAlert("data.import.failed".localized, "data.import.failed.message".localized(with: error.localizedDescription))
        }
        
        isImporting = false
    }
    
    // 导入JSON数据
    private func importJSONData(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        // 首先尝试解析新格式（完整数据）
        if let completeData = try? decoder.decode(CompleteExportData.self, from: data) {
            importCompleteData(completeData)
            return
        }
        
        // 兼容旧格式（仅职位数据）
        let importedJobs = try decoder.decode([Job].self, from: data)
        
        DispatchQueue.main.async {
            // 过滤出不重复的职位
            let newJobs = importedJobs.filter { importedJob in
                !dataManager.jobs.contains(where: { $0.id == importedJob.id })
            }
            
            // 使用DataManager的方法添加数据并保存
            for job in newJobs {
                dataManager.addJob(job)
            }
        }
    }
    
    // 导入完整数据
    private func importCompleteData(_ data: CompleteExportData) {
        DispatchQueue.main.async {
            var importedJobsCount = 0
            var importedInterviewsCount = 0
            var importedResumesCount = 0
            var importedChatSessionsCount = 0
            var importedMBTIResultsCount = 0
            
            // 1. 导入职位（包含图片恢复）
            for exportableJob in data.jobs {
                // 检查是否已存在
                if !dataManager.jobs.contains(where: { $0.id == exportableJob.job.id }) {
                    let restoredJob = exportableJob.toJobWithRestoredImages()
                    dataManager.addJob(restoredJob)
                    importedJobsCount += 1
                }
            }
            
            // 2. 导入面试
            for interview in data.interviews {
                if !dataManager.interviews.contains(where: { $0.id == interview.id }) {
                    dataManager.addInterview(interview)
                    importedInterviewsCount += 1
                }
            }
            
            // 3. 导入简历（包含文件恢复）
            for exportableResume in data.resumes {
                if !dataManager.resumes.contains(where: { $0.id == exportableResume.resume.id }) {
                    let restoredResume = exportableResume.toResumeWithRestoredFile()
                    dataManager.addResume(restoredResume)
                    importedResumesCount += 1
                }
            }
            
            // 4. 导入AI聊天记录
            importedChatSessionsCount = importChatSessions(data.chatSessions)
            
            // 5. 导入 MBTI 测评结果
            importedMBTIResultsCount = importMBTIResults(data.mbtiResults)
            
            print("📦 导入完成: \(importedJobsCount) 职位, \(importedInterviewsCount) 面试, \(importedResumesCount) 简历, \(importedChatSessionsCount) 聊天记录, \(importedMBTIResultsCount) MBTI结果")
        }
    }
    
    // 导入聊天记录
    private func importChatSessions(_ sessions: [ChatSession]) -> Int {
        let sessionsStorageKey = "ai_chat_sessions"
        var existingSessions: [ChatSession] = []
        
        // 加载现有聊天记录
        if let data = UserDefaults.standard.data(forKey: sessionsStorageKey),
           let sessions = try? JSONDecoder().decode([ChatSession].self, from: data) {
            existingSessions = sessions
        }
        
        // 过滤出不重复的会话
        let newSessions = sessions.filter { newSession in
            !existingSessions.contains(where: { $0.id == newSession.id })
        }
        
        // 合并会话
        existingSessions.append(contentsOf: newSessions)
        
        // 保存
        if let encodedData = try? JSONEncoder().encode(existingSessions) {
            UserDefaults.standard.set(encodedData, forKey: sessionsStorageKey)
        }
        
        return newSessions.count
    }
    
    // 导入 MBTI 结果
    private func importMBTIResults(_ results: [MBTIResult]) -> Int {
        let mbtiStorageKey = "mbti_test_results"
        var existingResults: [MBTIResult] = []
        
        // 加载现有 MBTI 结果
        if let data = UserDefaults.standard.data(forKey: mbtiStorageKey),
           let results = try? JSONDecoder().decode([MBTIResult].self, from: data) {
            existingResults = results
        }
        
        // 过滤出不重复的结果
        let newResults = results.filter { newResult in
            !existingResults.contains(where: { $0.id == newResult.id })
        }
        
        // 合并结果
        existingResults.append(contentsOf: newResults)
        
        // 按测试日期排序，最新的在前
        existingResults.sort { $0.testDate > $1.testDate }
        
        // 保存
        if let encodedData = try? JSONEncoder().encode(existingResults) {
            UserDefaults.standard.set(encodedData, forKey: mbtiStorageKey)
        }
        
        // 更新 MBTITestManager
        MBTITestManager.shared.testResults = existingResults
        
        return newResults.count
    }
    
    // 导出数据
    private func exportData() {
        isExporting = true
        
        do {
            let data = try generateJSONData()
            let filename = "JobPal_Export_\(dateString()).json"
            
            saveToFiles(data: data, filename: filename)
            
        } catch {
            showAlert("data.export.failed".localized, "data.export.failed.message".localized(with: error.localizedDescription))
            isExporting = false
        }
    }
    
    // 生成JSON数据（完整数据）
    private func generateJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        
        // 准备导出数据
        let exportableJobs = dataManager.jobs.map { ExportableJob(from: $0) }
        let exportableResumes = dataManager.resumes.map { ExportableResume(from: $0) }
        let chatSessions = loadChatSessions()
        let mbtiResults = loadMBTIResults()
        
        let completeData = CompleteExportData(
            jobs: exportableJobs,
            interviews: dataManager.interviews,
            resumes: exportableResumes,
            chatSessions: chatSessions,
            mbtiResults: mbtiResults
        )
        
        return try encoder.encode(completeData)
    }
    
    // 加载聊天记录
    private func loadChatSessions() -> [ChatSession] {
        let sessionsStorageKey = "ai_chat_sessions"
        guard let data = UserDefaults.standard.data(forKey: sessionsStorageKey),
              let sessions = try? JSONDecoder().decode([ChatSession].self, from: data) else {
            return []
        }
        return sessions
    }
    
    // 加载 MBTI 结果
    private func loadMBTIResults() -> [MBTIResult] {
        let mbtiStorageKey = "mbti_test_results"
        guard let data = UserDefaults.standard.data(forKey: mbtiStorageKey),
              let results = try? JSONDecoder().decode([MBTIResult].self, from: data) else {
            return []
        }
        return results
    }
    
    // 保存到文件
    private func saveToFiles(data: Data, filename: String) {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        
        do {
            try data.write(to: tempURL)
            
            DispatchQueue.main.async {
                let activityVC = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
                
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let window = windowScene.windows.first {
                    window.rootViewController?.present(activityVC, animated: true) {
                        self.isExporting = false
                    }
                }
            }
            
        } catch {
            showAlert("data.export.failed".localized, "data.export.failed.message".localized(with: error.localizedDescription))
            isExporting = false
        }
    }
    
    // 显示提示
    private func showAlert(_ title: String, _ message: String) {
        DispatchQueue.main.async {
            alertTitle = title
            alertMessage = message
            showingAlert = true
        }
    }
    
    // 获取日期字符串
    private func dateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        return formatter.string(from: Date())
    }
}

// 格式信息行组件
struct FormatInfoRow: View {
    let icon: String
    let title: String
    let description: String
    let fileExtension: String
    
    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(hex: "007AFF").opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color(hex: "007AFF"))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text(fileExtension)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: "007AFF"))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(hex: "007AFF").opacity(0.1))
                        .cornerRadius(4)
                }
                
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
    }
}





// 导出错误枚举
enum ExportError: LocalizedError {
    case encodingFailed
    
    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "数据编码失败"
        }
    }
}



struct DataImportExportView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            DataImportExportView()
                .environmentObject(DataManager())
        }
    }
} 

import SwiftUI
import UniformTypeIdentifiers

struct DataImportExportView: View {
    @EnvironmentObject var dataManager: DataManager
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
            .navigationTitle(LocalizedStrings.profileDataImportExport.localized)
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
    
    // 生成JSON数据
    private func generateJSONData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        
        return try encoder.encode(dataManager.jobs)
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

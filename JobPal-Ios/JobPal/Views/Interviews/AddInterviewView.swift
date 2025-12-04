import SwiftUI
import UIKit

// 面试形式枚举
enum InterviewForm: CaseIterable, Identifiable, Equatable {
    case online
    case offline
    
    var id: String {
        switch self {
        case .online:
            return "online"
        case .offline:
            return "offline"
        }
    }
    
    var localizedString: String {
        switch self {
        case .online:
            return "addinterview.online".localized
        case .offline:
            return "addinterview.offline".localized
        }
    }
}

struct AddInterviewView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    
    var jobId: UUID
    var editingInterview: Interview?
    
    @State private var selectedDate = Date()
    @State private var startTime = Date()
    @State private var endTime = Date().addingTimeInterval(3600) // 默认1小时后
    @State private var interviewType: String = "视频面试"
    @State private var customInterviewType: String = ""
    @State private var showCustomTypeAlert = false
    @State private var notes = ""
    @State private var interviewForm: InterviewForm = .online
    @State private var onlineUrl: String = ""
    @State private var offlineAddress: String = ""
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false
    @State private var showingAIParseSheet = false
    @State private var showingAIUpgradePrompt = false
    @State private var isAIParsing = false  // 标记是否正在AI解析，避免自动更新endTime
    
    // 获取关联的职位
    private var job: Job? {
        dataManager.getJob(byId: jobId)
    }
    
    // 系统颜色常量
    private let bgColor = Color(UIColor.systemGray6)
    private let primaryBlue = Color(red: 0/255, green: 122/255, blue: 255/255)
    private let accentBlue = Color(UIColor(red: 0.0, green: 0.537, blue: 1.0, alpha: 1.0)) // #0088FF
    private let backgroundGray = Color(UIColor.systemGroupedBackground) // #F2F2F7
    private let cardShadow = Color.black.opacity(0.08)
    private let iconGray = Color.gray.opacity(0.6)
    private let borderColor = Color.gray.opacity(0.2)
    private let fieldBgColor = Color(UIColor.systemGray6.withAlphaComponent(0.7))
    
    // 时间格式化器
    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }
    
    // 日期格式化器
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        // 使用应用内设置的语言
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        // 根据语言环境设置日期格式
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年M月d日"
        } else {
            formatter.dateFormat = "MMM d, yyyy"
        }
        return formatter
    }
    
    // 创建5分钟间隔的时间选择器
    private var minuteInterval: Int {
        return 5
    }
    
    var isFormValid: Bool {
        return true
    }
    
    var isEditing: Bool {
        return editingInterview != nil
    }
    
    // 支持自定义类型的类型列表
    @State private var interviewTypeList: [String] = InterviewType.allCases.map { $0.rawValue }
    
    init(jobId: UUID, editingInterview: Interview? = nil) {
        self.jobId = jobId
        self.editingInterview = editingInterview
        
        // 如果是编辑现有面试，则使用现有数据初始化状态
        if let interview = editingInterview {
            _selectedDate = State(initialValue: interview.date)
            
            // 将字符串时间转换为Date
            let calendar = Calendar.current
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "HH:mm"
            
            if let startDate = dateFormatter.date(from: interview.startTime) {
                let startComponents = calendar.dateComponents([.hour, .minute], from: startDate)
                let today = calendar.startOfDay(for: Date())
                if let combinedStartDate = calendar.date(bySettingHour: startComponents.hour ?? 0, minute: startComponents.minute ?? 0, second: 0, of: today) {
                    _startTime = State(initialValue: combinedStartDate)
                }
            }
            
            if let endDate = dateFormatter.date(from: interview.endTime) {
                let endComponents = calendar.dateComponents([.hour, .minute], from: endDate)
                let today = calendar.startOfDay(for: Date())
                if let combinedEndDate = calendar.date(bySettingHour: endComponents.hour ?? 0, minute: endComponents.minute ?? 0, second: 0, of: today) {
                    _endTime = State(initialValue: combinedEndDate)
                }
            }
            
            // 使用自定义类型名称或枚举类型的原始值
            if !interview.customTypeName.isEmpty {
                _interviewType = State(initialValue: interview.customTypeName)
                // 确保自定义类型添加到类型列表中
                var types = InterviewType.allCases.map { $0.rawValue }
                if !types.contains(interview.customTypeName) {
                    types.append(interview.customTypeName)
                }
                _interviewTypeList = State(initialValue: types)
            } else {
                _interviewType = State(initialValue: interview.type.rawValue)
            }
            
            _notes = State(initialValue: interview.notes ?? "")
            
            // 判断是线上还是线下面试
            if interview.location.lowercased().contains("http") ||
               interview.location.lowercased().contains("zoom") ||
               interview.location.lowercased().contains("线上") {
                _interviewForm = State(initialValue: .online)
                _onlineUrl = State(initialValue: interview.location)
            } else {
                _interviewForm = State(initialValue: .offline)
                _offlineAddress = State(initialValue: interview.location)
            }
        }
    }
    
    // 在开始时间变化时更新结束时间（仅在手动修改时触发，AI解析时不触发）
    private func updateEndTime() {
        // AI解析时不自动更新结束时间
        guard !isAIParsing else { return }
        // 结束时间为开始时间后1小时
        endTime = startTime.addingTimeInterval(3600)
    }
    
    var body: some View {
        ZStack {
            // 背景色
            Color(UIColor.systemGroupedBackground)
                .edgesIgnoringSafeArea(.all)
            
            ScrollView {
                VStack(spacing: 20) {
                    // AI 智能解析面试通知入口（仅在新建模式显示）
                    if !isEditing {
                        Button(action: {
                            if dataManager.isSubscriptionActive {
                                showingAIParseSheet = true
                            } else {
                                showingAIUpgradePrompt = true
                            }
                        }) {
                            HStack(spacing: 12) {
                                Image(systemName: "wand.and.stars")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        LinearGradient(
                                            colors: [Color.purple, Color.blue],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .cornerRadius(12)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("AI 智能解析面试通知")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("粘贴面试通知，自动填充信息")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.secondary)
                            }
                            .padding()
                            .background(Color(UIColor.secondarySystemBackground))
                            .cornerRadius(16)
                        }
                        .padding(.horizontal, 20)
                    }
                    
                    // 面试详情部分
                    DetailCardView(title: "addinterview.interview.details".localized, icon: "calendar.badge.clock") {
                        // 修改后的日期时间选择部分
                        VStack(spacing: 16) {
                            // 面试日期
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("addinterview.interview.date".localized)
                                        .font(.system(size: 16, weight: .medium))
                                    Text("*")
                                        .foregroundColor(.red)
                                        .font(.system(size: 16, weight: .bold))
                                    Spacer()
                                }
                                
                                DatePickerField(date: $selectedDate)
                        }
                        
                            // 面试时间
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("addinterview.interview.time".localized)
                                        .font(.system(size: 16, weight: .medium))
                                    Text("*")
                                        .foregroundColor(.red)
                                        .font(.system(size: 16, weight: .bold))
                                    Spacer()
                                }
                                
                                HStack(spacing: 12) {
                                    // 开始时间
                                    TimeField(
                                        placeholder: "开始时间",
                                        time: $startTime,
                                        onChange: { updateEndTime() }
                                    )
                                    
                                    // 分隔符
                                    VStack {
                                        Spacer()
                                        Text("addinterview.to".localized)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(.secondary)
                                            .padding(.bottom, 14)
                                    }
                                    .frame(width: 30)
                                    
                                    // 结束时间
                                    TimeField(
                                        placeholder: "结束时间",
                                        time: $endTime
                                    )
                                }
                            }
                            
                            // 面试形式
                            FormField(title: "addinterview.interview.format".localized, required: false) {
                                VStack(spacing: 12) {
                                    HStack(spacing: 16) {
                                        ForEach(InterviewForm.allCases) { form in
                                            SelectButton(
                                                title: form.localizedString,
                                                isSelected: interviewForm == form,
                                                action: { interviewForm = form }
                                    )
                                        }
                                        Spacer()
                                    }
                                    
                                    if interviewForm == .online {
                                        LocationTextField(
                                            text: $onlineUrl,
                                            placeholder: "addinterview.enter.url".localized,
                                            keyboardType: .URL,
                                            icon: "link"
                                        )
                                    } else {
                                        LocationTextField(
                                            text: $offlineAddress,
                                            placeholder: "addinterview.enter.location".localized,
                                            keyboardType: .default,
                                            icon: "mappin.and.ellipse"
                                        )
                                    }
                                }
                            }
                        }
                    }
                    
                    // 面试类型部分
                    CardView(title: "addinterview.interview.type".localized, icon: "person.fill.questionmark") {
                        VStack(spacing: 16) {
                            // 面试类型按钮网格
                            LazyVGrid(columns: [
                                GridItem(.flexible()),
                                GridItem(.flexible())
                            ], spacing: 12) {
                                // 使用interviewTypeList动态显示所有面试类型（包括自定义类型）
                                ForEach(interviewTypeList, id: \.self) { type in
                                    InterviewTypeTag(
                                        title: type,
                                        isSelected: interviewType == type,
                                        action: { interviewType = type }
                                    )
                                }
                                    
                                // 自定义按钮
                                    Button(action: { showCustomTypeAlert = true }) {
                                        HStack {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 16))
                                        // 使用editingInterview的customTypeName或显示"其他"
                                        if let interview = editingInterview, !interview.customTypeName.isEmpty && !interviewTypeList.contains(interview.customTypeName) {
                                            Text(interview.customTypeName)
                                                .font(.system(size: 15))
                                        } else {
                                            Text("addinterview.other".localized)
                                                .font(.system(size: 15))
                                        }
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 10)
                                    .frame(maxWidth: .infinity)
                                        .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(borderColor, lineWidth: 1.5)
                                        )
                                    .foregroundColor(.gray)
                                }
                            }
                        }
                    }
                    
                    // 准备事项部分
                    CardView(title: "addinterview.preparation".localized, icon: "checklist") {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Image(systemName: "list.bullet.clipboard")
                                    .foregroundColor(iconGray)
                                    .font(.system(size: 16))
                                Text("addinterview.preparation.items".localized)
                                    .font(.system(size: 15, weight: .medium))
                                Spacer()
                            }
                            
                            ZStack(alignment: .topLeading) {
                                TextEditor(text: $notes)
                                    .frame(minHeight: 120)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 14)
                                    .background(bgColor)
                                    .cornerRadius(12)
                                
                                if notes.isEmpty {
                                    Text("addinterview.preparation.placeholder".localized)
                                        .font(.system(size: 15))
                                        .foregroundColor(Color.gray.opacity(0.8))
                                        .padding(.top, 18)
                                        .padding(.leading, 18)
                        }
                    }
                }
                    }
                    
                    Spacer(minLength: 30)
            }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .navigationBarTitle(isEditing ? "addinterview.edit.title".localized : "addinterview.title".localized, displayMode: .inline)
            .navigationBarItems(
                trailing: Button(action: {
                    saveInterview()
                }) {
                    Text("addinterview.save".localized)
                        .foregroundColor(accentBlue)
                        .font(.system(size: 17, weight: .medium))
                }
            )
        }
        
        // 自定义面试类型弹窗
        .overlay(
            Group {
        if showCustomTypeAlert {
                    ZStack {
                        Color.black.opacity(0.1)
                            .ignoresSafeArea()
                        
            TextFieldAlert(
                isPresented: $showCustomTypeAlert,
                text: $customInterviewType,
                title: "addinterview.custom.type.title".localized,
                message: "addinterview.custom.type.message".localized,
                confirmAction: {
                    let trimmedType = customInterviewType.trimmingCharacters(in: .whitespacesAndNewlines)
                    
                    if !trimmedType.isEmpty && !interviewTypeList.contains(trimmedType) {
                        interviewTypeList.append(trimmedType)
                        interviewType = trimmedType
                    }
                    
                    customInterviewType = ""
                }
            )
                    }
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.2), value: showCustomTypeAlert)
                }
        }
        )
        // 升级提示弹窗
        .overlay(
            Group {
                if showingUpgradePrompt {
                    UpgradePromptView(
                        title: "upgrade.prompt.title".localized,
                        message: "upgrade.prompt.message.interview".localized,
                        onUpgrade: {
                            showingUpgradePrompt = false
                            showingSubscriptionUpgrade = true
                        },
                        onCancel: {
                            showingUpgradePrompt = false
                        }
                    )
                } else if showingAIUpgradePrompt {
                    UpgradePromptView(
                        title: "upgrade.prompt.title".localized,
                        message: "upgrade.prompt.message.ai".localized,
                        onUpgrade: {
                            showingAIUpgradePrompt = false
                            showingSubscriptionUpgrade = true
                        },
                        onCancel: {
                            showingAIUpgradePrompt = false
                        }
                    )
                }
            }
        )
        .sheet(isPresented: $showingSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
            }
        }
        .sheet(isPresented: $showingAIParseSheet, onDismiss: {
            // AI解析完成后重置标志
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isAIParsing = false
            }
        }) {
            AIParseForAddInterviewView(
                job: job,
                selectedDate: $selectedDate,
                startTime: $startTime,
                endTime: $endTime,
                interviewType: $interviewType,
                notes: $notes,
                interviewForm: $interviewForm,
                onlineUrl: $onlineUrl,
                offlineAddress: $offlineAddress
            )
            .onAppear {
                isAIParsing = true
            }
        }
        .refreshOnLanguageChange()
    }
    
    private func saveInterview() {
        // 查找关联的工作信息
        guard let job = dataManager.jobs.first(where: { $0.id == jobId }) else { return }
        
        // 格式化时间
        let formattedStartTime = timeFormatter.string(from: startTime)
        let formattedEndTime = timeFormatter.string(from: endTime)
        
        // 处理面试类型
        let interviewTypeEnum: InterviewType
        var customTypeName: String? = nil
        
        // 检查是否是预定义的类型
        if let type = InterviewType.allCases.first(where: { $0.rawValue == interviewType }) {
            interviewTypeEnum = type
        } else {
            // 不是预定义类型，设置为默认类型并保存自定义名称
            interviewTypeEnum = .video
            customTypeName = interviewType
        }
        
        if let existingInterview = editingInterview {
            // 编辑模式：更新现有面试
            // 如果是线下面试且地址为空，使用职位地址
            let finalLocation: String
            if interviewForm == .online {
                finalLocation = onlineUrl
            } else {
                finalLocation = offlineAddress.isEmpty ? (job.location ?? "") : offlineAddress
            }
            
            let updatedInterview = Interview(
                id: existingInterview.id,
                jobId: jobId,
                companyName: job.companyName,
                jobTitle: job.position,
                date: selectedDate,
                startTime: formattedStartTime,
                endTime: formattedEndTime,
                location: finalLocation,
                type: interviewTypeEnum,
                status: existingInterview.status, // 保持原有状态
                customTypeName: customTypeName ?? "",
                notes: notes,
                result: existingInterview.result, // 保持原有结果
                feedback: existingInterview.feedback, // 保持原有反馈
                isAddedToCalendar: existingInterview.isAddedToCalendar // 保持原有日历状态
            )
            
            // 更新面试记录
            dataManager.updateInterview(updatedInterview)
            
            // 同时更新Job对象中的interviews数组
            if let jobIndex = dataManager.jobs.firstIndex(where: { $0.id == jobId }),
               let interviewIndex = job.interviews.firstIndex(where: { $0.id == existingInterview.id }) {
                var updatedJob = dataManager.jobs[jobIndex]
                updatedJob.interviews[interviewIndex] = updatedInterview
                dataManager.updateJob(updatedJob)
            }
        } else {
            // 添加模式：检查面试数量限制
            if !dataManager.canAddInterview(forJobId: jobId) {
                showingUpgradePrompt = true
                return
            }
            
            // 创建新面试
            // 如果是线下面试且地址为空，使用职位地址
            let finalLocation: String
            if interviewForm == .online {
                finalLocation = onlineUrl
            } else {
                finalLocation = offlineAddress.isEmpty ? (job.location ?? "") : offlineAddress
            }
            
        let newInterview = Interview(
            id: UUID(),
            jobId: jobId,
            companyName: job.companyName,
            jobTitle: job.position,
            date: selectedDate,
            startTime: formattedStartTime,
            endTime: formattedEndTime,
            location: finalLocation,
            type: interviewTypeEnum,
            status: .scheduled,
            customTypeName: customTypeName ?? "",
            notes: notes,
            result: InterviewResult.none,
            feedback: ""
        )
        
        // 添加面试记录到DataManager
        dataManager.addInterview(newInterview)
        
        // 同时更新Job对象中的interviews数组
        if let jobIndex = dataManager.jobs.firstIndex(where: { $0.id == jobId }) {
            var updatedJob = dataManager.jobs[jobIndex]
            updatedJob.interviews.append(newInterview)
            dataManager.updateJob(updatedJob)
            }
        }
        
        presentationMode.wrappedValue.dismiss()
    }
}

// 为面试详情部分设计的卡片组件
struct DetailCardView<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 卡片标题与图标
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.blue)
                
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.primary)
            }
            .padding(.bottom, 4)
            
            // 卡片内容
            content
        }
        .padding(20)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 2)
    }
}

// 专为日期选择设计的字段 - 美化版
struct DatePickerField: View {
    @Binding var date: Date
    
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年M月d日 EEEE"
        } else {
            formatter.dateFormat = "EEEE, MMM d, yyyy"
        }
        return formatter
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // 日历图标容器
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 44, height: 44)
                
                Image(systemName: "calendar")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.blue)
            }
            
            // 日期显示 + 选择器
            DatePicker(
                "",
                selection: $date,
                displayedComponents: .date
            )
            .datePickerStyle(CompactDatePickerStyle())
            .labelsHidden()
            .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
            
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(UIColor.systemGray6).opacity(0.6))
        .cornerRadius(14)
    }
}

// 专为时间选择设计的字段 - 美化版
struct TimeField: View {
    let placeholder: String
    @Binding var time: Date
    var onChange: (() -> Void)? = nil
    
    var localizedPlaceholder: String {
        if placeholder == "开始时间" {
            return "addinterview.start.time".localized
        } else if placeholder == "结束时间" {
            return "addinterview.end.time".localized
        }
        return placeholder
    }
    
    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // 标签
            Text(localizedPlaceholder)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.secondary)
            
            // 时间选择器
            HStack {
                Image(systemName: "clock")
                    .font(.system(size: 14))
                    .foregroundColor(.blue)
                
                DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(CompactDatePickerStyle())
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
                    .onChange(of: time) { _ in
                        onChange?()
                    }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(UIColor.systemGray6).opacity(0.6))
            .cornerRadius(12)
        }
        .frame(maxWidth: .infinity)
    }
}

// 卡片视图组件
struct CardView<Content: View>: View {
    let title: String
    let icon: String
    let content: Content
    
    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 卡片标题
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color(UIColor.systemBlue))
                
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.black)
            }
            
            // 卡片内容
            content
        }
        .padding(20)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 2)
    }
}

// 表单字段组件
struct FormField<Content: View>: View {
    let title: String
    let required: Bool
    let content: Content
    
    init(title: String, required: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.required = required
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                
                if required {
                    Text("*")
                        .foregroundColor(.red)
                        .font(.system(size: 16, weight: .bold))
                }
                
                Spacer()
            }
            
            content
        }
        .padding(.vertical, 6)
    }
}

// 时间选择字段
struct TimePickerField: View {
    let placeholder: String
    @Binding var time: Date
    var onChange: (() -> Void)? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(placeholder)
                .font(.system(size: 14))
                .foregroundColor(.gray)
            
            DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(CompactDatePickerStyle())
                .labelsHidden()
                .environment(\.locale, Locale(identifier: LanguageManager.shared.actualLanguage.rawValue))
                .onChange(of: time) { _ in
                    onChange?()
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
        }
        .frame(maxWidth: .infinity)
    }
}

// 位置输入字段
struct LocationTextField: View {
    @Binding var text: String
    let placeholder: String
    let keyboardType: UIKeyboardType
    let icon: String
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(Color.gray.opacity(0.7))
                .font(.system(size: 16))
            
            TextField("", text: $text)
                .placeholder(when: text.isEmpty) {
                    Text(placeholder)
                        .foregroundColor(Color.gray.opacity(0.8))
                }
                .font(.system(size: 15))
                .keyboardType(keyboardType)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Color(UIColor.systemGray6))
        .cornerRadius(10)
    }
}

// 选择按钮组件
struct SelectButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                .padding(.vertical, 10)
                .padding(.horizontal, 24)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected ? Color.blue.opacity(0.1) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: 1.5)
                        )
                )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? .blue : .gray)
    }
}

// 面试类型标签
struct InterviewTypeTag: View {
    let title: String  // rawValue 或自定义类型名称
    let isSelected: Bool
    let action: () -> Void
    
    // 获取显示名称（本地化）
    private var displayTitle: String {
        // 检查是否是预定义类型
        if let type = InterviewType.allCases.first(where: { $0.rawValue == title }) {
            return type.displayName
        }
        // 自定义类型直接显示
        return title
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                }
                
                Text(displayTitle)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.blue.opacity(0.1) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? .blue : .gray)
    }
}

// 操作按钮
struct ActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 17))
                    .foregroundColor(.blue)
                
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.primary)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(Color.gray.opacity(0.6))
            }
            .padding(.vertical, 10)
        }
    }
}

// TextField占位符扩展
extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            self
            if shouldShow {
                placeholder()
            }
        }
    }
}

struct AddInterviewView_Previews: PreviewProvider {
    static var previews: some View {
        let dataManager = DataManager()
        let jobId = dataManager.jobs[0].id
        
        return NavigationView {
            AddInterviewView(jobId: jobId)
                .environmentObject(dataManager)
        }
    }
}

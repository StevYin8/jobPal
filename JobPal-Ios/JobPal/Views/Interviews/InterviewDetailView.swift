import SwiftUI
import EventKit

struct InterviewDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @State private var showAddFeedbackAlert = false
    @State private var feedbackText = ""
    @State private var reminderSet: Bool? = nil
    @State private var showResultAlert = false // 添加结果选择弹窗状态
    @State private var showConfirmResultAlert = false // 添加结果确认弹窗状态
    @State private var showWithdrawResultAlert = false // 添加撤回结果确认弹窗状态
    @State private var pendingResult: InterviewResult = .none // 待确认的结果
    @State private var showCalendarAccessDenied = false // 日历访问被拒绝状态
    @State private var showCalendarAddedAlert = false // 添加日历重复确认弹窗状态
    @State private var showCalendarReaddAlert = false // 已添加到日历但用户仍要添加的确认弹窗
    @State private var showingEditView = false // 显示编辑页面状态
    
    var interview: Interview
    
    // 获取UIWindow的兼容方法
    func getKeyWindow() -> UIWindow? {
        // iOS 15及以上版本使用UIWindowScene
        if #available(iOS 15.0, *) {
            return UIApplication.shared.connectedScenes
                .filter { $0.activationState == .foregroundActive }
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }
        } else {
            // 旧版兼容方式
            return UIApplication.shared.windows.first(where: { $0.isKeyWindow })
        }
    }
    
    // 更新面试结果
    private func updateInterviewWithResult(_ result: InterviewResult) {
        // 如果是设置成功或失败状态，先显示确认弹窗
        if (result == .success || result == .failure) && pendingResult != result {
            pendingResult = result
            showConfirmResultAlert = true
            return
        }
        
        let newStatus: InterviewStatus = result == .none ? .scheduled : .completed
        
        let updatedInterview = Interview(
            id: interview.id,
            jobId: interview.jobId,
            companyName: interview.companyName,
            jobTitle: interview.jobTitle,
            date: interview.date,
            startTime: interview.startTime,
            endTime: interview.endTime,
            location: interview.location,
            type: interview.type,
            status: newStatus,            // 保持已完成状态
            customTypeName: interview.customTypeName,
            notes: interview.notes,
            result: result,                 // 重置结果为无
            feedback: interview.feedback,
            isAddedToCalendar: interview.isAddedToCalendar
        )
        
        // 更新面试记录
        dataManager.updateInterview(updatedInterview)
        
        // 同时更新Job对象中的interviews数组，并根据面试结果更新职位状态
        if let job = dataManager.getJob(byId: interview.jobId),
           let jobIndex = dataManager.jobs.firstIndex(where: { $0.id == interview.jobId }),
           let interviewIndex = job.interviews.firstIndex(where: { $0.id == interview.id }) {
            var updatedJob = job
            updatedJob.interviews[interviewIndex] = updatedInterview
            
            // 如果面试结果是失败，自动将职位状态改为中止
            if result == .failure {
                updatedJob.status = .rejected
                updatedJob.statusUpdatedAt = Date()
            }
            
            dataManager.updateJob(updatedJob)
        }
        
        // 不让NavigationView自动pop回上一级视图
        DispatchQueue.main.async {
            let keyWindow = getKeyWindow()
            keyWindow?.endEditing(true)
        }
    }
    
    // 撤回面试结果
    private func withdrawInterviewResult() {
        // 撤回结果，保持已完成状态但无结果
        let updatedInterview = Interview(
            id: interview.id,
            jobId: interview.jobId,
            companyName: interview.companyName,
            jobTitle: interview.jobTitle,
            date: interview.date,
            startTime: interview.startTime,
            endTime: interview.endTime,
            location: interview.location,
            type: interview.type,
            status: .completed,            // 保持已完成状态
            customTypeName: interview.customTypeName,
            notes: interview.notes,
            result: .none,                 // 重置结果为无
            feedback: interview.feedback,
            isAddedToCalendar: interview.isAddedToCalendar
        )
        
        // 更新面试记录
        dataManager.updateInterview(updatedInterview)
        
        // 同时更新Job对象中的interviews数组，并恢复职位状态
        if let job = dataManager.getJob(byId: interview.jobId),
           let interviewIndex = job.interviews.firstIndex(where: { $0.id == interview.id }) {
            var updatedJob = job
            updatedJob.interviews[interviewIndex] = updatedInterview
            // 如果职位状态是rejected，恢复为interviewing
            if updatedJob.status == .rejected {
                updatedJob.status = .interviewing
                updatedJob.statusUpdatedAt = Date()
            }
            dataManager.updateJob(updatedJob)
        }
        
        // 不让NavigationView自动pop回上一级视图
        DispatchQueue.main.async {
            let keyWindow = getKeyWindow()
            keyWindow?.endEditing(true)
        }
    }
    
    // 添加日历提醒功能
    private func addToCalendar() {
        let eventStore = EKEventStore()
        
        // iOS 17及以上版本的权限请求方式
        if #available(iOS 17.0, *) {
            Task {
                do {
                    let accessGranted = try await eventStore.requestFullAccessToEvents()
                    DispatchQueue.main.async {
                        if accessGranted {
                            createCalendarEvent(eventStore: eventStore)
                        } else {
                            self.reminderSet = false
                            self.showCalendarAccessDenied = true
                        }
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.reminderSet = false
                        print("日历访问错误: \(error.localizedDescription)")
                    }
                }
            }
        }
        // iOS 15-16版本的权限请求方式
        else if #available(iOS 15.0, *) {
            Task {
                do {
                    let status = try await eventStore.requestAccess(to: .event)
                    DispatchQueue.main.async {
                        if status {
                            createCalendarEvent(eventStore: eventStore)
                        } else {
                            self.reminderSet = false
                            self.showCalendarAccessDenied = true
                        }
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.reminderSet = false
                        print("日历访问错误: \(error.localizedDescription)")
                    }
                }
            }
        }
        // 旧版iOS的权限请求方式
        else {
        eventStore.requestAccess(to: .event) { (granted, error) in
            DispatchQueue.main.async {
                if granted && error == nil {
                        createCalendarEvent(eventStore: eventStore)
                    } else {
                        self.reminderSet = false
                        self.showCalendarAccessDenied = true
                        if let error = error {
                            print("日历访问错误: \(error.localizedDescription)")
                        }
                    }
                }
            }
        }
    }
    
    // 创建日历事件的具体实现
    private func createCalendarEvent(eventStore: EKEventStore) {
                    let event = EKEvent(eventStore: eventStore)
                    event.title = "\(interview.companyName) - \(interview.jobTitle) 面试"
                    
                    // 将字符串时间转换为Date
                    let calendar = Calendar.current
                    let dateFormatter = DateFormatter()
                    dateFormatter.dateFormat = "HH:mm"
                    
                    var startDateTime = interview.date
                    var endDateTime = interview.date
                    
        // 拆分复杂表达式以避免编译器超时
                    if let startTime = dateFormatter.date(from: interview.startTime) {
                        let startComponents = calendar.dateComponents([.hour, .minute], from: startTime)
            let hour = startComponents.hour ?? 0
            let minute = startComponents.minute ?? 0
            if let date = calendar.date(bySettingHour: hour,
                                      minute: minute,
                                                   second: 0,
                                                   of: interview.date) {
                            startDateTime = date
                        }
                    }
                    
                    if let endTime = dateFormatter.date(from: interview.endTime) {
                        let endComponents = calendar.dateComponents([.hour, .minute], from: endTime)
            let hour = endComponents.hour ?? 0
            let minute = endComponents.minute ?? 0
            if let date = calendar.date(bySettingHour: hour,
                                     minute: minute,
                                                  second: 0,
                                                  of: interview.date) {
                            endDateTime = date
                        }
                    }
                    
                    event.startDate = startDateTime
                    event.endDate = endDateTime
                    event.location = interview.location
        event.notes = "面试类型: \(interview.typeDisplayName)\n\n准备事项: \(interview.notes)"
                    
                    // 添加提醒
                    event.addAlarm(EKAlarm(relativeOffset: -3600)) // 提前1小时提醒
                    
                    event.calendar = eventStore.defaultCalendarForNewEvents
                    
                    do {
                        try eventStore.save(event, span: .thisEvent)
                        self.reminderSet = true
            
            // 更新面试状态为已添加到日历
            var updatedInterview = interview
            updatedInterview.isAddedToCalendar = true
            dataManager.updateInterview(updatedInterview)
            
            // 显示添加成功的提示
            self.showCalendarAddedAlert = true
                    } catch {
                        self.reminderSet = false
                    }
    }
    
    // 将复杂主视图拆分成几个子视图组件，避免编译器类型检查超时
    var body: some View {
        MainContentView(
            interview: interview,
            showResultAlert: $showResultAlert,
            showConfirmResultAlert: $showConfirmResultAlert,
            showWithdrawResultAlert: $showWithdrawResultAlert,
            showCalendarAccessDenied: $showCalendarAccessDenied,
            showCalendarAddedAlert: $showCalendarAddedAlert,
            showCalendarReaddAlert: $showCalendarReaddAlert,
            pendingResult: $pendingResult,
            reminderSet: $reminderSet,
            feedbackText: $feedbackText,
            showAddFeedbackAlert: $showAddFeedbackAlert,
            showingEditView: $showingEditView,
            getKeyWindow: getKeyWindow,
            addToCalendar: addToCalendar,
            createCalendarEvent: createCalendarEvent
        )
        .refreshOnLanguageChange()
    }
}

// 主内容视图
private struct MainContentView: View {
    var interview: Interview
    @Binding var showResultAlert: Bool
    @Binding var showConfirmResultAlert: Bool
    @Binding var showWithdrawResultAlert: Bool
    @Binding var showCalendarAccessDenied: Bool
    @Binding var showCalendarAddedAlert: Bool
    @Binding var showCalendarReaddAlert: Bool
    @Binding var pendingResult: InterviewResult
    @Binding var reminderSet: Bool?
    @Binding var feedbackText: String
    @Binding var showAddFeedbackAlert: Bool
    @Binding var showingEditView: Bool
    @EnvironmentObject var dataManager: DataManager
    
    // 添加获取窗口的方法引用
    var getKeyWindow: () -> UIWindow?
    var addToCalendar: () -> Void
    var createCalendarEvent: (EKEventStore) -> Void
    
    var body: some View {
        mainContent
            .navigationTitle("interview.detail.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                showingEditView = true
            }) {
                Text("interview.detail.edit".localized)
                    .foregroundColor(Color(hex: "007AFF"))
            })
            .background(
                NavigationLink(destination: AddInterviewView(jobId: interview.jobId, editingInterview: interview)
                    .environmentObject(dataManager), 
                    isActive: $showingEditView) {
                    EmptyView()
                }
                .hidden()
            )
            .background(Color.background)
            .modifier(AlertModifier(
                showAddFeedbackAlert: $showAddFeedbackAlert,
                showConfirmResultAlert: $showConfirmResultAlert,
                showWithdrawResultAlert: $showWithdrawResultAlert,
                showCalendarAccessDenied: $showCalendarAccessDenied,
                showCalendarAddedAlert: $showCalendarAddedAlert,
                showCalendarReaddAlert: $showCalendarReaddAlert,
                feedbackText: $feedbackText,
                pendingResult: $pendingResult,
                reminderSet: $reminderSet,
                interview: interview,
                dataManager: dataManager,
                getKeyWindow: getKeyWindow,
                createCalendarEvent: createCalendarEvent,
                withdrawInterviewResult: withdrawInterviewResult
            ))
    }
    
    // 主要内容视图
    private var mainContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // 基本信息
                HeaderInfoView(interview: interview)
                
                // 时间信息
                TimeInfoView(interview: interview, addToCalendar: handleAddToCalendar)
                
                // 准备事项
                PreparationView(interview: interview)
                
                // 面试反馈
                FeedbackView(
                    interview: interview,
                    feedbackText: $feedbackText,
                    showAddFeedbackAlert: $showAddFeedbackAlert
                )
                
                // 操作按钮
                ActionButtonsView(
                    interview: interview,
                    reminderSet: $reminderSet,
                    pendingResult: $pendingResult,
                    showConfirmResultAlert: $showConfirmResultAlert,
                    showWithdrawResultAlert: $showWithdrawResultAlert,
                    updateInterviewWithResult: updateInterviewWithResult,
                    withdrawInterviewResult: withdrawInterviewResult,
                    getKeyWindow: getKeyWindow
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }
    
    // 处理添加到日历按钮的点击事件
    private func handleAddToCalendar() {
        // 如果已经添加到日历，显示确认弹窗
        if interview.isAddedToCalendar {
            showCalendarReaddAlert = true
        } else {
            addToCalendar()
        }
    }
    
    // 更新面试结果
    private func updateInterviewWithResult(_ result: InterviewResult) {
        // 如果是设置成功或失败状态，先显示确认弹窗
        if (result == .success || result == .failure) && pendingResult != result {
            pendingResult = result
            showConfirmResultAlert = true
            return
        }
        
        let newStatus: InterviewStatus = result == .none ? .scheduled : .completed
        
        let updatedInterview = Interview(
            id: interview.id,
            jobId: interview.jobId,
            companyName: interview.companyName,
            jobTitle: interview.jobTitle,
            date: interview.date,
            startTime: interview.startTime,
            endTime: interview.endTime,
            location: interview.location,
            type: interview.type,
            status: newStatus,            // 保持已完成状态
            customTypeName: interview.customTypeName,
            notes: interview.notes,
            result: result,                 // 重置结果为无
            feedback: interview.feedback,
            isAddedToCalendar: interview.isAddedToCalendar
        )
        
        // 更新面试记录
        dataManager.updateInterview(updatedInterview)
        
        // 同时更新Job对象中的interviews数组，并根据面试结果更新职位状态
        if let job = dataManager.getJob(byId: interview.jobId),
           let jobIndex = dataManager.jobs.firstIndex(where: { $0.id == interview.jobId }),
           let interviewIndex = job.interviews.firstIndex(where: { $0.id == interview.id }) {
            var updatedJob = job
            updatedJob.interviews[interviewIndex] = updatedInterview
            
            // 如果面试结果是失败，自动将职位状态改为中止
            if result == .failure {
                updatedJob.status = .rejected
                updatedJob.statusUpdatedAt = Date()
            }
            
            dataManager.updateJob(updatedJob)
        }
        
        // 不让NavigationView自动pop回上一级视图
        DispatchQueue.main.async {
            let keyWindow = getKeyWindow()
            keyWindow?.endEditing(true)
        }
    }
    
    // 撤回面试结果
    private func withdrawInterviewResult() {
        // 撤回结果，保持已完成状态但无结果
        let updatedInterview = Interview(
            id: interview.id,
            jobId: interview.jobId,
            companyName: interview.companyName,
            jobTitle: interview.jobTitle,
            date: interview.date,
            startTime: interview.startTime,
            endTime: interview.endTime,
            location: interview.location,
            type: interview.type,
            status: .completed,            // 保持已完成状态
            customTypeName: interview.customTypeName,
            notes: interview.notes,
            result: .none,                 // 重置结果为无
            feedback: interview.feedback,
            isAddedToCalendar: interview.isAddedToCalendar
        )
        
        // 更新面试记录
        dataManager.updateInterview(updatedInterview)
        
        // 同时更新Job对象中的interviews数组，并恢复职位状态
        if let job = dataManager.getJob(byId: interview.jobId),
           let interviewIndex = job.interviews.firstIndex(where: { $0.id == interview.id }) {
            var updatedJob = job
            updatedJob.interviews[interviewIndex] = updatedInterview
            // 如果职位状态是rejected，恢复为interviewing
            if updatedJob.status == .rejected {
                updatedJob.status = .interviewing
                updatedJob.statusUpdatedAt = Date()
            }
            dataManager.updateJob(updatedJob)
        }
        
        // 不让NavigationView自动pop回上一级视图
        DispatchQueue.main.async {
            let keyWindow = getKeyWindow()
            keyWindow?.endEditing(true)
        }
    }
}

// 将所有Alert提取到单独的ViewModifier中
private struct AlertModifier: ViewModifier {
    @Binding var showAddFeedbackAlert: Bool
    @Binding var showConfirmResultAlert: Bool
    @Binding var showWithdrawResultAlert: Bool
    @Binding var showCalendarAccessDenied: Bool
    @Binding var showCalendarAddedAlert: Bool
    @Binding var showCalendarReaddAlert: Bool
    @Binding var feedbackText: String
    @Binding var pendingResult: InterviewResult
    @Binding var reminderSet: Bool?
    
    var interview: Interview
    var dataManager: DataManager
    var getKeyWindow: () -> UIWindow?
    var createCalendarEvent: (EKEventStore) -> Void
    var withdrawInterviewResult: () -> Void
    
    func body(content: Content) -> some View {
        content
            .alert("interview.detail.add.feedback.title".localized, isPresented: $showAddFeedbackAlert, actions: {
                TextField("interview.detail.enter.feedback".localized, text: $feedbackText)
                    .frame(height: 100)
                
                Button("interview.detail.cancel".localized, role: .cancel) {
                    feedbackText = interview.feedback ?? ""
                }
                
                Button("interview.detail.save".localized) {
                    // 更新面试反馈
                    var updatedInterview = interview
                    updatedInterview.feedback = feedbackText
                    dataManager.updateInterview(updatedInterview)
                    
                    // 不让NavigationView自动pop回上一级视图
                    DispatchQueue.main.async {
                        let keyWindow = getKeyWindow()
                        keyWindow?.endEditing(true)
                    }
                }
            }, message: {
                Text("interview.detail.add.feedback.title".localized)
            })
            .alert("interview.detail.result.confirm.title".localized, isPresented: $showConfirmResultAlert, actions: {
                Button("interview.detail.cancel".localized, role: .cancel) {
                    pendingResult = .none
                }
                Button("interview.detail.confirm".localized) {
                    // 确认后应用结果
                    let result = pendingResult
                    pendingResult = .none
                    let newStatus: InterviewStatus = result == .none ? .scheduled : .completed
                    
                    let updatedInterview = Interview(
                        id: interview.id,
                        jobId: interview.jobId,
                        companyName: interview.companyName,
                        jobTitle: interview.jobTitle,
                        date: interview.date,
                        startTime: interview.startTime,
                        endTime: interview.endTime,
                        location: interview.location,
                        type: interview.type,
                        status: newStatus,            // 保持已完成状态
                        customTypeName: interview.customTypeName,
                        notes: interview.notes,
                        result: result,                 // 重置结果为无
                        feedback: interview.feedback,
                        isAddedToCalendar: interview.isAddedToCalendar
                    )
                    dataManager.updateInterview(updatedInterview)
                    
                    // 不让NavigationView自动pop回上一级视图
                    DispatchQueue.main.async {
                        let keyWindow = getKeyWindow()
                        keyWindow?.endEditing(true)
                    }
                }
            }, message: {
                let resultText = pendingResult.rawValue
                Text(String(format: "interview.detail.result.confirm.message".localized, resultText))
            })
            .alert("interview.detail.result.withdraw.title".localized, isPresented: $showWithdrawResultAlert, actions: {
                Button("interview.detail.cancel".localized, role: .cancel) { }
                Button("interview.detail.confirm".localized, role: .destructive) {
                    // 确认撤回面试结果，将面试状态重置为已完成但无结果
                    withdrawInterviewResult()
                }
            }, message: {
                Text("interview.detail.result.withdraw.message".localized)
            })
            .alert("interview.detail.calendar.permission".localized, isPresented: $showCalendarAccessDenied, actions: {
                Button("commonOk".localized, role: .cancel) { }
                Button("commonSettings".localized) {
                    // 跳转到系统设置
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }, message: {
                Text("interview.detail.calendar.permission.message".localized)
            })
            .alert("interview.detail.calendar.added.title".localized, isPresented: $showCalendarAddedAlert, actions: {
                Button("commonOk".localized, role: .cancel) { }
            }, message: {
                Text("interview.detail.calendar.added.message".localized)
            })
            .alert("interview.detail.calendar.readd.title".localized, isPresented: $showCalendarReaddAlert, actions: {
                Button("interview.detail.cancel".localized, role: .cancel) { }
                Button("interview.detail.calendar.continue".localized, role: .destructive) {
                    // 用户确认再次添加
                    let eventStore = EKEventStore()
                    
                    // iOS 17及以上版本的权限请求方式
                    if #available(iOS 17.0, *) {
                        Task {
                            do {
                                let accessGranted = try await eventStore.requestFullAccessToEvents()
                                DispatchQueue.main.async {
                                    if accessGranted {
                                        createCalendarEvent(eventStore)
                                    } else {
                                        self.reminderSet = false
                                        self.showCalendarAccessDenied = true
                                    }
                                }
                            } catch {
                                DispatchQueue.main.async {
                                    self.reminderSet = false
                                    print("日历访问错误: \(error.localizedDescription)")
                                }
                            }
                        }
                    }
                    // iOS 15-16版本的权限请求方式
                    else if #available(iOS 15.0, *) {
                        Task {
                            do {
                                let status = try await eventStore.requestAccess(to: .event)
                                DispatchQueue.main.async {
                                    if status {
                                        createCalendarEvent(eventStore)
                                    } else {
                                        self.reminderSet = false
                                        self.showCalendarAccessDenied = true
                                    }
                                }
                            } catch {
                                DispatchQueue.main.async {
                                    self.reminderSet = false
                                    print("日历访问错误: \(error.localizedDescription)")
                                }
                            }
                        }
                    }
                    // 旧版iOS的权限请求方式
                    else {
                        eventStore.requestAccess(to: .event) { (granted, error) in
                            DispatchQueue.main.async {
                                if granted && error == nil {
                                    createCalendarEvent(eventStore)
                                } else {
                                    self.reminderSet = false
                                    self.showCalendarAccessDenied = true
                                    if let error = error {
                                        print("日历访问错误: \(error.localizedDescription)")
                                    }
                                }
                            }
                        }
                    }
                }
            }, message: {
                Text("interview.detail.calendar.readd.message".localized)
            })
    }
}

// 头部信息视图
private struct HeaderInfoView: View {
    var interview: Interview
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
                    // 公司和职位
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(interview.companyName)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(interview.jobTitle)
                                .font(.system(size: 16))
                                .foregroundColor(Color.secondaryText)
                        }
                        
                        Spacer()
                        
                // 更新面试类型标签
                HStack(spacing: 6) {
                    Image(systemName: interview.type.icon)
                        .font(.system(size: 12))
                            .foregroundColor(interview.type.color)
                    
                    Text(interview.typeDisplayName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(interview.type.color)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                            .background(interview.type.color.opacity(0.1))
                .cornerRadius(6)
                    }
                    
                    // 状态信息
                    HStack {
                if interview.result != .none {
                    // 如果有面试结果，显示结果状态标签
                    Label(interview.result.displayName, systemImage: interview.result.icon)
                        .font(.system(size: 14))
                        .foregroundColor(interview.result.color)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(interview.result.color.opacity(0.1))
                        .cornerRadius(20)
                } else {
                    // 否则显示面试状态标签
                        Label(interview.status.displayName, systemImage: interview.status.icon)
                            .font(.system(size: 14))
                            .foregroundColor(interview.status.color)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(interview.status.color.opacity(0.1))
                            .cornerRadius(20)
                }
                    }
                }
                .padding()
                .background(Color.secondaryBackground)
                .cornerRadius(12)
    }
}

// 时间信息视图
private struct TimeInfoView: View {
    var interview: Interview
    var addToCalendar: () -> Void
    @State private var showMapActionSheet = false
    
    // 判断是否为线下地址（非URL）
    private var isOfflineLocation: Bool {
        let location = interview.location.lowercased()
        return !location.isEmpty &&
               !location.contains("http") &&
               !location.contains("zoom") &&
               !location.contains("线上") &&
               !location.contains("online")
    }
    
    // 判断是否为可点击的链接
    private var isClickableLink: Bool {
        let location = interview.location.lowercased()
        return location.contains("http://") || 
               location.contains("https://") || 
               location.contains("www.") ||
               location.contains("zoom.") ||
               location.contains("teams.") ||
               location.contains("meet.")
    }
    
    // 获取可打开的URL
    private var linkURL: URL? {
        var urlString = interview.location.trimmingCharacters(in: .whitespacesAndNewlines)
        // 如果没有协议前缀，添加https://
        if !urlString.lowercased().hasPrefix("http://") && !urlString.lowercased().hasPrefix("https://") {
            urlString = "https://" + urlString
        }
        return URL(string: urlString)
    }
    
    // 打开链接
    private func openLink() {
        if let url = linkURL {
            UIApplication.shared.open(url)
        }
    }
    
    var body: some View {
                VStack(alignment: .leading, spacing: 16) {
            HStack {
                    Text("interview.detail.time".localized)
                        .foregroundColor(Color.primaryText)
                        .font(.system(size: 18, weight: .bold))
                
                Spacer()
                
                // 添加到日历按钮 - 使用完整的按钮样式
                Button(action: addToCalendar) {
                    HStack {
                        Image(systemName: interview.isAddedToCalendar ? "calendar.badge.checkmark" : "calendar.badge.plus")
                            .font(.system(size: 12))
                        Text(interview.isAddedToCalendar ? "interview.detail.added.to.calendar".localized : "interview.detail.add.to.calendar".localized)
                            .font(.system(size: 14))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(hex: interview.isAddedToCalendar ? "4CAF50" : "0088FF").opacity(0.1))
                    .foregroundColor(Color(hex: interview.isAddedToCalendar ? "4CAF50" : "0088FF"))
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color(hex: interview.isAddedToCalendar ? "4CAF50" : "0088FF").opacity(0.3), lineWidth: 1)
                    )
                }
            }
                    
                    HStack(spacing: 20) {
                        // 日期
                        VStack(alignment: .leading, spacing: 8) {
                            Text("interview.detail.date".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            Text(formattedDate(interview.date))
                                .foregroundColor(Color.primaryText)
                                .font(.system(size: 16, weight: .medium))
                        }
                        
                        Spacer()
                        
                        // 时间
                        VStack(alignment: .trailing, spacing: 8) {
                            Text("interview.detail.time.label".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            Text("\(interview.startTime) - \(interview.endTime)")
                                .foregroundColor(Color.primaryText)
                                .font(.system(size: 16, weight: .medium))
                        }
                    }
                    
                    Divider()
                    
                    // 地点
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("interview.detail.location".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                            
                            Spacer()
                            
                            // 导航按钮 - 仅在线下地址时显示
                            if isOfflineLocation {
                                Button(action: {
                                    showMapActionSheet = true
                                }) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "location.fill")
                                            .font(.system(size: 12))
                                        Text("interview.detail.navigate".localized)
                                            .font(.system(size: 14))
                                    }
                                    .foregroundColor(Color(hex: "0088FF"))
                                }
                            }
                            
                            // 打开链接按钮 - 仅在线上链接时显示
                            if isClickableLink {
                                Button(action: openLink) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.system(size: 12))
                                        Text("interview.detail.open.link".localized)
                                            .font(.system(size: 14))
                                    }
                                    .foregroundColor(Color(hex: "0088FF"))
                                }
                            }
                        }
                        
                        // 地点文本 - 如果是链接则可点击
                        if isClickableLink {
                            Button(action: openLink) {
                                HStack {
                                    Image(systemName: "link")
                                        .font(.system(size: 14))
                                    Text(interview.location)
                                        .font(.system(size: 16, weight: .medium))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .foregroundColor(Color(hex: "0088FF"))
                            }
                        } else {
                            Text(interview.location)
                                .foregroundColor(Color.primaryText)
                                .font(.system(size: 16, weight: .medium))
                        }
                    }
                }
                .padding()
                .background(Color.secondaryBackground)
                .cornerRadius(12)
                .confirmationDialog("interview.detail.select.map".localized, isPresented: $showMapActionSheet, titleVisibility: .visible) {
                    Button("interview.detail.map.apple".localized) {
                        openAppleMaps()
                    }
                    Button("interview.detail.map.amap".localized) {
                        openAmap()
                    }
                    Button("interview.detail.map.baidu".localized) {
                        openBaiduMaps()
                    }
                    Button("interview.detail.cancel".localized, role: .cancel) { }
                }
    }
    
    // 打开苹果地图
    private func openAppleMaps() {
        let address = interview.location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?q=\(address)") {
            UIApplication.shared.open(url)
        }
    }
    
    // 打开高德地图
    private func openAmap() {
        let address = interview.location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        // 先尝试打开高德地图App
        if let url = URL(string: "iosamap://poi?sourceApplication=JobPal&name=\(address)"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            // 如果没有安装高德地图，打开网页版
            if let webUrl = URL(string: "https://uri.amap.com/search?keyword=\(address)") {
                UIApplication.shared.open(webUrl)
            }
        }
    }
    
    // 打开百度地图
    private func openBaiduMaps() {
        let address = interview.location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        // 先尝试打开百度地图App
        if let url = URL(string: "baidumap://map/geocoder?address=\(address)&src=JobPal"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            // 如果没有安装百度地图，打开网页版
            if let webUrl = URL(string: "https://api.map.baidu.com/geocoder?address=\(address)&output=html&src=JobPal") {
                UIApplication.shared.open(webUrl)
            }
        }
    }
    
    // 格式化日期
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年MM月dd日"
        } else {
            formatter.dateStyle = .long
        }
        return formatter.string(from: date)
    }
}

// 准备事项视图
private struct PreparationView: View {
    var interview: Interview
    
    var body: some View {
                VStack(alignment: .leading, spacing: 12) {
                    Text("interview.detail.preparation".localized)
                        .font(.system(size: 18, weight: .bold))
                    
                    if interview.notes.isEmpty {
                        Text("interview.detail.no.preparation".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    } else {
                        Text(interview.notes)
                            .foregroundColor(Color.primaryText)
                            .font(.system(size: 14))
                            .foregroundColor(.black.opacity(0.8))
                            .lineSpacing(4)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
    }
}

// 反馈视图
private struct FeedbackView: View {
    var interview: Interview
    @Binding var feedbackText: String
    @Binding var showAddFeedbackAlert: Bool
    
    var body: some View {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("interview.detail.feedback".localized)
                            .foregroundColor(Color.primaryText)
                            .font(.system(size: 18, weight: .bold))
                        
                        Spacer()
                        
                        if interview.status == .completed && (interview.feedback?.isEmpty ?? true) {
                            Button(action: {
                                // 添加反馈
                                showAddFeedbackAlert = true
                            }) {
                                Text("interview.detail.add.feedback".localized)
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "0088FF"))
                            }
                        }
                    }
                    
                    if interview.status != .completed && (interview.feedback?.isEmpty ?? true) {
                        Text("interview.detail.no.feedback".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    } else if interview.feedback?.isEmpty ?? true {
                        Text("interview.detail.no.feedback".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    } else {
                        Text(interview.feedback ?? "")
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText.opacity(0.8))
                            .lineSpacing(4)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
    }
}

// 操作按钮视图
private struct ActionButtonsView: View {
    var interview: Interview
    @Binding var reminderSet: Bool?
    @Binding var pendingResult: InterviewResult
    @Binding var showConfirmResultAlert: Bool
    @Binding var showWithdrawResultAlert: Bool
    @EnvironmentObject var dataManager: DataManager
    
    // 添加方法引用
    var updateInterviewWithResult: (InterviewResult) -> Void
    var withdrawInterviewResult: () -> Void
    var getKeyWindow: () -> UIWindow?
    
    // 检查是否有内容需要显示
    private var hasContent: Bool {
        reminderSet != nil || interview.result != .none || (interview.status == .completed && interview.result == .none)
    }
    
    var body: some View {
        // 只有当有内容时才显示这个区域
        if hasContent {
            VStack(spacing: 16) {
                // 日历提醒反馈信息（如果有）
                if let reminderSet = reminderSet {
                    HStack {
                        Image(systemName: reminderSet ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(reminderSet ? .green : .red)
                        
                        Text(reminderSet ? "interview.detail.reminder.success".localized : "interview.detail.reminder.failed".localized)
                            .font(.system(size: 14))
                            .foregroundColor(reminderSet ? .green : .red)
                        
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(reminderSet ? Color.green.opacity(0.1) : Color.red.opacity(0.1))
                    )
                    .animation(.easeInOut, value: reminderSet)
                }
                
                // 显示当前面试结果状态（如果已设置）
                if interview.result != .none {
                    HStack {
                        Image(systemName: interview.result == .success ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(interview.result.color)
                        
                        Text(interview.result.displayName)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(interview.result.color)
                        
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(interview.result.color.opacity(0.1))
                    )
                }
                
                // 撤回面试结果按钮 - 仅当已设置结果时显示
                if interview.result != .none {
                    Button(action: {
                        showWithdrawResultAlert = true
                    }) {
                        HStack {
                            Image(systemName: "arrow.uturn.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.trailing, 4)
                            
                            Text("撤回面试结果")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(hex: "0088FF"))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                // 撤回已完成状态按钮 - 仅当状态为已完成且没有结果时显示
                if interview.status == .completed && interview.result == .none {
                    Button(action: {
                        cancelCompletedStatus()
                    }) {
                        HStack {
                            Image(systemName: "arrow.uturn.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.trailing, 4)
                            
                            Text("interview.detail.withdraw.completed".localized)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color(hex: "0088FF"))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding()
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // 取消已完成状态，恢复为已安排
    private func cancelCompletedStatus() {
        let updatedInterview = Interview(
            id: interview.id,
            jobId: interview.jobId,
            companyName: interview.companyName,
            jobTitle: interview.jobTitle,
            date: interview.date,
            startTime: interview.startTime,
            endTime: interview.endTime,
            location: interview.location,
            type: interview.type,
            status: .scheduled,
            customTypeName: interview.customTypeName,
            notes: interview.notes,
            result: .none,
            feedback: interview.feedback,
            isAddedToCalendar: interview.isAddedToCalendar
        )
        dataManager.updateInterview(updatedInterview)
    }
}

struct InterviewDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            InterviewDetailView(interview: DataManager().interviews[0])
                .environmentObject(DataManager())
        }
    }
}

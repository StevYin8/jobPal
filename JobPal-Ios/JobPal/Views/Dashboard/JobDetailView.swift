//
//  JobDetailView.swift
//  JobPal
//
//  Created by 尹少军 on 2025/6/8.
//

import SwiftUI
import PDFKit

struct JobDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    
    let jobId: UUID
    @State private var showingEditView = false
    @State private var showingResumeSelection = false
    @State private var showingResumePreview = false
    @State private var selectedResume: Resume? = nil
    @State private var jobStatus: JobStatus
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false
    @State private var showingAddInterviewView = false
    @State private var showingUnarchiveConfirm = false
    @State private var pendingNewStatus: JobStatus?
    @State private var showMapActionSheet = false
    @State private var showingRejectConfirm = false
    @State private var showingInterviewResultConfirm = false
    @State private var pendingInterviewResult: InterviewResult = .none
    @State private var isAutoUpdatingStatus = false  // 标记是否正在自动更新状态
    @State private var showingNextActionEditor = false
    @State private var eventToUndo: ApplicationEvent?
    
    // AI 功能相关
    @State private var showingResumeSelectionForMatch = false
    @State private var showingAIInterviewParseView = false
    @State private var showingAIUpgradePrompt = false
    @ObservedObject private var navigationCoordinator = NavigationCoordinator.shared
    
    // 简历缩略图
    @State private var resumeThumbnail: UIImage? = nil
    
    // 从 dataManager 获取最新的 job 数据
    private var job: Job {
        dataManager.getJob(byId: jobId) ?? Job(companyName: "", position: "", salary: "")
    }
    
    init(job: Job) {
        self.jobId = job.id
        _jobStatus = State(initialValue: job.status)
    }
    
    // 计算属性：获取当前职位的面试记录
    // 注意：归档职位的面试信息在详情页中仍然显示，方便用户查看历史记录
    private var interviews: [Interview] {
        return dataManager.interviews.filter { $0.jobId == job.id }
    }
    
    // 检查是否有未完成的面试（已安排或已改期）
    private var hasScheduledInterviews: Bool {
        return interviews.contains { $0.status == .scheduled || $0.status == .rescheduled }
    }
    
    // 检查是否有等结果状态的面试（已完成但没有结果）
    private var hasCompletedInterviewsAwaitingResult: Bool {
        return interviews.contains { $0.status == .completed && $0.result == .none }
    }
    
    // 标记最新的未完成面试为已完成
    private func markLatestInterviewAsCompleted() {
        // 找到最新的未完成面试
        guard let latestScheduled = interviews
            .filter({ $0.status == .scheduled || $0.status == .rescheduled })
            .sorted(by: { $0.date > $1.date })
            .first else { return }
        
        let updatedInterview = Interview(
            id: latestScheduled.id,
            jobId: latestScheduled.jobId,
            companyName: latestScheduled.companyName,
            jobTitle: latestScheduled.jobTitle,
            date: latestScheduled.date,
            startTime: latestScheduled.startTime,
            endTime: latestScheduled.endTime,
            location: latestScheduled.location,
            type: latestScheduled.type,
            status: .completed,
            customTypeName: latestScheduled.customTypeName,
            notes: latestScheduled.notes,
            result: latestScheduled.result,
            feedback: latestScheduled.feedback,
            isAddedToCalendar: latestScheduled.isAddedToCalendar
        )
        dataManager.updateInterview(updatedInterview)
    }
    
    // 设置面试结果
    private func setInterviewResult(_ result: InterviewResult) {
        // 找到最新的等结果面试
        guard let latestCompleted = interviews
            .filter({ $0.status == .completed && $0.result == .none })
            .sorted(by: { $0.date > $1.date })
            .first else { return }
        
        let updatedInterview = Interview(
            id: latestCompleted.id,
            jobId: latestCompleted.jobId,
            companyName: latestCompleted.companyName,
            jobTitle: latestCompleted.jobTitle,
            date: latestCompleted.date,
            startTime: latestCompleted.startTime,
            endTime: latestCompleted.endTime,
            location: latestCompleted.location,
            type: latestCompleted.type,
            status: latestCompleted.status,
            customTypeName: latestCompleted.customTypeName,
            notes: latestCompleted.notes,
            result: result,
            feedback: latestCompleted.feedback,
            isAddedToCalendar: latestCompleted.isAddedToCalendar
        )
        dataManager.updateInterview(updatedInterview)
        
        // 如果面试失败，更新职位状态为rejected
        if result == .failure {
            // 更新本地状态
            isAutoUpdatingStatus = true
            jobStatus = .rejected
            DispatchQueue.main.async {
                self.isAutoUpdatingStatus = false
            }
            // 直接更新 dataManager（导航在 DashboardView 级别控制，不会导致页面退出）
            if let currentJob = dataManager.getJob(byId: job.id) {
                var updatedJob = currentJob
                updatedJob.status = .rejected
                updatedJob.statusUpdatedAt = Date()
                dataManager.updateJob(updatedJob)
            }
        }
    }
    
    // 判断是否为线下地址（非URL）
    private var isOfflineLocation: Bool {
        guard let location = job.location, !location.isEmpty else { return false }
        let loc = location.lowercased()
        return !loc.contains("http") &&
               !loc.contains("zoom") &&
               !loc.contains("线上") &&
               !loc.contains("online")
    }
    
    // 打开苹果地图
    private func openAppleMaps() {
        guard let location = job.location else { return }
        let address = location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?q=\(address)") {
            UIApplication.shared.open(url)
        }
    }
    
    // 打开高德地图
    private func openAmap() {
        guard let location = job.location else { return }
        let address = location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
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
        guard let location = job.location else { return }
        let address = location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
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
    
    var body: some View {
        bodyContent
    }
    
    @ViewBuilder
    private var bodyContent: some View {
        mainContent
            .background(editNavigationLink)
            .background(resumeNavigationLink)
            .sheet(isPresented: $showingResumePreview) { resumePreviewSheet }
            .sheet(isPresented: $showingAddInterviewView) { addInterviewSheet }
            .sheet(isPresented: $showingSubscriptionUpgrade) { subscriptionSheet }
            .sheet(isPresented: $showingResumeSelectionForMatch) {
                ResumeSelectionSheet(job: job) { resume, resumeText in
                    // Navigate to AI chat with JD match context
                    navigationCoordinator.navigateToAIChatWithJDMatch(
                        job: job,
                        resumeText: resumeText,
                        resumeName: resume.name
                    )
                }
                .environmentObject(dataManager)
            }
            .sheet(isPresented: $showingAIInterviewParseView) { InterviewParseView(job: job).environmentObject(dataManager) }
            .sheet(isPresented: $showingNextActionEditor) {
                NextActionEditor(job: job) { action in dataManager.setNextAction(action, for: job.id) }
            }
            .overlay(upgradePromptOverlay)
            .actionSheet(isPresented: $showMapActionSheet) { mapActionSheet }
            .alert("jobdetail.reject.confirm.title".localized, isPresented: $showingRejectConfirm, actions: rejectAlertActions, message: rejectAlertMessage)
            .alert("jobdetail.interview.result.confirm.title".localized, isPresented: $showingInterviewResultConfirm, actions: interviewResultAlertActions, message: interviewResultAlertMessage)
            .alert("mail.timeline.undo.title".localized, isPresented: Binding(
                get: { eventToUndo != nil },
                set: { if !$0 { eventToUndo = nil } }
            )) {
                Button("common.cancel".localized, role: .cancel) { eventToUndo = nil }
                Button("mail.timeline.undo.keep.action".localized, role: .destructive) { undoSelectedMailEvent(removeAction: false) }
                if let event = eventToUndo, job.nextAction?.sourceEventID == event.id {
                    Button("mail.timeline.undo.delete.action".localized, role: .destructive) { undoSelectedMailEvent(removeAction: true) }
                }
            } message: {
                Text(eventToUndo.map { job.nextAction?.sourceEventID == $0.id ? "mail.timeline.undo.linked.message".localized : "mail.timeline.undo.message".localized } ?? "")
            }
            .onAppear { loadResume() }
            .onChange(of: dataManager.interviews.count) { _ in syncLocalJobStatus() }
            .onChange(of: job.status) { _ in syncLocalJobStatus() }
            .refreshOnLanguageChange()
    }
    
    // MARK: - Navigation Links
    private var editNavigationLink: some View {
        NavigationLink(destination: AddJobView(job: job).environmentObject(dataManager), isActive: $showingEditView) { EmptyView() }.hidden()
    }
    
    private var resumeNavigationLink: some View {
        NavigationLink(destination: ResumeSelectionView(selectedResume: $selectedResume).environmentObject(dataManager), isActive: $showingResumeSelection) { EmptyView() }.hidden()
    }
    
    // MARK: - Sheets
    @ViewBuilder
    private var resumePreviewSheet: some View {
        if let resume = selectedResume, let fileURL = resume.fileURL {
            ResumePreviewView(fileURL: fileURL)
        }
    }
    
    private var addInterviewSheet: some View {
        NavigationView { AddInterviewView(jobId: job.id).environmentObject(dataManager) }
    }
    
    private var subscriptionSheet: some View {
        NavigationView { SubscriptionUpgradeView().environmentObject(dataManager) }
    }
    
    // MARK: - Overlays & Action Sheets
    @ViewBuilder
    private var upgradePromptOverlay: some View {
        if showingUpgradePrompt {
            UpgradePromptView(
                title: "upgrade.prompt.title".localized,
                message: "upgrade.prompt.message.interview".localized,
                onUpgrade: { showingUpgradePrompt = false; showingSubscriptionUpgrade = true },
                onCancel: { showingUpgradePrompt = false }
            )
        } else if showingAIUpgradePrompt {
            UpgradePromptView(
                title: "upgrade.prompt.title".localized,
                message: "upgrade.prompt.message.ai".localized,
                onUpgrade: { showingAIUpgradePrompt = false; showingSubscriptionUpgrade = true },
                onCancel: { showingAIUpgradePrompt = false }
            )
        }
    }
    
    private var mapActionSheet: ActionSheet {
        ActionSheet(title: Text("jobdetail.select.map".localized), buttons: [
            .default(Text("jobdetail.apple.maps".localized)) { openAppleMaps() },
            .default(Text("jobdetail.amap".localized)) { openAmap() },
            .default(Text("jobdetail.baidu.maps".localized)) { openBaiduMaps() },
            .cancel(Text("jobdetail.cancel".localized))
        ])
    }
    
    // MARK: - Alerts
    @ViewBuilder
    private func rejectAlertActions() -> some View {
        Button("jobdetail.cancel".localized, role: .cancel) { }
        Button("jobdetail.confirm".localized, role: .destructive) {
            var updatedJob = job
            updatedJob.status = .rejected
            updatedJob.statusUpdatedAt = Date()
            dataManager.updateJob(updatedJob)
            jobStatus = .rejected
        }
    }
    
    private func rejectAlertMessage() -> some View {
        Text("jobdetail.reject.confirm.message".localized)
    }
    
    @ViewBuilder
    private func interviewResultAlertActions() -> some View {
        Button("jobdetail.cancel".localized, role: .cancel) { }
        Button("jobdetail.confirm".localized) { setInterviewResult(pendingInterviewResult) }
    }
    
    private func interviewResultAlertMessage() -> some View {
        Text("jobdetail.interview.result.confirm.message".localized(with: pendingInterviewResult == .success ? "jobdetail.interview.success".localized : "jobdetail.interview.failure".localized))
    }
    
    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                nextActionSection
                progressSection
                sourceAndTimelineSection
                if job.jobDescriptionSnapshot != nil {
                    jobDescriptionSnapshotSection
                }
                salarySection
                locationSection
                applicationResultSection
                interviewRecordsSection
                markInterviewCompletedButton
                interviewResultButtons
                resumeSection
                jobDescriptionSection
                jobUrlSection
                notesSection
            }
            .padding()
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationBarTitle("jobdetail.title".localized, displayMode: .inline)
        .navigationBarItems(trailing: editButton)
    }
    
    private var editButton: some View {
        Button(action: { showingEditView = true }) {
            Text("jobdetail.edit".localized)
                .foregroundColor(Color(hex: "0088FF"))
        }
    }
    
    private func loadResume() {
        if let resumeId = job.selectedResumeId {
            selectedResume = dataManager.getResume(byId: resumeId)
        } else if selectedResume == nil {
            // 优先选择默认简历，如果没有默认简历则选择第一个
            if let defaultResume = dataManager.getDefaultResume() {
                selectedResume = defaultResume
            } else if let firstResume = dataManager.resumes.first {
                selectedResume = firstResume
            }
            
            // 如果选中了简历，更新职位的关联
            if let resume = selectedResume {
                var updatedJob = job
                updatedJob.selectedResumeId = resume.id
                dataManager.updateJob(updatedJob)
            }
        }
    }
    
    private func loadResumeThumbnail() {
        guard let resume = selectedResume,
              let fileURL = resume.fileURL else { return }
        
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
                self.resumeThumbnail = thumbnail
            }
        }
    }
    
    // MARK: - 子视图
    
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                // 公司头像
                ZStack {
                    Circle()
                        .fill(getCompanyColor())
                        .frame(width: 56, height: 56)
                    
                    Text(getCompanyInitial())
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(job.companyName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    Text(job.position)
                        .font(.system(size: 16))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                // 旧 AI 匹配入口通过 flag 保留一个版本周期。
                if TrackerFeatureFlags.aiChat { Button(action: {
                    if dataManager.isSubscriptionActive {
                        showingResumeSelectionForMatch = true
                    } else {
                        showingAIUpgradePrompt = true
                    }
                }) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 18))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: "A78BFA"), Color(hex: "EC4899")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(10)
                }
                }
            }
            
            // 应用状态
            statusRow
        }
        .padding()
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    private var statusRow: some View {
        HStack {
            // 检查是否有面试失败或状态为rejected
            let hasFailedInterview = dataManager.interviews
                .filter { $0.jobId == job.id }
                .contains { $0.result == .failure }
            let isRejected = job.status == .rejected
            
            if hasFailedInterview || isRejected {
                // 有面试失败或被拒绝，显示"中止"
                Label("job.status.terminated".localized, systemImage: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Color(hex: "F44336"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(hex: "F44336").opacity(0.1))
                    .cornerRadius(20)
            } else {
                Label(job.detailedStage.displayName, systemImage: job.status.icon)
                    .font(.system(size: 14))
                    .foregroundColor(job.detailedStage.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(job.detailedStage.color.opacity(0.1))
                    .cornerRadius(20)
            }
            
            Spacer()
            
            // 只有在有申请日期时才显示
            if let appDate = job.applicationDate {
                Text("jobdetail.application.date".localized(with: formattedDate(appDate)))
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
        }
    }
    
    @ViewBuilder
    private var salarySection: some View {
        if !job.salary.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("jobdetail.salary.range".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Text(job.salary)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(Color.primaryAccent)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    @ViewBuilder
    private var locationSection: some View {
        if let location = job.location, !location.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("jobdetail.location".localized)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    // 导航按钮 - 仅在线下地址时显示
                    if isOfflineLocation {
                        Button(action: {
                            showMapActionSheet = true
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 12))
                                Text("jobdetail.navigate".localized)
                                    .font(.system(size: 14))
                            }
                            .foregroundColor(Color(hex: "0088FF"))
                        }
                    }
                }
                
                HStack(spacing: 12) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "0088FF"))
                    
                    Text(location)
                        .font(.system(size: 16))
                        .foregroundColor(Color.primaryText)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("jobdetail.application.progress".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 显示进度更新时间
                if let updatedAt = job.statusUpdatedAt {
                    Text("\("job.progress.updated".localized) \(formatDate(updatedAt))")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
            }
            UnifiedProgressTrackView(selectedStatus: $jobStatus, jobId: job.id, isInteractive: true)
                .environmentObject(dataManager)
                .padding(.vertical, 8)
                .onChange(of: jobStatus) { newStatus in
                    handleStatusChange(newStatus: newStatus)
                }
                .onChange(of: selectedResume) { newResume in
                    var updatedJob = job
                    updatedJob.selectedResumeId = newResume?.id
                    updatedJob.resumeVersionID = newResume?.id
                    dataManager.updateJob(updatedJob)
                    // 重新加载缩略图
                    resumeThumbnail = nil
                    loadResumeThumbnail()
                }
        }
        .padding()
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }

    private var nextActionSection: some View {
        Button(action: { showingNextActionEditor = true }) {
            HStack(spacing: 12) {
                Image(systemName: job.nextAction?.isCompleted == true ? "checkmark.circle.fill" : "bell.badge")
                    .foregroundColor(job.nextAction?.isOverdue == true ? .red : Color(hex: "007AFF"))
                VStack(alignment: .leading, spacing: 4) {
                    Text("next.action.title".localized).font(.headline).foregroundColor(.primary)
                    Text(job.nextAction?.title ?? "next.action.add".localized)
                        .foregroundColor(job.nextAction == nil ? .secondary : .primary)
                    if let dueAt = job.nextAction?.dueAt {
                        Text(dueAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundColor(job.nextAction?.isOverdue == true ? .red : .secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.secondary)
            }
            .padding()
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }

    private var sourceAndTimelineSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("application.timeline.title".localized).font(.headline)
            if let source = job.sourceType {
                Label(source.displayName, systemImage: "link")
                    .font(.subheadline).foregroundColor(.secondary)
            }
            ForEach(job.applicationEvents.sorted { $0.occurredAt > $1.occurredAt }) { event in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill((event.stage ?? event.eventType.projectedStage)?.color ?? .secondary)
                        .frame(width: 8, height: 8).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.summary ?? event.eventType.rawValue).font(.subheadline)
                        Text(event.occurredAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    if event.sourceType == .confirmedMail,
                       !job.applicationEvents.contains(where: { $0.reversesEventID == event.id }) {
                        Button("mail.timeline.undo".localized) { eventToUndo = event }
                            .font(.caption)
                            .buttonStyle(.borderless)
                    }
                }
            }
            if job.applicationEvents.isEmpty { Text("application.timeline.empty".localized).foregroundColor(.secondary) }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }

    private func undoSelectedMailEvent(removeAction: Bool) {
        guard let event = eventToUndo else { return }
        dataManager.undoConfirmedMailEvent(jobID: job.id, eventID: event.id, removeLinkedNextAction: removeAction)
        eventToUndo = nil
    }

    private var jobDescriptionSnapshotSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("snapshot.title".localized).font(.headline)
                Spacer()
                Button(role: .destructive) {
                    dataManager.deleteJobDescriptionSnapshot(for: job.id)
                } label: {
                    Image(systemName: "trash")
                }
            }
            if let capturedAt = job.snapshotCapturedAt {
                Text(capturedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundColor(.secondary)
            }
            Text(job.jobDescriptionSnapshot ?? "")
                .font(.subheadline)
                .textSelection(.enabled)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var applicationResultSection: some View {
        // 更新申请结果区域 - 仅在已申请状态且未归档时显示（意愿状态不显示）
        if !job.isArchived && job.status == .applied {
            UpdateApplicationResultView(
                job: job,
                onAddInterview: {
                    // 检查免费版限制
                    if !dataManager.canAddInterview(forJobId: job.id) {
                        showingUpgradePrompt = true
                        return
                    }
                    showingAddInterviewView = true
                },
                onMarkRejected: {
                    showingRejectConfirm = true
                }
            )
        }
    }
    
    private var interviewRecordsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("jobdetail.interview.records".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 已归档的职位不显示"添加面试"按钮
                if !job.isArchived {
                    Button(action: {
                        // 检查免费版限制
                        if !dataManager.canAddInterview(forJobId: job.id) {
                            showingUpgradePrompt = true
                            return
                        }
                        showingAddInterviewView = true
                    }) {
                        Text("jobdetail.add.interview".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color(hex: "0088FF"))
                    }
                }
            }
            
            if interviews.isEmpty {
                HStack {
                    Spacer()
                    
                    VStack(spacing: 12) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 40))
                            .foregroundColor(.gray.opacity(0.5))
                        
                        Text("jobdetail.no.interview".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(.vertical, 32)
                    
                    Spacer()
                }
            } else {
                ForEach(interviews.sorted(by: { $0.date > $1.date })) { interview in
                    SwipeableInterviewItemView(
                        interview: interview,
                        onDelete: {
                            deleteInterview(interview)
                        }
                    )
                }
            }
        }
        .padding()
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var markInterviewCompletedButton: some View {
        if hasScheduledInterviews {
            Button(action: {
                markLatestInterviewAsCompleted()
            }) {
                HStack {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.trailing, 4)
                    
                    Text("jobdetail.mark.interview.completed".localized)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(hex: "A78BFA"))
                )
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
    
    @ViewBuilder
    private var interviewResultButtons: some View {
        if hasCompletedInterviewsAwaitingResult {
            VStack(spacing: 12) {
                Text("jobdetail.interview.result.title".localized)
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: "999999"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                HStack(spacing: 12) {
                    // 成功按钮
                    Button(action: {
                        pendingInterviewResult = .success
                        showingInterviewResultConfirm = true
                    }) {
                        HStack {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                            Text("jobdetail.interview.success".localized)
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "34C759"))
                        .cornerRadius(10)
                    }
                    
                    // 失败按钮
                    Button(action: {
                        pendingInterviewResult = .failure
                        showingInterviewResultConfirm = true
                    }) {
                        HStack {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                            Text("jobdetail.interview.failure".localized)
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "FF3B30"))
                        .cornerRadius(10)
                    }
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    private var resumeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("jobdetail.resume".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                Button(action: {
                    showingResumeSelection = true
                }) {
                    Text("jobdetail.change.resume".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "0088FF"))
                }
            }
            
            resumeContent
        }
        .padding()
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var resumeContent: some View {
        if let resume = selectedResume {
            HStack(spacing: 16) {
                // 简历缩略图
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(hex: "E9F0FC"))
                        .frame(width: 52, height: 68)
                    
                    if let thumbnail = resumeThumbnail {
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
                    loadResumeThumbnail()
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(resume.name)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.primaryText)
                        .multilineTextAlignment(.leading)
                    
                    Text("jobdetail.last.updated".localized(with: DateFormatter.shortDate.string(from: resume.lastUpdated)))
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                Button(action: {
                    if resume.fileURL != nil {
                        showingResumePreview = true
                    }
                }) {
                    Text("jobdetail.preview".localized)
                        .font(.system(size: 14))
                        .foregroundColor(resume.fileURL != nil ? Color(hex: "0088FF") : .gray)
                }
                .disabled(resume.fileURL == nil)
            }
            .padding(.vertical, 16)
        } else {
            HStack {
                Text("jobdetail.no.resume.selected".localized)
                    .font(.system(size: 16))
                    .foregroundColor(Color.secondaryText)
                
                Spacer()
                
                Button(action: {
                    showingResumeSelection = true
                }) {
                    Text("jobdetail.go.select".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "0088FF"))
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 16)
            .background(Color(hex: "F8F9FA"))
            .cornerRadius(8)
        }
    }
    
    @ViewBuilder
    private var jobDescriptionSection: some View {
        if job.descriptionType == .images, let imagePaths = job.descriptionImagePaths, !imagePaths.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("jobdetail.job.description".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                JobDescriptionImagesView(imagePaths: imagePaths)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        } else if let description = job.description, !description.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("jobdetail.job.description".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryText.opacity(0.8))
                    .lineSpacing(4)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    private var jobUrlSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("jobdetail.job.url".localized)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            jobUrlContent
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    @ViewBuilder
    private var jobUrlContent: some View {
        if let jobUrl = job.jobUrl, !jobUrl.isEmpty {
            Button(action: {
                if let url = URL(string: jobUrl) {
                    UIApplication.shared.open(url)
                }
            }) {
                HStack {
                    Image(systemName: "link")
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "0088FF"))
                    
                    Text(jobUrl)
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "0088FF"))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    Spacer()
                    
                    Image(systemName: "arrow.up.right.square")
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "0088FF"))
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(Color(hex: "0088FF").opacity(0.1))
                .cornerRadius(8)
            }
        } else {
            Text("jobdetail.no.job.url".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
    }
    
    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("jobdetail.notes".localized)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            
            if let notes = job.notes, !notes.isEmpty {
                Text(notes)
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryText.opacity(0.8))
                    .lineSpacing(4)
            } else {
                Text("jobdetail.no.notes".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    // MARK: - 私有方法
    
    // 同步本地职位状态（从 dataManager 读取最新状态）
    private func syncLocalJobStatus() {
        if let currentJob = dataManager.getJob(byId: job.id) {
            if jobStatus != currentJob.status {
                isAutoUpdatingStatus = true
                jobStatus = currentJob.status
                DispatchQueue.main.async {
                    self.isAutoUpdatingStatus = false
                }
            }
        }
    }
    
    // 处理状态变更（仅用户手动操作时调用）
    private func handleStatusChange(newStatus: JobStatus) {
        // 如果是自动更新，不处理
        if isAutoUpdatingStatus {
            return
        }
        
        // 获取最新的职位信息
        guard let currentJob = dataManager.getJob(byId: job.id) else {
            return
        }
        
        let oldStatus = currentJob.status
        let isArchived = currentJob.isArchived
        
        // 如果状态没有变化，不做任何处理
        if oldStatus == newStatus {
            return
        }
        
        // 检查是否需要显示确认对话框
        // 条件：职位已归档 && 旧状态是offer或rejected（已中止） && 新状态是interviewing、wishlist或applied
        if isArchived && (oldStatus == .offer || oldStatus == .rejected) {
            if newStatus == .interviewing || newStatus == .wishlist || newStatus == .applied {
                // 需要确认，先恢复状态到旧值，保存待处理的新状态
                isAutoUpdatingStatus = true
                jobStatus = oldStatus
                DispatchQueue.main.async {
                    isAutoUpdatingStatus = false
                }
                pendingNewStatus = newStatus
                showingUnarchiveConfirm = true
                return
            }
        }
        
        // 不需要确认，不在这里更新 dataManager，等页面退出时同步
        // 这样可以避免页面刷新导致退出
    }
    
    // 删除面试记录
    private func deleteInterview(_ interview: Interview) {
        withAnimation {
            dataManager.deleteInterview(withId: interview.id)
            // 不需要手动更新面试列表，DataManager的@Published会自动更新
        }
    }
    
    // 日期格式化函数
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        // 使用应用内设置的语言
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年MM月dd日"
        } else {
            formatter.dateFormat = "MMM d, yyyy"
        }
        return formatter.string(from: date)
    }
    
    // 格式化日期（用于进度更新时间）
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        
        // 判断是否是今天
        if Calendar.current.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
            return "今天 \(formatter.string(from: date))"
        }
        
        // 判断是否是昨天
        if Calendar.current.isDateInYesterday(date) {
            formatter.dateFormat = "HH:mm"
            return "昨天 \(formatter.string(from: date))"
        }
        
        // 其他日期
        if actualLanguage == .chinese {
            formatter.dateFormat = "MM月dd日 HH:mm"
        } else {
            formatter.dateFormat = "MMM d, HH:mm"
        }
        return formatter.string(from: date)
    }
    
    // 获取公司名称首字母
    private func getCompanyInitial() -> String {
        if let firstChar = job.companyName.first {
            return String(firstChar).uppercased()
        }
        return "C"
    }
    
    // 根据公司名称生成颜色
    private func getCompanyColor() -> Color {
        let colors: [Color] = [
            Color(hex: "FF6B6B"), // 红色
            Color(hex: "4ECDC4"), // 青色
            Color(hex: "45B7D1"), // 蓝色
            Color(hex: "96CEB4"), // 绿色
            Color(hex: "FFEAA7"), // 黄色
            Color(hex: "DDA0DD"), // 紫色
            Color(hex: "F4A460"), // 橙色
            Color(hex: "FF9FF3")  // 粉色
        ]
        
        let hash = job.companyName.hash
        let index = abs(hash) % colors.count
        return colors[index]
    }
}

struct DetailInterviewItemView: View {
    var interview: Interview
    
    var body: some View {
        HStack(spacing: 16) {
            // 日期区域
            VStack(spacing: 4) {
                Text(getFormattedDay())
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Text(getWeekday())
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            .frame(width: 50)
            
            // 分隔线
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 1)
                .padding(.vertical, 8)
            
            // 面试内容
            VStack(alignment: .leading, spacing: 8) {
                Text(interview.type.displayName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.black)
                
                HStack {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                    
                    Text("\(interview.startTime) - \(interview.endTime)")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                }
                
                HStack {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                    
                    Text(interview.location)
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                }
            }
            
            Spacer()
            
            // 状态标签 - 有结果时显示结果，否则显示状态
            VStack {
                if interview.result != .none {
                    // 显示面试结果
                    Text(interview.result.displayName)
                        .font(.system(size: 12))
                        .foregroundColor(interview.result.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(interview.result.color.opacity(0.1))
                        .cornerRadius(12)
                } else {
                    // 显示面试状态
                    Text(interview.status.displayName)
                        .font(.system(size: 12))
                        .foregroundColor(interview.status.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(interview.status.color.opacity(0.1))
                        .cornerRadius(12)
                }
            }
        }
        .padding()
        .background(Color.white)
        .cornerRadius(10)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
    }
    
    // 安全获取日期
    private func getFormattedDay() -> String {
        let components = interview.shortDate.split(separator: "/")
        if components.count >= 2 {
            return String(components[1])
        }
        // 返回默认值
        return "日"
    }
    
    // 获取周几
    private func getWeekday() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "E"
        // 使用应用内设置的语言
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        return formatter.string(from: interview.date)
    }
}

// 添加一个新的简历选择视图
struct ResumeSelectionView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @Binding var selectedResume: Resume?
    
    var body: some View {
        VStack(spacing: 0) {
            // 检查是否有简历
            if dataManager.resumes.isEmpty {
                // 无简历状态
                VStack(spacing: 20) {
                    Spacer()
                    
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 48))
                        .foregroundColor(Color(hex: "CCCCCC"))
                    
                    Text("resume.select.no.resume".localized)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text("resume.select.upload.prompt".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.center)
                    
                    NavigationLink(destination: ResumeManagementView().environmentObject(dataManager)) {
                        Text("resume.select.go.upload".localized)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color(hex: "007AFF"))
                            .cornerRadius(8)
                    }
                    
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(Color(hex: "F7F7F7"))
            } else {
                // 简历列表
                List {
                    ForEach(dataManager.resumes) { resume in
                        Button(action: {
                            selectedResume = resume
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            HStack(spacing: 16) {
                                // 文件图标
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color(hex: "E9F0FC"))
                                        .frame(width: 52, height: 68)
                                    
                                    VStack(spacing: 3) {
                                        Text(resume.fileType)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(Color(hex: "4A86E8"))
                                        
                                        Text(resume.fileSize)
                                            .font(.system(size: 10))
                                            .foregroundColor(Color(hex: "4A86E8"))
                                    }
                                }
                                
                                // 简历信息
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(resume.name)
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(Color.primaryText)
                                        
                                        if resume.isDefault {
                                            Text("jobdetail.default".localized)
                                                .font(.system(size: 12))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 2)
                                                .background(Color(hex: "007AFF"))
                                                .cornerRadius(4)
                                        }
                                        
                                        Spacer()
                                    }
                                    
                                    Text("jobdetail.last.updated".localized(with: DateFormatter.shortDate.string(from: resume.lastUpdated)))
                                        .font(.system(size: 12))
                                        .foregroundColor(Color.secondaryText)
                                }
                                
                                // 选中状态
                                if selectedResume?.id == resume.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(Color(hex: "007AFF"))
                                } else {
                                    Image(systemName: "circle")
                                        .font(.system(size: 20))
                                        .foregroundColor(Color.secondaryText)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .listStyle(PlainListStyle())
            }
        }
        .navigationBarTitle("resume.select.title".localized, displayMode: .inline)
    }
}

// 可滑动的面试记录项视图
struct SwipeableInterviewItemView: View {
    let interview: Interview
    let onDelete: () -> Void
    
    @State private var offset: CGFloat = 0
    @State private var showingActionButtons = false
    @State private var showingInterviewDetail = false
    @State private var isDragging = false
    
    private let deleteButtonWidth: CGFloat = 80
    
    var body: some View {
        ZStack {
            // 背景删除按钮层
            HStack {
                Spacer()
                Button(action: {
                    withAnimation {
                        onDelete()
                    }
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white)
                        Text("jobdetail.delete".localized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .frame(width: deleteButtonWidth)
                    .frame(maxHeight: .infinity)
                    .background(Color.red)
                    .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
                .opacity(showingActionButtons ? 1 : 0)
            }
            
            // 主要内容层
            DetailInterviewItemView(interview: interview)
                .contentShape(Rectangle())
                .offset(x: offset)
                .onTapGesture {
                    // 只有在没有显示删除按钮且没有正在拖拽时才响应点击
                    if !showingActionButtons && !isDragging {
                        showingInterviewDetail = true
                    } else if showingActionButtons {
                        // 如果显示了删除按钮，点击内容区域重置位置
                        resetPosition()
                    }
                }
                .gesture(swipeGesture)
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: offset)
        }
        .clipped()
        .background(
            NavigationLink(
                destination: InterviewDetailView(interview: interview),
                isActive: $showingInterviewDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
    }
    
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                isDragging = true
                
                // 只允许向左滑动显示删除按钮
                if value.translation.width < 0 && !showingActionButtons {
                    let newOffset = max(-deleteButtonWidth, value.translation.width)
                    offset = newOffset
                } else if value.translation.width > 0 && showingActionButtons {
                    // 向右滑动隐藏删除按钮
                    let newOffset = min(0, -deleteButtonWidth + value.translation.width)
                    offset = newOffset
                }
            }
            .onEnded { value in
                isDragging = false
                
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    if value.translation.width < -deleteButtonWidth / 3 && !showingActionButtons {
                        // 向左滑动超过阈值，显示删除按钮
                        offset = -deleteButtonWidth
                        showingActionButtons = true
                    } else if value.translation.width > deleteButtonWidth / 3 && showingActionButtons {
                        // 向右滑动超过阈值，隐藏删除按钮
                        resetPosition()
                    } else if showingActionButtons {
                        // 没有超过阈值，恢复到显示删除按钮的位置
                        offset = -deleteButtonWidth
                    } else {
                        // 没有超过阈值，恢复到原始位置
                        resetPosition()
                    }
                }
            }
    }
    
    private func resetPosition() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            offset = 0
            showingActionButtons = false
        }
    }
}

// 在DateFormatter扩展中添加简短日期格式
extension DateFormatter {
    static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        if Locale.current.languageCode == "zh" {
            formatter.dateFormat = "yyyy年MM月dd日"
        } else {
            formatter.dateFormat = "MMM d, yyyy"
        }
        return formatter
    }()
}

private struct NextActionEditor: View {
    @Environment(\.dismiss) private var dismiss
    let job: Job
    let onSave: (NextAction?) -> Void
    @State private var title: String
    @State private var hasDueDate: Bool
    @State private var dueAt: Date
    @State private var reminderChoice: Int
    @State private var isCompleted: Bool

    init(job: Job, onSave: @escaping (NextAction?) -> Void) {
        self.job = job
        self.onSave = onSave
        _title = State(initialValue: job.nextAction?.title ?? "")
        _hasDueDate = State(initialValue: job.nextAction?.dueAt != nil)
        _dueAt = State(initialValue: job.nextAction?.dueAt ?? Date().addingTimeInterval(86_400))
        _reminderChoice = State(initialValue: job.nextAction?.reminderOffsetsSeconds.first ?? 3_600)
        _isCompleted = State(initialValue: job.nextAction?.isCompleted ?? false)
    }

    var body: some View {
        NavigationView {
            Form {
                TextField("next.action.placeholder".localized, text: $title)
                Toggle("next.action.set.due".localized, isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("next.action.due".localized, selection: $dueAt)
                    Picker("next.action.reminder".localized, selection: $reminderChoice) {
                        Text("next.action.reminder.hour".localized).tag(3_600)
                        Text("next.action.reminder.day".localized).tag(86_400)
                    }
                }
                if job.nextAction != nil { Toggle("next.action.completed".localized, isOn: $isCompleted) }
                if job.nextAction != nil {
                    Button("next.action.delete".localized, role: .destructive) { onSave(nil); dismiss() }
                }
            }
            .navigationTitle("next.action.title".localized)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save".localized) {
                        var action = job.nextAction ?? NextAction(
                            applicationID: job.id,
                            title: title,
                            dueAt: nil,
                            timeZoneIdentifier: nil,
                            reminderOffsetsSeconds: []
                        )
                        action.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        action.dueAt = hasDueDate ? dueAt : nil
                        action.timeZoneIdentifier = hasDueDate ? TimeZone.current.identifier : nil
                        action.reminderOffsetsSeconds = hasDueDate ? [reminderChoice] : []
                        action.isCompleted = isCompleted
                        action.completedAt = isCompleted ? (action.completedAt ?? Date()) : nil
                        onSave(action)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct JobDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            JobDetailView(job: DataManager().jobs[0])
                .environmentObject(DataManager())
        }
    }
}

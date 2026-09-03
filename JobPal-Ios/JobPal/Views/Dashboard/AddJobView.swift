//
//  AddJobView.swift
//  JobPal
//
//  Created by 尹少军 on 2025/6/8.
//

import SwiftUI

struct AddJobView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject private var workflowManager = CustomWorkflowManager.shared
    
    @State private var companyName = ""
    @State private var position = ""
    @State private var status = JobStatus.wishlist
    @State private var detailedStage = ApplicationStage.saved
    @State private var workflowTemplate = WorkflowTemplate.international
    @State private var selectedCustomWorkflowID: UUID?
    @State private var selectedCustomStageID: UUID?
    @State private var sourceType = ApplicationSourceType.manual
    @State private var selectedResumeID: UUID?
    @State private var applicationDate: Date? = nil
    @State private var salary = ""
    @State private var location = ""
    @State private var description = ""
    @State private var requirements = ""
    @State private var notes = ""
    @State private var jobUrl = ""
    @State private var showingSubscriptionUpgrade = false
    @State private var showingUpgradePrompt = false
    
    // 职位描述图片相关
    @State private var descriptionType: DescriptionType = .text
    @State private var descriptionImages: [UIImage] = []
    @State private var descriptionImagePaths: [String] = []
    
    // AI 解析相关
    @State private var showingAIParseSheet = false
    @State private var showingAIUpgradePrompt = false
    
    // 编辑模式的job参数
    var job: Job?
    var isEditing: Bool { job != nil }
    
    init(job: Job? = nil) {
        self.job = job
        if let job = job {
            _companyName = State(initialValue: job.companyName)
            _position = State(initialValue: job.position)
            _status = State(initialValue: job.status)
            _detailedStage = State(initialValue: job.detailedStage)
            _workflowTemplate = State(initialValue: job.workflowTemplateID)
            _selectedCustomWorkflowID = State(initialValue: job.customWorkflowID)
            _selectedCustomStageID = State(initialValue: job.customStageID)
            _sourceType = State(initialValue: job.sourceType ?? .manual)
            _selectedResumeID = State(initialValue: job.resumeVersionID ?? job.selectedResumeId)
            _applicationDate = State(initialValue: job.applicationDate ?? Date())
            _salary = State(initialValue: job.salary ?? "")
            _location = State(initialValue: job.location ?? "")
            _description = State(initialValue: job.description ?? "")
            _notes = State(initialValue: job.notes ?? "")
            _jobUrl = State(initialValue: job.jobUrl ?? "")
            _descriptionType = State(initialValue: job.descriptionType)
            _descriptionImagePaths = State(initialValue: job.descriptionImagePaths ?? [])
            // 图片将在onAppear中加载
        }
    }
    
    var isFormValid: Bool {
        !companyName.isEmpty && !position.isEmpty
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // 保留旧实现以便回滚，轻量记录模式默认隐藏 AI 解析。
                if !isEditing && TrackerFeatureFlags.aiJobParsing {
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
                                Text("AI 智能解析 JD")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text("粘贴职位描述或链接，自动填充信息")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding()
                        .background(Color.secondaryBackground)
                        .cornerRadius(16)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                }
                
                // 基本信息部分
                FormSectionView(title: LocalizedStrings.addJobBasicInfo.localized) {
                    FormFieldView(label: LocalizedStrings.addJobCompanyName.localized, isRequired: true) {
                        TextField(LocalizedStrings.addJobCompanyPlaceholder.localized, text: $companyName)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                    }
                    
                    FormFieldView(label: LocalizedStrings.addJobPosition.localized, isRequired: true) {
                        TextField(LocalizedStrings.addJobPositionPlaceholder.localized, text: $position)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                    }
                    
                    FormFieldView(label: LocalizedStrings.addJobStatus.localized) {
                        Picker("流程", selection: $workflowTemplate) {
                            Text("International").tag(WorkflowTemplate.international)
                            Text("中国校招").tag(WorkflowTemplate.chinaCampus)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: workflowTemplate) { _ in
                            selectedCustomWorkflowID = nil
                            selectedCustomStageID = nil
                        }

                        if dataManager.isSubscriptionActive && !workflowManager.workflows.isEmpty {
                            Picker("workflow.custom".localized, selection: $selectedCustomWorkflowID) {
                                Text("workflow.builtin".localized).tag(UUID?.none)
                                ForEach(workflowManager.workflows) { workflow in
                                    Text(workflow.name).tag(UUID?.some(workflow.id))
                                }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: selectedCustomWorkflowID) { id in
                                selectedCustomStageID = workflowManager.workflow(id: id)?.stages.sorted { $0.order < $1.order }.first?.id
                                applySelectedCustomStage()
                            }
                        }

                        if let workflow = workflowManager.workflow(id: selectedCustomWorkflowID) {
                            Picker("当前阶段", selection: $selectedCustomStageID) {
                                ForEach(workflow.stages.sorted { $0.order < $1.order }) { stage in
                                    Text(stage.name).tag(UUID?.some(stage.id))
                                }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: selectedCustomStageID) { _ in applySelectedCustomStage() }
                            .padding(.vertical, 8)
                        } else {
                            Picker("当前阶段", selection: $detailedStage) {
                                ForEach(stagesForTemplate) { stage in
                                    Text(stage.displayName).tag(stage)
                                }
                            }
                            .pickerStyle(.menu)
                            .onChange(of: detailedStage) { newValue in status = newValue.legacyStatus }
                            .padding(.vertical, 8)
                        }
                    }
                    
                    // 申请日期：只有在状态不是愿望清单时才显示
                    if status != .wishlist {
                        FormFieldView(label: LocalizedStrings.addJobDate.localized) {
                            DatePicker(
                                LocalizedStrings.addJobDatePicker.localized,
                                selection: Binding(
                                    get: { applicationDate ?? Date() },
                                    set: { applicationDate = $0 }
                                ),
                                displayedComponents: .date
                            )
                            .datePickerStyle(CompactDatePickerStyle())
                            .padding(.vertical, 10)
                            .padding(.horizontal, 16)
                            .background(Color(hex: "F5F5F5"))
                            .cornerRadius(10)
                        }
                    }
                }

                FormSectionView(title: "投递来源") {
                    FormFieldView(label: "来源") {
                        Picker("来源", selection: $sourceType) {
                            ForEach(ApplicationSourceType.allCases) { source in
                                Text(source.displayName).tag(source)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    if !dataManager.resumes.isEmpty {
                        FormFieldView(label: "使用的简历版本") {
                            Picker("简历版本", selection: $selectedResumeID) {
                                Text("未关联").tag(UUID?.none)
                                ForEach(dataManager.resumes) { resume in
                                    Text(resume.versionName).tag(UUID?.some(resume.id))
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }
                }
                
                // 薪资信息部分
                FormSectionView(title: LocalizedStrings.addJobSalaryInfo.localized) {
                    FormFieldView(label: LocalizedStrings.addJobSalary.localized) {
                        TextField(LocalizedStrings.addJobSalaryPlaceholder.localized, text: $salary)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                        
                        Text(LocalizedStrings.addJobSalaryHint.localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .padding(.top, 6)
                    }
                }
                
                // 工作地点部分
                FormSectionView(title: "addjob.location".localized) {
                    FormFieldView(label: "addjob.location.label".localized) {
                        TextField("addjob.location.placeholder".localized, text: $location)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                        
                        Text("addjob.location.hint".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .padding(.top, 6)
                    }
                }
                
                // 职位信息部分
                FormSectionView(title: LocalizedStrings.addJobDescription.localized) {
                    FormFieldView(label: LocalizedStrings.addJobDescriptionLabel.localized) {
                        JobDescriptionImageEditor(
                            descriptionType: $descriptionType,
                            descriptionText: $description,
                            descriptionImages: $descriptionImages,
                            descriptionImagePaths: $descriptionImagePaths
                        )
                    }
                }
                
                // 职位链接部分
                FormSectionView(title: "addjob.job.url".localized) {
                    FormFieldView(label: "addjob.job.url.label".localized) {
                        TextField("addjob.job.url.placeholder".localized, text: $jobUrl)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                        
                        Text("addjob.job.url.hint".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .padding(.top, 6)
                    }
                }
                
                // 备注部分
                FormSectionView(title: LocalizedStrings.addJobNotes.localized) {
                    FormFieldView(label: LocalizedStrings.addJobNotesLabel.localized) {
                        TextEditor(text: $notes)
                            .frame(height: 120)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(Color.tertiaryBackground)
                            .cornerRadius(10)
                        
                        Text(LocalizedStrings.addJobNotesHint.localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .padding(.top, 6)
                    }
                }
                

            }
            .padding(.bottom, 50)
        }
        .background(Color.background.edgesIgnoringSafeArea(.all))
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(isEditing ? LocalizedStrings.editJobTitle.localized : LocalizedStrings.addJobTitle.localized)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: {
                saveJob()
            }) {
                Text(LocalizedStrings.addJobSave.localized)
                    .foregroundColor(isFormValid ? Color(hex: "007AFF") : Color(hex: "007AFF").opacity(0.6))
                        .fontWeight(.semibold)
                }
                .disabled(!isFormValid)
            }
        }
        .sheet(isPresented: $showingSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
            }
        }
        .sheet(isPresented: $showingAIParseSheet) {
            AIParseForAddJobView(
                companyName: $companyName,
                position: $position,
                salary: $salary,
                location: $location,
                description: $description,
                jobUrl: $jobUrl,
                descriptionImages: $descriptionImages,
                descriptionType: $descriptionType
            )
        }
        .overlay(
            Group {
                if showingUpgradePrompt {
                    UpgradePromptView(
                        title: LocalizedStrings.upgradePromptTitle.localized,
                        message: LocalizedStrings.upgradePromptMessageJob.localized,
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
        .refreshOnLanguageChange()
        .onAppear {
            // 加载已保存的图片
            if !descriptionImagePaths.isEmpty && descriptionImages.isEmpty {
                descriptionImages = JobDescriptionImageManager.shared.loadImages(fromPaths: descriptionImagePaths)
            }
        }
    }
    
    // 获取状态对应的颜色
    private func statusColor(for status: JobStatus) -> Color {
        switch status {
        case .wishlist:
            return Color(hex: "2196F3") // 蓝色
        case .applied:
            return Color(hex: "FF9800") // 橙色
        case .interviewing:
            return Color(hex: "9C27B0") // 紫色
        case .offer:
            return Color(hex: "4CAF50") // 绿色
        case .rejected:
            return Color(hex: "F44336") // 红色
        }
    }
    
    private func saveJob() {
        if let existingJob = job {
            // 编辑模式：更新现有职位
            var updatedJob = existingJob
            updatedJob.companyName = companyName
            updatedJob.position = position
            updatedJob.status = status
            let stageChanged = updatedJob.detailedStage != detailedStage || updatedJob.customStageID != selectedCustomStageID
            updatedJob.workflowTemplateID = workflowTemplate
            updatedJob.customWorkflowID = selectedCustomWorkflowID
            updatedJob.customStageID = selectedCustomStageID
            updatedJob.detailedStage = detailedStage
            updatedJob.sourceType = sourceType
            updatedJob.sourceURL = jobUrl.isEmpty ? nil : jobUrl
            updatedJob.selectedResumeId = selectedResumeID
            updatedJob.resumeVersionID = selectedResumeID
            updatedJob.applicationDate = applicationDate
            updatedJob.salary = salary
            updatedJob.location = location.isEmpty ? nil : location
            updatedJob.description = description.isEmpty ? nil : description
            if descriptionType == .text {
                updatedJob.jobDescriptionSnapshot = description.isEmpty ? nil : description
                updatedJob.snapshotCapturedAt = description.isEmpty ? nil : (updatedJob.snapshotCapturedAt ?? Date())
            }
            updatedJob.notes = notes.isEmpty ? nil : notes
            updatedJob.jobUrl = jobUrl.isEmpty ? nil : jobUrl
            updatedJob.descriptionType = descriptionType
            if stageChanged {
                let now = Date()
                updatedJob.applicationEvents.append(ApplicationEvent(applicationID: updatedJob.id, eventType: .manualStageSet, occurredAt: now, stageEffectiveAt: now, sourceType: .manual, summary: selectedCustomStage?.name ?? detailedStage.displayName, stage: detailedStage, customStageID: selectedCustomStageID))
                updatedJob.statusUpdatedAt = now
            }
            
            // 处理图片保存
            if descriptionType == .images && !descriptionImages.isEmpty {
                // 删除旧图片
                if let oldPaths = existingJob.descriptionImagePaths {
                    JobDescriptionImageManager.shared.deleteImages(atPaths: oldPaths)
                }
                // 保存新图片
                let newPaths = JobDescriptionImageManager.shared.saveImages(descriptionImages, forJobId: existingJob.id)
                updatedJob.descriptionImagePaths = newPaths
                updatedJob.description = nil // 图片模式下清空文字描述
            } else if descriptionType == .text {
                // 文字模式下删除图片
                if let oldPaths = existingJob.descriptionImagePaths {
                    JobDescriptionImageManager.shared.deleteImages(atPaths: oldPaths)
                }
                updatedJob.descriptionImagePaths = nil
            }
            
            dataManager.updateJob(updatedJob)
            presentationMode.wrappedValue.dismiss()
        } else {
            // 添加模式：检查是否可以创建新职位
            if !dataManager.canAddNewJob() {
                // 显示升级提示
                showingUpgradePrompt = true
                return
            }
            
            // 创建新职位
            let jobId = UUID()
            var imagePaths: [String]? = nil
            
            // 处理图片保存
            if descriptionType == .images && !descriptionImages.isEmpty {
                imagePaths = JobDescriptionImageManager.shared.saveImages(descriptionImages, forJobId: jobId)
            }
            
            // 根据状态决定是否设置申请日期
            // 如果状态是愿望清单，不设置申请日期
            // 如果状态是已申请或更高，设置申请日期
            let finalApplicationDate: Date? = status == .wishlist ? nil : (applicationDate ?? Date())
            
            let newJob = Job(
                id: jobId,
                companyName: companyName,
                position: position,
                status: status,
                interviews: [],
                applicationDate: finalApplicationDate,
                salary: salary,
                location: location.isEmpty ? nil : location,
                description: descriptionType == .text ? (description.isEmpty ? nil : description) : nil,
                notes: notes.isEmpty ? nil : notes,
                jobUrl: jobUrl.isEmpty ? nil : jobUrl,
                descriptionType: descriptionType,
                descriptionImagePaths: imagePaths
                , workflowTemplateID: workflowTemplate
                , customWorkflowID: selectedCustomWorkflowID
                , customStageID: selectedCustomStageID
                , detailedStage: detailedStage
                , sourceType: sourceType
                , sourceURL: jobUrl.isEmpty ? nil : jobUrl
                , resumeVersionID: selectedResumeID
                , jobDescriptionSnapshot: descriptionType == .text && !description.isEmpty ? description : nil
                , snapshotCapturedAt: descriptionType == .text && !description.isEmpty ? Date() : nil
            )
            var trackedJob = newJob
            let now = Date()
            trackedJob.applicationEvents.append(ApplicationEvent(applicationID: trackedJob.id, eventType: .manualStageSet, occurredAt: now, stageEffectiveAt: now, sourceType: .manual, summary: selectedCustomStage?.name ?? detailedStage.displayName, stage: detailedStage, customStageID: selectedCustomStageID))
            dataManager.addJob(trackedJob)
            presentationMode.wrappedValue.dismiss()
        }
    }

    private var stagesForTemplate: [ApplicationStage] {
        if workflowTemplate == .chinaCampus {
            return [.saved, .applied, .assessment, .groupInterview, .firstRound, .secondRound, .finalRound, .offer, .rejected, .withdrawn]
        }
        return [.saved, .applied, .assessment, .recruiterScreen, .interview, .finalRound, .offer, .rejected, .withdrawn]
    }

    private var selectedCustomStage: CustomWorkflowStage? {
        workflowManager.stage(workflowID: selectedCustomWorkflowID, stageID: selectedCustomStageID)
    }

    private func applySelectedCustomStage() {
        guard let stage = selectedCustomStage else { return }
        status = stage.legacyStatus
        detailedStage = ApplicationStage.migrated(from: stage.legacyStatus)
    }
}

// 状态选择按钮
struct StatusButton: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isSelected ? Color(hex: "2196F3").opacity(0.1) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(isSelected ? Color(hex: "2196F3") : Color.gray.opacity(0.3), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? Color(hex: "2196F3") : .gray)
    }
}

// 面试类型选择按钮，更紧凑的版本
struct CompactStatusButton: View {
    let title: String
    let isSelected: Bool
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isSelected ? Color(hex: "2196F3").opacity(0.1) : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(isSelected ? Color(hex: "2196F3") : Color.gray.opacity(0.3), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(PlainButtonStyle())
        .foregroundColor(isSelected ? Color(hex: "2196F3") : .gray)
    }
}

struct FormSectionView<Content: View>: View {
    let title: String
    let content: Content
    
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .padding(.top, 8)
            
            VStack(spacing: 20) {
                content
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color.secondaryBackground)
        .overlay(
            Rectangle()
                .frame(height: 8)
                .foregroundColor(Color(hex: "F2F2F7")),
            alignment: .bottom
        )
    }
}

struct FormFieldView<Content: View>: View {
    let label: String
    let isRequired: Bool
    let content: Content
    
    init(label: String, isRequired: Bool = false, @ViewBuilder content: () -> Content) {
        self.label = label
        self.isRequired = isRequired
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                if isRequired {
                    Text("*")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.red)
                }
            }
            
            content
        }
    }
}

struct AddJobView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            AddJobView()
                .environmentObject(DataManager())
        }
    }
}

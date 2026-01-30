//
//  JobListingDetailView.swift
//  JobPal
//
//  职位详情页面
//

import SwiftUI

struct JobListingDetailView: View {
    let jobId: Int
    
    @State private var job: JobListingDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingApplyAlert = false
    @State private var showingUpgradePrompt = false
    @State private var showMapActionSheet = false
    
    // Toast 提示相关
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var toastIcon = "checkmark.circle.fill"
    @State private var toastColor = Color.success
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var savedJobsService = SavedJobsService.shared
    
    private let service = JobListingService.shared
    
    /// 是否已收藏
    private var isLiked: Bool {
        savedJobsService.isSaved(jobId: jobId)
    }
    
    /// 是否已添加到意愿清单（根据 jobUrl 判断）
    private var isInWishlist: Bool {
        guard let job = job else { return false }
        return dataManager.jobs.contains { existingJob in
            if let existingUrl = existingJob.jobUrl, !existingUrl.isEmpty {
                return existingUrl == job.url
            }
            return false
        }
    }
    
    /// 获取已添加的意愿清单职位（用于删除）
    private var wishlistJob: Job? {
        guard let job = job else { return nil }
        return dataManager.jobs.first { existingJob in
            if let existingUrl = existingJob.jobUrl, !existingUrl.isEmpty {
                return existingUrl == job.url
            }
            return false
        }
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            if isLoading {
                loadingView
            } else if let error = errorMessage {
                errorView(error)
            } else if let job = job {
                jobDetailContent(job)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if let job = job {
                    Button(action: shareJob) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(Color.primaryText)
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task {
            await loadJobDetail()
        }
        .alert("访问原站", isPresented: $showingApplyAlert) {
            Button("common.cancel".localized, role: .cancel) {}
            Button("确认访问") {
                applyJob()
            }
        } message: {
            Text("即将打开职位原始链接")
        }
        .alert("upgrade.prompt.title".localized, isPresented: $showingUpgradePrompt) {
            Button("common.cancel".localized, role: .cancel) {}
            Button("upgrade.prompt.upgrade".localized) {
                // 跳转到订阅页面
            }
        } message: {
            Text("upgrade.prompt.message.job".localized)
        }
        .confirmationDialog("选择地图应用", isPresented: $showMapActionSheet, titleVisibility: .visible) {
            Button("苹果地图") { openAppleMaps() }
            Button("高德地图") { openAmap() }
            Button("百度地图") { openBaiduMaps() }
            Button("取消", role: .cancel) {}
        }
        .overlay(
            // Toast 提示
            toastOverlay
        )
    }
    
    // MARK: - Toast 提示视图
    @ViewBuilder
    private var toastOverlay: some View {
        if showToast {
            VStack {
                Spacer()
                
                HStack(spacing: 8) {
                    Image(systemName: toastIcon)
                        .font(.system(size: 16))
                    Text(toastMessage)
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(toastColor.opacity(0.95))
                .cornerRadius(25)
                .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                
                Spacer()
                    .frame(height: 120) // 给底部按钮留空间
            }
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: showToast)
            .zIndex(999)
        }
    }
    
    // MARK: - 显示 Toast 方法
    private func showToastMessage(_ message: String, icon: String = "checkmark.circle.fill", color: Color = .success) {
        toastMessage = message
        toastIcon = icon
        toastColor = color
        
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            showToast = true
        }
        
        // 1.5秒后自动隐藏
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeOut(duration: 0.2)) {
                showToast = false
            }
        }
    }
    
    // MARK: - 加载视图
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("explore.loading".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
    }
    
    // MARK: - 错误视图
    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundColor(Color.warning)
            
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
            
            Button(action: {
                Task { await loadJobDetail() }
            }) {
                Text("common.retry".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Color.primaryAccent)
                    .cornerRadius(20)
            }
        }
        .padding(32)
    }
    
    // MARK: - 职位详情内容
    private func jobDetailContent(_ job: JobListingDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // 头部信息卡片
                headerCard(job)
                
                // 职位信息
                VStack(spacing: 16) {
                    // 基本信息
                    infoSection(job)
                    
                    // V2EX 职位特殊处理：只显示 description、技能要求、联系方式
                    if job.isV2EX {
                        // 职位描述（支持超链接）
                        if let description = job.description, !description.isEmpty {
                            linkableDescriptionSection(title: "explore.detail.description".localized, content: description)
                        }
                        
                        // 技能要求
                        if let skills = job.skills, !skills.isEmpty {
                            skillsSection(skills)
                        }
                        
                        // 联系方式（V2EX 必显示）
                        if job.hasContactInfo {
                            contactSection(job)
                        }
                    } else {
                        // 其他来源：判断是否显示结构化信息还是职位描述
                        let hasResponsibilities = job.jobResponsibilities != nil && !job.jobResponsibilities!.isEmpty
                        let hasRequirements = (job.jobRequirements ?? job.requirements) != nil && !(job.jobRequirements ?? job.requirements ?? "").isEmpty
                        let hasCompanyInfo = job.companyIndustry != nil || job.companySize != nil || job.companyStage != nil || (job.companyIntro != nil && !job.companyIntro!.isEmpty)
                        
                        let showStructuredInfo = hasResponsibilities && hasRequirements && hasCompanyInfo
                        
                        if showStructuredInfo {
                            // 显示结构化信息，不显示职位描述
                            
                            // 岗位职责
                            if let responsibilities = job.jobResponsibilities, !responsibilities.isEmpty {
                                descriptionSection(title: "explore.detail.responsibilities".localized, content: responsibilities)
                            }
                            
                            // 任职要求
                            if let requirements = job.jobRequirements ?? job.requirements, !requirements.isEmpty {
                                descriptionSection(title: "explore.detail.requirements".localized, content: requirements)
                            }
                        } else {
                            // 显示职位描述
                            if let description = job.description, !description.isEmpty {
                                linkableDescriptionSection(title: "explore.detail.description".localized, content: description)
                            }
                        }
                        
                        // 技能要求
                        if let skills = job.skills, !skills.isEmpty {
                            skillsSection(skills)
                        }
                        
                        // 福利待遇
                        if let benefits = job.benefits, !benefits.isEmpty {
                            descriptionSection(title: "explore.detail.benefits".localized, content: benefits)
                        }
                        
                        // 联系方式（所有来源都显示，如果有的话）
                        if job.hasContactInfo {
                            contactSection(job)
                        }
                        
                        // 公司信息
                        companySection(job)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
        }
        .safeAreaInset(edge: .bottom) {
            applyButton(job)
        }
    }
    
    // MARK: - 头部卡片
    private func headerCard(_ job: JobListingDetail) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // 职位名称和薪资
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(job.title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    Text(job.company)
                        .font(.system(size: 16))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                Text(job.formattedSalary)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.primaryAccent)
            }
            
            // 标签
            HStack(spacing: 8) {
                if !job.fullLocation.isEmpty {
                    DetailTag(icon: "mappin", text: job.fullLocation)
                }
                
                if job.isRemote {
                    DetailTag(icon: "house.fill", text: "远程", style: .highlight)
                }
                
                if let exp = job.experienceRequired {
                    DetailTag(icon: "briefcase", text: exp)
                }
                
                if let edu = job.educationRequired {
                    DetailTag(icon: "graduationcap", text: edu)
                }
            }
            
            // 来源和发布时间
            HStack {
                SourceTag(
                    source: job.source,
                    displayName: job.sourceDisplayName,
                    color: sourceColor(job.source)
                )
                
                Spacer()
                
                if let pubDate = job.pubDate {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 12))
                        Text(formatDate(pubDate))
                            .font(.system(size: 12))
                    }
                    .foregroundColor(Color.tertiaryText)
                }
            }
        }
        .padding(20)
        .background(Color.secondaryBackground)
    }
    
    // MARK: - 基本信息区块
    private func infoSection(_ job: JobListingDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("explore.detail.info".localized)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            VStack(spacing: 0) {
                if let jobType = job.jobType {
                    InfoRow(label: "工作类型", value: jobTypeDisplayName(jobType))
                    Divider().padding(.leading, 16)
                }
                
                if let months = job.salaryMonths, months != 12 {
                    InfoRow(label: "薪资结构", value: "\(months)薪")
                    Divider().padding(.leading, 16)
                }
                
                InfoRow(label: "浏览次数", value: "\(job.viewCount)")
            }
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // MARK: - 描述区块
    private func descriptionSection(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 复制按钮
                Button(action: {
                    UIPasteboard.general.string = content
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12))
                        Text("复制")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(Color.primaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primaryAccent.opacity(0.1))
                    .cornerRadius(6)
                }
            }
            
            Text(content)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(6)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
        }
    }
    
    // MARK: - 支持超链接的描述区块
    private func linkableDescriptionSection(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 复制全文按钮
                Button(action: {
                    UIPasteboard.general.string = content
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    
                    // 显示复制成功提示
                    showCopySuccessToast()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12))
                        Text("复制全文")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(Color.primaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primaryAccent.opacity(0.1))
                    .cornerRadius(6)
                }
            }
            
            LinkableTextView(text: content)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(6)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
        }
    }
    
    // MARK: - 显示复制成功提示
    private func showCopySuccessToast() {
        // 使用简单的 alert 或者可以实现一个 toast 组件
        // 这里暂时使用触觉反馈，实际项目中可以添加 toast 视图
    }
    
    // MARK: - 联系方式区块
    private func contactSection(_ job: JobListingDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("联系方式")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            VStack(spacing: 0) {
                Group {
                    if let email = job.contactEmail {
                        CopyableContactRow(icon: "envelope.fill", label: "邮箱", value: email)
                    }
                    
                    if let phone = job.contactPhone {
                        if job.contactEmail != nil {
                            Divider().padding(.leading, 16)
                        }
                        CopyableContactRow(icon: "phone.fill", label: "电话", value: phone)
                    }
                    
                    if let wechat = job.contactWechat {
                        if job.contactEmail != nil || job.contactPhone != nil {
                            Divider().padding(.leading, 16)
                        }
                        CopyableContactRow(icon: "message.fill", label: "微信", value: wechat)
                    }
                    
                    if let address = job.companyAddress {
                        // 只有当 district 不为 nil 且不为空字符串时，才显示地址
                        let hasValidDistrict = job.district != nil && 
                                             !(job.district?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
                        
                        if hasValidDistrict {
                            if job.contactEmail != nil || job.contactPhone != nil || job.contactWechat != nil {
                                Divider().padding(.leading, 16)
                            }
                            NavigableAddressRow(
                                address: address,
                                onNavigate: { showMapActionSheet = true }
                            )
                        }
                    }
                    
                    if let appUrl = job.applicationUrl {
                        if job.contactEmail != nil || job.contactPhone != nil || job.contactWechat != nil || job.companyAddress != nil {
                            Divider().padding(.leading, 16)
                        }
                        ContactLinkRow(icon: "link", label: "申请链接", url: appUrl)
                    }
                }
            }
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // MARK: - 技能区块
    private func skillsSection(_ skills: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("explore.detail.skills".localized)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            FlowLayout(spacing: 8) {
                ForEach(skills, id: \.self) { skill in
                    Text(skill)
                        .font(.system(size: 13))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.primaryAccent.opacity(0.1))
                        .foregroundColor(Color.primaryAccent)
                        .cornerRadius(6)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // MARK: - 公司信息区块
    private func companySection(_ job: JobListingDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("explore.detail.company".localized)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)
            
            VStack(spacing: 0) {
                InfoRow(label: "公司名称", value: job.company)
                
                if let industry = job.companyIndustry {
                    Divider().padding(.leading, 16)
                    InfoRow(label: "所属行业", value: industry)
                }
                
                if let size = job.companySize {
                    Divider().padding(.leading, 16)
                    InfoRow(label: "公司规模", value: size)
                }
                
                if let stage = job.companyStage {
                    Divider().padding(.leading, 16)
                    InfoRow(label: "融资阶段", value: stage)
                }
                
                if let intro = job.companyIntro, !intro.isEmpty {
                    Divider().padding(.leading, 16)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("公司简介")
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                        Text(intro)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                            .lineSpacing(4)
                    }
                    .padding(16)
                }
            }
            .background(Color.secondaryBackground)
            .cornerRadius(12)
        }
    }
    
    // MARK: - 申请按钮
    private func applyButton(_ job: JobListingDetail) -> some View {
        VStack(spacing: 0) {
            // 顶部分隔线阴影
            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
                .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: -2)
            
            HStack(spacing: 12) {
                // 收藏按钮
                Button(action: {
                    let wasLiked = isLiked
                    Task {
                        await savedJobsService.toggleSave(jobId: jobId)
                    }
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    
                    // 显示 Toast 提示
                    if wasLiked {
                        showToastMessage("已取消收藏", icon: "heart", color: Color.secondaryText)
                    } else {
                        showToastMessage("已收藏", icon: "heart.fill", color: Color.error)
                    }
                }) {
                    Image(systemName: isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 20))
                        .foregroundColor(isLiked ? Color.error : Color.primaryText)
                        .frame(width: 48, height: 48)
                        .background(isLiked ? Color.error.opacity(0.1) : Color.tertiaryBackground)
                        .cornerRadius(10)
                }
                
                // 添加到求职意愿按钮（可切换）
                Button(action: {
                    toggleWishlist()
                }) {
                    Image(systemName: isInWishlist ? "checkmark.rectangle.stack.fill" : "plus.rectangle.on.folder")
                        .font(.system(size: 18))
                        .foregroundColor(isInWishlist ? Color.success : Color.primaryAccent)
                        .frame(width: 48, height: 48)
                        .background(isInWishlist ? Color.success.opacity(0.1) : Color.primaryAccent.opacity(0.1))
                        .cornerRadius(10)
                }
                
                // 访问原站按钮
                Button(action: {
                    showingApplyAlert = true
                }) {
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: "safari")
                                .font(.system(size: 15))
                            Text("访问原站")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        
                        // V2EX 提示信息
                        if job.isV2EX {
                            Text("V2EX 原站需要梯子")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color.primaryAccent)
                    .cornerRadius(10)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.secondaryBackground)
        }
    }
    
    // MARK: - Helper Methods
    
    // 打开苹果地图
    private func openAppleMaps() {
        guard let job = job, let address = job.companyAddress else { return }
        let encodedAddress = address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?q=\(encodedAddress)") {
            UIApplication.shared.open(url)
        }
    }
    
    // 打开高德地图
    private func openAmap() {
        guard let job = job, let address = job.companyAddress else { return }
        let encodedAddress = address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        // 先尝试打开高德地图App
        if let url = URL(string: "iosamap://poi?sourceApplication=JobPal&name=\(encodedAddress)"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            // 如果没有安装高德地图，打开网页版
            if let webUrl = URL(string: "https://uri.amap.com/search?keyword=\(encodedAddress)") {
                UIApplication.shared.open(webUrl)
            }
        }
    }
    
    // 打开百度地图
    private func openBaiduMaps() {
        guard let job = job, let address = job.companyAddress else { return }
        let encodedAddress = address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        // 先尝试打开百度地图App
        if let url = URL(string: "baidumap://map/geocoder?address=\(encodedAddress)&src=JobPal"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            // 如果没有安装百度地图，打开网页版
            if let webUrl = URL(string: "https://api.map.baidu.com/geocoder?address=\(encodedAddress)&output=html&src=JobPal") {
                UIApplication.shared.open(webUrl)
            }
        }
    }
    

    private func loadJobDetail() async {
        isLoading = true
        errorMessage = nil
        
        do {
            job = try await service.fetchJobDetail(id: jobId)
            
            // 调试：打印联系方式信息
            if let job = job {
                print("=== 职位详情加载成功 ===")
                print("职位ID: \(job.id)")
                print("职位名称: \(job.title)")
                print("公司: \(job.company)")
                print("--- 联系方式 ---")
                print("邮箱: \(job.contactEmail ?? "无")")
                print("电话: \(job.contactPhone ?? "无")")
                print("微信: \(job.contactWechat ?? "无")")
                print("申请链接: \(job.applicationUrl ?? "无")")
                print("公司地址: \(job.companyAddress ?? "无")")
                print("hasContactInfo: \(job.hasContactInfo)")
                print("==================")
            }
        } catch {
            errorMessage = error.localizedDescription
            print("❌ 加载职位详情失败: \(error.localizedDescription)")
        }
        
        isLoading = false
    }
    
    private func applyJob() {
        guard let job = job else { return }
        
        Task {
            do {
                let url = try await service.trackApplyClick(jobId: job.id)
                if let applyURL = URL(string: url) {
                    await MainActor.run {
                        openURL(applyURL)
                    }
                }
            } catch {
                // 直接打开原始链接
                if let applyURL = URL(string: job.url) {
                    openURL(applyURL)
                }
            }
        }
    }
    
    /// 切换意愿清单状态
    private func toggleWishlist() {
        guard let job = job else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        if isInWishlist {
            // 已在意愿清单中，移除
            removeFromWishlist()
        } else {
            // 不在意愿清单中，添加
            addToWishlist()
        }
    }
    
    /// 从意愿清单移除
    private func removeFromWishlist() {
        guard let existingJob = wishlistJob else { return }
        
        // 从 DataManager 删除
        dataManager.deleteJob(existingJob)
        
        // 触觉反馈
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // 显示 Toast 提示
        showToastMessage("已从意愿清单移除", icon: "minus.circle.fill", color: Color.warning)
    }
    
    private func addToWishlist() {
        guard let job = job else { return }
        
        // 检查是否可以添加新职位（免费版限制）
        if !dataManager.canAddNewJob() {
            showingUpgradePrompt = true
            return
        }
        
        // 格式化薪资字符串
        var salaryString = ""
        if let salaryMin = job.salaryMin, let salaryMax = job.salaryMax {
            salaryString = "\(salaryMin / 1000)K-\(salaryMax / 1000)K"
        } else if let raw = job.salaryRaw, !raw.isEmpty {
            salaryString = raw
        }
        
        // 创建新的 Job 对象，状态为意愿清单
        let newJob = Job(
            companyName: job.company,
            position: job.title,
            status: .wishlist,
            salary: salaryString,
            location: job.fullLocation.isEmpty ? nil : job.fullLocation,
            description: job.description,
            jobUrl: job.url
        )
        
        // 添加到 DataManager
        dataManager.addJob(newJob)
        
        // 触觉反馈
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // 显示 Toast 提示
        showToastMessage("已添加到意愿清单", icon: "checkmark.circle.fill", color: Color.success)
    }
    
    private func shareJob() {
        guard let job = job else { return }
        
        // 分享职位信息 + 原始链接
        // TODO: 等 Web 端上线后改为 JobPal Deep Link
        let shareText = """
        【\(job.title)】\(job.company)
        💰 \(job.formattedSalary)
        📍 \(job.fullLocation)
        
        \(job.url)
        
        —— 来自 JobPal 求职助手
        """
        
        let activityVC = UIActivityViewController(
            activityItems: [shareText],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first,
           let rootVC = window.rootViewController {
            rootVC.present(activityVC, animated: true)
        }
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
    
    private func sourceColor(_ source: String) -> String {
        switch source.lowercased() {
        case "v2ex": return "4A90A4"
        case "eleduck": return "D4A84B"  // 电鸭柔和金色
        case "guopin": return "D32F2F"  // 国聘红色（央国企主题色）
        case "boss": return "00BFA5"
        case "lagou": return "11BE6C"
        case "zhipin": return "2D8CF0"
        case "liepin": return "FF6B35"
        default: return "8E8E93"
        }
    }
    
    private func jobTypeDisplayName(_ type: String) -> String {
        switch type.lowercased() {
        case "full-time", "fulltime": return "全职"
        case "part-time", "parttime": return "兼职"
        case "contract": return "合同工"
        case "intern", "internship": return "实习"
        default: return type
        }
    }
}

// MARK: - 详情标签组件
struct DetailTag: View {
    let icon: String
    let text: String
    var style: TagStyle = .secondary
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11))
            Text(text)
                .font(.system(size: 12))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(backgroundColor)
        .foregroundColor(textColor)
        .cornerRadius(6)
    }
    
    private var backgroundColor: Color {
        switch style {
        case .highlight:
            return Color.success.opacity(0.15)
        default:
            return Color.tertiaryBackground
        }
    }
    
    private var textColor: Color {
        switch style {
        case .highlight:
            return Color.success
        default:
            return Color.secondaryText
        }
    }
}

// MARK: - 信息行组件
struct InfoRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
        }
        .padding(16)
    }
}

// MARK: - 可复制的联系方式行
struct CopyableContactRow: View {
    let icon: String
    let label: String
    let value: String
    
    @State private var showCopiedAlert = false
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryAccent)
                .frame(width: 24)
            
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .lineLimit(1)
            
            Button(action: {
                UIPasteboard.general.string = value
                showCopiedAlert = true
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                
                // 自动隐藏提示
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    showCopiedAlert = false
                }
            }) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryAccent)
            }
        }
        .padding(16)
        .overlay(
            Group {
                if showCopiedAlert {
                    Text("已复制")
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(8)
                        .transition(.opacity)
                }
            }
        )
    }
}

// MARK: - 可导航的地址行
struct NavigableAddressRow: View {
    let address: String
    let onNavigate: () -> Void
    
    @State private var showCopiedAlert = false
    
    var body: some View {
        HStack {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 14))
                .foregroundColor(Color.primaryAccent)
                .frame(width: 24)
            
            Text("地址")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
            
            Spacer()
            
            Text(address)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .lineLimit(1)
            
            // 复制按钮
            Button(action: {
                UIPasteboard.general.string = address
                showCopiedAlert = true
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                
                // 自动隐藏提示
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    showCopiedAlert = false
                }
            }) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryAccent)
            }
            
            // 导航按钮
            Button(action: {
                onNavigate()
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            }) {
                Image(systemName: "location.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryAccent)
            }
        }
        .padding(16)
        .overlay(
            Group {
                if showCopiedAlert {
                    Text("已复制")
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(8)
                        .transition(.opacity)
                }
            }
        )
    }
}

// MARK: - 联系方式链接行
struct ContactLinkRow: View {
    let icon: String
    let label: String
    let url: String
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        Button(action: {
            if let linkURL = URL(string: url) {
                openURL(linkURL)
            }
        }) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryAccent)
                    .frame(width: 24)
                
                Text(label)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                
                Spacer()
                
                Text(url)
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryAccent)
                    .lineLimit(1)
                    .underline()
                
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12))
                    .foregroundColor(Color.primaryAccent)
            }
            .padding(16)
        }
    }
}

// MARK: - 支持超链接的文本视图
struct LinkableTextView: View {
    let text: String
    
    @Environment(\.openURL) private var openURL
    
    var body: some View {
        Text(attributedText)
            .font(.system(size: 14))
            .foregroundColor(Color.secondaryText)
            .lineSpacing(6)
            .environment(\.openURL, OpenURLAction { url in
                openURL(url)
                return .handled
            })
    }
    
    private var attributedText: AttributedString {
        var attributedString = AttributedString(text)
        
        // 检测 URL 模式
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let nsString = text as NSString
        let matches = detector?.matches(in: text, options: [], range: NSRange(location: 0, length: nsString.length)) ?? []
        
        for match in matches.reversed() {
            if let url = match.url {
                // 使用 NSRange 转换为 String.Index
                guard let range = Range(match.range, in: text) else { continue }
                
                // 获取 URL 文本
                let urlText = String(text[range])
                
                // 在 AttributedString 中找到对应的范围
                if let attributedRange = attributedString.range(of: urlText) {
                    attributedString[attributedRange].foregroundColor = Color.primaryAccent
                    attributedString[attributedRange].underlineStyle = .single
                    attributedString[attributedRange].link = url
                }
            }
        }
        
        return attributedString
    }
}

// MARK: - Preview
struct JobListingDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            JobListingDetailView(jobId: 1)
        }
    }
}

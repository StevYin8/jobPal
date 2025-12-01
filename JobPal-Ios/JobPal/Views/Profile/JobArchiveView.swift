import SwiftUI

struct JobArchiveView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var expandedYears: Set<Int> = []
    
    // 获取所有最终状态的职位（已录用或已中止）
    var finalStatusJobs: [Job] {
        dataManager.getFinalStatusJobs()
    }
    
    // 按年份分组
    var jobsByYear: [Int: [Job]] {
        Dictionary(grouping: finalStatusJobs) { job in
            Calendar.current.component(.year, from: job.applicationDate ?? Date())
        }
    }
    
    // 按年份排序（从新到旧）
    var sortedYears: [Int] {
        jobsByYear.keys.sorted(by: >)
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            if finalStatusJobs.isEmpty {
                // 空状态
                VStack(spacing: 16) {
                    Image(systemName: "archivebox")
                        .font(.system(size: 48))
                        .foregroundColor(Color(hex: "CCCCCC"))
                        .padding(.bottom, 8)
                    
                    Text("jobarchive.empty.title".localized)
                        .font(.system(size: 18, weight: .medium))
                    
                    Text("jobarchive.empty.subtitle".localized)
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 100)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        // 统计信息
                        HStack(spacing: 12) {
                            StatItem(
                                count: finalStatusJobs.count,
                                label: "jobarchive.total".localized
                            )
                            StatItem(
                                count: finalStatusJobs.filter { $0.status == .offer }.count,
                                label: "jobarchive.offered".localized
                            )
                            StatItem(
                                count: finalStatusJobs.filter { $0.status == .rejected }.count,
                                label: "jobarchive.rejected".localized
                            )
                            StatItem(
                                count: finalStatusJobs.filter { $0.status != .offer && $0.status != .rejected }.count,
                                label: "jobarchive.inprogress".localized
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 12)
                        
                        // 按年份分组的职位列表
                        ForEach(sortedYears, id: \.self) { year in
                            YearSectionView(
                                year: year,
                                jobs: jobsByYear[year] ?? [],
                                isExpanded: expandedYears.contains(year),
                                dataManager: dataManager,
                                onToggle: {
                                    if expandedYears.contains(year) {
                                        expandedYears.remove(year)
                                    } else {
                                        expandedYears.insert(year)
                                    }
                                }
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 100)
                    }
                }
            }
        }
        .navigationBarTitle("jobarchive.title".localized, displayMode: .inline)
        .onAppear {
            // 默认展开当前年份
            let currentYear = Calendar.current.component(.year, from: Date())
            if sortedYears.contains(currentYear) {
                expandedYears.insert(currentYear)
            }
        }
        .refreshOnLanguageChange()
    }
}

// 年份分组视图
struct YearSectionView: View {
    let year: Int
    let jobs: [Job]
    let isExpanded: Bool
    let dataManager: DataManager
    let onToggle: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // 年份标题（可点击折叠/展开）
            Button(action: onToggle) {
                HStack {
                    Text("\(year)")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    Text("(\(jobs.count))")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(Color.secondaryBackground)
            }
            .buttonStyle(PlainButtonStyle())
            
            // 职位列表（展开时显示）
            if isExpanded {
                VStack(spacing: 0) {
                    ForEach(jobs.sorted(by: { ($0.applicationDate ?? Date()) > ($1.applicationDate ?? Date()) })) { job in
                        SwipeableArchiveJobRow(job: job, dataManager: dataManager)
                        
                        if job.id != jobs.last?.id {
                            Divider()
                                .background(Color.divider)
                                .padding(.leading, 16)
                        }
                    }
                }
                .background(Color.secondaryBackground)
            }
        }
        .cornerRadius(12)
        .padding(.bottom, 12)
    }
}

// 可滑动的归档职位行
struct SwipeableArchiveJobRow: View {
    let job: Job
    let dataManager: DataManager
    
    @State private var offset: CGFloat = 0
    @State private var showingActionButtons = false
    @State private var showingDeleteAlert = false
    @State private var showingRestoreAlert = false
    @State private var showingDetailView = false
    
    private let buttonWidth: CGFloat = 70
    private let totalButtonsWidth: CGFloat = 140 // 2个按钮
    
    var body: some View {
        ZStack {
            // 背景按钮
            actionButtonsView
            // 主内容
            mainContentView
        }
        .frame(height: 70)
        .clipped()
        .alert("jobarchive.restore.title".localized, isPresented: $showingRestoreAlert) {
            Button("common.cancel".localized, role: .cancel) { }
            Button("jobarchive.restore.confirm".localized) {
                restoreJob()
            }
        } message: {
            Text("jobarchive.restore.message".localized)
        }
        .alert("common.delete.title".localized, isPresented: $showingDeleteAlert) {
            Button("common.cancel".localized, role: .cancel) { }
            Button("common.delete".localized, role: .destructive) {
                deleteJob()
            }
        } message: {
            Text("jobarchive.delete.message".localized)
        }
        .background(
            NavigationLink(destination: JobDetailView(job: job).environmentObject(dataManager), isActive: $showingDetailView) {
                EmptyView()
            }
            .hidden()
        )
    }
    
    // MARK: - 背景按钮（宽度跟随滑动距离）
    private var actionButtonsView: some View {
        HStack(spacing: 0) {
            Spacer()
            
            // 按钮容器 - 宽度等于滑动的距离
            HStack(spacing: 0) {
                // 恢复按钮
                Button(action: {
                    showingRestoreAlert = true
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                        Text("jobarchive.restore".localized)
                            .font(.system(size: 10))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: max(0, -offset / 2))
                .background(Color(hex: "34C759"))
                
                // 删除按钮
                Button(action: {
                    showingDeleteAlert = true
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                        Text("common.delete".localized)
                            .font(.system(size: 10))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: max(0, -offset / 2))
                .background(Color(hex: "FF3B30"))
            }
            .frame(width: max(0, -offset))
        }
    }
    
    // MARK: - 主内容
    private var mainContentView: some View {
        ArchiveJobCardView(job: job)
            .background(Color.secondaryBackground)
            .contentShape(Rectangle())
            .offset(x: offset)
            .simultaneousGesture(swipeGesture)
            .onTapGesture {
                if showingActionButtons {
                    // 如果操作按钮显示中，收起按钮
                    resetPosition()
                } else {
                    // 否则跳转到详情页
                    showingDetailView = true
                }
            }
    }
    
    // MARK: - 滑动手势
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onChanged { value in
                let horizontalAmount = abs(value.translation.width)
                let verticalAmount = abs(value.translation.height)
                
                // 只有当水平滑动距离是垂直滑动距离的2倍以上时，才认为是水平滑动
                if value.translation.width < -20 && horizontalAmount > verticalAmount * 2 {
                    withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.9)) {
                        let newOffset = min(0, max(-totalButtonsWidth, value.translation.width))
                        offset = newOffset
                    }
                }
            }
            .onEnded { value in
                withAnimation(.easeOut(duration: 0.25)) {
                    if value.translation.width < -50 && offset < -totalButtonsWidth / 3 {
                        offset = -totalButtonsWidth
                        showingActionButtons = true
                    } else {
                        resetPosition()
                    }
                }
            }
    }
    
    // MARK: - 方法
    private func resetPosition() {
        withAnimation(.easeOut(duration: 0.25)) {
            offset = 0
            showingActionButtons = false
        }
    }
    
    private func restoreJob() {
        dataManager.unarchiveJob(job)
        resetPosition()
    }
    
    private func deleteJob() {
        dataManager.deleteJob(job)
    }
}

// 归档职位卡片视图
struct ArchiveJobCardView: View {
    let job: Job
    
    var body: some View {
        HStack(spacing: 12) {
            // 状态指示器 - 使用去饱和的颜色
            Circle()
                .fill(job.status.color)
                .frame(width: 8, height: 8)
                .saturation(0.9)  // 降低饱和度
                .brightness(-0.0) // 稍微变暗
            
            // 公司和职位信息
            VStack(alignment: .leading, spacing: 4) {
                Text(job.companyName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Text(job.position)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
            
            // 申请日期和状态
            VStack(alignment: .trailing, spacing: 4) {
                // 状态标签 - 使用去饱和的颜色
                Text(job.status.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(job.status.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(job.status.color.opacity(0.15))
                    .cornerRadius(8)
                    .saturation(0.4)  // 降低饱和度
                    .brightness(-0.05) // 稍微变暗
                
                // 申请日期
                Text(formatDate(job.applicationDate ?? Date()))
                    .font(.system(size: 12))
                    .foregroundColor(Color.tertiaryText)
            }
            
            // 右箭头
            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(Color.tertiaryText)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
            formatter.dateFormat = "MM月dd日"
        } else {
            formatter.dateFormat = "MMM dd"
        }
        return formatter.string(from: date)
    }
}

struct JobArchiveView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            JobArchiveView()
                .environmentObject(DataManager())
        }
    }
}


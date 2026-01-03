import SwiftUI

// 进度节点类型
enum ProgressNodeType: Equatable {
    case wishlist
    case applied
    case interviewPlaceholder  // 没有面试记录时的占位节点
    case interview(index: Int, interview: Interview)
    case offer
    
    static func == (lhs: ProgressNodeType, rhs: ProgressNodeType) -> Bool {
        switch (lhs, rhs) {
        case (.wishlist, .wishlist): return true
        case (.applied, .applied): return true
        case (.offer, .offer): return true
        case (.interviewPlaceholder, .interviewPlaceholder): return true
        case (.interview(let i1, _), .interview(let i2, _)): return i1 == i2
        default: return false
        }
    }
}

// 统一的职位进度视图组件
struct UnifiedProgressTrackView: View {
    @Binding var selectedStatus: JobStatus
    @EnvironmentObject var dataManager: DataManager
    var jobId: UUID? // 职位ID，可选类型
    var job: Job? // 直接保存Job对象，避免通过ID重新获取
    var isInteractive: Bool = true // 是否可交互
    @State private var showUnarchiveAlert: Bool = false // 恢复归档提示
    @State private var pendingStatus: JobStatus? = nil // 待设置的状态
    @State private var showClearApplicationDateAlert: Bool = false // 清除申请日期提示
    
    // 为首页只读视图提供的初始化器
    init(status: JobStatus, job: Job) {
        self._selectedStatus = .constant(status)
        self.jobId = job.id
        self.job = job
        self.isInteractive = false
    }
    
    // 为交互式视图提供的初始化器
    init(selectedStatus: Binding<JobStatus>, jobId: UUID?, isInteractive: Bool = true) {
        self._selectedStatus = selectedStatus
        self.jobId = jobId
        self.job = nil
        self.isInteractive = isInteractive
    }
    
    // 获取当前job对象
    var currentJob: Job? {
        if let job = self.job {
            return job
        }
        guard let jobId = jobId else { return nil }
        return dataManager.getJob(byId: jobId)
    }
    
    // 获取排序后的面试列表（按日期升序）
    // 使用 dataManager.interviews 作为唯一数据源，避免重复
    var sortedInterviews: [Interview] {
        guard let jobId = jobId ?? job?.id else { return [] }
        return dataManager.interviews
            .filter { $0.jobId == jobId }
            .sorted { $0.date < $1.date }
    }
    
    // 动态生成进度节点
    var progressNodes: [ProgressNodeType] {
        var nodes: [ProgressNodeType] = [.wishlist, .applied]
        
        if sortedInterviews.isEmpty {
            // 没有面试记录时，显示一个默认的面试节点（使用 index -1 表示占位）
            nodes.append(.interviewPlaceholder)
        } else {
            // 为每个面试添加节点
            for (index, interview) in sortedInterviews.enumerated() {
                nodes.append(.interview(index: index, interview: interview))
            }
        }
        
        // 添加录用节点
        nodes.append(.offer)
        
        return nodes
    }
    
    // 当前状态的索引
    var currentIndex: Int {
        // 如果状态是 rejected
        if selectedStatus == .rejected {
            // 如果有面试记录，显示到最后一个面试节点
            if let lastInterviewIndex = progressNodes.lastIndex(where: {
                if case .interview = $0 { return true }
                return false
            }) {
                return lastInterviewIndex
            }
            // 如果没有面试记录（申请被直接拒绝），停留在申请节点
            return 1 // 申请节点
        }
        
        // 如果状态是 interviewing
        if selectedStatus == .interviewing {
            // 先找真实的面试节点
            if let lastInterviewIndex = progressNodes.lastIndex(where: {
                if case .interview = $0 { return true }
                return false
            }) {
                return lastInterviewIndex
            }
            // 如果没有真实面试，找占位节点
            if let placeholderIndex = progressNodes.firstIndex(where: {
                if case .interviewPlaceholder = $0 { return true }
                return false
            }) {
                return placeholderIndex
            }
            return 1 // 默认返回申请节点
        }
        
        if selectedStatus == .offer {
            return progressNodes.count - 1
        }
        
        if selectedStatus == .applied {
            return 1
        }
        
        return 0 // wishlist
    }
    
    // 检查是否是申请被直接拒绝（没有面试记录）
    var isApplicationRejected: Bool {
        return selectedStatus == .rejected && sortedInterviews.isEmpty
    }
    
    // 检查是否有失败的面试
    var hasFailedInterview: Bool {
        return sortedInterviews.contains { $0.result == .failure }
    }
    
    // 检查是否有成功的面试
    var hasSuccessInterview: Bool {
        return sortedInterviews.contains { $0.result == .success }
    }
    
    // 检查是否有面试记录
    var hasInterviews: Bool {
        return !sortedInterviews.isEmpty
    }
    
    // 检查是否已归档
    var isArchived: Bool {
        guard let job = currentJob else { return false }
        return job.isArchived
    }
    
    // 初始化时检查面试记录，自动调整状态
    private func checkInterviewStatus() {
        // 如果有面试失败，状态应该是 rejected
        if hasFailedInterview && selectedStatus != .rejected {
            DispatchQueue.main.async {
                selectedStatus = .rejected
                
                if let job = currentJob {
                    var updatedJob = job
                    updatedJob.status = .rejected
                    updatedJob.statusUpdatedAt = Date()
                    dataManager.updateJob(updatedJob)
                }
            }
            return
        }
        
        // 如果有面试记录但状态还是愿望或已申请，自动调整到面试状态
        if hasInterviews && (selectedStatus == .wishlist || selectedStatus == .applied) {
            DispatchQueue.main.async {
                selectedStatus = .interviewing
                
                if let job = currentJob {
                    var updatedJob = job
                    updatedJob.status = .interviewing
                    updatedJob.statusUpdatedAt = Date()
                    dataManager.updateJob(updatedJob)
                }
            }
        }
    }
    
    // 用于强制刷新视图的标识符
    private var viewId: String {
        let interviewCount = sortedInterviews.count
        let interviewIds = sortedInterviews.map { $0.id.uuidString }.joined()
        return "\(interviewCount)-\(interviewIds)"
    }
    
    var body: some View {
        VStack(spacing: 10) {
            // 进度节点和线条
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // 背景线条
                    Rectangle()
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 2)
                        .position(x: geometry.size.width / 2, y: 10)
                    
                    // 计算节点位置并绘制线条
                    let nodeWidth: CGFloat = 16 // 节点宽度
                    let nodeCount = progressNodes.count
                    let availableWidth = geometry.size.width - nodeWidth
                    let spacing = nodeCount > 1 ? availableWidth / CGFloat(nodeCount - 1) : 0
                    
                    // 先计算进度宽度 - 只显示从起点到当前选择的状态
                    let progressWidth: CGFloat = {
                        if currentIndex == 0 {
                            return 0 // 第一个节点不显示进度
                        } else {
                            // 从愿望到当前选择状态的宽度
                            return spacing * CGFloat(currentIndex)
                        }
                    }()
                    
                    // 只有当有进度时才显示进度线
                    if currentIndex > 0 {
                        Rectangle()
                            .fill(Color(hex: "4CAF50")) // 绿色进度线
                            .frame(width: progressWidth, height: 2)
                            .position(x: progressWidth / 2, y: 10)
                    }
                    
                    // 节点
                    HStack(spacing: 0) {
                        ForEach(0..<nodeCount, id: \.self) { index in
                            if index > 0 {
                                Spacer()
                            }
                            
                            // 单个实心圆
                            Circle()
                                .fill(getNodeColor(for: index))
                                .frame(width: nodeWidth, height: nodeWidth)
                                .onTapGesture {
                                    handleNodeTap(index: index)
                                }
                                .opacity(nodeEnabledOpacity(for: index)) // 设置不可选节点的透明度
                        }
                    }
                }
            }
            .frame(height: 20)
            .onAppear {
                // 视图出现时检查面试状态
                checkInterviewStatus()
            }
            .alert("job.unarchive.title".localized, isPresented: $showUnarchiveAlert) {
                Button("common.cancel".localized, role: .cancel) {
                    pendingStatus = nil
                }
                Button("job.unarchive.confirm".localized) {
                    // 恢复归档并设置状态
                    if let status = pendingStatus, let job = currentJob {
                        var updatedJob = job
                        updatedJob.isArchived = false
                        updatedJob.status = status
                        updatedJob.statusUpdatedAt = Date()
                        // 如果从 wishlist 切换到 applied 或更高，设置申请日期
                        if status != .wishlist && updatedJob.applicationDate == nil {
                            updatedJob.applicationDate = Date()
                        }
                        dataManager.updateJob(updatedJob)
                        selectedStatus = status
                    }
                    pendingStatus = nil
                }
            } message: {
                Text("job.unarchive.message".localized)
            }
            // 清除申请日期确认对话框
            .alert("job.clear.application.date.title".localized, isPresented: $showClearApplicationDateAlert) {
                Button("common.cancel".localized, role: .cancel) {
                    pendingStatus = nil
                }
                Button("job.clear.application.date.confirm".localized, role: .destructive) {
                    // 确认切换到愿望清单并清除申请日期
                    if let job = currentJob {
                        var updatedJob = job
                        updatedJob.status = .wishlist
                        updatedJob.statusUpdatedAt = Date()
                        updatedJob.applicationDate = nil // 清除申请日期
                        dataManager.updateJob(updatedJob)
                        selectedStatus = .wishlist
                    }
                    pendingStatus = nil
                }
            } message: {
                Text("job.clear.application.date.message".localized)
            }
            
            // 标签
            HStack(spacing: 0) {
                ForEach(0..<progressNodes.count, id: \.self) { index in
                    if index > 0 {
                        Spacer()
                    }
                    
                    Text(getNodeLabel(for: index))
                        .font(.system(size: 12))
                        .foregroundColor(getNodeLabelColor(for: index))
                        .opacity(nodeEnabledOpacity(for: index)) // 设置不可选节点的透明度
                }
            }
            .padding(.horizontal, 8)
        }
        .id(viewId) // 当面试数据变化时强制刷新视图
    }
    
    // 处理节点点击
    private func handleNodeTap(index: Int) {
        guard isInteractive else { return }
        
        let node = progressNodes[index]
        
        // 确定目标状态
        let targetStatus: JobStatus
        switch node {
        case .wishlist:
            targetStatus = .wishlist
        case .applied:
            targetStatus = .applied
        case .interview, .interviewPlaceholder:
            targetStatus = .interviewing
        case .offer:
            targetStatus = .offer
        }
        
        // 如果已归档，提示是否恢复
        if isArchived {
            pendingStatus = targetStatus
            showUnarchiveAlert = true
            return
        }
        
        // 如果有面试失败，不允许选择录用
        if hasFailedInterview && targetStatus == .offer {
            return
        }
        
        // 如果有面试记录，只允许选择面试和录用
        if hasInterviews {
            if targetStatus == .interviewing || targetStatus == .offer {
                updateStatus(to: targetStatus)
            }
        } else {
            // 没有面试记录时可以选择任何状态
            // 但如果从 applied 或更高状态切换回 wishlist，需要确认
            if targetStatus == .wishlist && selectedStatus != .wishlist {
                // 检查当前状态是否有申请日期
                if let job = currentJob, job.applicationDate != nil {
                    pendingStatus = targetStatus
                    showClearApplicationDateAlert = true
                    return
                }
            }
            updateStatus(to: targetStatus)
        }
    }
    
    // 更新状态
    private func updateStatus(to status: JobStatus) {
        let oldStatus = selectedStatus
        selectedStatus = status
        
        // 更新状态时间戳
        if let job = currentJob {
            var updatedJob = job
            updatedJob.status = status
            updatedJob.statusUpdatedAt = Date()
            
            // 如果从 wishlist 切换到 applied 或更高状态，设置申请日期
            if oldStatus == .wishlist && status != .wishlist && updatedJob.applicationDate == nil {
                updatedJob.applicationDate = Date()
            }
            
            // 如果切换回 wishlist，清除申请日期（这里不会执行，因为已经在 handleNodeTap 中处理了）
            if status == .wishlist {
                updatedJob.applicationDate = nil
            }
            
            dataManager.updateJob(updatedJob)
        }
    }
    
    // 获取节点标签颜色
    private func getNodeLabelColor(for index: Int) -> Color {
        let node = progressNodes[index]
        
        // 当前节点使用节点颜色
        if index == currentIndex {
            return getNodeColor(for: index)
        }
        
        // 面试节点特殊处理：已完成/有结果的面试显示对应颜色
        if case .interview(_, let interview) = node {
            // 有明确结果的面试
            if interview.result != .none {
                return getNodeColor(for: index)
            }
            // 已完成但没有结果
            if interview.status == .completed {
                return getNodeColor(for: index)
            }
            // 已安排/已改期的面试（在当前节点之前的）
            if index < currentIndex && (interview.status == .scheduled || interview.status == .rescheduled) {
                return getNodeColor(for: index)
            }
        }
        
        // 已通过的节点（在当前节点之前）
        if index < currentIndex {
            return getNodeColor(for: index)
        }
        
        // 其他节点显示灰色
        return Color.gray
    }
    
    // 获取节点颜色
    private func getNodeColor(for index: Int) -> Color {
        let node = progressNodes[index]
        
        // 面试节点特殊处理
        if case .interview(_, let interview) = node {
            // 根据面试结果显示颜色
            switch interview.result {
            case .success:
                return Color(hex: "4CAF50") // 绿色 - 面试通过
            case .failure:
                return Color(hex: "F44336") // 红色 - 面试失败
            case .pending:
                return Color(hex: "FF9800") // 橙色 - 等待结果
            case .none:
                // 没有结果时，根据面试状态显示
                // 已完成但没有结果 -> 紫色（等待结果）
                if interview.status == .completed {
                    return Color(hex: "A78BFA") // 紫色
                }
                // 已安排/已改期 -> 蓝色
                if interview.status == .scheduled || interview.status == .rescheduled {
                    return Color(hex: "2196F3") // 蓝色
                }
                // 已取消的面试
                if interview.status == .canceled {
                    return Color.gray.opacity(0.5)
                }
                return Color.gray.opacity(0.3)
            }
        }
        
        // 面试占位节点
        if case .interviewPlaceholder = node {
            if index <= currentIndex {
                // 如果已录用且没有面试记录，面试节点显示绿色
                if selectedStatus == .offer {
                    return Color(hex: "4CAF50") // 绿色
                }
                return Color(hex: "2196F3") // 蓝色
            }
            return Color.gray.opacity(0.3)
        }
        
        if index <= currentIndex {
            // 从起点到当前选择的节点都使用相应的颜色
            if index == currentIndex {
                // 当前节点根据状态显示对应颜色
                switch node {
                case .applied:
                    // 如果申请被直接拒绝（没有面试记录），显示红色
                    if isApplicationRejected {
                        return Color(hex: "F44336") // 红色
                    }
                    return Color(hex: "2196F3") // 申请节点显示为蓝色
                case .offer:
                    return Color(hex: "4CAF50") // 录用节点显示为绿色
                default:
                    return Color.gray // 愿望节点显示为灰色
                }
            } else {
                // 当前路径上的节点显示为绿色
                return Color(hex: "4CAF50")
            }
        } else {
            // 未完成节点显示为灰色
            return Color.gray.opacity(0.3)
        }
    }
    
    // 节点是否可点击的透明度
    private func nodeEnabledOpacity(for index: Int) -> Double {
        let node = progressNodes[index]
        
        if !isInteractive {
            return 1.0
        }
        
        // 如果面试失败，录用节点不可点击
        if case .offer = node, hasFailedInterview {
            return 0.3
        }
        
        if hasInterviews {
            // 有面试记录时，只有面试、录用状态是完全不透明的
            switch node {
            case .interview, .offer:
                return 1.0
            default:
                return 0.5
            }
        }
        
        return 1.0 // 没有面试记录时所有状态都可选
    }
    
    // 获取节点标签
    private func getNodeLabel(for index: Int) -> String {
        let node = progressNodes[index]
        
        switch node {
        case .wishlist:
            return JobStatus.wishlist.shortName
        case .applied:
            return JobStatus.applied.shortName
        case .interviewPlaceholder:
            // 没有面试记录时显示"面试"
            return "job.status.interview.short".localized
        case .interview(let idx, _):
            // 显示"面试1"、"面试2"等，失败的面试通过颜色区分
            return "\("job.status.interview.short".localized)\(idx + 1)"
        case .offer:
            return JobStatus.offer.shortName
        }
    }
} 
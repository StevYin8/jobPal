import SwiftUI

/// 面试通知解析视图
struct InterviewParseView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var viewModel = AIViewModel()
    
    let job: Job?
    @State private var rawText = ""
    @State private var showingResult = false
    
    init(job: Job? = nil) {
        self.job = job
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // 说明文字
                        Text("粘贴面试通知（邮件、短信、微信消息等），AI 将自动提取面试信息")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top)
                        
                        // 关联职位（如果有）
                        if let job = job {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("关联职位")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text("\(job.position) @ \(job.companyName)")
                                        .font(.subheadline)
                                }
                                Spacer()
                                Image(systemName: "link")
                                    .foregroundColor(.accentColor)
                            }
                            .padding()
                            .background(Color.accentColor.opacity(0.1))
                            .cornerRadius(12)
                            .padding(.horizontal)
                        }
                        
                        // 文本输入框
                        TextEditor(text: $rawText)
                            .frame(minHeight: 200)
                            .padding(12)
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                            .padding(.horizontal)
                        
                        // 示例提示
                        VStack(alignment: .leading, spacing: 8) {
                            Text("示例内容：")
                                .font(.caption)
                                .fontWeight(.medium)
                            Text("您好，诚邀您参加我司面试。\n时间：2024年1月15日 14:00-15:00\n地点：北京市朝阳区xxx大厦\n联系人：张先生 138xxxx1234")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: parseInterview) {
                        HStack {
                            if viewModel.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text("智能解析")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(rawText.isEmpty ? Color.gray : Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(rawText.isEmpty || viewModel.isLoading)
                }
                .padding()
                .background(Color(.systemBackground))
            }
            .navigationTitle("AI 解析面试通知")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingResult) {
                if let parsed = viewModel.parsedInterview {
                    InterviewParseResultView(
                        parsedInterview: parsed,
                        job: job
                    ) { interview in
                        dataManager.addInterview(interview)
                        dismiss()
                    }
                }
            }
            .alert("今日 AI 使用已达上限", isPresented: $viewModel.showRateLimitAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("免费版每月可使用 15 次基础 AI 对话；智能解析面试通知是 Pro 功能。")
            }
            .alert("错误", isPresented: $viewModel.showError) {
                Button("确定", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "未知错误")
            }
        }
    }
    
    private func parseInterview() {
        Task {
            await viewModel.parseInterview(
                rawText: rawText,
                relatedJobTitle: job?.position,
                relatedCompanyName: job?.companyName
            )
            if viewModel.parsedInterview != nil {
                showingResult = true
            }
        }
    }
}

/// 面试解析结果视图
struct InterviewParseResultView: View {
    @Environment(\.dismiss) private var dismiss
    let parsedInterview: InterviewParseResponse
    let job: Job?
    let onCreateInterview: (Interview) -> Void
    
    @State private var companyName: String = ""
    @State private var jobTitle: String = ""
    @State private var round: String = ""
    @State private var interviewType: InterviewType = .video
    @State private var date: Date = Date()
    @State private var startTime: String = ""
    @State private var endTime: String = ""
    @State private var location: String = ""
    @State private var notes: String = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("公司名称", text: $companyName)
                    TextField("职位名称", text: $jobTitle)
                    TextField("面试轮次", text: $round)
                }
                
                Section("面试类型") {
                    Picker("类型", selection: $interviewType) {
                        ForEach(InterviewType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                Section("时间") {
                    DatePicker("日期", selection: $date, displayedComponents: .date)
                    TextField("开始时间", text: $startTime)
                    TextField("结束时间", text: $endTime)
                }
                
                Section("地点/链接") {
                    TextField("面试地点或会议链接", text: $location)
                }
                
                if let contactPerson = parsedInterview.contactPerson,
                   let contactPhone = parsedInterview.contactPhone {
                    Section("联系人") {
                        HStack {
                            Text(contactPerson)
                            Spacer()
                            Text(contactPhone)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Section("备注") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 60)
                }
            }
            .navigationTitle("解析结果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("创建面试") {
                        createInterview()
                    }
                    .disabled(job == nil)
                }
            }
            .onAppear {
                // 预填数据
                companyName = parsedInterview.companyName ?? job?.companyName ?? ""
                jobTitle = parsedInterview.jobTitle ?? job?.position ?? ""
                round = parsedInterview.round ?? "第\(parsedInterview.roundNumber ?? 1)轮"
                location = parsedInterview.location ?? parsedInterview.meetingLink ?? ""
                notes = parsedInterview.notes ?? ""
                
                // 解析面试类型
                if let typeStr = parsedInterview.interviewType?.lowercased() {
                    if typeStr.contains("phone") || typeStr.contains("电话") {
                        interviewType = .phone
                    } else if typeStr.contains("video") || typeStr.contains("视频") || typeStr.contains("online") {
                        interviewType = .video
                    } else if typeStr.contains("onsite") || typeStr.contains("现场") {
                        interviewType = .onsite
                    }
                }
                
                // 解析时间
                if let startTimeStr = parsedInterview.startTime {
                    parseDateTime(startTimeStr)
                }
                
                startTime = formatTime(parsedInterview.startTime)
                endTime = formatTime(parsedInterview.endTime)
            }
        }
    }
    
    private func parseDateTime(_ isoString: String) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsedDate = formatter.date(from: isoString) {
            date = parsedDate
        } else {
            // 尝试其他格式
            formatter.formatOptions = [.withInternetDateTime]
            if let parsedDate = formatter.date(from: isoString) {
                date = parsedDate
            }
        }
    }
    
    private func formatTime(_ isoString: String?) -> String {
        guard let isoString = isoString else { return "" }
        
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        
        if let date = formatter.date(from: isoString) {
            let timeFormatter = DateFormatter()
            timeFormatter.dateFormat = "HH:mm"
            return timeFormatter.string(from: date)
        }
        
        return isoString
    }
    
    private func createInterview() {
        guard let job = job else { return }
        
        let interview = Interview(
            jobId: job.id,
            companyName: companyName,
            jobTitle: jobTitle,
            date: date,
            startTime: startTime,
            endTime: endTime,
            location: location,
            type: interviewType,
            customTypeName: round,
            notes: notes
        )
        
        onCreateInterview(interview)
        dismiss()
    }
}

#Preview {
    InterviewParseView(job: Job(
        companyName: "字节跳动",
        position: "高级后端工程师",
        salary: "40-60K"
    ))
    .environmentObject(DataManager())
}

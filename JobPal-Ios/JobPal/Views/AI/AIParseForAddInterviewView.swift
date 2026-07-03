import SwiftUI
import PhotosUI
import UIKit

/// 输入模式枚举
enum AIInterviewParseInputMode: String, CaseIterable {
    case text = "文字"
    case image = "图片"
}

/// 用于 AddInterviewView 的 AI 解析视图
/// 解析完成后直接填充到表单字段
struct AIParseForAddInterviewView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = AIViewModel()
    
    // 关联的职位信息
    let job: Job?
    
    // 绑定到 AddInterviewView 的字段
    @Binding var selectedDate: Date
    @Binding var startTime: Date
    @Binding var endTime: Date
    @Binding var interviewType: String
    @Binding var notes: String
    @Binding var interviewForm: InterviewForm
    @Binding var onlineUrl: String
    @Binding var offlineAddress: String
    
    @State private var rawText = ""
    @State private var isProcessing = false
    @State private var inputMode: AIInterviewParseInputMode = .text
    
    // 图片选择相关
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var isExtractingText = false
    
    private let maxImageCount = 5
    
    /// 是否可以解析
    private var canParse: Bool {
        switch inputMode {
        case .text:
            return !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image:
            return !selectedImages.isEmpty
        }
    }
    
    /// 状态文字
    private var statusText: String {
        if isExtractingText {
            return "识别图片中..."
        } else if viewModel.isLoading {
            return "解析中..."
        } else {
            return "智能解析并填充"
        }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 模式选择器
                inputModeSelector
                    .padding(.top, 16)
                    .padding(.horizontal)
                
                // 内容区域
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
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
                        
                        if inputMode == .text {
                            textInputView
                        } else {
                            imageInputView
                        }
                    }
                    .padding(.top, 16)
                }
                
                // 底部按钮
                VStack(spacing: 12) {
                    Button(action: parseAndFill) {
                        HStack {
                            if viewModel.isLoading || isExtractingText {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: "wand.and.stars")
                            }
                            Text(statusText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(canParse && !viewModel.isLoading && !isExtractingText ? Color.accentColor : Color.gray)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(!canParse || viewModel.isLoading || isProcessing || isExtractingText)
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
    
    /// 模式选择器
    private var inputModeSelector: some View {
        HStack(spacing: 0) {
            ForEach(AIInterviewParseInputMode.allCases, id: \.self) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        inputMode = mode
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode == .text ? "text.alignleft" : "photo")
                        Text(mode.rawValue)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(inputMode == mode ? .white : .primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(inputMode == mode ? Color.accentColor : Color.clear)
                    )
                }
            }
        }
        .padding(4)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    /// 文字输入视图
    private var textInputView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("粘贴面试通知（邮件、短信、微信消息等），AI 将自动提取面试信息")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            // 文本输入框
            ZStack(alignment: .topLeading) {
                if rawText.isEmpty {
                    Text("粘贴面试通知内容...")
                        .foregroundColor(.gray.opacity(0.5))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                }
                
                TextEditor(text: $rawText)
                    .padding(12)
                    .opacity(rawText.isEmpty ? 0.25 : 1)
            }
            .frame(minHeight: 200)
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
    
    /// 图片输入视图
    private var imageInputView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("上传面试通知截图，AI 自动识别并提取信息")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(selectedImages.count)/\(maxImageCount)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal)
            
            // 图片选择区域
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    // 已选图片
                    ForEach(0..<selectedImages.count, id: \.self) { index in
                        ZStack(alignment: .topTrailing) {
                            // 序号标签
                            ZStack(alignment: .topLeading) {
                                Image(uiImage: selectedImages[index])
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 140, height: 180)
                                    .clipped()
                                    .cornerRadius(12)
                                
                                // 序号
                                Text("\(index + 1)")
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor)
                                    .clipShape(Circle())
                                    .offset(x: 8, y: 8)
                            }
                            
                            // 删除按钮
                            Button {
                                _ = withAnimation {
                                    selectedImages.remove(at: index)
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(.white)
                                    .shadow(color: .black.opacity(0.3), radius: 2)
                            }
                            .offset(x: -8, y: 8)
                        }
                    }
                    
                    // 添加图片按钮
                    if selectedImages.count < maxImageCount {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: maxImageCount - selectedImages.count,
                            matching: .images
                        ) {
                            VStack(spacing: 8) {
                                Image(systemName: "plus")
                                    .font(.system(size: 32, weight: .light))
                                Text("添加")
                                    .font(.subheadline)
                            }
                            .foregroundColor(.secondary)
                            .frame(width: 140, height: 180)
                            .background(Color(.systemGray6))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [5]))
                                    .foregroundColor(.gray.opacity(0.5))
                            )
                        }
                        .onChange(of: selectedPhotoItems) { newItems in
                            Task { await loadSelectedPhotos(newItems) }
                        }
                    }
                }
                .padding(.horizontal)
            }
            
            // 提示文字
            if selectedImages.isEmpty {
                Text("支持从招聘软件、邮件截图，最多可上传 \(maxImageCount) 张")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .padding(.horizontal)
            } else {
                Text("点击图片右上角 × 可删除")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .padding(.horizontal)
            }
        }
    }
    
    private func parseAndFill() {
        guard !isProcessing else { return }
        isProcessing = true
        
        Task {
            defer { isProcessing = false }
            
            var textToParse = rawText
            
            // 如果是图片模式，先提取文字
            if inputMode == .image {
                let extractedText = await extractTextFromImages()
                guard !extractedText.isEmpty else {
                    await MainActor.run {
                        viewModel.errorMessage = "未能从图片中识别到文字"
                        viewModel.showError = true
                    }
                    return
                }
                textToParse = extractedText
            }
            
            await viewModel.parseInterview(
                rawText: textToParse,
                relatedJobTitle: job?.position,
                relatedCompanyName: job?.companyName
            )
            
            if let parsed = viewModel.parsedInterview, parsed.parsedSuccess {
                await MainActor.run {
                    // 调试日志
                    print("========== AI 解析结果 ==========")
                    print("startTime: \(parsed.startTime ?? "nil")")
                    print("endTime: \(parsed.endTime ?? "nil")")
                    print("interviewType: \(parsed.interviewType ?? "nil")")
                    print("location: \(parsed.location ?? "nil")")
                    print("meetingLink: \(parsed.meetingLink ?? "nil")")
                    print("==================================")
                    
                    // 填充日期和时间
                    // 先尝试从 startTime 解析完整日期时间
                    var parsedDate: Date? = nil
                    
                    if let startTimeStr = parsed.startTime {
                        print("解析 startTime: \(startTimeStr)")
                        if let parsedDateTime = parseDateTime(startTimeStr) {
                            print("解析结果: \(parsedDateTime)")
                            parsedDate = parsedDateTime
                            selectedDate = Calendar.current.startOfDay(for: parsedDateTime)
                            startTime = parsedDateTime
                        }
                    }
                    
                    if let endTimeStr = parsed.endTime {
                        print("解析 endTime: \(endTimeStr)")
                        if let parsedEndTime = parseEndTime(endTimeStr, referenceDate: parsedDate) {
                            print("解析结果: \(parsedEndTime)")
                            print("更新前 endTime: \(endTime)")
                            endTime = parsedEndTime
                            print("更新后 endTime: \(endTime)")
                        }
                    }
                    
                    // 填充面试类型
                    if let type = parsed.interviewType {
                        // 映射解析的面试类型到表单类型
                        let mappedType = mapInterviewType(type)
                        interviewType = mappedType
                    }
                    
                    // 填充地点/链接
                    if let meetingLink = parsed.meetingLink, !meetingLink.isEmpty {
                        // 有会议链接，设置为线上面试
                        interviewForm = .online
                        onlineUrl = meetingLink
                    } else if let location = parsed.location, !location.isEmpty {
                        // 判断是线上还是线下
                        let loc = location.lowercased()
                        if loc.contains("http") || loc.contains("zoom") || loc.contains("腾讯会议") || loc.contains("teams") {
                            interviewForm = .online
                            onlineUrl = location
                        } else {
                            interviewForm = .offline
                            offlineAddress = location
                        }
                    }
                    
                    // 填充备注（联系人信息等）
                    var notesParts: [String] = []
                    if let round = parsed.round, !round.isEmpty {
                        notesParts.append("面试轮次：\(round)")
                    }
                    if let contactPerson = parsed.contactPerson, !contactPerson.isEmpty {
                        notesParts.append("联系人：\(contactPerson)")
                    }
                    if let contactPhone = parsed.contactPhone, !contactPhone.isEmpty {
                        notesParts.append("电话：\(contactPhone)")
                    }
                    if let contactEmail = parsed.contactEmail, !contactEmail.isEmpty {
                        notesParts.append("邮箱：\(contactEmail)")
                    }
                    if let parsedNotes = parsed.notes, !parsedNotes.isEmpty {
                        notesParts.append(parsedNotes)
                    }
                    if !notesParts.isEmpty {
                        notes = notesParts.joined(separator: "\n")
                    }
                    
                    // 关闭视图
                    dismiss()
                }
            }
        }
    }
    
    /// 解析日期时间字符串
    private func parseDateTime(_ dateTimeStr: String) -> Date? {
        print("parseDateTime 输入: \(dateTimeStr)")
        
        // 1. 首先尝试 ISO 8601 格式（AI 返回的格式如 2025-01-05T15:45:00+08:00）
        let iso8601Formatter = ISO8601DateFormatter()
        
        // 尝试带冒号时区格式 (+08:00)
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withColonSeparatorInTimeZone]
        if let date = iso8601Formatter.date(from: dateTimeStr) {
            print("ISO8601 (带冒号时区) 解析成功: \(date)")
            return date
        }
        
        // 尝试带毫秒和冒号时区格式
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds, .withColonSeparatorInTimeZone]
        if let date = iso8601Formatter.date(from: dateTimeStr) {
            print("ISO8601 (带毫秒+冒号时区) 解析成功: \(date)")
            return date
        }
        
        // 尝试不带冒号的时区格式 (+0800)
        iso8601Formatter.formatOptions = [.withInternetDateTime]
        if let date = iso8601Formatter.date(from: dateTimeStr) {
            print("ISO8601 (不带冒号时区) 解析成功: \(date)")
            return date
        }
        
        // 尝试带毫秒不带冒号时区格式
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso8601Formatter.date(from: dateTimeStr) {
            print("ISO8601 (带毫秒) 解析成功: \(date)")
            return date
        }
        
        // 2. 清理字符串：移除括号内容如"(周日)"，移除多余空格
        var cleanedStr = dateTimeStr
        // 移除括号及其内容
        if let range = cleanedStr.range(of: "\\([^)]*\\)", options: .regularExpression) {
            cleanedStr.removeSubrange(range)
        }
        // 移除"（）"中文括号
        if let range = cleanedStr.range(of: "（[^）]*）", options: .regularExpression) {
            cleanedStr.removeSubrange(range)
        }
        cleanedStr = cleanedStr.trimmingCharacters(in: .whitespaces)
        // 将连续空格替换为单个空格
        cleanedStr = cleanedStr.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        
        // 3. 尝试多种格式解析（包括单数字月/日）
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy年MM月dd日 HH:mm",
            "yyyy年M月d日 HH:mm",
            "yyyy年MM月dd日HH:mm",
            "yyyy年M月d日HH:mm",
            "yyyy/MM/dd HH:mm",
            "yyyy/M/d HH:mm",
            "MM月dd日 HH:mm",
            "M月d日 HH:mm",
            "yyyy-MM-dd",
            "yyyy年MM月dd日",
            "yyyy年M月d日",
            "yyyy/MM/dd",
            "yyyy/M/d",
        ]
        
        for format in formats {
            let formatter = createFormatter(format)
            if let date = formatter.date(from: cleanedStr) {
                print("格式 \(format) 解析成功: \(date)")
                return date
            }
        }
        
        // 4. 尝试分别解析日期和时间
        // 匹配 "2025年1月5日" 或类似格式
        let datePattern = "(\\d{4})年(\\d{1,2})月(\\d{1,2})日"
        let timePattern = "(\\d{1,2}):(\\d{2})"
        
        var year: Int?, month: Int?, day: Int?, hour: Int?, minute: Int?
        
        if let dateRegex = try? NSRegularExpression(pattern: datePattern),
           let match = dateRegex.firstMatch(in: dateTimeStr, range: NSRange(dateTimeStr.startIndex..., in: dateTimeStr)) {
            if let yearRange = Range(match.range(at: 1), in: dateTimeStr) {
                year = Int(dateTimeStr[yearRange])
            }
            if let monthRange = Range(match.range(at: 2), in: dateTimeStr) {
                month = Int(dateTimeStr[monthRange])
            }
            if let dayRange = Range(match.range(at: 3), in: dateTimeStr) {
                day = Int(dateTimeStr[dayRange])
            }
        }
        
        if let timeRegex = try? NSRegularExpression(pattern: timePattern),
           let match = timeRegex.firstMatch(in: dateTimeStr, range: NSRange(dateTimeStr.startIndex..., in: dateTimeStr)) {
            if let hourRange = Range(match.range(at: 1), in: dateTimeStr) {
                hour = Int(dateTimeStr[hourRange])
            }
            if let minuteRange = Range(match.range(at: 2), in: dateTimeStr) {
                minute = Int(dateTimeStr[minuteRange])
            }
        }
        
        // 构建日期
        var components = DateComponents()
        components.year = year ?? Calendar.current.component(.year, from: Date())
        components.month = month ?? Calendar.current.component(.month, from: Date())
        components.day = day ?? Calendar.current.component(.day, from: Date())
        components.hour = hour ?? 9
        components.minute = minute ?? 0
        
        if year != nil || hour != nil {
            let result = Calendar.current.date(from: components)
            print("手动解析成功: \(String(describing: result))")
            return result
        }
        
        print("解析失败")
        return nil
    }
    
    private func createFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter
    }
    
    /// 解析结束时间（可能只有时间部分）
    private func parseEndTime(_ timeStr: String, referenceDate: Date?) -> Date? {
        // 先尝试完整的日期时间解析
        if let fullDateTime = parseDateTime(timeStr) {
            return fullDateTime
        }
        
        // 如果只有时间部分，使用参考日期
        let timePattern = "(\\d{1,2}):(\\d{2})"
        if let timeRegex = try? NSRegularExpression(pattern: timePattern),
           let match = timeRegex.firstMatch(in: timeStr, range: NSRange(timeStr.startIndex..., in: timeStr)) {
            if let hourRange = Range(match.range(at: 1), in: timeStr),
               let minuteRange = Range(match.range(at: 2), in: timeStr),
               let hour = Int(timeStr[hourRange]),
               let minute = Int(timeStr[minuteRange]) {
                
                // 使用参考日期或当前日期
                let baseDate = referenceDate ?? Date()
                let calendar = Calendar.current
                
                return calendar.date(bySettingHour: hour,
                                   minute: minute,
                                   second: 0,
                                   of: baseDate)
            }
        }
        
        return nil
    }
    
    /// 映射面试类型
    private func mapInterviewType(_ type: String) -> String {
        let lowercased = type.lowercased()
        if lowercased.contains("电话") || lowercased.contains("phone") {
            return InterviewType.phone.rawValue
        } else if lowercased.contains("视频") || lowercased.contains("video") || lowercased.contains("线上") {
            return InterviewType.video.rawValue
        } else if lowercased.contains("现场") || lowercased.contains("onsite") || lowercased.contains("线下") {
            return InterviewType.onsite.rawValue
        } else if lowercased.contains("能力") || lowercased.contains("测试") || lowercased.contains("笔试") {
            return InterviewType.ability.rawValue
        } else if lowercased.contains("文化") || lowercased.contains("hr") {
            return InterviewType.culture.rawValue
        }
        return InterviewType.video.rawValue // 默认视频面试
    }
    
    /// 加载选中的多张图片
    private func loadSelectedPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        
        for item in items {
            do {
                if let data = try await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await MainActor.run {
                        if selectedImages.count < maxImageCount {
                            selectedImages.append(image)
                        }
                    }
                }
            } catch {
                print("⚠️ 加载图片失败: \(error)")
            }
        }
        
        // 清空选择器
        await MainActor.run {
            selectedPhotoItems = []
        }
    }
    
    /// 使用 Vision OCR 从图片提取文字，返回合并后的文本
    private func extractTextFromImages() async -> String {
        guard !selectedImages.isEmpty else { return "" }
        
        await MainActor.run { isExtractingText = true }
        
        var extractedTexts: [String] = []
        
        for image in selectedImages {
            if let text = await ImageTextExtractor.shared.extractTextAsync(from: image), !text.isEmpty {
                extractedTexts.append(text)
            }
        }
        
        await MainActor.run { isExtractingText = false }
        
        return extractedTexts.joined(separator: "\n\n")
    }
}

#Preview {
    AIParseForAddInterviewView(
        job: nil,
        selectedDate: .constant(Date()),
        startTime: .constant(Date()),
        endTime: .constant(Date()),
        interviewType: .constant("视频面试"),
        notes: .constant(""),
        interviewForm: .constant(.online),
        onlineUrl: .constant(""),
        offlineAddress: .constant("")
    )
}

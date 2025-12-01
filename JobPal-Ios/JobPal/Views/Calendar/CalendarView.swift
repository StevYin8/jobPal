import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedDate = Date()
    @State private var calendarDate = Date()
    @State private var isCalendarMinimized = false
    
    // 检测是否为iPad
    private var isIPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }
    
    // 跟踪当前月份
    private var currentMonthYearText: String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
        formatter.dateFormat = "yyyy年MM月"
        } else {
            formatter.dateFormat = "MMMM yyyy"
        }
        return formatter.string(from: calendarDate)
    }
    
    // 当前选中日期的面试（隐藏已归档职位的面试）
    private var interviewsForSelectedDate: [Interview] {
        return dataManager.getActiveInterviews().filter { interview in
            Calendar.current.isDate(interview.date, inSameDayAs: selectedDate)
        }
    }
    
    // 所有面试（用于完整列表，隐藏已归档职位的面试）
    private var allInterviews: [Interview] {
        return dataManager.getActiveInterviews().sorted { $0.date < $1.date }
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Color.background
                    .ignoresSafeArea(.all, edges: .bottom)
                
                VStack(spacing: 0) {
                // 月份选择器
                HStack {
                    Button(action: {
                        // 上个月
                        calendarDate = Calendar.current.date(byAdding: .month, value: -1, to: calendarDate) ?? calendarDate
                    }) {
                        Image(systemName: "chevron.left")
                            .foregroundColor(Color.primaryText)
                            .padding(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Spacer()
                    
                    Text(currentMonthYearText)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    
                    Spacer()
                    
                    Button(action: {
                        // 下个月
                        calendarDate = Calendar.current.date(byAdding: .month, value: 1, to: calendarDate) ?? calendarDate
                    }) {
                        Image(systemName: "chevron.right")
                            .foregroundColor(Color.primaryText)
                            .padding(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 15)
                .padding(.top, isIPad ? max(60, geometry.safeAreaInsets.top + 20) : 8) // iPad使用动态顶部边距
                
                // 日历部分
                VStack(spacing: 0) {
                    // 星期标题
                    HStack(spacing: 0) {
                        ForEach([
                            LocalizedStrings.calendarSun.localized,
                            LocalizedStrings.calendarMon.localized,
                            LocalizedStrings.calendarTue.localized,
                            LocalizedStrings.calendarWed.localized,
                            LocalizedStrings.calendarThu.localized,
                            LocalizedStrings.calendarFri.localized,
                            LocalizedStrings.calendarSat.localized
                        ], id: \.self) { weekday in
                            Text(weekday)
                                .font(.system(size: 14))
                                .frame(maxWidth: .infinity)
                                .foregroundColor(Color.secondaryText)
                        }
                    }
                    .padding(.vertical, 10)
                    .background(Color.secondaryBackground)
                    
                    // 日历网格
                    CalendarGridView(
                        calendarDate: $calendarDate,
                        selectedDate: $selectedDate,
                        isMinimized: $isCalendarMinimized,
                        interviews: dataManager.getActiveInterviews()
                    )
                    .padding(.bottom, 16)
                    .background(Color.secondaryBackground)
                    .onChange(of: selectedDate) { newValue in
                        withAnimation {
                            isCalendarMinimized = false
                        }
                    }
                }
                .background(Color.secondaryBackground)
                .cornerRadius(12)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                
                // 即将到来的面试
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(isCalendarMinimized ? LocalizedStrings.calendarUpcoming.localized : LocalizedStrings.calendarToday.localized)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Color.primaryText)
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 8)
                        
                        Spacer()
                    }
                    
                    if isCalendarMinimized {
                        // 显示所有即将到来的面试
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(allInterviews) { interview in
                                    NavigationLink(destination: InterviewDetailView(interview: interview)) {
                                        CalendarInterviewItemView(interview: interview)
                                            .padding(.horizontal, 16)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            .padding(.bottom, 100) // 底部增加padding给TabBar留空间
                        }
                    } else {
                        // 显示选中日期的面试
                        if interviewsForSelectedDate.isEmpty {
                            NoInterviewsView()
                                .padding(.bottom, 100) // 底部增加padding给TabBar留空间
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(interviewsForSelectedDate) { interview in
                                        NavigationLink(destination: InterviewDetailView(interview: interview)) {
                                            CalendarInterviewItemView(interview: interview)
                                                .padding(.horizontal, 16)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                }
                                .padding(.bottom, 100) // 底部增加padding给TabBar留空间
                            }
                        }
                    }
                }
                .background(Color.background)
            }
            }
            .overlay(
                // 添加面试按钮
                NavigationLink(destination: AddInterviewPickerView()) {
                    AddButtonView()
                }
                .buttonStyle(PlainButtonStyle())
                .padding(.trailing, 20)
                .padding(.bottom, 120), // 增加底部padding避免被TabBar遮挡
                alignment: .bottomTrailing
            )
        }
        .refreshOnLanguageChange()
    }
}

// 日历网格视图
struct CalendarGridView: View {
    @Binding var calendarDate: Date
    @Binding var selectedDate: Date
    @Binding var isMinimized: Bool
    
    let interviews: [Interview]
    
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    
    private var calendarDays: [CalendarDay] {
        generateCalendarDays()
    }
    
    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(calendarDays) { day in
                VStack(spacing: 2) {
                    Button(action: {
                        if day.isCurrentMonth {
                            selectedDate = day.date
                        }
                    }) {
                        ZStack {
                            Circle()
                                .fill(backgroundColor(for: day))
                                .frame(width: isMinimized ? 30 : 36, height: isMinimized ? 30 : 36)
                            
                            Text(String(day.day))
                                .font(.system(size: isMinimized ? 14 : 16))
                                .foregroundColor(textColor(for: day))
                        }
                    }
                    .disabled(!day.isCurrentMonth)
                    
                    // 统一高度的点指示器
                    Circle()
                        .fill(hasInterview(on: day.date) && day.isCurrentMonth ? Color(hex: "0088FF") : Color.clear)
                        .frame(width: 4, height: 4)
                }
                .frame(height: isMinimized ? 30 : 45)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isMinimized ? 0 : 10)
        .animation(.spring(), value: isMinimized)
    }
    
    // 生成日历数据
    private func generateCalendarDays() -> [CalendarDay] {
        let calendar = Calendar.current
        
        // 获取月份的第一天和天数
        let dateComponents = calendar.dateComponents([.year, .month], from: calendarDate)
        let firstDayOfMonth = calendar.date(from: dateComponents)!
        
        // 获取月份第一天是星期几（0是星期天，1是星期一，等等）
        let firstWeekday = calendar.component(.weekday, from: firstDayOfMonth)
        
        // 获取上个月的最后几天
        let daysInPreviousMonth = calendar.range(of: .day, in: .month, for: calendar.date(byAdding: .month, value: -1, to: firstDayOfMonth)!)!.count
        let numberOfDaysToAddFromPreviousMonth = firstWeekday - 1
        
        // 获取当月的总天数
        let numberOfDaysInMonth = calendar.range(of: .day, in: .month, for: firstDayOfMonth)!.count
        
        var days = [CalendarDay]()
        
        // 添加上个月的日期
        for i in 0..<numberOfDaysToAddFromPreviousMonth {
            let day = daysInPreviousMonth - numberOfDaysToAddFromPreviousMonth + i + 1
            let date = calendar.date(byAdding: .day, value: -numberOfDaysToAddFromPreviousMonth + i, to: firstDayOfMonth)!
            days.append(CalendarDay(id: "prev\(day)", day: day, date: date, isCurrentMonth: false))
        }
        
        // 添加当前月的日期
        for i in 1...numberOfDaysInMonth {
            let date = calendar.date(byAdding: .day, value: i - 1, to: firstDayOfMonth)!
            days.append(CalendarDay(id: "current\(i)", day: i, date: date, isCurrentMonth: true))
        }
        
        // 计算需要添加的下个月的天数以填满最后一行
        let totalDaysAdded = numberOfDaysToAddFromPreviousMonth + numberOfDaysInMonth
        let numberOfDaysToAddFromNextMonth = 7 - (totalDaysAdded % 7)
        if numberOfDaysToAddFromNextMonth < 7 {
            // 添加下个月的日期
            for i in 1...numberOfDaysToAddFromNextMonth {
                let date = calendar.date(byAdding: .day, value: numberOfDaysInMonth + i - 1, to: firstDayOfMonth)!
                days.append(CalendarDay(id: "next\(i)", day: i, date: date, isCurrentMonth: false))
            }
        }
        
        return days
    }
    
    // 确定日期的背景颜色
    private func backgroundColor(for day: CalendarDay) -> Color {
        // 如果是选中日期，显示蓝色
        if Calendar.current.isDate(day.date, inSameDayAs: selectedDate) && day.isCurrentMonth {
            return Color(hex: "0088FF")
        }
        
        // 如果是今天但未选中，显示浅蓝色（之前是浅红色）
        if Calendar.current.isDateInToday(day.date) && day.isCurrentMonth && !Calendar.current.isDate(day.date, inSameDayAs: selectedDate) {
            return Color(hex: "E0F0FF") // 浅蓝色替换原来的"FFDDDD"浅红色
        }
        
        return Color.clear
    }
    
    // 确定日期的文字颜色
    private func textColor(for day: CalendarDay) -> Color {
        if Calendar.current.isDate(day.date, inSameDayAs: selectedDate) && day.isCurrentMonth {
            return .white
        }
        if !day.isCurrentMonth {
            return Color.tertiaryText
        }
        return Color.primaryText
    }
    
    // 检查日期是否有面试
    private func hasInterview(on date: Date) -> Bool {
        return interviews.contains { interview in
            Calendar.current.isDate(interview.date, inSameDayAs: date)
        }
    }
}

// 日历的日期模型
struct CalendarDay: Identifiable {
    let id: String
    let day: Int
    let date: Date
    let isCurrentMonth: Bool
}

// 无面试视图
struct NoInterviewsView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 32))
                .foregroundColor(Color(hex: "0088FF"))
                .padding(.top, 16)
            
            Text(LocalizedStrings.calendarNoInterview.localized)
                .font(.system(size: 16))
                .foregroundColor(Color.secondaryText)
            
            Text(LocalizedStrings.calendarNoInterviewHint.localized)
                .font(.system(size: 14))
                .foregroundColor(Color.tertiaryText)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
        .padding(.horizontal, 16)
    }
}

// 日历中的面试项目
struct CalendarInterviewItemView: View {
    var interview: Interview
    
    var body: some View {
        HStack(spacing: 16) {
            // 日期
            VStack(spacing: 4) {
                Text(getDayNumber(from: interview.date))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Text(getMonthText(from: interview.date))
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            .frame(width: 40)
            
            // 面试内容
            VStack(alignment: .leading, spacing: 6) {
                Text(interview.companyName + " - " + interview.typeDisplayName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                HStack {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                    
                    Text(getTimeRange(from: interview.date))
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                
                HStack {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                    
                    Text(interview.location)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
            }
            
            Spacer()
            
            // 提醒图标
            Circle()
                .fill(Color(hex: "4CAF50").opacity(0.1))
                .frame(width: 32, height: 32)
                .overlay(
                    Image(systemName: "bell.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Color(hex: "4CAF50"))
                )
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    // 获取日期的天数
    private func getDayNumber(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }
    
    // 获取日期的月份
    private func getMonthText(from date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        
        if actualLanguage == .chinese {
        formatter.dateFormat = "MM月"
        } else {
            formatter.dateFormat = "MMM"
        }
        return formatter.string(from: date)
    }
    
    // 获取时间范围
    private func getTimeRange(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let startTime = formatter.string(from: date)
        
        // 假设面试时长为1小时
        let endDate = Calendar.current.date(byAdding: .hour, value: 1, to: date) ?? date
        let endTime = formatter.string(from: endDate)
        
        return "\(startTime) - \(endTime)"
    }
}

// 选择职位添加面试
struct AddInterviewPickerView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @State private var showingUpgradePrompt = false
    @State private var showingSubscriptionUpgrade = false
    @State private var showingAddInterviewView = false
    @State private var selectedJobId: UUID? = nil
    
    var body: some View {
        VStack {
            List {
                Section(header: Text(LocalizedStrings.calendarSelectJob.localized)) {
                    ForEach(dataManager.jobs, id: \.id) { (job: Job) in
                        Button(action: {
                            // 检查免费版限制
                            if !dataManager.canAddInterview(forJobId: job.id) {
                                showingUpgradePrompt = true
                                return
                            }
                            selectedJobId = job.id
                            showingAddInterviewView = true
                        }) {
                            JobRowView(job: job)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
        }
        .navigationBarBackButtonHidden(true) // 隐藏默认返回按钮
        .navigationBarTitle(LocalizedStrings.calendarAddInterview.localized, displayMode: .inline)
        .navigationBarItems(
            leading: Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                HStack {
                    Image(systemName: "chevron.left")
                    Text(LocalizedStrings.calendarBack.localized)
                }
                .foregroundColor(Color(hex: "007AFF"))
            }
        )
        .sheet(isPresented: $showingAddInterviewView) {
            if let jobId = selectedJobId {
                NavigationView {
                    AddInterviewView(jobId: jobId)
                        .environmentObject(dataManager)
                }
            }
        }
        .sheet(isPresented: $showingSubscriptionUpgrade) {
            NavigationView {
                SubscriptionUpgradeView()
                    .environmentObject(dataManager)
            }
        }
        .overlay(
            showingUpgradePrompt ? 
            UpgradePromptView(
                title: LocalizedStrings.upgradePromptTitle.localized,
                message: LocalizedStrings.upgradePromptMessageInterview.localized,
                onUpgrade: {
                    showingUpgradePrompt = false
                    showingSubscriptionUpgrade = true
                },
                onCancel: {
                    showingUpgradePrompt = false
                }
            ) : nil
        )
    }
}

struct JobRowView: View {
    var job: Job

    var body: some View {
        HStack {
            ZStack {
                Circle()
                    .frame(width: 40, height: 40)

                Text(String(job.companyName.prefix(1)))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(job.companyName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color.primaryText)

                Text(job.position)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            .padding(.leading, 8)
        }
    }
}

struct CalendarView_Previews: PreviewProvider {
    static var previews: some View {
        CalendarView()
            .environmentObject(DataManager())
    }
}

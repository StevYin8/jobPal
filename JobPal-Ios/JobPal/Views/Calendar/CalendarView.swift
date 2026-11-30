import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    @State private var selectedDate = Date()
    @State private var calendarDate = Date()
    @State private var isCalendarMinimized = false
    @State private var selectedInterview: Interview? = nil
    @State private var showingAddInterviewPicker = false
    @State private var selectedPublicEvent: PublicTimelineEvent? = nil
    @State private var dayFilter = true
    @State private var showsMonth = false
    @State private var selectedActionJob: Job?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var monthSize = 58.0
    
    private var currentMonthYearText: String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        formatter.dateFormat = actualLanguage == .chinese ? "yyyy年MM月" : "MMMM yyyy"
        return formatter.string(from: calendarDate)
    }
    
    private var interviewsForSelectedDate: [Interview] {
        dataManager.getActiveInterviews().filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }
    
    private var allInterviews: [Interview] {
        dataManager.getActiveInterviews().sorted { $0.date < $1.date }
    }

    private var datedNextActions: [CalendarActionItem] {
        dataManager.jobs.compactMap { job in
            guard !job.isArchived, let action = job.nextAction, action.dueAt != nil, !action.isCompleted else { return nil }
            return CalendarActionItem(job: job, action: action)
        }.sorted { ($0.action.dueAt ?? .distantFuture) < ($1.action.dueAt ?? .distantFuture) }
    }

    private var nextActionsForSelectedDate: [CalendarActionItem] {
        datedNextActions.filter { Calendar.current.isDate($0.action.dueAt ?? .distantPast, inSameDayAs: selectedDate) }
    }

    private var publicEventsForSelectedDate: [PublicTimelineEvent] {
        dataManager.publicEvents(on: selectedDate)
    }

    private var allPublicEvents: [PublicTimelineEvent] {
        dataManager.getUpcomingPublicTimelineEvents(daysAhead: 90)
    }
    
    var body: some View {
        if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
            publicCalendar
        } else {
            weeklyAgenda
        }
    }

    private var agendaCalendar: Calendar {
        var calendar = Calendar.current
        if LanguageManager.shared.actualLanguage == .chinese { calendar.firstWeekday = 2 }
        return calendar
    }

    private var week: DateInterval? { agendaCalendar.dateInterval(of: .weekOfYear, for: calendarDate) }

    private var agendaMonth: String {
        if LanguageManager.shared.actualLanguage == .chinese {
            return String(agendaCalendar.component(.month, from: calendarDate)) + " 月"
        }
        return calendarDate.formatted(.dateTime.month(.wide))
    }

    private var weekDays: [Date] {
        guard let week else { return [] }
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: week.start) }
    }

    private var weeklyAgenda: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    TrackerChildHeader(title: "review.calendar.title".localized, back: { dismiss() }) {
                        TrackerIconButton(symbol: "plus", title: "jobdetail.add.interview".localized) {
                            showingAddInterviewPicker = true
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(agendaCalendar.component(.year, from: calendarDate))).font(.subheadline.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                        Text(agendaMonth)
                            .font(.system(size: monthSize, weight: .bold)).tracking(-2).foregroundStyle(TrackerLayout.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.top, 8)
                    JobSearchSections(options: [false, true], selection: $showsMonth, title: {
                        ($0 ? "tracker.design.calendar.month" : "tracker.design.calendar.week").localized
                    }, identifierPrefix: "tracker.calendar.mode")
                    VStack(spacing: 5) {
                        HStack {
                            weekArrow(-1)
                            Text(showsMonth ? currentMonthYearText : weekTitle)
                                .font(.caption.weight(.semibold)).foregroundStyle(TrackerLayout.label)
                                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                            weekArrow(1)
                        }
                        if showsMonth {
                            CalendarGridView(calendarDate: $calendarDate, selectedDate: $selectedDate,
                                             isMinimized: $isCalendarMinimized, interviews: allInterviews,
                                             publicEvents: [], nextActionDates: datedNextActions.compactMap { $0.action.dueAt })
                        } else {
                            weekPicker
                        }
                    }
                    .padding(9)
                    .modifier(TrackerPaper())
                    TrackerSectionHeading(title: selectedAgendaTitle) {
                        Button("tracker.design.calendar.today".localized) {
                            calendarDate = Date()
                            selectedDate = calendarDate
                            dayFilter = true
                        }
                        .font(.footnote.weight(.semibold)).frame(minHeight: 44)
                    }
                    .padding(.top, 13)
                    let entries = agendaEntries
                    if entries.isEmpty {
                        Text("review.calendar.empty".localized)
                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                    }
                    ForEach(entries) { entry in
                        switch entry {
                        case .interview(let interview):
                            Button { selectedInterview = interview } label: {
                                agendaRow(date: interview.date, title: interview.typeDisplayName,
                                          subtitle: [interview.companyName, interview.location].filter { !$0.isEmpty }.joined(separator: " · "),
                                          time: interview.startTime, isInterview: true)
                            }
                            .buttonStyle(.plain)
                        case .action(let item, let due):
                            Button { selectedActionJob = item.job } label: {
                                agendaRow(date: due, title: item.action.title, subtitle: item.job.companyName,
                                          time: due.formatted(date: .omitted, time: .shortened), isInterview: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !dayFilter {
                        let unscheduled = dataManager.jobs.filter {
                            !$0.isArchived && $0.nextAction?.isCompleted == false && $0.nextAction?.dueAt == nil
                        }
                        if !unscheduled.isEmpty {
                            TrackerSectionHeading(title: "review.calendar.unscheduled".localized) {}
                                .padding(.top, 15)
                            ForEach(unscheduled) { job in
                                Button { selectedActionJob = job } label: {
                                    TrackerRow(title: job.nextAction?.title ?? "", symbol: "clock", subtitle: job.companyName)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if dayFilter {
                        let next = upcomingEntries
                        if !next.isEmpty {
                            TrackerSectionHeading(title: "tracker.design.calendar.upcoming".localized) {}
                                .padding(.top, 13)
                            VStack(spacing: 0) {
                                ForEach(next) { entry in
                                    switch entry {
                                    case .interview(let interview):
                                        Button { selectedInterview = interview } label: {
                                            TrackerRow(title: interview.typeDisplayName, symbol: "video",
                                                       subtitle: interview.date.formatted(.dateTime.month().day()) + " · " + interview.companyName)
                                        }
                                        .buttonStyle(.plain)
                                    case .action(let item, let due):
                                        Button { selectedActionJob = item.job } label: {
                                            TrackerRow(title: item.action.title, symbol: "clock",
                                                       subtitle: due.formatted(.dateTime.month().day()) + " · " + item.job.companyName)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 11)
                            .modifier(TrackerPaper())
                        }
                    }
                }
                .padding(.horizontal, TrackerLayout.inset)
                .padding(.bottom, 16)
            }
            .background(TrackerLayout.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: selectedDate) { date in
                if showsMonth { dayFilter = true; calendarDate = date }
            }
            .onChange(of: showsMonth) { _ in
                calendarDate = selectedDate
                dayFilter = true
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedActionJob != nil }, set: { if !$0 { selectedActionJob = nil } }
            )) {
                if let selectedActionJob { JobDetailView(job: selectedActionJob) }
            }
        }
        .sheet(item: $selectedInterview) { interview in
            NavigationStack { InterviewDetailView(interview: interview).environmentObject(dataManager) }
        }
        .sheet(isPresented: $showingAddInterviewPicker) {
            NavigationStack { AddInterviewPickerView().environmentObject(dataManager) }
        }
        .refreshOnLanguageChange()
    }

    private var weekPicker: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: typeSize.isAccessibilitySize ? 4 : 7)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(weekDays, id: \.self) { date in
                let selected = dayFilter && Calendar.current.isDate(date, inSameDayAs: selectedDate)
                VStack(spacing: 4) {
                    Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption).foregroundStyle(TrackerLayout.label)
                        .accessibilityHidden(true)
                    Button {
                        selectedDate = date
                        dayFilter = !selected
                    } label: {
                        Text(agendaCalendar.component(.day, from: date).formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.white : TrackerLayout.ink)
                            .background(selected ? TrackerLayout.accent : .clear, in: RoundedRectangle(cornerRadius: 13))
                            .overlay(alignment: .bottom) {
                                if hasAgenda(on: date) {
                                    Circle().fill(selected ? Color.white : TrackerLayout.blue).frame(width: 4, height: 4)
                                        .padding(.bottom, 4)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var selectedAgendaTitle: String {
        guard dayFilter else { return "review.calendar.week".localized }
        let date = selectedDate.formatted(.dateTime.month().day())
        return Calendar.current.isDateInToday(selectedDate) ? "tracker.design.today".localized + "，" + date : date
    }

    private var upcomingEntries: [AgendaEntry] {
        let interviews = allInterviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.map(AgendaEntry.interview)
        let actions = datedNextActions.compactMap { item in item.action.dueAt.map { AgendaEntry.action(item, $0) } }
        let start = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: selectedDate)) ?? selectedDate
        return Array((interviews + actions).filter { $0.date >= max(start, Date()) }.sorted { $0.date < $1.date }.prefix(4))
    }

    private func agendaRow(date: Date, title: String, subtitle: String, time: String, isInterview: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(time).font(.title2.bold()).monospacedDigit().foregroundStyle(TrackerLayout.blue)
                if !dayFilter { Text(date.formatted(.dateTime.month().day())).font(.caption).foregroundStyle(TrackerLayout.label) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.bold()).foregroundStyle(TrackerLayout.ink)
                Text(subtitle).font(.footnote).foregroundStyle(TrackerLayout.label)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TrackerChevron()
        }
        .padding(13)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [TrackerLayout.panel, TrackerLayout.paper],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(TrackerLayout.divider))
        .contentShape(Rectangle())
    }

    private var weekTitle: String {
        guard let first = weekDays.first, let last = weekDays.last else { return currentMonthYearText }
        if Calendar.current.isDate(first, equalTo: last, toGranularity: .month) {
            return first.formatted(.dateTime.month(.abbreviated).day()) + " – " + last.formatted(.dateTime.month(.abbreviated).day())
        }
        return first.formatted(.dateTime.month(.abbreviated).day()) + " – " + last.formatted(.dateTime.month(.abbreviated).day())
    }

    private func weekArrow(_ step: Int) -> some View {
        Button {
            let component: Calendar.Component = showsMonth ? .month : .weekOfYear
            guard let date = Calendar.current.date(byAdding: component, value: step, to: calendarDate) else { return }
            calendarDate = date
            if showsMonth { selectedDate = date }
            else { selectedDate = week?.start ?? date; dayFilter = true }
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(TrackerLayout.blue)
                .frame(width: 44, height: 44)
                .background(TrackerLayout.paper, in: Circle())
                .overlay(Circle().strokeBorder(TrackerLayout.divider))
                .accessibilityLabel((step < 0 ? "review.calendar.previous" : "review.calendar.next").localized)
        }
        .buttonStyle(.plain)
    }

    private func hasAgenda(on date: Date) -> Bool {
        allInterviews.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }
            || datedNextActions.contains { $0.action.dueAt.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false }
    }

    private var agendaEntries: [AgendaEntry] {
        let interviews = allInterviews.map(AgendaEntry.interview)
        let actions = datedNextActions.compactMap { item in item.action.dueAt.map { AgendaEntry.action(item, $0) } }
        return (interviews + actions).filter {
            dayFilter ? Calendar.current.isDate($0.date, inSameDayAs: selectedDate) : (week?.contains($0.date) ?? false)
        }.sorted { $0.date < $1.date }
    }

    private enum AgendaEntry: Identifiable {
        case interview(Interview)
        case action(CalendarActionItem, Date)

        var id: UUID {
            switch self {
            case .interview(let interview): interview.id
            case .action(let item, _): item.action.id
            }
        }

        var date: Date {
            switch self {
            case .interview(let interview): interview.scheduledStart ?? interview.date
            case .action(_, let due): due
            }
        }
    }

    private var publicCalendar: some View {
        ZStack(alignment: .top) {
            Color.background.edgesIgnoringSafeArea(.all)
            
            VStack(spacing: 0) {
                // 顶部导航栏
                HStack {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color.primaryText)
                            .frame(width: 36, height: 36)
                            .background(Color.secondaryBackground)
                            .cornerRadius(18)
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 16) {
                        Button(action: {
                            withAnimation { calendarDate = Calendar.current.date(byAdding: .month, value: -1, to: calendarDate) ?? calendarDate }
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Color.secondaryText)
                        }
                        
                        Text(currentMonthYearText)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .frame(minWidth: 120)
                        
                        Button(action: {
                            withAnimation { calendarDate = Calendar.current.date(byAdding: .month, value: 1, to: calendarDate) ?? calendarDate }
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Color.secondaryText)
                        }
                    }
                    
                    Spacer()
                    Color.clear.frame(width: 36)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 0)
                
                // 日历部分
                VStack(spacing: 0) {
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
                    .padding(.vertical, 6)
                    
                    CalendarGridView(
                        calendarDate: $calendarDate,
                        selectedDate: $selectedDate,
                        isMinimized: $isCalendarMinimized,
                        interviews: dataManager.getActiveInterviews(),
                        publicEvents: dataManager.publicTimelineEvents,
                        nextActionDates: datedNextActions.compactMap { $0.action.dueAt }
                    )
                    .padding(.bottom, 8)
                    .onChange(of: selectedDate) { _ in
                        withAnimation { isCalendarMinimized = false }
                    }
                }
                .background(Color.secondaryBackground)
                .cornerRadius(12)
                .padding(.horizontal, 16)
                .padding(.top, -150)
                .padding(.bottom, 0)
                
                // 面试列表
                VStack(alignment: .leading, spacing: 0) {
                    Text(sectionTitle)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color.primaryText)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 12)
                    
                    ScrollView {
                        VStack(spacing: 12) {
                            eventListContent
                        }
                        .padding(.bottom, 100)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .offset(y: -120)
        }
        .edgesIgnoringSafeArea(.top)
        .overlay(
            Button(action: { showingAddInterviewPicker = true }) {
                AddButtonView()
            }
            .padding(.trailing, 20)
            .padding(.bottom, 40),
            alignment: .bottomTrailing
        )
        .sheet(item: $selectedInterview) { interview in
            NavigationView {
                InterviewDetailView(interview: interview)
                    .environmentObject(dataManager)
            }
        }
        .sheet(item: $selectedPublicEvent) { event in
            NavigationView {
                PublicTimelineEventDetailView(event: event)
                    .environmentObject(dataManager)
            }
        }
        .sheet(isPresented: $showingAddInterviewPicker) {
            NavigationView {
                AddInterviewPickerView()
                    .environmentObject(dataManager)
            }
        }
        .refreshOnLanguageChange()
    }

    private var sectionTitle: String {
        if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
            return isCalendarMinimized ? "考试与报名时间线" : "所选日期的关键节点"
        }
        return isCalendarMinimized ? LocalizedStrings.calendarUpcoming.localized : LocalizedStrings.calendarToday.localized
    }

    @ViewBuilder
    private var eventListContent: some View {
        if TrackerFeatureFlags.publicTrack && dataManager.currentMode == .publicTrack {
            if isCalendarMinimized {
                ForEach(allPublicEvents) { event in
                    Button(action: { selectedPublicEvent = event }) {
                        CalendarPublicEventItemView(event: event)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else if publicEventsForSelectedDate.isEmpty {
                NoPublicEventsView()
                    .padding(.top, 8)
            } else {
                ForEach(publicEventsForSelectedDate) { event in
                    Button(action: { selectedPublicEvent = event }) {
                        CalendarPublicEventItemView(event: event)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        } else {
            if isCalendarMinimized {
                ForEach(datedNextActions) { item in
                    CalendarNextActionItemView(job: item.job, action: item.action).padding(.horizontal, 16)
                }
                ForEach(allInterviews) { interview in
                    Button(action: { selectedInterview = interview }) {
                        CalendarInterviewItemView(interview: interview)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            } else if interviewsForSelectedDate.isEmpty && nextActionsForSelectedDate.isEmpty {
                NoInterviewsView()
                    .padding(.top, 8)
            } else {
                ForEach(nextActionsForSelectedDate) { item in
                    CalendarNextActionItemView(job: item.job, action: item.action).padding(.horizontal, 16)
                }
                ForEach(interviewsForSelectedDate) { interview in
                    Button(action: { selectedInterview = interview }) {
                        CalendarInterviewItemView(interview: interview)
                            .padding(.horizontal, 16)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }
}


// 日历网格视图
struct CalendarGridView: View {
    @Binding var calendarDate: Date
    @Binding var selectedDate: Date
    @Binding var isMinimized: Bool
    let interviews: [Interview]
    let publicEvents: [PublicTimelineEvent]
    let nextActionDates: [Date]
    
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    
    var body: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(generateCalendarDays()) { day in
                VStack(spacing: 2) {
                    Button(action: { if day.isCurrentMonth { selectedDate = day.date } }) {
                        ZStack {
                            Circle()
                                .fill(backgroundColor(for: day))
                                .frame(width: isMinimized ? 28 : 34, height: isMinimized ? 28 : 34)
                            Text(String(day.day))
                                .font(.system(size: isMinimized ? 13 : 15))
                                .foregroundColor(textColor(for: day))
                        }
                    }
                    .disabled(!day.isCurrentMonth)
                    
                    Circle()
                        .fill(indicatorColor(for: day))
                        .frame(width: 4, height: 4)
                }
                .frame(height: isMinimized ? 28 : 40)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, isMinimized ? 0 : 4)
    }
    
    private func generateCalendarDays() -> [CalendarDay] {
        let calendar = Calendar.current
        let dateComponents = calendar.dateComponents([.year, .month], from: calendarDate)
        let firstDayOfMonth = calendar.date(from: dateComponents)!
        let firstWeekday = calendar.component(.weekday, from: firstDayOfMonth)
        let daysInPreviousMonth = calendar.range(of: .day, in: .month, for: calendar.date(byAdding: .month, value: -1, to: firstDayOfMonth)!)!.count
        let numberOfDaysToAddFromPreviousMonth = firstWeekday - 1
        let numberOfDaysInMonth = calendar.range(of: .day, in: .month, for: firstDayOfMonth)!.count
        
        var days = [CalendarDay]()
        
        for i in 0..<numberOfDaysToAddFromPreviousMonth {
            let day = daysInPreviousMonth - numberOfDaysToAddFromPreviousMonth + i + 1
            let date = calendar.date(byAdding: .day, value: -numberOfDaysToAddFromPreviousMonth + i, to: firstDayOfMonth)!
            days.append(CalendarDay(id: "prev\(day)", day: day, date: date, isCurrentMonth: false))
        }
        
        for i in 1...numberOfDaysInMonth {
            let date = calendar.date(byAdding: .day, value: i - 1, to: firstDayOfMonth)!
            days.append(CalendarDay(id: "current\(i)", day: i, date: date, isCurrentMonth: true))
        }
        
        let totalDaysAdded = numberOfDaysToAddFromPreviousMonth + numberOfDaysInMonth
        let numberOfDaysToAddFromNextMonth = 7 - (totalDaysAdded % 7)
        if numberOfDaysToAddFromNextMonth < 7 {
            for i in 1...numberOfDaysToAddFromNextMonth {
                let date = calendar.date(byAdding: .day, value: numberOfDaysInMonth + i - 1, to: firstDayOfMonth)!
                days.append(CalendarDay(id: "next\(i)", day: i, date: date, isCurrentMonth: false))
            }
        }
        return days
    }
    
    private func backgroundColor(for day: CalendarDay) -> Color {
        if Calendar.current.isDate(day.date, inSameDayAs: selectedDate) && day.isCurrentMonth {
            return Color(hex: "0088FF")
        }
        if Calendar.current.isDateInToday(day.date) && day.isCurrentMonth && !Calendar.current.isDate(day.date, inSameDayAs: selectedDate) {
            return Color(hex: "E0F0FF")
        }
        return Color.clear
    }
    
    private func textColor(for day: CalendarDay) -> Color {
        if Calendar.current.isDate(day.date, inSameDayAs: selectedDate) && day.isCurrentMonth { return .white }
        if !day.isCurrentMonth { return Color.tertiaryText }
        return Color.primaryText
    }
    
    private func hasInterview(on date: Date) -> Bool {
        interviews.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    private func hasPublicEvent(on date: Date) -> Bool {
        publicEvents.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    private func indicatorColor(for day: CalendarDay) -> Color {
        guard day.isCurrentMonth else { return .clear }
        if hasPublicEvent(on: day.date) {
            return Color(hex: "B42318")
        }
        if hasInterview(on: day.date) {
            return Color(hex: "0088FF")
        }
        if nextActionDates.contains(where: { Calendar.current.isDate($0, inSameDayAs: day.date) }) {
            return Color(hex: "FF9500")
        }
        return .clear
    }
}

struct CalendarNextActionItemView: View {
    let job: Job
    let action: NextAction

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "checklist")
                .foregroundColor(action.isOverdue ? .red : Color(hex: "FF9500"))
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 5) {
                Text(action.title).font(.system(size: 16, weight: .medium))
                Text("\(job.companyName) · \(job.position)").font(.caption).foregroundColor(.secondary)
                if let dueAt = action.dueAt {
                    Text(dueAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundColor(action.isOverdue ? .red : .secondary)
                }
            }
            Spacer()
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
}

private struct CalendarActionItem: Identifiable {
    let job: Job
    let action: NextAction
    var id: UUID { action.id }
}

struct CalendarDay: Identifiable {
    let id: String
    let day: Int
    let date: Date
    let isCurrentMonth: Bool
}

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

struct NoPublicEventsView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 32))
                .foregroundColor(Color(hex: "B42318"))
                .padding(.top, 16)
            Text("当天没有考试或报名节点")
                .font(.system(size: 16))
                .foregroundColor(Color.secondaryText)
            Text("可以先切到月视图看看接下来一周的节奏。")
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

struct CalendarInterviewItemView: View {
    var interview: Interview
    
    var body: some View {
        HStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(getDayNumber(from: interview.date))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Text(getMonthText(from: interview.date))
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            .frame(width: 40)
            
            VStack(alignment: .leading, spacing: 6) {
                Text(interview.companyName + " - " + interview.typeDisplayName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                HStack {
                    Image(systemName: "clock").font(.system(size: 12)).foregroundColor(Color.secondaryText)
                    Text(getTimeRange(from: interview.date)).font(.system(size: 14)).foregroundColor(Color.secondaryText)
                }
                HStack {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: 12)).foregroundColor(Color.secondaryText)
                    Text(interview.location).font(.system(size: 14)).foregroundColor(Color.secondaryText)
                }
            }
            
            Spacer()
            
            Circle()
                .fill(Color(hex: "4CAF50").opacity(0.1))
                .frame(width: 32, height: 32)
                .overlay(Image(systemName: "bell.fill").font(.system(size: 14)).foregroundColor(Color(hex: "4CAF50")))
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }
    
    private func getDayNumber(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }
    
    private func getMonthText(from date: Date) -> String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        formatter.dateFormat = actualLanguage == .chinese ? "MM月" : "MMM"
        return formatter.string(from: date)
    }
    
    private func getTimeRange(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let startTime = formatter.string(from: date)
        let endDate = Calendar.current.date(byAdding: .hour, value: 1, to: date) ?? date
        return "\(startTime) - \(formatter.string(from: endDate))"
    }
}

struct CalendarPublicEventItemView: View {
    @EnvironmentObject var dataManager: DataManager
    let event: PublicTimelineEvent

    private var opportunity: PublicOpportunity? {
        guard let id = event.opportunityId else { return nil }
        return dataManager.getPublicOpportunity(byId: id)
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(getDayNumber(from: event.date))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Text(getMonthText(from: event.date))
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            .frame(width: 40)

            VStack(alignment: .leading, spacing: 6) {
                Text(event.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.primaryText)
                HStack {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(event.type.tintColor)
                    Text("\(event.type.displayName) · \(getTimeText(from: event.date))")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                if let opportunity {
                    HStack {
                        Image(systemName: "building.2")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                        Text(opportunity.organizationName)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                }
            }

            Spacer()

            Circle()
                .fill(event.type.tintColor.opacity(0.12))
                .frame(width: 32, height: 32)
                .overlay(
                    Image(systemName: "flag.fill")
                        .font(.system(size: 14))
                        .foregroundColor(event.type.tintColor)
                )
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
    }

    private func getDayNumber(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func getMonthText(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM月"
        return formatter.string(from: date)
    }

    private func getTimeText(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

struct PublicTimelineEventDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let event: PublicTimelineEvent

    private var opportunity: PublicOpportunity? {
        guard let id = event.opportunityId else { return nil }
        return dataManager.getPublicOpportunity(byId: id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(event.title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("\(event.type.displayName) · \(formattedDate(event.date))")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    if let note = event.note {
                        Text(note)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                }
                .padding(18)
                .background(Color.secondaryBackground)
                .cornerRadius(18)

                if let opportunity {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("关联岗位")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        Text(opportunity.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        Text("\(opportunity.organizationName) · \(opportunity.city)")
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(18)
                    .background(Color.secondaryBackground)
                    .cornerRadius(18)
                }
            }
            .padding(16)
        }
        .background(Color.background)
        .navigationTitle("节点详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("关闭") {
                    dismiss()
                }
            }
        }
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: date)
    }
}

struct AddInterviewPickerView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.presentationMode) var presentationMode
    @State private var showingAddInterviewView = false
    @State private var selectedJobId: UUID? = nil
    
    var body: some View {
        List {
            Section(header: Text(LocalizedStrings.calendarSelectJob.localized)) {
                ForEach(dataManager.jobs.filter { !$0.isArchived }, id: \.id) { job in
                    Button(action: {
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
        .navigationBarTitle(LocalizedStrings.calendarAddInterview.localized, displayMode: .inline)
        .navigationBarItems(leading: Button(action: { presentationMode.wrappedValue.dismiss() }) {
            HStack {
                Image(systemName: "chevron.left")
                Text(LocalizedStrings.calendarBack.localized)
            }.foregroundColor(Color(hex: "007AFF"))
        })
        .sheet(isPresented: $showingAddInterviewView) {
            if let jobId = selectedJobId {
                NavigationView { AddInterviewView(jobId: jobId).environmentObject(dataManager) }
            }
        }
    }
}

struct JobRowView: View {
    var job: Job
    var body: some View {
        HStack {
            ZStack {
                Circle().frame(width: 40, height: 40)
                Text(String(job.companyName.prefix(1))).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(job.companyName).font(.system(size: 16, weight: .semibold)).foregroundColor(Color.primaryText)
                Text(job.position).font(.system(size: 14)).foregroundColor(Color.secondaryText)
            }
            .padding(.leading, 8)
        }
    }
}

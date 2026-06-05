import SwiftUI

struct PublicTrackDashboardView: View {
    @EnvironmentObject var dataManager: DataManager

    @State private var searchText = ""
    @State private var selectedCategory: PublicOpportunityCategory? = nil
    @State private var selectedOpportunityId: UUID? = nil
    @State private var showingOpportunityDetail = false
    @State private var showingAddOpportunityView = false
    @State private var showingCalendarView = false

    private var filteredOpportunities: [PublicOpportunity] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return dataManager.activePublicOpportunities.filter { opportunity in
            let categoryMatches = selectedCategory == nil || opportunity.category == selectedCategory
            guard categoryMatches else { return false }

            guard !keyword.isEmpty else { return true }
            return opportunity.title.lowercased().contains(keyword) ||
                opportunity.organizationName.lowercased().contains(keyword) ||
                opportunity.city.lowercased().contains(keyword) ||
                opportunity.region.lowercased().contains(keyword) ||
                opportunity.majorRequirement.lowercased().contains(keyword) ||
                opportunity.educationRequirement.lowercased().contains(keyword) ||
                (opportunity.notes?.lowercased().contains(keyword) ?? false)
        }
    }

    private var upcomingEvents: [PublicTimelineEvent] {
        Array(dataManager.getUpcomingPublicTimelineEvents(daysAhead: 7).prefix(5))
    }

    private var hasUpcomingEvents: Bool {
        !upcomingEvents.isEmpty
    }

    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    modeToggleButton
                    SearchBarView(text: $searchText, placeholder: "搜索岗位、单位、地区、专业")
                    calendarButton
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .padding(.top, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterTagView(title: "全部", isActive: selectedCategory == nil) {
                            selectedCategory = nil
                        }

                        ForEach(PublicOpportunityCategory.allCases) { category in
                            FilterTagView(title: category.displayName, isActive: selectedCategory == category) {
                                selectedCategory = category
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }

                if dataManager.activePublicOpportunities.isEmpty {
                    PublicTrackEmptyDashboardView(
                        showingAddOpportunityView: $showingAddOpportunityView,
                        hasArchivedRecords: !dataManager.getArchivedPublicOpportunities().isEmpty
                    )
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: dataManager.activePublicOpportunities.isEmpty)
                } else if filteredOpportunities.isEmpty {
                    PublicTrackNoResultsView(searchText: searchText, selectedCategory: selectedCategory)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: filteredOpportunities.isEmpty)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            if hasUpcomingEvents {
                                PublicTrackUpcomingEventsBanner(events: upcomingEvents)
                            }

                            ForEach(filteredOpportunities) { opportunity in
                                PublicTrackRecordCard(
                                    opportunity: opportunity,
                                    onSelectDetail: { selected in
                                        selectedOpportunityId = selected.id
                                        showingOpportunityDetail = true
                                    }
                                )
                                .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 100)
                        .animation(.easeInOut(duration: 0.2), value: filteredOpportunities.count)
                    }
                }
            }
        }
        .background(
            NavigationLink(
                destination: Group {
                    if let opportunityId = selectedOpportunityId,
                       let opportunity = dataManager.getPublicOpportunity(byId: opportunityId) {
                        PublicOpportunityDetailView(opportunity: opportunity)
                            .environmentObject(dataManager)
                    }
                },
                isActive: $showingOpportunityDetail
            ) {
                EmptyView()
            }
            .hidden()
        )
        .overlay(
            Button(action: {
                showingAddOpportunityView = true
            }) {
                PublicTrackAddButtonView()
            }
            .padding(.trailing, 20)
            .padding(.bottom, 120),
            alignment: .bottomTrailing
        )
        .sheet(isPresented: $showingAddOpportunityView) {
            NavigationView {
                AddPublicOpportunityView()
                    .environmentObject(dataManager)
            }
        }
        .fullScreenCover(isPresented: $showingCalendarView) {
            CalendarView()
                .environmentObject(dataManager)
        }
        .navigationBarHidden(true)
    }

    private var modeToggleButton: some View {
        ModeSwitchButtonView()
            .environmentObject(dataManager)
    }

    private var calendarButton: some View {
        Button(action: {
            showingCalendarView = true
        }) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "calendar")
                    .font(.system(size: 20))
                    .foregroundColor(Color.primaryText)

                if hasUpcomingEvents {
                    Circle()
                        .fill(Color(hex: "B42318"))
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -2)
                }
            }
            .frame(width: 40, height: 40)
            .background(Color.divider)
            .cornerRadius(10)
        }
    }
}

private struct PublicTrackUpcomingEventsBanner: View {
    let events: [PublicTimelineEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("近 7 天关键节点")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("把报名、截止、笔试这些最近节点先捞出来")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
                Spacer()
            }

            ForEach(events) { event in
                HStack(alignment: .top, spacing: 12) {
                    Circle()
                        .fill(event.type.tintColor.opacity(0.14))
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: eventIconName(event.type))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(event.type.tintColor)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        Text("\(event.type.displayName) · \(formattedDate(event.date))")
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                        if let note = event.note, !note.isEmpty {
                            Text(note)
                                .font(.system(size: 12))
                                .foregroundColor(Color.secondaryText)
                        }
                    }

                    Spacer()
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private func eventIconName(_ type: PublicTimelineEventType) -> String {
        switch type {
        case .registrationOpen:
            return "play.fill"
        case .registrationDeadline:
            return "calendar.badge.exclamationmark"
        case .qualificationReview:
            return "doc.text.magnifyingglass"
        case .paymentDeadline:
            return "creditcard.fill"
        case .admissionTicket:
            return "printer.fill"
        case .writtenExam:
            return "pencil.line"
        case .interview:
            return "person.2.fill"
        case .medicalReview:
            return "cross.case.fill"
        }
    }
}

private struct PublicTrackRecordCard: View {
    @EnvironmentObject var dataManager: DataManager

    var opportunity: PublicOpportunity
    var onSelectDetail: ((PublicOpportunity) -> Void)?

    @State private var offset: CGFloat = 0
    @State private var showingActionButtons = false
    @State private var showingActionSheet = false
    @State private var showingEditView = false
    @State private var showingArchiveConfirmation = false

    private let buttonWidth: CGFloat = 80
    private let totalButtonsWidth: CGFloat = 320

    private var timelinePoints: [PublicRecordTimelinePoint] {
        var points: [PublicRecordTimelinePoint] = []

        if let applyStartDate = opportunity.applyStartDate {
            points.append(
                PublicRecordTimelinePoint(
                    title: "报名开始",
                    date: applyStartDate,
                    color: Color(hex: "34C759")
                )
            )
        }

        if let applyEndDate = opportunity.applyEndDate {
            points.append(
                PublicRecordTimelinePoint(
                    title: "报名截止",
                    date: applyEndDate,
                    color: Color(hex: "FF3B30")
                )
            )
        }

        if let writtenExamDate = opportunity.writtenExamDate {
            points.append(
                PublicRecordTimelinePoint(
                    title: "笔试",
                    date: writtenExamDate,
                    color: Color(hex: "0A84FF")
                )
            )
        }

        return points.sorted { $0.date < $1.date }
    }

    var body: some View {
        ZStack {
            actionButtonsBackgroundView
            mainContentView
        }
        .cornerRadius(12)
        .clipped()
        .confirmationDialog("选择操作", isPresented: $showingActionSheet, titleVisibility: .visible) {
            Button(opportunity.isPinned ? "取消置顶" : "置顶") {
                togglePin()
            }
            Button("编辑岗位") {
                showingEditView = true
            }
            Button("归档岗位") {
                showingArchiveConfirmation = true
            }
            Button("删除岗位", role: .destructive) {
                deleteOpportunity()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("\(opportunity.organizationName) - \(opportunity.title)")
        }
        .alert("确认归档该岗位？", isPresented: $showingArchiveConfirmation) {
            Button("取消", role: .cancel) { }
            Button("归档", role: .destructive) {
                archiveOpportunity()
            }
        } message: {
            Text("归档后首页将不再展示这条记录，但你后续仍可以在归档页中查看。")
        }
        .background(
            NavigationLink(
                destination: AddPublicOpportunityView(opportunity: opportunity)
                    .environmentObject(dataManager),
                isActive: $showingEditView
            ) {
                EmptyView()
            }
            .hidden()
        )
    }

    private func resetPosition() {
        withAnimation(.easeOut(duration: 0.25)) {
            offset = 0
            showingActionButtons = false
        }
    }

    private func togglePin() {
        dataManager.togglePinnedOpportunity(opportunity.id)
    }

    private func archiveOpportunity() {
        dataManager.archivePublicOpportunity(opportunity.id)
        withAnimation {
            resetPosition()
        }
    }

    private func deleteOpportunity() {
        dataManager.deletePublicOpportunity(opportunity.id)
        withAnimation {
            resetPosition()
        }
    }

    private var actionButtonsBackgroundView: some View {
        HStack(spacing: 0) {
            Spacer()
            archiveButton
            pinButton
            editButton
            deleteButton
        }
    }

    private var archiveButton: some View {
        Button(action: {
            showingArchiveConfirmation = true
        }) {
            VStack(spacing: 4) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                Text("归档")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color(hex: "8E8E93"))
    }

    private var pinButton: some View {
        Button(action: {
            togglePin()
            withAnimation {
                resetPosition()
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: opportunity.isPinned ? "pin.slash.fill" : "pin.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                Text(opportunity.isPinned ? "取消置顶" : "置顶")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.orange)
    }

    private var editButton: some View {
        Button(action: {
            showingEditView = true
            withAnimation {
                resetPosition()
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                Text("编辑")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.blue)
    }

    private var deleteButton: some View {
        Button(action: {
            deleteOpportunity()
        }) {
            VStack(spacing: 4) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                Text("删除")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
            }
        }
        .frame(width: buttonWidth)
        .frame(maxHeight: .infinity)
        .background(Color.red)
    }

    private var mainContentView: some View {
        cardContentView
            .contentShape(Rectangle())
            .offset(x: offset)
            .simultaneousGesture(swipeGesture)
            .onTapGesture {
                if showingActionButtons {
                    withAnimation {
                        resetPosition()
                    }
                } else {
                    onSelectDetail?(opportunity)
                }
            }
    }

    private var cardContentView: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerView
            timelineView
            footerView
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }

    private var headerView: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if opportunity.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.orange)
                    }

                    Text(opportunity.organizationName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                }

                Text(opportunity.title)
                    .font(.system(size: 16))
                    .foregroundColor(Color.secondaryText)

                Text(locationLine)
                    .font(.system(size: 13))
                    .foregroundColor(Color.tertiaryText)
            }

            Spacer()

            Button(action: {
                showingActionSheet = true
            }) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20))
                    .foregroundColor(.gray)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    private var timelineView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("关键节点")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.primaryText)

            if timelinePoints.isEmpty {
                Text("还没补充时间节点，建议至少记录报名时间和笔试时间。")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(timelinePoints.enumerated()), id: \.offset) { index, point in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(point.color)
                                    .frame(width: 8, height: 8)
                                Text(point.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color.primaryText)
                            }
                            Text(shortDate(point.date))
                                .font(.system(size: 13))
                                .foregroundColor(Color.secondaryText)
                        }

                        if index < timelinePoints.count - 1 {
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    private var footerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PublicTrackTag(text: opportunity.category.displayName, color: opportunity.category.tintColor)
                PublicTrackTag(text: opportunity.educationRequirement, color: Color(hex: "0A84FF"))
                if let headcount = opportunity.headcount {
                    PublicTrackTag(text: "招 \(headcount) 人", color: Color(hex: "34C759"))
                }
            }

            Text(opportunity.majorRequirement)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineLimit(2)

            if let notes = opportunity.notes, !notes.isEmpty {
                Text(notes)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(2)
            }
        }
    }

    private var locationLine: String {
        let region = opportunity.region.trimmingCharacters(in: .whitespacesAndNewlines)
        let city = opportunity.city.trimmingCharacters(in: .whitespacesAndNewlines)

        if !region.isEmpty && !city.isEmpty && region != city {
            return "\(region) · \(city)"
        }
        return city.isEmpty ? region : city
    }

    private func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onChanged { value in
                let horizontalAmount = abs(value.translation.width)
                let verticalAmount = abs(value.translation.height)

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
}

private struct PublicTrackTag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(color)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(color.opacity(0.12))
            .cornerRadius(999)
    }
}

private struct PublicRecordTimelinePoint {
    let title: String
    let date: Date
    let color: Color
}

private struct PublicTrackEmptyDashboardView: View {
    @Binding var showingAddOpportunityView: Bool
    let hasArchivedRecords: Bool

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color(hex: "B42318").opacity(0.08))
                    .frame(width: 96, height: 96)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 42, weight: .medium))
                    .foregroundColor(Color(hex: "B42318"))
            }

            VStack(spacing: 8) {
                Text(hasArchivedRecords ? "当前没有在跟进的岗位" : "还没有考公岗位记录")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Color.primaryText)

                Text(hasArchivedRecords ? "新增一条岗位，继续按报名和笔试节点跟进。" : "先新增一条岗位记录。")
                    .font(.system(size: 15))
                    .foregroundColor(Color.secondaryText)
                    .multilineTextAlignment(.center)
            }

            Button(action: {
                showingAddOpportunityView = true
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                    Text("新增考公岗位")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Color(hex: "B42318"))
                .cornerRadius(999)
                .shadow(color: Color(hex: "B42318").opacity(0.25), radius: 10, x: 0, y: 6)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PublicTrackNoResultsView: View {
    let searchText: String
    let selectedCategory: PublicOpportunityCategory?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(Color.gray.opacity(0.6))
                .padding(.bottom, 8)

            Text("没有找到匹配的岗位记录")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)

            Text(message)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var message: String {
        if !searchText.isEmpty {
            return "你当前的关键词下还没有记录。可以换个关键词，或者先新增一条岗位记录。"
        } else if let selectedCategory {
            return "当前没有 \(selectedCategory.displayName) 分类的岗位记录。"
        } else {
            return "当前没有可展示的岗位记录。"
        }
    }
}

private struct PublicTrackAddButtonView: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(hex: "B42318"))
                .frame(width: 50, height: 50)
                .shadow(color: Color(hex: "B42318").opacity(0.35), radius: 4, x: 0, y: 4)

            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

struct AddPublicOpportunityView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    let opportunity: PublicOpportunity?

    @State private var title = ""
    @State private var organizationName = ""
    @State private var region = ""
    @State private var city = ""
    @State private var educationRequirement = ""
    @State private var majorRequirement = ""
    @State private var headcount = ""
    @State private var notes = ""
    @State private var selectedCategory: PublicOpportunityCategory = .civilServant
    @State private var applyStartDate = Date()
    @State private var applyEndDate = Date().addingTimeInterval(86400 * 7)
    @State private var writtenExamDate = Date().addingTimeInterval(86400 * 21)
    @State private var includeApplyStartDate = false
    @State private var includeApplyEndDate = true
    @State private var includeWrittenExamDate = true

    init(opportunity: PublicOpportunity? = nil) {
        self.opportunity = opportunity
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                introCard
                sectionCard(title: "岗位信息") {
                    labeledField(label: "岗位名称", text: $title, placeholder: "例如：一级主任科员及以下")
                    labeledField(label: "单位名称", text: $organizationName, placeholder: "例如：南京市审计局")
                    pickerRow(label: "岗位类型", value: selectedCategory.displayName) {
                        Picker("", selection: $selectedCategory) {
                            ForEach(PublicOpportunityCategory.allCases) { category in
                                Text(category.displayName).tag(category)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    labeledField(label: "省份/地区", text: $region, placeholder: "例如：江苏省")
                    labeledField(label: "城市", text: $city, placeholder: "例如：南京")
                    labeledField(label: "学历要求", text: $educationRequirement, placeholder: "例如：本科及以上")
                    labeledField(label: "专业要求", text: $majorRequirement, placeholder: "例如：审计学、会计学、财政学")
                    labeledField(label: "招录人数", text: $headcount, placeholder: "例如：2")
                }

                sectionCard(title: "时间节点") {
                    toggleRow(title: "记录报名开始", isOn: $includeApplyStartDate)
                    if includeApplyStartDate {
                        dateRow(title: "报名开始", date: $applyStartDate)
                    }

                    toggleRow(title: "记录报名截止", isOn: $includeApplyEndDate)
                    if includeApplyEndDate {
                        dateRow(title: "报名截止", date: $applyEndDate)
                    }

                    toggleRow(title: "记录笔试时间", isOn: $includeWrittenExamDate)
                    if includeWrittenExamDate {
                        dateRow(title: "笔试时间", date: $writtenExamDate)
                    }
                }

                sectionCard(title: "备注") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("写点你自己的判断")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.primaryText)
                        TextField("例如：专业匹配，报名后要重点跟进", text: $notes, axis: .vertical)
                            .font(.system(size: 15))
                            .padding(14)
                            .background(Color.cardBackground)
                            .cornerRadius(14)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Color.background)
        .navigationTitle(opportunity == nil ? "新增考公岗位" : "编辑考公岗位")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("取消") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("保存") {
                    save()
                }
                .disabled(
                    title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                    organizationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .onAppear {
            loadOpportunityIfNeeded()
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(opportunity == nil ? "新建岗位记录" : "编辑岗位记录")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Color.primaryText)
                Spacer()
                Text(selectedCategory.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(selectedCategory.tintColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(selectedCategory.tintColor.opacity(0.12))
                    .cornerRadius(999)
            }

            Text("把岗位和时间节点记下来，首页就会按考公节奏帮你管理。")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color.secondaryBackground,
                    Color(hex: "B42318").opacity(0.03)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color(hex: "B42318").opacity(0.08), lineWidth: 1)
        )
    }

    private func sectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            content()
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.black.opacity(0.03), lineWidth: 1)
        )
    }

    private func labeledField(label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.primaryText)
            TextField(placeholder, text: text)
                .font(.system(size: 15))
                .padding(14)
                .background(Color.cardBackground)
                .cornerRadius(14)
        }
    }

    private func pickerRow<Content: View>(label: String, value: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.primaryText)
            HStack {
                Text(value)
                    .font(.system(size: 15))
                    .foregroundColor(Color.secondaryText)
                Spacer()
                content()
            }
            .padding(14)
            .background(Color.cardBackground)
            .cornerRadius(14)
        }
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color.primaryText)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
        }
        .padding(14)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }

    private func dateRow(title: String, date: Binding<Date>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color.primaryText)
            Spacer()
            DatePicker("", selection: date, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
        }
        .padding(14)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }

    private func loadOpportunityIfNeeded() {
        guard let opportunity else { return }
        title = opportunity.title
        organizationName = opportunity.organizationName
        region = opportunity.region
        city = opportunity.city
        educationRequirement = opportunity.educationRequirement == "待补充" ? "" : opportunity.educationRequirement
        majorRequirement = opportunity.majorRequirement == "待补充" ? "" : opportunity.majorRequirement
        headcount = opportunity.headcount.map(String.init) ?? ""
        notes = opportunity.notes ?? ""
        selectedCategory = opportunity.category

        if let start = opportunity.applyStartDate {
            includeApplyStartDate = true
            applyStartDate = start
        }
        if let end = opportunity.applyEndDate {
            includeApplyEndDate = true
            applyEndDate = end
        } else {
            includeApplyEndDate = false
        }
        if let examDate = opportunity.writtenExamDate {
            includeWrittenExamDate = true
            writtenExamDate = examDate
        } else {
            includeWrittenExamDate = false
        }
    }

    private func save() {
        let normalizedRegion = region.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedCity = city.trimmingCharacters(in: .whitespacesAndNewlines)

        let record = PublicOpportunity(
            id: opportunity?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            organizationName: organizationName.trimmingCharacters(in: .whitespacesAndNewlines),
            category: selectedCategory,
            region: normalizedRegion.isEmpty ? normalizedCity : normalizedRegion,
            city: normalizedCity,
            headcount: Int(headcount),
            educationRequirement: educationRequirement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "待补充" : educationRequirement.trimmingCharacters(in: .whitespacesAndNewlines),
            majorRequirement: majorRequirement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "待补充" : majorRequirement.trimmingCharacters(in: .whitespacesAndNewlines),
            graduateRequirement: opportunity?.graduateRequirement,
            householdRequirement: opportunity?.householdRequirement,
            politicalStatusRequirement: opportunity?.politicalStatusRequirement,
            source: opportunity?.source ?? "manual",
            sourceURL: opportunity?.sourceURL,
            applyURL: opportunity?.applyURL,
            announcementURL: opportunity?.announcementURL,
            applyStartDate: includeApplyStartDate ? applyStartDate : nil,
            applyEndDate: includeApplyEndDate ? applyEndDate : nil,
            writtenExamDate: includeWrittenExamDate ? writtenExamDate : nil,
            summary: opportunity?.summary,
            isActive: opportunity?.isActive ?? true,
            tags: opportunity?.tags ?? [],
            relatedExamIds: opportunity?.relatedExamIds ?? [],
            isArchived: opportunity?.isArchived ?? false,
            isPinned: opportunity?.isPinned ?? false,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        if opportunity == nil {
            dataManager.addPublicOpportunity(record)
        } else {
            dataManager.updatePublicOpportunity(record)
        }

        dismiss()
    }
}

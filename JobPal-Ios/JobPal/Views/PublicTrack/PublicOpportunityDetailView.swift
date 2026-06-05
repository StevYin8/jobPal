import SwiftUI

struct PublicOpportunityDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    let opportunity: PublicOpportunity
    @State private var showingEditView = false
    @State private var showingArchiveConfirmation = false

    private var latestOpportunity: PublicOpportunity {
        dataManager.getPublicOpportunity(byId: opportunity.id) ?? opportunity
    }

    private var timelineEvents: [PublicTimelineEvent] {
        dataManager.getTimelineEvents(for: latestOpportunity.id)
    }

    private var relatedExam: PublicExam? {
        latestOpportunity.relatedExamIds.first.flatMap { dataManager.getPublicExam(byId: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard
                requirementCard
                timelineCard
                actionCard
                if let summary = opportunity.summary {
                    infoCard(title: "岗位概览") {
                        Text(summary)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .background(Color.background)
        .navigationTitle("岗位详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("关闭") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("编辑") {
                    showingEditView = true
                }
            }
        }
        .background(
            NavigationLink(
                destination: AddPublicOpportunityView(opportunity: latestOpportunity)
                    .environmentObject(dataManager),
                isActive: $showingEditView
            ) {
                EmptyView()
            }
            .hidden()
        )
        .alert("确认归档该岗位？", isPresented: $showingArchiveConfirmation) {
            Button("取消", role: .cancel) { }
            Button("归档", role: .destructive) {
                dataManager.archivePublicOpportunity(latestOpportunity.id)
                dismiss()
            }
        } message: {
            Text("归档后首页将不再展示这条记录。")
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(latestOpportunity.title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("\(latestOpportunity.organizationName) · \(latestOpportunity.city)")
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                }
                Spacer()
                Text(latestOpportunity.category.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(latestOpportunity.category.tintColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(latestOpportunity.category.tintColor.opacity(0.14))
                    .cornerRadius(999)
            }

            HStack(spacing: 10) {
                DetailMetric(title: "招录人数", value: latestOpportunity.headcount.map { "\($0) 人" } ?? "待公布")
                DetailMetric(title: "学历", value: latestOpportunity.educationRequirement)
                DetailMetric(title: "专业", value: latestOpportunity.majorRequirement)
            }

            if let applyEndDate = latestOpportunity.applyEndDate {
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .foregroundColor(Color(hex: "FF3B30"))
                    Text("报名截止：\(formattedDate(applyEndDate))")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                }
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private var requirementCard: some View {
        infoCard(title: "资格条件") {
            VStack(alignment: .leading, spacing: 10) {
                RequirementLine(label: "学历要求", value: latestOpportunity.educationRequirement)
                RequirementLine(label: "专业要求", value: latestOpportunity.majorRequirement)
                RequirementLine(label: "应届限制", value: latestOpportunity.graduateRequirement ?? "未说明")
                RequirementLine(label: "户籍要求", value: latestOpportunity.householdRequirement ?? "未说明")
                RequirementLine(label: "政治面貌", value: latestOpportunity.politicalStatusRequirement ?? "未说明")
            }
        }
    }

    private var timelineCard: some View {
        infoCard(title: "关键时间线") {
            if timelineEvents.isEmpty {
                Text("当前没有同步到时间节点，后续可通过公告解析或数据源接入补齐。")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            } else {
                VStack(spacing: 10) {
                    ForEach(timelineEvents) { event in
                        HStack(alignment: .top, spacing: 12) {
                            Circle()
                                .fill(event.type.tintColor.opacity(0.16))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Image(systemName: eventIconName(event.type))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(event.type.tintColor)
                                )

                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.type.displayName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color.primaryText)
                                Text("\(formattedDate(event.date))")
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
            }
        }
    }

    private var actionCard: some View {
        infoCard(title: "我的操作") {
            VStack(spacing: 10) {
                Button(action: {
                    dataManager.togglePinnedOpportunity(latestOpportunity.id)
                }) {
                    ActionButtonLabel(
                        icon: latestOpportunity.isPinned ? "pin.slash.fill" : "pin.fill",
                        title: latestOpportunity.isPinned ? "取消首页置顶" : "加入首页置顶"
                    )
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: {
                    showingEditView = true
                }) {
                    ActionButtonLabel(icon: "pencil", title: "编辑岗位记录")
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: {
                    showingArchiveConfirmation = true
                }) {
                    ActionButtonLabel(icon: "archivebox", title: "归档该岗位")
                }
                .buttonStyle(PlainButtonStyle())

                if let exam = relatedExam {
                    Button(action: {
                        dataManager.togglePublicExamFollow(exam)
                    }) {
                        ActionButtonLabel(
                            icon: dataManager.isFollowing(examId: exam.id) ? "calendar.badge.minus" : "calendar.badge.plus",
                            title: dataManager.isFollowing(examId: exam.id) ? "取消关注考试" : "关注考试时间"
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                if let notes = latestOpportunity.notes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("我的备注")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                        Text(notes)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .background(Color.cardBackground)
                    .cornerRadius(14)
                }
            }
        }
    }

    private func infoCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            content()
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private func eventIconName(_ type: PublicTimelineEventType) -> String {
        switch type {
        case .registrationOpen:
            return "play.fill"
        case .registrationDeadline:
            return "exclamationmark"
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

private struct DetailMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.tertiaryText)
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color.primaryText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }
}

private struct RequirementLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color.primaryText)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }
}

private struct ActionButtonLabel: View {
    let icon: String
    let title: String

    var body: some View {
        HStack {
            Image(systemName: icon)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(Color.primaryText)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }
}

struct PublicExamDetailView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss

    let exam: PublicExam

    private var relatedEvents: [PublicTimelineEvent] {
        dataManager.publicTimelineEvents
            .filter { $0.examId == exam.id }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(exam.name)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("\(exam.region) · \(exam.organizer)")
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                    Text(exam.description)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                }
                .padding(18)
                .background(Color.secondaryBackground)
                .cornerRadius(18)

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("考试时间线")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        Spacer()
                        Button(action: {
                            dataManager.togglePublicExamFollow(exam)
                        }) {
                            Text(dataManager.isFollowing(examId: exam.id) ? "取消关注" : "关注考试")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color(hex: "B42318"))
                                .cornerRadius(999)
                        }
                    }

                    ForEach(relatedEvents) { event in
                        HStack(alignment: .top, spacing: 12) {
                            Circle()
                                .fill(event.type.tintColor.opacity(0.16))
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Image(systemName: "clock.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(event.type.tintColor)
                                )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(event.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Color.primaryText)
                                Text(formattedDate(event.date))
                                    .font(.system(size: 13))
                                    .foregroundColor(Color.secondaryText)
                            }
                            Spacer()
                        }
                    }
                }
                .padding(18)
                .background(Color.secondaryBackground)
                .cornerRadius(18)
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .background(Color.background)
        .navigationTitle("考试详情")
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

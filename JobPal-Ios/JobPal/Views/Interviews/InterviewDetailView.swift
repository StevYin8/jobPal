import SwiftUI
import EventKit
import EventKitUI

/// 面试始终从本地数据源读取最新值，保存后留在当前页即可看到结果。
struct InterviewDetailView: View {
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize = 53.0
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    private let interviewID: UUID
    @State private var showingEdit = false
    @State private var showingFeedback = false
    @State private var showingResultConfirmation = false
    @State private var showingStatusChoices = false
    @State private var isRescheduling = false
    @State private var showingCalendarDuplicate = false
    @State private var showingDeleteConfirmation = false
    @State private var feedback = ""
    @State private var questions = ""
    @State private var nextPreparation = ""
    @State private var discardingFeedback = false
    @State private var calendarDraft: InterviewCalendarDraft?
    @State private var calendarMessage: String?
    @State private var isPreparingCalendar = false
    @State private var calendarDenied = false
    @State private var eventStore = EKEventStore()

    init(interview: Interview) { interviewID = interview.id }

    private var interview: Interview? { dataManager.getInterview(byId: interviewID) }
    private var canEdit: Bool {
        guard let interview, let job = dataManager.getJob(byId: interview.jobId) else { return false }
        return !job.isArchived
    }

    private var content: some View {
        Group {
            if let interview {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        scheduleSection(interview)
                        if canEdit {
                            VStack(spacing: 0) {
                                sectionTitle("jojo.interview.record".localized)
                                actionRow("jojo.interview.edit", symbol: "square.and.pencil", identifier: "tracker.interview.edit") {
                                    isRescheduling = false
                                    showingEdit = true
                                }
                                actionRow("jojo.interview.reflection.write", symbol: "note.text", identifier: "tracker.interview.feedback") {
                                    feedback = interview.feedback ?? ""
                                    questions = interview.reflectionQuestions ?? ""
                                    nextPreparation = interview.reflectionPreparation ?? ""
                                    showingFeedback = true
                                }
                                actionRow("jojo.interview.change.status", symbol: "checklist", identifier: "tracker.interview.status") {
                                    showingStatusChoices = true
                                }
                            }
                        }
                        if !interview.notes.isEmpty {
                            VStack(spacing: 0) {
                                sectionTitle("jojo.interview.preparation".localized)
                                entryText(interview.notes)
                            }
                        }
                        reflectionSummary(interview)
                        VStack(spacing: 0) {
                            sectionTitle("jojo.interview.result".localized)
                            Text(interview.result.displayName)
                                .accessibilityIdentifier("tracker.interview.result.value")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 10)
                            if canEdit {
                                actionRow("jojo.interview.record.result", symbol: "flag", identifier: "tracker.interview.result") {
                                    showingResultConfirmation = true
                                }
                            }
                        }
                        if canEdit {
                            Button("jojo.interview.delete".localized, role: .destructive) { showingDeleteConfirmation = true }
                                .font(.subheadline)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("tracker.interview.delete")
                        }
                    }
                    .padding(.horizontal, TrackerLayout.inset)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 20) {
                    Text("jojo.interview.removed".localized).font(.headline)
                    Button("common.close".localized) { dismiss() }
                }
            }
        }
        .background(TrackerLayout.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: "interview.detail.title".localized, back: { dismiss() }) {}
                .padding(.horizontal, TrackerLayout.inset)
                .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingEdit) {
            if let interview { NavigationView { AddInterviewView(jobId: interview.jobId, editingInterview: interview, rescheduling: isRescheduling).environmentObject(dataManager) } }
        }
        .sheet(isPresented: $showingFeedback) {
            reflectionSheet
        }
    }

    private var statusDialogs: some View {
        content
        .confirmationDialog("jojo.interview.change.status".localized, isPresented: $showingStatusChoices, titleVisibility: .visible) {
            ForEach([InterviewStatus.scheduled, .rescheduled, .completed, .canceled], id: \.rawValue) { status in
                Button(status.displayName) {
                    if status == .rescheduled {
                        isRescheduling = true
                        showingEdit = true
                    } else {
                        dataManager.setInterviewStatus(status, for: interviewID)
                    }
                }
            }
            Button("common.cancel".localized, role: .cancel) { }
        }
        .confirmationDialog("jojo.interview.calendar.duplicate".localized, isPresented: $showingCalendarDuplicate, titleVisibility: .visible) {
            Button("jojo.interview.calendar.add.again".localized) {
                if let interview { prepareCalendar(interview) }
            }
            Button("common.cancel".localized, role: .cancel) { }
        } message: { Text("jojo.interview.calendar.duplicate.message".localized) }
        .confirmationDialog("jojo.interview.confirm.result".localized, isPresented: $showingResultConfirmation) {
            resultButton(.pending)
            resultButton(.success)
            resultButton(.failure)
            resultButton(.none)
            Button("common.cancel".localized, role: .cancel) { }
        } message: {
            Text("jojo.interview.result.effect".localized + " " + "jojo.interview.failure.effect".localized)
        }
    }

    var body: some View {
        statusDialogs
        .confirmationDialog("jojo.interview.confirm.delete".localized, isPresented: $showingDeleteConfirmation) {
            Button("jojo.interview.delete".localized, role: .destructive) {
                dataManager.deleteInterview(withId: interviewID)
                dismiss()
            }
            Button("common.cancel".localized, role: .cancel) { }
        } message: {
            if interview?.isAddedToCalendar == true { Text("jojo.interview.calendar.copy.scope".localized) }
        }
        .sheet(item: $calendarDraft) { draft in
            InterviewCalendarEditor(event: draft.event, store: eventStore) { saved in
                calendarDraft = nil
                if saved, var current = interview {
                    current.isAddedToCalendar = true
                    dataManager.updateInterview(current)
                    calendarMessage = "jojo.interview.calendar.saved".localized
                }
            }
        }
        .alert("jojo.interview.system.calendar".localized, isPresented: Binding(get: { calendarMessage != nil }, set: { if !$0 { calendarMessage = nil } })) {
            if calendarDenied {
                Button("jojo.interview.calendar.settings".localized) {
                    calendarMessage = nil
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url) { accepted in
                        if !accepted { calendarDenied = false; calendarMessage = "jojo.about.open.failed".localized }
                    }
                }
                .accessibilityIdentifier("tracker.interview.calendar.settings")
            }
            Button("common.done".localized, role: .cancel) { calendarMessage = nil }
        } message: { Text(calendarMessage ?? "") }
    }

    private func resultButton(_ result: InterviewResult) -> some View {
        let role: ButtonRole? = result == .failure ? .destructive : nil
        return Button(result.displayName, role: role) {
            dataManager.recordInterviewResult(result, for: interviewID)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        TrackerSectionHeading(title: title) {}
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) { TrackerLayout.divider.frame(height: 1).allowsHitTesting(false) }
    }

    private func actionRow(_ key: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { TrackerRow(title: key.localized, symbol: symbol) }
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
    }

    private func scheduleSection(_ interview: Interview) -> some View {
        let date = interview.date.formatted(.dateTime.month().day()
            .locale(Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(interview.status.displayName)
                    .font(.caption.weight(.bold)).foregroundStyle(Color(hex: "102B66"))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(Color(hex: "E5F0FF"), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityIdentifier("tracker.interview.status.value")
                Text(interview.typeDisplayName).font(.largeTitle.bold()).foregroundStyle(.white)
                Text(interview.companyName + " · " + interview.jobTitle)
                    .font(.footnote).foregroundStyle(Color(hex: "DEEDFF"))
                Text(interview.startTime)
                    .font(.system(size: timeSize, weight: .bold)).monospacedDigit().tracking(-2).foregroundStyle(.white)
                Text(date + " · " + interview.type.displayName)
                    .font(.footnote).foregroundStyle(Color(hex: "DEEDFF"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
            .background {
                RoundedRectangle(cornerRadius: 25)
                    .fill(LinearGradient(colors: [Color(hex: "0E2D66"), Color(hex: "1769D0")],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            VStack(spacing: 0) {
            TrackerRow(title: "interview.detail.time.label".localized, symbol: "clock",
                       subtitle: "\(date) \(interview.startTime) – \(interview.endTime)", showsChevron: false)
            TrackerRow(title: "jojo.interview.format".localized, symbol: "video",
                       subtitle: interview.type.displayName, showsChevron: false)
            if !interview.location.isEmpty {
                if let url = URL(string: interview.location), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    Link(destination: url) {
                        TrackerRow(title: interview.location, symbol: "link")
                    }
                } else { entryText(interview.location) }
            }
            actionRow("jojo.interview.system.calendar", symbol: "calendar.badge.plus", identifier: "tracker.interview.calendar") {
                if interview.isAddedToCalendar { showingCalendarDuplicate = true }
                else { prepareCalendar(interview) }
            }
            .disabled(isPreparingCalendar)
            if interview.isAddedToCalendar {
                entryText("jojo.interview.calendar.copy.scope".localized)
            }
            }
            .padding(.horizontal, 11)
            .modifier(TrackerPaper())
        }
    }

    private func entryText(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(TrackerLayout.label)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }

    @ViewBuilder
    private func reflectionSummary(_ interview: Interview) -> some View {
        let fields = [
            ("jojo.interview.reflection.performance", interview.feedback),
            ("jojo.interview.reflection.questions", interview.reflectionQuestions),
            ("jojo.interview.reflection.prepare", interview.reflectionPreparation)
        ]
        let entries = fields.compactMap { key, value in
            value.flatMap { $0.isEmpty ? nil : (key, $0) }
        }
        if !entries.isEmpty {
            VStack(spacing: 0) {
                sectionTitle("jojo.interview.reflection".localized)
                ForEach(entries, id: \.0) { key, value in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(key.localized).font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.label)
                        entryText(value)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                }
            }
        }
    }

    private var feedbackChanged: Bool {
        feedback != (interview?.feedback ?? "") ||
        questions != (interview?.reflectionQuestions ?? "") ||
        nextPreparation != (interview?.reflectionPreparation ?? "")
    }

    private var reflectionSheet: some View {
        TrackerSheetForm(title: "jojo.interview.reflection".localized,
                         cancelIdentifier: "tracker.interview.feedback.cancel") {
            if feedbackChanged { discardingFeedback = true }
            else { showingFeedback = false }
        } fields: {
            reflectionField("jojo.interview.reflection.performance", text: $feedback, identifier: "tracker.interview.feedback.text")
            reflectionField("jojo.interview.reflection.questions", text: $questions, identifier: "tracker.interview.feedback.questions")
            reflectionField("jojo.interview.reflection.prepare", text: $nextPreparation, identifier: "tracker.interview.feedback.prepare")
        } footer: {
            TrackerFormAction(title: "profile.save.button".localized) {
                if var current = interview, canEdit {
                    current.feedback = trimmedReflection(feedback)
                    current.reflectionQuestions = trimmedReflection(questions)
                    current.reflectionPreparation = trimmedReflection(nextPreparation)
                    dataManager.updateInterview(current)
                }
                showingFeedback = false
            }
            .accessibilityIdentifier("tracker.interview.feedback.save")
        }
        .presentationDetents([.fraction(0.63), .large])
        .interactiveDismissDisabled(feedbackChanged)
        .confirmationDialog("jojo.interview.reflection.discard.title".localized, isPresented: $discardingFeedback, titleVisibility: .visible) {
            Button("jojo.resume.discard".localized, role: .destructive) { showingFeedback = false }
                .accessibilityIdentifier("tracker.interview.feedback.discard")
            Button("common.cancel".localized, role: .cancel) {}
        }
    }

    private func reflectionField(_ key: String, text: Binding<String>, identifier: String) -> some View {
        TrackerFormField(title: key.localized) {
            TextEditor(text: text).frame(minHeight: 65)
                .scrollContentBackground(.hidden)
                .accessibilityLabel(key.localized)
                .accessibilityIdentifier(identifier)
        }
    }

    private func trimmedReflection(_ value: String) -> String? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private func prepareCalendar(_ interview: Interview) {
        guard let start = InterviewSchedule.time(interview.startTime, on: interview.date),
              let end = InterviewSchedule.time(interview.endTime, on: interview.date),
              let interval = InterviewSchedule.interval(on: interview.date, start: start, end: end) else {
            calendarMessage = "jojo.interview.invalid.time".localized
            return
        }
        isPreparingCalendar = true
        calendarDenied = false
        Task { @MainActor in
            defer { isPreparingCalendar = false }
            do {
                let allowed: Bool
                if #available(iOS 17.0, *) { allowed = try await eventStore.requestWriteOnlyAccessToEvents() }
                else { allowed = try await eventStore.requestAccess(to: .event) }
                guard allowed else { calendarDenied = true; calendarMessage = "jojo.interview.calendar.denied".localized; return }
                let event = EKEvent(eventStore: eventStore)
                event.title = "\(interview.companyName) · \(interview.jobTitle)"
                event.startDate = interval.start
                event.endDate = interval.end
                event.location = interview.location
                event.notes = interview.notes
                calendarDraft = InterviewCalendarDraft(event: event)
            } catch { calendarMessage = error.localizedDescription }
        }
    }
}

private struct InterviewCalendarDraft: Identifiable {
    let id = UUID()
    let event: EKEvent
}

private struct InterviewCalendarEditor: UIViewControllerRepresentable {
    let event: EKEvent
    let store: EKEventStore
    let onComplete: (Bool) -> Void

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) { }
    func makeCoordinator() -> Coordinator { Coordinator(onComplete: onComplete) }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let onComplete: (Bool) -> Void
        init(onComplete: @escaping (Bool) -> Void) { self.onComplete = onComplete }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            onComplete(action == .saved)
        }
    }
}

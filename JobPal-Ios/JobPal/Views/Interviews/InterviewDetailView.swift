import SwiftUI
import EventKit
import EventKitUI

/// 面试始终从本地数据源读取最新值，保存后留在当前页即可看到结果。
struct InterviewDetailView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    private let interviewID: UUID
    @State private var showingEdit = false
    @State private var showingFeedback = false
    @State private var showingResultConfirmation = false
    @State private var showingStatusChoices = false
    @State private var isRescheduling = false
    @State private var showingCalendarDuplicate = false
    @State private var showingDeleteConfirmation = false
    @State private var feedback = ""
    @State private var calendarDraft: InterviewCalendarDraft?
    @State private var calendarMessage: String?
    @State private var isPreparingCalendar = false
    @State private var eventStore = EKEventStore()

    init(interview: Interview) { interviewID = interview.id }

    private var interview: Interview? { dataManager.getInterview(byId: interviewID) }
    private var canEdit: Bool {
        guard let interview, let job = dataManager.getJob(byId: interview.jobId) else { return false }
        return !job.isArchived
    }

    var body: some View {
        Group {
            if let interview {
                List {
                    Section {
                        HStack(spacing: 12) {
                            JoJoIllustration(pose: interview.result == .success ? .cheer : .thinking, size: 72)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(interview.companyName).font(.headline)
                                Text(interview.jobTitle).font(.subheadline).foregroundStyle(.secondary)
                                Text(interview.customTypeName.isEmpty ? interview.type.displayName : interview.customTypeName)
                                    .font(.subheadline).foregroundStyle(Color.primaryAccent)
                            }
                        }
                    }
                    Section("jojo.interview.schedule".localized) {
                        LabeledContent("jojo.interview.day".localized, value: interview.date.formatted(date: .abbreviated, time: .omitted))
                        LabeledContent("addinterview.start.time".localized, value: interview.startTime)
                        LabeledContent("addinterview.end.time".localized, value: interview.endTime)
                        LabeledContent("jojo.interview.status".localized) {
                            Text(interview.status.displayName).accessibilityIdentifier("tracker.interview.status.value")
                        }
                        if !interview.location.isEmpty {
                            if let url = URL(string: interview.location), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                                Link(interview.location, destination: url)
                            } else { Text(interview.location).textSelection(.enabled) }
                        }
                        Button("jojo.interview.system.calendar".localized) {
                            if interview.isAddedToCalendar { showingCalendarDuplicate = true }
                            else { prepareCalendar(interview) }
                        }
                        .disabled(isPreparingCalendar)
                        .accessibilityIdentifier("tracker.interview.calendar")
                    }
                    if !interview.notes.isEmpty {
                        Section("jojo.interview.preparation".localized) { Text(interview.notes).textSelection(.enabled) }
                    }
                    Section("jojo.interview.feedback".localized) {
                        Text(interview.feedback?.isEmpty == false ? interview.feedback! : "jojo.interview.no.feedback".localized)
                            .foregroundStyle(interview.feedback?.isEmpty == false ? Color.primaryText : Color.secondaryText)
                        if canEdit {
                            Button("jojo.interview.edit.feedback".localized) {
                                feedback = interview.feedback ?? ""
                                showingFeedback = true
                            }
                            .accessibilityIdentifier("tracker.interview.feedback")
                        }
                    }
                    Section("jojo.interview.result".localized) {
                        Text(interview.result.displayName)
                            .accessibilityIdentifier("tracker.interview.result.value")
                        if canEdit {
                            Button("jojo.interview.record.result".localized) {
                                showingResultConfirmation = true
                            }
                            .accessibilityIdentifier("tracker.interview.result")
                            Button("jojo.interview.change.status".localized) { showingStatusChoices = true }
                            .accessibilityIdentifier("tracker.interview.status")
                        }
                    }
                    if canEdit {
                        Section {
                            Button("jojo.interview.delete".localized, role: .destructive) { showingDeleteConfirmation = true }
                                .accessibilityIdentifier("tracker.interview.delete")
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Color.background)
            } else {
                VStack(spacing: 20) {
                    Text("jojo.interview.removed".localized).font(.headline)
                    Button("common.close".localized) { dismiss() }
                }
            }
        }
        .navigationTitle("interview.detail.title".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canEdit {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("interview.detail.edit".localized) { isRescheduling = false; showingEdit = true }
                        .accessibilityIdentifier("tracker.interview.edit")
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let interview { NavigationView { AddInterviewView(jobId: interview.jobId, editingInterview: interview, rescheduling: isRescheduling).environmentObject(dataManager) } }
        }
        .sheet(isPresented: $showingFeedback) {
            NavigationView {
                Form { TextEditor(text: $feedback).frame(minHeight: 180).accessibilityIdentifier("tracker.interview.feedback.text") }
                    .navigationTitle("jojo.interview.feedback".localized)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { showingFeedback = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("profile.save.button".localized) {
                                if var current = interview {
                                    current.feedback = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
                                    dataManager.updateInterview(current)
                                }
                                showingFeedback = false
                            }
                            .accessibilityIdentifier("tracker.interview.feedback.save")
                        }
                    }
            }
        }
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
        .sheet(isPresented: $showingResultConfirmation) {
            NavigationView {
                List {
                    Section {
                        ForEach([InterviewResult.pending, .success, .failure, .none], id: \.rawValue) { result in
                            Button(result.displayName, role: result == .failure ? .destructive : nil) {
                                dataManager.recordInterviewResult(result, for: interviewID)
                                showingResultConfirmation = false
                            }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("tracker.interview.result.choice." + result.rawValue)
                        }
                    } footer: {
                        Text("jojo.interview.result.effect".localized + " " + "jojo.interview.failure.effect".localized)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden).background(Color.background)
                .navigationTitle("jojo.interview.confirm.result".localized)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.cancel".localized) { showingResultConfirmation = false }
                            .accessibilityIdentifier("tracker.interview.result.cancel")
                    }
                }
            }
        }
        .confirmationDialog("jojo.interview.confirm.delete".localized, isPresented: $showingDeleteConfirmation) {
            Button("jojo.interview.delete".localized, role: .destructive) {
                dataManager.deleteInterview(withId: interviewID)
                dismiss()
            }
            Button("common.cancel".localized, role: .cancel) { }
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
            Button("common.done".localized) { calendarMessage = nil }
        } message: { Text(calendarMessage ?? "") }
    }

    private func prepareCalendar(_ interview: Interview) {
        guard let start = InterviewSchedule.time(interview.startTime, on: interview.date),
              let end = InterviewSchedule.time(interview.endTime, on: interview.date),
              let interval = InterviewSchedule.interval(on: interview.date, start: start, end: end) else {
            calendarMessage = "jojo.interview.invalid.time".localized
            return
        }
        isPreparingCalendar = true
        Task { @MainActor in
            defer { isPreparingCalendar = false }
            do {
                let allowed: Bool
                if #available(iOS 17.0, *) { allowed = try await eventStore.requestWriteOnlyAccessToEvents() }
                else { allowed = try await eventStore.requestAccess(to: .event) }
                guard allowed else { calendarMessage = "jojo.interview.calendar.denied".localized; return }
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

import SwiftUI

struct PendingMailCandidatesView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = MailTrackingManager.shared
    @State private var editingCandidate: PendingMailCandidate?

    var body: some View {
        List {
            if manager.pendingCandidates.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                    Text("mail.pending.empty".localized).font(.headline)
                    Text("mail.pending.empty.subtitle".localized).font(.subheadline).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
            } else {
                let safeHighConfidence = manager.pendingCandidates.filter { !$0.isHighRisk && ($0.classificationConfidence ?? 0) >= 0.9 && $0.suggestedApplicationID != nil }
                if safeHighConfidence.count > 1 {
                    Section {
                        Button("mail.pending.accept.safe".localized) {
                            _ = dataManager.acceptSafeMailCandidates(safeHighConfidence.map(\.id))
                        }
                    }
                }
                ForEach(manager.pendingCandidates) { candidate in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(candidate.suggestedCompany ?? "mail.pending.unknown.company".localized).font(.headline)
                                Spacer()
                                Text(candidate.suggestedEventType?.displayName ?? "mail.pending.other".localized)
                                    .font(.caption).foregroundColor(candidate.isHighRisk ? .red : .accentColor)
                            }
                            Text(candidate.suggestedPosition ?? candidate.subjectDisplay ?? "mail.pending.unknown.position".localized)
                                .font(.subheadline)
                            if let sender = candidate.senderDisplay { Text(sender).font(.caption).foregroundColor(.secondary) }
                            if let summary = candidate.summary { Text(summary).font(.caption).foregroundColor(.secondary).lineLimit(2) }
                            Text(candidate.receivedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundColor(.secondary)
                            HStack {
                                Button("mail.pending.accept".localized) { editingCandidate = candidate }.buttonStyle(.borderedProminent)
                                Button("mail.pending.ignore".localized) { manager.ignoreCandidate(id: candidate.id, notJobMail: false) }.buttonStyle(.bordered)
                                Menu {
                                    Button("mail.pending.not.job".localized, role: .destructive) { manager.ignoreCandidate(id: candidate.id, notJobMail: true) }
                                } label: { Image(systemName: "ellipsis.circle") }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("mail.pending.title".localized)
        .sheet(item: $editingCandidate) { candidate in
            CandidateConfirmationView(candidate: candidate)
                .environmentObject(dataManager)
        }
    }
}

private struct CandidateConfirmationView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    var candidate: PendingMailCandidate
    @State private var selectedJobID: UUID?
    @State private var company: String
    @State private var position: String
    @State private var eventType: ApplicationEventType

    init(candidate: PendingMailCandidate) {
        self.candidate = candidate
        _selectedJobID = State(initialValue: candidate.suggestedApplicationID)
        _company = State(initialValue: candidate.suggestedCompany ?? "")
        _position = State(initialValue: candidate.suggestedPosition ?? "")
        _eventType = State(initialValue: candidate.suggestedEventType ?? .note)
    }

    var body: some View {
        NavigationView {
            Form {
                Section("mail.pending.update".localized) {
                    Picker("mail.pending.type".localized, selection: $eventType) {
                        ForEach(candidateEventTypes) { Text($0.displayName).tag($0) }
                    }
                    DatePicker("mail.pending.received".localized, selection: .constant(candidate.receivedAt))
                        .disabled(true)
                }
                Section("mail.pending.match".localized) {
                    Picker("mail.pending.application".localized, selection: $selectedJobID) {
                        Text("mail.pending.create.new".localized).tag(UUID?.none)
                        ForEach(dataManager.jobs.filter { !$0.isArchived }) { job in
                            Text("\(job.companyName) · \(job.position)").tag(UUID?.some(job.id))
                        }
                    }
                    if selectedJobID == nil {
                        TextField("mail.pending.company".localized, text: $company)
                        TextField("mail.pending.position".localized, text: $position)
                    }
                }
                if candidate.isHighRisk {
                    Section { Label("mail.pending.high.risk".localized, systemImage: "exclamationmark.triangle.fill").foregroundColor(.red) }
                }
            }
            .navigationTitle("mail.pending.confirm".localized)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("mail.pending.accept".localized) {
                        if dataManager.acceptMailCandidate(candidate.id, selectedJobID: selectedJobID, company: company, position: position, eventType: eventType) { dismiss() }
                    }
                    .disabled(selectedJobID == nil && (company.trimmingCharacters(in: .whitespaces).isEmpty || position.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
    }

    private var candidateEventTypes: [ApplicationEventType] {
        [.applied, .assessment, .recruiterScreen, .interview, .interviewRescheduled, .finalRound, .offer, .rejected, .withdrawn, .note]
    }
}

import SwiftUI
import WebKit

struct PendingMailCandidatesView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = MailTrackingManager.shared
    private let showsMailboxSettings: Bool
    @State private var editingCandidate: PendingMailCandidate?

    init(showsMailboxSettings: Bool = false) {
        self.showsMailboxSettings = showsMailboxSettings
    }

    var body: some View {
        List {
            MailStorageRecoverySection()
            if manager.pendingCandidates.isEmpty && !manager.hasStorageReadFailure {
                VStack(spacing: 12) {
                    Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                    Text("mail.pending.empty".localized).font(.headline)
                    Text(emptySubtitle).font(.subheadline).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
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
                        .disabled(manager.hasStorageReadFailure)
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
                            if let summary = candidate.summary {
                                Text(summary).font(.caption).foregroundColor(.secondary).lineLimit(2)
                                    .accessibilityIdentifier("tracker.mail.candidate.subject." + candidate.immutableMessageID)
                            }
                            Text(candidate.receivedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundColor(.secondary)
                            HStack {
                                Button("mail.pending.accept".localized) { editingCandidate = candidate }.buttonStyle(.borderedProminent)
                                    .accessibilityIdentifier("tracker.mail.candidate.accept." + candidate.immutableMessageID)
                                Button("mail.pending.ignore".localized) { manager.ignoreCandidate(id: candidate.id, notJobMail: false) }.buttonStyle(.bordered)
                                    .accessibilityIdentifier("tracker.mail.candidate.ignore." + candidate.immutableMessageID)
                                Menu {
                                    Button("mail.pending.not.job".localized, role: .destructive) { manager.ignoreCandidate(id: candidate.id, notJobMail: true) }
                                } label: { Image(systemName: "ellipsis.circle") }
                            }
                            .disabled(manager.hasStorageReadFailure)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle((showsMailboxSettings ? "mail.tab" : "mail.pending.title").localized)
        .toolbar {
            if showsMailboxSettings {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        MailConnectionsView(showsMailEntry: false)
                    } label: {
                        Label("mail.connections.title".localized, systemImage: "gearshape")
                    }
                }
            }
        }
        .sheet(item: $editingCandidate) { candidate in
            CandidateConfirmationView(candidate: candidate)
                .environmentObject(dataManager)
        }
        .alert("common.error".localized, isPresented: Binding(
            get: { manager.candidateActionError != nil && editingCandidate == nil },
            set: { if !$0 { manager.dismissCandidateActionError() } }
        )) {
            Button("common.ok".localized) { manager.dismissCandidateActionError() }
        } message: { Text(manager.candidateActionError ?? "") }
    }

    private var emptySubtitle: String {
        if manager.connections.isEmpty { return "mail.empty.connect".localized }
        if manager.connections.contains(where: { $0.lastSyncResult == .syncing }) {
            return "mail.sync.syncing".localized
        }
        if manager.connections.contains(where: { $0.lastSyncResult == .failed || $0.lastSyncResult == .needsReauth }) {
            return "mail.empty.sync.issue".localized
        }
        return "mail.pending.empty.subtitle".localized
    }

}

private struct CandidateConfirmationView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = MailTrackingManager.shared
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
                    VStack(alignment: .leading, spacing: 8) {
                        Text("mail.pending.received".localized)
                            .font(.subheadline).foregroundStyle(Color.secondaryText)
                        Text(candidate.receivedAt.formatted(date: .abbreviated, time: .shortened))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("tracker.mail.confirm.received")
                    }
                }
                Section("mail.pending.match".localized) {
                    Picker("mail.pending.application".localized, selection: $selectedJobID) {
                        Text("mail.pending.create.new".localized).tag(UUID?.none)
                        ForEach(dataManager.jobs.filter { !$0.isArchived }) { job in
                            Text("\(job.companyName) · \(job.position)").tag(UUID?.some(job.id))
                        }
                    }
                    .accessibilityIdentifier("tracker.mail.confirm.application")
                    if selectedJobID == nil {
                        TextField("mail.pending.company".localized, text: $company).accessibilityIdentifier("tracker.mail.confirm.company")
                        TextField("mail.pending.position".localized, text: $position).accessibilityIdentifier("tracker.mail.confirm.position")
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
                        if dataManager.acceptMailCandidate(candidate.id, selectedJobID: selectedJobID, useSuggestedJob: false, company: company, position: position, eventType: eventType) { dismiss() }
                    }
                    .disabled(manager.hasStorageReadFailure || (selectedJobID == nil && (company.trimmingCharacters(in: .whitespaces).isEmpty || position.trimmingCharacters(in: .whitespaces).isEmpty)))
                    .accessibilityIdentifier("tracker.mail.confirm.save")
                }
            }
        }
        .alert("common.error".localized, isPresented: Binding(
            get: { manager.candidateActionError != nil },
            set: { if !$0 { manager.dismissCandidateActionError() } }
        )) {
            Button("common.ok".localized) { manager.dismissCandidateActionError() }
        } message: { Text(manager.candidateActionError ?? "") }
    }

    private var candidateEventTypes: [ApplicationEventType] {
        [.applied, .assessment, .recruiterScreen, .interview, .interviewRescheduled, .finalRound, .offer, .rejected, .withdrawn, .note]
    }
}

struct MailInboxView: View {
    @EnvironmentObject private var dataManager: DataManager
    @ObservedObject private var manager = MailTrackingManager.shared
    @State private var searchText = ""
    @State private var showsSearch = false
    @State private var showsJobMailOnly = false
    @State private var importingLocalMail = false
    @State private var localImportResult: Bool?

    private var visibleMessages: [BrowsableMailMessage] {
        manager.messages.filter { item in
            let matchesSearch = searchText.isEmpty
                || item.message.subject.localizedCaseInsensitiveContains(searchText)
                || item.message.sender.localizedCaseInsensitiveContains(searchText)
            guard matchesSearch else { return false }
            return !showsJobMailOnly || MailRuleEngine.classify(item.message).eventType != nil
        }
    }

    var body: some View {
        List {
            MailStorageRecoverySection()
            Section {
                Button("mail.local.import".localized) { importingLocalMail = true }
                    .accessibilityIdentifier("tracker.mail.local.import")
                if let localImportResult {
                    Text((localImportResult ? "mail.local.saved" : "mail.local.duplicate").localized)
                        .foregroundStyle(Color.secondaryText).accessibilityIdentifier("tracker.mail.local.result")
                }
            }
            if showsSearch {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("mail.search".localized, text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .listRowSeparator(.hidden)
            }

            Section {
                Picker("mail.filter.title".localized, selection: $showsJobMailOnly) {
                    Text("mail.filter.all".localized).tag(false)
                    Text("mail.filter.job".localized).tag(true)
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowSeparator(.hidden)
            }

            if !manager.pendingCandidates.isEmpty {
                Section {
                    NavigationLink {
                        PendingMailCandidatesView()
                    } label: {
                        HStack {
                            Label("mail.pending.title".localized, systemImage: "checkmark.circle")
                            Spacer()
                            Text("\(manager.pendingCandidates.count)").foregroundColor(.secondary)
                        }
                    }.accessibilityIdentifier("tracker.mail.pending")
                }
            }

            if let error = manager.lastError {
                Section {
                    Text(error.localizedDescription).font(.footnote).foregroundColor(.red)
                }
            }

            if visibleMessages.isEmpty && !manager.hasStorageReadFailure {
                VStack(spacing: 12) {
                    Image(systemName: "tray").font(.largeTitle).foregroundColor(.secondary)
                    Text(manager.isSyncing ? "mail.sync.syncing".localized : (showsJobMailOnly ? "mail.filter.job.empty" : "mail.inbox.empty").localized)
                        .font(.headline)
                    Text(manager.connections.isEmpty ? "mail.local.empty".localized : "mail.inbox.empty.detail".localized)
                        .font(.subheadline).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                Section {
                    ForEach(visibleMessages) { item in
                        NavigationLink {
                            MailMessageDetailView(item: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(senderName(item.message.sender)).font(.headline).lineLimit(1)
                                    Spacer()
                                    Text(item.message.receivedAt, format: Calendar.current.isDateInToday(item.message.receivedAt)
                                         ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day())
                                        .font(.caption).foregroundColor(.secondary)
                                        .fixedSize()
                                }
                                Text(item.message.subject.isEmpty ? "mail.inbox.no.subject".localized : item.message.subject)
                                    .font(.subheadline).lineLimit(1)
                                Text(MailMIME.normalizedText(item.message.bodyText).replacingOccurrences(of: "\n", with: " "))
                                    .font(.subheadline).foregroundColor(.secondary).lineLimit(2)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
        }
        .navigationTitle("mail.tab".localized)
        .navigationBarTitleDisplayMode(.inline)
        .listStyle(.plain)
        .sheet(isPresented: $importingLocalMail) {
            LocalMailImportView { localImportResult = $0 }.environmentObject(dataManager)
        }
        .refreshable { await manager.syncAll(jobs: dataManager.jobs) }
        .task { await manager.syncAll(jobs: dataManager.jobs) }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    showsSearch.toggle()
                    if !showsSearch { searchText = "" }
                } label: {
                    Label("mail.search".localized, systemImage: showsSearch ? "xmark" : "magnifyingglass")
                }
                Button {
                    Task { await manager.syncAll(jobs: dataManager.jobs) }
                } label: {
                    Label("mail.connections.sync.now".localized, systemImage: "arrow.clockwise")
                }
                .disabled(manager.isSyncing || manager.connections.isEmpty)
                NavigationLink {
                    MailConnectionsView(showsMailEntry: false)
                } label: {
                    Label("mail.connections.title".localized, systemImage: "gearshape")
                }
            }
        }
    }
    private func senderName(_ sender: String) -> String {
        let name = sender.components(separatedBy: "<").first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"")) ?? ""
        return name.isEmpty ? sender : name
    }

}

private struct MailMessageDetailView: View {
    let item: BrowsableMailMessage
    @ObservedObject private var manager = MailTrackingManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @State private var deletionError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.message.subject.isEmpty ? "mail.inbox.no.subject".localized : item.message.subject)
                    .font(.title3).bold().lineLimit(3)
                Text(item.message.sender).font(.subheadline).foregroundColor(.secondary).lineLimit(2)
                Text(item.message.receivedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundColor(.secondary)
            }
            .padding()
            Divider()
            if let html = item.message.bodyHTML, !html.isEmpty {
                MailHTMLContentView(html: html)
            } else {
                ScrollView {
                    Text(MailMIME.normalizedText(item.message.bodyText).isEmpty
                         ? "mail.inbox.no.body".localized : MailMIME.normalizedText(item.message.bodyText))
                        .font(.body).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled).padding()
                }
            }
        }
        .navigationTitle("mail.tab".localized)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if item.connectionID == LocalMailImport.sourceID {
                ToolbarItem(placement: .destructiveAction) {
                    Button("common.delete".localized, role: .destructive) { deleting = true }
                        .accessibilityIdentifier("tracker.mail.local.delete")
                        .disabled(manager.hasStorageReadFailure)
                }
            }
        }
        .alert("mail.local.delete.title".localized, isPresented: $deleting) {
            Button("common.delete".localized, role: .destructive) {
                do { try manager.removeLocalMessage(item); dismiss() }
                catch { deletionError = true }
            }.accessibilityIdentifier("tracker.mail.local.delete.confirm")
            Button("common.cancel".localized, role: .cancel) { }
        } message: { Text("mail.local.delete.detail".localized) }
        .alert("common.error".localized, isPresented: $deletionError) {
            Button("common.ok".localized) { }
        } message: { Text("mail.local.delete.failed".localized) }
    }
}

private struct MailHTMLContentView: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .white
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loadedHTML != html else { return }
        context.coordinator.loadedHTML = html
        view.loadHTMLString(MailMIME.renderableDocument(html), baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML: String?

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated {
                if let url = navigationAction.request.url,
                   ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
            } else {
                // Only the locally supplied document may navigate automatically.
                decisionHandler(navigationAction.request.url?.scheme == "about" ? .allow : .cancel)
            }
        }
    }
}

import SwiftUI
import WebKit

struct PendingMailCandidatesView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = MailTrackingManager.shared
    private let showsMailboxSettings: Bool
    @State private var editingCandidate: PendingMailCandidate?
    @State private var decisionFailed = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(showsMailboxSettings: Bool = false) {
        self.showsMailboxSettings = showsMailboxSettings
    }

    var body: some View {
        List {
            if manager.pendingCandidates.isEmpty {
                VStack(spacing: 12) {
                    JoJoIllustration(pose: .rest, size: 116)
                    Text("mail.pending.empty".localized).font(.headline)
                    Text(emptySubtitle).font(.subheadline).foregroundColor(Color.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
            } else {
                let safeHighConfidence = manager.pendingCandidates.filter { !$0.isHighRisk && ($0.classificationConfidence ?? 0) >= 0.9 && $0.suggestedApplicationID != nil }
                if safeHighConfidence.count > 1 {
                    Section {
                        Button("mail.pending.accept.safe".localized) {
                            let accepted = dataManager.acceptSafeMailCandidates(safeHighConfidence.map(\.id))
                            decisionFailed = accepted != safeHighConfidence.count
                        }
                    }
                }
                ForEach(manager.pendingCandidates) { candidate in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            (dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                : AnyLayout(HStackLayout())) {
                                Text(candidate.suggestedCompany ?? "mail.pending.unknown.company".localized).font(.headline)
                                Spacer()
                                Text(candidate.suggestedEventType?.displayName ?? "mail.pending.other".localized)
                                    .font(.caption).foregroundColor(candidate.isHighRisk ? .red : .accentColor)
                            }
                            Text(candidate.suggestedPosition ?? candidate.subjectDisplay ?? "mail.pending.unknown.position".localized)
                                .font(.subheadline)
                            if let subject = candidate.subjectDisplay, candidate.suggestedPosition != nil {
                                Text(subject).font(.subheadline)
                            }
                            if let sender = candidate.senderDisplay { Text(sender).font(.caption).foregroundColor(Color.secondaryText) }
                            if let summary = candidate.summary { Text(summary).font(.caption).foregroundColor(Color.secondaryText).lineLimit(2) }
                            Text(candidate.receivedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundColor(Color.secondaryText)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 220 : 100), alignment: .leading)], alignment: .leading) {
                                Button("mail.pending.accept".localized) { editingCandidate = candidate }.buttonStyle(.borderedProminent)
                                    .accessibilityIdentifier("tracker.mail.accept.\(candidate.id)")
                                Button("mail.pending.ignore".localized) {
                                    decisionFailed = !manager.ignoreCandidate(id: candidate.id, notJobMail: false)
                                }.buttonStyle(.bordered)
                                    .accessibilityIdentifier("tracker.mail.ignore.\(candidate.id)")
                                Menu {
                                    Button("mail.pending.not.job".localized, role: .destructive) {
                                        decisionFailed = !manager.ignoreCandidate(id: candidate.id, notJobMail: true)
                                    }
                                } label: { Label("mail.local.more".localized, systemImage: "ellipsis.circle").frame(minHeight: 44) }
                            }
                            if let original = manager.messages.first(where: { $0.connectionID == candidate.mailConnectionID && $0.message.immutableMessageID == candidate.immutableMessageID }) {
                                NavigationLink("mail.local.original".localized) { MailMessageDetailView(item: original) }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: (showsMailboxSettings ? "mail.tab" : "mail.pending.title").localized, back: { dismiss() }) {
                if showsMailboxSettings && TrackerFeatureFlags.emailConnections {
                    NavigationLink { MailConnectionsView(showsMailEntry: false) } label: {
                        JobSearchRowIcon(symbol: "slider.horizontal.3")
                            .accessibilityHidden(false)
                            .accessibilityLabel("mail.connections.title".localized)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
            .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("common.error".localized, isPresented: $decisionFailed) {
            Button("common.ok".localized, role: .cancel) {}
        } message: { Text("mail.pending.save.failed".localized) }
        .sheet(item: $editingCandidate) { candidate in
            CandidateConfirmationView(candidate: candidate)
                .environmentObject(dataManager)
        }
    }

    private var emptySubtitle: String {
        guard TrackerFeatureFlags.emailConnections else { return "mail.local.inbox.hint".localized }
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

struct CandidateConfirmationView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = MailTrackingManager.shared
    var candidate: PendingMailCandidate
    @State private var selectedJobID: UUID?
    @State private var company: String
    @State private var position: String
    @State private var saveFailed = false
    @State private var showingLimit = false
    @State private var showingUpgrade = false
    @State private var eventType: ApplicationEventType
    @State private var rescheduleInterviewID: UUID?
    @State private var rescheduleStart: Date
    @FocusState private var focusedField: Field?
    private enum Field: Hashable { case company, position }
    @Environment(\.dynamicTypeSize) private var typeSize

    init(candidate: PendingMailCandidate) {
        self.candidate = candidate
        _selectedJobID = State(initialValue: candidate.suggestedApplicationID)
        _company = State(initialValue: candidate.suggestedCompany ?? "")
        _position = State(initialValue: candidate.suggestedPosition ?? "")
        _eventType = State(initialValue: candidate.suggestedEventType ?? .note)
        _rescheduleStart = State(initialValue: candidate.suggestedDueAt ?? Date())
    }

    private var eligibleInterviews: [Interview] {
        guard let selectedJobID else { return [] }
        return dataManager.getInterviews(forJobId: selectedJobID)
            .filter { $0.status == .scheduled || $0.status == .rescheduled }
            .sorted { ($0.date, $0.startTime) < ($1.date, $1.startTime) }
    }

    private var interviewToReschedule: Interview? {
        guard eventType == .interviewRescheduled else { return nil }
        return eligibleInterviews.first { $0.id == rescheduleInterviewID }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let original = interviewToReschedule {
                    let showBothDates = !Calendar.current.isDate(original.date, inSameDayAs: rescheduleStart)
                    Section {
                        Text(original.companyName + " · " + original.typeDisplayName)
                            .font(.headline).foregroundStyle(TrackerLayout.ink)
                        Label(rescheduleStart.formatted(date: .complete, time: .omitted), systemImage: "calendar")
                            .font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                        let layout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(spacing: 9))
                        layout {
                            scheduleTime("review.mail.original.time".localized, day: original.date, time: original.startTime, dayVisible: showBothDates)
                            Image(systemName: "arrow.forward").foregroundStyle(TrackerLayout.label).accessibilityHidden(true)
                            scheduleTime("review.mail.new.time".localized, day: rescheduleStart,
                                         time: rescheduleStart.formatted(date: .omitted, time: .shortened), highlighted: true, dayVisible: showBothDates)
                        }
                    }
                    .listRowBackground(TrackerLayout.panel)
                }
                Section("mail.pending.update".localized) {
                    Picker("mail.pending.type".localized, selection: $eventType) {
                        ForEach(candidateEventTypes) { Text($0.displayName).tag($0) }
                    }
                    LabeledContent("mail.pending.received".localized, value: candidate.receivedAt.formatted(date: .abbreviated, time: .shortened))
                }
                if eventType == .interviewRescheduled && !eligibleInterviews.isEmpty {
                    Section("review.mail.schedule".localized) {
                        Picker("jobdetail.interview.records".localized, selection: $rescheduleInterviewID) {
                            Text("review.mail.record.only".localized).tag(UUID?.none)
                            ForEach(eligibleInterviews) { interview in
                                Text(interview.typeDisplayName + " · " + interview.date.formatted(date: .abbreviated, time: .omitted) + " " + interview.startTime)
                                    .tag(UUID?.some(interview.id))
                            }
                        }
                        .accessibilityIdentifier("tracker.mail.reschedule.interview")
                        if interviewToReschedule != nil {
                            DatePicker("review.mail.new.time".localized, selection: $rescheduleStart)
                                .accessibilityIdentifier("tracker.mail.reschedule.time")
                        }
                    }
                }
                Section("mail.pending.match".localized) {
                    Picker("mail.pending.application".localized, selection: $selectedJobID) {
                        Text("mail.pending.create.new".localized).tag(UUID?.none)
                        ForEach(dataManager.jobs.filter { !$0.isArchived }) { job in
                            Text("\(job.companyName) · \(job.position)").tag(UUID?.some(job.id))
                        }
                    }
                    .accessibilityIdentifier("tracker.mail.confirm.job")
                    if selectedJobID == nil {
                        TextField("mail.pending.company".localized, text: $company)
                            .focused($focusedField, equals: .company)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .position }
                            .accessibilityIdentifier("tracker.mail.confirm.company")
                        TextField("mail.pending.position".localized, text: $position)
                            .focused($focusedField, equals: .position)
                            .submitLabel(.done)
                            .onSubmit { focusedField = nil }
                            .accessibilityIdentifier("tracker.mail.confirm.position")
                    }
                }
                if let original = manager.messages.first(where: {
                    $0.connectionID == candidate.mailConnectionID && $0.message.immutableMessageID == candidate.immutableMessageID
                }) {
                    Section {
                        NavigationLink("mail.local.original".localized) { MailMessageDetailView(item: original) }
                    }
                }
                if candidate.isHighRisk {
                    Section { Label("mail.pending.high.risk".localized, systemImage: "exclamationmark.triangle.fill").foregroundColor(.red) }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(TrackerLayout.canvas)
            .safeAreaInset(edge: .top, spacing: 0) {
                TrackerSheetHeader(title: "mail.pending.confirm".localized) { dismiss() }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focusedField == nil {
                    VStack(spacing: 4) {
                        TrackerFormAction(title: "tracker.design.mail.confirm".localized, action: save)
                            .accessibilityIdentifier("tracker.mail.confirm.save")
                            .disabled(selectedJobID == nil && (company.trimmingCharacters(in: .whitespaces).isEmpty || position.trimmingCharacters(in: .whitespaces).isEmpty))
                        Button("mail.pending.ignore".localized) {
                            if manager.ignoreCandidate(id: candidate.id, notJobMail: false) { dismiss() }
                            else { saveFailed = true }
                        }
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                        .accessibilityIdentifier("tracker.mail.confirm.ignore")
                    }
                    .padding(.horizontal, TrackerLayout.inset).padding(.vertical, 6)
                    .background(TrackerLayout.canvas)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("common.done".localized) { focusedField = nil }
                        .accessibilityIdentifier("tracker.mail.confirm.keyboard.done")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .presentationDragIndicator(.visible)
            .onAppear {
                if eventType == .interviewRescheduled, candidate.suggestedDueAt != nil, eligibleInterviews.count == 1 {
                    rescheduleInterviewID = eligibleInterviews.first?.id
                }
            }
            .onChange(of: selectedJobID) { _ in rescheduleInterviewID = nil }
            .alert("common.error".localized, isPresented: $saveFailed) {
                Button("common.ok".localized, role: .cancel) {}
            } message: { Text("mail.pending.save.failed".localized) }
            .alert("pro.jobs.limit.title".localized, isPresented: $showingLimit) {
                Button("pro.upgrade".localized) { showingUpgrade = true }
                Button("common.cancel".localized, role: .cancel) {}
            } message: { Text(LocalizedStrings.upgradePromptMessageJob.localized) }
            .sheet(isPresented: $showingUpgrade) { ProUpgradeSheet() }
        }
    }

    private func save() {
        if selectedJobID == nil && !dataManager.canAddNewJob() {
            showingLimit = true
            return
        }
        if dataManager.acceptMailCandidate(candidate.id, selectedJobID: selectedJobID, company: company, position: position,
                                           eventType: eventType, useSuggestedJob: false,
                                           rescheduleInterviewID: interviewToReschedule?.id,
                                           rescheduleStart: interviewToReschedule == nil ? nil : rescheduleStart) {
            dismiss()
        } else { saveFailed = true }
    }

    private func scheduleTime(_ title: String, day: Date, time: String, highlighted: Bool = false, dayVisible: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(TrackerLayout.label)
            if dayVisible { Text(day.formatted(date: .abbreviated, time: .omitted)).font(.caption) }
            Text(time).font(.title2.bold()).monospacedDigit()
                .foregroundStyle(highlighted ? TrackerLayout.blue : TrackerLayout.label)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .background(highlighted ? TrackerLayout.panel : TrackerLayout.control, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(TrackerLayout.divider))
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
    @State private var showsJobMailOnly = true
    @State private var importingLocalMail = false
    @State private var selectedCandidate: PendingMailCandidate?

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
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if TrackerFeatureFlags.emailConnections, let synced = manager.connections.compactMap(\.lastSyncAt).max() {
                    Text("review.mail.synced".localized + " " + synced.formatted(date: .omitted, time: .shortened))
                        .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(TrackerLayout.label)
                        .padding(.top, 8).padding(.bottom, -13)
                }
                TrackerHeader(title: "mail.tab".localized) {
                    HStack(spacing: 5) {
                        TrackerIconButton(symbol: showsSearch ? "xmark" : "magnifyingglass", title: "mail.search".localized) {
                            showsSearch.toggle()
                            if !showsSearch { searchText = "" }
                        }
                        if TrackerFeatureFlags.emailConnections {
                            TrackerIconButton(symbol: "arrow.clockwise", title: "mail.connections.sync.now".localized) {
                                Task { await manager.syncAll(jobs: dataManager.jobs) }
                            }
                            .disabled(manager.isSyncing || manager.connections.isEmpty)
                            NavigationLink { MailConnectionsView(showsMailEntry: false) } label: {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundStyle(TrackerLayout.blue)
                                    .frame(width: 44, height: 44)
                                    .background(TrackerLayout.control, in: RoundedRectangle(cornerRadius: 12))
                                    .accessibilityLabel("mail.connections.title".localized)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("tracker.mail.connections")
                        }
                    }
                }
                if let candidate = manager.pendingCandidates.first {
                    pendingCard(candidate)
                } else {
                    NavigationLink {
                        PendingMailCandidatesView()
                    } label: {
                        Label("mail.pending.empty".localized, systemImage: "checkmark.circle")
                            .font(.footnote).foregroundStyle(TrackerLayout.label)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tracker.mail.pending")
                }
                TrackerSectionHeading(title: "tracker.design.mail.inbox".localized) {
                    Button { importingLocalMail = true } label: {
                        Text("mail.local.import".localized).font(.footnote.weight(.semibold)).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("tracker.mail.import")
                }
                .padding(.top, 10)
                if showsSearch {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(TrackerLayout.label)
                        TextField("mail.search".localized, text: $searchText)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(TrackerLayout.control, in: RoundedRectangle(cornerRadius: 10))
                }
                JobSearchSections(options: [true, false], selection: $showsJobMailOnly,
                                  title: { ($0 ? "mail.filter.job" : "mail.filter.all").localized })
                if let error = manager.lastError {
                    Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                        .font(.subheadline).foregroundStyle(.red)
                    if TrackerFeatureFlags.emailConnections {
                        if !manager.connections.isEmpty {
                            Button("mail.connections.sync.now".localized) {
                                Task { await manager.syncAll(jobs: dataManager.jobs) }
                            }
                            .disabled(manager.isSyncing)
                        }
                        NavigationLink("mail.connections.title".localized) { MailConnectionsView(showsMailEntry: false) }
                    }
                }

                if visibleMessages.isEmpty {
                    emptyInbox
                } else {
                    VStack(spacing: 0) {
                        ForEach(visibleMessages) { item in
                            NavigationLink { MailMessageDetailView(item: item) } label: {
                                TrackerRow(title: senderName(item.message.sender),
                                           symbol: "envelope",
                                           subtitle: item.message.subject.isEmpty ? "mail.inbox.no.subject".localized : item.message.subject,
                                           value: item.message.receivedAt.formatted(date: .abbreviated, time: .omitted),
                                           showsDivider: item.id != visibleMessages.last?.id)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 11)
                    .modifier(TrackerPaper())
                }
            }
            .padding(.horizontal, TrackerLayout.inset)
            .padding(.bottom, 16)
        }
        .background(TrackerLayout.canvas)
        .sheet(isPresented: $importingLocalMail) {
            LocalMailImportView().environmentObject(dataManager)
        }
        .sheet(item: $selectedCandidate) { candidate in
            CandidateConfirmationView(candidate: candidate).environmentObject(dataManager)
        }
        .refreshable { await manager.syncAll(jobs: dataManager.jobs) }
        .task { await manager.syncAll(jobs: dataManager.jobs) }
    }

    private func pendingCard(_ candidate: PendingMailCandidate) -> some View {
        let reschedule = candidate.suggestedEventType == .interviewRescheduled
        let original = suggestedInterview(for: candidate)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                NavigationLink {
                    PendingMailCandidatesView()
                } label: {
                    Label(String(format: "mail.pending.card.count".localized, manager.pendingCandidates.count), systemImage: "chevron.right")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(TrackerLayout.panel, in: RoundedRectangle(cornerRadius: 8))
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tracker.mail.pending")
                Spacer()
                Image(systemName: reschedule ? "calendar.badge.clock" : "envelope")
                    .font(.title3)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(TrackerLayout.blue)
            Text(reschedule ? "review.mail.reschedule.title".localized
                 : candidate.suggestedEventType?.displayName ?? "mail.pending.title".localized)
                .font(.title2.bold()).foregroundStyle(TrackerLayout.ink)
            Text([candidate.suggestedCompany ?? candidate.senderDisplay,
                  candidate.suggestedPosition ?? candidate.subjectDisplay].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(TrackerLayout.label)
            if let due = candidate.suggestedDueAt {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { comparison(original: original, due: due) }
                    VStack(alignment: .leading, spacing: 6) { comparison(original: original, due: due) }
                }
            }
            TrackerFormAction(title: "tracker.design.mail.review".localized) { selectedCandidate = candidate }
                .accessibilityIdentifier("tracker.mail.candidate")
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [TrackerLayout.panel, TrackerLayout.paper],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(TrackerLayout.divider))
    }

    @ViewBuilder private func comparison(original: Interview?, due: Date) -> some View {
        if let original {
            Text(original.startTime).font(.title3.weight(.medium)).monospacedDigit().strikethrough()
                .foregroundStyle(TrackerLayout.label)
                .accessibilityLabel("review.mail.original.time".localized + " " + original.startTime)
            Image(systemName: "arrow.right").font(.footnote.weight(.semibold)).foregroundStyle(TrackerLayout.blue)
                .accessibilityHidden(true)
        }
        Text(due.formatted(date: .omitted, time: .shortened))
            .font(.largeTitle.bold()).monospacedDigit().foregroundStyle(TrackerLayout.blue)
            .accessibilityLabel("review.mail.new.time".localized + " " + due.formatted(date: .abbreviated, time: .shortened))
    }

    private func suggestedInterview(for candidate: PendingMailCandidate) -> Interview? {
        guard candidate.suggestedEventType == .interviewRescheduled, let job = candidate.suggestedApplicationID else { return nil }
        let matches = dataManager.getInterviews(forJobId: job)
            .filter { $0.status == .scheduled || $0.status == .rescheduled }
        return matches.count == 1 ? matches.first : nil
    }

    private var emptyInbox: some View {
        VStack(spacing: 12) {
            if !searchText.isEmpty || (showsJobMailOnly && !manager.messages.isEmpty) {
                JoJoIllustration(pose: .search, size: 120)
                Text("mail.search.empty".localized).font(.headline)
                Button("mail.filter.clear".localized) { searchText = ""; showsJobMailOnly = false }
            } else if manager.isSyncing {
                ProgressView("mail.sync.syncing".localized)
            } else if manager.lastError == nil {
                JoJoIllustration(pose: .rest, size: 120)
                Text("mail.inbox.empty".localized).font(.headline)
                Text(TrackerFeatureFlags.emailConnections
                     ? (manager.connections.isEmpty ? "mail.empty.connect" : "mail.inbox.empty.detail").localized
                     : "mail.local.inbox.hint".localized)
                    .font(.subheadline).foregroundStyle(TrackerLayout.label)
                Button("mail.local.import".localized) { importingLocalMail = true }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("tracker.mail.import.empty")
                if TrackerFeatureFlags.emailConnections {
                    NavigationLink("mail.connections.connect".localized) { MailConnectionsView(showsMailEntry: false) }
                }
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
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

    var body: some View {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.message.subject.isEmpty ? "mail.inbox.no.subject".localized : item.message.subject)
                    .font(.title3).bold()
                    .accessibilityIdentifier("tracker.mail.original.subject")
                Text(item.message.sender).font(.subheadline).foregroundColor(Color.secondaryText)
                Text(item.message.receivedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundColor(Color.secondaryText)
            }
            .padding()
            Divider()
            if let html = item.message.bodyHTML, !html.isEmpty {
                MailHTMLContentView(html: html).frame(minHeight: 400)
            } else {
                    Text(MailMIME.normalizedText(item.message.bodyText).isEmpty
                         ? "mail.inbox.no.body".localized : MailMIME.normalizedText(item.message.bodyText))
                        .font(.body).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled).padding()
                        .accessibilityIdentifier("tracker.mail.original.body")
            }
          }
        }
        .navigationTitle("mail.tab".localized)
        .navigationBarTitleDisplayMode(.inline)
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

private struct LocalMailImportView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var sender = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var receivedAt = Date()
    @State private var message: String?
    @State private var discarding = false

    private var changed: Bool { !sender.isEmpty || !subject.isEmpty || !bodyText.isEmpty }
    private var valid: Bool {
        [sender, subject, bodyText].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        TrackerSheetForm(title: "mail.local.import".localized, cancelIdentifier: "tracker.mail.form.cancel") {
            if changed { discarding = true } else { dismiss() }
        } fields: {
            TrackerFormField(title: "mail.local.sender".localized) {
                TextField("mail.local.sender".localized, text: $sender)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("tracker.mail.form.sender")
            }
            TrackerFormField(title: "mail.local.subject".localized) {
                TextField("mail.local.subject".localized, text: $subject)
                    .accessibilityIdentifier("tracker.mail.form.subject")
            }
            TrackerFormField(title: "mail.local.body".localized) {
                TextEditor(text: $bodyText)
                    .frame(minHeight: 104)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("mail.local.body".localized)
                    .accessibilityIdentifier("tracker.mail.form.body")
            }
            if dynamicTypeSize.isAccessibilitySize {
                TrackerFormField(title: "mail.pending.received".localized) {
                    VStack(alignment: .leading, spacing: 8) {
                        AccessibleDatePicker(title: "jojo.interview.day".localized, selection: $receivedAt, components: .date)
                        AccessibleDatePicker(title: "interview.detail.time.label".localized, selection: $receivedAt, components: .hourAndMinute)
                    }
                }
            } else {
                DatePicker("mail.pending.received".localized, selection: $receivedAt)
            }
            Text("mail.local.explanation".localized)
                .font(.footnote).foregroundStyle(TrackerLayout.label)
            Text("mail.local.backup.boundary".localized)
                .font(.footnote).foregroundStyle(TrackerLayout.label)
        } footer: {
            TrackerFormAction(title: "mail.local.review".localized, action: save)
                .disabled(!valid).accessibilityIdentifier("tracker.mail.form.save")
        }
        .interactiveDismissDisabled(changed)
        .confirmationDialog("jojo.resume.discard.title".localized, isPresented: $discarding, titleVisibility: .visible) {
            Button("jojo.resume.discard".localized, role: .destructive) { dismiss() }
                .accessibilityIdentifier("tracker.mail.form.discard")
            Button("common.cancel".localized, role: .cancel) {}
        }
        .alert("common.error".localized, isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("common.ok".localized, role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private func save() {
        do {
            try MailTrackingManager.shared.importLocalMail(sender: sender, subject: subject, body: bodyText,
                receivedAt: receivedAt, jobs: dataManager.jobs)
            dismiss()
        } catch { message = error.localizedDescription }
    }
}

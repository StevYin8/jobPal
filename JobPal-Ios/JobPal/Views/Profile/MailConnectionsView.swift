import SwiftUI

struct MailConnectionsView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = MailTrackingManager.shared
    private let showsMailEntry: Bool
    @State private var selectedIMAPProvider: MailProvider?
    @State private var disconnectingConnection: MailConnection?
    @State private var isWorking = false
    @State private var errorMessage: String?

    init(showsMailEntry: Bool = true) {
        self.showsMailEntry = showsMailEntry
    }

    var body: some View {
        List {
            if !manager.connections.isEmpty {
                if showsMailEntry {
                    Section {
                        Button {
                            NavigationCoordinator.shared.selectedTab = NavigationCoordinator.mailTab
                        } label: {
                            Label("mail.open".localized, systemImage: "envelope")
                        }
                    }
                }
                Section("mail.connections.connected".localized) {
                    ForEach(manager.connections) { connection in
                        connectionRow(connection)
                    }
                }
            }

            Section("mail.connections.providers".localized) {
                ForEach(MailProvider.allCases.filter { $0 != .local }) { provider in
                    providerRow(provider)
                }
            }

        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(TrackerLayout.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            TrackerChildHeader(title: "mail.connections.title".localized, back: { dismiss() }) {}
                .padding(.horizontal, TrackerLayout.inset)
                .background(TrackerLayout.canvas)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedIMAPProvider) { provider in
            IMAPAuthorizationView(provider: provider) { email, code in
                await connectIMAP(provider: provider, email: email, code: code)
            }
        }
        .alert("mail.connections.disconnect.title".localized, isPresented: Binding(
            get: { disconnectingConnection != nil },
            set: { if !$0 { disconnectingConnection = nil } }
        )) {
            Button("common.cancel".localized, role: .cancel) { disconnectingConnection = nil }
            Button("mail.connections.disconnect".localized, role: .destructive) {
                guard let connection = disconnectingConnection else { return }
                Task { await manager.disconnect(connectionID: connection.id) }
                disconnectingConnection = nil
            }
        } message: {
            Text(disconnectingConnection?.provider.isOAuth == true ? "mail.connections.disconnect.oauth.message".localized : "mail.connections.disconnect.imap.message".localized)
        }
        .alert("common.error".localized, isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) { Button("common.ok".localized) { errorMessage = nil } } message: { Text(errorMessage ?? "") }
    }

    private func connectionRow(_ connection: MailConnection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: providerIcon(connection.provider))
                    .foregroundColor(.accentColor)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(connection.provider.displayName).font(.headline)
                    Text(connection.displayEmail).font(.caption).foregroundColor(Color.secondaryText)
                    Text(String(format: "mail.inbox.cached.count".localized,
                                manager.messages.filter { $0.connectionID == connection.id }.count))
                        .font(.caption2).foregroundColor(Color.secondaryText)
                }
                Spacer()
                Text(syncStatus(connection))
                    .font(.caption)
                    .foregroundColor(connection.lastSyncResult == .failed || connection.lastSyncResult == .needsReauth ? .red : .secondary)
            }
            if let error = connection.lastErrorCode {
                Text(error.localizedDescription).font(.caption).foregroundColor(.red)
            }
            if connection.provider == .microsoft && TrackerFeatureFlags.releaseCAdvancedOrganization {
                Toggle("mail.connections.outlook.archive".localized, isOn: Binding(
                    get: { connection.outlookFolderCursors.contains { $0.wellKnownName == "archive" } },
                    set: { manager.setOutlookArchiveTracking($0, connectionID: connection.id) }
                ))
                .font(.subheadline)
            }
            HStack {
                Button(connection.isPaused ? "mail.connections.resume".localized : "mail.connections.pause".localized) {
                    manager.setPaused(!connection.isPaused, connectionID: connection.id)
                }
                .buttonStyle(.bordered)
                Button("mail.connections.sync.now".localized) {
                    Task { await manager.sync(connectionID: connection.id, jobs: dataManager.jobs) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(connection.isPaused || manager.isSyncing)
                Spacer()
                Button(role: .destructive) { disconnectingConnection = connection } label: { Image(systemName: "trash") }
                    .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 6)
    }

    private func providerRow(_ provider: MailProvider) -> some View {
        Button {
            guard TrackerFeatureFlags.isMailProviderEnabled(provider) else {
                errorMessage = MailConnectionErrorCode.configurationMissing.localizedDescription
                return
            }
            if provider.isOAuth { Task { await connectOAuth(provider) } }
            else { selectedIMAPProvider = provider }
        } label: {
            TrackerRow(title: provider.displayName, symbol: providerIcon(provider),
                       subtitle: (provider.isOAuth ? "mail.connections.oauth.subtitle" : "mail.connections.imap.subtitle").localized,
                       value: TrackerFeatureFlags.isMailProviderEnabled(provider) ? nil : MailConnectionErrorCode.configurationMissing.localizedDescription)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tracker.mail.provider.\(provider.rawValue)")
        .disabled(isWorking || manager.connections.count >= manager.maximumConnections)
    }

    private func connectOAuth(_ provider: MailProvider) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await manager.connectOAuth(provider: provider)
            if let connection = manager.connections.last {
                await manager.sync(connectionID: connection.id, jobs: dataManager.jobs)
            }
        } catch let error as MailConnectionErrorCode { errorMessage = error.localizedDescription }
        catch { errorMessage = MailConnectionErrorCode.unknown.localizedDescription }
    }

    private func connectIMAP(provider: MailProvider, email: String, code: String) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            try await manager.connectIMAP(provider: provider, email: email, authorizationCode: code, confirmedDedicatedCode: true)
            if let connection = manager.connections.last {
                await manager.sync(connectionID: connection.id, jobs: dataManager.jobs)
            }
            return true
        } catch { return false }
    }

    private func syncStatus(_ connection: MailConnection) -> String {
        switch connection.lastSyncResult {
        case .idle, .pausedForPaywall: return "mail.sync.idle".localized
        case .syncing: return "mail.sync.syncing".localized
        case .success: return connection.lastSyncAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "mail.sync.success".localized
        case .needsReauth: return "mail.sync.reauth".localized
        case .failed: return "mail.sync.failed".localized
        }
    }

    private func providerIcon(_ provider: MailProvider) -> String {
        switch provider { case .local: return "doc.text"; case .gmail: return "envelope.badge"; case .microsoft: return "envelope"; case .qq: return "q.circle"; case .netease163: return "number.circle" }
    }
}

private struct IMAPAuthorizationView: View {
    var provider: MailProvider
    var onConnect: (String, String) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var authorizationCode = ""
    @State private var confirmed = false
    @State private var isConnecting = false
    @State private var connectionFailed = false

    var body: some View {
        TrackerSheetForm(title: "mail.imap.authorization.title".localized,
                         cancelIdentifier: "tracker.mail.imap.cancel") {
            if !isConnecting { dismiss() }
        } fields: {
            TrackerFormField(title: "mail.imap.email".localized) {
                TextField("mail.imap.email".localized, text: $email)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .accessibilityIdentifier("tracker.mail.imap.email")
            }
            if let host = ProviderConfig.bundled[provider]?.imapHost {
                TrackerFormField(title: "mail.imap.server".localized) {
                    Text(host).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("mail.imap.server".localized)
                        .accessibilityValue(host)
                        .accessibilityIdentifier("tracker.mail.imap.server")
                }
            }
            TrackerFormField(title: "mail.imap.authorization.code".localized) {
                SecureField("mail.imap.authorization.code".localized, text: $authorizationCode)
                    .accessibilityIdentifier("tracker.mail.imap.code")
            }
            Text("mail.imap.explanation".localized).font(.footnote).foregroundStyle(TrackerLayout.label)
            if let url = ProviderConfig.bundled[provider]?.authorizationHelpURL {
                Link("mail.imap.help".localized, destination: url)
                    .font(.footnote)
            }
            Toggle("mail.imap.confirm.dedicated".localized, isOn: $confirmed)
                .accessibilityIdentifier("tracker.mail.imap.confirm")
            Text("mail.imap.revocation.notice".localized).font(.footnote).foregroundStyle(TrackerLayout.label)
            if connectionFailed {
                Text(MailTrackingManager.shared.lastError?.localizedDescription ?? MailConnectionErrorCode.invalidAuthorizationCode.localizedDescription)
                    .foregroundStyle(.red).font(.footnote)
            }
        } footer: {
            if isConnecting { ProgressView() }
            TrackerFormAction(title: "mail.imap.verify.connect".localized, action: connect)
                .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          authorizationCode.isEmpty || !confirmed || isConnecting)
                .accessibilityIdentifier("tracker.mail.imap.connect")
        }
        .presentationDetents([.fraction(0.72), .large])
        .interactiveDismissDisabled(isConnecting)
    }

    private func connect() {
        isConnecting = true
        connectionFailed = false
        Task {
            defer { isConnecting = false }
            if await onConnect(email.trimmingCharacters(in: .whitespacesAndNewlines), authorizationCode) {
                dismiss()
            } else { connectionFailed = true }
        }
    }
}

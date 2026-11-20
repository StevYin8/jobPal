import SwiftUI

struct MailConnectionsView: View {
    @EnvironmentObject private var dataManager: DataManager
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
            MailStorageRecoverySection()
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
                ForEach(MailProvider.allCases.filter { $0 != .localFile }) { provider in
                    providerRow(provider)
                        .disabled(manager.hasStorageReadFailure)
                }
            }

        }
        .navigationTitle("mail.connections.title".localized)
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
            get: { errorMessage != nil || manager.connectionActionError != nil },
            set: { if !$0 { errorMessage = nil; manager.dismissConnectionActionError() } }
        )) {
            Button("common.ok".localized) { errorMessage = nil; manager.dismissConnectionActionError() }
        } message: { Text(errorMessage ?? manager.connectionActionError ?? "") }
    }

    private func connectionRow(_ connection: MailConnection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: providerIcon(connection.provider))
                    .foregroundColor(.accentColor)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(connection.provider.displayName).font(.headline)
                    Text(connection.displayEmail).font(.caption).foregroundColor(.secondary)
                    Text(String(format: "mail.inbox.cached.count".localized,
                                manager.messages.filter { $0.connectionID == connection.id }.count))
                        .font(.caption2).foregroundColor(.secondary)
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
                .disabled(connection.lastSyncResult == .disconnecting || manager.hasStorageReadFailure)
            }
            if connection.lastSyncResult == .disconnecting {
                Button("mail.connections.disconnect.retry".localized) {
                    Task { await manager.disconnect(connectionID: connection.id) }
                }
                .disabled(manager.isDisconnecting(connection.id) || manager.hasStorageReadFailure)
            } else {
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
            .disabled(manager.hasStorageReadFailure)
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
            HStack(spacing: 12) {
                Image(systemName: providerIcon(provider)).frame(width: 28).foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.displayName).foregroundColor(.primary)
                    Text(provider.isOAuth ? "mail.connections.oauth.subtitle".localized : "mail.connections.imap.subtitle".localized)
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if !TrackerFeatureFlags.isMailProviderEnabled(provider) {
                    Text(MailConnectionErrorCode.configurationMissing.localizedDescription).font(.caption2).foregroundColor(.orange)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }
        }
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
        if manager.isDisconnecting(connection.id) { return "mail.connections.disconnect.working".localized }
        switch connection.lastSyncResult {
        case .idle, .pausedForPaywall: return "mail.sync.idle".localized
        case .syncing: return "mail.sync.syncing".localized
        case .success: return connection.lastSyncAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "mail.sync.success".localized
        case .needsReauth: return "mail.sync.reauth".localized
        case .failed: return "mail.sync.failed".localized
        case .disconnecting: return "mail.connections.disconnect.pending".localized
        }
    }

    private func providerIcon(_ provider: MailProvider) -> String {
        switch provider { case .gmail: return "envelope.badge"; case .microsoft: return "envelope"; case .qq: return "q.circle"; case .netease163: return "number.circle"; case .localFile: return "doc.text" }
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
        NavigationView {
            Form {
                Section {
                    Text("mail.imap.explanation".localized).font(.footnote)
                    if let url = ProviderConfig.bundled[provider]?.authorizationHelpURL {
                        Link("mail.imap.help".localized, destination: url)
                    }
                    if connectionFailed {
                        Text(MailTrackingManager.shared.lastError?.localizedDescription ?? MailConnectionErrorCode.invalidAuthorizationCode.localizedDescription)
                            .foregroundColor(.red).font(.footnote)
                    }
                }
                Section {
                    TextField("mail.imap.email".localized, text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    SecureField("mail.imap.authorization.code".localized, text: $authorizationCode)
                    Toggle("mail.imap.confirm.dedicated".localized, isOn: $confirmed)
                }
                Section { Text("mail.imap.revocation.notice".localized).font(.footnote).foregroundColor(.secondary) }
            }
            .interactiveDismissDisabled(isConnecting)
            .navigationTitle(provider.displayName)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { dismiss() }.disabled(isConnecting) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("mail.connections.connect".localized) {
                        Task {
                            isConnecting = true
                            if await onConnect(email, authorizationCode) { dismiss() } else { connectionFailed = true }
                            isConnecting = false
                        }
                    }
                    .disabled(email.isEmpty || authorizationCode.isEmpty || !confirmed || isConnecting)
                }
            }
        }
    }
}

import SwiftUI

struct MailConnectionsView: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.openURL) private var openURL
    @ObservedObject private var manager = MailTrackingManager.shared
    @State private var selectedIMAPProvider: MailProvider?
    @State private var disconnectingConnection: MailConnection?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var disconnectNotice: DisconnectNotice?
    @State private var selectedLookbackDays = 90

    private struct DisconnectNotice: Identifiable {
        let id = UUID()
        var message: String
        var securityURL: URL?
    }

    var body: some View {
        List {
            Section {
                Text("mail.connections.privacy".localized)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            if !manager.connections.isEmpty {
                Section("mail.connections.connected".localized) {
                    ForEach(manager.connections) { connection in
                        connectionRow(connection)
                    }
                }
            }

            Section("mail.connections.providers".localized) {
                ForEach(MailProvider.allCases) { provider in
                    providerRow(provider)
                }
            }

            if dataManager.isSubscriptionActive {
                Section("mail.connections.lookback.title".localized) {
                    Picker("mail.connections.lookback.label".localized, selection: $selectedLookbackDays) {
                        ForEach([30, 90, 180], id: \.self) { days in
                            Text(String(format: "mail.connections.lookback.days".localized, days)).tag(days)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }

            if !dataManager.isSubscriptionActive {
                Section {
                    Text("mail.connections.free.preview".localized)
                        .font(.footnote)
                        .foregroundColor(.secondary)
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
            Button("mail.connections.disconnect.keep.events".localized, role: .destructive) {
                guard let connection = disconnectingConnection else { return }
                Task { await performDisconnect(connection, deleteEvents: false) }
                disconnectingConnection = nil
            }
            if let connection = disconnectingConnection,
               dataManager.confirmedMailEventCount(sourceLineageID: connection.sourceLineageID) > 0 {
                Button("mail.connections.disconnect.delete.events".localized, role: .destructive) {
                    Task { await performDisconnect(connection, deleteEvents: true) }
                    disconnectingConnection = nil
                }
            }
        } message: {
            if let connection = disconnectingConnection {
                let count = dataManager.confirmedMailEventCount(sourceLineageID: connection.sourceLineageID)
                Text(String(format: connection.provider.isOAuth ? "mail.connections.disconnect.oauth.message".localized : "mail.connections.disconnect.imap.message".localized, count))
            }
        }
        .alert(item: $disconnectNotice) { notice in
            if let url = notice.securityURL {
                return Alert(
                    title: Text("mail.connections.disconnect.complete".localized),
                    message: Text(notice.message),
                    primaryButton: .default(Text("mail.connections.open.security".localized)) { openURL(url) },
                    secondaryButton: .cancel(Text("common.ok".localized))
                )
            }
            return Alert(
                title: Text("mail.connections.disconnect.complete".localized),
                message: Text(notice.message),
                dismissButton: .default(Text("common.ok".localized))
            )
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
                    Text(connection.displayEmail).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Text(syncStatus(connection))
                    .font(.caption)
                    .foregroundColor(connection.lastSyncResult == .failed || connection.lastSyncResult == .needsReauth ? .red : .secondary)
            }
            if let error = connection.lastErrorCode {
                Text(error.localizedDescription).font(.caption).foregroundColor(.red)
            }
            if dataManager.isSubscriptionActive {
                Picker("mail.connections.lookback.label".localized, selection: Binding(
                    get: { connection.normalizedLookbackDays },
                    set: { manager.setLookbackDays($0, connectionID: connection.id) }
                )) {
                    ForEach([30, 90, 180], id: \.self) { days in
                        Text(String(format: "mail.connections.lookback.days".localized, days)).tag(days)
                    }
                }
                .pickerStyle(.menu)
                .font(.subheadline)
            }
            if connection.provider == .microsoft && dataManager.isSubscriptionActive && TrackerFeatureFlags.releaseCAdvancedOrganization {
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
                    Task { await manager.sync(connectionID: connection.id, jobs: dataManager.jobs, isPro: dataManager.isSubscriptionActive) }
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
        let availability = TrackerFeatureFlags.mailProviderAvailability(provider)
        return Button {
            guard availability == .available else {
                errorMessage = availability == .configurationMissing
                    ? MailConnectionErrorCode.configurationMissing.localizedDescription
                    : "mail.connections.provider.unavailable".localized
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
                if availability != .available {
                    Text(availability == .configurationMissing ? "mail.connections.setup.required".localized : "mail.connections.unavailable".localized)
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
            }
        }
        .disabled(isWorking || manager.connections.count >= manager.maximumConnections(isPro: dataManager.isSubscriptionActive))
    }

    private func connectOAuth(_ provider: MailProvider) async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await manager.connectOAuth(provider: provider, isPro: dataManager.isSubscriptionActive, lookbackDays: selectedLookbackDays)
            if let connection = manager.connections.last {
                await manager.sync(connectionID: connection.id, jobs: dataManager.jobs, isPro: dataManager.isSubscriptionActive)
            }
        } catch let error as MailConnectionErrorCode { errorMessage = error.localizedDescription }
        catch { errorMessage = MailConnectionErrorCode.unknown.localizedDescription }
    }

    private func connectIMAP(provider: MailProvider, email: String, code: String) async -> Bool {
        do {
            try await manager.connectIMAP(provider: provider, email: email, authorizationCode: code, confirmedDedicatedCode: true, isPro: dataManager.isSubscriptionActive, lookbackDays: selectedLookbackDays)
            if let connection = manager.connections.last {
                await manager.sync(connectionID: connection.id, jobs: dataManager.jobs, isPro: dataManager.isSubscriptionActive)
            }
            return true
        } catch let error as MailConnectionErrorCode { errorMessage = error.localizedDescription; return false }
        catch { errorMessage = MailConnectionErrorCode.unknown.localizedDescription; return false }
    }

    private func performDisconnect(_ connection: MailConnection, deleteEvents: Bool) async {
        let outcome = await manager.disconnect(connectionID: connection.id)
        guard outcome.localDataRemoved else {
            errorMessage = MailConnectionErrorCode.unknown.localizedDescription
            return
        }
        if deleteEvents {
            dataManager.deleteConfirmedMailEvents(sourceLineageID: connection.sourceLineageID)
        }
        let needsProviderAction = connection.credentialKind == .imapAuthorizationCode || outcome.providerRevoked == false
        disconnectNotice = DisconnectNotice(
            message: needsProviderAction ? "mail.connections.disconnect.manual.revoke".localized : "mail.connections.disconnect.success".localized,
            securityURL: needsProviderAction ? outcome.accountSecurityURL : nil
        )
    }

    private func syncStatus(_ connection: MailConnection) -> String {
        switch connection.lastSyncResult {
        case .idle: return "mail.sync.idle".localized
        case .syncing: return "mail.sync.syncing".localized
        case .success: return connection.lastSyncAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "mail.sync.success".localized
        case .pausedForPaywall: return "mail.sync.preview.complete".localized
        case .needsReauth: return "mail.sync.reauth".localized
        case .failed: return "mail.sync.failed".localized
        }
    }

    private func providerIcon(_ provider: MailProvider) -> String {
        switch provider { case .gmail: return "envelope.badge"; case .microsoft: return "envelope"; case .qq: return "q.circle"; case .netease163: return "number.circle" }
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

    var body: some View {
        NavigationView {
            Form {
                Section { Text("mail.imap.explanation".localized).font(.footnote) }
                Section {
                    TextField("mail.imap.email".localized, text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    SecureField("mail.imap.authorization.code".localized, text: $authorizationCode)
                    Toggle("mail.imap.confirm.dedicated".localized, isOn: $confirmed)
                }
                Section { Text("mail.imap.revocation.notice".localized).font(.footnote).foregroundColor(.secondary) }
            }
            .navigationTitle(provider.displayName)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel".localized) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("mail.connections.connect".localized) {
                        Task {
                            isConnecting = true
                            if await onConnect(email, authorizationCode) { dismiss() }
                            isConnecting = false
                        }
                    }
                    .disabled(email.isEmpty || authorizationCode.isEmpty || !confirmed || isConnecting)
                }
            }
        }
    }
}

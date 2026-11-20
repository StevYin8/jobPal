import Foundation
import Network

private final class OneShotGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !claimed else { return false }
        claimed = true
        return true
    }
}

struct MailSyncOutput {
    var messages: [MailMessageEnvelope]
    var connection: MailConnection
}

enum MailProviderSync {
    static func sync(_ connection: MailConnection) async throws -> MailSyncOutput {
        switch connection.provider {
        case .gmail:
            return try await GmailSyncClient.sync(connection)
        case .microsoft:
            return try await OutlookSyncClient.sync(connection)
        case .qq, .netease163:
            return try await IMAPSyncClient.sync(connection)
        case .localFile:
            throw MailConnectionErrorCode.configurationMissing
        }
    }

    static func validateIMAP(_ connection: MailConnection) async throws {
        try await IMAPSyncClient.validate(connection)
    }
}

private enum MailHTTP {
    static func data(for request: URLRequest, maximumRetries: Int = 3) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw MailConnectionErrorCode.serverUnavailable }
                if (200..<300).contains(http.statusCode) { return (data, http) }
                if http.statusCode == 401 { throw MailConnectionErrorCode.needsReauthorization }
                if http.statusCode == 403, String(data: data, encoding: .utf8)?.localizedCaseInsensitiveContains("policy") == true {
                    throw MailConnectionErrorCode.organizationPolicyBlocked
                }
                guard attempt < maximumRetries, http.statusCode == 429 || http.statusCode >= 500 else {
                    if http.statusCode == 429 { throw MailConnectionErrorCode.providerRateLimited }
                    throw MailConnectionErrorCode.serverUnavailable
                }
                let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
                try await Task.sleep(nanoseconds: UInt64((retryAfter ?? jitteredBackoff(attempt)) * 1_000_000_000))
                attempt += 1
            } catch let error as MailConnectionErrorCode {
                throw error
            } catch {
                guard attempt < maximumRetries else { throw MailConnectionErrorCode.networkUnavailable }
                try await Task.sleep(nanoseconds: UInt64(jitteredBackoff(attempt) * 1_000_000_000))
                attempt += 1
            }
        }
    }

    private static func jitteredBackoff(_ attempt: Int) -> TimeInterval {
        min(pow(2, Double(attempt)) + Double.random(in: 0...0.4), 8)
    }
}

private enum GmailSyncClient {
    private struct ListResponse: Decodable {
        struct MessageRef: Decodable { var id: String; var threadId: String? }
        var messages: [MessageRef]?
        var nextPageToken: String?
    }

    private struct HistoryResponse: Decodable {
        struct History: Decodable {
            struct Added: Decodable { var message: ListResponse.MessageRef }
            var messagesAdded: [Added]?
        }
        var history: [History]?
        var nextPageToken: String?
        var historyId: String?
    }

    private struct Profile: Decodable { var historyId: String }

    private struct GmailMessage: Decodable {
        struct Payload: Decodable {
            struct Header: Decodable { var name: String; var value: String }
            struct Body: Decodable { var data: String? }
            var mimeType: String?
            var headers: [Header]?
            var body: Body?
            var parts: [Payload]?
        }
        var id: String
        var threadId: String?
        var internalDate: String?
        var payload: Payload?
    }

    static func sync(_ input: MailConnection) async throws -> MailSyncOutput {
        var connection = input
        let credential = try await MailOAuthService.shared.refreshedCredential(for: connection)
        let messageIDs: [String]
        if let historyID = connection.gmailCursor?.historyID {
            do {
                let result = try await historyMessageIDs(startHistoryID: historyID, token: credential.accessToken)
                messageIDs = result.ids
                connection.gmailCursor?.historyID = result.latestHistoryID ?? historyID
            } catch MailConnectionErrorCode.cursorExpired {
                let history = try await profileHistoryID(token: credential.accessToken)
                messageIDs = try await initialMessageIDs(days: connection.normalizedLookbackDays, token: credential.accessToken)
                connection.gmailCursor?.lastFullScanAt = Date()
                connection.gmailCursor?.historyID = history
            }
        } else {
            let history = try await profileHistoryID(token: credential.accessToken)
            messageIDs = try await initialMessageIDs(days: connection.normalizedLookbackDays, token: credential.accessToken)
            connection.gmailCursor = connection.gmailCursor ?? OAuthCursor()
            connection.gmailCursor?.lastFullScanAt = Date()
            connection.gmailCursor?.historyID = history
        }
        var messages: [MailMessageEnvelope] = []
        for id in Array(Set(messageIDs)) {
            if let message = try await fetchMessage(id: id, token: credential.accessToken) { messages.append(message) }
        }
        return MailSyncOutput(messages: messages, connection: connection)
    }

    private static func initialMessageIDs(days: Int, token: String) async throws -> [String] {
        let cutoff = Int(Date().addingTimeInterval(TimeInterval(-days * 86_400)).timeIntervalSince1970)
        var ids: [String] = []
        for label in ["INBOX", "SPAM"] {
            var pageToken: String?
            repeat {
                var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages")!
                components.queryItems = [
                    URLQueryItem(name: "labelIds", value: label),
                    URLQueryItem(name: "q", value: "after:\(cutoff)"),
                    URLQueryItem(name: "maxResults", value: "100")
                ]
                if let pageToken { components.queryItems?.append(URLQueryItem(name: "pageToken", value: pageToken)) }
                var request = URLRequest(url: components.url!)
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                let (data, _) = try await MailHTTP.data(for: request)
                let response = try JSONDecoder().decode(ListResponse.self, from: data)
                ids.append(contentsOf: response.messages?.map(\.id) ?? [])
                pageToken = response.nextPageToken
            } while pageToken != nil
        }
        return ids
    }

    private static func historyMessageIDs(startHistoryID: String, token: String) async throws -> (ids: [String], latestHistoryID: String?) {
        var ids: [String] = []
        var pageToken: String?
        var latest: String?
        repeat {
            var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/history")!
            components.queryItems = [
                URLQueryItem(name: "startHistoryId", value: startHistoryID),
                URLQueryItem(name: "historyTypes", value: "messageAdded"),
                URLQueryItem(name: "maxResults", value: "100")
            ]
            if let pageToken { components.queryItems?.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            var request = URLRequest(url: components.url!)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            do {
                let (data, _) = try await MailHTTP.data(for: request, maximumRetries: 3)
                let response = try JSONDecoder().decode(HistoryResponse.self, from: data)
                ids.append(contentsOf: response.history?.flatMap { $0.messagesAdded ?? [] }.map { $0.message.id } ?? [])
                latest = response.historyId ?? latest
                pageToken = response.nextPageToken
            } catch MailConnectionErrorCode.serverUnavailable {
                // Gmail documents expired history cursors as HTTP 404. Confirm with a raw request once.
                let (_, response) = try await URLSession.shared.data(for: request)
                if (response as? HTTPURLResponse)?.statusCode == 404 { throw MailConnectionErrorCode.cursorExpired }
                throw MailConnectionErrorCode.serverUnavailable
            }
        } while pageToken != nil
        return (ids, latest)
    }

    private static func profileHistoryID(token: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/profile")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await MailHTTP.data(for: request)
        return try JSONDecoder().decode(Profile.self, from: data).historyId
    }

    private static func fetchMessage(id: String, token: String) async throws -> MailMessageEnvelope? {
        var components = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)")!
        components.queryItems = [URLQueryItem(name: "format", value: "full")]
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await MailHTTP.data(for: request)
        let value = try JSONDecoder().decode(GmailMessage.self, from: data)
        let headers = Dictionary((value.payload?.headers ?? []).map { ($0.name.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
        let body = bodyText(value.payload)
        let links = URLs(in: body)
        let milliseconds = Double(value.internalDate ?? "") ?? Date().timeIntervalSince1970 * 1000
        return MailMessageEnvelope(
            immutableMessageID: value.id,
            internetMessageID: headers["message-id"],
            threadID: value.threadId,
            sender: headers["from"] ?? "",
            subject: headers["subject"] ?? "",
            receivedAt: Date(timeIntervalSince1970: milliseconds / 1000),
            bodyText: body,
            links: links
        )
    }

    private static func bodyText(_ payload: GmailMessage.Payload?) -> String {
        guard let payload else { return "" }
        if payload.mimeType?.lowercased().hasPrefix("text/plain") == true,
           let encoded = payload.body?.data, let data = Data(base64URL: encoded),
           let text = String(data: data, encoding: .utf8) { return text }
        let childText = (payload.parts ?? []).map(bodyText).filter { !$0.isEmpty }
        if !childText.isEmpty { return childText.joined(separator: "\n") }
        if let encoded = payload.body?.data, let data = Data(base64URL: encoded), let text = String(data: data, encoding: .utf8) {
            return stripHTML(text)
        }
        return ""
    }
}

private enum OutlookSyncClient {
    private struct GraphResponse: Decodable {
        var value: [GraphMessage]
        var nextLink: URL?
        var deltaLink: URL?
        enum CodingKeys: String, CodingKey { case value; case nextLink = "@odata.nextLink"; case deltaLink = "@odata.deltaLink" }
    }

    private struct GraphMessage: Decodable {
        struct Sender: Decodable { struct Address: Decodable { var name: String?; var address: String? }; var emailAddress: Address }
        struct Body: Decodable { var contentType: String?; var content: String? }
        var id: String
        var internetMessageId: String?
        var conversationId: String?
        var subject: String?
        var from: Sender?
        var receivedDateTime: Date?
        var bodyPreview: String?
        var body: Body?
        var webLink: URL?
    }

    static func sync(_ input: MailConnection) async throws -> MailSyncOutput {
        var connection = input
        let credential = try await MailOAuthService.shared.refreshedCredential(for: connection)
        var allMessages: [MailMessageEnvelope] = []
        if connection.outlookFolderCursors.isEmpty {
            connection.outlookFolderCursors = [
                OutlookFolderCursor(folderStableID: "inbox", wellKnownName: "inbox"),
                OutlookFolderCursor(folderStableID: "junkemail", wellKnownName: "junkemail")
            ]
        }
        for index in connection.outlookFolderCursors.indices {
            let cursor = connection.outlookFolderCursors[index]
            let start = cursor.deltaLink.flatMap(URL.init(string:)) ?? initialDeltaURL(folder: cursor.wellKnownName)
            do {
                let result = try await fetchDelta(start: start, token: credential.accessToken, lookbackDays: cursor.deltaLink == nil ? connection.normalizedLookbackDays : nil)
                allMessages.append(contentsOf: result.messages)
                connection.outlookFolderCursors[index].deltaLink = result.deltaLink?.absoluteString
                if cursor.deltaLink == nil { connection.outlookFolderCursors[index].lastRebuildAt = Date() }
            } catch MailConnectionErrorCode.cursorExpired {
                let result = try await fetchDelta(start: initialDeltaURL(folder: cursor.wellKnownName), token: credential.accessToken, lookbackDays: connection.normalizedLookbackDays)
                allMessages.append(contentsOf: result.messages)
                connection.outlookFolderCursors[index].deltaLink = result.deltaLink?.absoluteString
                connection.outlookFolderCursors[index].lastRebuildAt = Date()
            }
        }
        return MailSyncOutput(messages: allMessages, connection: connection)
    }

    private static func initialDeltaURL(folder: String) -> URL {
        var components = URLComponents(string: "https://graph.microsoft.com/v1.0/me/mailFolders/\(folder)/messages/delta")!
        components.queryItems = [
            URLQueryItem(name: "$select", value: "id,internetMessageId,conversationId,subject,from,receivedDateTime,bodyPreview,body,webLink"),
            URLQueryItem(name: "$top", value: "100")
        ]
        return components.url!
    }

    private static func fetchDelta(start: URL, token: String, lookbackDays: Int?) async throws -> (messages: [MailMessageEnvelope], deltaLink: URL?) {
        var next: URL? = start
        var finalDelta: URL?
        var messages: [MailMessageEnvelope] = []
        let cutoff = lookbackDays.map { Date().addingTimeInterval(TimeInterval(-$0 * 86_400)) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        while let url = next {
            var request = URLRequest(url: url)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("IdType=\"ImmutableId\"", forHTTPHeaderField: "Prefer")
            do {
                let (data, _) = try await MailHTTP.data(for: request)
                let response = try decoder.decode(GraphResponse.self, from: data)
                messages.append(contentsOf: response.value.compactMap { message in
                    guard message.receivedDateTime != nil else { return nil }
                    guard cutoff == nil || (message.receivedDateTime ?? .distantPast) >= cutoff! else { return nil }
                    let body = message.body?.content.map { message.body?.contentType?.lowercased() == "html" ? stripHTML($0) : $0 } ?? message.bodyPreview ?? ""
                    return MailMessageEnvelope(
                        immutableMessageID: message.id,
                        internetMessageID: message.internetMessageId,
                        threadID: message.conversationId,
                        sender: message.from?.emailAddress.address ?? message.from?.emailAddress.name ?? "",
                        subject: message.subject ?? "",
                        receivedAt: message.receivedDateTime ?? Date(),
                        bodyText: body,
                        links: URLs(in: body) + [message.webLink].compactMap { $0 }
                    )
                })
                next = response.nextLink
                finalDelta = response.deltaLink ?? finalDelta
            } catch MailConnectionErrorCode.serverUnavailable {
                let (_, response) = try await URLSession.shared.data(for: request)
                if let statusCode = (response as? HTTPURLResponse)?.statusCode, [404, 410].contains(statusCode) {
                    throw MailConnectionErrorCode.cursorExpired
                }
                throw MailConnectionErrorCode.serverUnavailable
            }
        }
        return (messages, finalDelta)
    }
}

private enum IMAPSyncClient {
    static func validate(_ input: MailConnection) async throws {
        guard let config = ProviderConfig.bundled[input.provider], config.requiresTLS,
              let host = config.imapHost, let port = config.imapPort,
              let inbox = config.inboxFolderAliases.first else {
            throw MailConnectionErrorCode.configurationMissing
        }
        let credential = try SecureCredentialStore.shared.load(IMAPCredential.self, reference: input.keychainCredentialReference)
        let client = IMAPReadOnlySession(host: host, port: port)
        defer { Task { await client.disconnect() } }
        try await client.connect()
        try await client.authenticate(email: credential.email, authorizationCode: credential.authorizationCode)
        try await client.validateReadable(folder: inbox)
    }

    static func sync(_ input: MailConnection) async throws -> MailSyncOutput {
        guard let config = ProviderConfig.bundled[input.provider], config.requiresTLS,
              let host = config.imapHost, let port = config.imapPort else {
            throw MailConnectionErrorCode.configurationMissing
        }
        let credential = try SecureCredentialStore.shared.load(IMAPCredential.self, reference: input.keychainCredentialReference)
        let client = IMAPReadOnlySession(host: host, port: port)
        defer { Task { await client.disconnect() } }
        try await client.connect()
        try await client.authenticate(email: credential.email, authorizationCode: credential.authorizationCode)

        var connection = input
        var messages: [MailMessageEnvelope] = []
        // Try junk aliases in order; stop after the first readable junk mailbox.
        let folders = Array(config.inboxFolderAliases.prefix(1)) + config.junkFolderAliases
        for (index, folder) in folders.enumerated() {
            do {
                let previous = connection.imapFolderCursors.first(where: { $0.normalizedFolder == folder.lowercased() })
                let result = try await client.read(folder: folder, cursor: previous, lookbackDays: connection.normalizedLookbackDays)
                messages.append(contentsOf: result.messages)
                connection.imapFolderCursors.removeAll { $0.normalizedFolder == folder.lowercased() }
                connection.imapFolderCursors.append(result.cursor)
                if index > 0 { break }
            } catch IMAPReadOnlySession.SessionError.folderMissing {
                if index == 0 { throw MailConnectionErrorCode.imapNotEnabled }
                continue
            }
        }
        return MailSyncOutput(messages: messages, connection: connection)
    }
}

actor IMAPReadOnlySession {
    enum SessionError: Error { case notConnected, invalidResponse, folderMissing, authenticationFailed }

    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private var connection: NWConnection?
    private var tag = 0
    private var receiveBuffer = Data()

    init(host: String, port: UInt16) {
        self.host = NWEndpoint.Host(host)
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    func connect() async throws {
        let parameters = NWParameters.tls
        let connection = NWConnection(host: host, port: port, using: parameters)
        self.connection = connection
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = OneShotGate()
            let timeout = DispatchWorkItem {
                guard gate.claim() else { return }
                connection.cancel()
                continuation.resume(throwing: MailConnectionErrorCode.networkUnavailable)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard gate.claim() else { return }
                    timeout.cancel()
                    connection.stateUpdateHandler = nil
                    continuation.resume()
                case .failed:
                    guard gate.claim() else { return }
                    timeout.cancel()
                    connection.stateUpdateHandler = nil
                    continuation.resume(throwing: MailConnectionErrorCode.tlsTrustFailed)
                default: break
                }
            }
            connection.start(queue: DispatchQueue(label: "jobpal.imap.connection"))
        }
        let greeting = try await readLine()
        guard greeting.uppercased().hasPrefix("* OK") else { throw SessionError.invalidResponse }
    }

    func authenticate(email: String, authorizationCode: String) async throws {
        // LOGIN is sent only inside the certificate-validated TLS connection.
        guard !email.contains(where: { $0.isNewline || $0 == "\0" }),
              !authorizationCode.contains(where: { $0.isNewline || $0 == "\0" }) else {
            throw SessionError.authenticationFailed
        }
        let response = try await command("LOGIN \"\(escaped(email))\" \"\(escaped(authorizationCode))\"")
        guard response.completion.uppercased().contains(" OK") else { throw SessionError.authenticationFailed }
        // NetEase requires client identification before allowing mailbox reads.
        _ = try await command("ID (\"name\" \"JobPal\" \"version\" \"1.0\" \"vendor\" \"JobPal\")")
    }

    func validateReadable(folder: String) async throws {
        let examine = try await command("EXAMINE \"\(escaped(Self.encodedMailbox(folder)))\"")
        guard examine.completion.uppercased().contains(" OK") else {
            throw examine.completion.uppercased().contains("NO") ? SessionError.folderMissing : SessionError.invalidResponse
        }
    }

    func read(folder: String, cursor: IMAPFolderCursor?, lookbackDays: Int) async throws -> (messages: [MailMessageEnvelope], cursor: IMAPFolderCursor) {
        let examine = try await command("EXAMINE \"\(escaped(Self.encodedMailbox(folder)))\"")
        if examine.completion.uppercased().contains("NO") { throw SessionError.folderMissing }
        guard examine.completion.uppercased().contains(" OK") else { throw SessionError.invalidResponse }
        let uidValidity = captureUInt(#"\[UIDVALIDITY\s+(\d+)\]"#, in: examine.all) ?? 0
        let normalizedFolder = folder.lowercased()
        let cursorStillValid = cursor?.uidValidity == uidValidity && uidValidity != 0
        let search: String
        if cursorStillValid, let cursor { search = "UID SEARCH UID \(cursor.lastSeenUID + 1):*" }
        else {
            let date = Calendar.current.date(byAdding: .day, value: -lookbackDays, to: Date()) ?? Date()
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "dd-MMM-yyyy"
            search = "UID SEARCH SINCE \(formatter.string(from: date))"
        }
        let searchResponse = try await command(search)
        guard searchResponse.completion.uppercased().contains(" OK") else { throw SessionError.invalidResponse }
        let uids = Self.searchUIDs(searchResponse.all)
        var messages: [MailMessageEnvelope] = []
        for uid in uids.sorted() where !cursorStillValid || uid > (cursor?.lastSeenUID ?? 0) {
            let fetch = try await command("UID FETCH \(uid) (UID BODY.PEEK[])")
            guard fetch.completion.uppercased().contains(" OK"), let raw = fetch.literals.first else {
                throw SessionError.invalidResponse
            }
            messages.append(parseMessage(raw, uid: uid, folder: normalizedFolder, uidValidity: uidValidity))
        }
        let latestUID = max(cursorStillValid ? cursor?.lastSeenUID ?? 0 : 0, uids.max() ?? 0)
        return (messages, IMAPFolderCursor(normalizedFolder: normalizedFolder, uidValidity: uidValidity, lastSeenUID: latestUID, highestModSequence: captureUInt(#"\[HIGHESTMODSEQ\s+(\d+)\]"#, in: examine.all), lastRebuildAt: cursorStillValid ? cursor?.lastRebuildAt : Date()))
    }

    func disconnect() async {
        connection?.cancel()
        connection = nil
    }

    private func command(_ value: String) async throws -> (all: String, completion: String, literals: [Data]) {
        let verb = value.split(separator: " ").prefix(2).joined(separator: " ").uppercased()
        let allowed = ["LOGIN", "ID", "EXAMINE", "UID SEARCH", "UID FETCH", "LOGOUT"]
        guard allowed.contains(where: { verb.hasPrefix($0) || $0.hasPrefix(verb) }) else { throw SessionError.invalidResponse }
        guard let connection else { throw SessionError.notConnected }
        tag += 1
        let currentTag = String(format: "J%04d", tag)
        let data = Data("\(currentTag) \(value)\r\n".utf8)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
        var lines: [String] = []
        var literals: [Data] = []
        while true {
            let line = try await readLine()
            lines.append(line)
            if line.hasPrefix(currentTag + " ") {
                return (lines.joined(separator: "\r\n"), line, literals)
            }
            if line.hasPrefix("* BYE") { throw SessionError.notConnected }
            if let length = captureUInt(#"\{(\d+)\}$"#, in: line) {
                guard length <= 25 * 1024 * 1024 else { throw SessionError.invalidResponse }
                while receiveBuffer.count < Int(length) { try await receiveMore() }
                literals.append(Data(receiveBuffer.prefix(Int(length))))
                receiveBuffer.removeFirst(Int(length))
            }
        }
    }

    private func readLine() async throws -> String {
        while true {
            if let range = receiveBuffer.range(of: Data([13, 10])) {
                let line = String(decoding: receiveBuffer[..<range.lowerBound], as: UTF8.self)
                receiveBuffer.removeSubrange(..<range.upperBound)
                return line
            }
            guard receiveBuffer.count < 1_048_576 else { throw SessionError.invalidResponse }
            try await receiveMore()
        }
    }

    private func receiveMore() async throws {
        guard let connection else { throw SessionError.notConnected }
        let data = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            let gate = OneShotGate()
            let timeout = DispatchWorkItem {
                guard gate.claim() else { return }
                connection.cancel()
                continuation.resume(throwing: MailConnectionErrorCode.networkUnavailable)
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1_048_576) { data, _, complete, error in
                guard gate.claim() else { return }
                if let error { continuation.resume(throwing: error) }
                else if let data, !data.isEmpty { continuation.resume(returning: data) }
                else { continuation.resume(throwing: SessionError.notConnected) }
            }
        }
        receiveBuffer.append(data)
    }

    private func parseMessage(_ value: Data, uid: UInt64, folder: String, uidValidity: UInt64) -> MailMessageEnvelope {
        let parsed = MailMIME.body(value)
        let messageID = parsed.headers["message-id"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        let date = parsed.headers["date"].flatMap { formatter.date(from: $0) } ?? Date()
        return MailMessageEnvelope(
            immutableMessageID: messageID ?? "\(folder):\(uidValidity):\(uid)",
            internetMessageID: messageID,
            sender: MailMIME.decodeHeader(parsed.headers["from"] ?? ""),
            subject: MailMIME.decodeHeader(parsed.headers["subject"] ?? ""),
            receivedAt: date,
            bodyText: parsed.text,
            bodyHTML: MailMIME.htmlBody(value),
            links: URLs(in: parsed.text),
            folder: folder
        )
    }

    private func captureUInt(_ pattern: String, in value: String) -> UInt64? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: value) else { return nil }
        return UInt64(value[range])
    }

    static func searchUIDs(_ response: String) -> [UInt64] {
        response.components(separatedBy: "\r\n")
            .first(where: { $0.uppercased().hasPrefix("* SEARCH") })?
            .split(whereSeparator: { $0.isWhitespace }).dropFirst(2).compactMap { UInt64($0) } ?? []
    }

    // IMAP4rev1 mailbox names use modified UTF-7, including Chinese junk folders.
    static func encodedMailbox(_ value: String) -> String {
        var result = ""
        var pending = ""
        func flush() {
            guard !pending.isEmpty else { return }
            let encoded = Data(pending.utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 255)] })
                .base64EncodedString().replacingOccurrences(of: "/", with: ",")
                .replacingOccurrences(of: "=", with: "")
            result += "&" + encoded + "-"
            pending = ""
        }
        for scalar in value.unicodeScalars {
            if (0x20...0x7e).contains(scalar.value) {
                flush()
                result += scalar == "&" ? "&-" : String(scalar)
            } else { pending.unicodeScalars.append(scalar) }
        }
        flush()
        return result
    }

    private func escaped(_ value: String) -> String { value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
}

private func URLs(in text: String) -> [URL] {
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
    return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
}

private func stripHTML(_ value: String) -> String {
    MailMIME.readableHTML(value)
}

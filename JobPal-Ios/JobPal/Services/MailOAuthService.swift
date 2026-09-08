import Foundation
import AuthenticationServices
import Security
import UIKit

struct OAuthProviderSettings {
    var provider: MailProvider
    var clientID: String
    var redirectURI: String
    var authorizationEndpoint: URL
    var tokenEndpoint: URL
    var discoveryEndpoint: URL
    var scopes: [String]

    static func load(provider: MailProvider, bundle: Bundle = .main) throws -> OAuthProviderSettings {
        let prefix: String
        let authorization: String
        let token: String
        let discovery: String
        let scopes: [String]
        switch provider {
        case .gmail:
            prefix = "JOBPAL_GOOGLE"
            authorization = "https://accounts.google.com/o/oauth2/v2/auth"
            token = "https://oauth2.googleapis.com/token"
            discovery = "https://accounts.google.com/.well-known/openid-configuration"
            scopes = ["openid", "email", "https://www.googleapis.com/auth/gmail.readonly"]
        case .microsoft:
            prefix = "JOBPAL_MICROSOFT"
            authorization = "https://login.microsoftonline.com/common/oauth2/v2.0/authorize"
            token = "https://login.microsoftonline.com/common/oauth2/v2.0/token"
            discovery = "https://login.microsoftonline.com/common/v2.0/.well-known/openid-configuration"
            scopes = ["openid", "profile", "email", "offline_access", "User.Read", "Mail.Read"]
        default:
            throw MailConnectionErrorCode.configurationMissing
        }
        guard let clientID = bundle.object(forInfoDictionaryKey: "\(prefix)_CLIENT_ID") as? String,
              isConfigured(clientID),
              let redirectURI = bundle.object(forInfoDictionaryKey: "\(prefix)_REDIRECT_URI") as? String,
              isConfigured(redirectURI),
              let callbackScheme = URL(string: redirectURI)?.scheme?.lowercased(),
              registeredCallbackSchemes(in: bundle).contains(callbackScheme),
              let authorizationEndpoint = URL(string: authorization),
              let tokenEndpoint = URL(string: token),
              let discoveryEndpoint = URL(string: discovery) else {
            throw MailConnectionErrorCode.configurationMissing
        }
        return OAuthProviderSettings(provider: provider, clientID: clientID, redirectURI: redirectURI, authorizationEndpoint: authorizationEndpoint, tokenEndpoint: tokenEndpoint, discoveryEndpoint: discoveryEndpoint, scopes: scopes)
    }

    private static func isConfigured(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains("$(")
    }

    private static func registeredCallbackSchemes(in bundle: Bundle) -> Set<String> {
        let urlTypes = bundle.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return Set(schemes.filter(isConfigured).map { $0.lowercased() })
    }
}

struct OIDCIdentity: Equatable {
    var stableAccountID: String
    var email: String
}

private struct OAuthTokenResponse: Decodable {
    var accessToken: String
    var refreshToken: String?
    var idToken: String?
    var tokenType: String
    var expiresIn: TimeInterval
    var scope: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case idToken = "id_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
    }
}

private struct OIDCDiscovery: Decodable {
    var issuer: String
    var jwksURI: URL

    enum CodingKeys: String, CodingKey {
        case issuer
        case jwksURI = "jwks_uri"
    }
}

private struct JWKSet: Decodable { var keys: [JWK] }

private struct JWK: Decodable {
    var kty: String
    var kid: String
    var use: String?
    var alg: String?
    var n: String?
    var e: String?
}

private struct JWTHeader: Decodable {
    var alg: String
    var kid: String
}

private struct JWTClaims: Decodable {
    var issuer: String
    var audience: Audience
    var expiration: TimeInterval
    var issuedAt: TimeInterval
    var nonce: String?
    var subject: String?
    var email: String?
    var preferredUsername: String?
    var userPrincipalName: String?
    var tenantID: String?
    var objectID: String?

    enum CodingKeys: String, CodingKey {
        case issuer = "iss"
        case audience = "aud"
        case expiration = "exp"
        case issuedAt = "iat"
        case nonce, subject = "sub", email
        case preferredUsername = "preferred_username"
        case userPrincipalName = "upn"
        case tenantID = "tid"
        case objectID = "oid"
    }
}

private enum Audience: Decodable {
    case one(String)
    case many([String])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) { self = .one(value) }
        else { self = .many(try container.decode([String].self)) }
    }

    func contains(_ value: String) -> Bool {
        switch self { case .one(let item): return item == value; case .many(let items): return items.contains(value) }
    }
}

enum OpenIDTokenValidator {
    static func validate(
        token: String,
        provider: MailProvider,
        clientID: String,
        expectedNonce: String,
        discoveryURL: URL,
        session: URLSession = .shared
    ) async throws -> OIDCIdentity {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let headerData = Data(base64URL: String(parts[0])),
              let claimsData = Data(base64URL: String(parts[1])),
              let signature = Data(base64URL: String(parts[2])) else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }
        let header = try JSONDecoder().decode(JWTHeader.self, from: headerData)
        let claims = try JSONDecoder().decode(JWTClaims.self, from: claimsData)
        guard header.alg == "RS256", claims.audience.contains(clientID), claims.nonce == expectedNonce else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }
        let now = Date().timeIntervalSince1970
        guard claims.expiration > now, claims.issuedAt <= now + 300 else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }

        let resolvedDiscoveryURL: URL
        if provider == .microsoft, let tenantID = claims.tenantID,
           let tenantURL = URL(string: "https://login.microsoftonline.com/\(tenantID)/v2.0/.well-known/openid-configuration") {
            resolvedDiscoveryURL = tenantURL
        } else {
            resolvedDiscoveryURL = discoveryURL
        }
        let (discoveryData, discoveryResponse) = try await session.data(from: resolvedDiscoveryURL)
        guard (discoveryResponse as? HTTPURLResponse)?.statusCode == 200 else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }
        let discovery = try JSONDecoder().decode(OIDCDiscovery.self, from: discoveryData)
        let validIssuer: Bool
        if provider == .gmail {
            validIssuer = claims.issuer == "accounts.google.com" || claims.issuer == "https://accounts.google.com"
        } else {
            validIssuer = claims.issuer == discovery.issuer
        }
        guard validIssuer else { throw MailConnectionErrorCode.tokenVerificationFailed }

        let (jwksData, jwksResponse) = try await session.data(from: discovery.jwksURI)
        guard (jwksResponse as? HTTPURLResponse)?.statusCode == 200 else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }
        let keySet = try JSONDecoder().decode(JWKSet.self, from: jwksData)
        guard let jwk = keySet.keys.first(where: { $0.kid == header.kid && $0.kty == "RSA" && ($0.alg == nil || $0.alg == "RS256") }),
              let key = rsaPublicKey(jwk),
              SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData, signature as CFData, nil) else {
            throw MailConnectionErrorCode.tokenVerificationFailed
        }

        switch provider {
        case .gmail:
            guard let subject = claims.subject, let email = claims.email else { throw MailConnectionErrorCode.tokenVerificationFailed }
            return OIDCIdentity(stableAccountID: subject, email: email)
        case .microsoft:
            guard let tenantID = claims.tenantID, let objectID = claims.objectID,
                  let email = claims.email ?? claims.preferredUsername ?? claims.userPrincipalName ?? claims.subject else {
                throw MailConnectionErrorCode.tokenVerificationFailed
            }
            return OIDCIdentity(stableAccountID: "\(tenantID):\(objectID)", email: email)
        default:
            throw MailConnectionErrorCode.tokenVerificationFailed
        }
    }

    private static func rsaPublicKey(_ jwk: JWK) -> SecKey? {
        guard let modulusString = jwk.n, let exponentString = jwk.e,
              let modulus = Data(base64URL: modulusString), let exponent = Data(base64URL: exponentString) else { return nil }
        let keyData = derSequence(derInteger(modulus) + derInteger(exponent))
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: modulus.count * 8
        ]
        return SecKeyCreateWithData(keyData as CFData, attributes as CFDictionary, nil)
    }

    private static func derInteger(_ input: Data) -> Data {
        var value = input.drop(while: { $0 == 0 })
        if value.isEmpty { value = Data([0]) }
        var body = Data(value)
        if body.first.map({ $0 & 0x80 != 0 }) == true { body.insert(0, at: 0) }
        return Data([0x02]) + derLength(body.count) + body
    }

    private static func derSequence(_ body: Data) -> Data { Data([0x30]) + derLength(body.count) + body }

    private static func derLength(_ length: Int) -> Data {
        if length < 128 { return Data([UInt8(length)]) }
        var value = length
        var bytes: [UInt8] = []
        while value > 0 { bytes.insert(UInt8(value & 0xff), at: 0); value >>= 8 }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }
}

@MainActor
final class MailOAuthService: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = MailOAuthService()
    private var authenticationSession: ASWebAuthenticationSession?

    func connect(provider: MailProvider) async throws -> MailConnection {
        let settings = try OAuthProviderSettings.load(provider: provider)
        let pkce = PKCE.make()
        var components = URLComponents(url: settings.authorizationEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: settings.clientID),
            URLQueryItem(name: "redirect_uri", value: settings.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: settings.scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: pkce.state),
            URLQueryItem(name: "nonce", value: pkce.nonce),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        if provider == .gmail {
            components.queryItems?.append(URLQueryItem(name: "access_type", value: "offline"))
            components.queryItems?.append(URLQueryItem(name: "prompt", value: "consent"))
        }
        guard let authorizationURL = components.url, let callbackScheme = URL(string: settings.redirectURI)?.scheme else {
            throw MailConnectionErrorCode.configurationMissing
        }
        let callback = try await startSession(url: authorizationURL, callbackScheme: callbackScheme)
        let callbackItems = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let error = callbackItems.first(where: { $0.name == "error" })?.value {
            if error == "access_denied" { throw MailConnectionErrorCode.authorizationDeclined }
            if error == "admin_policy_enforced" || error == "unauthorized_client" { throw MailConnectionErrorCode.organizationPolicyBlocked }
            throw MailConnectionErrorCode.invalidCallback
        }
        guard callbackItems.first(where: { $0.name == "state" })?.value == pkce.state,
              let code = callbackItems.first(where: { $0.name == "code" })?.value else {
            throw MailConnectionErrorCode.invalidCallback
        }
        let credential = try await exchange(code: code, pkceVerifier: pkce.verifier, settings: settings)
        let identity = try await OpenIDTokenValidator.validate(token: credential.idToken, provider: provider, clientID: settings.clientID, expectedNonce: pkce.nonce, discoveryURL: settings.discoveryEndpoint)
        let reference = "mail.oauth.\(UUID().uuidString)"
        try SecureCredentialStore.shared.save(credential, reference: reference)
        return MailConnection(
            provider: provider,
            displayEmail: identity.email,
            providerAccountStableID: identity.stableAccountID,
            credentialKind: .oauth,
            keychainCredentialReference: reference,
            gmailCursor: provider == .gmail ? OAuthCursor() : nil,
            outlookFolderCursors: provider == .microsoft ? [
                OutlookFolderCursor(folderStableID: "inbox", wellKnownName: "inbox"),
                OutlookFolderCursor(folderStableID: "junkemail", wellKnownName: "junkemail")
            ] : []
        )
    }

    func refreshedCredential(for connection: MailConnection) async throws -> OAuthCredential {
        var credential = try SecureCredentialStore.shared.load(OAuthCredential.self, reference: connection.keychainCredentialReference)
        guard credential.expiresAt <= Date().addingTimeInterval(120) else { return credential }
        guard let refreshToken = credential.refreshToken else { throw MailConnectionErrorCode.needsReauthorization }
        let settings = try OAuthProviderSettings.load(provider: connection.provider)
        let body = formEncoded([
            "client_id": settings.clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token",
            "scope": settings.scopes.joined(separator: " ")
        ])
        var request = URLRequest(url: settings.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MailConnectionErrorCode.needsReauthorization }
        let refreshed = try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
        credential.accessToken = refreshed.accessToken
        credential.refreshToken = refreshed.refreshToken ?? refreshToken
        if let idToken = refreshed.idToken, !idToken.isEmpty { credential.idToken = idToken }
        credential.expiresAt = Date().addingTimeInterval(refreshed.expiresIn)
        credential.scope = refreshed.scope ?? credential.scope
        try SecureCredentialStore.shared.save(credential, reference: connection.keychainCredentialReference)
        return credential
    }

    /// Returns whether the provider confirmed revocation. Microsoft does not expose a
    /// delegated-token revocation endpoint, so the caller must surface manual removal.
    func revoke(_ connection: MailConnection, credential suppliedCredential: OAuthCredential? = nil) async -> Bool {
        guard connection.provider == .gmail,
              let credential = suppliedCredential ?? (try? SecureCredentialStore.shared.load(OAuthCredential.self, reference: connection.keychainCredentialReference)),
              let url = URL(string: "https://oauth2.googleapis.com/revoke") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncoded(["token": credential.refreshToken ?? credential.accessToken])
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return false }
        return (200..<300).contains(http.statusCode)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    private func startSession(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] url, error in
                self?.authenticationSession = nil
                if let authenticationError = error as? ASWebAuthenticationSessionError, authenticationError.code == .canceledLogin {
                    continuation.resume(throwing: MailConnectionErrorCode.authorizationDeclined)
                } else if error != nil || url == nil {
                    continuation.resume(throwing: MailConnectionErrorCode.invalidCallback)
                } else {
                    continuation.resume(returning: url!)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            authenticationSession = session
            guard session.start() else {
                authenticationSession = nil
                continuation.resume(throwing: MailConnectionErrorCode.invalidCallback)
                return
            }
        }
    }

    private func exchange(code: String, pkceVerifier: String, settings: OAuthProviderSettings) async throws -> OAuthCredential {
        var request = URLRequest(url: settings.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncoded([
            "client_id": settings.clientID,
            "code": code,
            "code_verifier": pkceVerifier,
            "redirect_uri": settings.redirectURI,
            "grant_type": "authorization_code"
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MailConnectionErrorCode.invalidCallback }
        let token = try JSONDecoder().decode(OAuthTokenResponse.self, from: data)
        guard let idToken = token.idToken else { throw MailConnectionErrorCode.tokenVerificationFailed }
        return OAuthCredential(accessToken: token.accessToken, refreshToken: token.refreshToken, idToken: idToken, tokenType: token.tokenType, expiresAt: Date().addingTimeInterval(token.expiresIn), scope: token.scope ?? settings.scopes.joined(separator: " "))
    }

    private func formEncoded(_ values: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = values.sorted(by: { $0.key < $1.key }).map { URLQueryItem(name: $0.key, value: $0.value) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }
}

import Foundation

enum TrackerFeatureFlags {
    static let explore = false
    static let aiChat = false
    static let publicTrack = false
    static let careerProfile = false
    static let mbti = false
    static let databaseSync = false
    static let aiJobParsing = false
    static let emailConnections = true
    static let releaseCAdvancedOrganization = true

    enum MailProviderAvailability: Equatable {
        case available
        case disabled
        case configurationMissing
    }

    static func mailProviderAvailability(_ provider: MailProvider, bundle: Bundle = .main) -> MailProviderAvailability {
        let key: String
        switch provider {
        case .gmail: key = "JOBPAL_ENABLE_GMAIL"
        case .microsoft: key = "JOBPAL_ENABLE_MICROSOFT"
        case .qq: key = "JOBPAL_ENABLE_QQ"
        case .netease163: key = "JOBPAL_ENABLE_163"
        }

        guard bundle.object(forInfoDictionaryKey: key) as? Bool == true else {
            return .disabled
        }
        guard !provider.isOAuth || (try? OAuthProviderSettings.load(provider: provider, bundle: bundle)) != nil else {
            return .configurationMissing
        }
        return .available
    }

    static func isMailProviderEnabled(_ provider: MailProvider, bundle: Bundle = .main) -> Bool {
        mailProviderAvailability(provider, bundle: bundle) == .available
    }
}

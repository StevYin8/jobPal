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

    static func isMailProviderEnabled(_ provider: MailProvider, bundle: Bundle = .main) -> Bool {
        if provider.isOAuth {
            return (try? OAuthProviderSettings.load(provider: provider, bundle: bundle)) != nil
        }
        return ProviderConfig.bundled[provider]?.imapHost != nil
    }
}

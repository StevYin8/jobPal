import Foundation

enum TrackerFeatureFlags {
    static let explore = false
    static let aiChat = false
    static let publicTrack = false
    static let careerProfile = false
    static let mbti = false
    static let databaseSync = false
    // 本地记录版本未配置 CloudKit 容器，不初始化云端连接。
    static let cloudSync = false
    static let aiJobParsing = false
    static let localMailImport = true
    static let emailConnections = false
    static let releaseCAdvancedOrganization = true

    static func isMailProviderEnabled(_ provider: MailProvider, bundle: Bundle = .main) -> Bool {
        guard emailConnections else { return false }
        if provider.isOAuth {
            return (try? OAuthProviderSettings.load(provider: provider, bundle: bundle)) != nil
        }
        return ProviderConfig.bundled[provider]?.imapHost != nil
    }
}

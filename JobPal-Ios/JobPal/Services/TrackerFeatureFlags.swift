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
        let key: String
        switch provider {
        case .gmail: key = "JOBPAL_ENABLE_GMAIL"
        case .microsoft: key = "JOBPAL_ENABLE_MICROSOFT"
        case .qq: key = "JOBPAL_ENABLE_QQ"
        case .netease163: key = "JOBPAL_ENABLE_163"
        }
        return bundle.object(forInfoDictionaryKey: key) as? Bool == true
    }
}

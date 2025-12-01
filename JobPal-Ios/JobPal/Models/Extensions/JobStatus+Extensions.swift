import SwiftUI

extension JobStatus {
    var icon: String {
        switch self {
        case .wishlist:
            return "star"
        case .applied:
            return "paperplane"
        case .interviewing:
            return "person.2"
        case .offer:
            return "checkmark.seal"
        case .rejected:
            return "xmark.circle"
        }
    }
} 
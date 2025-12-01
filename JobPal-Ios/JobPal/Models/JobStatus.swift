import Foundation
import SwiftUI

enum JobStatus: String, CaseIterable, Identifiable, Codable {
    case wishlist
    case applied
    case interviewing
    case offer
    case rejected
    
    var id: String { self.rawValue }
    
    var displayName: String {
        switch self {
        case .wishlist:
            return LocalizedStrings.statusWishlist.localized
        case .applied:
            return LocalizedStrings.statusApplied.localized
        case .interviewing:
            return LocalizedStrings.statusInterviewing.localized
        case .offer:
            return LocalizedStrings.statusOffer.localized
        case .rejected:
            return LocalizedStrings.statusRejected.localized
        }
    }
    
    var shortName: String {
        switch self {
        case .wishlist:
            return "status.wishlist.short".localized
        case .applied:
            return "status.applied.short".localized
        case .interviewing:
            return "status.interviewing.short".localized
        case .offer:
            return "status.offer.short".localized
        case .rejected:
            return "status.rejected.short".localized
        }
    }
    
    /// 状态对应的颜色
    var color: Color {
        switch self {
        case .wishlist:
            return Color(hex: "FF9500")  // 橙色
        case .applied:
            return Color(hex: "5856D6")  // 紫色
        case .interviewing:
            return Color(hex: "007AFF")  // 蓝色
        case .offer:
            return Color(hex: "34C759")  // 绿色
        case .rejected:
            return Color(hex: "FF3B30")  // 红色
        }
    }
} 
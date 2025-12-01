import SwiftUI

extension InterviewType {
    var icon: String {
        switch self {
        case .phone:
            return "phone.fill"
        case .video:
            return "video.fill"
        case .onsite:
            return "building.2.fill"
        case .ability:
            return "brain.head.profile"
        case .culture:
            return "person.2.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .phone:
            return Color(hex: "2196F3") // 蓝色
        case .video:
            return Color(hex: "9C27B0") // 紫色
        case .onsite:
            return Color(hex: "4CAF50") // 绿色
        case .ability:
            return Color(hex: "FF9800") // 橙色
        case .culture:
            return Color(hex: "F44336") // 红色
        }
    }
} 
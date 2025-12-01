import SwiftUI

extension InterviewStatus {
    var icon: String {
        switch self {
        case .scheduled:
            return "calendar"
        case .completed:
            return "checkmark.circle"
        case .canceled:
            return "xmark.circle"
        case .rescheduled:
            return "arrow.clockwise"
        }
    }
    
    var color: Color {
        switch self {
        case .scheduled:
            return Color(hex: "2196F3") // 蓝色 - 已安排
        case .completed:
            return Color(hex: "A78BFA") // 紫色 - 已完成（等待结果）
        case .canceled:
            return Color.gray // 灰色 - 已取消
        case .rescheduled:
            return Color(hex: "2196F3") // 蓝色 - 已改期
        }
    }
} 
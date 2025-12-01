import SwiftUI

extension InterviewResult {
    var icon: String {
        switch self {
        case .none:
            return "minus.circle"
        case .pending:
            return "clock"
        case .success:
            return "checkmark.circle"
        case .failure:
            return "xmark.circle"
        }
    }
    
    var color: Color {
        switch self {
        case .none:
            return Color.gray
        case .pending:
            return Color(hex: "FF9800") // 橙色
        case .success:
            return Color(hex: "4CAF50") // 绿色
        case .failure:
            return Color(hex: "F44336") // 红色
        }
    }
} 
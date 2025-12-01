import Foundation
import SwiftUI

enum InterviewType: String, CaseIterable, Identifiable, Codable {
    case phone
    case video
    case onsite
    case ability
    case culture
    
    var id: String { self.rawValue }
    
    var displayName: String {
        switch self {
        case .phone:
            return LocalizedStrings.interviewPhone.localized
        case .video:
            return LocalizedStrings.interviewVideo.localized
        case .onsite:
            return LocalizedStrings.interviewOnsite.localized
        case .ability:
            return LocalizedStrings.interviewAbility.localized
        case .culture:
            return LocalizedStrings.interviewCulture.localized
        }
    }
}

enum InterviewStatus: String, Codable {
    case scheduled
    case completed
    case canceled
    case rescheduled
    
    var displayName: String {
        switch self {
        case .scheduled:
            return LocalizedStrings.interviewScheduled.localized
        case .completed:
            return LocalizedStrings.interviewCompleted.localized
        case .canceled:
            return LocalizedStrings.interviewCanceled.localized
        case .rescheduled:
            return LocalizedStrings.interviewRescheduled.localized
        }
    }
}

enum InterviewResult: String, Codable {
    case none
    case pending
    case success
    case failure
    
    var displayName: String {
        switch self {
        case .none:
            return "interview.result.none".localized
        case .pending:
            return "interview.result.pending".localized
        case .success:
            return LocalizedStrings.interviewSuccess.localized
        case .failure:
            return LocalizedStrings.interviewFailure.localized
        }
    }
}

struct Interview: Identifiable, Codable {
    var id: UUID
    var jobId: UUID
    var type: InterviewType
    var jobTitle: String
    var companyName: String
    var customTypeName: String // 自定义面试类型名称
    var date: Date
    var startTime: String
    var endTime: String
    var location: String
    var notes: String
    var status: InterviewStatus
    var result: InterviewResult
    var feedback: String?
    var isAddedToCalendar: Bool = false
    
    // 格式化的日期字符串（短格式）
    var shortDate: String {
        let formatter = DateFormatter()
        // 使用应用内设置的语言
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        formatter.dateFormat = "MM/dd"
        return formatter.string(from: date)
    }
    
    // 格式化的时间范围
//    var timeRange: String {
//        let formatter = DateFormatter()
//        formatter.dateFormat = "HH:mm"
//        let startTime = formatter.string(from: date)
//        
//        // 计算结束时间
//        if let endDate = Calendar.current.date(byAdding: .minute, value: duration, to: date) {
//            let endTime = formatter.string(from: endDate)
//            return "\(startTime)-\(endTime)"
//        }
//        
//        return startTime
//    }
    
    // 完整的日期和时间字符串
    var fullDateTime: String {
        let formatter = DateFormatter()
        // 使用应用内设置的语言
        let actualLanguage = LanguageManager.shared.actualLanguage
        let locale = Locale(identifier: actualLanguage.rawValue)
        formatter.locale = locale
        // 根据当前语言设置格式
        if actualLanguage == .chinese {
            formatter.dateFormat = "yyyy年MM月dd日 HH:mm"
        } else {
            formatter.dateFormat = "MMM dd, yyyy HH:mm"
        }
        return formatter.string(from: date)
    }
    
    // 显示名称（优先使用自定义类型名称）
    var typeDisplayName: String {
        return customTypeName.isEmpty ? type.displayName : customTypeName
    }
    
    init(id: UUID = UUID(), jobId: UUID, companyName: String, jobTitle: String, date: Date,startTime: String, endTime: String ,location: String, type: InterviewType, status: InterviewStatus = .scheduled, customTypeName: String, notes: String, result: InterviewResult = .none, feedback: String? = nil, isAddedToCalendar: Bool = false) {
        self.id = id
        self.jobId = jobId
        self.companyName = companyName
        self.jobTitle = jobTitle
        self.date = date
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
        self.type = type
        self.status = status
        self.customTypeName = customTypeName
        self.notes = notes
        self.result = result
        self.feedback = feedback
        self.isAddedToCalendar = isAddedToCalendar
    }
} 

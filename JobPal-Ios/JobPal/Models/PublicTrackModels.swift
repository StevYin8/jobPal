import Foundation
import SwiftUI

enum JobPalMode: String, Codable, CaseIterable, Identifiable {
    case standard
    case publicTrack

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard:
            return "普通求职"
        case .publicTrack:
            return "考公版"
        }
    }

    var subtitle: String {
        switch self {
        case .standard:
            return "投递、面试、Offer 管理"
        case .publicTrack:
            return "岗位、考试、时间节点管理"
        }
    }
}

enum PublicOpportunityCategory: String, Codable, CaseIterable, Identifiable {
    case civilServant
    case publicInstitution
    case bank
    case centralSOE
    case stateOwnedPlatform

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .civilServant:
            return "公务员"
        case .publicInstitution:
            return "事业单位"
        case .bank:
            return "银行"
        case .centralSOE:
            return "央国企"
        case .stateOwnedPlatform:
            return "国聘"
        }
    }

    var tintColor: Color {
        switch self {
        case .civilServant:
            return Color(hex: "D94841")
        case .publicInstitution:
            return Color(hex: "FF8A00")
        case .bank:
            return Color(hex: "0A84FF")
        case .centralSOE:
            return Color(hex: "3B82F6")
        case .stateOwnedPlatform:
            return Color(hex: "B42318")
        }
    }
}

enum PublicTimelineEventType: String, Codable, CaseIterable, Identifiable {
    case registrationOpen
    case registrationDeadline
    case qualificationReview
    case paymentDeadline
    case admissionTicket
    case writtenExam
    case interview
    case medicalReview

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .registrationOpen:
            return "报名开始"
        case .registrationDeadline:
            return "报名截止"
        case .qualificationReview:
            return "审核截止"
        case .paymentDeadline:
            return "缴费截止"
        case .admissionTicket:
            return "准考证打印"
        case .writtenExam:
            return "笔试"
        case .interview:
            return "面试"
        case .medicalReview:
            return "体检/政审"
        }
    }

    var tintColor: Color {
        switch self {
        case .registrationOpen:
            return Color(hex: "34C759")
        case .registrationDeadline:
            return Color(hex: "FF3B30")
        case .qualificationReview:
            return Color(hex: "FF9500")
        case .paymentDeadline:
            return Color(hex: "AF52DE")
        case .admissionTicket:
            return Color(hex: "0A84FF")
        case .writtenExam:
            return Color(hex: "1D4ED8")
        case .interview:
            return Color(hex: "14B8A6")
        case .medicalReview:
            return Color(hex: "8E8E93")
        }
    }
}

enum PublicFollowType: String, Codable {
    case opportunity
    case exam
}

struct PublicOpportunity: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var organizationName: String
    var category: PublicOpportunityCategory
    var region: String
    var city: String
    var headcount: Int?
    var educationRequirement: String
    var majorRequirement: String
    var graduateRequirement: String?
    var householdRequirement: String?
    var politicalStatusRequirement: String?
    var source: String
    var sourceURL: String?
    var applyURL: String?
    var announcementURL: String?
    var applyStartDate: Date?
    var applyEndDate: Date?
    var writtenExamDate: Date?
    var summary: String?
    var isActive: Bool
    var tags: [String]
    var relatedExamIds: [UUID]
    var isArchived: Bool = false
    var isPinned: Bool = false
    var notes: String?
}

struct PublicExam: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var category: PublicOpportunityCategory
    var region: String
    var organizer: String
    var description: String
    var startDate: Date?
    var endDate: Date?
}

struct PublicTimelineEvent: Identifiable, Codable, Hashable {
    var id: UUID
    var opportunityId: UUID?
    var examId: UUID?
    var title: String
    var type: PublicTimelineEventType
    var date: Date
    var endDate: Date?
    var note: String?
    var isReminderEnabled: Bool
}

struct PublicFollow: Identifiable, Codable, Hashable {
    var id: UUID
    var followType: PublicFollowType
    var opportunityId: UUID?
    var examId: UUID?
    var pinned: Bool
    var note: String?
    var createdAt: Date
}

struct PublicProfilePreference: Codable, Equatable {
    var targetRegions: [String] = []
    var education: String = ""
    var major: String = ""
    var hukou: String = ""
    var graduateStatus: String = ""
    var preferredCategories: [PublicOpportunityCategory] = []
}

import Foundation
import SwiftUI

enum WorkflowTemplate: String, Codable, CaseIterable, Identifiable {
    case international
    case chinaCampus

    var id: String { rawValue }
}

enum ApplicationStage: String, Codable, CaseIterable, Identifiable {
    case saved, applied, assessment, recruiterScreen, groupInterview
    case interview, firstRound, secondRound, finalRound
    case offer, rejected, withdrawn

    var id: String { rawValue }

    var legacyStatus: JobStatus {
        switch self {
        case .saved: return .wishlist
        case .applied, .assessment: return .applied
        case .recruiterScreen, .groupInterview, .interview, .firstRound, .secondRound, .finalRound: return .interviewing
        case .offer: return .offer
        case .rejected, .withdrawn: return .rejected
        }
    }

    var displayName: String {
        let isChinese = Locale.current.language.languageCode?.identifier.hasPrefix("zh") == true
        switch self {
        case .saved: return isChinese ? "待投递" : "To Apply"
        case .applied: return isChinese ? "已投递" : "Applied"
        case .assessment: return isChinese ? "测评/笔试" : "Assessment"
        case .recruiterScreen: return isChinese ? "招聘初筛" : "Recruiter Screen"
        case .groupInterview: return isChinese ? "群面" : "Group Interview"
        case .interview: return isChinese ? "面试中" : "Interview"
        case .firstRound: return isChinese ? "一面" : "First Round"
        case .secondRound: return isChinese ? "二面" : "Second Round"
        case .finalRound: return isChinese ? "终面" : "Final Round"
        case .offer: return "Offer"
        case .rejected: return isChinese ? "已拒绝" : "Rejected"
        case .withdrawn: return isChinese ? "已撤回" : "Withdrawn"
        }
    }

    var color: Color {
        if self == .withdrawn { return .secondary }
        return legacyStatus.color
    }

    static func migrated(from status: JobStatus) -> ApplicationStage {
        switch status {
        case .wishlist: return .saved
        case .applied: return .applied
        case .interviewing: return .interview
        case .offer: return .offer
        case .rejected: return .rejected
        }
    }
}

enum ApplicationSourceType: String, Codable, CaseIterable, Identifiable {
    case manual, companyWebsite, ats, linkedin, indeed, referral, campus, other
    var id: String { rawValue }

    var displayName: String {
        let zh = Locale.current.language.languageCode?.identifier.hasPrefix("zh") == true
        switch self {
        case .manual: return zh ? "手动添加" : "Manual"
        case .companyWebsite: return zh ? "公司官网" : "Company Website"
        case .ats: return "ATS"
        case .linkedin: return "LinkedIn"
        case .indeed: return "Indeed"
        case .referral: return zh ? "内推" : "Referral"
        case .campus: return zh ? "校招平台" : "Campus Recruiting"
        case .other: return zh ? "其他" : "Other"
        }
    }
}

enum ApplicationEventSourceType: String, Codable {
    case manual, confirmedMail, migration, shareExtension, system
    var priority: Int {
        switch self { case .manual: return 2; case .confirmedMail: return 1; default: return 0 }
    }
}

enum ApplicationEventType: String, Codable, CaseIterable, Identifiable, Hashable {
    case saved, applied, assessment, recruiterScreen, interview, finalRound
    case offer, rejected, withdrawn, interviewRescheduled, note
    case manualStageSet, nextActionCreated, nextActionCompleted, migration

    var id: String { rawValue }

    var displayName: String {
        let zh = Locale.current.language.languageCode?.identifier.hasPrefix("zh") == true
        switch self {
        case .saved: return zh ? "已添加职位" : "Position added"
        case .applied: return zh ? "投递确认" : "Application received"
        case .assessment: return zh ? "测评/笔试" : "Assessment"
        case .recruiterScreen: return zh ? "招聘沟通" : "Recruiter screen"
        case .interview: return zh ? "面试" : "Interview"
        case .finalRound: return zh ? "终面" : "Final round"
        case .offer: return "Offer"
        case .rejected: return zh ? "拒绝" : "Rejected"
        case .withdrawn: return zh ? "职位关闭/撤回" : "Closed / withdrawn"
        case .interviewRescheduled: return zh ? "面试改期" : "Interview rescheduled"
        case .note: return zh ? "其他更新" : "Other update"
        case .manualStageSet: return zh ? "手动设置阶段" : "Manual stage"
        case .nextActionCreated: return zh ? "创建下一步" : "Next action created"
        case .nextActionCompleted: return zh ? "完成下一步" : "Next action completed"
        case .migration: return zh ? "数据迁移" : "Migration"
        }
    }

    var projectedStage: ApplicationStage? {
        switch self {
        case .saved: return .saved
        case .applied: return .applied
        case .assessment: return .assessment
        case .recruiterScreen: return .recruiterScreen
        case .interview, .interviewRescheduled: return .interview
        case .finalRound: return .finalRound
        case .offer: return .offer
        case .rejected: return .rejected
        case .withdrawn: return .withdrawn
        default: return nil
        }
    }
}

struct CustomWorkflowStage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var mappedEventTypes: [ApplicationEventType]
    var legacyStatus: JobStatus
    var order: Int
}

struct CustomWorkflow: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var stages: [CustomWorkflowStage]
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

struct SyncMetadata: Codable, Equatable {
    var schemaVersion: Int = 2
    var revision: Int = 1
    var mutationID: UUID = UUID()
    var modifiedAt: Date = Date()
    var modifiedByDeviceID: UUID = DeviceIdentity.id
}

enum DeviceIdentity {
    static let id: UUID = {
        let key = "jobpal.v2.deviceID"
        if let raw = UserDefaults.standard.string(forKey: key), let value = UUID(uuidString: raw) { return value }
        let value = UUID()
        UserDefaults.standard.set(value.uuidString, forKey: key)
        return value
    }()
}

struct ApplicationEvent: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var applicationID: UUID
    var eventType: ApplicationEventType
    var occurredAt: Date
    var stageEffectiveAt: Date?
    var sourceType: ApplicationEventSourceType
    var sourceLineageID: UUID?
    var sourceMessageHash: String?
    var sourceThreadHash: String? = nil
    var summary: String?
    var confidence: Double?
    var supersedesEventID: UUID?
    var reversesEventID: UUID?
    var createdAt: Date = Date()
    var stage: ApplicationStage?
    var customStageID: UUID? = nil
    var schemaVersion: Int = 2
    var creationMutationID: UUID = UUID()
    var createdByDeviceID: UUID = DeviceIdentity.id
    var payloadHash: String = "local"
}

struct NextAction: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var applicationID: UUID
    var title: String
    var dueAt: Date?
    var timeZoneIdentifier: String?
    var reminderOffsetsSeconds: [Int]
    var notificationIDs: [String] = []
    var isCompleted: Bool = false
    var completedAt: Date?
    var sourceEventID: UUID?
    var syncMetadata: SyncMetadata = SyncMetadata()

    var isOverdue: Bool { !isCompleted && (dueAt.map { $0 < Date() } ?? false) }
}

enum ApplicationEventReducer {
    static func projectedStage(events: [ApplicationEvent], fallback: ApplicationStage) -> ApplicationStage {
        activeEvents(events)
            .filter { $0.stageEffectiveAt != nil }
            .sorted(by: projectionOrder)
            .last
            .flatMap { $0.stage ?? $0.eventType.projectedStage } ?? fallback
    }

    static func projectedCustomStageID(events: [ApplicationEvent], fallback: UUID? = nil) -> UUID? {
        guard let latest = activeEvents(events)
            .filter({ $0.stageEffectiveAt != nil })
            .sorted(by: projectionOrder)
            .last else { return fallback }
        return latest.customStageID
    }

    private static func activeEvents(_ events: [ApplicationEvent]) -> [ApplicationEvent] {
        let ordered = events.sorted(by: eventOrder)
        var known = Set<UUID>()
        var active: [UUID: ApplicationEvent] = [:]
        var rootByEvent: [UUID: UUID] = [:]
        var activeHeadByRoot: [UUID: UUID] = [:]
        var reversedRoots = Set<UUID>()

        for event in ordered {
            guard known.insert(event.id).inserted, event.applicationID == ordered.first?.applicationID else { continue }
            if let target = event.reversesEventID {
                guard let root = rootByEvent[target], target != event.id else { continue }
                reversedRoots.insert(root)
                if let head = activeHeadByRoot[root] { active.removeValue(forKey: head) }
                continue
            }
            if let target = event.supersedesEventID {
                guard let root = rootByEvent[target], target != event.id, !reversedRoots.contains(root) else { continue }
                if let oldHead = activeHeadByRoot[root] { active.removeValue(forKey: oldHead) }
                rootByEvent[event.id] = root
                activeHeadByRoot[root] = event.id
            } else {
                rootByEvent[event.id] = event.id
                activeHeadByRoot[event.id] = event.id
            }
            active[event.id] = event
        }

        return Array(active.values)
    }

    private static func eventOrder(_ lhs: ApplicationEvent, _ rhs: ApplicationEvent) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func projectionOrder(_ lhs: ApplicationEvent, _ rhs: ApplicationEvent) -> Bool {
        if lhs.stageEffectiveAt != rhs.stageEffectiveAt { return (lhs.stageEffectiveAt ?? .distantPast) < (rhs.stageEffectiveAt ?? .distantPast) }
        if lhs.sourceType.priority != rhs.sourceType.priority { return lhs.sourceType.priority < rhs.sourceType.priority }
        return eventOrder(lhs, rhs)
    }
}

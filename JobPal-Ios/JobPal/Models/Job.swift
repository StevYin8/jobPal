import Foundation
import SwiftUI

// 职位描述类型枚举
enum DescriptionType: String, Codable, CaseIterable {
    case text = "text"
    case images = "images"
}

struct Job: Identifiable, Codable {
    var id: UUID
    var companyName: String
    var position: String
    var status: JobStatus
    var interviews: [Interview]
    var applicationDate: Date?
    var salary: String
    var location: String?
    var description: String?
    var notes: String?
    var contactPerson: String?
    var contactEmail: String?
    var contactPhone: String?
    var isFavorite: Bool = false
    var isPinned: Bool = false
    var selectedResumeId: UUID?
    var isArchived: Bool = false
    var jobUrl: String?
    var descriptionType: DescriptionType = .text
    var descriptionImagePaths: [String]? // 存储图片文件路径
    var statusUpdatedAt: Date? // 进度更新时间
    var createdAt: Date // 创建时间
    var workflowTemplateID: WorkflowTemplate
    var customWorkflowID: UUID?
    var customStageID: UUID?
    var detailedStage: ApplicationStage
    var sourceType: ApplicationSourceType?
    var sourceURL: String?
    var externalJobID: String?
    var resumeVersionID: UUID?
    var jobDescriptionSnapshot: String?
    var snapshotCapturedAt: Date?
    var nextActionID: UUID?
    var migrationVersion: Int
    var applicationEvents: [ApplicationEvent]
    var nextAction: NextAction?
    var syncMetadata: SyncMetadata
    
    // 自定义编解码器，因为JobStatus是枚举
    enum CodingKeys: String, CodingKey {
        case id, companyName, position, status, interviews, applicationDate, salary, logo
        case location, description, notes, contactPerson, contactEmail, contactPhone, isFavorite, isPinned, selectedResumeId, isArchived, jobUrl, descriptionType, descriptionImagePaths, statusUpdatedAt, createdAt
        case workflowTemplateID, customWorkflowID, customStageID, detailedStage, sourceType, sourceURL, externalJobID, resumeVersionID
        case jobDescriptionSnapshot, snapshotCapturedAt, nextActionID, migrationVersion, applicationEvents, nextAction, syncMetadata
    }
    
    init(id: UUID = UUID(), companyName: String, position: String, status: JobStatus = .wishlist, 
         interviews: [Interview] = [], applicationDate: Date? = nil, salary: String,
         logo: Data? = nil, location: String? = nil, description: String? = nil, 
         notes: String? = nil, contactPerson: String? = nil, contactEmail: String? = nil, 
         contactPhone: String? = nil, isFavorite: Bool = false, isPinned: Bool = false, selectedResumeId: UUID? = nil, isArchived: Bool = false, jobUrl: String? = nil, descriptionType: DescriptionType = .text, descriptionImagePaths: [String]? = nil, statusUpdatedAt: Date? = nil, createdAt: Date = Date(), workflowTemplateID: WorkflowTemplate = .international, customWorkflowID: UUID? = nil, customStageID: UUID? = nil, detailedStage: ApplicationStage? = nil, sourceType: ApplicationSourceType? = nil, sourceURL: String? = nil, externalJobID: String? = nil, resumeVersionID: UUID? = nil, jobDescriptionSnapshot: String? = nil, snapshotCapturedAt: Date? = nil, nextActionID: UUID? = nil, migrationVersion: Int = 2, applicationEvents: [ApplicationEvent] = [], nextAction: NextAction? = nil, syncMetadata: SyncMetadata = SyncMetadata()) {
        self.id = id
        self.companyName = companyName
        self.position = position
        self.status = status
        self.interviews = interviews
        self.applicationDate = applicationDate
        self.salary = salary
        self.location = location
        self.description = description
        self.notes = notes
        self.contactPerson = contactPerson
        self.contactEmail = contactEmail
        self.contactPhone = contactPhone
        self.isFavorite = isFavorite
        self.isPinned = isPinned
        self.selectedResumeId = selectedResumeId
        self.isArchived = isArchived
        self.jobUrl = jobUrl
        self.descriptionType = descriptionType
        self.descriptionImagePaths = descriptionImagePaths
        self.statusUpdatedAt = statusUpdatedAt
        self.createdAt = createdAt
        self.workflowTemplateID = workflowTemplateID
        self.customWorkflowID = customWorkflowID
        self.customStageID = customStageID
        self.detailedStage = detailedStage ?? ApplicationStage.migrated(from: status)
        self.sourceType = sourceType
        self.sourceURL = sourceURL ?? jobUrl
        self.externalJobID = externalJobID
        self.resumeVersionID = resumeVersionID ?? selectedResumeId
        self.jobDescriptionSnapshot = jobDescriptionSnapshot
        self.snapshotCapturedAt = snapshotCapturedAt
        self.nextActionID = nextActionID ?? nextAction?.id
        self.migrationVersion = migrationVersion
        self.applicationEvents = applicationEvents
        self.nextAction = nextAction
        self.syncMetadata = syncMetadata
    }
    
    // 编码
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(companyName, forKey: .companyName)
        try container.encode(position, forKey: .position)
        try container.encode(status.rawValue, forKey: .status)
        try container.encode(interviews, forKey: .interviews)
        try container.encode(applicationDate, forKey: .applicationDate)
        try container.encodeIfPresent(salary, forKey: .salary)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encodeIfPresent(contactPerson, forKey: .contactPerson)
        try container.encodeIfPresent(contactEmail, forKey: .contactEmail)
        try container.encodeIfPresent(contactPhone, forKey: .contactPhone)
        try container.encode(isFavorite, forKey: .isFavorite)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encodeIfPresent(selectedResumeId, forKey: .selectedResumeId)
        try container.encode(isArchived, forKey: .isArchived)
        try container.encodeIfPresent(jobUrl, forKey: .jobUrl)
        try container.encode(descriptionType.rawValue, forKey: .descriptionType)
        try container.encodeIfPresent(descriptionImagePaths, forKey: .descriptionImagePaths)
        try container.encodeIfPresent(statusUpdatedAt, forKey: .statusUpdatedAt)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(workflowTemplateID, forKey: .workflowTemplateID)
        try container.encodeIfPresent(customWorkflowID, forKey: .customWorkflowID)
        try container.encodeIfPresent(customStageID, forKey: .customStageID)
        try container.encode(detailedStage, forKey: .detailedStage)
        try container.encodeIfPresent(sourceType, forKey: .sourceType)
        try container.encodeIfPresent(sourceURL, forKey: .sourceURL)
        try container.encodeIfPresent(externalJobID, forKey: .externalJobID)
        try container.encodeIfPresent(resumeVersionID, forKey: .resumeVersionID)
        try container.encodeIfPresent(jobDescriptionSnapshot, forKey: .jobDescriptionSnapshot)
        try container.encodeIfPresent(snapshotCapturedAt, forKey: .snapshotCapturedAt)
        try container.encodeIfPresent(nextActionID, forKey: .nextActionID)
        try container.encode(migrationVersion, forKey: .migrationVersion)
        try container.encode(applicationEvents, forKey: .applicationEvents)
        try container.encodeIfPresent(nextAction, forKey: .nextAction)
        try container.encode(syncMetadata, forKey: .syncMetadata)
    }
    
    // 解码
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        companyName = try container.decode(String.self, forKey: .companyName)
        position = try container.decode(String.self, forKey: .position)
        
        // 解码状态
        let statusString = try container.decode(String.self, forKey: .status)
        if let decodedStatus = JobStatus.allCases.first(where: { $0.rawValue == statusString }) {
            status = decodedStatus
        } else {
            status = .wishlist // 默认值
        }
        
        interviews = try container.decode([Interview].self, forKey: .interviews)
        applicationDate = try container.decodeIfPresent(Date.self, forKey: .applicationDate)
        salary = try container.decodeIfPresent(String.self, forKey: .salary) ?? ""
        location = try container.decodeIfPresent(String.self, forKey: .location)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        contactPerson = try container.decodeIfPresent(String.self, forKey: .contactPerson)
        contactEmail = try container.decodeIfPresent(String.self, forKey: .contactEmail)
        contactPhone = try container.decodeIfPresent(String.self, forKey: .contactPhone)
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        selectedResumeId = try container.decodeIfPresent(UUID.self, forKey: .selectedResumeId)
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        jobUrl = try container.decodeIfPresent(String.self, forKey: .jobUrl)
        if let typeString = try container.decodeIfPresent(String.self, forKey: .descriptionType),
           let type = DescriptionType(rawValue: typeString) {
            descriptionType = type
        } else {
            descriptionType = .text
        }
        descriptionImagePaths = try container.decodeIfPresent([String].self, forKey: .descriptionImagePaths)
        statusUpdatedAt = try container.decodeIfPresent(Date.self, forKey: .statusUpdatedAt)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        workflowTemplateID = try container.decodeIfPresent(WorkflowTemplate.self, forKey: .workflowTemplateID) ?? .international
        customWorkflowID = try container.decodeIfPresent(UUID.self, forKey: .customWorkflowID)
        customStageID = try container.decodeIfPresent(UUID.self, forKey: .customStageID)
        detailedStage = try container.decodeIfPresent(ApplicationStage.self, forKey: .detailedStage) ?? ApplicationStage.migrated(from: status)
        sourceType = try container.decodeIfPresent(ApplicationSourceType.self, forKey: .sourceType)
        sourceURL = try container.decodeIfPresent(String.self, forKey: .sourceURL) ?? jobUrl
        externalJobID = try container.decodeIfPresent(String.self, forKey: .externalJobID)
        resumeVersionID = try container.decodeIfPresent(UUID.self, forKey: .resumeVersionID) ?? selectedResumeId
        jobDescriptionSnapshot = try container.decodeIfPresent(String.self, forKey: .jobDescriptionSnapshot)
        snapshotCapturedAt = try container.decodeIfPresent(Date.self, forKey: .snapshotCapturedAt)
        nextActionID = try container.decodeIfPresent(UUID.self, forKey: .nextActionID)
        migrationVersion = try container.decodeIfPresent(Int.self, forKey: .migrationVersion) ?? 1
        applicationEvents = try container.decodeIfPresent([ApplicationEvent].self, forKey: .applicationEvents) ?? []
        nextAction = try container.decodeIfPresent(NextAction.self, forKey: .nextAction)
        nextActionID = nextActionID ?? nextAction?.id
        syncMetadata = try container.decodeIfPresent(SyncMetadata.self, forKey: .syncMetadata) ?? SyncMetadata()
    }
} 

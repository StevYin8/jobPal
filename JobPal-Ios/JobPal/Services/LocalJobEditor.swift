import Foundation
import UIKit
import ImageIO

/// 附件准备、记录编码和发布依次完成，失败不删除原附件。
@MainActor
struct LocalJobEditor {
    let manager: DataManager
    let workflows: CustomWorkflowManager
    private let writeImage: (Data, URL) throws -> Void
    init(manager: DataManager, workflows: CustomWorkflowManager = .shared, writeImage: ((Data, URL) throws -> Void)? = nil) {
        self.manager = manager; self.workflows = workflows
        self.writeImage = writeImage ?? { try $0.write(to: $1, options: .atomic) }
    }
    var imageDirectory: URL { manager.localDocumentsDirectory.appendingPathComponent("JobDescriptionImages", isDirectory: true) }
    func image(_ item: LocalJDImage) -> UIImage? {
        switch item {
        case .pending(_, let data): return UIImage(data: data)
        case .stored(let path):
            guard Self.safeFilename(path) else { return nil }
            return UIImage(contentsOfFile: imageDirectory.appendingPathComponent(path).path)
        }
    }
    func thumbnail(_ item: LocalJDImage) -> UIImage? {
        let source: CGImageSource?
        switch item {
        case .pending(_, let data): source = CGImageSourceCreateWithData(data as CFData, nil)
        case .stored(let path):
            guard Self.safeFilename(path) else { return nil }
            source = CGImageSourceCreateWithURL(imageDirectory.appendingPathComponent(path) as CFURL, nil)
        }
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 256,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
    struct StageRecord {
        let date: Date
        let note: String
    }

    func save(_ draft: LocalJobDraft, original: Job? = nil, stageRecord: StageRecord? = nil) throws -> Job {
        guard manager.localReadErrors.isEmpty else { throw LocalJobError.unreadableStore }
        let current = original.flatMap { manager.getJob(byId: $0.id) }
        if original != nil, current == nil { throw LocalJobError.missingRecord }
        if current?.isArchived == true { throw LocalJobError.archived }
        if current == nil, !manager.canAddNewJob() { throw LocalJobError.quota }
        let draft = (current != nil && original != nil) ? draft.mergingUnchangedFields(from: LocalJobDraft(job: current), since: LocalJobDraft(job: original)) : draft
        guard draft.requiredFieldsValid else { throw LocalJobError.required }
        let url = try LocalJobDraft.webURL(draft.jobURL)
        guard draft.images.count <= 5 else { throw LocalJobError.imageCount }
        if let id = draft.resumeID, manager.getResume(byId: id) == nil { throw LocalJobError.resume }
        let custom: CustomWorkflowStage?
        if let id = draft.customWorkflowID {
            guard manager.isSubscriptionActive || id == current?.customWorkflowID,
                  let workflow = workflows.workflow(id: id),
                  let stage = workflow.stages.first(where: { $0.id == draft.customStageID }) else { throw LocalJobError.workflow }
            custom = stage
        } else { custom = nil }
        let stage = custom.map { ApplicationStage.migrated(from: $0.legacyStatus) } ?? draft.stage
        let now = Date()
        var value = current ?? Job(companyName: draft.company, position: draft.position, salary: draft.salary)
        value.companyName = draft.company.trimmingCharacters(in: .whitespacesAndNewlines)
        value.position = draft.position.trimmingCharacters(in: .whitespacesAndNewlines)
        value.salary = draft.salary.trimmingCharacters(in: .whitespacesAndNewlines)
        value.location = nonempty(draft.location); value.description = nonempty(draft.description); value.notes = nonempty(draft.notes)
        value.contactPerson = nonempty(draft.contactPerson); value.contactEmail = nonempty(draft.contactEmail); value.contactPhone = nonempty(draft.contactPhone)
        value.workflowTemplateID = draft.template; value.customWorkflowID = draft.customWorkflowID; value.customStageID = custom?.id
        value.status = custom?.legacyStatus ?? stage.legacyStatus; value.detailedStage = stage
        value.sourceType = draft.source
        if current == nil || current?.sourceURL == current?.jobUrl { value.sourceURL = url }
        value.jobUrl = url; value.selectedResumeId = draft.resumeID; value.resumeVersionID = draft.resumeID
        value.applicationDate = draft.applicationDate; value.descriptionType = draft.descriptionType
        if current == nil || (current?.description != value.description && (current?.jobDescriptionSnapshot != nil || current?.description == nil)) {
            value.jobDescriptionSnapshot = value.description; value.snapshotCapturedAt = value.description == nil ? nil : now
        }
        if current == nil || current?.detailedStage != stage || current?.customStageID != value.customStageID || current?.customWorkflowID != value.customWorkflowID {
            value.statusUpdatedAt = now
            let title = custom?.name ?? stage.displayName
            let summary = stageRecord.flatMap { nonempty($0.note) }.map { title + " · " + $0 } ?? title
            value.applicationEvents.append(ApplicationEvent(applicationID: value.id, eventType: .manualStageSet,
                occurredAt: stageRecord?.date ?? now, stageEffectiveAt: now, sourceType: .manual, summary: summary, stage: stage))
        }
        var paths: [String] = [], created: [URL] = []
        do {
            for item in draft.images {
                switch item {
                case .stored(let filename):
                    guard Self.safeFilename(filename), current?.descriptionImagePaths?.contains(filename) == true else { throw LocalJobError.invalidImage }
                    paths.append(filename)
                case .pending(_, let data):
                    _ = try LocalJDImage.selected(data)
                    guard imageDirectory.resolvingSymlinksInPath().deletingLastPathComponent() == manager.localDocumentsDirectory.resolvingSymlinksInPath() else { throw LocalJobError.invalidImage }
                    try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
                    let filename = "\(value.id)-\(UUID()).\(LocalJDImage.fileExtension(for: data))"
                    let destination = imageDirectory.appendingPathComponent(filename)
                    created.append(destination)
                    try writeImage(data, destination)
                    paths.append(filename)
                }
            }
            value.descriptionImagePaths = paths.isEmpty ? nil : paths
            try manager.commitLocalJob(value)
        } catch {
            for file in created { try? FileManager.default.removeItem(at: file) }
            throw error
        }
        manager.removeUnreferencedJobImages(current?.descriptionImagePaths ?? [])
        return manager.getJob(byId: value.id) ?? value
    }
    nonisolated static func safeFilename(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\\")
    }
    private func nonempty(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

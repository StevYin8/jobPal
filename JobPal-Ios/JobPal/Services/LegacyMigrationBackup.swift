import Foundation

enum LegacyMigrationBackup {
    private struct Snapshot: Codable {
        let createdAt: Date
        let jobs: Data?
        let interviews: Data?
        let resumes: Data?
        let publicOpportunities: Data?
        let publicExams: Data?
        let subscriptionActive: Bool
        let language: String?
        let appearance: String?
    }

    static func createIfNeeded(defaults: UserDefaults = .standard) throws {
        let directory = try backupDirectory()
        let destination = directory.appendingPathComponent("pre-v2-snapshot.json")
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        let snapshot = Snapshot(
            createdAt: Date(),
            jobs: defaults.data(forKey: "savedJobs"),
            interviews: defaults.data(forKey: "savedInterviews"),
            resumes: defaults.data(forKey: "savedResumes"),
            publicOpportunities: defaults.data(forKey: "savedPublicOpportunities"),
            publicExams: defaults.data(forKey: "savedPublicExams"),
            subscriptionActive: defaults.bool(forKey: "subscriptionActive"),
            language: defaults.string(forKey: "selectedLanguage"),
            appearance: defaults.string(forKey: "colorSchemeOption")
        )
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        _ = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: destination))
    }

    private static func backupDirectory() throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let directory = base.appendingPathComponent("JobPal/MigrationBackups", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}


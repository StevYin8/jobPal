//
//  UserProfileManager.swift
//  JobPal
//
//  Manages user profile data with persistent storage
//

import Foundation

class UserProfileManager: ObservableObject {
    static let shared = UserProfileManager()
    
    // MARK: - Storage Keys
    
    private let userNameKey = "user_profile_name"
    private let userTitleKey = "user_profile_title"
    private let jobIntentionsKey = "user_job_intentions"
    
    // MARK: - Published Properties
    
    @Published var userName: String {
        didSet {
            UserDefaults.standard.set(userName, forKey: userNameKey)
        }
    }
    
    @Published var userTitle: String {
        didSet {
            UserDefaults.standard.set(userTitle, forKey: userTitleKey)
        }
    }
    
    @Published var jobIntentions: [JobIntention] {
        didSet {
            saveJobIntentions()
        }
    }
    
    // MARK: - Computed Properties
    
    /// Returns the user's display name, or a default greeting if not set
    var displayName: String {
        let name = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? defaultName : name
    }
    
    /// Check if user has set a custom name
    var hasCustomName: Bool {
        !userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// Default name when user hasn't set one
    private var defaultName: String {
        "user.default.name".localized
    }
    
    /// 获取有效的求职意向（岗位名称不为空的）
    var validJobIntentions: [JobIntention] {
        jobIntentions.filter { $0.isValid }
    }
    
    /// 是否有求职意向
    var hasJobIntentions: Bool {
        !validJobIntentions.isEmpty
    }
    
    // MARK: - Initialization
    
    private init() {
        self.userName = UserDefaults.standard.string(forKey: userNameKey) ?? ""
        self.userTitle = UserDefaults.standard.string(forKey: userTitleKey) ?? ""
        self.jobIntentions = []
        self.jobIntentions = loadJobIntentions()
    }
    
    // MARK: - Public Methods
    
    func updateProfile(name: String, title: String) {
        self.userName = name
        self.userTitle = title
    }
    
    func updateProfile(name: String, title: String, intentions: [JobIntention]) {
        self.userName = name
        self.userTitle = title
        self.jobIntentions = intentions.filter { $0.isValid }
    }
    
    /// 添加求职意向
    func addJobIntention(_ intention: JobIntention) {
        if intention.isValid {
            jobIntentions.append(intention)
        }
    }
    
    /// 删除求职意向
    func removeJobIntention(at index: Int) {
        guard index >= 0 && index < jobIntentions.count else { return }
        jobIntentions.remove(at: index)
    }
    
    /// 删除求职意向
    func removeJobIntention(_ intention: JobIntention) {
        jobIntentions.removeAll { $0.id == intention.id }
    }
    
    /// 更新求职意向
    func updateJobIntention(_ intention: JobIntention) {
        if let index = jobIntentions.firstIndex(where: { $0.id == intention.id }) {
            jobIntentions[index] = intention
        }
    }
    
    func reset() {
        userName = ""
        userTitle = ""
        jobIntentions = []
    }
    
    // MARK: - Private Methods
    
    private func saveJobIntentions() {
        if let data = try? JSONEncoder().encode(jobIntentions) {
            UserDefaults.standard.set(data, forKey: jobIntentionsKey)
        }
    }
    
    private func loadJobIntentions() -> [JobIntention] {
        guard let data = UserDefaults.standard.data(forKey: jobIntentionsKey),
              let intentions = try? JSONDecoder().decode([JobIntention].self, from: data) else {
            return []
        }
        return intentions
    }
}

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
    
    // MARK: - Initialization
    
    private init() {
        self.userName = UserDefaults.standard.string(forKey: userNameKey) ?? ""
        self.userTitle = UserDefaults.standard.string(forKey: userTitleKey) ?? ""
    }
    
    // MARK: - Public Methods
    
    func updateProfile(name: String, title: String) {
        self.userName = name
        self.userTitle = title
    }
    
    func reset() {
        userName = ""
        userTitle = ""
    }
}

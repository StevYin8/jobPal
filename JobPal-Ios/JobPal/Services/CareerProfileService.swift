import Foundation

/// 职业档案服务 - 负责与后端API交互和本地存储
class CareerProfileService: ObservableObject {
    static let shared = CareerProfileService()
    
    @Published var profile: CareerProfile = CareerProfile()
    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false
    
    private let localStorageKey = "career_profile_data"
    private let baseURL = "https://jobpal.stevyin.com/api"
    
    private init() {
        loadFromLocal()
    }
    
    // MARK: - 本地存储
    
    func loadFromLocal() {
        if let data = UserDefaults.standard.data(forKey: localStorageKey),
           let decoded = try? JSONDecoder().decode(CareerProfile.self, from: data) {
            self.profile = decoded
            _ = self.profile.calculateCompleteness()
        }
    }
    
    func saveToLocal() {
        profile.updatedAt = Date()
        _ = profile.calculateCompleteness()
        if let encoded = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(encoded, forKey: localStorageKey)
        }
    }
    
    // MARK: - API 调用
    
    func fetchProfile() async {
        await MainActor.run { isLoading = true }
        
        // 根据登录状态构建 URL
        let urlString: String
        if AuthService.shared.isLoggedIn {
            // 登录后使用 Token 认证，不需要 URL 参数
            urlString = "\(baseURL)/career-profile"
        } else {
            // 未登录时使用匿名用户 ID
            let userId = UserIdentityManager.shared.anonymousUserId
            urlString = "\(baseURL)/career-profile?provider=anonymous&provider_user_id=\(userId)"
        }
        
        guard let url = URL(string: urlString) else {
            await MainActor.run { isLoading = false }
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
        // 使用统一的认证方法
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                await MainActor.run { isLoading = false }
                return
            }
            
            if httpResponse.statusCode == 200 {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                
                if let responseData = try? decoder.decode(CareerProfileResponse.self, from: data) {
                    await MainActor.run {
                        self.profile = responseData.profile
                        _ = self.profile.calculateCompleteness()
                        self.saveToLocal()
                        self.isLoading = false
                    }
                    return
                }
            }
            
            await MainActor.run { isLoading = false }
        } catch {
            print("❌ Fetch career profile error: \(error)")
            await MainActor.run { isLoading = false }
        }
    }
    
    func saveProfile() async -> Bool {
        await MainActor.run { isSaving = true }
        
        // 根据登录状态构建 URL
        let urlString: String
        if AuthService.shared.isLoggedIn {
            urlString = "\(baseURL)/career-profile"
        } else {
            let userId = UserIdentityManager.shared.anonymousUserId
            urlString = "\(baseURL)/career-profile?provider=anonymous&provider_user_id=\(userId)"
        }
        
        guard let url = URL(string: urlString) else {
            await MainActor.run { isSaving = false }
            return false
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // 使用统一的认证方法
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        
        let requestBody = UpdateCareerProfileRequest(profile: profile)
        
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            request.httpBody = try encoder.encode(requestBody)
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                await MainActor.run { isSaving = false }
                return false
            }
            
            if httpResponse.statusCode == 200 {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                
                if let responseData = try? decoder.decode(CareerProfileResponse.self, from: data) {
                    await MainActor.run {
                        self.profile = responseData.profile
                        _ = self.profile.calculateCompleteness()
                        self.saveToLocal()
                        self.isSaving = false
                    }
                    return true
                }
            }
            
            await MainActor.run { isSaving = false }
            return false
        } catch {
            print("❌ Save career profile error: \(error)")
            await MainActor.run { isSaving = false }
            return false
        }
    }
    
    // MARK: - 便捷方法
    
    func updateBasicInfo(headline: String, bio: String, location: String, yearsOfExperience: Int) {
        profile.headline = headline
        profile.bio = bio
        profile.location = location
        profile.yearsOfExperience = yearsOfExperience
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func updateSkills(_ skills: [Skill]) {
        profile.skills = skills
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func addEducation(_ education: Education) {
        profile.educations.insert(education, at: 0)
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func updateEducation(_ education: Education) {
        if let index = profile.educations.firstIndex(where: { $0.id == education.id }) {
            profile.educations[index] = education
            saveToLocal()
            
            Task {
                _ = await saveProfile()
            }
        }
    }
    
    func deleteEducation(id: String) {
        profile.educations.removeAll { $0.id == id }
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func addExperience(_ experience: Experience) {
        profile.experiences.insert(experience, at: 0)
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func updateExperience(_ experience: Experience) {
        if let index = profile.experiences.firstIndex(where: { $0.id == experience.id }) {
            profile.experiences[index] = experience
            saveToLocal()
            
            Task {
                _ = await saveProfile()
            }
        }
    }
    
    func deleteExperience(id: String) {
        profile.experiences.removeAll { $0.id == id }
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func addProject(_ project: Project) {
        profile.projects.insert(project, at: 0)
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
    
    func updateProject(_ project: Project) {
        if let index = profile.projects.firstIndex(where: { $0.id == project.id }) {
            profile.projects[index] = project
            saveToLocal()
            
            Task {
                _ = await saveProfile()
            }
        }
    }
    
    func deleteProject(id: String) {
        profile.projects.removeAll { $0.id == id }
        saveToLocal()
        
        Task {
            _ = await saveProfile()
        }
    }
}

// MARK: - API Response Models

struct CareerProfileResponse: Codable {
    let userId: Int
    let profile: CareerProfile
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case profile
    }
}

struct UpdateCareerProfileRequest: Codable {
    let profile: CareerProfile
}

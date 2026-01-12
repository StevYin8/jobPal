import Foundation

// MARK: - 技能
struct Skill: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String = ""
    var level: Int = 3 // 1-5
    var category: String = "" // language, framework, tool, soft
    
    init(name: String = "", level: Int = 3, category: String = "") {
        self.id = UUID().uuidString
        self.name = name
        self.level = level
        self.category = category
    }
    
    var levelText: String {
        switch level {
        case 1: return "career.skill.level.beginner".localized
        case 2: return "career.skill.level.familiar".localized
        case 3: return "career.skill.level.proficient".localized
        case 4: return "career.skill.level.expert".localized
        case 5: return "career.skill.level.master".localized
        default: return "career.skill.level.proficient".localized
        }
    }
}

// MARK: - 教育经历
struct Education: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var school: String = ""
    var major: String = ""
    var degree: String = "" // high_school, associate, bachelor, master, phd
    var startDate: String = "" // YYYY-MM
    var endDate: String = ""
    var isCurrent: Bool = false
    var description: String = ""
    
    var degreeText: String {
        switch degree {
        case "high_school": return "career.degree.high_school".localized
        case "associate": return "career.degree.associate".localized
        case "bachelor": return "career.degree.bachelor".localized
        case "master": return "career.degree.master".localized
        case "phd": return "career.degree.phd".localized
        default: return ""
        }
    }
    
    var dateRangeText: String {
        guard !startDate.isEmpty else { return "" }
        let start = startDate.replacingOccurrences(of: "-", with: ".")
        if isCurrent { return "\(start) - " + "career.date.present".localized }
        if endDate.isEmpty { return start }
        return "\(start) - \(endDate.replacingOccurrences(of: "-", with: "."))"
    }
    
    enum CodingKeys: String, CodingKey {
        case id, school, major, degree, description
        case startDate = "start_date"
        case endDate = "end_date"
        case isCurrent = "is_current"
    }
}

// MARK: - 工作经历
struct Experience: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var company: String = ""
    var position: String = ""
    var startDate: String = ""
    var endDate: String = ""
    var isCurrent: Bool = false
    var description: String = ""
    var achievements: [String] = []
    
    var dateRangeText: String {
        guard !startDate.isEmpty else { return "" }
        let start = startDate.replacingOccurrences(of: "-", with: ".")
        if isCurrent { return "\(start) - " + "career.date.present".localized }
        if endDate.isEmpty { return start }
        return "\(start) - \(endDate.replacingOccurrences(of: "-", with: "."))"
    }
    
    enum CodingKeys: String, CodingKey {
        case id, company, position, description, achievements
        case startDate = "start_date"
        case endDate = "end_date"
        case isCurrent = "is_current"
    }
}

// MARK: - 项目经历
struct Project: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String = ""
    var role: String = ""
    var startDate: String = ""
    var endDate: String = ""
    var description: String = ""
    var highlights: [String] = []
    var techStack: [String] = []
    var link: String = ""
    
    var dateRangeText: String {
        guard !startDate.isEmpty else { return "" }
        let start = startDate.replacingOccurrences(of: "-", with: ".")
        if endDate.isEmpty { return start }
        return "\(start) - \(endDate.replacingOccurrences(of: "-", with: "."))"
    }
    
    enum CodingKeys: String, CodingKey {
        case id, name, role, description, highlights, link
        case startDate = "start_date"
        case endDate = "end_date"
        case techStack = "tech_stack"
    }
}

// MARK: - 完整职业档案
struct CareerProfile: Codable {
    var headline: String = ""
    var bio: String = ""
    var location: String = ""
    var yearsOfExperience: Int = 0
    var skills: [Skill] = []
    var educations: [Education] = []
    var experiences: [Experience] = []
    var projects: [Project] = []
    var languages: [String] = []
    var certifications: [String] = []
    var socialLinks: [String: String] = [:]
    var updatedAt: Date = Date()
    var completeness: Int = 0
    
    enum CodingKeys: String, CodingKey {
        case headline, bio, location, skills, educations, experiences, projects
        case languages, certifications
        case yearsOfExperience = "years_of_experience"
        case socialLinks = "social_links"
        case updatedAt = "updated_at"
        case completeness
    }
    
    mutating func calculateCompleteness() -> Int {
        var score = 0
        // 基本信息 20分
        if !headline.isEmpty { score += 5 }
        if !bio.isEmpty { score += 5 }
        if !location.isEmpty { score += 5 }
        if yearsOfExperience > 0 { score += 5 }
        // 技能 20分
        if !skills.isEmpty {
            score += min(20, skills.count * 4)
        }
        // 教育经历 20分
        if !educations.isEmpty { score += 20 }
        // 工作经历 30分
        if !experiences.isEmpty {
            score += min(30, experiences.count * 15)
        }
        // 项目经历 10分
        if !projects.isEmpty {
            score += min(10, projects.count * 5)
        }
        completeness = min(score, 100)
        return completeness
    }
}

// MARK: - 学历选项
struct DegreeOption: Identifiable {
    let id = UUID()
    let value: String
    let label: String
}

let DEGREE_OPTIONS: [DegreeOption] = [
    DegreeOption(value: "high_school", label: "career.degree.high_school".localized),
    DegreeOption(value: "associate", label: "career.degree.associate".localized),
    DegreeOption(value: "bachelor", label: "career.degree.bachelor".localized),
    DegreeOption(value: "master", label: "career.degree.master".localized),
    DegreeOption(value: "phd", label: "career.degree.phd".localized)
]

// MARK: - 预设技能列表
let PRESET_SKILLS: [String] = [
    "Java", "Python", "JavaScript", "TypeScript", "Go", "C++", "C#", "PHP", "Swift", "Kotlin",
    "React", "Vue", "Angular", "Node.js", "Spring", "Django", "Flask",
    "MySQL", "PostgreSQL", "MongoDB", "Redis", "Elasticsearch",
    "Docker", "Kubernetes", "AWS", "Azure", "GCP",
    "Git", "Linux", "CI/CD", "Microservices", "Distributed Systems",
    "Project Management", "Team Collaboration", "Communication", "Problem Solving"
]

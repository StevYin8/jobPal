import Foundation

struct ResumeInfo: Codable, Identifiable {
    let id = UUID()
    var personalInfo: PersonalInfo
    var workExperience: [WorkExperience]
    var education: [Education]
    var projects: [Project]
    var skills: [String]
    var jobTarget: JobTarget?
    
    init() {
        self.personalInfo = PersonalInfo()
        self.workExperience = []
        self.education = []
        self.projects = []
        self.skills = []
        self.jobTarget = nil
    }
}

struct PersonalInfo: Codable {
    var name: String = ""
    var email: String = ""
    var phone: String = ""
    var location: String = ""
    var summary: String = ""
    
    init() {}
}

struct WorkExperience: Codable, Identifiable {
    let id = UUID()
    var company: String = ""
    var position: String = ""
    var startDate: Date = Date()
    var endDate: Date? = nil
    var isCurrent: Bool = false
    var description: String = ""
    
    init() {}
}

struct Education: Codable, Identifiable {
    let id = UUID()
    var school: String = ""
    var degree: String = ""
    var major: String = ""
    var startDate: Date = Date()
    var endDate: Date = Date()
    var gpa: String = ""
    
    init() {}
}

struct Project: Codable, Identifiable {
    let id = UUID()
    var name: String = ""
    var description: String = ""
    var technologies: [String] = []
    var startDate: Date = Date()
    var endDate: Date? = nil
    
    init() {}
}

struct JobTarget: Codable {
    var position: String = ""
    var industry: String = ""
    var location: String = ""
    var salaryExpectation: String = ""
    
    init() {}
}
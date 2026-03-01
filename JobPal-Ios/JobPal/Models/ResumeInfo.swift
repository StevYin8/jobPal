//
//  ResumeInfo.swift
//  JobPal
//
//  Model for resume creation and optimization information
//

import Foundation

/// Basic personal information for resume
struct PersonalInfo: Codable, Equatable {
    var name: String = ""
    var phone: String = ""
    var email: String = ""
    var location: String = ""
    var linkedin: String = ""
    var github: String = ""
    
    /// Check if personal info is filled
    var isComplete: Bool {
        return !name.isEmpty && !phone.isEmpty && !email.isEmpty
    }
}

/// Career objective and job preferences
struct CareerObjective: Codable, Equatable {
    var targetPosition: String = ""
    var targetIndustry: String = ""
    var targetLocation: String = ""
    var expectedSalary: String = ""
    var workType: String = "全职" // 全职/兼职/实习
    
    /// Check if career objective is filled
    var isComplete: Bool {
        return !targetPosition.isEmpty && !targetIndustry.isEmpty
    }
}

/// Work experience item
struct WorkExperience: Codable, Identifiable, Equatable {
    var id = UUID()
    var companyName: String = ""
    var position: String = ""
    var startDate: Date?
    var endDate: Date?
    var isCurrent: Bool = false
    var description: String = ""
    var achievements: [String] = []
    
    /// Format date range for display
    var dateRange: String {
        guard let startDate = startDate else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        
        if isCurrent {
            return "\(formatter.string(from: startDate)) - 至今"
        } else if let endDate = endDate {
            return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
        } else {
            return formatter.string(from: startDate)
        }
    }
    
    /// Check if work experience is valid
    var isValid: Bool {
        return !companyName.isEmpty && !position.isEmpty && startDate != nil
    }
}

/// Education item
struct Education: Codable, Identifiable, Equatable {
    var id = UUID()
    var school: String = ""
    var major: String = ""
    var degree: String = ""
    var startDate: Date?
    var endDate: Date?
    var isCurrent: Bool = false
    
    /// Format date range for display
    var dateRange: String {
        guard let startDate = startDate else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        
        if isCurrent {
            return "\(formatter.string(from: startDate)) - 至今"
        } else if let endDate = endDate {
            return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
        } else {
            return formatter.string(from: startDate)
        }
    }
    
    /// Check if education is valid
    var isValid: Bool {
        return !school.isEmpty && !major.isEmpty && startDate != nil
    }
}

/// Project item
struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String = ""
    var role: String = ""
    var description: String = ""
    var technologies: [String] = []
    var highlights: [String] = []
    var link: String = ""
    
    /// Check if project is valid
    var isValid: Bool {
        return !name.isEmpty && !description.isEmpty
    }
}

/// Skills section
struct Skills: Codable, Equatable {
    var technicalSkills: [String] = []
    var softSkills: [String] = []
    var languages: [String] = []
    
    /// Check if skills are filled
    var hasSkills: Bool {
        return !technicalSkills.isEmpty || !softSkills.isEmpty || !languages.isEmpty
    }
}

/// Complete resume information model
struct ResumeInfo: Codable, Equatable {
    var personalInfo: PersonalInfo = PersonalInfo()
    var careerObjective: CareerObjective = CareerObjective()
    var workExperiences: [WorkExperience] = []
    var educations: [Education] = []
    var projects: [Project] = []
    var skills: Skills = Skills()
    var summary: String = ""
    
    /// Check if resume has enough content for optimization
    var hasContent: Bool {
        return personalInfo.isComplete ||
               careerObjective.isComplete ||
               !workExperiences.isEmpty ||
               !educations.isEmpty ||
               !projects.isEmpty ||
               skills.hasSkills ||
               !summary.isEmpty
    }
    
    /// Convert to text format for AI processing
    func toText() -> String {
        var textComponents: [String] = []
        
        // Personal info
        if personalInfo.isComplete {
            textComponents.append("姓名: \(personalInfo.name)")
            if !personalInfo.phone.isEmpty { textComponents.append("电话: \(personalInfo.phone)") }
            if !personalInfo.email.isEmpty { textComponents.append("邮箱: \(personalInfo.email)") }
            if !personalInfo.location.isEmpty { textComponents.append("地点: \(personalInfo.location)") }
            if !personalInfo.linkedin.isEmpty { textComponents.append("LinkedIn: \(personalInfo.linkedin)") }
            if !personalInfo.github.isEmpty { textComponents.append("GitHub: \(personalInfo.github)") }
            textComponents.append("")
        }
        
        // Career objective
        if careerObjective.isComplete {
            textComponents.append("求职意向:")
            if !careerObjective.targetPosition.isEmpty { textComponents.append("目标职位: \(careerObjective.targetPosition)") }
            if !careerObjective.targetIndustry.isEmpty { textComponents.append("目标行业: \(careerObjective.targetIndustry)") }
            if !careerObjective.targetLocation.isEmpty { textComponents.append("工作地点: \(careerObjective.targetLocation)") }
            if !careerObjective.expectedSalary.isEmpty { textComponents.append("期望薪资: \(careerObjective.expectedSalary)") }
            if !careerObjective.workType.isEmpty { textComponents.append("工作类型: \(careerObjective.workType)") }
            textComponents.append("")
        }
        
        // Summary
        if !summary.isEmpty {
            textComponents.append("个人简介:")
            textComponents.append(summary)
            textComponents.append("")
        }
        
        // Work experience
        if !workExperiences.isEmpty {
            textComponents.append("工作经历:")
            for exp in workExperiences where exp.isValid {
                textComponents.append("\(exp.companyName) - \(exp.position)")
                if !exp.dateRange.isEmpty { textComponents.append("时间: \(exp.dateRange)") }
                if !exp.description.isEmpty { textComponents.append("描述: \(exp.description)") }
                if !exp.achievements.isEmpty {
                    textComponents.append("成就:")
                    for achievement in exp.achievements {
                        textComponents.append("- \(achievement)")
                    }
                }
                textComponents.append("")
            }
        }
        
        // Education
        if !educations.isEmpty {
            textComponents.append("教育背景:")
            for edu in educations where edu.isValid {
                textComponents.append("\(edu.school) - \(edu.major) (\(edu.degree))")
                if !edu.dateRange.isEmpty { textComponents.append("时间: \(edu.dateRange)") }
                textComponents.append("")
            }
        }
        
        // Projects
        if !projects.isEmpty {
            textComponents.append("项目经历:")
            for proj in projects where proj.isValid {
                textComponents.append("\(proj.name) - \(proj.role)")
                if !proj.description.isEmpty { textComponents.append("描述: \(proj.description)") }
                if !proj.technologies.isEmpty {
                    textComponents.append("技术栈: \(proj.technologies.joined(separator: ", "))")
                }
                if !proj.highlights.isEmpty {
                    textComponents.append("亮点:")
                    for highlight in proj.highlights {
                        textComponents.append("- \(highlight)")
                    }
                }
                if !proj.link.isEmpty { textComponents.append("链接: \(proj.link)") }
                textComponents.append("")
            }
        }
        
        // Skills
        if skills.hasSkills {
            textComponents.append("技能:")
            if !skills.technicalSkills.isEmpty {
                textComponents.append("技术技能: \(skills.technicalSkills.joined(separator: ", "))")
            }
            if !skills.softSkills.isEmpty {
                textComponents.append("软技能: \(skills.softSkills.joined(separator: ", "))")
            }
            if !skills.languages.isEmpty {
                textComponents.append("语言能力: \(skills.languages.joined(separator: ", "))")
            }
            textComponents.append("")
        }
        
        return textComponents.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
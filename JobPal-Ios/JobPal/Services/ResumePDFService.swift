//
//  ResumePDFService.swift
//  JobPal
//
//  Service for generating resume PDFs from ResumeInfo data
//

import UIKit
import PDFKit

/// Service for generating professional resume PDFs
class ResumePDFService {
    
    static let shared = ResumePDFService()
    
    private init() {}
    
    // MARK: - PDF Generation
    
    /// Generate PDF from resume info
    /// - Parameters:
    ///   - resumeInfo: The resume information to convert
    ///   - title: Optional title for the PDF
    /// - Returns: URL of the generated PDF file, or nil if failed
    func generateResumePDF(from resumeInfo: ResumeInfo, title: String? = nil) -> URL? {
        // Convert resume info to markdown format
        let markdownContent = convertResumeInfoToMarkdown(resumeInfo)
        
        // Use existing PDF export service
        return PDFExportService.shared.generatePDF(from: markdownContent, title: title ?? "Resume_\(formattedDate())")
    }
    
    // MARK: - Markdown Conversion
    
    private func convertResumeInfoToMarkdown(_ resumeInfo: ResumeInfo) -> String {
        var markdown = ""
        
        // Header with name and contact info
        if let name = resumeInfo.basicInfo.name, !name.isEmpty {
            markdown += "# \(name)\n\n"
        }
        
        var contactItems: [String] = []
        if let phone = resumeInfo.basicInfo.phone, !phone.isEmpty {
            contactItems.append("📱 \(phone)")
        }
        if let email = resumeInfo.basicInfo.email, !email.isEmpty {
            contactItems.append("📧 \(email)")
        }
        if let location = resumeInfo.basicInfo.location, !location.isEmpty {
            contactItems.append("📍 \(location)")
        }
        if let linkedin = resumeInfo.basicInfo.linkedin, !linkedin.isEmpty {
            contactItems.append("[LinkedIn](\(linkedin))")
        }
        if let github = resumeInfo.basicInfo.github, !github.isEmpty {
            contactItems.append("[GitHub](\(github))")
        }
        
        if !contactItems.isEmpty {
            markdown += contactItems.joined(separator: " | ") + "\n\n"
        }
        
        // Professional Summary
        if let summary = resumeInfo.professionalSummary, !summary.isEmpty {
            markdown += "## 职业概述\n\n\(summary)\n\n"
        }
        
        // Work Experience
        if !resumeInfo.workExperience.isEmpty {
            markdown += "## 工作经历\n\n"
            for (index, experience) in resumeInfo.workExperience.enumerated() {
                if index > 0 {
                    markdown += "\n"
                }
                
                var companyLine = ""
                if let company = experience.company, !company.isEmpty {
                    companyLine += "**\(company)**"
                }
                if let position = experience.position, !position.isEmpty {
                    if !companyLine.isEmpty {
                        companyLine += " · "
                    }
                    companyLine += "\(position)"
                }
                
                if !companyLine.isEmpty {
                    markdown += companyLine + "\n"
                }
                
                // Date range
                var dateLine = ""
                if let startDate = experience.startDate {
                    dateLine += formatDate(startDate)
                }
                if let endDate = experience.endDate {
                    if !dateLine.isEmpty {
                        dateLine += " - "
                    }
                    if experience.isCurrent {
                        dateLine += "至今"
                    } else {
                        dateLine += formatDate(endDate)
                    }
                }
                
                if !dateLine.isEmpty {
                    markdown += "_\(dateLine)_\n"
                }
                
                // Description
                if let description = experience.description, !description.isEmpty {
                    markdown += "\n\(description)\n"
                }
                
                // Achievements
                if !experience.achievements.isEmpty {
                    markdown += "\n"
                    for achievement in experience.achievements {
                        if !achievement.isEmpty {
                            markdown += "- \(achievement)\n"
                        }
                    }
                }
            }
            markdown += "\n"
        }
        
        // Education
        if !resumeInfo.education.isEmpty {
            markdown += "## 教育背景\n\n"
            for (index, edu) in resumeInfo.education.enumerated() {
                if index > 0 {
                    markdown += "\n"
                }
                
                var schoolLine = ""
                if let school = edu.school, !school.isEmpty {
                    schoolLine += "**\(school)**"
                }
                if let major = edu.major, !major.isEmpty {
                    if !schoolLine.isEmpty {
                        schoolLine += " · "
                    }
                    schoolLine += "\(major)"
                }
                if let degree = edu.degree, !degree.isEmpty {
                    if !schoolLine.isEmpty {
                        schoolLine += " · "
                    }
                    schoolLine += "\(degree)"
                }
                
                if !schoolLine.isEmpty {
                    markdown += schoolLine + "\n"
                }
                
                // Date range
                var dateLine = ""
                if let startDate = edu.startDate {
                    dateLine += formatDate(startDate)
                }
                if let endDate = edu.endDate {
                    if !dateLine.isEmpty {
                        dateLine += " - "
                    }
                    if edu.isCurrent {
                        dateLine += "至今"
                    } else {
                        dateLine += formatDate(endDate)
                    }
                }
                
                if !dateLine.isEmpty {
                    markdown += "_\(dateLine)_\n"
                }
            }
            markdown += "\n"
        }
        
        // Projects
        if !resumeInfo.projects.isEmpty {
            markdown += "## 项目经历\n\n"
            for (index, project) in resumeInfo.projects.enumerated() {
                if index > 0 {
                    markdown += "\n"
                }
                
                if let name = project.name, !name.isEmpty {
                    markdown += "### \(name)\n"
                }
                
                var roleLine = ""
                if let role = project.role, !role.isEmpty {
                    roleLine += "**\(role)**"
                }
                if let techStack = project.techStack, !techStack.isEmpty {
                    if !roleLine.isEmpty {
                        roleLine += " · "
                    }
                    roleLine += "\(techStack.joined(separator: ", "))"
                }
                
                if !roleLine.isEmpty {
                    markdown += roleLine + "\n"
                }
                
                if let description = project.description, !description.isEmpty {
                    markdown += "\n\(description)\n"
                }
                
                if !project.highlights.isEmpty {
                    markdown += "\n"
                    for highlight in project.highlights {
                        if !highlight.isEmpty {
                            markdown += "- \(highlight)\n"
                        }
                    }
                }
                
                if let link = project.link, !link.isEmpty {
                    markdown += "\n[项目链接](\(link))\n"
                }
            }
            markdown += "\n"
        }
        
        // Skills
        if !resumeInfo.skills.isEmpty {
            markdown += "## 专业技能\n\n"
            var skillCategories: [String: [String]] = [:]
            
            for skill in resumeInfo.skills {
                let category = skill.category ?? "其他"
                if var categorySkills = skillCategories[category] {
                    categorySkills.append(skill.name)
                    skillCategories[category] = categorySkills
                } else {
                    skillCategories[category] = [skill.name]
                }
            }
            
            for (category, skills) in skillCategories {
                markdown += "**\(category):** \(skills.joined(separator: "、"))\n\n"
            }
        }
        
        // Certifications
        if !resumeInfo.certifications.isEmpty {
            markdown += "## 证书资质\n\n"
            for cert in resumeInfo.certifications {
                if let name = cert.name, !name.isEmpty {
                    markdown += "- **\(name)**"
                    if let issuer = cert.issuer, !issuer.isEmpty {
                        markdown += "（\(issuer)）"
                    }
                    if let date = cert.date {
                        markdown += " · \(formatDate(date))"
                    }
                    markdown += "\n"
                }
            }
            markdown += "\n"
        }
        
        // Languages
        if !resumeInfo.languages.isEmpty {
            markdown += "## 语言能力\n\n"
            for lang in resumeInfo.languages {
                if let name = lang.name, !name.isEmpty {
                    markdown += "- **\(name)**"
                    if let proficiency = lang.proficiency, !proficiency.isEmpty {
                        markdown += "（\(proficiency)）"
                    }
                    markdown += "\n"
                }
            }
            markdown += "\n"
        }
        
        return markdown.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    // MARK: - Helper Methods
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        return formatter.string(from: date)
    }
    
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: Date())
    }
}
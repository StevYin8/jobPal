import Foundation
import SwiftUI

class ResumeBuilderViewModel: ObservableObject {
    @Published var personalInfo = PersonalInfo()
    @Published var workExperiences: [WorkExperience] = []
    @Published var educationExperiences: [EducationExperience] = []
    @Published var projectExperiences: [ProjectExperience] = []
    @Published var skills: [String] = []
    @Published var jobTarget = JobTarget()
    
    @Published var isGenerating = false
    @Published var generatedResumeURL: URL?
    @Published var errorMessage: String?
    
    // 添加新的工作经历
    func addWorkExperience() {
        workExperiences.append(WorkExperience())
    }
    
    // 删除工作经历
    func removeWorkExperience(at index: Int) {
        workExperiences.remove(at: index)
    }
    
    // 添加教育经历
    func addEducationExperience() {
        educationExperiences.append(EducationExperience())
    }
    
    // 删除教育经历
    func removeEducationExperience(at index: Int) {
        educationExperiences.remove(at: index)
    }
    
    // 添加项目经历
    func addProjectExperience() {
        projectExperiences.append(ProjectExperience())
    }
    
    // 删除项目经历
    func removeProjectExperience(at index: Int) {
        projectExperiences.remove(at: index)
    }
    
    // 添加技能
    func addSkill(_ skill: String) {
        if !skill.isEmpty && !skills.contains(skill) {
            skills.append(skill)
        }
    }
    
    // 删除技能
    func removeSkill(at index: Int) {
        skills.remove(at: index)
    }
    
    // 生成简历
    func generateResume() {
        isGenerating = true
        errorMessage = nil
        
        // 这里应该调用 AI 服务来生成简历
        // 由于我们没有实际的 AI 服务，这里模拟生成过程
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            DispatchQueue.main.async {
                // 模拟生成 PDF 文件
                let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let fileName = "AI_Resume_\(Date().timeIntervalSince1970).pdf"
                let fileURL = documentsDirectory.appendingPathComponent(fileName)
                
                // 创建一个简单的 PDF 内容（实际应用中应该使用 PDFKit 生成真实的简历）
                let pdfContent = self.createPDFContent()
                do {
                    try pdfContent.write(to: fileURL)
                    self.generatedResumeURL = fileURL
                } catch {
                    self.errorMessage = "Failed to generate resume: \(error.localizedDescription)"
                }
                
                self.isGenerating = false
            }
        }
    }
    
    private func createPDFContent() -> Data {
        // 这里应该使用 PDFKit 创建真实的简历 PDF
        // 为了简化，返回一个空的 PDF 数据
        let emptyPDF = """
        %PDF-1.4
        1 0 obj
        <</Type/Catalog/Pages 2 0 R>>
        endobj
        2 0 obj
        <</Type/Pages/Count 1/Kids[3 0 R]>>
        endobj
        3 0 obj
        <</Type/Page/MediaBox[0 0 612 792]/Parent 2 0 R/Resources<<>>/Contents 4 0 R>>
        endobj
        4 0 obj
        <</Length 44>>
        stream
        BT
        /F1 24 Tf
        50 700 Td
        (AI Generated Resume) Tj
        ET
        endstream
        endobj
        xref
        0 5
        0000000000 65535 f 
        0000000010 00000 n 
        0000000053 00000 n 
        0000000102 00000 n 
        0000000198 00000 n 
        trailer
        <</Size 5/Root 1 0 R>>
        %%EOF
        """.data(using: .utf8)!
        
        return emptyPDF
    }
}

// 个人信息模型
struct PersonalInfo {
    var name: String = ""
    var phone: String = ""
    var email: String = ""
    var location: String = ""
    var summary: String = ""
}

// 工作经历模型
struct WorkExperience {
    var company: String = ""
    var position: String = ""
    var startDate: Date = Date()
    var endDate: Date? = nil
    var isCurrent: Bool = false
    var description: String = ""
}

// 教育经历模型
struct EducationExperience {
    var school: String = ""
    var degree: String = ""
    var major: String = ""
    var startDate: Date = Date()
    var endDate: Date = Date()
    var gpa: String = ""
}

// 项目经历模型
struct ProjectExperience {
    var name: String = ""
    var role: String = ""
    var startDate: Date = Date()
    var endDate: Date? = nil
    var description: String = ""
    var technologies: String = ""
}

// 求职目标模型
struct JobTarget {
    var position: String = ""
    var industry: String = ""
    var expectedSalary: String = ""
    var preferredLocation: String = ""
}
import Foundation
import PDFKit
import UIKit

// MARK: - PDFExportService
/// PDF 导出服务
class PDFExportService {
    
    static let shared = PDFExportService()
    
    private init() {}
    
    /// 从文本内容生成 PDF（兼容旧接口）
    func generatePDF(from content: String, title: String) -> URL? {
        // 创建 PDF 渲染格式
        let pdfMetaData = [
            kCGPDFContextCreator: "JobPal",
            kCGPDFContextTitle: title
        ]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]
        
        // A4 尺寸
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        
        do {
            let data = try renderer.pdfData { context in
                context.beginPage()
                
                // 设置字体和颜色
                let font = UIFont.systemFont(ofSize: 12)
                let color = UIColor.black
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: color
                ]
                
                // 渲染文本
                let textRect = CGRect(x: 50, y: 50, width: pageRect.width - 100, height: pageRect.height - 100)
                let attributedString = NSAttributedString(string: content, attributes: attributes)
                attributedString.draw(in: textRect)
            }
            
            // 保存到临时文件
            let fileName = "\(title).pdf"
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try data.write(to: tempURL)
            
            return tempURL
        } catch {
            print("PDF generation error: \(error)")
            return nil
        }
    }
    
    /// 获取文件大小
    func getFileSize(at url: URL) -> String {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            if let fileSize = attributes[.size] as? Int64 {
                let formatter = ByteCountFormatter()
                formatter.allowedUnits = [.useKB, .useMB]
                formatter.countStyle = .file
                return formatter.string(fromByteCount: fileSize)
            }
        } catch {
            print("Error getting file size: \(error)")
        }
        return "未知"
    }
    
    /// 导出简历为 PDF
    func exportToPDF(
        document: ResumeDocument,
        template: ResumeTemplate
    ) async throws -> URL {
        // 创建 PDF 渲染视图
        let renderer = ResumePDFRenderer(document: document, template: template)
        let pdfData = try await renderer.render()
        
        // 保存到临时文件
        let fileName = "Resume_\(document.id.uuidString.prefix(8))_v\(document.version).pdf"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        
        try pdfData.write(to: tempURL)
        
        return tempURL
    }
    
    /// 检查导出风险
    func checkExportRisk(document: ResumeDocument) -> ExportRiskResult {
        let pendingSuggestions = document.suggestedItems.filter { $0.status == .pending }
        
        if pendingSuggestions.isEmpty {
            return ExportRiskResult(
                hasRisk: false,
                warningMessage: nil,
                pendingCount: 0
            )
        }
        
        let warningMessage = """
        您有 \(pendingSuggestions.count) 条建议补充项尚未处理：
        
        \(formatPendingSuggestions(pendingSuggestions))
        
        导出的简历可能不完整。是否继续导出？
        """
        
        return ExportRiskResult(
            hasRisk: true,
            warningMessage: warningMessage,
            pendingCount: pendingSuggestions.count
        )
    }
    
    private func formatPendingSuggestions(_ items: [SuggestedItem]) -> String {
        let grouped = Dictionary(grouping: items, by: { $0.section })
        return grouped.map { section, items in
            "• \(section.displayName): \(items.count) 项"
        }.joined(separator: "\n")
    }
}

// MARK: - Export Risk Result

struct ExportRiskResult {
    let hasRisk: Bool
    let warningMessage: String?
    let pendingCount: Int
}

// MARK: - Resume PDF Renderer

class ResumePDFRenderer {
    
    let document: ResumeDocument
    let template: ResumeTemplate
    
    // PDF 配置
    private let pageWidth: CGFloat = 595.2  // A4 宽度 (points)
    private let pageHeight: CGFloat = 841.8 // A4 高度 (points)
    private let margin: CGFloat = 50
    
    // 字体配置
    private let titleFont = UIFont.systemFont(ofSize: 24, weight: .bold)
    private let headingFont = UIFont.systemFont(ofSize: 14, weight: .semibold)
    private let bodyFont = UIFont.systemFont(ofSize: 11)
    private let smallFont = UIFont.systemFont(ofSize: 10)
    
    // 颜色配置
    private let primaryColor = UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)
    private let secondaryColor = UIColor(red: 0.4, green: 0.4, blue: 0.4, alpha: 1.0)
    private let accentColor = UIColor.systemBlue
    
    init(document: ResumeDocument, template: ResumeTemplate) {
        self.document = document
        self.template = template
    }
    
    func render() async throws -> Data {
        let pdfData = NSMutableData()
        
        UIGraphicsBeginPDFContextToData(pdfData, CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), nil)
        
        var currentY = pageHeight - margin
        
        // 开始新页面
        UIGraphicsBeginPDFPage()
        
        // 渲染各模块
        currentY = renderHeader(currentY)
        currentY = renderBasicInfo(currentY)
        currentY = renderEducation(currentY)
        currentY = renderWorkExperience(currentY)
        currentY = renderProjects(currentY)
        currentY = renderSkills(currentY)
        currentY = renderSummary(currentY)
        
        UIGraphicsEndPDFContext()
        
        return pdfData as Data
    }
    
    // MARK: - Render Methods
    
    private func renderHeader(_ startY: CGFloat) -> CGFloat {
        var y = startY
        
        // 姓名
        let name = document.sections.basicInfo.name
        if !name.isEmpty {
            let nameAttrs: [NSAttributedString.Key: Any] = [
                .font: titleFont,
                .foregroundColor: primaryColor
            ]
            let nameSize = (name as NSString).size(withAttributes: nameAttrs)
            (name as NSString).draw(in: CGRect(x: margin, y: y - nameSize.height, width: pageWidth - 2 * margin, height: nameSize.height), withAttributes: nameAttrs)
            y -= nameSize.height + 10
        }
        
        // 联系信息
        let contactParts = [
            document.sections.basicInfo.email,
            document.sections.basicInfo.phone,
            document.sections.basicInfo.location
        ].filter { !$0.isEmpty }
        
        if !contactParts.isEmpty {
            let contactText = contactParts.joined(separator: " | ")
            let contactAttrs: [NSAttributedString.Key: Any] = [
                .font: smallFont,
                .foregroundColor: secondaryColor
            ]
            let contactSize = (contactText as NSString).size(withAttributes: contactAttrs)
            (contactText as NSString).draw(in: CGRect(x: margin, y: y - contactSize.height, width: pageWidth - 2 * margin, height: contactSize.height), withAttributes: contactAttrs)
            y -= contactSize.height + 20
        }
        
        // 分隔线
        drawDivider(at: y)
        y -= 20
        
        return y
    }
    
    private func renderBasicInfo(_ startY: CGFloat) -> CGFloat {
        // 基本信息已在 header 显示，这里可以添加链接
        var y = startY
        let links = [
            document.sections.basicInfo.linkedIn,
            document.sections.basicInfo.github,
            document.sections.basicInfo.website
        ].filter { !$0.isEmpty }
        
        if !links.isEmpty {
            let linksText = links.joined(separator: " | ")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: smallFont,
                .foregroundColor: accentColor
            ]
            let size = (linksText as NSString).size(withAttributes: attrs)
            (linksText as NSString).draw(in: CGRect(x: margin, y: y - size.height, width: pageWidth - 2 * margin, height: size.height), withAttributes: attrs)
            y -= size.height + 15
        }
        
        return y
    }
    
    private func renderEducation(_ startY: CGFloat) -> CGFloat {
        guard !document.sections.education.items.isEmpty else { return startY }
        
        var y = renderSectionTitle("教育背景", startY)
        
        for edu in document.sections.education.items {
            y = renderEducationItem(edu, y)
        }
        
        return y - 10
    }
    
    private func renderEducationItem(_ edu: EducationItem, _ startY: CGFloat) -> CGFloat {
        var y = startY
        
        // 学校 + 学位
        let headerText = "\(edu.school) · \(edu.degree)"
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: headingFont,
            .foregroundColor: primaryColor
        ]
        let headerSize = (headerText as NSString).size(withAttributes: headerAttrs)
        (headerText as NSString).draw(in: CGRect(x: margin, y: y - headerSize.height, width: pageWidth - 2 * margin, height: headerSize.height), withAttributes: headerAttrs)
        y -= headerSize.height + 5
        
        // 专业 + 时间
        let detailText = "\(edu.major) · \(formatDateRange(edu.startDate, edu.endDate))"
        let detailAttrs: [NSAttributedString.Key: Any] = [
            .font: smallFont,
            .foregroundColor: secondaryColor
        ]
        let detailSize = (detailText as NSString).size(withAttributes: detailAttrs)
        (detailText as NSString).draw(in: CGRect(x: margin, y: y - detailSize.height, width: pageWidth - 2 * margin, height: detailSize.height), withAttributes: detailAttrs)
        y -= detailSize.height + 8
        
        return y
    }
    
    private func renderWorkExperience(_ startY: CGFloat) -> CGFloat {
        guard !document.sections.workExperience.items.isEmpty else { return startY }
        
        var y = renderSectionTitle("工作经历", startY)
        
        for work in document.sections.workExperience.items {
            y = renderWorkItem(work, y)
        }
        
        return y - 10
    }
    
    private func renderWorkItem(_ work: WorkExperienceItem, _ startY: CGFloat) -> CGFloat {
        var y = startY
        
        // 公司 + 职位
        let headerText = "\(work.company) · \(work.position)"
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: headingFont,
            .foregroundColor: primaryColor
        ]
        let headerSize = (headerText as NSString).size(withAttributes: headerAttrs)
        (headerText as NSString).draw(in: CGRect(x: margin, y: y - headerSize.height, width: pageWidth - 2 * margin, height: headerSize.height), withAttributes: headerAttrs)
        y -= headerSize.height + 5
        
        // 时间
        let dateText = formatDateRange(work.startDate, work.endDate)
        let dateAttrs: [NSAttributedString.Key: Any] = [
            .font: smallFont,
            .foregroundColor: secondaryColor
        ]
        let dateSize = (dateText as NSString).size(withAttributes: dateAttrs)
        (dateText as NSString).draw(in: CGRect(x: margin, y: y - dateSize.height, width: pageWidth - 2 * margin, height: dateSize.height), withAttributes: dateAttrs)
        y -= dateSize.height + 8
        
        // 描述
        if !work.description.isEmpty {
            y = renderMultilineText(work.description, y, font: bodyFont)
        }
        
        // 成就
        if !work.achievements.isEmpty {
            for achievement in work.achievements {
                y = renderBulletPoint(achievement, y)
            }
        }
        
        y -= 10
        return y
    }
    
    private func renderProjects(_ startY: CGFloat) -> CGFloat {
        guard !document.sections.projects.items.isEmpty else { return startY }
        
        var y = renderSectionTitle("项目经历", startY)
        
        for project in document.sections.projects.items {
            y = renderProjectItem(project, y)
        }
        
        return y - 10
    }
    
    private func renderProjectItem(_ project: ResumeProjectEntry, _ startY: CGFloat) -> CGFloat {
        var y = startY
        
        // 项目名 + 角色
        let headerText = "\(project.name)" + (project.role.isEmpty ? "" : " · \(project.role)")
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: headingFont,
            .foregroundColor: primaryColor
        ]
        let headerSize = (headerText as NSString).size(withAttributes: headerAttrs)
        (headerText as NSString).draw(in: CGRect(x: margin, y: y - headerSize.height, width: pageWidth - 2 * margin, height: headerSize.height), withAttributes: headerAttrs)
        y -= headerSize.height + 5
        
        // 技术栈
        if !project.technologies.isEmpty {
            let techText = project.technologies.joined(separator: " · ")
            let techAttrs: [NSAttributedString.Key: Any] = [
                .font: smallFont,
                .foregroundColor: accentColor
            ]
            let techSize = (techText as NSString).size(withAttributes: techAttrs)
            (techText as NSString).draw(in: CGRect(x: margin, y: y - techSize.height, width: pageWidth - 2 * margin, height: techSize.height), withAttributes: techAttrs)
            y -= techSize.height + 8
        }
        
        // 描述
        if !project.description.isEmpty {
            y = renderMultilineText(project.description, y, font: bodyFont)
        }
        
        y -= 10
        return y
    }
    
    private func renderSkills(_ startY: CGFloat) -> CGFloat {
        let skills = document.sections.skills
        guard !skills.technicalSkills.isEmpty || !skills.languages.isEmpty || !skills.certifications.isEmpty else { return startY }
        
        var y = renderSectionTitle("技能证书", startY)
        
        // 技术技能
        for category in skills.technicalSkills {
            let text = "\(category.name): \(category.skills.joined(separator: ", "))"
            y = renderBulletPoint(text, y)
        }
        
        // 语言
        if !skills.languages.isEmpty {
            let text = "语言能力: " + skills.languages.joined(separator: ", ")
            y = renderBulletPoint(text, y)
        }
        
        // 证书
        for cert in skills.certifications {
            let text = cert.name + (cert.issuer.isEmpty ? "" : " (\(cert.issuer))")
            y = renderBulletPoint(text, y)
        }
        
        return y - 10
    }
    
    private func renderSummary(_ startY: CGFloat) -> CGFloat {
        let summary = document.sections.summary
        guard !summary.content.isEmpty else { return startY }
        
        var y = renderSectionTitle("自我评价", startY)
        y = renderMultilineText(summary.content, y, font: bodyFont)
        
        return y - 10
    }
    
    // MARK: - Helper Methods
    
    private func renderSectionTitle(_ title: String, _ startY: CGFloat) -> CGFloat {
        var y = startY
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: headingFont,
            .foregroundColor: primaryColor
        ]
        let size = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(in: CGRect(x: margin, y: y - size.height, width: pageWidth - 2 * margin, height: size.height), withAttributes: attrs)
        y -= size.height + 5
        
        drawDivider(at: y)
        y -= 15
        
        return y
    }
    
    private func renderBulletPoint(_ text: String, _ startY: CGFloat) -> CGFloat {
        var y = startY
        
        let bulletText = "• \(text)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: primaryColor
        ]
        let size = (bulletText as NSString).size(withAttributes: attrs)
        (bulletText as NSString).draw(in: CGRect(x: margin + 10, y: y - size.height, width: pageWidth - 2 * margin - 10, height: size.height), withAttributes: attrs)
        y -= size.height + 5
        
        return y
    }
    
    private func renderMultilineText(_ text: String, _ startY: CGFloat, font: UIFont) -> CGFloat {
        var y = startY
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: primaryColor
        ]
        
        let textSize = (text as NSString).boundingRect(
            with: CGSize(width: pageWidth - 2 * margin, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        
        (text as NSString).draw(in: CGRect(x: margin, y: y - textSize.height, width: pageWidth - 2 * margin, height: textSize.height), withAttributes: attrs)
        y -= textSize.height + 8
        
        return y
    }
    
    private func drawDivider(at y: CGFloat) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: margin, y: y))
        path.addLine(to: CGPoint(x: pageWidth - margin, y: y))
        path.lineWidth = 0.5
        secondaryColor.setStroke()
        path.stroke()
    }
    
    private func formatDateRange(_ start: Date, _ end: Date?) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM"
        
        let startStr = formatter.string(from: start)
        let endStr = end.map { formatter.string(from: $0) } ?? "至今"
        
        return "\(startStr) - \(endStr)"
    }
}

import UIKit

final class CareerProfilePDFService {
    static let shared = CareerProfilePDFService()

    private init() {}

    func generatePDF(from profile: CareerProfile) -> URL? {
        let fileName = "JobPal_Career_Profile_\(Self.fileDateFormatter.string(from: Date())).pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        let renderer = UIGraphicsPDFRenderer(bounds: Self.pageRect)

        do {
            let data = renderer.pdfData { context in
                var writer = PDFPageWriter(context: context)
                writer.beginPage()
                writer.renderHeader(profile)
                writer.renderSummary(profile)
                writer.renderExperience(profile.experiences)
                writer.renderProjects(profile.projects)
                writer.renderEducation(profile.educations)
                writer.renderSkills(profile.skills, languages: profile.languages, certifications: profile.certifications)
            }
            try data.write(to: url)
            return url
        } catch {
            print("Career profile PDF generation error: \(error)")
            return nil
        }
    }

    private static let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private static let fileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmm"
        return formatter
    }()
}

private struct PDFPageWriter {
    let context: UIGraphicsPDFRendererContext

    private let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private let margin: CGFloat = 44
    private var y: CGFloat = 44

    private let titleFont = UIFont.systemFont(ofSize: 24, weight: .bold)
    private let subtitleFont = UIFont.systemFont(ofSize: 11, weight: .medium)
    private let sectionFont = UIFont.systemFont(ofSize: 13, weight: .bold)
    private let headlineFont = UIFont.systemFont(ofSize: 11, weight: .semibold)
    private let bodyFont = UIFont.systemFont(ofSize: 10.5)
    private let smallFont = UIFont.systemFont(ofSize: 9.5)

    private let textColor = UIColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 1)
    private let secondaryColor = UIColor(red: 0.35, green: 0.40, blue: 0.50, alpha: 1)
    private let accentColor = UIColor(red: 0.05, green: 0.35, blue: 0.95, alpha: 1)
    private let dividerColor = UIColor(red: 0.84, green: 0.88, blue: 0.94, alpha: 1)

    init(context: UIGraphicsPDFRendererContext) {
        self.context = context
    }

    mutating func beginPage() {
        context.beginPage()
        y = margin
    }

    mutating func renderHeader(_ profile: CareerProfile) {
        let title = profile.headline.isEmpty ? "JobPal 职业档案" : profile.headline
        drawText(title, font: titleFont, color: textColor, spacingAfter: 7)

        var contact = [String]()
        if !profile.location.isEmpty { contact.append(profile.location) }
        if profile.yearsOfExperience > 0 { contact.append("\(profile.yearsOfExperience) 年经验") }
        contact.append(contentsOf: profile.socialLinks.values.filter { !$0.isEmpty })
        if !contact.isEmpty {
            drawText(contact.joined(separator: "  |  "), font: subtitleFont, color: secondaryColor, spacingAfter: 14)
        }

        drawDivider()
        y += 10
    }

    mutating func renderSummary(_ profile: CareerProfile) {
        guard !profile.bio.isEmpty else { return }
        renderSection("个人简介")
        drawText(profile.bio, font: bodyFont, color: textColor, spacingAfter: 12)
    }

    mutating func renderExperience(_ experiences: [Experience]) {
        guard !experiences.isEmpty else { return }
        renderSection("工作经历")
        for experience in experiences {
            let title = [experience.company, experience.position].filter { !$0.isEmpty }.joined(separator: " · ")
            renderEntry(title: title, meta: experience.dateRangeText)
            if !experience.description.isEmpty {
                drawText(experience.description, font: bodyFont, color: textColor, spacingAfter: 5)
            }
            for achievement in experience.achievements {
                drawBullet(achievement)
            }
            y += 6
        }
    }

    mutating func renderProjects(_ projects: [Project]) {
        guard !projects.isEmpty else { return }
        renderSection("项目经历")
        for project in projects {
            let title = [project.name, project.role].filter { !$0.isEmpty }.joined(separator: " · ")
            renderEntry(title: title, meta: project.dateRangeText)
            if !project.description.isEmpty {
                drawText(project.description, font: bodyFont, color: textColor, spacingAfter: 5)
            }
            for highlight in project.highlights {
                drawBullet(highlight)
            }
            if !project.techStack.isEmpty {
                drawText("技术栈：" + project.techStack.joined(separator: "、"), font: smallFont, color: accentColor, spacingAfter: 4)
            }
            y += 6
        }
    }

    mutating func renderEducation(_ educations: [Education]) {
        guard !educations.isEmpty else { return }
        renderSection("教育经历")
        for education in educations {
            let title = [education.school, education.major, education.degreeText].filter { !$0.isEmpty }.joined(separator: " · ")
            renderEntry(title: title, meta: education.dateRangeText)
            if !education.description.isEmpty {
                drawText(education.description, font: smallFont, color: secondaryColor, spacingAfter: 6)
            }
        }
    }

    mutating func renderSkills(_ skills: [Skill], languages: [String], certifications: [String]) {
        guard !skills.isEmpty || !languages.isEmpty || !certifications.isEmpty else { return }
        renderSection("技能与证书")
        if !skills.isEmpty {
            drawText(skills.map(\.name).joined(separator: "、"), font: bodyFont, color: textColor, spacingAfter: 7)
        }
        if !languages.isEmpty {
            drawText("语言：" + languages.joined(separator: "、"), font: smallFont, color: secondaryColor, spacingAfter: 5)
        }
        if !certifications.isEmpty {
            drawText("证书：" + certifications.joined(separator: "、"), font: smallFont, color: secondaryColor, spacingAfter: 5)
        }
    }

    private mutating func renderSection(_ title: String) {
        ensureSpace(42)
        drawText(title, font: sectionFont, color: accentColor, spacingAfter: 4)
        drawDivider()
        y += 8
    }

    private mutating func renderEntry(title: String, meta: String) {
        ensureSpace(48)
        let cleanTitle = title.isEmpty ? "未命名经历" : title
        drawText(cleanTitle, font: headlineFont, color: textColor, spacingAfter: 3)
        if !meta.isEmpty {
            drawText(meta, font: smallFont, color: secondaryColor, spacingAfter: 5)
        }
    }

    private mutating func drawBullet(_ text: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = 0
        paragraph.headIndent = 12
        let attributed = NSAttributedString(
            string: "• \(text)",
            attributes: [
                .font: bodyFont,
                .foregroundColor: textColor,
                .paragraphStyle: paragraph
            ]
        )
        drawAttributed(attributed, spacingAfter: 4)
    }

    private mutating func drawText(_ text: String, font: UIFont, color: UIColor, spacingAfter: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
        )
        drawAttributed(attributed, spacingAfter: spacingAfter)
    }

    private mutating func drawAttributed(_ attributed: NSAttributedString, spacingAfter: CGFloat) {
        let width = pageRect.width - margin * 2
        let height = attributed.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).height.rounded(.up)
        ensureSpace(height + spacingAfter)
        attributed.draw(in: CGRect(x: margin, y: y, width: width, height: height))
        y += height + spacingAfter
    }

    private mutating func drawDivider() {
        ensureSpace(2)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: margin, y: y))
        path.addLine(to: CGPoint(x: pageRect.width - margin, y: y))
        path.lineWidth = 0.6
        dividerColor.setStroke()
        path.stroke()
    }

    private mutating func ensureSpace(_ needed: CGFloat) {
        if y + needed > pageRect.height - margin {
            context.beginPage()
            y = margin
        }
    }
}

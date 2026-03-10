import Foundation
import UIKit
import CoreText

struct AIResumePDFDocument {
    let fileName: String
    let candidateName: String
    let targetTitle: String
    let contactLine: String
    let summaryTitle: String
    let summary: String
    let experienceItems: [String]
    let projectTitle: String
    let projectItems: [String]
    let skillsTitle: String
    let skillsLine: String
    let educationItems: [String]
}

final class AIResumePDFTemplateService {
    static let shared = AIResumePDFTemplateService()

    private init() {}

    func generatePDF(document: AIResumePDFDocument) -> URL? {
        let pageWidth: CGFloat = 595
        let pageHeight: CGFloat = 842
        let margin: CGFloat = 42
        let contentWidth = pageWidth - margin * 2

        let attributed = buildDocument(document: document, contentWidth: contentWidth)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: document.fileName,
            kCGPDFContextCreator as String: "JobPal"
        ]

        let bounds = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        let pdfData = renderer.pdfData { context in
            let framesetter = CTFramesetterCreateWithAttributedString(attributed)
            var currentIndex = 0
            let totalLength = attributed.length

            while currentIndex < totalLength {
                context.beginPage()
                let drawRect = CGRect(x: margin, y: margin, width: contentWidth, height: pageHeight - margin * 2)
                let path = CGPath(rect: drawRect, transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(currentIndex, 0), path, nil)

                guard let cgContext = UIGraphicsGetCurrentContext() else { break }
                cgContext.saveGState()
                cgContext.textMatrix = .identity
                cgContext.translateBy(x: 0, y: pageHeight)
                cgContext.scaleBy(x: 1, y: -1)
                CTFrameDraw(frame, cgContext)
                cgContext.restoreGState()

                let visible = CTFrameGetVisibleStringRange(frame)
                currentIndex += visible.length
            }
        }

        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsURL.appendingPathComponent(document.fileName).appendingPathExtension("pdf")

        do {
            try pdfData.write(to: fileURL)
            return fileURL
        } catch {
            print("❌ Failed to save templated resume PDF: \(error)")
            return nil
        }
    }

    private func buildDocument(document: AIResumePDFDocument, contentWidth: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()

        let nameStyle = NSMutableParagraphStyle()
        nameStyle.alignment = .center
        nameStyle.paragraphSpacing = 6

        let centeredMetaStyle = NSMutableParagraphStyle()
        centeredMetaStyle.alignment = .center
        centeredMetaStyle.paragraphSpacing = 4

        let sectionStyle = NSMutableParagraphStyle()
        sectionStyle.paragraphSpacing = 8
        sectionStyle.lineSpacing = 4

        let bodyStyle = NSMutableParagraphStyle()
        bodyStyle.paragraphSpacing = 8
        bodyStyle.lineSpacing = 5

        let bulletStyle = NSMutableParagraphStyle()
        bulletStyle.firstLineHeadIndent = 14
        bulletStyle.headIndent = 24
        bulletStyle.lineSpacing = 5
        bulletStyle.paragraphSpacing = 4

        result.append(NSAttributedString(
            string: document.candidateName + "\n",
            attributes: [
                .font: UIFont.systemFont(ofSize: 28, weight: .semibold),
                .foregroundColor: UIColor.black,
                .paragraphStyle: nameStyle
            ]
        ))

        if !document.targetTitle.isEmpty {
            result.append(NSAttributedString(
                string: document.targetTitle + "\n",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 13, weight: .medium),
                    .foregroundColor: UIColor.darkGray,
                    .paragraphStyle: centeredMetaStyle
                ]
            ))
        }

        if !document.contactLine.isEmpty {
            result.append(NSAttributedString(
                string: document.contactLine + "\n\n",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 11),
                    .foregroundColor: UIColor.gray,
                    .paragraphStyle: centeredMetaStyle
                ]
            ))
        }

        appendSection(title: document.summaryTitle, content: [document.summary], into: result, sectionStyle: sectionStyle, bodyStyle: bodyStyle)
        appendSection(title: "工作经历", content: document.experienceItems, into: result, sectionStyle: sectionStyle, bodyStyle: bulletStyle)
        appendSection(title: document.projectTitle, content: document.projectItems, into: result, sectionStyle: sectionStyle, bodyStyle: bulletStyle)
        appendSection(title: document.skillsTitle, content: document.skillsLine.isEmpty ? [] : [document.skillsLine], into: result, sectionStyle: sectionStyle, bodyStyle: bodyStyle)
        appendSection(title: "教育背景", content: document.educationItems, into: result, sectionStyle: sectionStyle, bodyStyle: bulletStyle)

        return result
    }

    private func appendSection(title: String, content: [String], into result: NSMutableAttributedString, sectionStyle: NSParagraphStyle, bodyStyle: NSParagraphStyle) {
        let normalized = content.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !normalized.isEmpty else { return }

        result.append(NSAttributedString(
            string: title + "\n",
            attributes: [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: UIColor.black,
                .paragraphStyle: sectionStyle,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ]
        ))

        for item in normalized {
            let isBullet = item.contains("\n") || item.count > 60
            let text = isBullet ? "• " + item.replacingOccurrences(of: "\n", with: "\n  ") : item
            result.append(NSAttributedString(
                string: text + "\n",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 11.5),
                    .foregroundColor: UIColor.darkText,
                    .paragraphStyle: bodyStyle
                ]
            ))
        }

        result.append(NSAttributedString(string: "\n"))
    }
}

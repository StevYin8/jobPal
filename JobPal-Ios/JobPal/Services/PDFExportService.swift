//
//  PDFExportService.swift
//  JobPal
//
//  Service for exporting AI chat content to PDF
//

import UIKit
import PDFKit

/// Service for generating PDFs from AI chat content
class PDFExportService {
    
    static let shared = PDFExportService()
    
    private init() {}
    
    // MARK: - PDF Generation
    
    /// Generate PDF from markdown content
    /// - Parameters:
    ///   - content: The markdown content to convert
    ///   - title: Optional title for the PDF
    /// - Returns: URL of the generated PDF file, or nil if failed
    func generatePDF(from content: String, title: String? = nil) -> URL? {
        let pageWidth: CGFloat = 612 // US Letter width in points
        let pageHeight: CGFloat = 792 // US Letter height in points
        let margin: CGFloat = 50
        let contentWidth = pageWidth - (margin * 2)
        
        // Parse markdown and create attributed string
        let attributedContent = parseMarkdownToAttributedString(content)
        
        // Calculate content height
        let textStorage = NSTextStorage(attributedString: attributedContent)
        let textContainer = NSTextContainer(size: CGSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude))
        let layoutManager = NSLayoutManager()
        
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)
        
        textContainer.lineFragmentPadding = 0
        layoutManager.glyphRange(for: textContainer)
        let contentHeight = layoutManager.usedRect(for: textContainer).height
        
        // Create PDF renderer
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title ?? "AI_Resume_\(formattedDate())",
            kCGPDFContextCreator as String: "JobPal"
        ]
        
        let pdfBounds = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let renderer = UIGraphicsPDFRenderer(bounds: pdfBounds, format: format)
        
        // Generate PDF data
        let pdfData = renderer.pdfData { context in
            var currentY: CGFloat = margin
            var pageStarted = false
            
            // Draw title if provided
            let titleHeight: CGFloat = title != nil ? 60 : 0
            
            func startNewPage() {
                context.beginPage()
                pageStarted = true
                currentY = margin
                
                // Draw title on first page
                if title != nil && context.pdfContextBounds.origin == .zero {
                    drawTitle(title!, in: context, at: CGPoint(x: margin, y: currentY), width: contentWidth)
                    currentY += titleHeight
                }
                
                // Draw header line
                let headerLine = UIBezierPath()
                headerLine.move(to: CGPoint(x: margin, y: currentY))
                headerLine.addLine(to: CGPoint(x: pageWidth - margin, y: currentY))
                UIColor.systemGray4.setStroke()
                headerLine.lineWidth = 0.5
                headerLine.stroke()
                currentY += 20
            }
            
            // Start first page
            startNewPage()
            
            // Draw content using text kit
            let drawRect = CGRect(x: margin, y: currentY, width: contentWidth, height: pageHeight - currentY - margin)
            
            // Create framesetter for multi-page rendering
            let framesetter = CTFramesetterCreateWithAttributedString(attributedContent)
            var currentIndex = 0
            let totalLength = attributedContent.length
            
            while currentIndex < totalLength {
                if !pageStarted {
                    startNewPage()
                }
                
                let availableHeight = pageHeight - currentY - margin
                let path = CGPath(rect: CGRect(x: margin, y: margin, width: contentWidth, height: availableHeight), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(currentIndex, 0), path, nil)
                
                // Get graphics context and flip coordinates
                guard let cgContext = UIGraphicsGetCurrentContext() else { break }
                cgContext.saveGState()
                cgContext.translateBy(x: 0, y: pageHeight)
                cgContext.scaleBy(x: 1.0, y: -1.0)
                
                CTFrameDraw(frame, cgContext)
                cgContext.restoreGState()
                
                // Calculate how much was rendered
                let frameRange = CTFrameGetVisibleStringRange(frame)
                currentIndex += frameRange.length
                
                pageStarted = false
            }
            
            // Draw footer with page number and date
            drawFooter(in: context, pageWidth: pageWidth, pageHeight: pageHeight, margin: margin)
        }
        
        // Save to documents directory
        let fileName = (title ?? "AI_Resume_\(formattedDate())").replacingOccurrences(of: " ", with: "_") + ".pdf"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsURL.appendingPathComponent(fileName)
        
        do {
            try pdfData.write(to: fileURL)
            return fileURL
        } catch {
            print("❌ Failed to save PDF: \(error)")
            return nil
        }
    }
    
    // MARK: - Markdown Parsing
    
    private func parseMarkdownToAttributedString(_ markdown: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        
        let defaultFont = UIFont.systemFont(ofSize: 12)
        let boldFont = UIFont.boldSystemFont(ofSize: 12)
        let italicFont = UIFont.italicSystemFont(ofSize: 12)
        let h1Font = UIFont.boldSystemFont(ofSize: 18)
        let h2Font = UIFont.boldSystemFont(ofSize: 16)
        let h3Font = UIFont.boldSystemFont(ofSize: 14)
        let codeFont = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4
        paragraphStyle.paragraphSpacing = 8
        
        let lines = markdown.components(separatedBy: "\n")
        var inCodeBlock = false
        var codeBlockContent = ""
        
        for (index, line) in lines.enumerated() {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            // Handle code blocks
            if trimmedLine.hasPrefix("```") {
                if inCodeBlock {
                    // End code block
                    let codeAttrs: [NSAttributedString.Key: Any] = [
                        .font: codeFont,
                        .foregroundColor: UIColor.darkGray,
                        .backgroundColor: UIColor.systemGray6,
                        .paragraphStyle: paragraphStyle
                    ]
                    result.append(NSAttributedString(string: codeBlockContent + "\n\n", attributes: codeAttrs))
                    codeBlockContent = ""
                    inCodeBlock = false
                } else {
                    inCodeBlock = true
                }
                continue
            }
            
            if inCodeBlock {
                codeBlockContent += line + "\n"
                continue
            }
            
            // Skip empty lines but add spacing
            if trimmedLine.isEmpty {
                if index > 0 {
                    result.append(NSAttributedString(string: "\n"))
                }
                continue
            }
            
            // Handle headings
            if trimmedLine.hasPrefix("### ") {
                let text = String(trimmedLine.dropFirst(4))
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: h3Font,
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: paragraphStyle
                ]
                result.append(NSAttributedString(string: text + "\n", attributes: attrs))
                continue
            }
            
            if trimmedLine.hasPrefix("## ") {
                let text = String(trimmedLine.dropFirst(3))
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: h2Font,
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: paragraphStyle
                ]
                result.append(NSAttributedString(string: text + "\n", attributes: attrs))
                continue
            }
            
            if trimmedLine.hasPrefix("# ") {
                let text = String(trimmedLine.dropFirst(2))
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: h1Font,
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: paragraphStyle
                ]
                result.append(NSAttributedString(string: text + "\n", attributes: attrs))
                continue
            }
            
            // Handle blockquotes
            if trimmedLine.hasPrefix(">") {
                let text = String(trimmedLine.dropFirst()).trimmingCharacters(in: .whitespaces)
                let quoteStyle = NSMutableParagraphStyle()
                quoteStyle.firstLineHeadIndent = 20
                quoteStyle.headIndent = 20
                quoteStyle.lineSpacing = 4
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: italicFont,
                    .foregroundColor: UIColor.darkGray,
                    .paragraphStyle: quoteStyle
                ]
                result.append(NSAttributedString(string: "│ " + text + "\n", attributes: attrs))
                continue
            }
            
            // Handle bullet lists
            if trimmedLine.hasPrefix("- ") || trimmedLine.hasPrefix("* ") || trimmedLine.hasPrefix("• ") {
                let text = String(trimmedLine.dropFirst(2))
                let listStyle = NSMutableParagraphStyle()
                listStyle.firstLineHeadIndent = 15
                listStyle.headIndent = 25
                listStyle.lineSpacing = 4
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: defaultFont,
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: listStyle
                ]
                result.append(NSAttributedString(string: "• " + text + "\n", attributes: attrs))
                continue
            }
            
            // Handle numbered lists
            if let match = trimmedLine.range(of: #"^(\d+)\.\s"#, options: .regularExpression) {
                let number = String(trimmedLine[match]).trimmingCharacters(in: .whitespaces)
                let text = String(trimmedLine[match.upperBound...])
                let listStyle = NSMutableParagraphStyle()
                listStyle.firstLineHeadIndent = 15
                listStyle.headIndent = 30
                listStyle.lineSpacing = 4
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: defaultFont,
                    .foregroundColor: UIColor.black,
                    .paragraphStyle: listStyle
                ]
                result.append(NSAttributedString(string: number + " " + text + "\n", attributes: attrs))
                continue
            }
            
            // Handle horizontal rules
            if trimmedLine.hasPrefix("---") || trimmedLine.hasPrefix("***") {
                result.append(NSAttributedString(string: "\n─────────────────────────\n\n"))
                continue
            }
            
            // Regular paragraph with inline formatting
            let processedLine = processInlineMarkdown(trimmedLine, defaultFont: defaultFont, boldFont: boldFont, italicFont: italicFont, codeFont: codeFont)
            let attrs: [NSAttributedString.Key: Any] = [
                .paragraphStyle: paragraphStyle
            ]
            let mutableLine = NSMutableAttributedString(attributedString: processedLine)
            mutableLine.addAttributes(attrs, range: NSRange(location: 0, length: mutableLine.length))
            result.append(mutableLine)
            result.append(NSAttributedString(string: "\n"))
        }
        
        return result
    }
    
    private func processInlineMarkdown(_ text: String, defaultFont: UIFont, boldFont: UIFont, italicFont: UIFont, codeFont: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: defaultFont,
            .foregroundColor: UIColor.black
        ])
        
        // Process bold: **text**
        let boldPattern = "\\*\\*(.+?)\\*\\*"
        if let regex = try? NSRegularExpression(pattern: boldPattern, options: []) {
            let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count))
            for match in matches.reversed() {
                if let range = Range(match.range, in: text),
                   let innerRange = Range(match.range(at: 1), in: text) {
                    let boldText = String(text[innerRange])
                    result.replaceCharacters(in: match.range, with: NSAttributedString(string: boldText, attributes: [
                        .font: boldFont,
                        .foregroundColor: UIColor.black
                    ]))
                }
            }
        }
        
        // Process inline code: `code`
        let codePattern = "`([^`]+)`"
        if let regex = try? NSRegularExpression(pattern: codePattern, options: []) {
            let currentText = result.string
            let matches = regex.matches(in: currentText, options: [], range: NSRange(location: 0, length: currentText.utf16.count))
            for match in matches.reversed() {
                if let innerRange = Range(match.range(at: 1), in: currentText) {
                    let codeText = String(currentText[innerRange])
                    result.replaceCharacters(in: match.range, with: NSAttributedString(string: codeText, attributes: [
                        .font: codeFont,
                        .foregroundColor: UIColor.darkGray,
                        .backgroundColor: UIColor.systemGray6
                    ]))
                }
            }
        }
        
        return result
    }
    
    // MARK: - Drawing Helpers
    
    private func drawTitle(_ title: String, in context: UIGraphicsPDFRendererContext, at point: CGPoint, width: CGFloat) {
        let titleFont = UIFont.boldSystemFont(ofSize: 20)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: UIColor.black
        ]
        
        let titleRect = CGRect(x: point.x, y: point.y, width: width, height: 30)
        title.draw(in: titleRect, withAttributes: titleAttrs)
    }
    
    private func drawFooter(in context: UIGraphicsPDFRendererContext, pageWidth: CGFloat, pageHeight: CGFloat, margin: CGFloat) {
        let footerFont = UIFont.systemFont(ofSize: 10)
        let footerAttrs: [NSAttributedString.Key: Any] = [
            .font: footerFont,
            .foregroundColor: UIColor.gray
        ]
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm"
        let dateString = dateFormatter.string(from: Date())
        
        let footerText = "Generated by JobPal · \(dateString)"
        let footerRect = CGRect(x: margin, y: pageHeight - margin + 10, width: pageWidth - margin * 2, height: 20)
        footerText.draw(in: footerRect, withAttributes: footerAttrs)
    }
    
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: Date())
    }
    
    // MARK: - File Size Helper
    
    func getFileSize(at url: URL) -> String {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            if let fileSize = attributes[.size] as? Int64 {
                if fileSize < 1024 {
                    return "\(fileSize) B"
                } else if fileSize < 1024 * 1024 {
                    let sizeInKB = Double(fileSize) / 1024.0
                    return String(format: "%.1f KB", sizeInKB)
                } else {
                    let sizeInMB = Double(fileSize) / (1024.0 * 1024.0)
                    return String(format: "%.1f MB", sizeInMB)
                }
            }
        } catch {
            print("Error getting file size: \(error)")
        }
        return "未知"
    }
}

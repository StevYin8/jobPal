//
//  ResumeTextExtractor.swift
//  JobPal
//
//  Utility to extract text content from resume files (PDF, etc.)
//

import Foundation
import PDFKit

class ResumeTextExtractor {
    static let shared = ResumeTextExtractor()
    static let aiSupportedExtensions: Set<String> = ["pdf", "txt"]

    private init() {}
    
    static func isSupportedForAI(fileExtension: String) -> Bool {
        aiSupportedExtensions.contains(fileExtension.lowercased())
    }

    /// Extract text from a resume file
    /// - Parameter resume: The resume to extract text from
    /// - Returns: Extracted text content, or nil if extraction fails
    func extractText(from resume: Resume) -> String? {
        guard let fileURL = resume.fileURL else {
            print("❌ Resume has no file URL")
            return nil
        }
        
        // Check if file exists and is accessible
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            print("❌ Resume file does not exist at: \(fileURL.path)")
            return nil
        }
        
        // Start accessing security-scoped resource if needed
        let shouldStopAccessing = fileURL.startAccessingSecurityScopedResource()
        defer {
            if shouldStopAccessing {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }
        
        let fileExtension = fileURL.pathExtension.lowercased()
        
        switch fileExtension {
        case "pdf":
            return extractTextFromPDF(at: fileURL)
        case "txt":
            return extractTextFromTextFile(at: fileURL)
        case "doc", "docx":
            // TODO: Implement Word document parsing if needed
            print("⚠️ Word document parsing not implemented")
            return nil
        default:
            print("⚠️ Unsupported file type: \(fileExtension)")
            return nil
        }
    }
    
    /// Extract text from PDF file
    private func extractTextFromPDF(at url: URL) -> String? {
        guard let pdfDocument = PDFDocument(url: url) else {
            print("❌ Failed to open PDF document")
            return nil
        }
        
        var extractedText = ""
        
        for pageIndex in 0..<pdfDocument.pageCount {
            guard let page = pdfDocument.page(at: pageIndex) else { continue }
            
            if let pageText = page.string {
                extractedText += pageText
                extractedText += "\n"
            }
        }
        
        // Clean up the text
        let cleanedText = cleanText(extractedText)
        
        if cleanedText.isEmpty {
            print("⚠️ PDF extraction returned empty text")
            return nil
        }
        
        print("✅ Extracted \(cleanedText.count) characters from PDF (full content)")
        return cleanedText
    }
    
    /// Extract text from plain text file
    private func extractTextFromTextFile(at url: URL) -> String? {
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let cleanedText = cleanText(text)
            return cleanedText
        } catch {
            print("❌ Failed to read text file: \(error)")
            return nil
        }
    }
    
    /// 估算简历页数，用于输入统计展示
    func estimatedPageCount(from resume: Resume) -> Int {
        guard let fileURL = resume.fileURL else { return 0 }
        let fileExtension = fileURL.pathExtension.lowercased()

        if fileExtension == "pdf", let pdfDocument = PDFDocument(url: fileURL) {
            return max(1, pdfDocument.pageCount)
        }

        if fileExtension == "txt", let text = try? String(contentsOf: fileURL, encoding: .utf8) {
            let lineCount = text.components(separatedBy: .newlines).count
            return max(1, Int(ceil(Double(lineCount) / 45.0)))
        }

        return 1
    }

    /// Clean extracted text
    private func cleanText(_ text: String) -> String {
        // Remove excessive whitespace and newlines
        var cleaned = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        
        // Remove multiple consecutive spaces
        while cleaned.contains("  ") {
            cleaned = cleaned.replacingOccurrences(of: "  ", with: " ")
        }
        
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

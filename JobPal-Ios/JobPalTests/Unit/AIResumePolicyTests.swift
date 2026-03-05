import Foundation
import Testing
@testable import JobPal

struct AIResumePolicyTests {

    @Test("文件类型策略：仅 PDF/TXT 支持 AI 解析")
    func supportedFileTypeStrategy() {
        #expect(ResumeTextExtractor.isSupportedForAI(fileExtension: "pdf"))
        #expect(ResumeTextExtractor.isSupportedForAI(fileExtension: "txt"))
        #expect(!ResumeTextExtractor.isSupportedForAI(fileExtension: "docx"))
        #expect(!ResumeTextExtractor.isSupportedForAI(fileExtension: "rtf"))
    }

    @Test("错误码映射：RATE_LIMIT_EXCEEDED")
    func errorCodeMappingRateLimit() {
        let mapped = AIService.mapAPIError(code: "RATE_LIMIT_EXCEEDED", message: "配额不足")
        if case .rateLimitExceeded(let message) = mapped {
            #expect(message == "配额不足")
        } else {
            Issue.record("expected rateLimitExceeded")
        }
    }

    @Test("错误码映射：PERMISSION_DENIED")
    func errorCodeMappingPermissionDenied() {
        let mapped = AIService.mapAPIError(code: "PERMISSION_DENIED", message: "需要专业版")
        if case .permissionDenied(let message) = mapped {
            #expect(message == "需要专业版")
        } else {
            Issue.record("expected permissionDenied")
        }
    }

    @Test("错误码映射：MODEL_ERROR")
    func errorCodeMappingModelError() {
        let mapped = AIService.mapAPIError(code: "MODEL_ERROR", message: "模型异常")
        if case .modelError(let message) = mapped {
            #expect(message == "模型异常")
        } else {
            Issue.record("expected modelError")
        }
    }

    @Test("错误码映射：OUTPUT_SCHEMA_INVALID")
    func errorCodeMappingOutputSchemaInvalid() {
        let mapped = AIService.mapAPIError(code: "OUTPUT_SCHEMA_INVALID", message: "结构异常")
        if case .outputSchemaInvalid(let message) = mapped {
            #expect(message == "结构异常")
        } else {
            Issue.record("expected outputSchemaInvalid")
        }
    }

    @Test("错误码映射：OUTPUT_EMPTY")
    func errorCodeMappingOutputEmpty() {
        let mapped = AIService.mapAPIError(code: "OUTPUT_EMPTY", message: "输出为空")
        if case .outputEmpty(let message) = mapped {
            #expect(message == "输出为空")
        } else {
            Issue.record("expected outputEmpty")
        }
    }

    @Test("错误码映射：OUTPUT_PARSE_FAILED")
    func errorCodeMappingOutputParseFailed() {
        let mapped = AIService.mapAPIError(code: "OUTPUT_PARSE_FAILED", message: "解析失败")
        if case .outputParseFailed(let message) = mapped {
            #expect(message == "解析失败")
        } else {
            Issue.record("expected outputParseFailed")
        }
    }

    @Test("保存格式策略：Markdown/TXT 可用，PDF 预留")
    func saveFormatPolicy() {
        #expect(AIResumeSaveFormat.markdown.isAvailable)
        #expect(AIResumeSaveFormat.txt.isAvailable)
        #expect(!AIResumeSaveFormat.pdf.isAvailable)

        #expect(AIResumeSaveFormatPolicy.fileExtension(for: .markdown) == "md")
        #expect(AIResumeSaveFormatPolicy.fileExtension(for: .txt) == "txt")
        #expect(AIResumeSaveFormatPolicy.fileTypeLabel(for: .markdown) == "MD")
        #expect(AIResumeSaveFormatPolicy.fileTypeLabel(for: .txt) == "TXT")
    }
}

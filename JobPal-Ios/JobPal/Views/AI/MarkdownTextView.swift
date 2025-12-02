//
//  MarkdownTextView.swift
//  JobPal
//
//  Markdown rendering for AI chat responses
//

import SwiftUI

/// A view that renders Markdown text with proper styling
struct MarkdownTextView: View {
    let text: String
    let isUserMessage: Bool
    
    init(_ text: String, isUserMessage: Bool = false) {
        self.text = text
        self.isUserMessage = isUserMessage
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(parseBlocks().enumerated()), id: \.offset) { _, block in
                renderBlock(block)
            }
        }
    }
    
    // MARK: - Block Types
    
    private enum MarkdownBlock {
        case heading(level: Int, text: String)
        case paragraph(text: String)
        case bulletList(items: [String])
        case numberedList(items: [String])
        case codeBlock(language: String?, code: String)
        case horizontalRule
        case blockquote(text: String)
    }
    
    // MARK: - Parsing
    
    private func parseBlocks() -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        let lines = text.components(separatedBy: "\n")
        var i = 0
        
        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            // Skip empty lines
            if trimmed.isEmpty {
                i += 1
                continue
            }
            
            // Horizontal rule
            if trimmed.hasPrefix("---") || trimmed.hasPrefix("***") || trimmed.hasPrefix("___") {
                blocks.append(.horizontalRule)
                i += 1
                continue
            }
            
            // Heading
            if let headingMatch = parseHeading(trimmed) {
                blocks.append(headingMatch)
                i += 1
                continue
            }
            
            // Code block
            if trimmed.hasPrefix("```") {
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.codeBlock(language: language.isEmpty ? nil : language, code: codeLines.joined(separator: "\n")))
                i += 1
                continue
            }
            
            // Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let currentLine = lines[i].trimmingCharacters(in: .whitespaces)
                    if currentLine.hasPrefix(">") {
                        let quotedText = String(currentLine.dropFirst()).trimmingCharacters(in: .whitespaces)
                        // Only append non-empty lines
                        if !quotedText.isEmpty {
                            quoteLines.append(quotedText)
                        }
                        i += 1
                    } else if currentLine.isEmpty {
                        i += 1
                        break
                    } else {
                        break
                    }
                }
                // Filter out empty lines and join with space for cleaner display
                let cleanedText = quoteLines.filter { !$0.isEmpty }.joined(separator: " ")
                if !cleanedText.isEmpty {
                    blocks.append(.blockquote(text: cleanedText))
                }
                continue
            }
            
            // Bullet list
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("• ") {
                var items: [String] = []
                while i < lines.count {
                    let currentLine = lines[i].trimmingCharacters(in: .whitespaces)
                    if currentLine.hasPrefix("- ") {
                        items.append(String(currentLine.dropFirst(2)))
                        i += 1
                    } else if currentLine.hasPrefix("* ") {
                        items.append(String(currentLine.dropFirst(2)))
                        i += 1
                    } else if currentLine.hasPrefix("• ") {
                        items.append(String(currentLine.dropFirst(2)))
                        i += 1
                    } else if currentLine.isEmpty {
                        i += 1
                        break
                    } else {
                        break
                    }
                }
                blocks.append(.bulletList(items: items))
                continue
            }
            
            // Numbered list
            if let _ = trimmed.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                var items: [String] = []
                while i < lines.count {
                    let currentLine = lines[i].trimmingCharacters(in: .whitespaces)
                    if let range = currentLine.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                        items.append(String(currentLine[range.upperBound...]))
                        i += 1
                    } else if currentLine.isEmpty {
                        i += 1
                        break
                    } else {
                        break
                    }
                }
                blocks.append(.numberedList(items: items))
                continue
            }
            
            // Regular paragraph
            var paragraphLines: [String] = []
            while i < lines.count {
                let currentLine = lines[i]
                let currentTrimmed = currentLine.trimmingCharacters(in: .whitespaces)
                
                if currentTrimmed.isEmpty ||
                   currentTrimmed.hasPrefix("#") ||
                   currentTrimmed.hasPrefix("```") ||
                   currentTrimmed.hasPrefix(">") ||
                   currentTrimmed.hasPrefix("- ") ||
                   currentTrimmed.hasPrefix("* ") ||
                   currentTrimmed.hasPrefix("---") {
                    break
                }
                
                if let _ = currentTrimmed.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                    break
                }
                
                paragraphLines.append(currentTrimmed)
                i += 1
            }
            
            if !paragraphLines.isEmpty {
                blocks.append(.paragraph(text: paragraphLines.joined(separator: " ")))
            }
        }
        
        return blocks
    }
    
    private func parseHeading(_ line: String) -> MarkdownBlock? {
        if line.hasPrefix("### ") {
            return .heading(level: 3, text: String(line.dropFirst(4)))
        } else if line.hasPrefix("## ") {
            return .heading(level: 2, text: String(line.dropFirst(3)))
        } else if line.hasPrefix("# ") {
            return .heading(level: 1, text: String(line.dropFirst(2)))
        }
        return nil
    }
    
    // MARK: - Rendering
    
    @ViewBuilder
    private func renderBlock(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            renderHeading(level: level, text: text)
        case .paragraph(let text):
            renderInlineText(text)
        case .bulletList(let items):
            renderBulletList(items)
        case .numberedList(let items):
            renderNumberedList(items)
        case .codeBlock(_, let code):
            renderCodeBlock(code)
        case .horizontalRule:
            Divider()
                .padding(.vertical, 4)
        case .blockquote(let text):
            renderBlockquote(text)
        }
    }
    
    private func renderHeading(level: Int, text: String) -> some View {
        Text(text)
            .font(headingFont(for: level))
            .fontWeight(.semibold)
            .foregroundColor(isUserMessage ? .white : .primaryText)
            .padding(.top, level == 1 ? 8 : 4)
    }
    
    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: return .title3
        case 2: return .headline
        default: return .subheadline
        }
    }
    
    private func renderInlineText(_ text: String) -> some View {
        Text(parseInlineMarkdown(text))
            .font(.body)
            .foregroundColor(isUserMessage ? .white : .primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    private func parseInlineMarkdown(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        
        // Bold: **text** or __text__
        if let boldRange = text.range(of: #"\*\*(.+?)\*\*"#, options: .regularExpression) {
            let boldText = String(text[boldRange]).replacingOccurrences(of: "**", with: "")
            if let attrRange = result.range(of: String(text[boldRange])) {
                result.replaceSubrange(attrRange, with: AttributedString(boldText))
                if let newRange = result.range(of: boldText) {
                    result[newRange].font = .body.bold()
                }
            }
        }
        
        // Inline code: `code`
        if let codeRange = text.range(of: #"`([^`]+)`"#, options: .regularExpression) {
            let codeText = String(text[codeRange]).replacingOccurrences(of: "`", with: "")
            if let attrRange = result.range(of: String(text[codeRange])) {
                result.replaceSubrange(attrRange, with: AttributedString(codeText))
                if let newRange = result.range(of: codeText) {
                    result[newRange].font = .system(.body, design: .monospaced)
                    result[newRange].backgroundColor = isUserMessage ? .white.opacity(0.2) : Color.tertiaryBackground
                }
            }
        }
        
        return result
    }
    
    private func renderBulletList(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 8) {
                    Text("•")
                        .font(.body)
                        .foregroundColor(isUserMessage ? .white.opacity(0.8) : .secondaryText)
                    renderInlineText(item)
                }
            }
        }
    }
    
    private func renderNumberedList(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(index + 1).")
                        .font(.body)
                        .foregroundColor(isUserMessage ? .white.opacity(0.8) : .secondaryText)
                        .frame(minWidth: 20, alignment: .trailing)
                    renderInlineText(item)
                }
            }
        }
    }
    
    private func renderCodeBlock(_ code: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(isUserMessage ? .white : .primaryText)
                .padding(12)
        }
        .background(isUserMessage ? Color.white.opacity(0.15) : Color.tertiaryBackground)
        .cornerRadius(8)
    }
    
    private func renderBlockquote(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(isUserMessage ? Color.white.opacity(0.5) : Color.primaryAccent)
                .frame(width: 3)
            
            renderInlineText(text)
                .italic()
                .foregroundColor(isUserMessage ? .white.opacity(0.9) : .secondaryText)
                .padding(.leading, 12)
                .padding(.vertical, 6)
        }
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isUserMessage ? Color.white.opacity(0.1) : Color.primaryAccent.opacity(0.08))
                .padding(.leading, 3)
        )
    }
}

// MARK: - Preview

struct MarkdownTextView_Previews: PreviewProvider {
    static let sampleMarkdown = """
    # 简历优化建议
    
    ## 核心问题
    
    根据您的简历，我发现以下几个可以改进的地方：
    
    1. **工作经历描述**不够具体
    2. 缺少量化的成果数据
    3. 技能部分可以更加突出
    
    ### 具体建议
    
    - 使用 STAR 法则描述项目经验
    - 添加具体的数字和百分比
    - 突出与目标岗位相关的技能
    
    > 记住：好的简历应该让招聘者在 6 秒内看到你的价值
    
    ```swift
    let resume = Resume()
    resume.optimize()
    ```
    
    ---
    
    如果您有任何问题，随时问我！
    """
    
    static var previews: some View {
        ScrollView {
            VStack(spacing: 20) {
                // AI message
                MarkdownTextView(sampleMarkdown, isUserMessage: false)
                    .padding(14)
                    .background(Color.tertiaryBackground)
                    .cornerRadius(16)
                
                // User message
                MarkdownTextView("我想找一份**大模型**相关的工作", isUserMessage: true)
                    .padding(14)
                    .background(Color.primaryAccent)
                    .cornerRadius(16)
            }
            .padding()
        }
        .background(Color.background)
    }
}

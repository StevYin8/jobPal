import Foundation
import CoreFoundation

// Decode MIME locally for protected message browsing and candidate classification.
enum MailMIME {
    static func headers(_ value: String) -> [String: String] {
        let unfolded = value.replacingOccurrences(of: "\r\n[ \\t]+", with: " ", options: .regularExpression)
        var result: [String: String] = [:]
        for line in unfolded.components(separatedBy: "\r\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            result[String(line[..<colon]).lowercased()] = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    static func decodeHeader(_ value: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?=") else { return value }
        var result = value.replacingOccurrences(of: "(?<=\\?=)\\s+(?==\\?)", with: "", options: .regularExpression)
        for match in regex.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
            let parts = (1...3).map { String(result[Range(match.range(at: $0), in: result)!]) }
            let data = parts[1].lowercased() == "b" ? Data(base64Encoded: parts[2]) : quotedPrintable(parts[2].replacingOccurrences(of: "_", with: " "))
            if let data, let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: text(data, charset: parts[0]))
            }
        }
        return result
    }

    static func body(_ data: Data) -> (headers: [String: String], text: String) {
        body(data, depth: 0)
    }

    private static func body(_ data: Data, depth: Int) -> (headers: [String: String], text: String) {
        guard depth < 20 else { return ([:], "") }
        // Latin-1 preserves every byte until the MIME charset is known.
        let raw = String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
        guard let split = raw.range(of: "\r\n\r\n") else { return ([:], "") }
        let fields = headers(String(raw[..<split.lowerBound]))
        let content = String(raw[split.upperBound...])
        let type = fields["content-type"] ?? "text/plain"
        if fields["content-disposition"]?.lowercased().hasPrefix("attachment") == true { return (fields, "") }
        if type.lowercased().hasPrefix("multipart/"), let boundary = parameter("boundary", in: type) {
            let children = content.components(separatedBy: "--" + boundary).dropFirst().prefix(while: { !$0.hasPrefix("--") }).map {
                // Swift treats CRLF as one Character; removing two truncates
                // the first MIME header and can expose attachment text.
                body(($0.hasPrefix("\r\n") ? String($0.dropFirst()) : $0).data(using: .isoLatin1) ?? Data(), depth: depth + 1)
            }
            let readable = children.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if type.lowercased().hasPrefix("multipart/alternative") {
                let plain = readable.first { ($0.headers["content-type"] ?? "text/plain").lowercased().hasPrefix("text/plain") }
                return (fields, plain?.text ?? readable.first?.text ?? "")
            }
            return (fields, readable.map(\.text).joined(separator: "\n\n"))
        }
        guard type.lowercased().hasPrefix("text/") else { return (fields, "") }
        let encoding = fields["content-transfer-encoding"]?.lowercased()
        let decoded: Data
        if encoding == "base64" { decoded = Data(base64Encoded: content, options: .ignoreUnknownCharacters) ?? Data() }
        else if encoding == "quoted-printable" { decoded = quotedPrintable(content) }
        else { decoded = content.data(using: .isoLatin1) ?? Data(content.utf8) }
        let value = text(decoded, charset: parameter("charset", in: type) ?? "utf-8")
        return (fields, type.lowercased().hasPrefix("text/html") ? readableHTML(value) : normalizedText(value))
    }

    static func normalizedText(_ value: String) -> String {
        value.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func readableHTML(_ value: String) -> String {
        var result = value
        // Remove non-content before stripping tags so CSS and scripts cannot leak into previews.
        for element in ["head", "style", "script", "noscript"] {
            result = result.replacingOccurrences(of: "<" + element + #"\b[^>]*>[\s\S]*?</"# + element + ">",
                                                 with: "", options: [.regularExpression, .caseInsensitive])
        }
        result = result.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<br\b[^>]*>|</(?:p|div|tr|h[1-6]|table|ul|ol)\s*>"#, with: "\n\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<li\b[^>]*>"#, with: "\n• ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)</(?:td|th)\s*>"#, with: "  ", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let entities = ["nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "ndash": "–", "mdash": "—", "hellip": "…", "copy": "©"]
        if let regex = try? NSRegularExpression(pattern: #"&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);"#) {
            for match in regex.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
                guard let nameRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range, in: result) else { continue }
                let name = String(result[nameRange])
                var replacement = entities[name]
                if name.hasPrefix("#") {
                    let hex = name.lowercased().hasPrefix("#x")
                    if let number = UInt32(name.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10),
                       let scalar = UnicodeScalar(number) { replacement = String(scalar) }
                }
                if let replacement { result.replaceSubrange(fullRange, with: replacement) }
            }
        }
        return normalizedText(result)
    }

    static func renderableDocument(_ html: String) -> String {
        """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="no-referrer">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: http: data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-src 'none'">
        <style>
        html,body{margin:0;padding:0;background:#fff;color:#111;font-family:-apple-system,sans-serif;font-size:16px;overflow-wrap:anywhere}
        .mail-content{padding:16px;overflow-x:auto}
        img{max-width:100%!important;height:auto!important}
        table{max-width:100%!important}p{line-height:1.5}
        </style></head><body><div class="mail-content">\(html)</div></body></html>
        """
    }

    static func htmlBody(_ data: Data) -> String? {
        let parts = richParts(data, depth: 0)
        guard var html = parts.html else { return nil }
        for (id, resource) in parts.images {
            html = html.replacingOccurrences(of: "cid:" + id, with: resource, options: .caseInsensitive)
        }
        return html
    }

    private static func richParts(_ data: Data, depth: Int) -> (html: String?, images: [String: String]) {
        guard depth < 20,
              let raw = String(data: data, encoding: .isoLatin1),
              let split = raw.range(of: "\r\n\r\n") else { return (nil, [:]) }
        let fields = headers(String(raw[..<split.lowerBound]))
        let content = String(raw[split.upperBound...])
        let type = fields["content-type"] ?? "text/plain"
        guard fields["content-disposition"]?.lowercased().hasPrefix("attachment") != true else { return (nil, [:]) }
        if type.lowercased().hasPrefix("multipart/"), let boundary = parameter("boundary", in: type) {
            var html: String?
            var images: [String: String] = [:]
            for part in content.components(separatedBy: "--" + boundary).dropFirst().prefix(while: { !$0.hasPrefix("--") }) {
                let bytes = (part.hasPrefix("\r\n") ? String(part.dropFirst()) : part).data(using: .isoLatin1) ?? Data()
                let child = richParts(bytes, depth: depth + 1)
                html = html ?? child.html
                images.merge(child.images, uniquingKeysWith: { first, _ in first })
            }
            return (html, images)
        }
        let decoded: Data
        switch fields["content-transfer-encoding"]?.lowercased() {
        case "base64": decoded = Data(base64Encoded: content, options: .ignoreUnknownCharacters) ?? Data()
        case "quoted-printable": decoded = quotedPrintable(content)
        default: decoded = content.data(using: .isoLatin1) ?? Data()
        }
        if type.lowercased().hasPrefix("text/html") {
            return (text(decoded, charset: parameter("charset", in: type) ?? "utf-8"), [:])
        }
        let mime = type.components(separatedBy: ";")[0].lowercased().trimmingCharacters(in: .whitespaces)
        if ["image/png", "image/jpeg", "image/gif", "image/webp"].contains(mime),
           decoded.count <= 5 * 1024 * 1024, let cid = fields["content-id"] {
            let id = cid.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
            return (nil, [id: "data:" + mime + ";base64," + decoded.base64EncodedString()])
        }
        return (nil, [:])
    }

    private static func parameter(_ name: String, in value: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: name + "\\s*=\\s*(?:\"([^\"]*)\"|([^;\\s]+))", options: .caseInsensitive),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else { return nil }
        return (1...2).compactMap { Range(match.range(at: $0), in: value).map { String(value[$0]) } }.first
    }

    private static func text(_ data: Data, charset: String) -> String {
        switch charset.lowercased() {
        case "iso-8859-1", "latin1": return String(data: data, encoding: .isoLatin1) ?? ""
        case "gb2312", "gbk", "gb18030":
            let encoding = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
            return String(data: data, encoding: String.Encoding(rawValue: encoding)) ?? String(decoding: data, as: UTF8.self)
        default: return String(decoding: data, as: UTF8.self)
        }
    }

    private static func quotedPrintable(_ value: String) -> Data {
        let bytes = Array(value.replacingOccurrences(of: "=\r\n", with: "").utf8)
        var output = Data(); var index = 0
        while index < bytes.count {
            if bytes[index] == 61, index + 2 < bytes.count,
               let byte = UInt8(String(decoding: bytes[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
                output.append(byte); index += 3
            } else { output.append(bytes[index]); index += 1 }
        }
        return output
    }
}

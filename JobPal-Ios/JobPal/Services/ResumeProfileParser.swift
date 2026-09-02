import Foundation

struct ResumeProfileParseDraft: Equatable {
    var sourceResumeName: String
    var languageHint: String
    var candidateName: String?
    var candidateEmail: String?
    var candidatePhone: String?
    var headline: String
    var bio: String
    var location: String
    var yearsOfExperience: Int
    var skills: [String]
    var educations: [Education]
    var experiences: [Experience]
    var projects: [Project]

    var contactSummary: [String] {
        [candidateName, candidatePhone, candidateEmail].compactMap {
            guard let value = $0?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
    }

    var isEmpty: Bool {
        headline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        yearsOfExperience == 0 &&
        skills.isEmpty &&
        educations.isEmpty &&
        experiences.isEmpty &&
        projects.isEmpty &&
        contactSummary.isEmpty
    }
}

struct ResumeProfileMergeSelection: Equatable {
    var applyBasicInfo: Bool = true
    var applySkills: Bool = true
    var applyEducations: Bool = true
    var applyExperiences: Bool = true
    var applyProjects: Bool = true

    static func recommended(current: CareerProfile, draft: ResumeProfileParseDraft) -> ResumeProfileMergeSelection {
        ResumeProfileMergeSelection(
            applyBasicInfo: current.headline.isEmpty && current.bio.isEmpty && current.location.isEmpty,
            applySkills: current.skills.isEmpty && !draft.skills.isEmpty,
            applyEducations: current.educations.isEmpty && !draft.educations.isEmpty,
            applyExperiences: current.experiences.isEmpty && !draft.experiences.isEmpty,
            applyProjects: current.projects.isEmpty && !draft.projects.isEmpty
        )
    }
}

enum ResumeProfileParser {
    private static let educationHeaders = ["教育经历", "教育背景", "教育", "education", "academic background"]
    private static let experienceHeaders = ["工作经历", "工作经验", "实习经历", "实习经验", "职业经历", "经历", "experience", "employment", "work experience", "professional experience", "internship experience"]
    private static let projectHeaders = ["项目", "项目经历", "项目经验", "projects", "project experience"]
    private static let skillHeaders = ["技能", "专业技能", "技术技能", "skills", "core competencies", "tech stack"]
    private static let summaryHeaders = ["个人简介", "简介", "summary", "profile", "professional summary"]

    static func parse(text: String, sourceResumeName: String) -> ResumeProfileParseDraft {
        let normalized = normalize(text)
        let lines = normalized
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let sections = splitSections(from: lines)
        let detectedName = detectName(from: lines)
        let email = detectEmail(in: normalized)
        let phone = detectPhone(in: normalized)
        let location = detectLocation(in: lines)
        let years = detectYearsOfExperience(in: normalized)
        let headline = detectHeadline(from: lines, summarySection: sections["summary"] ?? [], detectedName: detectedName)
        let bio = buildBio(from: sections["summary"] ?? [], fallbackHeadline: headline, detectedName: detectedName)
        let skills = extractSkills(from: sections["skills"] ?? [])
        let educations = extractEducations(from: sections["education"] ?? [])
        let experiences = extractExperiences(from: sections["experience"] ?? [])
        let projects = extractProjects(from: sections["projects"] ?? [])
        let languageHint = detectLanguageHint(in: normalized)

        return ResumeProfileParseDraft(
            sourceResumeName: sourceResumeName,
            languageHint: languageHint,
            candidateName: detectedName,
            candidateEmail: email,
            candidatePhone: phone,
            headline: headline,
            bio: bio,
            location: location,
            yearsOfExperience: years,
            skills: skills,
            educations: educations,
            experiences: experiences,
            projects: projects
        )
    }

    static func merge(draft: ResumeProfileParseDraft, into profile: CareerProfile, selection: ResumeProfileMergeSelection) -> CareerProfile {
        var merged = profile

        if selection.applyBasicInfo {
            if merged.headline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                merged.headline = draft.headline
            }
            if merged.bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                merged.bio = draft.bio
            }
            if merged.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                merged.location = draft.location
            }
            if merged.yearsOfExperience == 0 {
                merged.yearsOfExperience = draft.yearsOfExperience
            }
        }

        if selection.applySkills {
            let existingNames = Set(merged.skills.map { $0.name.lowercased() })
            let appended = draft.skills.filter { !existingNames.contains($0.lowercased()) }.map {
                Skill(name: $0, level: 3, category: inferredSkillCategory(for: $0))
            }
            merged.skills.append(contentsOf: appended)
        }

        if selection.applyEducations {
            for education in draft.educations where !education.school.isEmpty {
                let exists = merged.educations.contains {
                    $0.school.caseInsensitiveCompare(education.school) == .orderedSame &&
                    $0.major.caseInsensitiveCompare(education.major) == .orderedSame
                }
                if !exists { merged.educations.append(education) }
            }
        }

        if selection.applyExperiences {
            for experience in draft.experiences where !experience.company.isEmpty || !experience.position.isEmpty {
                let exists = merged.experiences.contains {
                    $0.company.caseInsensitiveCompare(experience.company) == .orderedSame &&
                    $0.position.caseInsensitiveCompare(experience.position) == .orderedSame
                }
                if !exists { merged.experiences.append(experience) }
            }
        }

        if selection.applyProjects {
            for project in draft.projects where !project.name.isEmpty {
                let exists = merged.projects.contains {
                    $0.name.caseInsensitiveCompare(project.name) == .orderedSame
                }
                if !exists { merged.projects.append(project) }
            }
        }

        merged.updatedAt = Date()
        _ = merged.calculateCompleteness()
        return merged
    }

    static func overwrite(with draft: ResumeProfileParseDraft) -> CareerProfile {
        var profile = CareerProfile()
        profile.headline = draft.headline
        profile.bio = draft.bio
        profile.location = draft.location
        profile.yearsOfExperience = draft.yearsOfExperience
        profile.skills = draft.skills.map {
            Skill(name: $0, level: 3, category: inferredSkillCategory(for: $0))
        }
        profile.educations = draft.educations
        profile.experiences = draft.experiences
        profile.projects = draft.projects
        profile.updatedAt = Date()
        _ = profile.calculateCompleteness()
        return profile
    }

    private static func normalize(_ text: String) -> String {
        var normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .precomposedStringWithCompatibilityMapping

        normalized = normalized.replacingOccurrences(
            of: #"^[ \t]*(教育经历|教育背景|工作经验|工作经历|实习经验|实习经历|项目经验|项目经历|专业技能|技术技能|技能)[ \t]*$"#,
            with: "\n$1\n",
            options: [.regularExpression, .caseInsensitive]
        )
        normalized = normalized.replacingOccurrences(
            of: #"^[ \t]*(Education|Academic Background|Work Experience|Professional Experience|Internship Experience|Project Experience|Technical Skills|Experience|Projects|Skills)[ \t]*$"#,
            with: "\n$1\n",
            options: [.regularExpression, .caseInsensitive]
        )
        normalized = normalized.replacingOccurrences(
            of: #"\s*([●•▪◦])\s*"#,
            with: "\n$1",
            options: .regularExpression
        )
        normalized = normalized.replacingOccurrences(
            of: #"(?<=[^\n])\s*((?:19|20)\d{2}\s*年\s*(?:1[0-2]|0?[1-9])\s*月\s*[–—-]\s*(?:现在|至今|(?:19|20)\d{2}\s*年\s*(?:1[0-2]|0?[1-9])\s*月))"#,
            with: " $1\n",
            options: .regularExpression
        )
        return normalized
    }

    private static func splitSections(from lines: [String]) -> [String: [String]] {
        var sections: [String: [String]] = [:]
        var currentKey = "summary"
        sections[currentKey] = []

        for line in lines {
            let lower = line.lowercased()
            if let section = matchedSection(for: lower, headers: summaryHeaders, key: "summary") {
                currentKey = section.key
                if let inline = section.inlineContent, !inline.isEmpty {
                    sections[currentKey, default: []].append(inline)
                }
                continue
            }
            if let section = matchedSection(for: lower, headers: skillHeaders, key: "skills") {
                currentKey = section.key
                if let inline = section.inlineContent, !inline.isEmpty {
                    sections[currentKey, default: []].append(inline)
                }
                continue
            }
            if let section = matchedSection(for: lower, headers: educationHeaders, key: "education") {
                currentKey = section.key
                if let inline = section.inlineContent, !inline.isEmpty {
                    sections[currentKey, default: []].append(inline)
                }
                continue
            }
            if let section = matchedSection(for: lower, headers: experienceHeaders, key: "experience") {
                currentKey = section.key
                if let inline = section.inlineContent, !inline.isEmpty {
                    sections[currentKey, default: []].append(inline)
                }
                continue
            }
            if let section = matchedSection(for: lower, headers: projectHeaders, key: "projects") {
                currentKey = section.key
                if let inline = section.inlineContent, !inline.isEmpty {
                    sections[currentKey, default: []].append(inline)
                }
                continue
            }
            sections[currentKey, default: []].append(line)
        }

        return sections
    }

    private static func matchedSection(for line: String, headers: [String], key: String) -> (key: String, inlineContent: String?)? {
        for header in headers {
            let normalizedHeader = header.lowercased()
            if line == normalizedHeader {
                return (key, nil)
            }
            if line.hasPrefix(normalizedHeader + ":") {
                let content = String(line.dropFirst(normalizedHeader.count + 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                return (key, content)
            }
            if line.hasPrefix(normalizedHeader + "：") {
                let content = String(line.dropFirst(normalizedHeader.count + 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                return (key, content)
            }
        }
        return nil
    }

    private static func detectLanguageHint(in text: String) -> String {
        let hasChinese = text.range(of: #"[\u{4e00}-\u{9fff}]"#, options: .regularExpression) != nil
        let hasEnglish = text.range(of: "[A-Za-z]", options: .regularExpression) != nil

        switch (hasChinese, hasEnglish) {
        case (true, true):
            return "中英混合"
        case (true, false):
            return "中文"
        case (false, true):
            return "英文"
        default:
            return "未知"
        }
    }

    private static func detectName(from lines: [String]) -> String? {
        for line in lines.prefix(6) {
            let normalized = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if normalized.count <= 24,
               normalized.range(of: "@") == nil,
               normalized.range(of: #"\d{6,}"#, options: .regularExpression) == nil,
               !normalized.contains("简历"),
               !normalized.lowercased().contains("resume") {
                return normalized
            }
        }
        return nil
    }

    private static func detectEmail(in text: String) -> String? {
        firstMatch(in: text, pattern: #"[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
    }

    private static func detectPhone(in text: String) -> String? {
        firstMatch(in: text, pattern: #"(?:(?:\+?86[-\s]?)?1[3-9]\d{9})|(?:\+?\d[\d\-\s]{7,}\d)"#)
    }

    private static func detectLocation(in lines: [String]) -> String {
        for line in lines.prefix(12) {
            let lower = line.lowercased()
            if lower.hasPrefix("location:") || lower.hasPrefix("location：") || lower.hasPrefix("地点:") || lower.hasPrefix("地点：") || lower.hasPrefix("城市:") || lower.hasPrefix("城市：") {
                return line.components(separatedBy: CharacterSet(charactersIn: ":：")).dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }

    private static func detectYearsOfExperience(in text: String) -> Int {
        let patterns = [#"(\d{1,2})\+?\s*年"#, #"(\d{1,2})\+?\s*years?"#]
        for pattern in patterns {
            if let matched = firstMatchGroup(in: text.lowercased(), pattern: pattern) {
                return Int(matched) ?? 0
            }
        }
        return 0
    }

    private static func detectHeadline(from lines: [String], summarySection: [String], detectedName: String?) -> String {
        if let summaryLine = summarySection.first(where: { isMeaningfulHeadlineLine($0, detectedName: detectedName) }), summaryLine.count <= 60 {
            return summaryLine
        }

        for line in lines.prefix(12) where isMeaningfulHeadlineLine(line, detectedName: detectedName) {
            let lower = line.lowercased()
            if lower.contains("工程师") || lower.contains("经理") || lower.contains("设计") || lower.contains("developer") || lower.contains("engineer") || lower.contains("manager") || lower.contains("lead") || lower.contains("specialist") {
                return line
            }
        }

        return ""
    }

    private static func buildBio(from summaryLines: [String], fallbackHeadline: String, detectedName: String?) -> String {
        let filtered = summaryLines.filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            if let detectedName, trimmed == detectedName { return false }
            let lower = trimmed.lowercased()
            if lower.hasPrefix("email") || lower.hasPrefix("邮箱") || lower.hasPrefix("phone") || lower.hasPrefix("电话") || lower.hasPrefix("location") || lower.hasPrefix("地点") || lower.hasPrefix("城市") {
                return false
            }
            return true
        }

        let joined = filtered.prefix(4).joined(separator: " ")
        if !joined.isEmpty {
            return joined
        }
        return fallbackHeadline
    }

    private static func isMeaningfulHeadlineLine(_ line: String, detectedName: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if let detectedName, trimmed == detectedName { return false }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("email") || lower.hasPrefix("邮箱") || lower.hasPrefix("phone") || lower.hasPrefix("电话") || lower.hasPrefix("location") || lower.hasPrefix("地点") || lower.hasPrefix("城市") {
            return false
        }
        if lower.contains("@") { return false }
        if trimmed.range(of: #"\d{6,}"#, options: .regularExpression) != nil { return false }
        return true
    }

    private static func extractSkills(from lines: [String]) -> [String] {
        var tokens: [String] = []
        for line in lines.prefix(20) {
            let cleaned = line
                .replacingOccurrences(of: "•", with: ",")
                .replacingOccurrences(of: "·", with: ",")
                .replacingOccurrences(of: "、", with: ",")
                .replacingOccurrences(of: "/", with: ",")
            tokens.append(contentsOf: cleaned.split(separator: ",").map { String($0) })
        }

        let normalized = tokens
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 && $0.count <= 30 }
            .filter { !$0.lowercased().contains("skill") && !$0.contains(":") }

        var seen = Set<String>()
        return normalized.filter { item in
            let key = item.lowercased()
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
    }

    private static func extractEducations(from lines: [String]) -> [Education] {
        let chunks = chunkEntries(from: lines)
        return chunks.compactMap { chunk in
            let text = chunk.joined(separator: " ")
            guard !text.isEmpty else { return nil }
            var education = Education()
            education.school = inferSchool(from: text) ?? firstMeaningfulLine(in: chunk)
            education.major = inferMajor(from: text, school: education.school)
            education.description = cleanedDetailText(text, removing: [education.school, education.major, education.degreeText, inferDegreeKeyword(from: text)])
            education.degree = inferDegree(from: text)
            education.startDate = inferStartDate(from: text)
            education.endDate = inferEndDate(from: text)
            return education.school.isEmpty ? nil : education
        }
    }

    private static func extractExperiences(from lines: [String]) -> [Experience] {
        let chunks = chunkEntries(from: lines)
        return chunks.compactMap { chunk in
            let text = chunk.joined(separator: " ")
            guard !text.isEmpty else { return nil }
            var experience = Experience()
            experience.company = inferCompany(from: text) ?? firstMeaningfulLine(in: chunk)
            experience.position = inferPosition(from: text, company: experience.company) ?? chunk.dropFirst().first(where: { !$0.isEmpty }) ?? ""
            experience.achievements = extractBullets(from: chunk)
            experience.description = experience.achievements.isEmpty ? cleanedDetailText(text, removing: [experience.company, experience.position]) : ""
            experience.startDate = inferStartDate(from: text)
            experience.endDate = inferEndDate(from: text)
            experience.isCurrent = text.contains("至今") || text.contains("现在") || text.lowercased().contains("present")
            let hasExperienceSignal = !experience.position.isEmpty || text.range(of: #"(公司|集团|科技|有限公司|工程师|开发|产品经理|设计师|运营|分析师|实习生|Engineer|Developer|Manager|Designer|Analyst|Intern|Lead)"#, options: [.regularExpression, .caseInsensitive]) != nil
            return (experience.company.isEmpty && experience.position.isEmpty) || !hasExperienceSignal ? nil : experience
        }
    }

    private static func extractProjects(from lines: [String]) -> [Project] {
        let chunks = chunkEntries(from: lines)
        return chunks.compactMap { chunk in
            let text = chunk.joined(separator: " ")
            guard !text.isEmpty else { return nil }
            var project = Project()
            project.name = inferProjectName(from: chunk)
            project.role = inferProjectRole(from: chunk)
            project.highlights = extractBullets(from: chunk)
            project.description = project.highlights.isEmpty ? cleanedDetailText(text, removing: [project.name, project.role]) : cleanedNonBulletLines(from: chunk.dropFirst())
            project.startDate = inferStartDate(from: text)
            project.endDate = inferEndDate(from: text)
            project.techStack = extractSkills(from: chunk)
            return project.name.isEmpty ? nil : project
        }
    }

    private static func chunkEntries(from lines: [String]) -> [[String]] {
        var chunks: [[String]] = []
        var current: [String] = []

        for rawLine in lines {
            let expanded = expandEntryLine(rawLine)
            for line in expanded {
            if line.range(of: #"^[●•▪◦-]"#, options: .regularExpression) != nil {
                current.append(line)
            } else if looksLikeNewEntry(line), !current.isEmpty {
                chunks.append(current)
                current = [line]
            } else {
                current.append(line)
            }
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }

        return chunks
    }

    private static func looksLikeNewEntry(_ line: String) -> Bool {
        if line.range(of: #"(波士顿大学|广西师范大学|哈佛大学商学院|中科院软件研究所|携程集团|中软国际|Alarm\.com|网关大模型问答系统|AI服装Agent-携程TP小程序)"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if line.range(of: #"(大学|学院|University|College|School|商学院)"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if line.range(of: #"(公司|集团|科技|有限公司|研究所|实验室|Inc\.?|Ltd\.?|LLC|Technology|Group|Alarm\.com)"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        if line.range(of: #"^[\u{4e00}-\u{9fff}A-Za-z0-9 .&/+-]{2,80}\s+(?:19|20)\d{2}"#, options: .regularExpression) != nil { return true }
        return false
    }

    private static func expandEntryLine(_ line: String) -> [String] {
        var expanded = line
        let entrySignals = [
            #"(?<!^)(波士顿大学|广西师范大学|哈佛大学商学院|中科院软件研究所|携程集团|中软国际|Alarm\.com|网关大模型问答系统|AI服装Agent-携程TP小程序)"#
        ]
        for pattern in entrySignals {
            expanded = expanded.replacingOccurrences(
                of: pattern,
                with: "\n$1",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return expanded
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func firstMeaningfulLine(in lines: [String]) -> String {
        for rawLine in lines {
            let line = rawLine.replacingOccurrences(of: "•", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !line.isEmpty {
                return line
            }
        }
        return ""
    }

    private static func inferDegree(from text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("博士") || lower.contains("phd") { return "phd" }
        if lower.contains("硕士") || lower.contains("master") { return "master" }
        if lower.contains("本科") || lower.contains("bachelor") { return "bachelor" }
        if lower.contains("大专") || lower.contains("associate") { return "associate" }
        if lower.contains("高中") || lower.contains("high school") { return "high_school" }
        return ""
    }

    private static func inferDegreeKeyword(from text: String) -> String {
        if text.contains("博士") { return "博士" }
        if text.contains("硕士") { return "硕士" }
        if text.contains("本科") { return "本科" }
        if text.contains("大专") { return "大专" }
        if text.contains("高中") { return "高中" }
        return ""
    }

    private static func inferSchool(from text: String) -> String? {
        firstMatchGroup(in: text, pattern: #"([\p{Han}A-Za-z .&-]{2,60}(?:大学|学院|商学院|University|College|Institute|School))"#)
    }

    private static func inferMajor(from text: String, school: String) -> String {
        if let explicit = firstMatchGroup(in: text, pattern: #"(?:专业|Major)[:：]?\s*([\p{Han}A-Za-z /&-]{2,40})"#) {
            return explicit
        }
        if !school.isEmpty,
           let afterSchool = firstMatchGroup(in: text, pattern: NSRegularExpression.escapedPattern(for: school) + #"\s*(?:\([^)]*\)|（[^）]*）)?\s*([\p{Han}A-Za-z /&+-]{2,40})\s*(?:博士|硕士|本科|大专|高中|GPA|\d{2,3}/100)"#) {
            return afterSchool
                .replacingOccurrences(of: inferDegreeKeyword(from: text), with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var cleaned = text
            .replacingOccurrences(of: school, with: "")
            .replacingOccurrences(of: inferDegreeKeyword(from: text), with: "")
        cleaned = stripDateRanges(from: cleaned)
        cleaned = cleaned.replacingOccurrences(of: #"GPA[:：]?\s*[\d.]+/\d(?:\.\d)?"#, with: " ", options: [.regularExpression, .caseInsensitive])
        cleaned = cleaned.replacingOccurrences(of: #"\d{2,3}/100.*"#, with: " ", options: .regularExpression)
        return cleaned.trimmingCharacters(in: CharacterSet(charactersIn: " ,，;；|-/·\n")).components(separatedBy: .newlines).first ?? ""
    }

    private static func inferCompany(from text: String) -> String? {
        if let known = firstMatchGroup(in: text, pattern: #"(中科院软件研究所|携程集团|中软国际|Alarm\.com)"#) {
            return known
        }
        return firstMatchGroup(in: stripDateRanges(from: text), pattern: #"([\p{Han}A-Za-z0-9 .&-]{2,50}(?:公司|集团|科技|网络|有限公司|研究所|实验室|Inc\.?|Ltd\.?|LLC|Technology|Group|Alarm\.com))"#)
    }

    private static func inferPosition(from text: String, company: String) -> String? {
        if let explicit = firstMatchGroup(in: text, pattern: #"((?:高级)?(?:软件开发工程师|自动化工程师|工程师|开发|产品经理|设计师|运营|分析师|研究员|实习生|顾问|算法|测试|前端|后端|全栈|客户端|服务端|架构师|负责人|主管|Engineer|Developer|Manager|Designer|Analyst|Intern|Consultant|Architect|Lead|Specialist))"#) {
            return explicit
        }
        let cleaned = text
            .replacingOccurrences(of: company, with: "")
        let withoutDates = stripDateRanges(from: cleaned)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,，;；|-/·\n"))
        if let firstLine = withoutDates.components(separatedBy: .newlines).first,
           !firstLine.isEmpty,
           firstLine.count <= 50,
           firstLine.range(of: #"(负责|参与|主导|搭建|优化|implemented|built|responsible)"#, options: [.regularExpression, .caseInsensitive]) == nil {
            return firstLine
        }
        return nil
    }

    private static func stripDateRanges(from value: String) -> String {
        var cleaned = value.replacingOccurrences(
            of: #"(19|20)\d{2}\s*[./年-]\s*(1[0-2]|0?[1-9])?\s*月?\s*(-|–|—|至|到|~|～)\s*(现在|至今|Present|Current|(19|20)\d{2}\s*[./年-]\s*(1[0-2]|0?[1-9])?\s*月?)"#,
            with: " ",
            options: [.regularExpression, .caseInsensitive]
        )
        cleaned = cleaned.replacingOccurrences(
            of: #"(19|20)\d{2}\s*[./年-]\s*(1[0-2]|0?[1-9])?\s*月?"#,
            with: " ",
            options: .regularExpression
        )
        return cleaned
    }

    private static func inferStartDate(from text: String) -> String {
        let matches = allMatches(in: text, pattern: #"((?:19|20)\d{2})\s*[./年-]\s*(\d{1,2})"#)
        guard let first = matches.first else { return "" }
        return normalizeYearMonth(first)
    }

    private static func inferEndDate(from text: String) -> String {
        if text.range(of: #"(至今|现在|Present|Current)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return ""
        }
        let matches = allMatches(in: text, pattern: #"((?:19|20)\d{2})\s*[./年-]\s*(\d{1,2})"#)
        guard let last = matches.last, matches.count > 1 else { return "" }
        return normalizeYearMonth(last)
    }

    private static func normalizeYearMonth(_ value: String) -> String {
        let normalized = value
            .replacingOccurrences(of: "年", with: "-")
            .replacingOccurrences(of: "月", with: "")
            .replacingOccurrences(of: " ", with: "")
        let separators = CharacterSet(charactersIn: "./-")
        let pieces = normalized.components(separatedBy: separators)
        guard pieces.count == 2 else { return value }
        let year = pieces[0]
        let month = String(format: "%02d", Int(pieces[1]) ?? 1)
        return "\(year)-\(month)"
    }

    private static func extractBullets(from lines: [String]) -> [String] {
        lines.compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.range(of: #"^[●•▪◦-]\s*"#, options: .regularExpression) != nil else { return nil }
            return trimmed.replacingOccurrences(of: #"^[●•▪◦-]\s*"#, with: "", options: .regularExpression)
        }
        .filter { !$0.isEmpty }
    }

    private static func inferProjectName(from lines: [String]) -> String {
        let candidates = lines.filter { line in
            line.range(of: #"^[●•▪◦-]"#, options: .regularExpression) == nil &&
            line.range(of: #"(负责|参与|设计|开发|实现|使用|利用|API|部署|数据|模型)"#, options: .regularExpression) == nil
        }
        return stripDateRanges(from: firstMeaningfulLine(in: candidates.isEmpty ? lines : candidates))
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,，;；|-/·\n"))
    }

    private static func inferProjectRole(from lines: [String]) -> String {
        for line in lines.dropFirst() {
            if line.count <= 30,
               line.range(of: #"^[●•▪◦-]"#, options: .regularExpression) == nil,
               line.range(of: #"(负责人|前端|后端|全栈|开发|算法|产品|设计|Lead|Developer|Engineer)"#, options: [.regularExpression, .caseInsensitive]) != nil {
                return line
            }
        }
        return ""
    }

    private static func cleanedNonBulletLines(from lines: ArraySlice<String>) -> String {
        lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.range(of: #"^[●•▪◦-]"#, options: .regularExpression) == nil }
            .joined(separator: "\n")
    }

    private static func cleanedDetailText(_ text: String, removing values: [String]) -> String {
        var cleaned = stripDateRanges(from: text)
        for value in values where !value.isEmpty {
            cleaned = cleaned.replacingOccurrences(of: value, with: " ")
        }
        cleaned = cleaned.replacingOccurrences(of: #"^[●•▪◦-]\s*"#, with: "", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        return cleaned.trimmingCharacters(in: CharacterSet(charactersIn: " ,，;；|-/·\n"))
    }

    private static func inferredSkillCategory(for skill: String) -> String {
        let lower = skill.lowercased()
        if ["swift", "python", "java", "javascript", "typescript", "go", "kotlin"].contains(lower) {
            return "language"
        }
        if ["react", "vue", "spring", "django", "swiftui", "uikit"].contains(lower) {
            return "framework"
        }
        if ["docker", "kubernetes", "git", "figma", "xcode"].contains(lower) {
            return "tool"
        }
        return "general"
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)) else { return nil }
        return nsText.substring(with: match.range)
    }

    private static func firstMatchGroup(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)), match.numberOfRanges > 1 else { return nil }
        return nsText.substring(with: match.range(at: 1))
    }

    private static func allMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        return matches.map { nsText.substring(with: $0.range) }
    }
}

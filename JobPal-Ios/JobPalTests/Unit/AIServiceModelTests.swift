import Foundation
import Testing
@testable import JobPal

struct AIServiceModelTests {

    @Test("ResumeOptimizeRequest 编码为 snake_case")
    func resumeOptimizeRequestEncodesSnakeCaseKeys() throws {
        let request = ResumeOptimizeRequest(
            resumeText: "张三，3年前端经验",
            targetJobTitle: "高级前端工程师",
            targetJdText: "React / TypeScript",
            language: "zh",
            tone: "professional"
        )

        let data = try JSONEncoder().encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(json?["resume_text"] as? String == "张三，3年前端经验")
        #expect(json?["target_job_title"] as? String == "高级前端工程师")
        #expect(json?["target_jd_text"] as? String == "React / TypeScript")
        #expect(json?["language"] as? String == "zh")
        #expect(json?["tone"] as? String == "professional")
    }

    @Test("JDMatchResponse 将决策建议映射为数组")
    func jdMatchResponseDecisionSuggestionArray() throws {
        let raw = """
        {
          "score": 82,
          "level": "high",
          "summary": "匹配度较高",
          "highlights": ["技能匹配", "经验匹配"],
          "gaps": ["缺少云原生经验"],
          "suggestions_for_resume": ["补充项目结果"],
          "suggestions_for_decision": "建议投递，并准备云原生问题"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(JDMatchResponse.self, from: raw)

        #expect(decoded.suggestionsForDecision.count == 1)
        #expect(decoded.suggestionsForDecision.first == "建议投递，并准备云原生问题")
    }

    @Test("ResumeSectionTuneRequest 编码为 snake_case")
    func resumeSectionTuneRequestEncodesSnakeCaseKeys() throws {
        let request = ResumeSectionTuneRequest(
            sectionKey: "summary",
            sectionContent: "3 年后端经验",
            instruction: "强调结果导向",
            contextText: "完整简历上下文",
            targetJobTitle: "后端工程师",
            template: "professional",
            language: "zh",
            tone: "professional"
        )

        let data = try JSONEncoder().encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(json?["section_key"] as? String == "summary")
        #expect(json?["section_content"] as? String == "3 年后端经验")
        #expect(json?["instruction"] as? String == "强调结果导向")
        #expect(json?["context_text"] as? String == "完整简历上下文")
        #expect(json?["target_job_title"] as? String == "后端工程师")
    }

    @Test("ResumeSectionTuneResponse 可解码")
    func resumeSectionTuneResponseDecoding() throws {
        let raw = """
        {
          "tuned_section": {
            "section_key": "summary",
            "optimized_text": "重写后的摘要",
            "highlights": ["突出结果量化", "压缩冗余"]
          }
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(ResumeSectionTuneResponse.self, from: raw)

        #expect(decoded.tunedSection.sectionKey == "summary")
        #expect(decoded.tunedSection.optimizedText == "重写后的摘要")
        #expect(decoded.tunedSection.highlights.count == 2)
    }

    @Test("聊天上下文摘要可编码阶段画像与最近搜索")
    func chatContextSummaryEncodesProfileAndRecentSearch() throws {
        let summary = JobContextSummary(
            totalJobs: 3,
            jobsByStatus: ["已投递": 2],
            recentJobs: [],
            defaultResume: .init(name: "resume.pdf", lastUpdated: "2026-03-11", content: "简历内容"),
            upcomingInterviews: [],
            profile: .init(
                userStage: "已投递",
                responseStyle: "简短",
                preferredPersona: "consultant_pro",
                jobIntent: .init(
                    position: "产品经理",
                    cities: ["上海", "远程"],
                    salaryMin: 25,
                    salaryMax: 35,
                    workType: "全职",
                    remoteAcceptable: true
                )
            ),
            recentSearch: .init(
                query: "产品经理 上海",
                keyword: "产品经理",
                city: "上海",
                remote: true,
                resultCount: 2,
                timestamp: "2026-03-11 14:00"
            ),
            mentionedHints: .init(position: "产品经理", city: "上海")
        )

        let data = try JSONEncoder().encode(summary)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let profile = json?["profile"] as? [String: Any]
        let recentSearch = json?["recentSearch"] as? [String: Any]

        #expect(profile?["userStage"] as? String == "已投递")
        #expect((profile?["jobIntent"] as? [String: Any])?["position"] as? String == "产品经理")
        #expect(recentSearch?["query"] as? String == "产品经理 上海")
        #expect((json?["mentionedHints"] as? [String: Any])?["city"] as? String == "上海")
    }

    @Test("APIResponse 成功体可解码")
    func apiResponseSuccessDecoding() throws {
        let raw = """
        {
          "success": true,
          "data": {
            "optimized_resume": {
              "summary": "优化后摘要",
              "projects": [{"title":"项目A","content":"内容A"}],
              "skills": ["Swift"],
              "raw_markdown": "# 优化简历"
            }
          },
          "error": null
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(APIResponse<ResumeOptimizeResponse>.self, from: raw)

        #expect(decoded.success == true)
        #expect(decoded.data?.optimizedResume.summary == "优化后摘要")
        #expect(decoded.error == nil)
    }

    @Test("APIResponse 错误体可解码")
    func apiResponseErrorDecoding() throws {
        let raw = """
        {
          "success": false,
          "data": null,
          "error": {
            "code": "RATE_LIMIT_EXCEEDED",
            "message": "今日配额已用尽"
          }
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(APIResponse<ResumeOptimizeResponse>.self, from: raw)

        #expect(decoded.success == false)
        #expect(decoded.data == nil)
        #expect(decoded.error?.code == "RATE_LIMIT_EXCEEDED")
        #expect(decoded.error?.message == "今日配额已用尽")
    }
}

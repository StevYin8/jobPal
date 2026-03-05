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

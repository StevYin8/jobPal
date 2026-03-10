import Foundation
import Testing
@testable import JobPal

struct AIChatAgentCardTests {

    @Test("动作协议字段可正确编码（snake_case）")
    func actionProtocolEncoding() throws {
        let action = AIAgentAction(
            actionType: .saveJob,
            cardType: .jobResult,
            payload: ["job_id": "123", "index": "1"],
            confirmRequired: true,
            successCallback: "已收藏",
            errorCallback: "收藏失败"
        )

        let data = try JSONEncoder().encode(action)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(json?["action_type"] as? String == "save_job")
        #expect(json?["card_type"] as? String == "job_result_card")
        #expect(json?["confirm_required"] as? Bool == true)
        #expect(json?["success_callback"] as? String == "已收藏")
        #expect(json?["error_callback"] as? String == "收藏失败")
    }

    @Test("动作协议兼容旧版 camelCase 解码")
    func actionProtocolDecodingLegacyCamelCase() throws {
        let legacyJSON = """
        {
          "actionType": "save_job",
          "cardType": "job_result_card",
          "payload": { "job_id": "123" },
          "confirmRequired": true,
          "successCallback": "已收藏",
          "errorCallback": "收藏失败"
        }
        """.data(using: .utf8)!

        let action = try JSONDecoder().decode(AIAgentAction.self, from: legacyJSON)

        #expect(action.actionType == .saveJob)
        #expect(action.cardType == .jobResult)
        #expect(action.confirmRequired)
        #expect(action.payload["job_id"] == "123")
    }

    @Test("聊天消息可携带并比较动作卡片")
    func chatMessageSupportsActionCards() {
        let card = AIAgentCard(
            cardType: .jobResult,
            title: "第1个职位：产品经理",
            subtitle: "某公司 · 上海",
            body: "匹配度 82",
            status: "待操作",
            buttons: [
                AIAgentCardButton(
                    title: "收藏职位",
                    action: AIAgentAction(
                        actionType: .saveJob,
                        cardType: .jobResult,
                        payload: ["job_id": "1"],
                        confirmRequired: true
                    )
                )
            ]
        )

        let left = ChatMessage(role: .assistant, content: "给你两个职位结果", actionCards: [card])
        let right = ChatMessage(id: left.id, role: .assistant, content: "给你两个职位结果", timestamp: left.timestamp, status: .sent, actionCards: [card])

        #expect(left == right)
        #expect(left.actionCards?.count == 1)
    }

    @Test("SavedChatMessage 往返转换保留动作卡片")
    func savedChatMessageRoundTripKeepsCards() {
        let action = AIAgentAction(
            actionType: .addJobToDashboard,
            cardType: .confirm,
            payload: ["job_id": "7", "confirmed": "1"],
            confirmRequired: false
        )
        let card = AIAgentCard(cardType: .confirm, title: "确认加入首页", buttons: [AIAgentCardButton(title: "确认", action: action)])
        let message = ChatMessage(role: .assistant, content: "确认后执行", actionCards: [card])

        let saved = SavedChatMessage(from: message)
        let restored = saved.toChatMessage()

        #expect(restored.actionCards == message.actionCards)
        #expect(restored.content == message.content)
    }

    @Test("消费后的卡片会折叠并禁用按钮")
    func consumedCardCollapsesAndDisablesButtons() {
        let card = AIAgentCard(
            cardType: .confirm,
            title: "确认收藏职位",
            status: "待确认",
            buttons: [
                AIAgentCardButton(
                    title: "确认",
                    action: AIAgentAction(actionType: .saveJob, cardType: .confirm, payload: ["job_id": "9"])
                ),
                AIAgentCardButton(
                    title: "取消",
                    action: AIAgentAction(actionType: .collectPreference, cardType: .confirm, payload: ["job_id": "9"])
                )
            ]
        )

        let consumed = card.consumed(status: "已取消")

        #expect(consumed.status == "已取消")
        #expect(consumed.isCollapsed)
        #expect(consumed.buttons.allSatisfy { $0.isDisabled })
    }

    @Test("职位卡片可只禁用已执行动作按钮")
    func disablingSpecificActionsKeepsOtherButtonsAvailable() {
        let card = AIAgentCard(
            cardType: .jobResult,
            title: "第1个职位：iOS工程师",
            status: "可操作",
            buttons: [
                AIAgentCardButton(
                    title: "查看详情",
                    action: AIAgentAction(actionType: .viewJobDetail, cardType: .jobResult, payload: ["job_id": "11"])
                ),
                AIAgentCardButton(
                    title: "收藏职位",
                    action: AIAgentAction(actionType: .saveJob, cardType: .jobResult, payload: ["job_id": "11"])
                )
            ]
        )

        let updated = card.disablingActions([.saveJob], status: "已收藏")

        #expect(updated.status == "已收藏")
        #expect(updated.buttons.first(where: { $0.action.actionType == .viewJobDetail })?.isDisabled == false)
        #expect(updated.buttons.first(where: { $0.action.actionType == .saveJob })?.isDisabled == true)
        #expect(updated.isCollapsed == false)
    }

    @MainActor
    @Test("查看职位详情打开后会回写卡片状态并追加反馈")
    func openingJobDetailWritesBackStatus() {
        let viewModel = AIChatViewModel()
        let action = AIAgentAction(
            actionType: .viewJobDetail,
            cardType: .jobResult,
            payload: ["job_id": "11", "index": "2"],
            confirmRequired: false,
            successCallback: "已打开职位详情",
            errorCallback: "打开职位详情失败"
        )
        let card = AIAgentCard(
            cardType: .jobResult,
            title: "第2个职位：产品经理",
            status: "可操作",
            buttons: [AIAgentCardButton(title: "查看详情", action: action)]
        )
        viewModel.messages = [ChatMessage(role: .assistant, content: "给你两个职位结果", actionCards: [card])]

        let jobId = viewModel.beginViewingJobDetail(with: action)

        #expect(jobId == 11)
        #expect(viewModel.messages.first?.actionCards?.first?.status == "已打开职位详情")
        #expect(viewModel.messages.last?.content == "第2个职位详情已打开。你看完后还可以继续收藏或加入首页。")
    }

    @MainActor
    @Test("关闭职位详情后保留已查看状态")
    func closingJobDetailKeepsViewedState() {
        let viewModel = AIChatViewModel()
        let action = AIAgentAction(
            actionType: .viewJobDetail,
            cardType: .jobResult,
            payload: ["job_id": "11", "index": "1"],
            confirmRequired: false,
            successCallback: "已打开职位详情",
            errorCallback: "打开职位详情失败"
        )
        let card = AIAgentCard(
            cardType: .jobResult,
            title: "第1个职位：iOS工程师",
            status: "可操作",
            buttons: [AIAgentCardButton(title: "查看详情", action: action)]
        )
        viewModel.messages = [ChatMessage(role: .assistant, content: "职位结果", actionCards: [card])]

        _ = viewModel.beginViewingJobDetail(with: action)
        viewModel.finishViewingJobDetail(jobId: 11)

        #expect(viewModel.messages.first?.actionCards?.first?.status == "已查看详情，可继续操作")
    }
}

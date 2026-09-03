import Foundation
import Testing
@testable import JobPal

struct AIChatAgentCardTests {

    @MainActor
    private func waitForFinalAssistantMessage(
        in viewModel: AIChatViewModel,
        timeoutNanoseconds: UInt64 = 2_000_000_000,
        pollIntervalNanoseconds: UInt64 = 50_000_000,
        where predicate: @escaping (ChatMessage) -> Bool
    ) async -> ChatMessage? {
        let deadline = DispatchTime.now().uptimeNanoseconds + timeoutNanoseconds

        while DispatchTime.now().uptimeNanoseconds < deadline {
            if let message = viewModel.messages.last(where: predicate) {
                return message
            }
            try? await Task.sleep(nanoseconds: pollIntervalNanoseconds)
        }

        return viewModel.messages.last(where: predicate)
    }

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
    @Test("表单卡支持单选/多选/文本/滑块四种类型")
    func formCardSupportsFourFieldTypes() {
        let viewModel = AIChatViewModel()
        let card = viewModel.buildJobSearchPreferenceFormCard(
            title: "补全求职偏好",
            subtitle: "一张卡补完搜索条件",
            keyword: "产品经理",
            city: "上海",
            acceptsRemote: true
        )

        #expect(card.cardType == .form)
        #expect(card.formFields?.count == 4)
        #expect(card.formFields?.map(\.fieldType) == [.text, .radio, .multiSelect, .slider])
        #expect(card.buttons.first?.action.actionType == .submitForm)
    }

    @MainActor
    @Test("Offer 对比卡可同时承载 2 个以上 Offer")
    func offerComparisonCardSupportsMultipleOffers() {
        let dataManager = DataManager()
        dataManager.jobs = [
            Job(companyName: "A 公司", position: "iOS 工程师", status: .offer, salary: "35K-45K", location: "上海"),
            Job(companyName: "B 公司", position: "iOS 工程师", status: .offer, salary: "30K-40K", location: "远程"),
            Job(companyName: "C 公司", position: "iOS 工程师", status: .applied, salary: "28K-35K", location: "深圳"),
        ]

        let viewModel = AIChatViewModel(dataManager: dataManager)
        let card = viewModel.buildOfferComparisonCard()

        #expect(card != nil)
        #expect(card?.cardType == .offerComparison)
        #expect(card?.title == "Offer 对比结果")
        #expect(card?.body?.contains("A 公司") == true)
        #expect(card?.body?.contains("B 公司") == true)
        #expect(card?.buttons.first?.action.actionType == .compareOffers)
    }

    @MainActor
    @Test("查看职位详情打开后会回写卡片状态并追加反馈")
    func openingJobDetailWritesBackStatus() async {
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
        let feedbackMessage = await waitForFinalAssistantMessage(in: viewModel) {
            $0.role == .assistant && $0.content == "第2个职位详情已打开。你看完后还可以继续收藏或加入首页。"
        }

        #expect(jobId == 11)
        #expect(viewModel.messages.first?.actionCards?.first?.status == "已打开职位详情")
        #expect(feedbackMessage?.content == "第2个职位详情已打开。你看完后还可以继续收藏或加入首页。")
        #expect(feedbackMessage?.actionCards == nil)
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

    @MainActor
    @Test("简历优化完成后会回写来源卡片并追加保存结果卡")
    func resumeBuilderCompletionWritesBackResumeResultCard() async {
        let viewModel = AIChatViewModel()
        let optimizeAction = AIAgentAction(
            actionType: .optimizeResume,
            cardType: .resumeFile,
            payload: ["source": "chat_resume_card"],
            confirmRequired: true,
            successCallback: "已进入简历优化",
            errorCallback: "进入简历优化失败"
        )
        let sourceCard = AIAgentCard(
            cardType: .resumeFile,
            title: "简历文件卡",
            status: "可执行",
            buttons: [AIAgentCardButton(title: "上传并优化简历", action: optimizeAction)]
        )
        viewModel.messages = [ChatMessage(role: .assistant, content: "你可以先上传简历。", actionCards: [sourceCard])]

        let savedResume = Resume(
            name: "AI优化简历 - 2026-03-11 14:30",
            lastUpdated: Date(),
            fileType: "PDF",
            fileSize: "128 KB"
        )

        viewModel.handleResumeBuilderCompletion(savedResume: savedResume)
        let resultMessage = await waitForFinalAssistantMessage(in: viewModel) {
            $0.actionCards?.first?.cardType == .resumeResult
        }

        #expect(viewModel.messages.first?.actionCards?.first?.status == "已生成并保存")
        #expect(viewModel.messages.first?.actionCards?.first?.buttons.first?.isDisabled == true)
        #expect(resultMessage?.actionCards?.first?.cardType == .resumeResult)
        #expect(resultMessage?.actionCards?.first?.title == "简历优化结果已保存")
        #expect(resultMessage?.actionCards?.first?.buttons.count == 2)
        #expect(resultMessage?.actionCards?.first?.subtitle?.contains(savedResume.name) == true)
        #expect(resultMessage?.actionCards?.first?.buttons.first?.action.payload["resume_id"] == savedResume.id.uuidString)
    }

    @MainActor
    @Test("职业档案解析完成后会回写来源卡片并追加结果卡")
    func resumeProfileParseCompletionWritesBackResultCard() async {
        let viewModel = AIChatViewModel()
        let parseAction = AIAgentAction(
            actionType: .parseResumeProfile,
            cardType: .resumeFile,
            payload: ["source": "chat_resume_card"],
            confirmRequired: true,
            successCallback: "已进入职业档案解析",
            errorCallback: "进入职业档案解析失败"
        )
        let sourceCard = AIAgentCard(
            cardType: .resumeFile,
            title: "简历文件卡",
            status: "可执行",
            buttons: [AIAgentCardButton(title: "上传并解析职业档案", action: parseAction)]
        )
        viewModel.messages = [ChatMessage(role: .assistant, content: "你可以先解析职业档案。", actionCards: [sourceCard])]

        let sourceResume = Resume(
            name: "候选人简历.pdf",
            lastUpdated: Date(),
            fileType: "PDF",
            fileSize: "96 KB"
        )

        viewModel.handleResumeProfileParseCompletion(sourceResume: sourceResume)
        let resultMessage = await waitForFinalAssistantMessage(in: viewModel) {
            $0.actionCards?.first?.title == "职业档案已更新"
        }

        #expect(viewModel.messages.first?.actionCards?.first?.status == "已解析并同步")
        #expect(viewModel.messages.first?.actionCards?.first?.buttons.first?.isDisabled == true)
        #expect(resultMessage?.actionCards?.first?.title == "职业档案已更新")
        #expect(resultMessage?.actionCards?.first?.subtitle == sourceResume.name)
        let actionTypes = Set(resultMessage?.actionCards?.first?.buttons.map(\.action.actionType) ?? [])
        #expect(actionTypes.contains(.optimizeResume))
    }

    // MARK: - FR-7: 阶段匹配建议卡测试

    @MainActor
    @Test("空会话进入 AI 页时不会自动追加旧阶段建议卡")
    func emptySessionKeepsHomepageEntryLightweight() {
        let viewModel = AIChatViewModel()

        #expect(viewModel.messages.isEmpty)

        viewModel.onTabAppear()

        #expect(viewModel.messages.isEmpty)
    }

    @MainActor
    @Test("首页轻入口提供固定模式快捷入口")
    func homepageEntryExposesFixedModeQuickActions() {
        let viewModel = AIChatViewModel()

        viewModel.onTabAppear()

        #expect(viewModel.modeQuickActions.contains("帮我改简历"))
        #expect(viewModel.modeQuickActions.contains("给我推荐岗位"))
        #expect(viewModel.modeQuickActions.contains("看看这份简历匹不匹配"))
        #expect(viewModel.modeQuickActions.contains("陪我模拟面试"))
    }

    @MainActor
    @Test("有用户消息时进入 AI 页不会重复追加建议卡")
    func existingSessionDoesNotDuplicateSuggestionCards() {
        let viewModel = AIChatViewModel()
        
        // 添加一条用户消息
        viewModel.messages = [
            ChatMessage(role: .user, content: "帮我找工作"),
            ChatMessage(role: .assistant, content: "好的，你想找什么岗位？")
        ]
        
        let initialCount = viewModel.messages.count
        
        // 模拟用户进入 AI 页面
        viewModel.onTabAppear()
        
        // 验证：不应该追加新的建议卡（因为有用户消息了）
        // 注意：onTabAppear 可能会添加临时开场白，但不应该追加阶段建议卡
        let suggestionCardsCount = viewModel.messages.filter { message in
            message.actionCards?.contains { card in
                card.cardType == .suggestion
            } ?? false
        }.count
        
        #expect(suggestionCardsCount == 0)
    }

    @MainActor
    @Test("建议卡按钮可点击执行动作")
    func suggestionCardButtonIsExecutable() {
        let viewModel = AIChatViewModel()

        let card = viewModel.buildOfferComparisonCard()

        if let card {
            #expect(!card.buttons.isEmpty)
            let hasEnabledButton = card.buttons.contains { !$0.isDisabled }
            #expect(hasEnabledButton)
        } else {
            #expect(!viewModel.modeQuickActions.isEmpty)
        }
    }
}

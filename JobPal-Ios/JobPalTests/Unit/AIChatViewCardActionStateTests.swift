import Foundation
import Testing
@testable import JobPal

struct AIChatViewCardActionStateTests {

    @Test("reset 会清空确认态、简历流态，并按需保留职位详情")
    func resetClearsTransientStateAndOptionallyKeepsJobDetail() {
        let action = AIAgentAction(actionType: .saveJob, cardType: .jobResult, payload: ["job_id": "12"])
        let jobDetail = PresentedJobDetail(jobId: 99)
        var state = AIChatCardActionPresentationState(
            showCardActionConfirm: true,
            pendingCardAction: action,
            pendingCardActionPrompt: "确认收藏？",
            showAddResumeSheet: true,
            showAIResumeBuilderSheet: true,
            pendingUploadedResumeId: UUID(),
            pendingAutoParseAfterUpload: true,
            pendingAutoGenerateAfterUpload: true,
            presentedJobDetail: jobDetail,
            lastViewedJobId: 99
        )

        state.reset(keepingJobDetail: true)

        #expect(state.showCardActionConfirm == false)
        #expect(state.pendingCardAction == nil)
        #expect(state.pendingCardActionPrompt.isEmpty)
        #expect(state.showAddResumeSheet == false)
        #expect(state.showAIResumeBuilderSheet == false)
        #expect(state.pendingUploadedResumeId == nil)
        #expect(state.pendingAutoParseAfterUpload == false)
        #expect(state.pendingAutoGenerateAfterUpload == false)
        #expect(state.presentedJobDetail == jobDetail)
        #expect(state.lastViewedJobId == 99)

        state.reset()

        #expect(state.presentedJobDetail == nil)
        #expect(state.lastViewedJobId == nil)
    }

    @Test("prepareResumeFlow 在有简历时直接进 builder，无简历时拉上传 sheet")
    func prepareResumeFlowRoutesToExpectedSheet() {
        let resumeId = UUID()
        var existingResumeState = AIChatCardActionPresentationState()
        existingResumeState.prepareResumeFlow(
            selectedResumeId: resumeId,
            autoParseAfterUpload: false,
            autoGenerateAfterUpload: true
        )

        #expect(existingResumeState.pendingUploadedResumeId == resumeId)
        #expect(existingResumeState.showAIResumeBuilderSheet)
        #expect(existingResumeState.showAddResumeSheet == false)
        #expect(existingResumeState.pendingAutoGenerateAfterUpload)
        #expect(existingResumeState.pendingAutoParseAfterUpload == false)

        var uploadState = AIChatCardActionPresentationState()
        uploadState.prepareResumeFlow(
            selectedResumeId: nil,
            autoParseAfterUpload: true,
            autoGenerateAfterUpload: false
        )

        #expect(uploadState.pendingUploadedResumeId == nil)
        #expect(uploadState.showAIResumeBuilderSheet == false)
        #expect(uploadState.showAddResumeSheet)
        #expect(uploadState.pendingAutoParseAfterUpload)
        #expect(uploadState.pendingAutoGenerateAfterUpload == false)
    }

    @Test("presentJobDetail 会同步记录当前详情展示态")
    func presentJobDetailStoresPresentationState() {
        var state = AIChatCardActionPresentationState()

        state.presentJobDetail(jobId: 314)

        #expect(state.lastViewedJobId == 314)
        #expect(state.presentedJobDetail?.jobId == 314)
    }
}

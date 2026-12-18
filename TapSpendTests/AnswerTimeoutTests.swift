import Testing
@testable import TapSpend
struct AnswerTimeoutTests {
    @Test func aPromptAnswerIsReturned() async {
        let value = await answer(within: .seconds(5), fallback: "late") { "prompt" }
        #expect(value == "prompt")
    }
    @Test func aCallThatNeverAnswersGivesTheFallbackAfterTheTimeout() async {
        let value = await answer(within: .milliseconds(50), fallback: "fallback") {
            try? await Task.sleep(for: .seconds(30))
            return "late"
        }
        #expect(value == "fallback")
    }
}

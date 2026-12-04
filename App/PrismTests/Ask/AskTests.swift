//
//  AskTests.swift
//  PrismTests
//

import Foundation
import Testing
import SomaUI
@testable import Prism

/// Ask answers its own suggestions from today's numbers and nothing else.
@Suite("Ask")
struct AskTests {
    let full = AskFacts(
        variability: "44", variabilityTrend: .down,
        sleep: "6:10", sleepTrend: .down,
        resting: "58",
        move: AskMove(aspect: .mind, title: "Breathe for 10 minutes", reason: "Brings your HRV back toward usual.")
    )

    @Test("Suggestions are built from today's readings")
    func suggestionsFromToday() {
        let questions = Ask.suggestions(full).map(\.question)
        #expect(questions == ["为什么我今天的 HRV 是 44 毫秒？", "今晚的睡眠能帮助恢复 HRV 吗？", "我明天可以高强度训练吗？"])

        let empty = Ask.suggestions(AskFacts()).map(\.question)
        #expect(empty == ["我今天的 HRV 说明了什么？", "我昨晚睡得怎么样？", "我明天可以高强度训练吗？"])
    }

    @Test("Each suggestion maps to its own topic, however it is typed")
    func suggestionMapsToTopic() {
        let offered = Ask.suggestions(full)
        #expect(Ask.topic(of: "为什么我今天的 HRV 是 44 毫秒？", in: offered) == .mind)
        #expect(Ask.topic(of: "  今晚的睡眠能帮助恢复 hrv 吗？  ", in: offered) == .sleep)
        #expect(Ask.topic(of: "我明天可以高强度训练吗？", in: offered) == .training)
        #expect(Ask.topic(of: "我昨晚睡得怎么样？", in: Ask.suggestions(AskFacts())) == .sleep)
        #expect(Ask.topic(of: "What should I eat?", in: offered) == nil)
    }

    @Test("A matching question is answered from the numbers, with the others offered next")
    func answersFromNumbers() {
        let mind = Ask.answer(to: "为什么我今天的 HRV 是 44 毫秒？", facts: full)
        #expect(!mind.isModelMissing)
        #expect(mind.lead == "你的 HRV 为 44 毫秒，低于平时。")
        #expect(mind.rest?.contains("静息心率为每分钟 58 次。") == true)
        #expect(mind.signals == 2)
        #expect(mind.sourceLine?.contains("静息心率") == true)
        #expect(mind.move?.title == "Breathe for 10 minutes")
        #expect(mind.followUps.map(\.topic) == [.sleep, .training])

        let training = Ask.answer(to: "我明天可以高强度训练吗？", facts: full)
        #expect(training.lead == "建议明天适当放轻松。")
        #expect(training.rest?.contains("你的 HRV 低于平时") == true)
        #expect(training.rest?.contains("你昨晚睡得较少") == true)
    }

    @Test("Nothing measured says what would fill it, never a number")
    func emptyStoreAnswersHonestly() {
        let answer = Ask.answer(to: "我明天可以高强度训练吗？", facts: AskFacts())
        #expect(answer.lead == "暂时无法判断。")
        #expect(answer.signals == 0)
        #expect(answer.sourceLine == nil)
    }

    @Test("Earlier English suggestions still receive Chinese local answers")
    func legacyEnglishQuestions() {
        let mind = Ask.answer(to: "Why is my HRV 44 ms today?", facts: full)
        #expect(mind.lead == "你的 HRV 为 44 毫秒，低于平时。")
        let sleep = Ask.answer(to: "Can tonight bring my HRV back?", facts: full)
        #expect(sleep.lead == "你昨晚睡了 6:10，比平时少。")
        let training = Ask.answer(to: "Can I train hard tomorrow?", facts: AskFacts())
        #expect(training.lead == "暂时无法判断。")
    }

    @Test("Anything else says the model is not connected")
    func otherQuestionsWaitForTheModel() {
        let answer = Ask.answer(to: "What should I eat tonight?", facts: full)
        #expect(answer.isModelMissing)
        #expect(answer.lead == "对话模型尚未连接。")
        #expect(answer.followUps.count == 3)
    }
}

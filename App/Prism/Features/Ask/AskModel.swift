//
//  AskModel.swift
//  Prism
//

import Foundation
import SomaUI

/// The numbers Ask may answer from: today's page as the Pulse tab worked it
/// out, and nothing else. No network, no model.
struct AskFacts: Equatable, Sendable {
    /// Heart rate variability this morning, in whole ms.
    var variability: String?
    var variabilityTrend: SomaTrend?
    /// Last night asleep, as the clock reads it: 7:12.
    var sleep: String?
    var sleepTrend: SomaTrend?
    /// The latest resting heart rate, in whole bpm.
    var resting: String?
    /// The first move Today offers, if any.
    var move: AskMove?
    /// How the person says they are: resting or unwell holds training back.
    var status: ActivityStatus = .training

    init(
        variability: String? = nil,
        variabilityTrend: SomaTrend? = nil,
        sleep: String? = nil,
        sleepTrend: SomaTrend? = nil,
        resting: String? = nil,
        move: AskMove? = nil,
        status: ActivityStatus = .training
    ) {
        self.variability = variability
        self.variabilityTrend = variabilityTrend
        self.sleep = sleep
        self.sleepTrend = sleepTrend
        self.resting = resting
        self.move = move
        self.status = status
    }

    /// The Apple Health identifier the variability reading comes from.
    static let variabilityMetric = "HKQuantityTypeIdentifierHeartRateVariabilitySDNN"

    /// Today's facts. `today.mind` is the Mind score, not a variability in
    /// ms, so the reading is passed in from Apple Health rather than taken from
    /// the score; the Mind score's direction follows recovery, which the
    /// variability drives, so it stands for the reading's trend. Sleep is the
    /// sleep card's clock time, not the Sleep score.
    init(today: PulseToday?, variability: String? = nil, status: ActivityStatus = .training) {
        self.init(
            variability: variability,
            variabilityTrend: variability == nil ? nil : today?.mind.trend,
            sleep: today?.sleepCard.value,
            sleepTrend: today?.sleep.trend,
            resting: today?.heartCard.value,
            move: today?.moves.first.map { AskMove(aspect: $0.aspect, title: $0.title, reason: $0.reason) },
            status: status
        )
    }
}

struct AskMove: Equatable, Sendable {
    var aspect: SomaAspect
    var title: String
    var reason: String
}

/// What a suggestion is about.
enum AskTopic: String, Sendable {
    case mind
    case sleep
    case training
}

/// One row under "From today".
struct AskSuggestion: Equatable, Identifiable, Sendable {
    var id: AskTopic { topic }
    var topic: AskTopic
    var question: String
    var aspect: SomaAspect
}

/// Soma's side of one turn.
struct AskAnswer: Equatable, Sendable {
    var lead: String
    var rest: String?
    /// How many of today's readings the answer read.
    var signals: Int
    /// What the readings were, for the line under the answer.
    var sources: [String]
    var move: AskMove?
    var followUps: [AskSuggestion]
    /// True when the question was not one Ask can answer without a model.
    var isModelMissing: Bool

    /// "From Apple Health: HRV, resting heart rate and sleep."
    var sourceLine: String? {
        guard !sources.isEmpty else { return nil }
        return "来源：Apple 健康，\(sources.formatted(.list(type: .and)))。"
    }
}

/// Questions and answers built from the numbers on the phone.
///
/// Until a conversation model is connected, Ask answers the three questions it
/// offers, from today's readings, and says plainly that anything else waits
/// for the model. It never invents a figure: a reading the store does not hold
/// turns the answer into what would fill it.
enum Ask {
    static func suggestions(_ facts: AskFacts) -> [AskSuggestion] {
        let mind = facts.variability.map { "为什么我今天的 HRV 是 \($0) 毫秒？" } ?? "我今天的 HRV 说明了什么？"
        let sleep = facts.variabilityTrend == .down ? "今晚的睡眠能帮助恢复 HRV 吗？" : "我昨晚睡得怎么样？"
        return [
            AskSuggestion(topic: .mind, question: mind, aspect: .mind),
            AskSuggestion(topic: .sleep, question: sleep, aspect: .sleep),
            AskSuggestion(topic: .training, question: "我明天可以高强度训练吗？", aspect: .activity),
        ]
    }

    /// The suggestion `question` names, compared without case, spacing or
    /// the kind of apostrophe typed.
    static func topic(of question: String, in suggestions: [AskSuggestion]) -> AskTopic? {
        let asked = normalized(question)
        return suggestions.first { normalized($0.question) == asked }?.topic
    }

    static func answer(to question: String, facts: AskFacts) -> AskAnswer {
        let offered = suggestions(facts)
        let legacy = [
            AskSuggestion(topic: .mind, question: facts.variability.map { "Why is my HRV \($0) ms today?" } ?? "What is my HRV saying today?", aspect: .mind),
            AskSuggestion(topic: .sleep, question: facts.variabilityTrend == .down ? "Can tonight bring my HRV back?" : "How did last night\u{2019}s sleep do?", aspect: .sleep),
            AskSuggestion(topic: .training, question: "Can I train hard tomorrow?", aspect: .activity),
        ]
        guard let topic = topic(of: question, in: offered) ?? topic(of: question, in: legacy) else {
            return AskAnswer(
                lead: "对话模型尚未连接。",
                rest: "目前可以根据手机上的数据回答今天的推荐问题。你输入的内容不会离开这台手机。",
                signals: 0, sources: [], move: nil, followUps: offered, isModelMissing: true
            )
        }
        let others = offered.filter { $0.topic != topic }
        switch topic {
        case .mind: return mind(facts, followUps: others)
        case .sleep: return sleep(facts, followUps: others)
        case .training: return training(facts, followUps: others)
        }
    }

    // MARK: Topics

    private static func mind(_ facts: AskFacts, followUps: [AskSuggestion]) -> AskAnswer {
        guard let hrv = facts.variability else {
            return AskAnswer(
                lead: "今天还没有心率变异性数据。",
                rest: "手表通常会在你休息时测量。记录出现后即可查看分析。",
                signals: 0, sources: [], move: nil, followUps: followUps, isModelMissing: false
            )
        }
        let restingLine = facts.resting.map { "静息心率为每分钟 \($0) 次。" } ?? ""
        let lead: String
        let rest: String
        switch facts.variabilityTrend {
        case .down:
            lead = "你的 HRV 为 \(hrv) 毫秒，低于平时。"
            rest = "睡眠不足、晚餐较晚、饮酒或前一天高强度训练都可能影响 HRV。你可以查看日记中的相关记录。" + restingLine
        case .up:
            lead = "你的 HRV 为 \(hrv) 毫秒，高于平时。"
            rest = "充足睡眠和轻松的日子之后，HRV 有时会高于平时。" + restingLine
        case nil:
            lead = "你的 HRV 为 \(hrv) 毫秒，接近平时水平。"
            rest = "今天没有明显变化。" + restingLine
        }
        var sources = ["HRV"]
        if facts.resting != nil { sources.append("静息心率") }
        return AskAnswer(lead: lead, rest: rest, signals: sources.count, sources: sources,
                         move: facts.move, followUps: followUps, isModelMissing: false)
    }

    private static func sleep(_ facts: AskFacts, followUps: [AskSuggestion]) -> AskAnswer {
        guard let slept = facts.sleep else {
            return AskAnswer(
                lead: "没有昨晚的睡眠记录。",
                rest: "睡觉时佩戴手表，之后就可以查看睡眠记录。",
                signals: 0, sources: [], move: nil, followUps: followUps, isModelMissing: false
            )
        }
        let lead: String
        switch facts.sleepTrend {
        case .down: lead = "你昨晚睡了 \(slept)，比平时少。"
        case .up: lead = "你昨晚睡了 \(slept)，比平时多。"
        case nil: lead = "你昨晚睡了 \(slept)，与平时差不多。"
        }
        let rest = facts.variabilityTrend == .down
            ? "充足睡眠可能有助于恢复 HRV。今晚可以早点休息，调暗灯光。"
            : "今晚可以保持相同的就寝时间。"
        var sources = ["睡眠"]
        if facts.variabilityTrend == .down { sources.insert("HRV", at: 0) }
        return AskAnswer(lead: lead, rest: rest, signals: sources.count, sources: sources,
                         move: facts.move, followUps: followUps, isModelMissing: false)
    }

    private static func training(_ facts: AskFacts, followUps: [AskSuggestion]) -> AskAnswer {
        if facts.variability == nil, facts.sleep == nil, facts.status.holdsTrainingBack {
            return AskAnswer(
                lead: "建议明天适当放轻松。",
                rest: facts.status == .unwell
                    ? "你记录了身体不适，先以休息恢复为主。感觉好转后可以在状态页面修改。"
                    : "你正在计划休息。恢复训练后可以在状态页面修改。",
                signals: 0, sources: [], move: nil, followUps: followUps, isModelMissing: false
            )
        }
        guard facts.variability != nil || facts.sleep != nil else {
            return AskAnswer(
                lead: "暂时无法判断。",
                rest: "Apple 健康中没有今天的 HRV 或睡眠数据，而判断需要这些记录。",
                signals: 0, sources: [], move: nil, followUps: followUps, isModelMissing: false
            )
        }
        var sources: [String] = []
        if facts.variability != nil { sources.append("HRV") }
        if facts.sleep != nil { sources.append("睡眠") }

        var strains: [String] = []
        if facts.status.holdsTrainingBack {
            strains.append(facts.status == .unwell ? "你记录了身体不适" : "你正在计划休息")
        }
        if facts.variabilityTrend == .down { strains.append("你的 HRV 低于平时") }
        if facts.sleepTrend == .down { strains.append("你昨晚睡得较少") }

        if !strains.isEmpty {
            let reason = strains.formatted(.list(type: .and))
            return AskAnswer(
                lead: "建议明天适当放轻松。",
                rest: "今天\(reason)。今晚休息后，明天早上可以再看看。",
                signals: sources.count, sources: sources, move: nil, followUps: followUps, isModelMissing: false
            )
        }
        let readings = [facts.variability.map { "HRV 为 \($0) 毫秒" }, facts.sleep.map { "睡眠时长为 \($0)" }]
            .compactMap { $0 }
            .formatted(.list(type: .and))
        return AskAnswer(
            lead: "目前的数据支持进行高强度训练。",
            rest: "\(readings)处于或高于你的平时水平。今晚休息后，明天早上可以再看看。",
            signals: sources.count, sources: sources, move: nil, followUps: followUps, isModelMissing: false
        )
    }

    static func normalized(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "?!. "))
    }
}

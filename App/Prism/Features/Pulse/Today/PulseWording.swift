//
//  PulseWording.swift
//  Prism
//

import Foundation
import SomaUI

/// What the Today page says, in its own words.
///
/// Every sentence is written from numbers the store returned, and names them,
/// so a line can be checked against Health by anyone who reads it. When a
/// number is missing the sentence that needs it is not written at all.
struct PulseWording {
    let calendar: Calendar
    let locale: Locale

    // MARK: - Numbers

    /// Seconds since midnight as a time of day on a clock face: 7:12. Only
    /// for a time of day (a bedtime, a wake time); a length of time is a
    /// ``duration(_:)``.
    func clock(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }

    /// A duration in the app's one spelling, through ``SomaFormat``: 7h 12m,
    /// 46m, 2h. Never a clock face, so it never reads as a time of day.
    func duration(_ seconds: TimeInterval) -> String {
        SomaFormat.duration(seconds, locale: locale)
    }

    /// Seconds as a duration, kept for its callers: 68 minutes read 1h 8m.
    func minutes(_ seconds: TimeInterval) -> String {
        duration(seconds)
    }

    /// A gap between two durations, written like any other: 46m, 1h 24m.
    func span(_ seconds: TimeInterval) -> String {
        duration(seconds)
    }

    func whole(_ value: Double) -> String {
        Int(value.rounded()).formatted(.number.locale(locale))
    }

    /// A clock time in the person's own format: 07:16, or 7:16 AM.
    func time(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return date.formatted(style)
    }

    // MARK: - The day's parts

    enum Part { case morning, afternoon, evening }

    func part(of date: Date) -> Part {
        switch calendar.component(.hour, from: date) {
        case ..<12: .morning
        case ..<17: .afternoon
        default: .evening
        }
    }

    /// The title over the moves: they are for what is left of the day.
    func movesTitle(at date: Date) -> String {
        part(of: date) == .evening ? "今晚" : "今日建议"
    }

    // MARK: - The orb

    /// The move written on an aspect's orb, in two words.
    static func orbMove(_ aspect: SomaAspect) -> LocalizedStringResource {
        switch aspect {
        case .body: "舒展身体"
        case .mind: "放慢节奏"
        case .sleep: "准备休息"
        case .heart: "适当放松"
        case .gut: "早点吃饭"
        case .activity: "动一动"
        }
    }

    // MARK: - Counting

    func count(_ n: Int, _ one: String, _ many: String) -> String {
        let words = ["no", "one", "two", "three", "four"]
        let number = n < words.count ? words[n] : "\(n)"
        return "\(number) \(n == 1 ? one : many)"
    }

    func list(_ items: [String]) -> String {
        switch items.count {
        case 0: ""
        case 1: items[0]
        default: items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
        }
    }

    // MARK: - Events

    func wokeUp(_ night: PulseNight) -> String {
        guard let deep = night.deep else { return "睡眠 \(duration(night.asleep))。" }
        return "睡眠 \(duration(night.asleep))，其中深睡 \(duration(deep))。"
    }

    func workout(_ workout: PulseWorkout) -> String {
        let length = duration(workout.minutes * 60)
        if let steps = workout.steps {
            return "\(length), \(whole(steps)) steps."
        }
        if let zone = workout.zoneThreeMinutes {
            return Int(zone.rounded()) == 0
                ? "\(length), all of it under zone 3."
                : "\(length), \(duration(zone * 60)) in zone 3 and above."
        }
        if let average = workout.averageHeartRate {
            return "\(length), \(whole(average)) bpm on average."
        }
        return "\(length)."
    }

    func peak(_ peak: PulsePeak) -> String {
        "静止时心率为 \(whole(peak.peak))，比静息心率高 \(whole(peak.above))。"
    }

    func now(steps: Double?, exercise: Double?) -> String {
        switch (steps, exercise) {
        case let (steps?, exercise?):
            "截至目前走了 \(whole(steps)) 步，锻炼了 \(duration(exercise * 60))。"
        case let (steps?, nil):
            "截至目前走了 \(whole(steps)) 步。"
        case let (nil, exercise?):
            "截至目前锻炼了 \(duration(exercise * 60))。"
        case (nil, nil):
            "今天暂无记录。"
        }
    }

    // MARK: - Cards

    func sleepSummary(_ night: PulseNight?, week: [PulseNight]) -> String {
        guard let night else { return "暂无睡眠记录。" }
        let deep = night.deep.map { "，深睡 \(duration($0))。" } ?? "。"
        let others = week.filter { $0.day != night.day }
        guard others.count >= 2 else { return "睡眠 \(duration(night.asleep))" + deep }
        if night.asleep >= (others.map(\.asleep).max() ?? 0) {
            return "这是你本周睡得最长的一晚" + deep
        }
        let average = others.map(\.asleep).reduce(0, +) / Double(others.count)
        let gap = night.asleep - average
        if abs(gap) < 10 * 60 { return "接近本周平均水平" + deep }
        return "比本周平均水平\(gap < 0 ? "少" : "多") \(span(abs(gap)))" + deep
    }

    func heartSummary(resting: Double, usual: Double?, lowest: (value: Double, at: Date)?) -> String {
        var line: String
        if let usual {
            let gap = (resting - usual).rounded()
            line = abs(gap) < 2 ? "接近平时水平" : "比平时\(gap < 0 ? "低" : "高") \(whole(abs(gap)))"
        } else {
            line = "再记录几天后即可计算你的平时水平"
        }
        if let lowest {
            line += "，昨晚最低值出现在 \(time(lowest.at))。"
        } else {
            line += "。"
        }
        return line
    }

    /// The fitness age needs a VO2 max reading beside the age. With the age
    /// known that reading is what is missing, so the line says so; with
    /// neither there is nothing to ask for yet.
    func bodySummary(age: Int?) -> String? {
        age == nil ? nil : "需要最大摄氧量记录。"
    }

    /// A 0 to 100 score as the row prints it.
    func score(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    /// The line under the energy bank: what it is made of, or what fills it.
    func energyNote(_ scores: SomaScores?) -> String {
        guard let scores else { return "正在读取 Apple 健康最近 90 天的数据，以计算你的精力。" }
        guard scores.energy != nil else {
            return "Apple 健康记录了一晚睡眠后，这里会显示精力数据。"
        }
        var note = "昨晚的睡眠补充精力，清醒时间和今天的活动会消耗精力。"
        if let stress = scores.stress {
            note += " 今天的压力分数为 \(score(stress))，满分 100。"
        }
        return note
    }
}

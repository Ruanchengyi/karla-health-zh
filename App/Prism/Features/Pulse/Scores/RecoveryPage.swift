//
//  RecoveryPage.swift
//  Prism
//

import SwiftUI
import SomaUI

/// Recovery: the gauge, what it means for the day, the four signals it leans
/// on against your usual, the band readiness falls in and the one move that
/// fits.
///
/// Pushed from the Mind page, the Heart page and Trends. The score
/// and its terms come from ``SomaScores``; the usual bands from a month of
/// HRV, resting heart rate, sleep and breathing.
struct RecoveryPage: View {
    @Environment(HealthDashboard.self) private var health
    @State private var inputs: ScoreDetailInputs?
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case built, history
        var id: String { rawValue }
    }

    var body: some View {
        let page = ScorePages.recovery(health.scores, inputs)

        ScorePageScaffold(aspect: .heart, title: "恢复") {
            ScoreStage(aspect: .heart, lead: page.lead, series: health.scores?.recoverySeries ?? [])
            ScoreHead(page.lead)
            ScoreUsualCard(title: "影响恢复的因素", aspect: .heart, lines: page.lines)
            // The gauge already sets the number large: the card names the
            // band it falls in and shows where that sits among the three, in
            // steps of the page's one colour rather than traffic lights.
            SomaChartCard(eyebrow: "准备状态", value: page.lead.word, note: page.readinessNote) {
                SomaBandStrip(bands: ScoreExplainerKit.bands("疲劳", "部分恢复", "已恢复", higherIsBetter: nil),
                              aspect: .heart, marker: page.lead.value.map(Double.init),
                              markerLabel: page.lead.value == nil ? nil : String(localized: "今天"))
            }
            ScoreLinks(links: [
                ScoreLink(title: "分数如何计算") { sheet = .built },
            ])
            ScorePageLinks(routes: [(.stress, "今日压力", health.scores?.stress.map(String.init)),
                                    (.sleep, "昨晚的睡眠", health.scores?.sleep.map(String.init))])
            if let move = page.move {
                ScoreMoveCard(move: move, aspect: .heart)
            }
        }
        .scoreInputs([.heart, .breathing], into: $inputs)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .built: RecoveryBuiltSheet(page: page)
            case .history: ScoreHistorySheet(kind: .recovery, scores: health.scores)
            }
        }
    }
}

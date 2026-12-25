import Charts
import SwiftUI

/// How the share of the producer's notes you spot changes over time. The line pools recent cups, since
/// a single cup has only a few notes to match and swings wildly; the dots are what each day scored.
struct PalateTrendChart: View {
    let trend: [TasteInsights.PalateDay]

    let accent: Color

    @State private var selectedDate: Date?

    private var linePoints: [(date: Date, rate: Double)] {
        trend.compactMap { day in day.recentRate.map { (day.date, $0) } }
    }

    private var axisDates: [Date] {
        guard let first = trend.first?.date, let last = trend.last?.date else { return [] }
        let span = last.timeIntervalSince(first)
        return span < 4 * 86_400 ? [first, last] : [first, first.addingTimeInterval(span / 2), last]
    }

    private var selectedDay: TasteInsights.PalateDay? {
        guard let selectedDate else { return nil }
        return trend.min {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if linePoints.count >= 2 {
                chart
                legend
            }
        }
    }

    /// The latest value, or the touched day's while a finger is on the chart.
    @ViewBuilder
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Notes spotted over time")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.secondaryInk)
            if linePoints.count < 2 {
                Text("Your trend shows up here after a few more days of cups with notes.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryInk)
            } else if let day = selectedDay {
                Text("\(day.date.formatted(.dateTime.day().month())): \(day.hits) of \(day.total) notes")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            } else if let latest = linePoints.last {
                Text("\(percent(latest.rate)) over your last \(TasteInsights.trendWindow) cups")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(trend) { day in
                PointMark(x: .value("Day", day.date), y: .value("That day", day.rate))
                    .symbolSize(40)
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .accessibilityLabel(day.date.formatted(date: .abbreviated, time: .omitted))
                    .accessibilityValue("\(day.hits) of \(day.total) notes spotted")
            }
            ForEach(linePoints, id: \.date) { point in
                LineMark(x: .value("Day", point.date), y: .value("Recent cups", point.rate))
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(accent)
                    .accessibilityLabel(point.date.formatted(date: .abbreviated, time: .omitted))
                    .accessibilityValue("\(percent(point.rate)) over recent cups")
            }
            if let day = selectedDay {
                RuleMark(x: .value("Day", day.date))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
                PointMark(x: .value("Day", day.date), y: .value("That day", day.rate))
                    .symbolSize(80)
                    .foregroundStyle(Color.primary)
                    .accessibilityHidden(true)
            }
        }
        .chartYScale(domain: 0...1, range: .plotDimension(padding: 6))
        .chartXScale(range: .plotDimension(padding: 20))
        .chartYAxis {
            AxisMarks(values: [0, 0.5, 1]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let rate = value.as(Double.self) { Text(percent(rate)) }
                }
            }
        }
        .chartXAxis {
            // Start, middle and end, kept inside the plot so the last date isn't cut off.
            AxisMarks(preset: .aligned, values: axisDates) { _ in
                AxisValueLabel(format: .dateTime.day().month())
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 170)
    }

    private var legend: some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) {
                Rectangle().fill(accent).frame(width: 16, height: 3)
                Text("Last \(TasteInsights.trendWindow) cups")
            }
            HStack(spacing: 6) {
                Circle().fill(Color.secondary.opacity(0.45)).frame(width: 7, height: 7)
                Text("Each day")
            }
        }
        .font(.caption)
        .foregroundStyle(Color.secondaryInk)
        .accessibilityHidden(true)
    }

    private func percent(_ rate: Double) -> String {
        rate.formatted(.percent.precision(.fractionLength(0)))
    }
}

#Preview {
    let hits = [1, 0, 2, 1, 3, 2, 2, 3, 2, 4, 3, 4]
    let recent: [Double?] = [nil, nil, 0.25, 0.25, 0.35, 0.4, 0.5, 0.55, 0.6, 0.65, 0.7, 0.8]
    let trend = hits.indices.map { index -> TasteInsights.PalateDay in
        let date = Date.now.addingTimeInterval(86_400 * Double(index - hits.count))
        return TasteInsights.PalateDay(date: date, hits: hits[index], total: 4, recentRate: recent[index])
    }
    List {
        PalateTrendChart(trend: trend, accent: BagPrint(number: 1).color)
        PalateTrendChart(trend: [], accent: BagPrint(number: 1).color)
    }
}

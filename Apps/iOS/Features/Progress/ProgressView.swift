import SwiftUI
import SwiftData
import Charts
import LiftCore
import LiftData

/// Strength trend over time. The point of the app is getting stronger, so
/// this answers one question directly: am I going up?
struct ProgressTabView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    @Environment(\.modelContext) private var context
    @State private var suggestions: [ProgressionSuggestion] = []
    @State private var selectedExerciseID: String?
    @State private var range: Range = .threeMonths

    enum Range: String, CaseIterable, Identifiable {
        case month = "1M", threeMonths = "3M", year = "1Y", all = "All"
        var id: String { rawValue }
        var days: Int? {
            switch self {
            case .month: 30
            case .threeMonths: 90
            case .year: 365
            case .all: nil
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if trackedExercises.isEmpty {
                    FriendlyEmpty(title: "Your story starts soon",
                                  message: "After two workouts, you’ll see your strength climb here.",
                                  symbol: "chart.line.uptrend.xyaxis", color: DS.Fill.mint)
                } else {
                    content
                }
            }
            .navigationTitle("Progress")
        }
        .onAppear {
            if selectedExerciseID == nil { selectedExerciseID = trackedExercises.first?.id }
            suggestions = CoachingService.suggestions(in: context)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.lg) {
                exercisePicker

                if points.count >= 2 {
                    story
                    chart
                    statsRow
                } else if points.count == 1 {
                    singleSessionNote
                    rangePicker
                } else {
                    Text("No sets for this exercise in this range.")
                        .font(DS.PhoneType.label)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, DS.Space.xl)
                    rangePicker
                }
            }
            .padding(.horizontal, DS.Space.lg)
            .padding(.bottom, DS.Space.xl)
        }
        .warmBackground()
        .animation(DS.Motion.standard, value: selectedExerciseID)
        .animation(DS.Motion.standard, value: range)
    }

    /// The chart's answer in words.
    private var story: some View {
        let up = change > 0.5
        return ZStack(alignment: .trailing) {
            LivingPebble(color: up ? DS.Fill.sun : DS.Fill.coral, breath: 0.08)
                .frame(width: 130, height: 130)
                .offset(x: 34, y: 26)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(up ? "You’re \(format(change)) \(unitSymbol) stronger" : change < -0.5 ? "A small step back" : "Holding steady")
                    .font(DS.PhoneType.title)
                Text(up ? "on \(exerciseName) since \((points.first?.date ?? Date()).formatted(.dateTime.month(.wide).day()))"
                        : "Rest, eat, go again. Your next weight allows for it.")
                    .font(DS.PhoneType.label)
            }
            .foregroundStyle(DS.Fill.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 60)
            .padding(DS.Space.lg)
        }
        .background((up ? DS.Fill.mint : DS.Fill.lilac).gradient)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
    }

    private var exerciseName: String { selectedExerciseID.flatMap { ExerciseCatalog.find(id: $0)?.shortName.lowercased() } ?? "this lift" }
    private var unitSymbol: String { suggestions.first { $0.exerciseID == selectedExerciseID }?.unit.symbol ?? "lb" }

    // MARK: - Controls

    private var exercisePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.sm) {
                ForEach(trackedExercises, id: \.id) { ex in
                    Chip(title: ex.shortName, isOn: ex.id == selectedExerciseID) { selectedExerciseID = ex.id }
                }
            }
        }
    }

    private var rangePicker: some View {
        Picker("Range", selection: $range) {
            ForEach(Range.allCases) { r in Text(r.rawValue).tag(r) }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Chart

    private var chart: some View {
        VStack(alignment: .leading, spacing: DS.Space.sm) {
            Text("Estimated one-rep max, \(unitSymbol)")
                .font(DS.PhoneType.caption)
                .foregroundStyle(.secondary)

            Chart(points) { p in
                AreaMark(x: .value("Date", p.date), y: .value("e1RM", p.oneRM))
                    .foregroundStyle(
                        .linearGradient(
                            colors: [DS.Fill.apricot.opacity(0.45), DS.Fill.apricot.opacity(0.03)],
                            startPoint: .top, endPoint: .bottom)
                    )
                    .interpolationMethod(.monotone)

                LineMark(x: .value("Date", p.date), y: .value("e1RM", p.oneRM))
                    .foregroundStyle(DS.Palette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.monotone)

                PointMark(x: .value("Date", p.date), y: .value("e1RM", p.oneRM))
                    .foregroundStyle(DS.Palette.accent)
                    .symbolSize(28)
            }
            .chartYScale(domain: yDomain)
            .chartXAxis { AxisMarks(preset: .aligned) }
            .frame(height: 220)
            // Without this the AreaMark gradient paints past the frame and
            // tints everything below the chart.
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
            rangePicker
        }
        .card()
    }

    private var statsRow: some View {
        HStack(spacing: DS.Space.sm) {
            MetricView(value: format(points.last?.oneRM ?? 0), label: "now",
                       tint: DS.Palette.good)
            Divider().frame(height: 34)
            MetricView(value: format(points.map(\.oneRM).max() ?? 0), label: "best")
            Divider().frame(height: 34)
            MetricView(value: changeText, label: "change",
                       tint: change >= 0 ? DS.Palette.good : DS.Palette.destructive)
        }
        .card()
    }

    private var singleSessionNote: some View {
        HStack(spacing: DS.Space.sm) {
            Image(systemName: "info.circle")
            Text("One session logged. A second one draws the trend.")
                .font(DS.PhoneType.label)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Data

    struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let oneRM: Double
    }

    /// Exercises with at least one working set, most recently trained first.
    private var trackedExercises: [ExerciseDef] {
        var seen: [String] = []
        for session in sessions {
            for set in (session.sets ?? []) where !set.isWarmup {
                if !seen.contains(set.exerciseID) { seen.append(set.exerciseID) }
            }
        }
        return seen.compactMap { ExerciseCatalog.find(id: $0) }
    }

    /// Best estimated 1RM per session, which smooths out rep-scheme changes
    /// better than charting raw top-set weight.
    private var points: [Point] {
        guard let id = selectedExerciseID else { return [] }
        let cutoff = range.days.map { Date().addingTimeInterval(-Double($0) * 86_400) }

        return sessions
            .filter { session in cutoff.map { session.startedAt >= $0 } ?? true }
            .compactMap { session -> Point? in
                let sets = (session.sets ?? []).filter { $0.exerciseID == id && !$0.isWarmup }
                guard !sets.isEmpty else { return nil }
                let best = sets
                    .map { ProgressionEngine.estimatedOneRepMax(weight: $0.weight, reps: $0.reps) }
                    .max() ?? 0
                guard best > 0 else { return nil }
                return Point(date: session.startedAt, oneRM: best)
            }
            .sorted { $0.date < $1.date }
    }

    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.oneRM)
        guard let lo = values.min(), let hi = values.max() else { return 0...100 }
        let pad = max((hi - lo) * 0.2, hi * 0.05, 5)
        return max(0, lo - pad)...(hi + pad)
    }

    private var change: Double {
        guard let first = points.first?.oneRM, let last = points.last?.oneRM else { return 0 }
        return last - first
    }

    private var changeText: String {
        let sign = change >= 0 ? "+" : ""
        return sign + format(change)
    }

    private func format(_ v: Double) -> String {
        v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}

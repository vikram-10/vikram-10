import SwiftUI
import LiftCore

struct WorkoutSummaryView: View {
    @Environment(WorkoutController.self) private var controller
    let summary: WorkoutController.Summary
    private var duration: TimeInterval { summary.duration }
    private var setCount: Int { controller.flow.sets.count }

    @State private var appeared = false

    private var totalVolume: Double {
        controller.flow.sets
            .filter { !$0.isWarmup }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    /// Each lift once, in the order done, with its heaviest set.
    private var lifts: [(name: String, best: String)] {
        let working = controller.flow.sets.filter { !$0.isWarmup }
        var seen: [String] = []
        for set in working where !seen.contains(set.exerciseID) { seen.append(set.exerciseID) }
        return seen.compactMap { id in
            guard let best = working.filter({ $0.exerciseID == id }).max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return nil }
            let load = best.weight > 0 ? "\(ProgressionEngine.format(best.weight)) × " : ""
            return (ExerciseCatalog.find(id: id)?.shortName ?? id, "\(load)\(best.reps)")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.md) {
                Label("Nice work", systemImage: "checkmark.circle.fill")
                    .font(DS.WatchType.title)
                    .foregroundStyle(DS.Palette.good)
                    .symbolEffect(.bounce, value: appeared)

                HStack(spacing: DS.Space.xs) {
                    stat("\(setCount)", "sets")
                    divider
                    stat(durationText, "time")
                    if totalVolume > 0 {
                        divider
                        stat(volumeText, "volume")
                    }
                }
                .padding(.vertical, DS.Space.sm)
                .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.Radius.md))

                ForEach(summary.missed) { missed in
                    VStack(spacing: DS.Space.xs) {
                        Text("Did I miss one?").font(DS.WatchType.body)
                        Text("\(missed.exercise.shortName), about \(missed.reps) reps")
                            .font(DS.WatchType.label)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        HStack {
                            Button("No") { controller.answer(missed, add: false) }.buttonStyle(.bordered)
                            Button("Add") { controller.answer(missed, add: true) }
                                .buttonStyle(.borderedProminent)
                                .tint(DS.Fill.lilac)
                                .foregroundStyle(DS.Fill.ink)
                        }
                    }
                    .padding(DS.Space.sm)
                    .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                }

                VStack(spacing: DS.Space.xs) {
                    ForEach(lifts, id: \.name) { lift in
                        HStack {
                            Text(lift.name).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer()
                            Text(lift.best).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                        }
                        .font(DS.WatchType.label)
                    }
                }

                MainButton(title: "Done") { controller.resetToIdle() }
                    .handGestureShortcut(.primaryAction)
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .glow(DS.Fill.mint)
        .onAppear { appeared = true }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(DS.WatchType.body.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(DS.WatchType.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.25))
            .frame(width: 1, height: 22)
    }

    private var durationText: String {
        let m = Int(duration) / 60, s = Int(duration) % 60
        return m > 0 ? "\(m)m" : "\(s)s"
    }

    private var volumeText: String {
        totalVolume >= 1000
            ? String(format: "%.1fk", totalVolume / 1000)
            : String(format: "%.0f", totalVolume)
    }
}

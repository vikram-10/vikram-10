import SwiftUI
import WatchKit
import LiftCore

/// Between-set rest. The countdown is the hero; under it, what you're walking
/// back to. The flow ends the rest; this only draws it.
struct RestTimerView: View {
    @Environment(WorkoutController.self) private var controller
    let endTime: Date
    let speak: () -> Void

    @State private var started = Date()
    @State private var warned = false

    var body: some View {
        VStack(spacing: DS.Space.xs) {
            justLogged

            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let remaining = max(0, Int(endTime.timeIntervalSince(timeline.date).rounded(.up)))
                let total = max(1, endTime.timeIntervalSince(started))
                let ending = remaining <= 10
                ZStack {
                    ProgressRing(progress: 1 - Double(remaining) / total,
                                 tint: ending ? DS.Palette.caution : DS.Palette.accent, lineWidth: 5)
                    Text(remaining >= 60 ? String(format: "%d:%02d", remaining / 60, remaining % 60) : "\(remaining)")
                        .font(DS.WatchType.value)
                        .monospacedDigit()
                        .foregroundStyle(ending ? DS.Palette.caution : .primary)
                }
                // One tap at ten seconds, so you can start setting up.
                .onChange(of: ending) { _, now in
                    if now, !warned { warned = true; WKInterfaceDevice.current().play(.directionUp) }
                }
            }
            .frame(minWidth: 70, maxWidth: 88, minHeight: 70, maxHeight: 88)

            if let next = controller.flow.next {
                Text("Next: \(next.exerciseName) \(next.load) × \(next.repTarget)")
                    .font(DS.WatchType.label)
                    .foregroundStyle(DS.Palette.suggestion)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            } else if let tempo = controller.lastTempoSummary {
                Text(tempo).font(DS.WatchType.label).foregroundStyle(.secondary)
            }

            HStack(spacing: DS.Space.xs) {
                MicButton(action: speak)
                    .handGestureShortcut(.primaryAction)
                Button { controller.skipRest() } label: {
                    Text("Skip").font(DS.WatchType.body).frame(minWidth: 44, minHeight: 40)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, DS.Space.xs)
    }

    @ViewBuilder
    private var justLogged: some View {
        if let last = controller.flow.sets.last {
            Label("\(ExerciseCatalog.find(id: last.exerciseID)?.shortName ?? "") \(ProgressionEngine.format(last.weight)) × \(last.reps)",
                  systemImage: "checkmark")
                .font(DS.WatchType.caption)
                .foregroundStyle(DS.Palette.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

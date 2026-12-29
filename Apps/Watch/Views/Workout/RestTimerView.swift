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
        ViewThatFits(in: .vertical) {
            layout(showsLogged: true)
            layout(showsLogged: false)
        }
        .background(alignment: .top) {
            // In as it grows, out as it shrinks.
            LivingPebble(color: DS.Fill.lilac, breath: 0.3, wobble: 0.05)
                .opacity(0.32)
                .frame(width: 150, height: 150)
                .offset(y: -34)
        }
        .padding(.horizontal, DS.Space.xs)
        .finishButton()
    }

    private func layout(showsLogged: Bool) -> some View {
        VStack(spacing: DS.Space.xs) {
            if showsLogged { justLogged }

            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let remaining = max(0, Int(endTime.timeIntervalSince(timeline.date).rounded(.up)))
                let total = max(1, endTime.timeIntervalSince(started))
                let ending = remaining <= 10
                VStack(spacing: 0) {
                    Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                        .font(DS.WatchType.hero)
                        .monospacedDigit()
                        .foregroundStyle(ending ? DS.Palette.caution : .primary)
                        .contentTransition(.numericText(countsDown: true))
                    ProgressView(value: min(1, Double(remaining) / total))
                        .tint(ending ? DS.Fill.sun : DS.Fill.lilac)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(remaining) seconds of rest left")
                // One tap at ten seconds, so you can start setting up.
                .onChange(of: ending) { _, now in
                    if now, !warned { warned = true; WKInterfaceDevice.current().play(.directionUp) }
                }
            }

            Spacer(minLength: 0)
            upNext
            Spacer(minLength: 0)

            HStack(spacing: DS.Space.sm) {
                MicButton(action: speak)
                    .handGestureShortcut(.primaryAction)
                SideButton(symbol: "forward.end.fill", label: "Skip rest") { controller.skipRest() }
            }
        }
    }

    @ViewBuilder
    private var justLogged: some View {
        if let last = controller.flow.sets.last {
            Label("Logged \(last.weight > 0 ? "\(ProgressionEngine.format(last.weight)) × " : "")\(last.reps)", systemImage: "checkmark")
                .font(DS.WatchType.label)
                .foregroundStyle(DS.Palette.good)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var upNext: some View {
        if let next = controller.flow.next {
            VStack(spacing: 0) {
                Text("Next · \(next.exerciseName)")
                    .font(DS.WatchType.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(next.load) × \(next.repTarget)")
                    .font(DS.WatchType.title)
                    .monospacedDigit()
                    .foregroundStyle(DS.Palette.suggestion)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else if let tempo = controller.lastTempoSummary {
            Text(tempo).font(DS.WatchType.label).foregroundStyle(.secondary)
        }
    }
}

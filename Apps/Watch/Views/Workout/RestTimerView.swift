import SwiftUI
import WatchKit

/// Between-set rest. The countdown is the hero; the next-set hint sits under
/// it so you know what you're walking back to without tapping anything.
struct RestTimerView: View {
    @Environment(WorkoutController.self) private var controller
    let endTime: Date
    let nextHint: String

    @State private var remaining: Int = 0
    @State private var total: Int = 1
    @State private var warned = false

    private var progress: Double {
        guard total > 0 else { return 0 }
        return 1 - (Double(remaining) / Double(total))
    }

    private var isFinalCountdown: Bool { remaining <= 10 && remaining > 0 }

    var body: some View {
        VStack(spacing: DS.Space.sm) {
            ZStack {
                ProgressRing(
                    progress: progress,
                    tint: isFinalCountdown ? DS.Palette.caution : DS.Palette.accent,
                    lineWidth: 6
                )

                VStack(spacing: 0) {
                    Text("\(remaining)")
                        .font(DS.WatchType.hero)
                        .monospacedDigit()
                        .foregroundStyle(isFinalCountdown ? DS.Palette.caution : .primary)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(DS.Motion.snappy, value: remaining)

                    Text("rest")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 104, height: 104)

            if !nextHint.isEmpty {
                Text(nextHint)
                    .font(DS.WatchType.label)
                    .foregroundStyle(DS.Palette.suggestion)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, DS.Space.sm)
                    .transition(.opacity)
            }

            Button {
                controller.skipRest()
            } label: {
                Text("Skip")
                    .font(DS.WatchType.body)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, DS.Space.sm)
        .onAppear {
            total = max(1, Int(endTime.timeIntervalSinceNow.rounded(.up)))
            tick()
        }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            tick()
        }
    }

    private func tick() {
        let next = max(0, Int(endTime.timeIntervalSinceNow.rounded(.up)))

        // One warning tap at ten seconds, so you can start setting up.
        if next <= 10 && !warned && next > 0 {
            warned = true
            WKInterfaceDevice.current().play(.directionUp)
        }

        remaining = next
        if next == 0 {
            WKInterfaceDevice.current().play(.notification)
            controller.skipRest()
        }
    }
}

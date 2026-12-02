import SwiftUI
import LiftCore

struct WorkoutSummaryView: View {
    @Environment(WorkoutController.self) private var controller
    let duration: TimeInterval
    let setCount: Int

    @State private var appeared = false

    private var totalVolume: Double {
        controller.sessionSets
            .filter { !$0.isWarmup }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.md) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(DS.Palette.accent)
                    .symbolEffect(.bounce, value: appeared)

                Text("Done")
                    .font(DS.WatchType.title)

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
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))

                Button {
                    controller.resetToIdle()
                } label: {
                    Text("Done")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Palette.accent)
            }
            .padding(.horizontal, DS.Space.xs)
        }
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

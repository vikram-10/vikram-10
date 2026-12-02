import SwiftUI

struct RestTimerView: View {
    @Environment(WorkoutController.self) private var controller
    let endTime: Date
    let nextHint: String
    @State private var remaining: Int = 0

    var body: some View {
        VStack(spacing: 12) {
            Text("Rest")
                .font(.headline)
                .foregroundStyle(.secondary)

            Text("\(remaining)s")
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(remaining <= 10 ? .orange : .primary)
                .contentTransition(.numericText())
                .animation(.spring, value: remaining)

            if !nextHint.isEmpty {
                Text(nextHint)
                    .font(.caption)
                    .foregroundStyle(.teal)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }

            Button {
                controller.skipRest()
            } label: {
                Label("Skip", systemImage: "forward.fill")
                    .font(.subheadline)
            }
            .buttonStyle(.bordered)
            .tint(.secondary)
        }
        .padding()
        .onAppear { tick() }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            tick()
        }
    }

    private func tick() {
        remaining = max(0, Int(endTime.timeIntervalSinceNow.rounded(.up)))
        if remaining == 0 { controller.skipRest() }
    }
}

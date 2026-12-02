import SwiftUI

struct StepsView: View {
    @Environment(StepsService.self) private var steps

    var body: some View {
        VStack(spacing: 16) {
            // Ring
            ZStack {
                Circle()
                    .stroke(Color.mint.opacity(0.2), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: steps.progress)
                    .stroke(
                        LinearGradient(colors: [.mint, .teal], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut, value: steps.progress)

                VStack(spacing: 2) {
                    Text("\(steps.todaySteps)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(steps.isGoalMet ? .green : .primary)

                    Text("/ \(steps.dailyGoal)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Image(systemName: steps.isGoalMet ? "checkmark.circle.fill" : "figure.walk")
                        .foregroundStyle(steps.isGoalMet ? .green : .mint)
                        .font(.caption)
                }
            }
            .frame(width: 110, height: 110)

            Text(steps.isGoalMet ? "Goal reached!" : "\(steps.dailyGoal - steps.todaySteps) to go")
                .font(.subheadline)
                .foregroundStyle(steps.isGoalMet ? .green : .secondary)
        }
        .navigationTitle("Steps")
    }
}

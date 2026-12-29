import SwiftUI

struct StartWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showActive = false
    @State private var isStarting = false
    @State private var failed = false

    private var suggestionCount: Int {
        controller.connectivity.watchContext.suggestions.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(DS.Palette.accent)
                    .symbolEffect(.bounce, value: showActive)

                Text("Spotter")
                    .font(DS.WatchType.title)

                subtitle
                    .frame(minHeight: 28)

                Button(action: start) {
                    Group {
                        if isStarting {
                            ProgressView().tint(.black)
                        } else {
                            Text("Start")
                                .font(DS.WatchType.body.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Palette.accent)
                .disabled(isStarting)
            }
            .padding(.horizontal, DS.Space.xs)
            .animation(DS.Motion.standard, value: isStarting)
        }
        .navigationDestination(isPresented: $showActive) {
            ActiveWorkoutView()
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        if failed {
            Text("Couldn't start. Check Health permissions.")
                .font(DS.WatchType.caption)
                .foregroundStyle(DS.Palette.caution)
                .multilineTextAlignment(.center)
        } else if suggestionCount > 0 {
            Label("\(suggestionCount) ready", systemImage: "sparkles")
                .font(DS.WatchType.caption)
                .foregroundStyle(DS.Palette.suggestion)
        } else {
            Text("Ready to lift?")
                .font(DS.WatchType.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func start() {
        guard !isStarting else { return }
        isStarting = true
        failed = false
        Task {
            await controller.startWorkout()
            isStarting = false
            // startWorkout() returns to .idle when HealthKit refuses; don't
            // navigate into a workout that isn't actually running.
            if case .idle = controller.phase {
                failed = true
            } else {
                showActive = true
            }
        }
    }
}

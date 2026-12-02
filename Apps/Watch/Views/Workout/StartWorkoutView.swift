import SwiftUI

struct StartWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showActive = false
    @State private var isStarting = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.green)
                    .padding(.top, 2)

                Text("Milo")
                    .font(.title2.bold())

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                Button {
                    guard !isStarting else { return }
                    isStarting = true
                    Task {
                        await controller.startWorkout()
                        isStarting = false
                        if case .idle = controller.phase {
                            // start failed (e.g. HealthKit denied) — stay put
                        } else {
                            showActive = true
                        }
                    }
                } label: {
                    if isStarting {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Start", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(isStarting)
                .padding(.top, 2)
            }
            .padding(.horizontal, 4)
        }
        .navigationDestination(isPresented: $showActive) {
            ActiveWorkoutView()
        }
    }

    private var subtitle: String {
        let count = controller.connectivity.watchContext.suggestions.count
        return count > 0 ? "\(count) suggestions ready" : "Ready to lift?"
    }
}

import SwiftUI

struct StartWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showActive = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "dumbbell.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)

            Text("Overload")
                .font(.largeTitle.bold())

            Text("Ready to lift?")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                Task {
                    await controller.startWorkout()
                    showActive = true
                }
            } label: {
                Label("Start", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
        }
        .padding()
        .navigationDestination(isPresented: $showActive) {
            ActiveWorkoutView()
        }
    }
}

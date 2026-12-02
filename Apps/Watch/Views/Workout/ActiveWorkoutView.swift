import SwiftUI
import LiftCore

struct ActiveWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showExercisePicker = false
    @State private var showVoiceEntry = false
    @State private var showFinishConfirm = false

    var body: some View {
        Group {
            switch controller.phase {
            case .active:
                activeContent
            case .armed(let eid, let ename, let weight, let unit):
                NavigationLink(isActive: .constant(true)) {
                    LogSetView(
                        exerciseID: eid,
                        exerciseName: ename,
                        suggestion: controller.connectivity.watchContext.suggestions.first { $0.exerciseID == eid }
                    )
                } label: { EmptyView() }
                activeContent
            case .rest(let endTime, let nextHint):
                RestTimerView(endTime: endTime, nextHint: nextHint)
            case .ending:
                ProgressView("Finishing…")
            case .summary(let duration, let count):
                WorkoutSummaryView(duration: duration, setCount: count)
            default:
                EmptyView()
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack { ExercisePickerView() }
        }
        .sheet(isPresented: $showVoiceEntry) {
            NavigationStack { VoiceSetEntryView() }
        }
        .confirmationDialog("End workout?", isPresented: $showFinishConfirm) {
            Button("Finish", role: .destructive) {
                Task { await controller.finishWorkout() }
            }
        }
    }

    private var activeContent: some View {
        VStack(spacing: 10) {
            // Timer
            Text(controller.elapsedFormatted)
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.green)

            // Set count
            Text("\(controller.sessionSets.count) sets")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            // Last set summary
            if let last = controller.lastSet {
                Text("\(last.exerciseName) · \(last.weight, specifier: "%.0f")\(last.unit.symbol) × \(last.reps)")
                    .font(.caption)
                    .foregroundStyle(.teal)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer()

            // Actions
            HStack(spacing: 6) {
                Button {
                    showVoiceEntry = true
                } label: {
                    Label("Say", systemImage: "mic.fill")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .handGestureShortcut(.primaryAction)

                Button {
                    showExercisePicker = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                .tint(.blue)

                Button {
                    showFinishConfirm = true
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
        }
        .padding()
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
    }
}

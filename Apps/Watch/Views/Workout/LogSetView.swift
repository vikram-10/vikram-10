import SwiftUI
import LiftCore

struct LogSetView: View {
    @Environment(WorkoutController.self) private var controller

    let exerciseID: String
    let exerciseName: String

    @State private var weight: Double
    @State private var unit: Units
    @State private var reps: Int = 5
    @State private var isWarmup = false

    init(exerciseID: String, exerciseName: String, suggestion: ConnectivityMessage.ExerciseSuggestion?) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        let sugWeight = suggestion.map { $0.weight } ?? 0
        let sugUnit = suggestion.flatMap { Units(rawValue: $0.unit) } ?? .lb
        self._weight = State(initialValue: sugWeight)
        self._unit = State(initialValue: sugUnit)
        self._reps = State(initialValue: suggestion?.repsLow ?? 5)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(exerciseName)
                    .font(.headline)
                    .multilineTextAlignment(.center)

                // Weight input
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weight")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button { weight = max(0, weight - weightIncrement) } label: {
                            Image(systemName: "minus")
                                .font(.title3.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)

                        Text("\(weight, specifier: "%.1f")")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                            .focusable()
                            .digitalCrownRotation($weight, from: 0, through: 999, by: weightIncrement, sensitivity: .medium, isHapticFeedbackEnabled: true)

                        Button { weight = min(999, weight + weightIncrement) } label: {
                            Image(systemName: "plus")
                                .font(.title3.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                    }
                }

                Picker("Unit", selection: $unit) {
                    Text("lb").tag(Units.lb)
                    Text("kg").tag(Units.kg)
                }
                .pickerStyle(.wheel)
                .frame(height: 50)

                // Reps input
                VStack(alignment: .leading, spacing: 4) {
                    Text("Reps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button { reps = max(1, reps - 1) } label: {
                            Image(systemName: "minus")
                                .font(.title3.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)

                        Text("\(reps)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                            .focusable()
                            .digitalCrownRotation(Binding(
                                get: { Double(reps) },
                                set: { reps = max(1, min(50, Int($0))) }
                            ), from: 1, through: 50, by: 1, sensitivity: .medium, isHapticFeedbackEnabled: true)

                        Button { reps = min(50, reps + 1) } label: {
                            Image(systemName: "plus")
                                .font(.title3.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                    }
                }

                Toggle("Warmup", isOn: $isWarmup)
                    .font(.subheadline)

                Button {
                    controller.commitSet(reps: reps, isWarmup: isWarmup)
                } label: {
                    Label("Log Set", systemImage: "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(weight <= 0 && !isWarmup)
            }
            .padding()
        }
        .navigationTitle("Log Set")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var weightIncrement: Double { unit == .lb ? 2.5 : 1.25 }
}

import SwiftUI
import LiftCore

struct ExercisePickerView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var searchText = ""

    private let exercises = ExerciseCatalog.all

    var filtered: [ExerciseDef] {
        guard !searchText.isEmpty else { return exercises }
        let q = searchText.lowercased()
        return exercises.filter {
            $0.name.lowercased().contains(q) ||
            $0.aliases.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        List {
            ForEach(filtered) { exercise in
                Button {
                    let suggestion = controller.connectivity.watchContext.suggestions.first {
                        $0.exerciseID == exercise.id
                    }
                    let weight = suggestion.map { $0.weight } ?? 0
                    let unit = Units(rawValue: suggestion?.unit ?? "lb") ?? .lb
                    controller.armSet(
                        exerciseID: exercise.id,
                        exerciseName: exercise.shortName,
                        weight: weight,
                        unit: unit
                    )
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.shortName).font(DS.WatchType.body.weight(.semibold))
                        if let s = controller.connectivity.watchContext.suggestions.first(where: { $0.exerciseID == exercise.id }) {
                            Text(String(format: "%.0f", s.weight) + " \(s.unit) · \(s.repsLow)–\(s.repsHigh) reps")
                                .font(.caption)
                                .foregroundStyle(.teal)
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText)
        .navigationTitle("Exercise")
    }
}

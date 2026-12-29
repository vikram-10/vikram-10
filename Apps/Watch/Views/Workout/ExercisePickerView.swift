import SwiftUI
import LiftCore

/// The touch fallback. Lifts you actually do come first.
struct ExercisePickerView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var results: [ExerciseDef] {
        if searchText.isEmpty {
            return controller.connectivity.watchContext.suggestions.compactMap { ExerciseCatalog.find(id: $0.exerciseID) }
        }
        return Array(ExerciseCatalog.search(searchText).prefix(40))
    }

    var body: some View {
        List {
            if results.isEmpty {
                Text(searchText.isEmpty ? "Search for a lift, or say its name." : "No match")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
            }
            ForEach(results) { exercise in
                Button {
                    controller.arm(exerciseID: exercise.id)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.shortName).font(DS.WatchType.body.weight(.semibold))
                        if let g = controller.flow.guidance[exercise.id] {
                            Text("\(ProgressionEngine.format(g.weight)) \(g.unit.symbol) · \(g.repsLow)–\(g.repsHigh)")
                                .font(DS.WatchType.caption)
                                .foregroundStyle(DS.Palette.suggestion)
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText)
        .navigationTitle("Exercise")
    }
}

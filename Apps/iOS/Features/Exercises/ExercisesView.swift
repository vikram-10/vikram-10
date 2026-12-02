import SwiftUI
import LiftCore

struct ExercisesView: View {
    @State private var search = ""

    private var filtered: [ExerciseDef] {
        guard !search.isEmpty else { return ExerciseCatalog.all }
        return ExerciseCatalog.all.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.aliases.contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { ex in
                NavigationLink(destination: ExerciseDetailView(exercise: ex)) {
                    ExerciseRow(exercise: ex)
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Exercises")
        }
    }
}

private struct ExerciseRow: View {
    let exercise: ExerciseDef

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
                .font(.headline)
            Text(exercise.primaryMuscles.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

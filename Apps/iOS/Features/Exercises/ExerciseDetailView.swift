import SwiftUI
import SwiftData
import LiftData
import LiftCore

struct ExerciseDetailView: View {
    let exercise: ExerciseDef
    @Query private var allSettings: [ExerciseSettings]
    @Environment(\.modelContext) private var context

    private var settings: ExerciseSettings? {
        allSettings.first { $0.exerciseID == exercise.id }
    }

    var body: some View {
        List {
            Section("Info") {
                LabeledContent("Equipment", value: exercise.equipment.capitalized)
                LabeledContent("Muscles", value: exercise.primaryMuscles.joined(separator: ", "))
                LabeledContent("Body Region", value: exercise.bodyRegion.rawValue.capitalized)
            }

            Section("Defaults") {
                LabeledContent("Rep Range") {
                    Text("\(exercise.defaultRepRangeLow)–\(exercise.defaultRepRangeHigh)")
                }
                LabeledContent("Increment") {
                    Text("\(exercise.defaultIncrement, specifier: "%.1f") lb")
                }
            }

            if !exercise.aliases.isEmpty {
                Section("Voice Aliases") {
                    ForEach(exercise.aliases, id: \.self) { alias in
                        Text(alias)
                    }
                }
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.large)
    }
}

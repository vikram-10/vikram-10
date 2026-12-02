import SwiftUI
import SwiftData
import LiftData
import LiftCore

struct AddSetView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var selectedExerciseID = ExerciseCatalog.all.first?.id ?? ""
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var isWarmup = false
    @State private var unit: Units = .lb

    private var exercise: ExerciseDef? { ExerciseDef.find(id: selectedExerciseID) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Exercise") {
                    Picker("Exercise", selection: $selectedExerciseID) {
                        ForEach(ExerciseCatalog.all) { ex in
                            Text(ex.name).tag(ex.id)
                        }
                    }
                }

                Section("Load") {
                    HStack {
                        TextField("Weight", text: $weightText)
                            .keyboardType(.decimalPad)
                        Picker("", selection: $unit) {
                            ForEach(Units.allCases, id: \.self) { Text($0.symbol) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 80)
                    }
                    TextField("Reps", text: $repsText)
                        .keyboardType(.numberPad)
                    Toggle("Warm-up set", isOn: $isWarmup)
                }
            }
            .navigationTitle("Add Set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        !selectedExerciseID.isEmpty &&
        Double(weightText) != nil &&
        Int(repsText) != nil
    }

    private func save() {
        guard let w = Double(weightText), let r = Int(repsText) else { return }
        let nextOrder = (session.sets?.map(\.order).max() ?? -1) + 1
        let set = LoggedSet(
            exerciseID: selectedExerciseID,
            order: nextOrder,
            weight: w,
            unit: unit,
            reps: r,
            isWarmup: isWarmup,
            source: .tap,
            performedAt: Date()
        )
        set.session = session
        if session.sets == nil { session.sets = [] }
        session.sets?.append(set)
        context.insert(set)
        dismiss()
    }
}

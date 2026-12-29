import SwiftUI
import SwiftData
import LiftData
import LiftCore

/// Adds a set, or fixes one that was logged wrong.
struct SetEditor: View {
    let session: WorkoutSession
    let set: LoggedSet?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var exercise: ExerciseDef?
    @State private var weight = ""
    @State private var reps = ""
    @State private var isWarmup = false
    @State private var unit: Units = .lb
    @State private var picking = false
    @FocusState private var focus: Field?

    private enum Field { case weight, reps }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { picking = true } label: {
                        HStack {
                            Text(exercise?.name ?? "Pick an exercise").foregroundStyle(exercise == nil ? DS.Palette.accent : .primary)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    LabeledContent("Weight") {
                        TextField(exercise?.equipment == "bodyweight" ? "0" : "185", text: $weight)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focus, equals: .weight)
                        Picker("Unit", selection: $unit) {
                            ForEach(Units.allCases, id: \.self) { Text($0.symbol).tag($0) }
                        }
                        .labelsHidden()
                    }
                    LabeledContent("Reps") {
                        TextField("8", text: $reps)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing).focused($focus, equals: .reps)
                    }
                    Toggle("Warmup", isOn: $isWarmup)
                }
            }
            .font(DS.PhoneType.body)
            .warmBackground()
            .navigationTitle(set == nil ? "Add set" : "Edit set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(parsed == nil) }
            }
            .sheet(isPresented: $picking) { ExercisePicker { exercise = $0; focus = .weight } }
            .onAppear(perform: load)
        }
        .presentationDetents([.medium, .large])
    }

    private func load() {
        guard exercise == nil else { return }
        let last = (session.sets ?? []).max { $0.order < $1.order }
        // A new set starts from the one before it, which is usually right.
        guard let source = set ?? last else {
            unit = CoachingService.preferences(in: context)?.unitsEnum ?? .lb
            return
        }
        exercise = ExerciseCatalog.find(id: source.exerciseID)
        weight = ProgressionEngine.format(source.weight)
        reps = "\(source.reps)"
        unit = Units(rawValue: source.unit) ?? .lb
        isWarmup = set?.isWarmup ?? false
    }

    private var parsed: (exercise: ExerciseDef, weight: Double, reps: Int)? {
        // The decimal pad types a comma in many regions.
        let number = weight.replacingOccurrences(of: ",", with: ".")
        guard let exercise, let r = Int(reps), (1...200).contains(r),
              let w = number.isEmpty && exercise.equipment == "bodyweight" ? 0 : Double(number), (0...2000).contains(w)
        else { return nil }
        return (exercise, w, r)
    }

    private func save() {
        guard let parsed else { return }
        if let set {
            set.exerciseID = parsed.exercise.id
            set.weight = parsed.weight
            set.unit = unit.rawValue
            set.reps = parsed.reps
            set.isWarmup = isWarmup
        } else {
            let new = LoggedSet(exerciseID: parsed.exercise.id,
                                order: ((session.sets ?? []).map(\.order).max() ?? -1) + 1,
                                weight: parsed.weight, unit: unit, reps: parsed.reps,
                                isWarmup: isWarmup, source: .tap,
                                performedAt: session.endedAt ?? Date())
            context.insert(new)
            new.session = session
        }
        try? context.save()
        CoachingService.syncWatch(from: context)
        dismiss()
    }
}

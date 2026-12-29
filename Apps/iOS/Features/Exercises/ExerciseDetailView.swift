import SwiftUI
import SwiftData
import LiftData
import LiftCore

/// One lift: what to do next, your targets for it, and what you call it.
struct ExerciseDetailView: View {
    let exercise: ExerciseDef
    @Query private var allSettings: [ExerciseSettings]
    @Query private var allAliases: [ExerciseAlias]
    @Query private var allPrefs: [UserPrefs]
    @Environment(\.modelContext) private var context
    @State private var suggestion: ProgressionSuggestion?
    @State private var newAlias = ""

    private var settings: ExerciseSettings? {
        allSettings.filter { $0.exerciseID == exercise.id }.max { $0.modifiedAt < $1.modifiedAt }
    }
    private var unit: Units { settings?.unitOverrideEnum ?? suggestion?.unit ?? allPrefs.first?.unitsEnum ?? .lb }
    private var myAliases: [ExerciseAlias] {
        allAliases.filter { $0.exerciseID == exercise.id }.sorted { $0.phrase < $1.phrase }
    }

    var body: some View {
        List {
            if let suggestion {
                Section("Next time") {
                    SuggestionCard(exercise: exercise, suggestion: suggestion)
                        .listRowInsets(EdgeInsets())
                }
            }

            Section {
                Stepper("Lowest reps: \(low)", value: edit(\.repRangeLow, low), in: 1...high)
                Stepper("Highest reps: \(high)", value: edit(\.repRangeHigh, high), in: low...50)
                Stepper("Add \(ProgressionEngine.format(increment)) \(unit.symbol) at a time",
                        value: edit(\.increment, increment), in: 0.5...50, step: unit == .lb ? 2.5 : 0.5)
                Stepper(rest.map { "Rest: \($0)s" } ?? "Rest: default",
                        value: Binding(get: { rest ?? allPrefs.first?.defaultRestSeconds ?? 120 },
                                       set: { value in change { $0.restSeconds = value } }),
                        in: 30...600, step: 15)
                Stepper(value: Binding(get: { tension }, set: { value in change { $0.tensionSeconds = value } }),
                        in: TimeUnderTension.allowed, step: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Time under tension: \(tension)s")
                        Text("Your Watch taps you when a set reaches this.")
                            .font(DS.PhoneType.caption).foregroundStyle(.secondary)
                    }
                }
                Picker("Unit", selection: Binding(get: { settings?.unitOverrideEnum },
                                                  set: { value in change { $0.unitOverride = value?.rawValue } })) {
                    Text("As logged").tag(Units?.none)
                    ForEach(Units.allCases, id: \.self) { Text($0.symbol).tag(Units?.some($0)) }
                }
            } header: {
                Text("Your targets")
            } footer: {
                Text("Hit \(high) reps on every working set and Spotter adds \(ProgressionEngine.format(increment)) \(unit.symbol) next time. No tension time is proven best, so the default follows your rep range at a steady pace.")
            }

            Section {
                ForEach(myAliases) { Text($0.phrase) }
                    .onDelete { offsets in
                        offsets.map { myAliases[$0] }.forEach(context.delete)
                    }
                HStack {
                    TextField("Add a name", text: $newAlias)
                        .textInputAutocapitalization(.never)
                        .onSubmit(addAlias)
                    Button("Add", action: addAlias).disabled(trimmedAlias.isEmpty)
                }
            } header: {
                Text("What you call it")
            } footer: {
                Text("Say any of these to your Watch.")
            }

            Section("Info") {
                LabeledContent("Equipment", value: exercise.equipment.capitalized)
                LabeledContent("Muscles", value: exercise.primaryMuscles.joined(separator: ", "))
            }
        }
        .font(DS.PhoneType.body)
        .warmBackground()
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .onDisappear { CoachingService.syncWatch(from: context) }
    }

    // MARK: - Targets

    private var low: Int { settings?.repRangeLow ?? exercise.defaultRepRangeLow }
    private var high: Int { settings?.repRangeHigh ?? exercise.defaultRepRangeHigh }
    private var increment: Double { settings?.increment ?? ProgressionEngine.defaultIncrement(for: exercise, unit: unit) }
    private var rest: Int? { settings?.restSeconds }
    private var tension: Int { settings?.tensionSeconds ?? TimeUnderTension.defaultTarget(repsLow: low, repsHigh: high) }

    private func edit<V>(_ path: ReferenceWritableKeyPath<ExerciseSettings, V>, _ current: V) -> Binding<V> {
        Binding(get: { current }, set: { value in change { $0[keyPath: path] = value } })
    }

    /// The first edit starts from what is on screen, not the model's defaults.
    private func change(_ apply: (ExerciseSettings) -> Void) {
        let row = settings ?? {
            let new = ExerciseSettings(exerciseID: exercise.id)
            new.repRangeLow = low
            new.repRangeHigh = high
            new.increment = increment
            context.insert(new)
            return new
        }()
        apply(row)
        row.modifiedAt = Date()
        try? context.save()
        refresh()
    }

    private func refresh() {
        suggestion = CoachingService.suggestions(in: context).first { $0.exerciseID == exercise.id }
    }

    // MARK: - Aliases

    private var trimmedAlias: String { newAlias.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func addAlias() {
        guard !trimmedAlias.isEmpty else { return }
        let phrase = trimmedAlias.lowercased()
        // One phrase means one lift.
        allAliases.filter { $0.phrase == phrase }.forEach(context.delete)
        context.insert(ExerciseAlias(phrase: phrase, exerciseID: exercise.id))
        newAlias = ""
    }
}

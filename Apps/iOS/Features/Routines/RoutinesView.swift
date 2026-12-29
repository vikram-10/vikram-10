import SwiftUI
import SwiftData
import LiftCore
import LiftData

/// Your routines: what you do on a given day, in order.
struct RoutinesView: View {
    @Query(sort: \Routine.name) private var routines: [Routine]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Routine] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !routines.isEmpty {
                    Section {
                        ForEach(routines) { routine in
                            NavigationLink(value: routine) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(routine.name.isEmpty ? "Untitled" : routine.name)
                                        .font(DS.PhoneType.body.weight(.semibold))
                                    Text(summary(routine)).font(DS.PhoneType.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .onDelete { $0.map { routines[$0] }.forEach(context.delete) }
                    } footer: {
                        Text("Tell your Watch “start \(routines.first?.name.lowercased() ?? "push day")”.")
                    }
                }
                let unused = RoutineTemplate.all.filter { t in !routines.contains { $0.name == t.name } }
                if !unused.isEmpty {
                    Section("Start from a template") {
                        ForEach(unused, id: \.name) { template in
                            Button { path = [template.insert(into: context)] } label: {
                                Label(template.name, systemImage: "plus.circle.fill").font(DS.PhoneType.body)
                            }
                        }
                    }
                }
            }
            .warmBackground()
            .navigationTitle("Routines")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Routine.self) { RoutineEditor(routine: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { path = [RoutineTemplate(name: "", exerciseIDs: []).insert(into: context)] } label: {
                        Label("New routine", systemImage: "plus")
                    }
                }
            }
        }
        .onDisappear {
            // A routine opened and left empty was a change of mind.
            for r in routines where r.name.trimmingCharacters(in: .whitespaces).isEmpty && (r.items ?? []).isEmpty { context.delete(r) }
            try? context.save()
            CoachingService.syncWatch(from: context)
        }
    }

    private func summary(_ routine: Routine) -> String {
        let names = routine.orderedItems.compactMap { ExerciseCatalog.find(id: $0.exerciseID)?.shortName }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: ", ")
    }
}

private struct RoutineEditor: View {
    @Bindable var routine: Routine
    @Environment(\.modelContext) private var context
    @State private var picking = false
    @State private var newName = ""

    var body: some View {
        List {
            Section("Name") {
                TextField("Push Day", text: $routine.name).font(DS.PhoneType.value)
            }
            Section {
                ForEach(routine.orderedItems) { item in ItemRow(item: item) }
                    .onDelete(perform: remove)
                    .onMove(perform: move)
                Button { picking = true } label: { Label("Add exercise", systemImage: "plus.circle.fill") }
            } header: {
                Text("Exercises")
            } footer: {
                if (routine.items ?? []).count > 1 { Text("Hold and drag to reorder.") }
            }
            Section {
                ForEach(routine.spokenNames, id: \.self) { Text($0) }
                    .onDelete { routine.spokenNames.remove(atOffsets: $0) }
                HStack {
                    TextField("chest day", text: $newName).textInputAutocapitalization(.never).onSubmit(addName)
                    Button("Add", action: addName).disabled(trimmedName.isEmpty)
                }
            } header: {
                Text("Also call it")
            } footer: {
                Text("The name above always works. Add anything else you’d say.")
            }
        }
        .warmBackground()
        .navigationTitle(routine.name.isEmpty ? "New routine" : routine.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $picking) { ExercisePicker { add($0) } }
        .onDisappear { routine.modifiedAt = Date(); try? context.save() }
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private func addName() {
        guard !trimmedName.isEmpty else { return }
        if !routine.spokenNames.contains(trimmedName) { routine.spokenNames.append(trimmedName) }
        newName = ""
    }

    private func add(_ exercise: ExerciseDef) {
        let item = RoutineItem(exerciseID: exercise.id, order: (routine.orderedItems.last?.order ?? -1) + 1)
        context.insert(item)
        item.routine = routine
        routine.items = (routine.items ?? []).filter { $0 !== item } + [item]
    }

    private func remove(at offsets: IndexSet) {
        let items = routine.orderedItems
        for i in offsets {
            routine.items?.removeAll { $0 === items[i] }
            context.delete(items[i])
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var items = routine.orderedItems
        items.move(fromOffsets: source, toOffset: destination)
        for (order, item) in items.enumerated() { item.order = order }
    }

    private struct ItemRow: View {
        @Bindable var item: RoutineItem
        var body: some View {
            Stepper(value: $item.targetSets, in: 1...10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ExerciseCatalog.find(id: item.exerciseID)?.shortName ?? item.exerciseID).font(DS.PhoneType.body)
                    Text("\(item.targetSets) \(item.targetSets == 1 ? "set" : "sets")")
                        .font(DS.PhoneType.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Search and tap. Used wherever one exercise has to be chosen.
struct ExercisePicker: View {
    let onPick: (ExerciseDef) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var results: [ExerciseDef] { search.isEmpty ? ExerciseCatalog.all : ExerciseCatalog.search(search) }

    var body: some View {
        NavigationStack {
            List(results) { exercise in
                Button {
                    onPick(exercise)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name).font(DS.PhoneType.body).foregroundStyle(.primary)
                        Text(exercise.primaryMuscles.joined(separator: ", ").capitalized)
                            .font(DS.PhoneType.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .warmBackground()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle("Pick an exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// Common splits, so a first routine is one tap.
struct RoutineTemplate {
    let name: String
    var spokenNames: [String] = []
    let exerciseIDs: [String]

    static let all = [
        RoutineTemplate(name: "Push Day", spokenNames: ["chest day"], exerciseIDs: [
            "barbell-bench-press-medium-grip", "dumbbell-shoulder-press", "butterfly", "side-lateral-raise", "triceps-pushdown"]),
        RoutineTemplate(name: "Pull Day", spokenNames: ["back day"], exerciseIDs: [
            "wide-grip-lat-pulldown", "seated-cable-rows", "face-pull", "barbell-curl", "hammer-curls"]),
        RoutineTemplate(name: "Leg Day", spokenNames: ["legs"], exerciseIDs: [
            "barbell-squat", "romanian-deadlift", "leg-press", "lying-leg-curls", "standing-calf-raises"]),
    ]

    @MainActor
    func insert(into context: ModelContext) -> Routine {
        let routine = Routine(name: name, spokenNames: spokenNames)
        context.insert(routine)
        let items = exerciseIDs.enumerated().map { RoutineItem(exerciseID: $1, order: $0) }
        for item in items {
            context.insert(item)
            item.routine = routine
        }
        routine.items = items
        try? context.save()
        return routine
    }
}

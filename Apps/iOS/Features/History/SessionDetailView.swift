import SwiftUI
import SwiftData
import LiftData
import LiftCore

struct SessionDetailView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var addingSet = false

    private var sortedSets: [LoggedSet] {
        (session.sets ?? []).sorted { $0.order < $1.order }
    }

    private var setsByExercise: [(String, [LoggedSet])] {
        var grouped: [(String, [LoggedSet])] = []
        var seen: [String: Int] = [:]
        for set in sortedSets {
            let name = ExerciseDef.find(id: set.exerciseID)?.name ?? set.exerciseID
            if let idx = seen[name] {
                grouped[idx].1.append(set)
            } else {
                seen[name] = grouped.count
                grouped.append((name, [set]))
            }
        }
        return grouped
    }

    var body: some View {
        List {
            Section("Info") {
                DatePicker("Started", selection: $session.startedAt)
                if session.endedAt != nil {
                    DatePicker("Ended", selection: Binding(
                        get: { session.endedAt ?? session.startedAt },
                        set: { session.endedAt = $0 }
                    ))
                }
                TextField("Notes", text: $session.notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            ForEach(setsByExercise, id: \.0) { exerciseName, sets in
                Section(exerciseName) {
                    ForEach(sets) { set in
                        SetRow(set: set)
                    }
                    .onDelete { offsets in
                        deleteSets(sets, at: offsets)
                    }
                }
            }
        }
        .navigationTitle(session.startedAt.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { addingSet = true } label: {
                    Label("Add Set", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $addingSet) {
            AddSetView(session: session)
        }
    }

    private func deleteSets(_ sets: [LoggedSet], at offsets: IndexSet) {
        for i in offsets { context.delete(sets[i]) }
    }
}

struct SetRow: View {
    @Bindable var set: LoggedSet

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("\(set.weight, specifier: "%.1f") \(set.unit)")
                        .font(.body.monospacedDigit())
                    Text("×")
                        .foregroundStyle(.secondary)
                    Text("\(set.reps)")
                        .font(.body.monospacedDigit())
                    if set.isWarmup {
                        Text("W")
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .background(Color.orange.opacity(0.2), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                Text(set.sourceEnum.rawValue.capitalized)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let confidence = set.repConfidence {
                Text("\(Int(confidence * 100))%")
                    .font(.caption)
                    .foregroundStyle(confidence < 0.6 ? .orange : .secondary)
            }
        }
    }
}

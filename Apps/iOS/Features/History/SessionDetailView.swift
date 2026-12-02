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
            let name = ExerciseCatalog.find(id: set.exerciseID)?.shortName ?? set.exerciseID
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
                Section {
                    ForEach(sets) { set in
                        SetRow(set: set)
                    }
                    .onDelete { offsets in
                        deleteSets(sets, at: offsets)
                    }
                } header: {
                    HStack {
                        Text(exerciseName)
                        Spacer()
                        Text(volumeText(for: sets))
                            .font(DS.PhoneType.caption)
                            .foregroundStyle(.tertiary)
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

    private func volumeText(for sets: [LoggedSet]) -> String {
        let v = sets.filter { !$0.isWarmup }.reduce(0) { $0 + $1.weight * Double($1.reps) }
        guard v > 0 else { return "" }
        return v >= 1000 ? String(format: "%.1fk", v / 1000) : String(format: "%.0f", v)
    }

    private func deleteSets(_ sets: [LoggedSet], at offsets: IndexSet) {
        for i in offsets { context.delete(sets[i]) }
    }
}

struct SetRow: View {
    @Bindable var set: LoggedSet

    private var weightText: String {
        let w = set.weight
        let n = w.rounded() == w ? String(format: "%.0f", w) : String(format: "%.1f", w)
        return "\(n) \(set.unit)"
    }

    /// Eccentric is the number worth surfacing: it's the one lifters rush.
    private var tempoText: String? {
        guard let ecc = set.eccentricAvg, ecc > 0 else { return nil }
        return String(format: "%.1fs ecc", ecc)
    }

    private var sourceIcon: String {
        switch set.sourceEnum {
        case .voice: "mic.fill"
        case .siri: "waveform"
        case .motion: "sensor.fill"
        case .backfill: "square.and.pencil"
        case .tap: "hand.tap.fill"
        }
    }

    var body: some View {
        HStack(spacing: DS.Space.sm) {
            Text(weightText)
                .font(DS.PhoneType.value)
                .monospacedDigit()
            Text("×")
                .font(DS.PhoneType.label)
                .foregroundStyle(.tertiary)
            Text("\(set.reps)")
                .font(DS.PhoneType.value)
                .monospacedDigit()

            if set.isWarmup {
                Text("WARMUP")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(DS.Palette.caution.opacity(0.18), in: Capsule())
                    .foregroundStyle(DS.Palette.caution)
            }

            Spacer()

            if let tempo = tempoText {
                Text(tempo)
                    .font(DS.PhoneType.caption)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }

            Image(systemName: sourceIcon)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .accessibilityLabel(set.sourceEnum.rawValue)
        }
        .padding(.vertical, 2)
    }
}

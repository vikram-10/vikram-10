import SwiftUI
import SwiftData
import LiftCore
import LiftData

/// The library, with the lifts you actually do on top.
struct ExercisesView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var search = ""
    @State private var muscle: String?

    private var mine: [ExerciseDef] {
        var ids: [String] = []
        for set in sessions.prefix(30).flatMap({ $0.sets ?? [] }) where !ids.contains(set.exerciseID) { ids.append(set.exerciseID) }
        return ids.compactMap { ExerciseCatalog.find(id: $0) }
    }

    private static let muscles: [String] = {
        let counts = Dictionary(ExerciseCatalog.all.flatMap(\.primaryMuscles).map { ($0, 1) }, uniquingKeysWith: +)
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }()

    private var filtered: [ExerciseDef] {
        let found = search.isEmpty ? ExerciseCatalog.all : ExerciseCatalog.search(search)
        guard let muscle else { return found }
        return found.filter { $0.primaryMuscles.contains(muscle) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal) {
                        HStack(spacing: DS.Space.sm) {
                            Chip(title: "All", isOn: muscle == nil) { muscle = nil }
                            ForEach(Self.muscles, id: \.self) { m in
                                Chip(title: m.capitalized, isOn: muscle == m) { muscle = muscle == m ? nil : m }
                            }
                        }
                        .padding(.horizontal, DS.Space.lg)
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if search.isEmpty, muscle == nil, !mine.isEmpty {
                    Section("Your lifts") { ForEach(mine) { row($0) } }
                }
                Section(search.isEmpty && muscle == nil ? "Everything" : "\(filtered.count) found") {
                    ForEach(filtered) { row($0) }
                }
            }
            .listSectionSpacing(DS.Space.md)
            .warmBackground()
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Exercises")
        }
    }

    private func row(_ exercise: ExerciseDef) -> some View {
        NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name).font(DS.PhoneType.body.weight(.semibold))
                Text(exercise.primaryMuscles.joined(separator: ", ").capitalized)
                    .font(DS.PhoneType.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }
}

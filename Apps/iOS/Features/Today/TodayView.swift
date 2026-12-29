import SwiftUI
import SwiftData
import LiftCore
import LiftData

struct TodayView: View {
    @Query private var allSessions: [WorkoutSession]
    @Query(sort: \Routine.name) private var routines: [Routine]
    @Environment(\.modelContext) private var context
    @State private var suggestions: [ProgressionSuggestion] = []
    @State private var routineID: String?

    private var todaySession: WorkoutSession? {
        let cal = Calendar.current
        return allSessions
            .filter { cal.isDateInToday($0.startedAt) }
            .sorted { $0.startedAt > $1.startedAt }
            .first
    }

    private var todaySets: [LoggedSet] {
        (todaySession?.sets ?? []).sorted { $0.order < $1.order }
    }

    var body: some View {
        NavigationStack {
            Group {
                if todaySets.isEmpty && suggestions.isEmpty {
                    ContentUnavailableView(
                        "Ready When You Are",
                        systemImage: "figure.strengthtraining.traditional",
                        description: Text("Open Spotter on your Watch and say a lift, like “bench 185”. After your first workout, the weights to lift next show up here.")
                    )
                } else {
                    List {
                        if let session = todaySession, !todaySets.isEmpty { today(session) }
                        if !suggestions.isEmpty { upNext }
                    }
                    .listStyle(.insetGrouped)
                    .animation(DS.Motion.standard, value: todaySets.count)
                }
            }
            .onAppear(perform: refresh)
            .onChange(of: allSessions.count) { refresh() }
            .onChange(of: todaySession?.endedAt) { refresh() }
            .navigationTitle("Today")
        }
    }

    private func refresh() { suggestions = CoachingService.suggestions(in: context) }

    // MARK: - What to lift next

    private var chosenRoutine: Routine? { routines.first { $0.uuid == routineID } }

    /// Routine order when one is picked, otherwise every tracked lift.
    private var planned: [ProgressionSuggestion] {
        guard let chosenRoutine else { return suggestions }
        return chosenRoutine.orderedItems.compactMap { item in suggestions.first { $0.exerciseID == item.exerciseID } }
    }

    private var upNext: some View {
        Section {
            if !routines.isEmpty {
                Picker("Routine", selection: $routineID) {
                    Text("All lifts").tag(String?.none)
                    ForEach(routines) { Text($0.name).tag(String?.some($0.uuid)) }
                }
            }
            if planned.isEmpty {
                Text("Log these lifts once and their next weights appear here.")
                    .font(DS.PhoneType.label)
                    .foregroundStyle(.secondary)
            }
            ForEach(planned, id: \.exerciseID) { s in
                if let exercise = ExerciseCatalog.find(id: s.exerciseID) {
                    NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
                        SuggestionRow(exercise: exercise, suggestion: s)
                    }
                }
            }
        } header: {
            Text("Next weights")
        }
    }

    // MARK: - Today's sets

    @ViewBuilder
    private func today(_ session: WorkoutSession) -> some View {
            Section {
                HStack {
                    MetricView(value: "\(todaySets.count)", label: "sets")
                    Divider().frame(height: 34)
                    MetricView(value: totalVolumeText, label: "volume")
                    Divider().frame(height: 34)
                    MetricView(value: session.endedAt == nil ? "Live" : "Done",
                               label: "status",
                               tint: session.endedAt == nil ? DS.Palette.accent : .secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }

            Section("Sets") {
                ForEach(todaySets) { set in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ExerciseCatalog.find(id: set.exerciseID)?.shortName ?? set.exerciseID)
                                .font(.body.weight(.medium))
                            if set.isWarmup {
                                Text("Warmup")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(formatWeight(set.weight)) \(set.unit) × \(set.reps)")
                            .font(.body.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
    }

    private var totalVolumeText: String {
        let total = todaySets.reduce(0.0) { $0 + $1.weight * Double($1.reps) }
        if total >= 1000 {
            return String(format: "%.1fk", total / 1000)
        }
        return String(format: "%.0f", total)
    }

    private func formatWeight(_ w: Double) -> String {
        w.rounded() == w ? String(format: "%.0f", w) : String(format: "%.1f", w)
    }
}

struct SuggestionRow: View {
    let exercise: ExerciseDef
    let suggestion: ProgressionSuggestion

    private var symbol: String {
        switch suggestion.action {
        case .increaseWeight: "arrow.up.circle.fill"
        case .addReps: "plus.circle.fill"
        case .hold, .firstTime: "equal.circle.fill"
        case .deload: "arrow.down.circle.fill"
        }
    }

    private var tint: Color {
        switch suggestion.action {
        case .increaseWeight, .addReps: DS.Palette.accent
        case .hold, .firstTime: .secondary
        case .deload: DS.Palette.caution
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.md) {
            Image(systemName: symbol).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(exercise.shortName).font(DS.PhoneType.body.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(suggestion.displayLine).font(DS.PhoneType.body.weight(.semibold).monospacedDigit())
                }
                Text(suggestion.rationale)
                    .font(DS.PhoneType.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

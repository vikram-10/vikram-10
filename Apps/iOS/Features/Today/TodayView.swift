import SwiftUI
import SwiftData
import LiftCore
import LiftData

/// Opens on the one question that matters: what do I lift next?
struct TodayView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var allSessions: [WorkoutSession]
    @Query(sort: \Routine.name) private var routines: [Routine]
    @Environment(\.modelContext) private var context
    @State private var suggestions: [ProgressionSuggestion] = []
    @State private var routineID: String?
    @State private var showRoutines = false
    @State private var launch: Launch = .idle

    private enum Launch { case idle, starting, started, failed }

    private var todaySession: WorkoutSession? {
        allSessions.first { Calendar.current.isDateInToday($0.startedAt) && !($0.sets ?? []).isEmpty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.xl) {
                    hero
                    if let todaySession {
                        NavigationLink { SessionDetailView(session: todaySession) } label: { SessionCard(session: todaySession) }
                            .buttonStyle(.plain)
                    }
                    plans
                    nextWeights
                }
                .padding(.horizontal, DS.Space.lg)
                .padding(.bottom, DS.Space.xl)
                .animation(DS.Motion.standard, value: routineID)
                .animation(DS.Motion.standard, value: todaySession?.sets?.count)
            }
            .warmBackground()
            .onAppear(perform: refresh)
            .onChange(of: allSessions.count) { refresh() }
            .onChange(of: todaySession?.endedAt) { refresh() }
            .navigationTitle("Today")
            .sheet(isPresented: $showRoutines, onDismiss: refresh) { RoutinesView() }
        }
    }

    private func refresh() { suggestions = CoachingService.suggestions(in: context) }

    // MARK: - Hero

    private var isLive: Bool { todaySession.map { $0.endedAt == nil } ?? false }

    private var heroTitle: String {
        if isLive { return "You’re lifting" }
        if todaySession != nil { return "Nice work today" }
        return suggestions.isEmpty ? "Let’s get started" : "Ready when you are"
    }

    private var heroMessage: String {
        if isLive { return "Sets show up here as your Watch logs them." }
        if todaySession != nil { return "Rest up. Your next weights are ready below." }
        if suggestions.isEmpty { return "Start on your Watch and say a lift, like “bench 185”." }
        let up = suggestions.filter { $0.action == .increaseWeight }.count
        switch up {
        case 0: return "Same weights, one more rep. That’s how it builds."
        case 1: return "One lift is ready to go up."
        default: return "\(up) lifts are ready to go up."
        }
    }

    private var hero: some View {
        ZStack(alignment: .topTrailing) {
            // Big soft shapes, mostly off the card's edge.
            LivingPebble(color: DS.Fill.sun, breath: 0.1)
                .frame(width: 190, height: 190)
                .offset(x: 56, y: -64)
            LivingPebble(color: DS.Fill.coral, breath: 0.06, offset: 2)
                .frame(width: 110, height: 110)
                .offset(x: 24, y: 96)

            VStack(alignment: .leading, spacing: DS.Space.sm) {
                Text(heroTitle).font(DS.PhoneType.hero)
                Text(heroMessage)
                    .font(DS.PhoneType.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 72)
                if !isLive {
                    Button(action: startOnWatch) {
                        Label(launchTitle, systemImage: "applewatch")
                            .font(DS.PhoneType.body.weight(.semibold))
                            .padding(.horizontal, DS.Space.lg)
                            .frame(minHeight: 48)
                            .foregroundStyle(.white)
                            .background(DS.Fill.ink, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(launch == .starting)
                    .padding(.top, DS.Space.sm)
                }
            }
            .foregroundStyle(DS.Fill.ink)
            .padding(DS.Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DS.Fill.apricot.gradient)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous))
    }

    private var launchTitle: String {
        switch launch {
        case .idle: "Start on Watch"
        case .starting: "Opening…"
        case .started: "Look at your wrist"
        case .failed: "Open Spotter on your Watch"
        }
    }

    private func startOnWatch() {
        launch = .starting
        Task {
            launch = await WatchLauncher.startWorkout() ? .started : .failed
            try? await Task.sleep(for: .seconds(4))
            launch = .idle
        }
    }

    // MARK: - Routines

    private var plans: some View {
        VStack(alignment: .leading, spacing: DS.Space.md) {
            HStack {
                Text("Routines").font(DS.PhoneType.title)
                Spacer()
                if !routines.isEmpty {
                    Button("Edit") { showRoutines = true }.font(DS.PhoneType.label.weight(.semibold))
                }
            }
            if routines.isEmpty {
                Button { showRoutines = true } label: {
                    HStack(spacing: DS.Space.md) {
                        LivingPebble(color: DS.Fill.lilac)
                            .frame(width: 44, height: 44)
                            .overlay(Image(systemName: "plus").font(.headline).foregroundStyle(DS.Fill.ink))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Make a routine").font(DS.PhoneType.body.weight(.semibold))
                            Text("Then tell your Watch “start push day”.")
                                .font(DS.PhoneType.caption).foregroundStyle(.secondary)
                        }
                    }
                    .card()
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: DS.Space.sm) {
                        chip("All lifts", id: nil)
                        ForEach(routines) { chip($0.name, id: $0.uuid) }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    private func chip(_ title: String, id: String?) -> some View {
        Chip(title: title, isOn: routineID == id) { routineID = id }
    }

    // MARK: - What to lift next

    /// Routine order when one is picked, otherwise every tracked lift.
    private var planned: [ProgressionSuggestion] {
        guard let chosen = routines.first(where: { $0.uuid == routineID }) else { return suggestions }
        return chosen.orderedItems.compactMap { item in suggestions.first { $0.exerciseID == item.exerciseID } }
    }

    @ViewBuilder
    private var nextWeights: some View {
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.md) {
                Text("Next weights").font(DS.PhoneType.title)
                if planned.isEmpty {
                    Text("Log these lifts once and their next weights appear here.")
                        .font(DS.PhoneType.body).foregroundStyle(.secondary).card()
                }
                ForEach(planned, id: \.exerciseID) { s in
                    if let exercise = ExerciseCatalog.find(id: s.exerciseID) {
                        NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
                            SuggestionCard(exercise: exercise, suggestion: s)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// A pill that filters.
struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DS.PhoneType.label.weight(.semibold))
                .padding(.horizontal, DS.Space.lg)
                .frame(minHeight: 44)
                .foregroundStyle(isOn ? DS.Surface.background : .primary)
                .background(isOn ? AnyShapeStyle(DS.Palette.strong) : AnyShapeStyle(DS.Surface.card), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One lift's next weight, large enough to read off the phone on a bench.
struct SuggestionCard: View {
    let exercise: ExerciseDef
    let suggestion: ProgressionSuggestion

    private var look: (symbol: String, fill: Color, tint: Color) {
        switch suggestion.action {
        case .increaseWeight: ("arrow.up", DS.Fill.mint, DS.Palette.good)
        case .addReps: ("plus", DS.Fill.lilac, DS.Palette.suggestion)
        case .hold, .firstTime: ("equal", DS.Fill.sun, DS.Palette.caution)
        case .deload: ("arrow.down", DS.Fill.coral, DS.Palette.accent)
        }
    }

    private var reps: String {
        suggestion.repsLow == suggestion.repsHigh ? "\(suggestion.repsLow)" : "\(suggestion.repsLow)–\(suggestion.repsHigh)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.md) {
            Pebble(phase: Double(exercise.id.count))
                .fill(look.fill)
                .frame(width: 48, height: 48)
                .overlay(Image(systemName: look.symbol).font(.headline).foregroundStyle(DS.Fill.ink))
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(exercise.shortName).font(DS.PhoneType.body.weight(.semibold))
                    Spacer()
                    Text(suggestion.headline)
                        .font(DS.PhoneType.caption.weight(.semibold))
                        .foregroundStyle(look.tint)
                }
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
                    if suggestion.weight > 0 {
                        Text(ProgressionEngine.format(suggestion.weight)).font(DS.PhoneType.hero).monospacedDigit()
                        Text("\(suggestion.unit.symbol) × \(reps)").font(DS.PhoneType.value).foregroundStyle(.secondary)
                    } else {
                        Text("\(reps) reps").font(DS.PhoneType.hero)
                    }
                }
                Text(suggestion.rationale)
                    .font(DS.PhoneType.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

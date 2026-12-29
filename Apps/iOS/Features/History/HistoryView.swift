import SwiftUI
import SwiftData
import LiftCore
import LiftData

struct HistoryView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Environment(\.modelContext) private var context
    @State private var addingSession = false

    /// Newest month first.
    private var months: [(start: Date, sessions: [WorkoutSession])] {
        let calendar = Calendar.current
        return Dictionary(grouping: sessions) { calendar.dateInterval(of: .month, for: $0.startedAt)?.start ?? $0.startedAt }
            .map { ($0.key, $0.value) }
            .sorted { $0.0 > $1.0 }
    }

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty {
                    FriendlyEmpty(title: "Nothing here yet",
                                  message: "Your workouts will collect here, one at a time.",
                                  symbol: "calendar")
                } else {
                    List {
                        ForEach(months, id: \.start) { month in
                            Section {
                                ForEach(month.sessions) { session in
                                    NavigationLink { SessionDetailView(session: session) } label: { SessionCard(session: session) }
                                        .navigationLinkIndicatorVisibility(.hidden)
                                }
                                .onDelete { offsets in offsets.map { month.sessions[$0] }.forEach(context.delete) }
                                .listRowInsets(EdgeInsets(top: 5, leading: DS.Space.lg, bottom: 5, trailing: DS.Space.lg))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            } header: {
                                Text(month.start.formatted(.dateTime.month(.wide).year()))
                                    .font(DS.PhoneType.value)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .warmBackground()
                    .animation(DS.Motion.standard, value: sessions.count)
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { addingSession = true } label: { Label("Add workout", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $addingSession) { AddSessionView() }
        }
    }
}

/// A workout at a glance: when, which lifts, how much.
struct SessionCard: View {
    let session: WorkoutSession

    private var working: [LoggedSet] { (session.sets ?? []).filter { !$0.isWarmup }.sorted { $0.order < $1.order } }

    /// Each lift once, with its heaviest set.
    private var lifts: [(name: String, sets: Int, best: String)] {
        var order: [String] = []
        for set in working where !order.contains(set.exerciseID) { order.append(set.exerciseID) }
        return order.compactMap { id in
            let sets = working.filter { $0.exerciseID == id }
            guard let best = sets.max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return nil }
            let load = best.weight > 0 ? "\(ProgressionEngine.format(best.weight)) \(best.unit) × " : ""
            return (ExerciseCatalog.find(id: id)?.shortName ?? id, sets.count, "\(load)\(best.reps)")
        }
    }

    private var day: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(session.startedAt) { return "Today" }
        if calendar.isDateInYesterday(session.startedAt) { return "Yesterday" }
        return session.startedAt.formatted(.dateTime.weekday(.wide).day().month())
    }

    private var summary: String {
        var parts = ["\(working.count) \(working.count == 1 ? "set" : "sets")"]
        if let end = session.endedAt {
            let minutes = Int(end.timeIntervalSince(session.startedAt)) / 60
            if minutes > 0 { parts.append(minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes) min") }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(day).font(DS.PhoneType.value)
                Spacer()
                if session.endedAt == nil {
                    Text("Live")
                        .font(DS.PhoneType.caption.weight(.bold))
                        .foregroundStyle(DS.Fill.ink)
                        .padding(.horizontal, DS.Space.md)
                        .padding(.vertical, DS.Space.xs)
                        .background(DS.Fill.mint, in: Capsule())
                } else {
                    Text(summary).font(DS.PhoneType.caption).foregroundStyle(.secondary)
                }
            }
            if lifts.isEmpty {
                Text("No sets yet").font(DS.PhoneType.label).foregroundStyle(.secondary)
            }
            ForEach(lifts, id: \.name) { lift in
                HStack(alignment: .firstTextBaseline) {
                    Text(lift.name).font(DS.PhoneType.label)
                    Text("\(lift.sets)×").font(DS.PhoneType.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(lift.best).font(DS.PhoneType.label.weight(.semibold)).monospacedDigit()
                }
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct AddSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("When", selection: $date, in: ...Date())
            }
            .warmBackground()
            .navigationTitle("Add workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        // Entered after the fact, so it is already over.
                        let session = WorkoutSession(startedAt: date)
                        session.endedAt = date
                        context.insert(session)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

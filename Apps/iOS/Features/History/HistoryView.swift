import SwiftUI
import SwiftData
import LiftData

struct HistoryView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Environment(\.modelContext) private var context
    @State private var addingSession = false

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView(
                        "No Workouts Yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Your logged sessions will appear here.")
                    )
                } else {
                    List {
                        ForEach(sessions) { session in
                            NavigationLink(destination: SessionDetailView(session: session)) {
                                SessionRow(session: session)
                            }
                        }
                        .onDelete(perform: deleteSessions)
                    }
                    .listStyle(.insetGrouped)
                    .animation(DS.Motion.standard, value: sessions.count)
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { addingSession = true } label: {
                        Label("Add Session", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    if !sessions.isEmpty { EditButton() }
                }
            }
            .sheet(isPresented: $addingSession) {
                AddSessionView()
            }
        }
    }

    private func deleteSessions(at offsets: IndexSet) {
        for i in offsets { context.delete(sessions[i]) }
    }
}

/// A session at a glance: when, how much work, and which lifts.
/// Volume is the honest one-number summary of a session's size.
private struct SessionRow: View {
    let session: WorkoutSession

    private var workingSets: [LoggedSet] {
        (session.sets ?? []).filter { !$0.isWarmup }
    }

    private var volume: Double {
        workingSets.reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    private var exerciseSummary: String {
        var names: [String] = []
        for set in workingSets {
            let name = ExerciseCatalog.find(id: set.exerciseID)?.shortName ?? set.exerciseID
            if !names.contains(name) { names.append(name) }
        }
        guard !names.isEmpty else { return "No sets logged" }
        return names.count <= 2
            ? names.joined(separator: " · ")
            : "\(names[0]) · \(names[1]) +\(names.count - 2)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(DS.PhoneType.body.weight(.semibold))
                Spacer()
                if session.endedAt == nil {
                    Text("LIVE")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(DS.Palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(DS.Palette.accent.opacity(0.15), in: Capsule())
                }
            }

            Text(exerciseSummary)
                .font(DS.PhoneType.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: DS.Space.md) {
                Label("\(workingSets.count)", systemImage: "list.bullet")
                if volume > 0 {
                    Label(volumeText, systemImage: "scalemass")
                }
                if let end = session.endedAt {
                    Label(durationText(end), systemImage: "clock")
                }
            }
            .font(DS.PhoneType.caption)
            .foregroundStyle(.tertiary)
            .labelStyle(.titleAndIcon)
        }
        .padding(.vertical, DS.Space.xs)
    }

    private var volumeText: String {
        volume >= 1000 ? String(format: "%.1fk", volume / 1000) : String(format: "%.0f", volume)
    }

    private func durationText(_ end: Date) -> String {
        let minutes = Int(end.timeIntervalSince(session.startedAt)) / 60
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

private struct AddSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date)
            }
            .navigationTitle("New Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let s = WorkoutSession(startedAt: date)
                        context.insert(s)
                        dismiss()
                    }
                }
            }
        }
    }
}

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

private struct SessionRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.startedAt, style: .date)
                .font(.headline)
            HStack {
                Text("\(session.sets?.count ?? 0) sets")
                    .foregroundStyle(.secondary)
                if let end = session.endedAt {
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text(Duration.seconds(end.timeIntervalSince(session.startedAt)),
                         format: .time(pattern: .hourMinute))
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
        }
        .padding(.vertical, 2)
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

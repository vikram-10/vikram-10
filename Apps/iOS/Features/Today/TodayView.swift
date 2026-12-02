import SwiftUI
import SwiftData
import LiftCore
import LiftData

struct TodayView: View {
    @Query private var allSessions: [WorkoutSession]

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
                if let session = todaySession, !todaySets.isEmpty {
                    activeContent(session: session)
                } else {
                    ContentUnavailableView(
                        "No Workout Today",
                        systemImage: "figure.strengthtraining.traditional",
                        description: Text("Start a workout on your Watch and sets will appear here live.")
                    )
                }
            }
            .navigationTitle("Today")
        }
    }

    private func activeContent(session: WorkoutSession) -> some View {
        List {
            Section {
                HStack {
                    StatBlock(value: "\(todaySets.count)", label: "Sets")
                    Divider()
                    StatBlock(value: totalVolumeText, label: "Volume")
                    Divider()
                    StatBlock(value: session.endedAt == nil ? "Live" : "Done",
                              label: "Status",
                              tint: session.endedAt == nil ? .green : .secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }

            Section("Sets") {
                ForEach(todaySets) { set in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ExerciseCatalog.find(id: set.exerciseID)?.name ?? set.exerciseID)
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

private struct StatBlock: View {
    let value: String
    let label: String
    var tint: Color = .primary

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

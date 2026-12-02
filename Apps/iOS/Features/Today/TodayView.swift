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
        .listStyle(.insetGrouped)
        .animation(DS.Motion.standard, value: todaySets.count)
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

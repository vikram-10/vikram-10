import SwiftUI
import SwiftData
import LiftData
import LiftCore

/// One workout: what you lifted first, the paperwork last.
struct SessionDetailView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var addingSet = false
    @State private var editing: LoggedSet?

    private var sortedSets: [LoggedSet] { (session.sets ?? []).sorted { $0.order < $1.order } }

    private var lifts: [(id: String, sets: [LoggedSet])] {
        var order: [String] = []
        for set in sortedSets where !order.contains(set.exerciseID) { order.append(set.exerciseID) }
        return order.map { id in (id, sortedSets.filter { $0.exerciseID == id }) }
    }

    private var volume: Double {
        sortedSets.filter { !$0.isWarmup }.reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    MetricView(value: "\(sortedSets.filter { !$0.isWarmup }.count)", label: "sets", tint: DS.Fill.ink, labelTint: DS.Fill.ink)
                    MetricView(value: volume >= 1000 ? String(format: "%.1fk", volume / 1000) : String(format: "%.0f", volume),
                               label: "\(sortedSets.first?.unit ?? "lb") moved", tint: DS.Fill.ink, labelTint: DS.Fill.ink)
                    if let end = session.endedAt, end > session.startedAt {
                        MetricView(value: "\(Int(end.timeIntervalSince(session.startedAt)) / 60)", label: "minutes", tint: DS.Fill.ink, labelTint: DS.Fill.ink)
                    }
                }
                .padding(.vertical, DS.Space.sm)
                .listRowBackground(DS.Fill.apricot)
            }

            ForEach(lifts, id: \.id) { lift in
                Section {
                    ForEach(lift.sets) { set in
                        Button { editing = set } label: { SetRow(set: set) }.buttonStyle(.plain)
                    }
                    .onDelete { offsets in offsets.map { lift.sets[$0] }.forEach(context.delete) }
                } header: {
                    Text(ExerciseCatalog.find(id: lift.id)?.shortName ?? lift.id)
                        .font(DS.PhoneType.value).foregroundStyle(.primary).textCase(nil)
                }
            }

            Section {
                DatePicker("Started", selection: $session.startedAt)
                if session.endedAt != nil {
                    DatePicker("Ended", selection: Binding(get: { session.endedAt ?? session.startedAt },
                                                           set: { session.endedAt = $0 }),
                               in: session.startedAt...)
                }
                TextField("How did it feel?", text: $session.notes, axis: .vertical).lineLimit(2...4)
            }
        }
        .font(DS.PhoneType.body)
        .warmBackground()
        .navigationTitle(session.startedAt.formatted(.dateTime.weekday(.wide).day().month()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { addingSet = true } label: { Label("Add set", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $addingSet) { SetEditor(session: session, set: nil) }
        .sheet(item: $editing) { SetEditor(session: session, set: $0) }
    }
}

struct SetRow: View {
    let set: LoggedSet

    /// Reps times the average rep, which is what the Watch timed.
    private var tension: Int? {
        guard let up = set.concentricAvg, let down = set.eccentricAvg, up + down > 0 else { return nil }
        return Int(((up + down) * Double(set.reps)).rounded())
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.sm) {
            Text(set.weight > 0 ? "\(ProgressionEngine.format(set.weight)) \(set.unit) × \(set.reps)" : "\(set.reps) reps")
                .font(DS.PhoneType.value)
                .monospacedDigit()
            if set.isWarmup {
                Text("Warmup")
                    .font(DS.PhoneType.caption.weight(.semibold))
                    .foregroundStyle(DS.Fill.ink)
                    .padding(.horizontal, DS.Space.sm)
                    .padding(.vertical, 2)
                    .background(DS.Fill.sun, in: Capsule())
            }
            Spacer()
            if let tension {
                Label("\(tension)s", systemImage: "timer")
                    .font(DS.PhoneType.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(tension) seconds under tension")
            }
        }
        .padding(.vertical, DS.Space.xs)
        .contentShape(Rectangle())
        .accessibilityHint("Edits this set")
    }
}

import SwiftUI
import WatchKit
import LiftCore

struct ActiveWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showExercisePicker = false
    @State private var showVoiceEntry = false
    @State private var showFinishConfirm = false

    var body: some View {
        Group {
            switch controller.phase {
            case .rest(let endTime, let nextHint):
                RestTimerView(endTime: endTime, nextHint: nextHint)
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .opacity))

            case .ending:
                VStack(spacing: DS.Space.sm) {
                    ProgressView()
                    Text("Saving…")
                        .font(DS.WatchType.label)
                        .foregroundStyle(.secondary)
                }

            case .summary(let duration, let count):
                WorkoutSummaryView(duration: duration, setCount: count)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))

            default:
                liveContent
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.expressive, value: controller.phase)
        .navigationDestination(isPresented: armedBinding) {
            if case .armed(let eid, let ename, _, _) = controller.phase {
                LogSetView(
                    exerciseID: eid,
                    exerciseName: ename,
                    suggestion: controller.connectivity.watchContext.suggestions
                        .first { $0.exerciseID == eid }
                )
            }
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack { ExercisePickerView() }
        }
        .sheet(isPresented: $showVoiceEntry) {
            NavigationStack { VoiceSetEntryView() }
        }
        .confirmationDialog("End workout?", isPresented: $showFinishConfirm) {
            Button("Finish", role: .destructive) {
                Task { await controller.finishWorkout() }
            }
            Button("Keep going", role: .cancel) {}
        }
        .onChange(of: controller.sessionSets.count) { old, new in
            // Confirming a logged set by feel, so you don't have to look.
            if new > old { WKInterfaceDevice.current().play(.success) }
        }
    }

    /// Armed means "an exercise is chosen, collect weight and reps".
    private var armedBinding: Binding<Bool> {
        Binding(
            get: { if case .armed = controller.phase { true } else { false } },
            set: { _ in }
        )
    }

    // MARK: - Live screen

    private var liveContent: some View {
        VStack(spacing: DS.Space.sm) {
            header
            Spacer(minLength: 0)
            lastSetCard
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, DS.Space.xs)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Elapsed time is the hero; set count is a quiet companion.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
            Text(controller.elapsedFormatted)
                .font(DS.WatchType.value)
                .monospacedDigit()
                .foregroundStyle(DS.Palette.accent)
                .contentTransition(.numericText())

            Spacer()

            Text("\(controller.sessionSets.count)")
                .font(DS.WatchType.title)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text("sets")
                .font(DS.WatchType.caption)
                .foregroundStyle(.secondary)
        }
        .animation(DS.Motion.snappy, value: controller.sessionSets.count)
    }

    @ViewBuilder
    private var lastSetCard: some View {
        if let last = controller.lastSet {
            VStack(spacing: 2) {
                Text(last.exerciseName)
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text("\(weightText(last.weight))\(last.unit.symbol) × \(last.reps)")
                    .font(DS.WatchType.hero)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)

                if last.source == .voice {
                    Label("voice", systemImage: "mic.fill")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(DS.Palette.suggestion)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Space.sm)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .transition(.scale(scale: 0.92).combined(with: .opacity))
            .id(last.id)
        } else {
            VStack(spacing: DS.Space.xs) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(DS.Palette.accent)
                    .symbolEffect(.pulse)
                Text("Say your first set")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Voice is the primary action and gets the width; manual entry and
    /// finish are deliberately smaller so they are hard to hit by accident.
    private var actions: some View {
        HStack(spacing: DS.Space.xs) {
            Button {
                showVoiceEntry = true
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.borderedProminent)
            .tint(DS.Palette.accent)
            .handGestureShortcut(.primaryAction)
            .accessibilityLabel("Say a set")

            Button {
                showExercisePicker = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(minWidth: 40, minHeight: 40)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Add set manually")

            Button {
                showFinishConfirm = true
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(minWidth: 40, minHeight: 40)
            }
            .buttonStyle(.bordered)
            .tint(DS.Palette.destructive)
            .accessibilityLabel("Finish workout")
        }
    }

    private func weightText(_ w: Double) -> String {
        w.rounded() == w ? String(format: "%.0f", w) : String(format: "%.1f", w)
    }
}

import SwiftUI
import LiftCore

/// The one screen of a workout. What it shows follows the flow's phase.
struct ActiveWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showVoice = false

    var body: some View {
        content
            .animation(DS.Motion.expressive, value: controller.flow.phase)
            .overlay(alignment: .top) { noticeBanner }
            .sheet(isPresented: $showVoice) {
                NavigationStack { VoiceSetEntryView() }
            }
            .sheet(isPresented: guessBinding) { GuessView() }
    }

    @ViewBuilder
    private var content: some View {
        if let summary = controller.summary {
            WorkoutSummaryView(duration: summary.duration, setCount: summary.setCount)
        } else if controller.isSaving {
            ProgressView("Saving…")
        } else {
            switch controller.flow.phase {
            case .idle, .ready:
                ReadyView(speak: speak)
            case .armed(let set):
                LiveSetView(set: set, speak: speak)
            case .confirming(let pending):
                ConfirmSetView(pending: pending, speak: speak)
            case .resting(let until):
                RestTimerView(endTime: until, speak: speak)
                    .id(until)
            }
        }
    }

    @ViewBuilder
    private var noticeBanner: some View {
        if let notice = controller.notice {
            Text(notice)
                .font(DS.WatchType.label)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DS.Space.md)
                .padding(.vertical, DS.Space.sm)
                .background(.thickMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var guessBinding: Binding<Bool> {
        Binding(get: { controller.guess != nil },
                set: { if !$0 { controller.dismissGuess() } })
    }

    private func speak() { showVoice = true }
}

/// Between sets: what's next, and the ways to say something else.
struct ReadyView: View {
    @Environment(WorkoutController.self) private var controller
    let speak: () -> Void
    @State private var showPicker = false
    @State private var showFinishConfirm = false

    var body: some View {
        VStack(spacing: DS.Space.sm) {
            header
            Spacer(minLength: 0)
            nextCard
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, DS.Space.xs)
        .sheet(isPresented: $showPicker) {
            NavigationStack { ExercisePickerView() }
        }
        .confirmationDialog("End workout?", isPresented: $showFinishConfirm) {
            Button("Finish", role: .destructive) { controller.finishWorkout() }
            Button("Keep going", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.xs) {
            Text(controller.elapsedFormatted)
                .font(DS.WatchType.title)
                .monospacedDigit()
                .foregroundStyle(DS.Palette.accent)
            Spacer()
            Text("\(controller.flow.sets.count)")
                .font(DS.WatchType.title)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(controller.flow.sets.count == 1 ? "set" : "sets")
                .font(DS.WatchType.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var nextCard: some View {
        if let next = controller.flow.next {
            Button { controller.armNext() } label: {
                VStack(spacing: 2) {
                    Text("Set \(controller.flow.workingSets(of: next.exerciseID) + 1) · \(next.exerciseName)")
                        .font(DS.WatchType.label)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(next.load)
                        .font(DS.WatchType.value)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("\(next.repTarget) reps · tap to start")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(DS.Palette.suggestion)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Space.sm)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: DS.Space.xs) {
                Text(controller.flow.sets.isEmpty ? "Say your first lift" : "Say your next lift")
                    .font(DS.WatchType.body)
                Text("“bench 185”")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Voice is the primary action and gets the width. Finish is small so it
    /// is hard to hit by accident.
    private var actions: some View {
        HStack(spacing: DS.Space.xs) {
            MicButton(action: speak)
                .handGestureShortcut(.primaryAction)

            Button { showPicker = true } label: {
                Image(systemName: "list.bullet")
                    .frame(minWidth: 36, minHeight: 40)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Pick an exercise")

            Button { showFinishConfirm = true } label: {
                Image(systemName: "stop.fill")
                    .frame(minWidth: 36, minHeight: 40)
            }
            .buttonStyle(.bordered)
            .tint(DS.Palette.destructive)
            .accessibilityLabel("Finish workout")
        }
    }
}

struct MicButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.borderedProminent)
        .tint(DS.Palette.accent)
        .foregroundStyle(.black)
        .accessibilityLabel("Speak")
    }
}

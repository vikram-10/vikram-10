import SwiftUI
import LiftCore

/// The one screen of a workout. What it shows follows the flow's phase.
struct ActiveWorkoutView: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        @Bindable var controller = controller
        content
            .glow(glow)
            .animation(DS.Motion.expressive, value: controller.flow.phase)
            .overlay(alignment: .top) { noticeBanner }
            .sheet(isPresented: $controller.wantsMic) {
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
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DS.Space.md)
                .padding(.vertical, DS.Space.sm)
                .frame(maxWidth: .infinity)
                .background(DS.Surface.quiet, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    /// Each phase has its own light, so a glance says where you are.
    private var glow: Color {
        switch controller.flow.phase {
        case .armed: controller.tension.hasReachedTarget ? DS.Fill.sun : DS.Fill.apricot
        case .confirming: DS.Fill.mint
        case .resting: DS.Fill.lilac
        case .idle, .ready: DS.Fill.coral
        }
    }

    private var guessBinding: Binding<Bool> {
        Binding(get: { controller.guess != nil },
                set: { if !$0 { controller.dismissGuess() } })
    }

    private func speak() { controller.wantsMic = true }
}

/// Between sets: the next weight, and the mic to say something else.
struct ReadyView: View {
    @Environment(WorkoutController.self) private var controller
    let speak: () -> Void
    @State private var showPicker = false

    var body: some View {
        VStack(spacing: DS.Space.sm) {
            if let next = controller.flow.next { nextLift(next) } else { prompt }

            HStack(spacing: DS.Space.sm) {
                MicButton(action: speak)
                    .handGestureShortcut(.primaryAction)
                SideButton(symbol: "list.bullet", label: "Pick an exercise") { showPicker = true }
            }
        }
        .padding(.horizontal, DS.Space.xs)
        .finishButton()
        .sheet(isPresented: $showPicker) {
            NavigationStack { ExercisePickerView() }
        }
    }

    private func nextLift(_ next: ActiveSet) -> some View {
        Button { controller.armNext() } label: {
            VStack(spacing: 2) {
                Text("\(next.exerciseName) · set \(controller.flow.workingSets(of: next.exerciseID) + 1)")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(next.load)
                    .font(DS.WatchType.hero)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("\(next.repTarget) reps")
                    .font(DS.WatchType.title)
                    .foregroundStyle(DS.Palette.suggestion)
                if let why = controller.flow.guidance[next.exerciseID]?.headline, !why.isEmpty {
                    Text(why)
                        .font(DS.WatchType.label)
                        .foregroundStyle(DS.Palette.good)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(DS.Space.xs)
            .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Starts the set")
    }

    private var prompt: some View {
        VStack(spacing: DS.Space.xs) {
            Text(controller.flow.sets.isEmpty ? "Say your first lift" : "What’s next?")
                .font(DS.WatchType.title)
            Text("“bench 185”")
                .font(DS.WatchType.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Ending the workout: in the same corner between sets and while resting,
/// behind a question so a stray tap can't do it.
private struct FinishButton: ViewModifier {
    @Environment(WorkoutController.self) private var controller
    @State private var asking = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { asking = true } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Finish workout")
                }
            }
            .confirmationDialog("End workout?", isPresented: $asking) {
                Button("Finish") { controller.finishWorkout() }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text("\(controller.elapsedFormatted) · \(controller.flow.sets.count) \(controller.flow.sets.count == 1 ? "set" : "sets")")
            }
    }
}

extension View {
    /// Coloured light falling from the top of the screen.
    func glow(_ color: Color) -> some View {
        containerBackground(LinearGradient(colors: [color.opacity(0.38), .black], startPoint: .top, endPoint: .center), for: .navigation)
    }
    func finishButton() -> some View { modifier(FinishButton()) }
}

/// The app's main action, the same shape everywhere.
struct MicButton: View {
    var label: String?
    let action: () -> Void

    init(_ label: String? = nil, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.sm) {
                Image(systemName: "mic.fill").font(.system(size: 20, weight: .semibold))
                if let label { Text(label).font(DS.WatchType.body.weight(.semibold)) }
            }
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(DS.Fill.apricot)
        .foregroundStyle(DS.Fill.ink)
        .accessibilityLabel(label ?? "Speak")
    }
}

/// A secondary action beside the main one.
struct SideButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 24, height: 28)
        }
        .buttonStyle(.bordered)
        .fixedSize()
        .accessibilityLabel(label)
    }
}

/// The main action when it isn't the mic.
struct MainButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DS.WatchType.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .tint(DS.Fill.apricot)
        .foregroundStyle(DS.Fill.ink)
    }
}

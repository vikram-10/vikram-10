import SwiftUI
import LiftCore

/// During a set. The rep count is the hero; the crown changes the weight.
struct LiveSetView: View {
    @Environment(WorkoutController.self) private var controller
    let set: ActiveSet
    let speak: () -> Void
    @State private var showOptions = false

    var body: some View {
        VStack(spacing: DS.Space.xs) {
            Text(set.isWarmup ? "\(set.exerciseName) · warmup" : set.exerciseName)
                .font(DS.WatchType.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(set.load)
                .font(DS.WatchType.title)
                .monospacedDigit()
                .contentTransition(.numericText())
                .focusable()
                .digitalCrownRotation(weight, from: 0, through: 1500, by: set.unit == .lb ? 2.5 : 1.25,
                                      sensitivity: .low, isHapticFeedbackEnabled: true)
                .accessibilityLabel("Weight \(set.load)")

            Spacer(minLength: 0)

            Text("\(controller.liveRepCount + set.carriedReps)")
                .font(.system(size: 60, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(DS.Palette.accent)
                .animation(DS.Motion.snappy, value: controller.liveRepCount)
                .accessibilityLabel("\(controller.liveRepCount + set.carriedReps) reps")

            Text(controller.activeCue?.text ?? "aim for \(set.repTarget)")
                .font(DS.WatchType.label)
                .foregroundStyle(controller.activeCue == nil ? DS.Palette.suggestion : DS.Palette.caution)

            Spacer(minLength: 0)

            HStack(spacing: DS.Space.xs) {
                Button { controller.endSet() } label: {
                    Text("Done")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Palette.accent)
                .foregroundStyle(.black)
                .handGestureShortcut(.primaryAction)

                Button(action: speak) {
                    Image(systemName: "mic.fill").frame(minWidth: 32, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Speak")

                Button { showOptions = true } label: {
                    Image(systemName: "ellipsis").frame(minWidth: 32, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Set options")
            }
        }
        .padding(.horizontal, DS.Space.xs)
        .sheet(isPresented: $showOptions) { options }
    }

    private var weight: Binding<Double> {
        Binding(get: { set.weight }, set: { controller.setWeight($0) })
    }

    private var options: some View {
        List {
            Toggle("Warmup", isOn: Binding(get: { set.isWarmup }, set: { controller.setWarmup($0) }))
            Picker("Unit", selection: Binding(get: { set.unit }, set: { controller.setUnit($0, weight: set.weight) })) {
                ForEach(Units.allCases, id: \.self) { Text($0.symbol).tag($0) }
            }
            Button("Cancel set", role: .destructive) {
                showOptions = false
                controller.cancelSet()
            }
        }
    }
}

/// The count, for a yes or a fix. Logs itself when the count is trustworthy.
struct ConfirmSetView: View {
    @Environment(WorkoutController.self) private var controller
    let pending: PendingSet
    let speak: () -> Void

    var body: some View {
        VStack(spacing: DS.Space.xs) {
            Text("\(pending.set.exerciseName) · \(pending.set.load)")
                .font(DS.WatchType.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Spacer(minLength: 0)

            HStack(spacing: DS.Space.sm) {
                stepper("minus", "One rep fewer") { controller.setPendingReps(pending.reps - 1) }
                Text("\(pending.reps)")
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .frame(maxWidth: .infinity)
                    .focusable()
                    .digitalCrownRotation(reps, from: 1, through: 100, by: 1,
                                          sensitivity: .low, isHapticFeedbackEnabled: true)
                stepper("plus", "One rep more") { controller.setPendingReps(pending.reps + 1) }
            }

            status

            Spacer(minLength: 0)

            HStack(spacing: DS.Space.xs) {
                Button { controller.confirmPending() } label: {
                    Label("Log", systemImage: "checkmark")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Palette.accent)
                .foregroundStyle(.black)
                .handGestureShortcut(.primaryAction)

                Button(action: speak) {
                    Image(systemName: "mic.fill").frame(minWidth: 32, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Speak a correction")

                Button { controller.resumeSet() } label: {
                    Image(systemName: "arrow.uturn.backward").frame(minWidth: 32, minHeight: 40)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Not finished, keep counting")
            }
        }
        .padding(.horizontal, DS.Space.xs)
    }

    @ViewBuilder
    private var status: some View {
        if let deadline = pending.autoCommitAt {
            HStack(spacing: DS.Space.xs) {
                Text("Logging in")
                Text(timerInterval: Date.now...max(deadline, .now), countsDown: true, showsHours: false)
                    .monospacedDigit()
            }
            .font(DS.WatchType.caption)
            .foregroundStyle(.secondary)
        } else {
            Text("How many reps?")
                .font(DS.WatchType.caption)
                .foregroundStyle(DS.Palette.caution)
        }
    }

    private var reps: Binding<Double> {
        Binding(get: { Double(pending.reps) }, set: { new in
            let rounded = Int(new.rounded())
            if rounded != pending.reps { controller.setPendingReps(rounded) }
        })
    }

    private func stepper(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.bold()).frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .background(.quaternary, in: Circle())
        .accessibilityLabel(label)
    }
}

/// "Is it this one?" for a machine someone described.
struct GuessView: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        if let exercise = controller.guess?.current {
            ScrollView {
                VStack(spacing: DS.Space.sm) {
                    Text("Is it this?")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(.secondary)
                    Text(exercise.name)
                        .font(DS.WatchType.title)
                        .multilineTextAlignment(.center)
                    Text("\(exercise.equipment.capitalized) · \(exercise.muscleSummary)")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button { controller.acceptGuess() } label: {
                        Text("Yes").frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DS.Palette.accent)
                    .foregroundStyle(.black)
                    .handGestureShortcut(.primaryAction)
                    Button { controller.nextGuess() } label: {
                        Text("Next").frame(maxWidth: .infinity, minHeight: 38)
                    }
                    .buttonStyle(.bordered)
                }
                .id(exercise.id)
            }
        } else {
            ProgressView("Thinking…")
        }
    }
}

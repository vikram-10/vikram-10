import SwiftUI
import LiftCore

/// During a set. Reps are the hero; the ring around them is time under
/// tension, full at the moment to let go. The crown changes the weight.
struct LiveSetView: View {
    @Environment(WorkoutController.self) private var controller
    let set: ActiveSet
    let speak: () -> Void
    @State private var showOptions = false

    private var reps: Int { controller.liveRepCount + set.carriedReps }

    var body: some View {
        VStack(spacing: DS.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.sm) {
                Text(set.isWarmup ? "Warmup" : set.exerciseName)
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(set.load)
                    .font(DS.WatchType.title)
                    .monospacedDigit()
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .fixedSize()
                    .layoutPriority(1)
            }
            .focusable()
            .digitalCrownRotation(weight, from: 0, through: 1500, by: set.unit == .lb ? 2.5 : 1.25,
                                  sensitivity: .low, isHapticFeedbackEnabled: true)
            .accessibilityElement(children: .combine)

            // Ticks only once there is something to time.
            TimelineView(.periodic(from: .now, by: controller.tension.startedAt == nil ? 60 : 0.5)) { timeline in
                ring(at: timeline.date)
            }

            HStack(spacing: DS.Space.sm) {
                MainButton(title: "Done") { controller.endSet() }
                    .handGestureShortcut(.primaryAction)
                SideButton(symbol: "mic.fill", label: "Speak", action: speak)
            }
        }
        .padding(.horizontal, DS.Space.xs)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showOptions = true } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("Set options")
            }
        }
        .sheet(isPresented: $showOptions) { options }
    }

    private func ring(at now: Date) -> some View {
        let tension = controller.tension
        let seconds = Int(tension.elapsed(at: now))
        let release = seconds >= Int(tension.target)
        let tint = release ? DS.Fill.sun : DS.Fill.apricot
        let progress = tension.progress(at: now)
        return HStack(spacing: DS.Space.md) {
            ZStack {
                // Swells to fill the ring as the time builds.
                LivingPebble(color: tint, wobble: 0.06)
                    .opacity(0.5)
                    .padding(7)
                    .scaleEffect(0.6 + 0.4 * progress)
                    .animation(.linear(duration: 0.5), value: progress)
                ProgressRing(progress: progress, tint: tint, lineWidth: 6)
                Text("\(reps)")
                    .font(DS.WatchType.hero)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(DS.Motion.snappy, value: reps)
                    .padding(10)
            }
            .aspectRatio(1, contentMode: .fit)

            VStack(alignment: .leading, spacing: 0) {
                if release {
                    Text("Let go").font(DS.WatchType.title).foregroundStyle(tint)
                    Text("\(seconds)s").font(DS.WatchType.label).foregroundStyle(.secondary)
                } else if let cue = controller.activeCue {
                    Text(cue.text).font(DS.WatchType.body).foregroundStyle(DS.Palette.caution)
                } else {
                    Text("\(seconds)s").font(DS.WatchType.title)
                    Text("of \(Int(tension.target))s").font(DS.WatchType.label).foregroundStyle(.secondary)
                    Text("\(set.repTarget) reps").font(DS.WatchType.label).foregroundStyle(DS.Palette.suggestion)
                }
            }
            .monospacedDigit()
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .frame(width: 68, alignment: .leading)
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reps) reps, \(seconds) of \(Int(tension.target)) seconds under tension")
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
                .minimumScaleFactor(0.8)

            HStack(spacing: DS.Space.xs) {
                stepper("minus", "One rep fewer") { controller.setPendingReps(pending.reps - 1) }
                Text("\(pending.reps)")
                    .font(.system(size: 60, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .accessibilityLabel("\(pending.reps) reps")
                .frame(maxWidth: .infinity)
                .focusable()
                .digitalCrownRotation(reps, from: 1, through: 100, by: 1,
                                      sensitivity: .low, isHapticFeedbackEnabled: true)
                stepper("plus", "One rep more") { controller.setPendingReps(pending.reps + 1) }
            }
            .frame(maxHeight: .infinity)

            status

            HStack(spacing: DS.Space.sm) {
                MainButton(title: "Log") { controller.confirmPending() }
                    .handGestureShortcut(.primaryAction)
                SideButton(symbol: "mic.fill", label: "Speak a correction", action: speak)
            }
        }
        .padding(.horizontal, DS.Space.xs)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { controller.resumeSet() } label: { Image(systemName: "arrow.uturn.backward") }
                    .accessibilityLabel("Not finished, keep counting")
            }
        }
    }

    private var status: some View {
        ViewThatFits(in: .horizontal) {
            statusLine(withTension: controller.lastTension >= 1)
            statusLine(withTension: false)
        }
        .font(DS.WatchType.caption)
        .foregroundStyle(.secondary)
    }

    private func statusLine(withTension: Bool) -> some View {
        HStack(spacing: DS.Space.xs) {
            if let deadline = pending.autoCommitAt {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    Text("Logs in \(max(0, Int(deadline.timeIntervalSince(timeline.date).rounded(.up))))s").monospacedDigit()
                }
            } else {
                Text("Check the count").foregroundStyle(DS.Palette.caution)
            }
            if withTension { Text("· \(Int(controller.lastTension))s tension") }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var reps: Binding<Double> {
        Binding(get: { Double(pending.reps) }, set: { new in
            let rounded = Int(new.rounded())
            if rounded != pending.reps { controller.setPendingReps(rounded) }
        })
    }

    private func stepper(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title3.bold()).frame(width: 40, height: 40)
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
                    MainButton(title: "Yes") { controller.acceptGuess() }
                    .handGestureShortcut(.primaryAction)
                    Button { controller.nextGuess() } label: {
                        Text("Not this").frame(maxWidth: .infinity, minHeight: 28)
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

import SwiftUI
import LiftCore

/// Speak a set: "deadlift 225 for 5".
///
/// watchOS has no SFSpeechRecognizer, so we use the system text-input sheet,
/// which offers dictation as its default mode. Focusing the field on appear
/// opens that sheet immediately, making this effectively one tap to talk.
struct VoiceSetEntryView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.dismiss) private var dismiss

    @State private var transcript = ""
    @State private var parsed: SetCommand?
    @State private var showUnparsed = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let cmd = parsed, cmd.isComplete {
                    confirmation(cmd)
                } else if let cmd = parsed {
                    needsMore(cmd)
                } else {
                    prompt
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Say a set")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }

    // MARK: - States

    private var prompt: some View {
        VStack(spacing: 8) {
            Image(systemName: "mic.fill")
                .font(.system(size: 26))
                .foregroundStyle(.green)

            TextField("deadlift 225 for 5", text: $transcript)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(handleSubmit)

            if showUnparsed {
                Text("Didn't catch that. Try \"bench 185 for 8\".")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func confirmation(_ cmd: SetCommand) -> some View {
        VStack(spacing: 8) {
            Text(cmd.exerciseName)
                .font(.headline)
                .multilineTextAlignment(.center)

            Text(summary(cmd))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.green)

            if cmd.isWarmup {
                Text("Warmup")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Button {
                commit(cmd)
            } label: {
                Label("Log", systemImage: "checkmark")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)

            Button("Redo") { reset() }
                .buttonStyle(.bordered)
                .tint(.secondary)
                .font(.caption)
        }
    }

    private func needsMore(_ cmd: SetCommand) -> some View {
        VStack(spacing: 8) {
            Text(cmd.exerciseName.isEmpty ? "Which exercise?" : cmd.exerciseName)
                .font(.headline)

            Text(missingDescription(cmd))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            // Hand off to the manual editor pre-filled with what we did get.
            Button {
                if let id = cmd.exerciseID {
                    controller.armSet(
                        exerciseID: id,
                        exerciseName: cmd.exerciseName,
                        weight: cmd.weight ?? 0,
                        unit: cmd.unit ?? .lb
                    )
                    dismiss()
                }
            } label: {
                Label("Fill in rest", systemImage: "slider.horizontal.3")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(cmd.exerciseID == nil)

            Button("Redo") { reset() }
                .buttonStyle(.bordered)
                .tint(.secondary)
                .font(.caption)
        }
    }

    // MARK: - Actions

    private func handleSubmit() {
        let result = SetCommandParser.parse(transcript, library: ExerciseCatalog.all)
        if result == nil {
            showUnparsed = true
            transcript = ""
            focused = true
        } else {
            showUnparsed = false
            parsed = result
        }
    }

    private func commit(_ cmd: SetCommand) {
        guard let id = cmd.exerciseID, let reps = cmd.reps else { return }
        controller.armSet(
            exerciseID: id,
            exerciseName: cmd.exerciseName,
            weight: cmd.weight ?? 0,
            unit: cmd.unit ?? .lb
        )
        controller.commitSet(reps: reps, isWarmup: cmd.isWarmup, source: .voice)
        dismiss()
    }

    private func reset() {
        parsed = nil
        transcript = ""
        showUnparsed = false
        focused = true
    }

    // MARK: - Text

    private func summary(_ cmd: SetCommand) -> String {
        let w = cmd.weight.map { String(format: "%.0f", $0) } ?? "–"
        let u = (cmd.unit ?? .lb).symbol
        let r = cmd.reps.map(String.init) ?? "–"
        return "\(w)\(u) × \(r)"
    }

    private func missingDescription(_ cmd: SetCommand) -> String {
        var missing: [String] = []
        if cmd.exerciseID == nil { missing.append("exercise") }
        if cmd.weight == nil { missing.append("weight") }
        if cmd.reps == nil { missing.append("reps") }
        return "Missing \(missing.joined(separator: " and "))"
    }
}

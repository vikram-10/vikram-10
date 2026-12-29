import SwiftUI
import LiftCore

/// Say anything the parser knows: a lift, a correction, "same again".
///
/// Listens at once and stops when you do. The phone writes it down, because it
/// knows your lifts' names; out of its reach, the Watch's own dictation opens.
struct VoiceSetEntryView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.dismiss) private var dismiss

    private enum Stage: Equatable { case listening, thinking, missed(String), dictation }

    @State private var stage: Stage = .listening
    @State private var capture = VoiceCapture()
    @State private var attempt = 0

    var body: some View {
        Group {
            switch stage {
            case .listening, .thinking: listening
            case .missed(let text): missed(text)
            case .dictation: DictationView { submit($0) }
            }
        }
        .glow(DS.Fill.coral)
        .animation(DS.Motion.standard, value: stage)
        .task(id: attempt) { await listen() }
    }

    private var listening: some View {
        VStack(spacing: DS.Space.sm) {
            Button { capture.finish() } label: {
                ZStack {
                    LivingPebble(color: DS.Fill.coral, wobble: 0.1)
                        .scaleEffect(stage == .thinking ? 0.7 : 0.72 + 0.28 * capture.level)
                        .animation(.easeOut(duration: 0.12), value: capture.level)
                    Image(systemName: stage == .thinking ? "ellipsis" : "mic.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(DS.Fill.ink)
                        .symbolEffect(.variableColor.iterative, isActive: stage == .thinking)
                }
            }
            .buttonStyle(.plain)
            .frame(maxHeight: .infinity)
            .accessibilityLabel(stage == .thinking ? "Working it out" : "Listening. Tap when done")

            Text(stage == .thinking ? "Got it…" : "Listening").font(DS.WatchType.title)
            Text(controller.speechHint).font(DS.WatchType.label).foregroundStyle(.secondary)
        }
    }

    private func missed(_ text: String) -> some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                Text(text.isEmpty ? "I didn’t hear anything" : "I heard “\(text)”")
                    .font(DS.WatchType.title)
                    .multilineTextAlignment(.center)
                Text("Try “bench 185”, “same again” or “undo”.")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                MicButton("Try again") { stage = .listening; attempt += 1 }
                    .handGestureShortcut(.primaryAction)
                Button("Type it") { stage = .dictation }.buttonStyle(.bordered)
            }
        }
    }

    private func listen() async {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "demo") {
        case "listen": return
        case "missed": stage = .missed("bunch one eighty fire"); return
        default: break
        }
        #endif
        guard controller.connectivity.canAskPhone else { stage = .dictation; return }
        let audio = await capture.record()
        guard !Task.isCancelled else { return }
        guard capture.state != .failed else { stage = .dictation; return }
        guard let audio else { stage = .missed(""); return }
        stage = .thinking
        guard let text = await controller.connectivity.transcribe(audio) else {
            guard !Task.isCancelled else { return }
            stage = .dictation
            return
        }
        submit(text)
    }

    private func submit(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, controller.hear(text) { dismiss() } else { stage = .missed(text) }
    }
}

/// The system's dictation and keyboard. Focusing the field opens it.
private struct DictationView: View {
    let submit: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: DS.Space.sm) {
            TextField("bench 185", text: $text)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { submit(text) }
            Text("Tap to say or type it").font(DS.WatchType.label).foregroundStyle(.secondary)
        }
        .onAppear { focused = true }
    }
}

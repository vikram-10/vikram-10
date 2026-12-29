import SwiftUI
import LiftCore

/// Say anything the parser knows: a lift, a correction, "same again".
///
/// Uses the system dictation sheet; focusing the field on appear opens it.
struct VoiceSetEntryView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.dismiss) private var dismiss

    @State private var transcript = ""
    @State private var missed: String?
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                TextField("bench 185", text: $transcript)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(submit)

                if let missed {
                    Text("Didn’t get “\(missed)”")
                        .font(DS.WatchType.label)
                        .foregroundStyle(DS.Palette.caution)
                        .multilineTextAlignment(.center)
                }
                Text("“bench” · “same again” · “add 5” · “no, 8” · “undo”")
                    .font(DS.WatchType.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .onAppear { focused = true }
    }

    private func submit() {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if controller.hear(text) {
            dismiss()
        } else {
            missed = text
            transcript = ""
        }
    }
}

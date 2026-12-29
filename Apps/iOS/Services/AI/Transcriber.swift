import Foundation
import Speech

/// Writes down what the Watch heard. Everything happens on this phone: if the
/// on-device recogniser isn't there the Watch falls back to its own dictation.
@MainActor
enum Transcriber {

    static var isAllowed: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }

    static func requestPermission() async {
        guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            SFSpeechRecognizer.requestAuthorization { @Sendable _ in done.resume() }
        }
    }

    /// `hints` are the lifts this person does; the recogniser leans towards them.
    static func text(from audio: Data, hints: [String]) async -> String? {
        guard isAllowed, let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { return nil }

        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        guard (try? audio.write(to: file)) != nil else { return nil }
        defer { try? FileManager.default.removeItem(at: file) }

        let request = SFSpeechURLRecognitionRequest(url: file)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.taskHint = .confirmation
        request.contextualStrings = Array(hints.prefix(100))

        let (results, feed) = AsyncStream<String?>.makeStream()
        let task = recognizer.recognitionTask(with: request) { @Sendable result, error in
            if let result, result.isFinal {
                feed.yield(result.bestTranscription.formattedString)
                feed.finish()
            } else if error != nil {
                feed.finish()
            }
        }
        defer { task.cancel() }
        for await text in results { return text }
        return nil
    }
}

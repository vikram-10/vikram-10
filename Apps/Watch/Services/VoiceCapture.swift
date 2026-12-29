import AVFoundation
import Foundation
import LiftCore

/// Records one short phrase and stops by itself when the talking does.
@Observable @MainActor
final class VoiceCapture {
    enum State: Equatable { case idle, listening, finished, failed }

    private(set) var state: State = .idle
    /// 0...1, for drawing.
    private(set) var level = 0.0

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var loop: Task<Void, Never>?
    private let file = FileManager.default.temporaryDirectory.appending(path: "phrase.m4a")

    /// Listens until the phrase is over. Nil when nothing usable was heard.
    func record() async -> Data? {
        guard await AVAudioApplication.requestRecordPermission() else { state = .failed; return nil }
        let audio = AVAudioSession.sharedInstance()
        do {
            // Leaves the lifter's music playing.
            try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers])
            try audio.setActive(true)
            let recorder = try AVAudioRecorder(url: file, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 24_000,
            ])
            recorder.isMeteringEnabled = true
            guard recorder.record() else { state = .failed; return nil }
            self.recorder = recorder
        } catch {
            state = .failed
            return nil
        }
        state = .listening

        var detector = SpeechEndDetector()
        var heard = true
        while state == .listening, !Task.isCancelled, let recorder {
            try? await Task.sleep(for: .milliseconds(60))
            recorder.updateMeters()
            let power = Double(recorder.averagePower(forChannel: 0))
            level = min(1, max(0, (power + 50) / 45))
            let verdict = detector.hear(level: power, at: recorder.currentTime)
            if verdict == .heardNothing { heard = false }
            if verdict == .finished || verdict == .heardNothing { break }
        }
        close()
        guard heard, !Task.isCancelled else { return nil }
        return try? Data(contentsOf: file)
    }

    /// The lifter tapped: that's all they wanted to say.
    func finish() { if state == .listening { state = .finished } }

    private func close() {
        recorder?.stop()
        recorder = nil
        level = 0
        state = .finished
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

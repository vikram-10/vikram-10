import WatchConnectivity
import SwiftData
import Foundation
import LiftCore
import LiftData

/// The phone's side of the link to the Watch.
///
/// Must be configured from `App.init`: iOS wakes the app in the background to
/// deliver a set, and no view exists then.
@MainActor
final class PhoneConnectivityService: NSObject, WCSessionDelegate {
    static let shared = PhoneConnectivityService()
    private var context: ModelContext?
    private var inbox: WorkoutInbox?

    private override init() { super.init() }

    func configure(context: ModelContext) {
        self.context = context
        inbox = WorkoutInbox(context: context)
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func pushWatchContext(_ ctx: ConnectivityMessage.WatchContext) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(ctx) else { return }
        try? WCSession.default.updateApplicationContext([ConnectivityMessage.keyWatchContext: data])
    }

    private func receive(_ payload: [String: Data]) {
        guard let inbox, let context else { return }
        for outcome in inbox.receive(payload) {
            switch outcome {
            case .workoutEnded, .aliasLearned: CoachingService.syncWatch(from: context)
            case .nutrition(let entry): Task { await NutritionService.shared.calculateAndReply(entry) }
            }
        }
    }

    // MARK: - WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        Task { @MainActor in
            if let context = self.context { CoachingService.syncWatch(from: context) }
        }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let payload = message.compactMapValues { $0 as? Data }
        Task { @MainActor in self.receive(payload) }
    }

    /// The Watch wants an answer: a transcript, or a machine's name.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let payload = message.compactMapValues { $0 as? Data }
        let reply = Reply(send: replyHandler)
        Task { @MainActor in reply.send(await self.answer(payload)) }
    }

    /// WatchConnectivity allows the reply from any thread but doesn't say so
    /// in a way the compiler understands.
    private struct Reply: @unchecked Sendable { let send: ([String: Any]) -> Void }

    private func answer(_ payload: [String: Data]) async -> [String: Data] {
        guard let context else { return [:] }
        if let audio = payload[ConnectivityMessage.keyTranscribe] {
            let text = await Transcriber.text(from: audio, hints: CoachingService.speechHints(in: context))
            return text.map { [ConnectivityMessage.keyTranscribe: Data($0.utf8)] } ?? [:]
        }
        if let said = payload[ConnectivityMessage.keyGuess] {
            let mode = CoachingService.preferences(in: context)?.guesserModeEnum ?? .ondevice
            let ids = await MachineGuesser.guess(String(decoding: said, as: UTF8.self), mode: mode)
            return (try? JSONEncoder().encode(ids)).map { [ConnectivityMessage.keyGuess: $0] } ?? [:]
        }
        receive(payload)
        return [:]
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) { RecordingStore.adopt(file.fileURL) }

    /// Sets logged while the phone was out of reach.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        let payload = userInfo.compactMapValues { $0 as? Data }
        Task { @MainActor in self.receive(payload) }
    }
}

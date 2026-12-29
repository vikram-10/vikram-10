import WatchConnectivity
import Foundation

/// The Watch's side of the link to the phone.
///
/// Nothing logged may be lost because the phone was in a locker: a message
/// goes live when the phone can hear it, and otherwise joins the system's
/// queue, which survives the app closing and delivers in order later.
@Observable @MainActor
final class WatchConnectivityService: NSObject, WCSessionDelegate {
    static let shared = WatchConnectivityService()

    /// Suggestions, routines and aliases from the phone. Kept on disk so they
    /// are there the moment the app opens, with or without the phone.
    private(set) var watchContext = ConnectivityMessage.WatchContext()

    private static let contextKey = "lastWatchContext"
    /// Messages sent before the session finished activating.
    @ObservationIgnored private var backlog: [[String: Data]] = []
    @ObservationIgnored private var isActivated = false

    private override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.contextKey),
           let saved = try? JSONDecoder().decode(ConnectivityMessage.WatchContext.self, from: data) {
            watchContext = saved
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: - Sending

    func send<T: WatchMessage>(_ message: T) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        deliver([T.key: data])
    }

    private func deliver(_ payload: [String: Data]) {
        guard isActivated else { backlog.append(payload); return }
        let session = WCSession.default
        // Anything already queued must arrive first, so join the queue.
        guard session.isReachable, session.outstandingUserInfoTransfers.isEmpty else {
            session.transferUserInfo(payload)
            return
        }
        session.sendMessage(payload, replyHandler: nil) { @Sendable _ in
            WCSession.default.transferUserInfo(payload)
        }
    }

    /// Queues a file; the system delivers it whenever it suits the battery.
    func sendFile(_ url: URL) { WCSession.default.transferFile(url, metadata: nil) }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: (any Error)?) {
        if error == nil { try? FileManager.default.removeItem(at: fileTransfer.file.fileURL) }
    }

    // MARK: - Asking

    var canAskPhone: Bool { isActivated && WCSession.default.isReachable }

    /// What was said, or nil when the phone can't tell.
    func transcribe(_ audio: Data) async -> String? {
        await ask(ConnectivityMessage.keyTranscribe, audio, timeout: 6).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Exercise IDs for a described machine, best first.
    func guess(_ text: String) async -> [String] {
        guard let reply = await ask(ConnectivityMessage.keyGuess, Data(text.utf8), timeout: 7) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: reply)) ?? []
    }

    /// WatchConnectivity answers on its own thread, or never.
    private func ask(_ key: String, _ body: Data, timeout: Double) async -> Data? {
        guard canAskPhone else { return nil }
        let (answers, feed) = AsyncStream<Data?>.makeStream()
        WCSession.default.sendMessage([key: body], replyHandler: { @Sendable reply in
            feed.yield(reply[key] as? Data)
            feed.finish()
        }, errorHandler: { @Sendable _ in feed.finish() })
        let limit = Task {
            try? await Task.sleep(for: .seconds(timeout))
            feed.finish()
        }
        defer { limit.cancel() }
        for await answer in answers { return answer }
        return nil
    }

    func remember(alias phrase: String, exerciseID: String) {
        watchContext.aliases[phrase.lowercased()] = exerciseID
        persist()
        send(ConnectivityMessage.AliasLearned(phrase: phrase, exerciseID: exerciseID))
    }

    // MARK: - Receiving

    private func adopt(_ data: Data) {
        guard let context = try? JSONDecoder().decode(ConnectivityMessage.WatchContext.self, from: data),
              context != watchContext else { return }
        watchContext = context
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(try? JSONEncoder().encode(watchContext), forKey: Self.contextKey)
    }

    // MARK: - WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {
        // The last context may have landed while the app was closed.
        let waiting = session.receivedApplicationContext[ConnectivityMessage.keyWatchContext] as? Data
        Task { @MainActor in
            self.isActivated = state == .activated
            if let waiting { self.adopt(waiting) }
            guard self.isActivated else { return }
            let queued = self.backlog
            self.backlog = []
            queued.forEach(self.deliver)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let data = context[ConnectivityMessage.keyWatchContext] as? Data else { return }
        Task { @MainActor in self.adopt(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        // Phone can send macro results back after calculating
        if let data = message[ConnectivityMessage.keyNutritionLogged] as? Data,
           let nutrition = try? JSONDecoder().decode(ConnectivityMessage.NutritionLogged.self, from: data) {
            Task { @MainActor in
                NotificationCenter.default.post(name: .nutritionMacrosReceived, object: nutrition)
            }
        }
    }
}

extension Notification.Name {
    static let nutritionMacrosReceived = Notification.Name("nutritionMacrosReceived")
}

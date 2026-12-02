import WatchConnectivity
import Foundation

@MainActor
final class WatchConnectivityService: NSObject, WCSessionDelegate, Sendable {
    static let shared = WatchConnectivityService()

    @MainActor var watchContext: ConnectivityMessage.WatchContext = ConnectivityMessage.WatchContext()

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func send<T: Encodable>(_ message: T) {
        guard WCSession.default.isReachable,
              let data = try? JSONEncoder().encode(message) else { return }
        let key = messageKey(for: message)
        WCSession.default.sendMessage([key: data], replyHandler: nil, errorHandler: nil)
    }

    private func messageKey<T>(for _: T) -> String {
        switch T.self {
        case is ConnectivityMessage.WorkoutStarted.Type:  return ConnectivityMessage.keyWorkoutStarted
        case is ConnectivityMessage.SetLogged.Type:       return ConnectivityMessage.keySetLogged
        case is ConnectivityMessage.WorkoutEnded.Type:    return ConnectivityMessage.keyWorkoutEnded
        case is ConnectivityMessage.NutritionLogged.Type: return ConnectivityMessage.keyNutritionLogged
        default: return "unknown"
        }
    }

    // MARK: - WCSessionDelegate
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {}

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let data = context[ConnectivityMessage.keyWatchContext] as? Data,
              let ctx = try? JSONDecoder().decode(ConnectivityMessage.WatchContext.self, from: data)
        else { return }
        Task { @MainActor in
            self.watchContext = ctx
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        // Phone can send macro results back after calculating
        if let data = message[ConnectivityMessage.keyNutritionLogged] as? Data,
           let nutrition = try? JSONDecoder().decode(ConnectivityMessage.NutritionLogged.self, from: data) {
            Task { @MainActor in
                // Post notification so NutritionController can update
                NotificationCenter.default.post(name: .nutritionMacrosReceived, object: nutrition)
            }
        }
    }
}

extension Notification.Name {
    static let nutritionMacrosReceived = Notification.Name("nutritionMacrosReceived")
}

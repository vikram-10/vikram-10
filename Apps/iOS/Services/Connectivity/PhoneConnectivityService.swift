import WatchConnectivity
import SwiftData
import Foundation
import LiftCore
import LiftData

@MainActor
final class PhoneConnectivityService: NSObject, WCSessionDelegate {
    static let shared = PhoneConnectivityService()
    private var context: ModelContext?

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func configure(context: ModelContext) {
        self.context = context
    }

    func pushWatchContext(_ ctx: ConnectivityMessage.WatchContext) {
        guard WCSession.default.activationState == .activated else { return }
        guard let data = try? JSONEncoder().encode(ctx) else { return }
        try? WCSession.default.updateApplicationContext([ConnectivityMessage.keyWatchContext: data])
    }

    // MARK: - WCSessionDelegate
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: (any Error)?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let dataDict = message.compactMapValues { $0 as? Data }
        Task { @MainActor in self.handle(dataDict: dataDict) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let dataDict = message.compactMapValues { $0 as? Data }
        Task { @MainActor in self.handle(dataDict: dataDict) }
        replyHandler([:])
    }

    private func handle(dataDict: [String: Data]) {
        guard let context else { return }

        if let data = dataDict[ConnectivityMessage.keyWorkoutStarted],
           let msg = try? JSONDecoder().decode(ConnectivityMessage.WorkoutStarted.self, from: data) {
            let session = WorkoutSession()
            session.uuid = msg.sessionUUID
            session.startedAt = msg.startedAt
            context.insert(session)
        }

        if let data = dataDict[ConnectivityMessage.keySetLogged],
           let msg = try? JSONDecoder().decode(ConnectivityMessage.SetLogged.self, from: data) {
            let descriptor = FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.uuid == msg.sessionUUID }
            )
            if let session = try? context.fetch(descriptor).first {
                let set = LoggedSet(
                    uuid: msg.setUUID,
                    exerciseID: msg.exerciseID,
                    order: msg.order,
                    weight: msg.weight,
                    unit: Units(rawValue: msg.unit) ?? .lb,
                    reps: msg.reps,
                    isWarmup: msg.isWarmup,
                    source: SetSource(rawValue: msg.source) ?? .tap,
                    performedAt: msg.performedAt
                )
                set.concentricAvg = msg.concentricAvg
                set.eccentricAvg = msg.eccentricAvg
                set.repConfidence = msg.repConfidence
                set.session = session
                context.insert(set)
                session.sets = (session.sets ?? []) + [set]
            }
        }

        if let data = dataDict[ConnectivityMessage.keyWorkoutEnded],
           let msg = try? JSONDecoder().decode(ConnectivityMessage.WorkoutEnded.self, from: data) {
            let descriptor = FetchDescriptor<WorkoutSession>(
                predicate: #Predicate { $0.uuid == msg.sessionUUID }
            )
            if let session = try? context.fetch(descriptor).first {
                session.endedAt = msg.endedAt
            }
            // Fire progression suggestions in background
            let uuid = msg.sessionUUID
            let ctx = context
            Task { @MainActor in
                let suggestions = await BedrockProgressionService.shared.generateSuggestions(for: uuid, context: ctx)
                guard !suggestions.isEmpty else { return }
                var watchCtx = ConnectivityMessage.WatchContext()
                watchCtx.suggestions = suggestions
                PhoneConnectivityService.shared.pushWatchContext(watchCtx)
            }
        }

        if let data = dataDict[ConnectivityMessage.keyNutritionLogged],
           let msg = try? JSONDecoder().decode(ConnectivityMessage.NutritionLogged.self, from: data) {
            Task {
                await NutritionService.shared.calculateAndReply(msg)
            }
        }

        try? context.save()
    }
}

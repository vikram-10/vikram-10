import AppIntents
import Foundation
import LiftCore

/// "Hey Siri, log a set in Spotter" → Siri asks what → free text → parser.
///
/// App Shortcut phrases cannot contain free-text parameters, so the phrase
/// stays fixed and the set itself is requested as a follow-up value. That is
/// the only shape Siri supports for arbitrary dictation.
struct LogSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Set"
    static let description = IntentDescription(
        "Log a set by speaking it, for example \"deadlift 225 for 5\".",
        categoryName: "Workout"
    )

    /// Siri prompts for this when it isn't supplied.
    @Parameter(
        title: "Set",
        description: "What you lifted, e.g. \"bench 185 for 8\"",
        requestValueDialog: "What set?"
    )
    var spokenSet: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$spokenSet)")
    }

    /// Open the app so the parse can be confirmed; a mis-heard weight should
    /// never be written silently.
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let command = SetCommandParser.parse(spokenSet, library: ExerciseCatalog.all) else {
            return .result(dialog: "I couldn't read that as a set. Try \"bench 185 for 8\".")
        }

        PendingSetInbox.shared.submit(command)

        guard command.isComplete else {
            var missing: [String] = []
            if command.exerciseID == nil { missing.append("the exercise") }
            if command.weight == nil { missing.append("the weight") }
            if command.reps == nil { missing.append("the reps") }
            return .result(dialog: "I got part of that. I still need \(missing.joined(separator: " and ")).")
        }

        let weight = command.weight.map { String(format: "%.0f", $0) } ?? ""
        let unit = (command.unit ?? .lb).symbol
        let reps = command.reps.map(String.init) ?? ""
        return .result(dialog: "\(command.exerciseName), \(weight) \(unit) for \(reps). Confirm in Spotter.")
    }
}

/// Starts a workout from the Action button or Siri.
struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription(
        "Start a lifting session in Spotter.",
        categoryName: "Workout"
    )
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        PendingSetInbox.shared.requestWorkoutStart()
        return .result(dialog: "Starting your workout.")
    }
}

/// Hand-off point between an intent and the running app.
///
/// Intents can fire while the app is cold, so the parsed command is parked
/// here and drained by the workout UI once it is on screen.
@Observable
@MainActor
final class PendingSetInbox {
    static let shared = PendingSetInbox()
    private init() {}

    private(set) var pendingCommand: SetCommand?
    private(set) var startRequested = false

    func submit(_ command: SetCommand) { pendingCommand = command }
    func requestWorkoutStart() { startRequested = true }

    func consumeCommand() -> SetCommand? {
        defer { pendingCommand = nil }
        return pendingCommand
    }

    func consumeStartRequest() -> Bool {
        defer { startRequested = false }
        return startRequested
    }
}

struct SpotterShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start a workout in \(.applicationName)",
                "Start lifting in \(.applicationName)",
            ],
            shortTitle: "Start Workout",
            systemImageName: "figure.strengthtraining.traditional"
        )
        AppShortcut(
            intent: LogSetIntent(),
            phrases: [
                "Log a set in \(.applicationName)",
                "Log a lift in \(.applicationName)",
            ],
            shortTitle: "Log Set",
            systemImageName: "mic.fill"
        )
    }
}

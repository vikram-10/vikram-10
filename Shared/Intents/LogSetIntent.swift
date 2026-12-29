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

    #if os(watchOS)
    /// The Watch shows what it heard and logs it unless corrected.
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        IntentInbox.shared.post(.speech(spokenSet))
        return .result(dialog: "Got it.")
    }
    #else
    /// The phone has no workout screen, so it saves the set and says so.
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = PersistenceController.shared.container.mainContext
        return .result(dialog: "\(SpokenSetLogger.log(spokenSet, in: context))")
    }
    #endif
}

/// What a workout launched from the Action button is. One style is enough:
/// routines are picked by voice once it's running.
enum LiftingStyle: String, AppEnum {
    case strength
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"
    static let caseDisplayRepresentations: [LiftingStyle: DisplayRepresentation] = [.strength: "Lifting"]
}

#if os(watchOS)
/// Starts a workout from Siri, or from the Action button on Apple Watch Ultra,
/// which offers only intents that adopt the system's `StartWorkoutIntent`.
struct StartLiftingIntent: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription("Start a lifting session in Spotter.", categoryName: "Workout")
    static var suggestedWorkouts: [StartLiftingIntent] { [StartLiftingIntent(style: .strength)] }

    @Parameter(title: "Workout", default: .strength)
    var workoutStyle: LiftingStyle

    init() {}
    init(style: LiftingStyle) { workoutStyle = style }

    var displayRepresentation: DisplayRepresentation { "Lifting" }

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentInbox.shared.post(.startWorkout)
        // Pressing the Action button again mid-workout opens the mic.
        return .result(actionButtonIntent: SpeakIntent())
    }
}
#else
/// On the phone the Watch does the work, so this only wakes it. The system's
/// `StartWorkoutIntent` insists on opening the app that runs it.
struct StartLiftingIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription("Start a lifting session on your Apple Watch.", categoryName: "Workout")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let started = await WatchLauncher.startWorkout()
        return .result(dialog: started ? "Starting on your Watch." : "I couldn't reach your Watch. Open Spotter there to start.")
    }
}
#endif

#if os(watchOS)
/// Opens the mic for the next set.
struct SpeakIntent: AppIntent {
    static let title: LocalizedStringResource = "Speak to Spotter"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentInbox.shared.post(.openMic)
        return .result()
    }
}

/// Hand-off from an intent to the running app. Intents can fire while the app
/// is still launching, so requests wait here until the root view takes them.
@Observable @MainActor
final class IntentInbox {
    static let shared = IntentInbox()
    private init() {}

    enum Request: Equatable { case startWorkout, speech(String), openMic }

    private(set) var requests: [Request] = []
    func post(_ request: Request) { requests.append(request) }
    func takeAll() -> [Request] {
        defer { requests = [] }
        return requests
    }
}
#endif

struct SpotterShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartLiftingIntent(),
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

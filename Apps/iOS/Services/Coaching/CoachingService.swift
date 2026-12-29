import Foundation
import SwiftData
import LiftCore
import LiftData

/// Works out what to lift next and keeps the Watch supplied with it.
///
/// The numbers come from `ProgressionEngine` alone. A model never sets a
/// weight: the brief keeps training history on the device, and the same
/// history has to give the same answer in a gym with no signal.
@MainActor
enum CoachingService {

    /// Enough history for every rule, without loading years of sessions.
    private static let window: TimeInterval = 180 * 86_400
    /// An unfinished session newer than this is still being lifted.
    private static let liveWindow: TimeInterval = 4 * 3600

    static func suggestions(in context: ModelContext, now: Date = Date()) -> [ProgressionSuggestion] {
        let cutoff = now.addingTimeInterval(-window)
        let recent = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.startedAt >= cutoff })
        let sessions = ((try? context.fetch(recent)) ?? [])
            // Half a workout would read as a short one.
            .filter { $0.endedAt != nil || $0.startedAt < now.addingTimeInterval(-liveWindow) }
        return ProgressionEngine.suggestAll(
            history: sessions.map { $0.toSessionRecord() },
            library: ExerciseCatalog.shared,
            configs: configs(in: context),
            unit: preferences(in: context)?.unitsEnum ?? .lb)
    }

    static func watchContext(in context: ModelContext) -> ConnectivityMessage.WatchContext {
        let settings = exerciseSettings(in: context)
        var out = ConnectivityMessage.WatchContext(suggestions: suggestions(in: context).map { s in
            ConnectivityMessage.ExerciseSuggestion(
                exerciseID: s.exerciseID,
                exerciseName: ExerciseCatalog.find(id: s.exerciseID)?.name ?? s.exerciseID,
                weight: s.weight, unit: s.unit.rawValue,
                repsLow: s.repsLow, repsHigh: s.repsHigh, rationale: s.rationale,
                restSeconds: settings[s.exerciseID]?.restSeconds,
                tensionSeconds: settings[s.exerciseID]?.tensionSeconds,
                headline: s.headline)
        })

        let routines = (try? context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.name)]))) ?? []
        out.routines = routines.map(\.plan).filter { !$0.items.isEmpty }

        let aliases = (try? context.fetch(FetchDescriptor<ExerciseAlias>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        out.aliases = Dictionary(aliases.map { ($0.phrase, $0.exerciseID) }, uniquingKeysWith: { _, newest in newest })

        if let prefs = preferences(in: context) {
            out.defaultRestSeconds = prefs.defaultRestSeconds
            out.unit = prefs.unitsEnum
        }
        return out
    }

    /// Cheap enough to call after any change; the system drops repeats.
    static func syncWatch(from context: ModelContext) {
        PhoneConnectivityService.shared.pushWatchContext(watchContext(in: context))
    }

    /// Names worth expecting, this lifter's own first.
    static func speechHints(in context: ModelContext) -> [String] {
        let shared = watchContext(in: context)
        let mine = shared.suggestions.compactMap { ExerciseCatalog.find(id: $0.exerciseID)?.shortName }
        let routines = shared.routines.map { "start \($0.name)" }
        let commands = ["same again", "undo", "skip", "next", "finish workout", "warmup", "add five", "drop ten"]
        let usual = GymVocabulary.commonNames
        var seen: Set<String> = []
        return (Array(shared.aliases.keys.sorted().prefix(20)) + mine + routines + commands + usual)
            .filter { seen.insert($0.lowercased()).inserted }
    }

    // MARK: - Stored settings

    static func preferences(in context: ModelContext) -> UserPrefs? {
        try? context.fetch(FetchDescriptor<UserPrefs>()).first
    }

    /// CloudKit can leave two rows for one lift; the newest edit wins.
    private static func exerciseSettings(in context: ModelContext) -> [String: ExerciseSettings] {
        let all = (try? context.fetch(FetchDescriptor<ExerciseSettings>())) ?? []
        return Dictionary(all.map { ($0.exerciseID, $0) },
                          uniquingKeysWith: { $0.modifiedAt >= $1.modifiedAt ? $0 : $1 })
    }

    private static func configs(in context: ModelContext) -> [String: ProgressionConfig] {
        exerciseSettings(in: context).mapValues(\.progressionConfig)
    }
}

extension ExerciseSettings {
    var progressionConfig: ProgressionConfig {
        ProgressionConfig(repsLow: repRangeLow, repsHigh: repRangeHigh, increment: increment, unit: unitOverrideEnum)
    }
}

extension Routine {
    var orderedItems: [RoutineItem] { (items ?? []).sorted { $0.order < $1.order } }

    var plan: RoutinePlan {
        RoutinePlan(id: uuid, name: name, spokenNames: spokenNames,
                    items: orderedItems.map { .init(exerciseID: $0.exerciseID, targetSets: $0.targetSets) })
    }
}

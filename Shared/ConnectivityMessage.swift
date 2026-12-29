import Foundation
import LiftCore

/// Something one device sends the other, tagged with the key it travels under.
protocol WatchMessage: Codable, Sendable {
    static var key: String { get }
}

public enum ConnectivityMessage {
    // Watch → Phone
    public struct WorkoutStarted: WatchMessage {
        static let key = keyWorkoutStarted
        public let sessionUUID: String
        public let startedAt: Date
        public var routineID: String?
        public init(sessionUUID: String, startedAt: Date, routineID: String? = nil) {
            self.sessionUUID = sessionUUID; self.startedAt = startedAt; self.routineID = routineID
        }
    }
    /// A new set, or a corrected version of one already sent (same setUUID).
    public struct SetLogged: WatchMessage {
        static let key = keySetLogged
        public let sessionUUID: String
        public let setUUID: String
        public let exerciseID: String
        public let order: Int
        public let weight: Double
        public let unit: String
        public let reps: Int
        public let isWarmup: Bool
        public let source: String
        public let performedAt: Date
        /// Tempo measured by the rep detector, when motion data was available.
        public var concentricAvg: Double? = nil
        public var eccentricAvg: Double? = nil
        public var repConfidence: Double? = nil
        public var repTimestamps: [Double]? = nil
        /// Name of the motion recording sent separately, if there is one.
        public var rawDataFile: String? = nil
    }
    public struct SetRemoved: WatchMessage {
        static let key = keySetRemoved
        public let sessionUUID: String
        public let setUUID: String
    }
    public struct WorkoutEnded: WatchMessage {
        static let key = keyWorkoutEnded
        public let sessionUUID: String
        public let endedAt: Date
    }
    /// The lifter confirmed what they mean by a phrase.
    public struct AliasLearned: WatchMessage {
        static let key = keyAliasLearned
        public let phrase: String
        public let exerciseID: String
    }
    public struct NutritionLogged: WatchMessage {
        static let key = keyNutritionLogged
        public let uuid: String
        public let description: String
        public let loggedAt: Date
        // Filled in on the phone, then pushed back
        public let calories: Double?
        public let proteinG: Double?
        public let carbsG: Double?
        public let fatG: Double?
    }

    // Phone → Watch (via updateApplicationContext)
    public struct WatchContext: Codable, Sendable, Equatable {
        public var suggestions: [ExerciseSuggestion]
        public var dailyStepsGoal: Int
        public var dailyNutrition: DailyNutrition
        public var routines: [RoutinePlan] = []
        /// Spoken phrase → exercise ID, learned from confirmed guesses.
        public var aliases: [String: String] = [:]
        public var defaultRestSeconds: Int = 120
        public var unit: Units = .lb

        public init(suggestions: [ExerciseSuggestion] = [], dailyStepsGoal: Int = 8000, dailyNutrition: DailyNutrition = DailyNutrition()) {
            self.suggestions = suggestions; self.dailyStepsGoal = dailyStepsGoal; self.dailyNutrition = dailyNutrition
        }

        /// Fields added after build 3 may be missing: the two apps update
        /// separately, so either side can be the older one.
        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            suggestions = try c.decode([ExerciseSuggestion].self, forKey: .suggestions)
            dailyStepsGoal = try c.decode(Int.self, forKey: .dailyStepsGoal)
            dailyNutrition = try c.decode(DailyNutrition.self, forKey: .dailyNutrition)
            routines = try c.decodeIfPresent([RoutinePlan].self, forKey: .routines) ?? []
            aliases = try c.decodeIfPresent([String: String].self, forKey: .aliases) ?? [:]
            defaultRestSeconds = try c.decodeIfPresent(Int.self, forKey: .defaultRestSeconds) ?? 120
            unit = try c.decodeIfPresent(Units.self, forKey: .unit) ?? .lb
        }
    }
    public struct ExerciseSuggestion: Codable, Sendable, Equatable {
        public let exerciseID: String
        public let exerciseName: String
        public let weight: Double
        public let unit: String
        public let repsLow: Int
        public let repsHigh: Int
        public let rationale: String
        public var restSeconds: Int? = nil
        public var tensionSeconds: Int? = nil
        public var headline: String? = nil

        var guidance: ExerciseGuidance {
            ExerciseGuidance(exerciseID: exerciseID, weight: weight, unit: Units(rawValue: unit) ?? .lb,
                             repsLow: repsLow, repsHigh: repsHigh, rationale: rationale, headline: headline ?? "",
                             restSeconds: restSeconds, tensionSeconds: tensionSeconds)
        }
    }
    public struct DailyNutrition: Codable, Sendable, Equatable {
        public var calories: Double = 0
        public var proteinG: Double = 0
        public var carbsG: Double = 0
        public var fatG: Double = 0
        public var calorieGoal: Double = 2000
        public var proteinGoal: Double = 160
        public init() {}
    }

    // Watch → Phone and back, in one exchange. Audio travels as raw data.
    public static let keyGuess      = "guess"
    public static let keyTranscribe = "transcribe"

    public static let keyWorkoutStarted  = "workoutStarted"
    public static let keySetLogged       = "setLogged"
    public static let keySetRemoved      = "setRemoved"
    public static let keyWorkoutEnded    = "workoutEnded"
    public static let keyAliasLearned    = "aliasLearned"
    public static let keyNutritionLogged = "nutritionLogged"
    public static let keyWatchContext    = "watchContext"
}

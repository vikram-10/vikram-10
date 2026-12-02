import Foundation

public enum ConnectivityMessage {
    // Watch → Phone
    public struct WorkoutStarted: Codable, Sendable {
        public let sessionUUID: String
        public let startedAt: Date
        public init(sessionUUID: String, startedAt: Date) {
            self.sessionUUID = sessionUUID; self.startedAt = startedAt
        }
    }
    public struct SetLogged: Codable, Sendable {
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
    }
    public struct WorkoutEnded: Codable, Sendable {
        public let sessionUUID: String
        public let endedAt: Date
    }
    public struct NutritionLogged: Codable, Sendable {
        public let uuid: String
        public let description: String
        public let loggedAt: Date
        // Filled in by Bedrock on phone, then pushed back
        public let calories: Double?
        public let proteinG: Double?
        public let carbsG: Double?
        public let fatG: Double?
    }

    // Phone → Watch (via updateApplicationContext)
    public struct WatchContext: Codable, Sendable {
        public var suggestions: [ExerciseSuggestion]
        public var dailyStepsGoal: Int
        public var dailyNutrition: DailyNutrition
        public init(suggestions: [ExerciseSuggestion] = [], dailyStepsGoal: Int = 8000, dailyNutrition: DailyNutrition = DailyNutrition()) {
            self.suggestions = suggestions; self.dailyStepsGoal = dailyStepsGoal; self.dailyNutrition = dailyNutrition
        }
    }
    public struct ExerciseSuggestion: Codable, Sendable {
        public let exerciseID: String
        public let exerciseName: String
        public let weight: Double
        public let unit: String
        public let repsLow: Int
        public let repsHigh: Int
        public let rationale: String
    }
    public struct DailyNutrition: Codable, Sendable {
        public var calories: Double = 0
        public var proteinG: Double = 0
        public var carbsG: Double = 0
        public var fatG: Double = 0
        public var calorieGoal: Double = 2000
        public var proteinGoal: Double = 160
        public init() {}
    }

    public static let keyWorkoutStarted  = "workoutStarted"
    public static let keySetLogged       = "setLogged"
    public static let keyWorkoutEnded    = "workoutEnded"
    public static let keyNutritionLogged = "nutritionLogged"
    public static let keyWatchContext    = "watchContext"
}

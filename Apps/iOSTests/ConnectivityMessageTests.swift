import Testing
import Foundation
@testable import Overload

/// The Watch and Phone only agree if these encode/decode symmetrically.
/// Nothing was covering this before — a field rename would have silently
/// broken sync at runtime with no test failure.
@Suite("Connectivity Messages")
struct ConnectivityMessageTests {

    @Test func setLoggedRoundTrips() throws {
        let now = Date()
        let original = ConnectivityMessage.SetLogged(
            sessionUUID: "sess-1",
            setUUID: "set-1",
            exerciseID: "deadlift",
            order: 3,
            weight: 225,
            unit: "lb",
            reps: 5,
            isWarmup: false,
            source: "voice",
            performedAt: now
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ConnectivityMessage.SetLogged.self, from: data)

        #expect(decoded.sessionUUID == "sess-1")
        #expect(decoded.setUUID == "set-1")
        #expect(decoded.exerciseID == "deadlift")
        #expect(decoded.order == 3)
        #expect(decoded.weight == 225)
        #expect(decoded.unit == "lb")
        #expect(decoded.reps == 5)
        #expect(decoded.isWarmup == false)
        #expect(decoded.source == "voice")
        #expect(abs(decoded.performedAt.timeIntervalSince(now)) < 0.001)
    }

    @Test func workoutStartedRoundTrips() throws {
        let now = Date()
        let original = ConnectivityMessage.WorkoutStarted(sessionUUID: "abc", startedAt: now)
        let decoded = try JSONDecoder().decode(
            ConnectivityMessage.WorkoutStarted.self,
            from: try JSONEncoder().encode(original)
        )
        #expect(decoded.sessionUUID == "abc")
        #expect(abs(decoded.startedAt.timeIntervalSince(now)) < 0.001)
    }

    @Test func nutritionRoundTripsWithNilMacros() throws {
        // Watch sends this with macros nil; phone fills them in and sends back.
        let original = ConnectivityMessage.NutritionLogged(
            uuid: "n-1",
            description: "chicken and rice, about 400g",
            loggedAt: Date(),
            calories: nil, proteinG: nil, carbsG: nil, fatG: nil
        )
        let decoded = try JSONDecoder().decode(
            ConnectivityMessage.NutritionLogged.self,
            from: try JSONEncoder().encode(original)
        )
        #expect(decoded.uuid == "n-1")
        #expect(decoded.description == "chicken and rice, about 400g")
        #expect(decoded.calories == nil)
        #expect(decoded.proteinG == nil)
    }

    @Test func nutritionRoundTripsWithMacros() throws {
        let original = ConnectivityMessage.NutritionLogged(
            uuid: "n-2",
            description: "2 eggs",
            loggedAt: Date(),
            calories: 155, proteinG: 13, carbsG: 1.1, fatG: 11
        )
        let decoded = try JSONDecoder().decode(
            ConnectivityMessage.NutritionLogged.self,
            from: try JSONEncoder().encode(original)
        )
        #expect(decoded.calories == 155)
        #expect(decoded.proteinG == 13)
        #expect(decoded.carbsG == 1.1)
        #expect(decoded.fatG == 11)
    }

    @Test func watchContextRoundTripsSuggestions() throws {
        var ctx = ConnectivityMessage.WatchContext()
        ctx.suggestions = [
            ConnectivityMessage.ExerciseSuggestion(
                exerciseID: "squat", exerciseName: "Squat",
                weight: 245, unit: "lb", repsLow: 5, repsHigh: 6,
                rationale: "Hit top of range twice."
            )
        ]
        ctx.dailyStepsGoal = 9000

        let decoded = try JSONDecoder().decode(
            ConnectivityMessage.WatchContext.self,
            from: try JSONEncoder().encode(ctx)
        )
        #expect(decoded.suggestions.count == 1)
        #expect(decoded.suggestions.first?.exerciseID == "squat")
        #expect(decoded.suggestions.first?.weight == 245)
        #expect(decoded.suggestions.first?.repsHigh == 6)
        #expect(decoded.dailyStepsGoal == 9000)
    }

    @Test func messageKeysAreDistinct() {
        let keys = Set([
            ConnectivityMessage.keyWorkoutStarted,
            ConnectivityMessage.keySetLogged,
            ConnectivityMessage.keyWorkoutEnded,
            ConnectivityMessage.keyNutritionLogged,
            ConnectivityMessage.keyWatchContext,
        ])
        #expect(keys.count == 5, "Message keys must be unique or routing breaks")
    }
}

import Testing
import Foundation
@testable import LiftCore

/// The cost of getting this wrong is nagging someone who's doing fine, so
/// most of these tests check that we stay quiet.
@Suite("Step Reminder Policy")
struct StepReminderTests {

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: hour, minute: minute))!
    }

    private func evaluate(steps: Int, goal: Int = 8000, hour: Int, minute: Int = 0,
                          lastNotified: Date? = nil) -> StepReminder? {
        StepReminderPolicy.evaluate(steps: steps, goal: goal, now: at(hour, minute),
                                    lastNotifiedAt: lastNotified, calendar: cal)
    }

    // MARK: - Silence

    @Test func silentWhenGoalAlreadyMet() {
        #expect(evaluate(steps: 8000, hour: 14) == nil)
        #expect(evaluate(steps: 12000, hour: 20) == nil)
    }

    @Test func silentInTheMorning() {
        // Judging someone's day at 9am is unfair and annoying.
        for hour in [6, 8, 10, 11] {
            #expect(evaluate(steps: 200, hour: hour) == nil, "fired at \(hour):00")
        }
    }

    @Test func silentLateAtNight() {
        for hour in [22, 23] {
            #expect(evaluate(steps: 1000, hour: hour) == nil, "fired at \(hour):00")
        }
    }

    @Test func silentWhenOnPace() {
        // 15:00 is halfway through an 8am-21:00 day, so ~4300 steps is on pace.
        #expect(evaluate(steps: 4500, hour: 15) == nil)
    }

    @Test func silentWithNoGoalSet() {
        #expect(evaluate(steps: 100, goal: 0, hour: 15) == nil)
    }

    @Test func silentWhenJustNotified() {
        let justNow = at(14, 30)
        #expect(evaluate(steps: 500, hour: 15, lastNotified: justNow) == nil)
    }

    // MARK: - Firing

    @Test func firesWhenWellBehindAtMidday() {
        let r = evaluate(steps: 400, hour: 13)
        #expect(r != nil)
        #expect(r?.remaining == 7600)
    }

    @Test func firesAgainAfterTheRateLimitWindow() {
        let earlier = at(12, 0)
        let r = evaluate(steps: 500, hour: 15, lastNotified: earlier)
        #expect(r != nil, "3 hours later should be allowed")
    }

    @Test func yesterdaysNotificationDoesNotBlockToday() {
        let yesterday = cal.date(byAdding: .day, value: -1, to: at(20))!
        #expect(evaluate(steps: 500, hour: 13, lastNotified: yesterday) != nil)
    }

    // MARK: - Urgency

    @Test func urgencyEscalatesThroughTheDay() {
        #expect(evaluate(steps: 300, hour: 13)?.urgency == .gentle)
        #expect(evaluate(steps: 300, hour: 17)?.urgency == .nudge)
        #expect(evaluate(steps: 300, hour: 20)?.urgency == .lastCall)
    }

    // MARK: - Message content

    @Test func bodyStatesTheConcreteNumberNeeded() {
        let r = evaluate(steps: 2000, hour: 13)
        #expect(r?.body.contains("6,000") == true, "got: \(r?.body ?? "nil")")
    }

    @Test func bodyEstimatesWalkingTime() {
        // 6000 steps at 100 steps/min = 60 minutes.
        let r = evaluate(steps: 2000, hour: 13)
        #expect(r?.body.contains("60 min") == true, "got: \(r?.body ?? "nil")")
    }

    @Test func titleAndBodyAreAlwaysPopulated() {
        for hour in [13, 16, 20] {
            let r = evaluate(steps: 200, hour: hour)
            #expect(r?.title.isEmpty == false, "empty title at \(hour)")
            #expect(r?.body.isEmpty == false, "empty body at \(hour)")
        }
    }

    @Test func remainingIsNeverNegative() {
        for steps in [0, 100, 5000, 7999] {
            if let r = evaluate(steps: steps, hour: 20) {
                #expect(r.remaining > 0, "steps=\(steps)")
            }
        }
    }

    // MARK: - Pace model

    @Test func expectedStepsIsZeroBeforeTheDayStarts() {
        #expect(StepReminderPolicy.expectedSteps(by: at(6), goal: 8000, calendar: cal) == 0)
    }

    @Test func expectedStepsReachesGoalByDayEnd() {
        let e = StepReminderPolicy.expectedSteps(by: at(21), goal: 8000, calendar: cal)
        #expect(abs(e - 8000) < 1)
    }

    @Test func expectedStepsIsHalfwayAtMidday() {
        // Day runs 08:00-21:00; the midpoint is 14:30.
        let e = StepReminderPolicy.expectedSteps(by: at(14, 30), goal: 8000, calendar: cal)
        #expect(abs(e - 4000) < 50, "got \(e)")
    }

    @Test func expectedStepsIsMonotonic() {
        var previous = -1.0
        for hour in 8...21 {
            let e = StepReminderPolicy.expectedSteps(by: at(hour), goal: 8000, calendar: cal)
            #expect(e >= previous, "pace went backwards at \(hour):00")
            previous = e
        }
    }
}

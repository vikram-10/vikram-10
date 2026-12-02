import Foundation

/// A nudge to go walk, with the concrete number needed to still hit the goal.
public struct StepReminder: Equatable, Sendable {
    public let title: String
    public let body: String
    public let remaining: Int
    public let urgency: Urgency

    public enum Urgency: String, Sendable, Equatable {
        case gentle     // midday, plenty of time left
        case nudge      // afternoon, starting to fall behind
        case lastCall   // evening, close to running out of day
    }

    public init(title: String, body: String, remaining: Int, urgency: Urgency) {
        self.title = title
        self.body = body
        self.remaining = remaining
        self.urgency = urgency
    }
}

/// Decides *whether* to interrupt the user and *what* to say.
///
/// Deliberately pure so the behaviour is testable without HealthKit,
/// notifications, or waiting for a real clock.
public enum StepReminderPolicy {

    /// Typical walking cadence, used to translate steps into "a N minute walk".
    public static let stepsPerMinute = 100.0

    /// The window we consider the user's active day.
    public static let dayStartHour = 8
    public static let dayEndHour = 21

    /// Never nag before this hour — mornings are not a fair judge of a day.
    public static let earliestNotifyHour = 12
    /// After this hour a nudge is just noise; the day is effectively over.
    public static let latestNotifyHour = 21

    /// Minimum gap between two reminders.
    public static let minIntervalBetweenReminders: TimeInterval = 2 * 60 * 60

    /// How far behind the expected pace before we say anything, as a fraction
    /// of the daily goal. Prevents firing at someone who is barely off-track.
    public static let slackFraction = 0.10

    public static func evaluate(
        steps: Int,
        goal: Int,
        now: Date,
        lastNotifiedAt: Date?,
        calendar: Calendar = .current
    ) -> StepReminder? {
        guard goal > 0 else { return nil }
        guard steps < goal else { return nil }          // already done

        let hour = calendar.component(.hour, from: now)
        guard hour >= earliestNotifyHour else { return nil }
        guard hour <= latestNotifyHour else { return nil }

        if let last = lastNotifiedAt {
            // Only rate-limit against reminders sent earlier the same day.
            if calendar.isDate(last, inSameDayAs: now),
               now.timeIntervalSince(last) < minIntervalBetweenReminders {
                return nil
            }
        }

        let expected = expectedSteps(by: now, goal: goal, calendar: calendar)
        let slack = Double(goal) * slackFraction
        guard Double(steps) < expected - slack else { return nil }  // on pace

        let remaining = goal - steps
        let minutes = max(1, Int((Double(remaining) / stepsPerMinute).rounded()))
        let urgency: StepReminder.Urgency = switch hour {
            case ..<15: .gentle
            case ..<19: .nudge
            default: .lastCall
        }

        let title: String
        let body: String
        switch urgency {
        case .gentle:
            title = "Time for a walk"
            body = "\(formatted(remaining)) steps to go — about a \(minutes) min walk gets you to \(formatted(goal))."
        case .nudge:
            title = "You're behind on steps"
            body = "\(formatted(remaining)) to go. A \(minutes) min walk now and you'll still hit \(formatted(goal))."
        case .lastCall:
            title = "Last call for your goal"
            body = "\(formatted(remaining)) steps left. Roughly \(minutes) min of walking to close it out."
        }

        return StepReminder(title: title, body: body, remaining: remaining, urgency: urgency)
    }

    /// Linear pace target across the active day.
    public static func expectedSteps(by now: Date, goal: Int, calendar: Calendar = .current) -> Double {
        let hour = calendar.component(.hour, from: now)
        let minute = calendar.component(.minute, from: now)
        let elapsed = Double(hour) + Double(minute) / 60.0

        let span = Double(dayEndHour - dayStartHour)
        let progressed = min(max(elapsed - Double(dayStartHour), 0), span)
        return Double(goal) * (progressed / span)
    }

    private static func formatted(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
}

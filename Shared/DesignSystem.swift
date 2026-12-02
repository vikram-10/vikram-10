import SwiftUI

/// One source of truth for colour, type, spacing, and motion.
///
/// Principles this encodes:
///  - Restraint. One accent colour carries meaning (progress/success); every
///    other hue is reserved for a specific semantic, never decoration.
///  - Numbers are the content. Values get large rounded monospaced digits;
///    labels stay small and secondary. Never the reverse.
///  - Motion explains state change. Durations are short enough to feel
///    instant; springs are critically damped so nothing wobbles.
enum DS {

    // MARK: - Colour

    enum Palette {
        /// Primary accent. Progress, confirmation, "go".
        static let accent = Color(red: 0.20, green: 0.84, blue: 0.45)
        /// Secondary accent for AI-derived content, so suggestions read as
        /// distinct from data the user entered themselves.
        static let suggestion = Color(red: 0.35, green: 0.78, blue: 0.98)
        /// Nutrition.
        static let nutrition = Color(red: 1.00, green: 0.58, blue: 0.20)
        /// Warnings and near-failure cues.
        static let caution = Color(red: 1.00, green: 0.72, blue: 0.20)
        /// Destructive only.
        static let destructive = Color(red: 0.95, green: 0.33, blue: 0.31)
    }

    // MARK: - Type

    /// watchOS: glanceable at arm's length, mid-set.
    enum WatchType {
        /// The one number that matters on screen.
        static let hero = Font.system(size: 44, weight: .bold, design: .rounded)
        /// Secondary large value (rest countdown, set count).
        static let value = Font.system(size: 30, weight: .bold, design: .rounded)
        static let title = Font.system(size: 20, weight: .semibold, design: .rounded)
        static let body = Font.system(size: 15, weight: .medium)
        static let label = Font.system(size: 12, weight: .medium)
        static let caption = Font.system(size: 11, weight: .regular)
    }

    /// iOS: a clean log, read at desk distance.
    enum PhoneType {
        static let hero = Font.system(size: 34, weight: .bold, design: .rounded)
        static let value = Font.system(size: 22, weight: .semibold, design: .rounded)
        static let body = Font.body
        static let label = Font.subheadline
        static let caption = Font.caption
    }

    // MARK: - Spacing

    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 18
        static let pill: CGFloat = 999
    }

    // MARK: - Motion

    enum Motion {
        /// Taps, toggles, selection. Must feel instantaneous.
        static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
        /// Content appearing or list changes.
        static let standard = Animation.spring(response: 0.38, dampingFraction: 0.82)
        /// Full-screen or phase transitions, where a little travel reads well.
        static let expressive = Animation.spring(response: 0.48, dampingFraction: 0.78)
        /// Continuous values (timers, rings) — no spring overshoot.
        static let linearTick = Animation.linear(duration: 0.25)
    }
}

// MARK: - Shared components

/// A big number with a small label beneath it. The core readout pattern.
struct MetricView: View {
    let value: String
    let label: String
    var tint: Color = .primary
    var valueFont: Font = DS.PhoneType.value

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(valueFont)
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(DS.PhoneType.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Progress ring used for nutrition and goals. Animates its own fill.
struct ProgressRing: View {
    let progress: Double
    var tint: Color = DS.Palette.accent
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(DS.Motion.standard, value: progress)
        }
    }
}

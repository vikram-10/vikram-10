import SwiftUI

/// One source of truth for colour, type, spacing, and motion.
///
/// The feel is a warm, calm coach: cream and plum surfaces, sunrise accents,
/// soft organic shapes that move slowly. Two rules keep that useful in a gym:
///  - Numbers are the content. They stay large, rounded and high-contrast;
///    shapes sit behind them and never compete.
///  - Motion means something. A shape swells with time under tension or breathes
///    during rest. Nothing moves just to move, and Reduce Motion stills it all.
enum DS {

    // MARK: - Colour

    /// Text and icon colours. Each has a light and a dark value that stay
    /// readable on `Surface`. For filled shapes use `Fill`.
    enum Palette {
        /// Primary accent: "go", the main action.
        static let accent = adaptive(light: 0xC2410C, dark: 0xFFA662)
        /// Progress and success.
        static let good = adaptive(light: 0x18745A, dark: 0x7FE0B8)
        /// What Spotter suggests, as distinct from what you did.
        static let suggestion = adaptive(light: 0x5B46C2, dark: 0xC4B8FF)
        /// Nutrition.
        static let nutrition = adaptive(light: 0x18745A, dark: 0x7FE0B8)
        /// Time to let go, slow down, ease off.
        static let caution = adaptive(light: 0x8F5A00, dark: 0xFFD166)
        /// A selected control: plum on light, white on dark.
        static let strong = adaptive(light: 0x2B1B45, dark: 0xFFFFFF)
        /// Destructive only.
        static let destructive = adaptive(light: 0xB3261E, dark: 0xFF8A80)
    }

    /// Bright shapes and buttons. Anything written on one uses `ink`.
    enum Fill {
        static let apricot = Color(hex: 0xFFA662)
        static let coral = Color(hex: 0xFF8370)
        static let sun = Color(hex: 0xFFD166)
        static let mint = Color(hex: 0x8FE3C0)
        static let lilac = Color(hex: 0xC4B8FF)
        static let ink = Color(hex: 0x2B1B45)
    }

    enum Surface {
        static let background = adaptive(light: 0xFFF7EE, dark: 0x171126)
        static let card = adaptive(light: 0xFFFFFF, dark: 0x261C3D)
        static let quiet = adaptive(light: 0xF6E9DB, dark: 0x33274F)
    }

    // MARK: - Type

    /// watchOS: glanceable at arm's length, mid-set.
    enum WatchType {
        /// The one number that matters on screen.
        static let hero = Font.system(size: 48, weight: .bold, design: .rounded)
        /// Secondary large value (the next weight, set count).
        static let value = Font.system(.title, design: .rounded, weight: .bold)
        static let title = Font.system(.title3, design: .rounded, weight: .semibold)
        static let body = Font.system(.body, design: .rounded, weight: .medium)
        static let label = Font.system(.footnote, design: .rounded, weight: .medium)
        static let caption = Font.system(.footnote, design: .rounded)
    }

    /// iOS: read at desk distance. Text styles, so it follows the reader's size.
    enum PhoneType {
        static let hero = Font.system(.largeTitle, design: .rounded, weight: .bold)
        static let title = Font.system(.title2, design: .rounded, weight: .bold)
        static let value = Font.system(.title3, design: .rounded, weight: .semibold)
        static let body = Font.system(.body, design: .rounded)
        static let label = Font.system(.subheadline, design: .rounded)
        static let caption = Font.system(.footnote, design: .rounded)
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
        static let sm: CGFloat = 10
        static let md: CGFloat = 16
        static let lg: CGFloat = 22
        static let xl: CGFloat = 30
    }

    // MARK: - Motion

    enum Motion {
        /// Taps, toggles, selection. Must feel instantaneous.
        static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.86)
        /// Content appearing or list changes.
        static let standard = Animation.spring(response: 0.42, dampingFraction: 0.82)
        /// Full-screen or phase transitions, where a little travel reads well.
        static let expressive = Animation.spring(response: 0.6, dampingFraction: 0.78)
        /// In and out, at the pace of a calm breath.
        static let breath: TimeInterval = 9
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if os(iOS)
        Color(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
        #else
        Color(hex: dark)
        #endif
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Living shapes

/// A soft pebble whose edge drifts with `phase`. The house shape.
struct Pebble: Shape {
    /// Radians. One full turn returns to the same outline.
    var phase: Double
    /// How far the edge strays from a circle, 0...1.
    var wobble: Double = 0.08

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        // Leaves room for the widest point so nothing clips.
        let radius = min(rect.width, rect.height) / 2 / (1 + wobble * 1.5)
        let steps = 72
        let points = (0..<steps).map { step -> CGPoint in
            let a = Double(step) / Double(steps) * 2 * .pi
            let r = radius * (1 + wobble * (sin(2 * a + phase) + 0.5 * sin(3 * a - phase)))
            return CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
        }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// A pebble that drifts, and breathes when given a depth. Holds still under
/// Reduce Motion and on the Always-On display.
struct LivingPebble: View {
    let color: Color
    /// How much it grows and shrinks. 0 only drifts.
    var breath: Double = 0
    var wobble: Double = 0.08
    var offset: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(watchOS)
    @Environment(\.isLuminanceReduced) private var dimmed
    private var isStill: Bool { reduceMotion || dimmed }
    private let frame = 1.0 / 15
    #else
    private var isStill: Bool { reduceMotion }
    private let frame = 1.0 / 30
    #endif

    var body: some View {
        TimelineView(.animation(minimumInterval: frame, paused: isStill)) { timeline in
            let t = isStill ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let turn = t.truncatingRemainder(dividingBy: DS.Motion.breath) / DS.Motion.breath * 2 * .pi
            Pebble(phase: turn + offset, wobble: wobble)
                .fill(color.gradient)
                .scaleEffect(1 - breath / 2 + breath / 2 * sin(turn))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Shared components

/// A big number with a small label beneath it. The core readout pattern.
struct MetricView: View {
    let value: String
    let label: String
    var tint: Color = .primary
    var valueFont: Font = DS.PhoneType.value
    var labelTint: Color = .secondary

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(valueFont)
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(DS.PhoneType.caption)
                .foregroundStyle(labelTint)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Progress ring used for nutrition and tension. Animates its own fill.
struct ProgressRing: View {
    let progress: Double
    var tint: Color = DS.Fill.apricot
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(DS.Motion.standard, value: progress)
        }
    }
}

#if os(iOS)
extension View {
    /// A white rounded card on the warm background.
    func card(_ fill: some ShapeStyle = DS.Surface.card, padding: CGFloat = DS.Space.lg) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
    }

    /// The warm background behind a list, form or scroll view.
    func warmBackground() -> some View {
        scrollContentBackground(.hidden).background(DS.Surface.background.ignoresSafeArea())
    }
}

/// An empty screen that still says something kind.
struct FriendlyEmpty: View {
    let title: String
    let message: String
    let symbol: String
    var color: Color = DS.Fill.lilac

    var body: some View {
        VStack(spacing: DS.Space.lg) {
            ZStack {
                LivingPebble(color: color, breath: 0.08)
                Image(systemName: symbol)
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(DS.Fill.ink)
            }
            .frame(width: 170, height: 170)
            .accessibilityHidden(true)
            Text(title).font(DS.PhoneType.title)
            Text(message)
                .font(DS.PhoneType.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(DS.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.Surface.background.ignoresSafeArea())
    }
}
#endif

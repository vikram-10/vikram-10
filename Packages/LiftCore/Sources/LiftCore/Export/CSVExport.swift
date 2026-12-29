import Foundation

/// Serialises logged work to CSV so a user can take their training history
/// somewhere else (BRIEF.md, Settings → export).
///
/// Pure string building, kept out of the app targets so the quoting and the
/// date format are tested rather than eyeballed in a share sheet.
public enum CSVExport {

    public static let setsHeader = [
        "session_id", "session_started_at", "set_id", "performed_at",
        "exercise_id", "exercise_name", "set_order", "weight", "unit", "reps",
        "is_warmup", "source", "rep_confidence", "concentric_avg_s",
        "eccentric_avg_s", "raw_data_file",
    ]

    /// One row per logged set, newest session first, set order within a session.
    /// `library` is only used to resolve display names; an unknown ID exports
    /// with an empty name rather than being dropped.
    public static func sets(
        _ sessions: [SessionRecord],
        library: ExerciseLibrary? = nil
    ) -> String {
        // One formatter for the whole export: ISO8601DateFormatter is not
        // Sendable, so it is built here rather than held in a static.
        let clock = Self.secondFormatter()
        var rows = [setsHeader.joined(separator: ",")]

        for session in sessions.sorted(by: { $0.startedAt > $1.startedAt }) {
            for set in session.sets.sorted(by: { $0.order < $1.order }) {
                rows.append(row([
                    session.id,
                    clock.string(from: session.startedAt),
                    set.id,
                    clock.string(from: set.performedAt),
                    set.exerciseID,
                    library?.exercise(id: set.exerciseID)?.name ?? "",
                    String(set.order),
                    number(set.weight),
                    set.unit.rawValue,
                    String(set.reps),
                    set.isWarmup ? "true" : "false",
                    set.source.rawValue,
                    set.repConfidence.map(number) ?? "",
                    set.concentricAvg.map(number) ?? "",
                    set.eccentricAvg.map(number) ?? "",
                    set.rawDataFile ?? "",
                ]))
            }
        }

        return rows.joined(separator: "\n") + "\n"
    }

    /// Per-rep timestamps for one set, for anyone wanting to check the rep
    /// detector's work against a video.
    public static func reps(_ set: SetRecord) -> String {
        var rows = ["rep,offset_s"]
        for (index, offset) in set.repTimestamps.enumerated() {
            rows.append("\(index + 1),\(number(offset))")
        }
        return rows.joined(separator: "\n") + "\n"
    }

    public static func suggestedFilename(now: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return "spotter-sets-\(formatter.string(from: now)).csv"
    }

    // MARK: - Field formatting

    static func row(_ fields: [String]) -> String {
        fields.map(escape).joined(separator: ",")
    }

    /// RFC 4180: quote when the value holds a comma, quote, newline or
    /// surrounding space, and double any embedded quote.
    static func escape(_ field: String) -> String {
        let needsQuotes = field.contains(",")
            || field.contains("\"")
            || field.contains("\n")
            || field.contains("\r")
            || field.hasPrefix(" ")
            || field.hasSuffix(" ")
        guard needsQuotes else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Fixed-point, no locale: a comma decimal separator would corrupt the row.
    static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 {
            return String(Int(value))
        }
        return String(format: "%.3f", value)
    }

    static func secondFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }
}

import Foundation

public extension ExerciseDef {

    /// A compact name for dense lists.
    ///
    /// The bundled catalogue uses long canonical names like
    /// "Barbell Bench Press - Medium Grip", which wrap to two lines on a
    /// phone row and are unreadable on a watch. This trims the parts a
    /// lifter already knows from context while keeping anything that
    /// distinguishes one variant from another.
    var shortName: String {
        var s = name

        // Drop a trailing grip/stance qualifier only when it's the default.
        for suffix in [" - Medium Grip", " - Medium Stance", " - Normal Grip"] {
            if s.hasSuffix(suffix) { s.removeLast(suffix.count) }
        }

        // Drop a leading equipment word when the equipment field already
        // carries it, so "Barbell Squat" reads as "Squat" in a barbell list.
        for prefix in ["Barbell ", "Dumbbell ", "Cable ", "Machine ", "Smith Machine "] {
            if s.hasPrefix(prefix), s.count - prefix.count >= 4 {
                s.removeFirst(prefix.count)
                break
            }
        }

        return s
    }

    /// Muscles rendered for a subtitle, e.g. "chest · triceps".
    var muscleSummary: String {
        primaryMuscles.prefix(3).joined(separator: " · ")
    }
}

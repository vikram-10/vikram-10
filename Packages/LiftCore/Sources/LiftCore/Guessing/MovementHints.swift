import Foundation

/// How people describe a machine whose name they don't know, as word patterns.
///
/// Word overlap alone ranks "push the platform away with my legs" near a power
/// clean. These patterns put the machine people mean in front, both for the
/// offline guesser and as candidates for the on-device and cloud models, which
/// can only choose from what they are offered.
enum MovementHints {

    private struct Rule {
        /// Every group must have at least one word present.
        let all: [Set<String>]
        var none: Set<String> = []
        let ids: [String]
    }

    private static let legs: Set<String> = ["leg", "legs", "feet", "foot", "knee", "knees", "thigh", "thighs", "quad", "quads", "hamstring", "hamstrings"]
    private static let push: Set<String> = ["push", "pushing", "press", "pressing", "shove"]
    private static let pull: Set<String> = ["pull", "pulling", "row", "rowing", "tug"]

    /// Most specific first.
    private static let rules: [Rule] = [
        Rule(all: [["calf", "calves", "toes", "heel", "heels", "tiptoes"]],
             ids: ["standing-calf-raises", "seated-calf-raise", "calf-press-on-the-leg-press-machine"]),
        Rule(all: [["face", "forehead"], pull], ids: ["face-pull"]),
        Rule(all: [push, legs.union(["platform", "sled", "plate"])], none: ["down"],
             ids: ["leg-press", "hack-squat", "calf-press-on-the-leg-press-machine"]),
        Rule(all: [["curl", "curling", "bend", "bending"], legs],
             ids: ["lying-leg-curls", "seated-leg-curl", "standing-leg-curl"]),
        Rule(all: [["straighten", "straightening", "extend", "extending", "kick", "kicking", "lift", "raise"], legs],
             none: ["hang", "hanging"], ids: ["leg-extensions", "single-leg-leg-extension"]),
        Rule(all: [["together", "in", "inward", "inwards", "squeeze", "close"], legs], ids: ["thigh-adductor"]),
        Rule(all: [["apart", "out", "outward", "outwards", "open", "spread"], legs], ids: ["thigh-abductor"]),
        Rule(all: [["squeeze", "together", "hug", "hugging"], ["chest", "arm", "arms", "front", "handles", "pads"]],
             ids: ["butterfly", "cable-crossover", "machine-bench-press"]),
        Rule(all: [["apart", "backward", "backwards", "behind", "reverse"], ["arm", "arms", "shoulder", "shoulders", "handles"]],
             ids: ["reverse-machine-flyes", "face-pull", "seated-cable-rows"]),
        Rule(all: [push.union(["straighten"]), ["down", "downward"]],
             ids: ["triceps-pushdown", "triceps-pushdown-rope-attachment", "dip-machine"]),
        Rule(all: [pull, ["down", "above", "overhead", "top"]],
             ids: ["wide-grip-lat-pulldown", "close-grip-front-lat-pulldown", "straight-arm-pulldown"]),
        Rule(all: [pull, ["toward", "towards", "stomach", "belly", "waist", "back", "sit", "seated", "sitting", "chest"]],
             ids: ["seated-cable-rows", "leverage-iso-row", "lying-t-bar-row"]),
        Rule(all: [push, ["up", "overhead", "above", "shoulder", "shoulders"]],
             ids: ["machine-shoulder-military-press", "leverage-shoulder-press", "dumbbell-shoulder-press"]),
        Rule(all: [push, ["forward", "chest", "away", "front", "out"]],
             ids: ["machine-bench-press", "leverage-chest-press", "butterfly"]),
        Rule(all: [["curl", "curling"], ["arm", "arms", "bicep", "biceps", "machine", "pad"]],
             ids: ["machine-bicep-curl", "machine-preacher-curls", "standing-biceps-cable-curl"]),
        Rule(all: [["crunch", "ab", "abs", "stomach"], ["machine", "cable", "rope", "kneel", "kneeling"]],
             ids: ["ab-crunch-machine", "cable-crunch"]),
    ]

    /// Exercise IDs the description points at, best first. Empty when no
    /// pattern applies.
    static func ids(for text: String) -> [String] {
        let words = Set(ExerciseLibrary.normalize(text).split(separator: " ").map(String.init))
        var out: [String] = []
        for rule in rules
        where rule.all.allSatisfy({ !$0.isDisjoint(with: words) }) && rule.none.isDisjoint(with: words) {
            for id in rule.ids where !out.contains(id) { out.append(id) }
        }
        return out
    }
}

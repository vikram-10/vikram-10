import Foundation

/// What lifters call things, mapped onto the bundled catalogue.
///
/// The catalogue uses names like "Barbell Bench Press - Medium Grip" and gives
/// the alias "bench" to 21 different exercises, so matching against it alone
/// sends "leg press" to a calf press. This table pins the everyday phrase to
/// the lift people mean by it. A user's own alias still overrides it.
public enum GymVocabulary {

    /// The everyday name of each lift, for priming a speech recogniser.
    public static let commonNames: [String] = phrases.compactMap { $0.phrases.max { $0.count < $1.count } }

    /// Exercise ID → everyday phrases. IDs absent from the library in use
    /// (tests run against a small seed list) are ignored.
    static let phrases: [(id: String, phrases: [String])] = [
        // Chest
        ("barbell-bench-press-medium-grip", ["bench", "bench press", "flat bench", "flat bench press", "barbell bench", "barbell bench press", "chest press"]),
        ("barbell-incline-bench-press-medium-grip", ["incline", "incline bench", "incline press", "incline bench press", "incline barbell bench", "incline barbell press"]),
        ("decline-barbell-bench-press", ["decline", "decline bench", "decline press", "decline bench press"]),
        ("dumbbell-bench-press", ["dumbbell bench", "dumbbell press", "dumbbell bench press", "flat dumbbell press", "dumbbell chest press"]),
        ("incline-dumbbell-press", ["incline dumbbell", "incline dumbbell press", "incline dumbbell bench", "incline dumbbell bench press", "dumbbell incline press", "dumbbell incline bench"]),
        ("machine-bench-press", ["machine bench", "machine press", "machine chest press", "chest press machine", "hammer strength press"]),
        ("smith-machine-bench-press", ["smith bench", "smith machine bench", "smith bench press"]),
        ("close-grip-barbell-bench-press", ["close grip bench", "close grip bench press", "close grip"]),
        ("dumbbell-flyes", ["dumbbell fly", "chest fly", "fly"]),
        ("butterfly", ["pec deck", "pec fly", "machine fly", "chest fly machine", "pec dec"]),
        ("cable-crossover", ["cable fly", "cable crossover", "cable chest fly", "crossover"]),
        ("dips-chest-version", ["dip", "chest dip", "parallel bar dip"]),
        ("pushups", ["push up", "press up"]),

        // Back
        ("barbell-deadlift", ["deadlift", "conventional deadlift", "barbell deadlift", "dl"]),
        ("sumo-deadlift", ["sumo", "sumo deadlift"]),
        ("trap-bar-deadlift", ["trap bar", "trap bar deadlift", "hex bar", "hex bar deadlift"]),
        ("romanian-deadlift", ["rdl", "romanian", "romanian deadlift", "barbell rdl"]),
        ("stiff-legged-barbell-deadlift", ["stiff leg deadlift", "stiff legged deadlift", "straight leg deadlift"]),
        ("stiff-legged-dumbbell-deadlift", ["dumbbell rdl", "dumbbell romanian deadlift", "dumbbell deadlift"]),
        ("bent-over-barbell-row", ["row", "barbell row", "bent over row", "bent over barbell row", "pendlay row", "pendlay"]),
        ("one-arm-dumbbell-row", ["dumbbell row", "one arm row", "one arm dumbbell row", "single arm row", "single arm dumbbell row"]),
        ("seated-cable-rows", ["cable row", "seated row", "seated cable row", "low row", "machine row"]),
        ("t-bar-row-with-handle", ["t bar", "t bar row", "tbar row"]),
        ("leverage-iso-row", ["hammer strength row", "iso row", "chest supported row"]),
        ("wide-grip-lat-pulldown", ["lat pull down", "pull down", "lat", "wide grip pull down", "cable pull down", "wide grip lat pull down"]),
        ("close-grip-front-lat-pulldown", ["close grip pull down", "close grip lat pull down"]),
        ("straight-arm-pulldown", ["straight arm pull down", "straight arm pushdown"]),
        ("pullups", ["pull up"]),
        ("chin-up", ["chin up", "chin"]),
        ("hyperextensions-back-extensions", ["back extension", "hyperextension", "hyper"]),
        ("barbell-shrug", ["barbell shrug"]),
        ("dumbbell-shrug", ["shrug", "dumbbell shrug"]),

        // Shoulders
        ("standing-military-press", ["ohp", "overhead press", "military press", "press", "barbell overhead press", "standing press", "strict press"]),
        ("dumbbell-shoulder-press", ["shoulder press", "dumbbell shoulder press", "seated shoulder press", "dumbbell overhead press"]),
        ("machine-shoulder-military-press", ["machine shoulder press", "shoulder press machine"]),
        ("arnold-dumbbell-press", ["arnold", "arnold press"]),
        ("side-lateral-raise", ["lateral raise", "side raise", "side lateral", "side lateral raise", "lat raise", "dumbbell lateral raise", "lateral"]),
        ("cable-seated-lateral-raise", ["cable lateral raise", "cable lateral"]),
        ("front-dumbbell-raise", ["front raise", "dumbbell front raise"]),
        ("face-pull", ["face pull"]),
        ("reverse-machine-flyes", ["reverse pec deck", "rear delt machine", "machine rear delt fly"]),
        ("seated-bent-over-rear-delt-raise", ["rear delt raise", "rear delt", "rear delt fly", "reverse fly"]),
        ("upright-barbell-row", ["upright row"]),

        // Arms
        ("barbell-curl", ["curl", "barbell curl", "bar curl"]),
        ("dumbbell-bicep-curl", ["bicep curl", "dumbbell curl", "dumbbell bicep curl"]),
        ("ez-bar-curl", ["ez bar curl", "easy bar curl", "ez curl", "easy curl"]),
        ("hammer-curls", ["hammer curl", "hammer", "dumbbell hammer curl"]),
        ("incline-dumbbell-curl", ["incline curl", "incline dumbbell curl"]),
        ("preacher-curl", ["preacher", "preacher curl"]),
        ("concentration-curls", ["concentration curl"]),
        ("standing-biceps-cable-curl", ["cable curl", "cable bicep curl"]),
        ("machine-bicep-curl", ["machine curl", "machine bicep curl"]),
        ("triceps-pushdown", ["push down", "tricep push down", "cable push down", "press down", "tricep press down"]),
        ("triceps-pushdown-rope-attachment", ["rope push down", "tricep rope push down", "rope tricep push down"]),
        ("ez-bar-skullcrusher", ["skull crusher", "lying tricep extension"]),
        ("triceps-overhead-extension-with-rope", ["overhead tricep extension", "tricep extension", "overhead extension", "rope overhead extension"]),
        ("tricep-dumbbell-kickback", ["kickback", "tricep kickback"]),

        // Legs
        ("barbell-squat", ["squat", "back squat", "barbell squat", "barbell back squat"]),
        ("front-barbell-squat", ["front squat", "barbell front squat"]),
        ("goblet-squat", ["goblet", "goblet squat"]),
        ("smith-machine-squat", ["smith squat", "smith machine squat"]),
        ("hack-squat", ["hack", "hack squat", "hack squat machine"]),
        ("split-squat-with-dumbbells", ["bulgarian", "bulgarian split squat", "split squat", "rear foot elevated split squat"]),
        ("leg-press", ["leg press", "leg press machine", "sled press"]),
        ("leg-extensions", ["leg extension", "quad extension", "leg extension machine"]),
        ("lying-leg-curls", ["leg curl", "hamstring curl", "lying leg curl", "ham curl", "lying hamstring curl"]),
        ("seated-leg-curl", ["seated leg curl", "seated hamstring curl"]),
        ("dumbbell-lunges", ["lunge", "dumbbell lunge", "walking lunge"]),
        ("barbell-lunge", ["barbell lunge"]),
        ("dumbbell-step-ups", ["step up", "dumbbell step up"]),
        ("barbell-hip-thrust", ["hip thrust", "barbell hip thrust", "thrust"]),
        ("barbell-glute-bridge", ["glute bridge"]),
        ("good-morning", ["good morning"]),
        ("standing-calf-raises", ["calf raise", "standing calf raise", "calf", "calves"]),
        ("seated-calf-raise", ["seated calf raise", "seated calf"]),
        ("calf-press-on-the-leg-press-machine", ["calf press", "leg press calf raise"]),
        ("thigh-abductor", ["abductor", "hip abduction", "abduction"]),
        ("thigh-adductor", ["adductor", "hip adduction", "adduction"]),

        // Core and other
        ("cable-crunch", ["cable crunch"]),
        ("crunches", ["crunch"]),
        ("hanging-leg-raise", ["leg raise", "hanging leg raise", "knee raise"]),
        ("ab-roller", ["ab wheel", "ab roller", "ab rollout"]),
        ("sit-up", ["sit up"]),
        ("russian-twist", ["russian twist"]),
        ("farmer-s-walk", ["farmer walk", "farmer carry"]),
        ("power-clean", ["power clean", "clean"]),
    ]
}

/// Finds which exercise an utterance names. Built once per library: the
/// catalogue has a few thousand phrases and the Watch should not rebuild the
/// index every time someone speaks.
public struct PhraseBook: Sendable {

    private struct Entry: Sendable { let id: String; let tier: Int }

    private var index: [String: Entry] = [:]
    private var longest = 1
    private let defs: [String: ExerciseDef]

    public init(library: [ExerciseDef], aliases: [String: String] = [:]) {
        defs = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        // Lower tier wins when two exercises claim the same phrase.
        for (phrase, id) in aliases { add(phrase, id: id, tier: 0) }
        for entry in GymVocabulary.phrases {
            for phrase in entry.phrases { add(phrase, id: entry.id, tier: 1) }
        }
        for def in library {
            add(def.name, id: def.id, tier: 2)
            for alias in def.aliases { add(alias, id: def.id, tier: 3) }
        }
    }

    private mutating func add(_ phrase: String, id: String, tier: Int) {
        guard defs[id] != nil else { return }
        let tokens = Self.tokens(phrase)
        guard !tokens.isEmpty else { return }
        let key = tokens.joined(separator: " ")
        if let existing = index[key] {
            if existing.tier < tier { return }
            // Same tier: the shorter ID is the plainer variant.
            if existing.tier == tier, (existing.id.count, existing.id) <= (id.count, id) { return }
        }
        index[key] = Entry(id: id, tier: tier)
        longest = Swift.max(longest, tokens.count)
    }

    public func exercise(id: String) -> ExerciseDef? { defs[id] }

    /// The longest phrase wins, so "leg press" beats "press" and "romanian
    /// deadlift" beats "deadlift".
    func match(in tokens: [String]) -> (def: ExerciseDef, range: Range<Int>)? {
        guard !tokens.isEmpty else { return nil }
        for length in stride(from: Swift.min(longest, tokens.count), through: 1, by: -1) {
            for start in 0...(tokens.count - length) {
                let range = start..<(start + length)
                if let entry = index[tokens[range].joined(separator: " ")], let def = defs[entry.id] {
                    return (def, range)
                }
            }
        }
        return nil
    }

    /// Last resort for a mis-heard name ("dedlift"). Kept strict: a wrong
    /// exercise pollutes history, while no match just asks the user.
    func closest(to words: [String]) -> ExerciseDef? {
        let query = words.joined(separator: " ")
        guard query.count >= 5 else { return nil }
        var best: (id: String, score: Double)?
        for (phrase, entry) in index where entry.tier <= 2 && abs(phrase.count - query.count) <= 2 {
            let score = ExerciseLibrary.jaroWinkler(query, phrase)
            if score > (best?.score ?? 0.92) { best = (entry.id, score) }
        }
        return best.flatMap { defs[$0.id] }
    }

    // MARK: - Token forms

    /// Dictation varies on plurals, hyphens and compounds ("pullups",
    /// "pull-ups", "pull up"). Both sides go through this, so they agree.
    static func tokens(_ text: String) -> [String] {
        let words = text.lowercased()
            .map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "@" ? $0 : ($0 == "'" || $0 == "’" ? "\u{0}" : " ") }
            .filter { $0 != "\u{0}" }
        var out: [String] = []
        for word in String(words).split(separator: " ").map(String.init) {
            out.append(contentsOf: compounds[singular(word)] ?? [singular(word)])
        }
        // "dead lift" is how dictation often hears it.
        var joined: [String] = []
        for token in out {
            if token == "lift", joined.last == "dead" {
                joined[joined.count - 1] = "deadlift"
            } else {
                joined.append(token)
            }
        }
        return joined
    }

    private static let compounds: [String: [String]] = [
        "pulldown": ["pull", "down"], "pullup": ["pull", "up"], "chinup": ["chin", "up"],
        "pushup": ["push", "up"], "pushdown": ["push", "down"], "pressdown": ["press", "down"],
        "situp": ["sit", "up"], "stepup": ["step", "up"], "benchpress": ["bench", "press"],
        "legpress": ["leg", "press"], "skullcrusher": ["skull", "crusher"],
        "db": ["dumbbell"], "dbs": ["dumbbell"], "bb": ["barbell"], "kb": ["kettlebell"],
        "dumbell": ["dumbbell"], "flye": ["fly"], "flie": ["fly"], "flyes": ["fly"],
    ]

    private static func singular(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
        if word.hasSuffix("sses") { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }
}

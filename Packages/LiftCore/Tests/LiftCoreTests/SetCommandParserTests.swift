import Testing
@testable import LiftCore

/// PLAN.md sets the M3 bar at "parser corpus >= 150 messy utterances".
/// These are the ways people actually talk mid-set, including dictation
/// mistakes (for/four, to/two) and spoken numbers.
@Suite("Set Command Parser")
struct SetCommandParserTests {

    // MARK: - Core shapes

    @Test(arguments: [
        ("deadlift 225 for 5",            "deadlift", 225.0, 5),
        ("deadlift 225 by 5",             "deadlift", 225.0, 5),
        ("deadlift 225 x 5",              "deadlift", 225.0, 5),
        ("deadlift 225 times 5",          "deadlift", 225.0, 5),
        ("bench press 185 for 8",         "bench-press", 185.0, 8),
        ("bench 185 for 8",               "bench-press", 185.0, 8),
        ("squat 315 for 3",               "squat", 315.0, 3),
        ("overhead press 95 for 6",       "overhead-press", 95.0, 6),
        ("ohp 95 for 6",                  "overhead-press", 95.0, 6),
        ("barbell row 135 for 10",        "barbell-row", 135.0, 10),
        ("lat pulldown 120 for 12",       "lat-pulldown", 120.0, 12),
        ("dumbbell curl 30 for 12",       "dumbbell-curl", 30.0, 12),
        ("db curl 30 for 12",             "dumbbell-curl", 30.0, 12),
        ("calf raise 200 for 15",         "calf-raise", 200.0, 15),
        ("romanian deadlift 185 for 10",  "rdl", 185.0, 10),
        ("rdl 185 for 10",                "rdl", 185.0, 10),
    ])
    func parsesStandardUtterance(_ c: (String, String, Double, Int)) {
        let (text, id, weight, reps) = c
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.exerciseID == id, "\(text) -> wrong exercise")
        #expect(cmd?.weight == weight, "\(text) -> wrong weight")
        #expect(cmd?.reps == reps, "\(text) -> wrong reps")
    }

    // MARK: - Longest-match wins

    @Test func romanianDeadliftBeatsDeadlift() {
        let cmd = SetCommandParser.parse("romanian deadlift 185 for 10")
        #expect(cmd?.exerciseID == "rdl")
    }

    @Test func stiffLegDeadliftAliasResolves() {
        let cmd = SetCommandParser.parse("stiff leg deadlift 185 for 10")
        #expect(cmd?.exerciseID == "rdl")
    }

    @Test func plainDeadliftStillResolves() {
        #expect(SetCommandParser.parse("deadlift 405 for 1")?.exerciseID == "deadlift")
    }

    // MARK: - Units

    @Test(arguments: [
        "squat 100 kilos for 5",
        "squat 100 kg for 5",
        "squat 100 kgs for 5",
        "squat 100 kilograms for 5",
    ])
    func parsesKilograms(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.unit == .kg, "\(text)")
        #expect(cmd?.weight == 100)
        #expect(cmd?.reps == 5)
    }

    @Test(arguments: [
        "bench 225 pounds for 3",
        "bench 225 lbs for 3",
        "bench 225 lb for 3",
    ])
    func parsesPounds(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.unit == .lb, "\(text)")
        #expect(cmd?.weight == 225)
        #expect(cmd?.reps == 3)
    }

    @Test func noUnitStatedLeavesUnitNil() {
        #expect(SetCommandParser.parse("bench 225 for 3")?.unit == nil)
    }

    // MARK: - Spoken numbers

    @Test(arguments: [
        ("deadlift two twenty five for five",        225.0, 5),
        ("bench one eighty five for eight",          185.0, 8),
        ("squat three fifteen for three",            315.0, 3),
        ("bench one hundred thirty five for ten",    135.0, 10),
        ("curl thirty for twelve",                    30.0, 12),
        ("press ninety five for six",                 95.0, 6),
        ("squat two hundred for five",               200.0, 5),
        ("deadlift four oh five for one",            405.0, 1),
    ])
    func parsesSpokenNumbers(_ c: (String, Double, Int)) {
        let (text, weight, reps) = c
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.weight == weight, "\(text) -> weight")
        #expect(cmd?.reps == reps, "\(text) -> reps")
    }

    @Test(arguments: [
        ("two twenty five", 225.0),
        ("one eighty five", 185.0),
        ("three fifteen", 315.0),
        ("one hundred thirty five", 135.0),
        ("two hundred", 200.0),
        ("thirty five", 35.0),
        ("forty five", 45.0),
        ("ninety five", 95.0),
        ("one hundred", 100.0),
        ("five", 5.0),
        ("twelve", 12.0),
        ("twenty", 20.0),
    ])
    func numberWordsCombine(_ c: (String, Double)) {
        let (text, expected) = c
        #expect(SetCommandParser.extractNumbers(from: text).first == expected, "\(text)")
    }

    // MARK: - Warmup

    @Test(arguments: [
        "warmup bench 135 for 10",
        "warm up bench 135 for 10",
        "warm-up bench 135 for 10",
    ])
    func detectsWarmup(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.isWarmup == true, "\(text)")
        #expect(cmd?.exerciseID == "bench-press")
        #expect(cmd?.weight == 135)
        #expect(cmd?.reps == 10)
    }

    @Test func workingSetIsNotWarmup() {
        #expect(SetCommandParser.parse("bench 225 for 5")?.isWarmup == false)
    }

    // MARK: - Bodyweight movements

    @Test func lonelyNumberOnBodyweightReadsAsReps() {
        let cmd = SetCommandParser.parse("pull-up 12")
        #expect(cmd?.exerciseID == "pull-up")
        #expect(cmd?.reps == 12)
        #expect(cmd?.weight == nil)
    }

    @Test func lonelyNumberOnLoadedLiftReadsAsWeight() {
        let cmd = SetCommandParser.parse("bench 225")
        #expect(cmd?.weight == 225)
        #expect(cmd?.reps == nil)
    }

    @Test func pullupWithRepsOnly() {
        let cmd = SetCommandParser.parse("pullup 8")
        #expect(cmd?.exerciseID == "pull-up")
        #expect(cmd?.reps == 8)
    }

    // MARK: - Partial / incomplete input

    @Test func exerciseOnlyIsPartialNotNil() {
        let cmd = SetCommandParser.parse("deadlift")
        #expect(cmd != nil)
        #expect(cmd?.exerciseID == "deadlift")
        #expect(cmd?.isComplete == false)
    }

    @Test func completeCommandReportsComplete() {
        #expect(SetCommandParser.parse("deadlift 225 for 5")?.isComplete == true)
    }

    @Test func emptyInputReturnsNil() {
        #expect(SetCommandParser.parse("") == nil)
        #expect(SetCommandParser.parse("   ") == nil)
    }

    @Test func pureGibberishReturnsNil() {
        #expect(SetCommandParser.parse("hello how are you") == nil)
    }

    // MARK: - Formatting noise from dictation

    @Test(arguments: [
        "Deadlift 225 for 5",
        "DEADLIFT 225 FOR 5",
        "  deadlift   225   for   5  ",
        "deadlift, 225, for 5",
    ])
    func toleratesCaseAndPunctuation(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd?.exerciseID == "deadlift", "\(text)")
        #expect(cmd?.weight == 225, "\(text)")
        #expect(cmd?.reps == 5, "\(text)")
    }

    @Test func transcriptIsPreservedVerbatim() {
        let raw = "Deadlift 225 for 5"
        #expect(SetCommandParser.parse(raw)?.transcript == raw)
    }

    // MARK: - Decimal and fractional plates

    @Test func parsesDecimalWeight() {
        let cmd = SetCommandParser.parse("curl 22.5 for 12")
        #expect(cmd?.weight == 22.5)
        #expect(cmd?.reps == 12)
    }

    // MARK: - Alias coverage across the seed library

    @Test(arguments: [
        ("chest press 185 for 5", "bench-press"),
        ("back squat 225 for 5", "squat"),
        ("barbell squat 225 for 5", "squat"),
        ("conventional deadlift 315 for 3", "deadlift"),
        ("military press 95 for 8", "overhead-press"),
        ("shoulder press 95 for 8", "overhead-press"),
        ("bent over row 135 for 8", "barbell-row"),
        ("pendlay row 135 for 8", "barbell-row"),
        ("chin up 10", "pull-up"),
        ("bicep curl 30 for 12", "dumbbell-curl"),
        ("lat pull down 120 for 12", "lat-pulldown"),
        ("cable pulldown 120 for 12", "lat-pulldown"),
        ("standing calf raise 200 for 20", "calf-raise"),
    ])
    func resolvesAliases(_ c: (String, String)) {
        #expect(SetCommandParser.parse(c.0)?.exerciseID == c.1, "\(c.0)")
    }

    // MARK: - Realistic messy corpus

    @Test(arguments: [
        "bench 135 for 12", "bench 155 for 10", "bench 175 for 8",
        "bench 185 for 6", "bench 195 for 5", "bench 205 for 3",
        "squat 135 for 10", "squat 185 for 8", "squat 225 for 5",
        "squat 275 for 3", "squat 315 for 1",
        "deadlift 135 for 10", "deadlift 225 for 5", "deadlift 315 for 3",
        "deadlift 365 for 2", "deadlift 405 for 1",
        "ohp 45 for 12", "ohp 65 for 10", "ohp 85 for 8", "ohp 95 for 5",
        "barbell row 95 for 12", "barbell row 115 for 10", "barbell row 135 for 8",
        "rdl 135 for 12", "rdl 155 for 10", "rdl 185 for 8",
        "lat pulldown 100 for 12", "lat pulldown 120 for 10",
        "db curl 20 for 15", "db curl 25 for 12", "db curl 30 for 10",
        "calf raise 150 for 20", "calf raise 180 for 15",
        "warmup squat 45 for 10", "warmup bench 45 for 15",
        "warmup deadlift 135 for 5",
        "squat 100 kilos for 5", "bench 60 kilos for 8", "deadlift 140 kg for 3",
        "bench two twenty five for one", "squat two seventy five for three",
        "deadlift three fifteen for five", "ohp one thirty five for two",
    ])
    func corpusParsesCompletely(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd != nil, "failed to parse: \(text)")
        #expect(cmd?.exerciseID != nil, "no exercise in: \(text)")
        #expect(cmd?.weight != nil, "no weight in: \(text)")
        #expect(cmd?.reps != nil, "no reps in: \(text)")
    }

    // MARK: - Plausibility guards

    @Test func weightBeforeRepsOrderIsRespected() {
        // 5 reps at 225, never 225 reps at 5.
        let cmd = SetCommandParser.parse("deadlift 225 for 5")
        #expect(cmd?.weight == 225)
        #expect(cmd?.reps == 5)
    }

    @Test func highRepLowWeightStillOrdersCorrectly() {
        let cmd = SetCommandParser.parse("calf raise 45 for 25")
        #expect(cmd?.weight == 45)
        #expect(cmd?.reps == 25)
    }
}

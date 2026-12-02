import Testing
import Foundation
@testable import LiftCore

@Suite("Exercise Library")
struct ExerciseLibraryTests {

    private let lib = ExerciseLibrary.seedOnly

    // MARK: - Exact lookup

    @Test func findsByCanonicalName() {
        #expect(lib.exact("Bench Press")?.id == "bench-press")
        #expect(lib.exact("bench press")?.id == "bench-press")
        #expect(lib.exact("BENCH PRESS")?.id == "bench-press")
    }

    @Test func findsByAlias() {
        #expect(lib.exact("bench")?.id == "bench-press")
        #expect(lib.exact("ohp")?.id == "overhead-press")
        #expect(lib.exact("rdl")?.id == "rdl")
        #expect(lib.exact("dl")?.id == "deadlift")
    }

    @Test func punctuationIsIgnored() {
        #expect(lib.exact("pull-up")?.id == "pull-up")
        #expect(lib.exact("pull up")?.id == "pull-up")
        #expect(lib.exact("pullup")?.id == "pull-up")
    }

    @Test func unknownPhraseHasNoExactMatch() {
        #expect(lib.exact("zercher kettlebell windmill") == nil)
    }

    // MARK: - Fuzzy match

    @Test func matchesExactWithFullConfidence() {
        let m = lib.match("deadlift")
        #expect(m?.def.id == "deadlift")
        #expect(m?.score == 1.0)
    }

    @Test(arguments: [
        ("benchpress", "bench-press"),
        ("dead lift", "deadlift"),
        ("over head press", "overhead-press"),
    ])
    func toleratesSpacingMistakes(_ c: (String, String)) {
        #expect(lib.match(c.0)?.def.id == c.1, "\(c.0)")
    }

    @Test func rejectsNonsenseRatherThanGuessing() {
        // Better to escalate to the machine guesser than log a wrong lift.
        #expect(lib.match("completely unrelated phrase") == nil)
    }

    @Test func thresholdIsRespected() {
        #expect(lib.match("deadlift", threshold: 1.1) == nil)
    }

    // MARK: - Candidate prefilter

    @Test func candidatesAreBounded() {
        #expect(lib.candidates(for: "press", limit: 3).count <= 3)
    }

    @Test func candidatesSurfaceMuscleMatches() {
        let c = lib.candidates(for: "biceps", limit: 10)
        #expect(c.contains { $0.id == "dumbbell-curl" }, "biceps should surface curls")
    }

    @Test func candidatesSurfaceEquipmentMatches() {
        let c = lib.candidates(for: "barbell", limit: 30)
        #expect(c.contains { $0.equipment == "barbell" })
    }

    // MARK: - Search

    @Test func searchMatchesPartialNames() {
        #expect(lib.search("dead").contains { $0.id == "deadlift" })
    }

    @Test func searchMatchesMuscles() {
        #expect(lib.search("lats").contains { $0.id == "lat-pulldown" })
    }

    @Test func emptySearchReturnsEverything() {
        #expect(lib.search("").count == lib.all.count)
    }

    // MARK: - String similarity

    @Test func identicalStringsScoreOne() {
        #expect(ExerciseLibrary.jaroWinkler("deadlift", "deadlift") == 1.0)
    }

    @Test func unrelatedStringsScoreLow() {
        #expect(ExerciseLibrary.jaroWinkler("deadlift", "zzzzzzzz") < 0.4)
    }

    @Test func similarStringsScoreHigh() {
        #expect(ExerciseLibrary.jaroWinkler("deadlift", "deadlifts") > 0.9)
    }

    @Test func emptyStringsScoreZero() {
        #expect(ExerciseLibrary.jaroWinkler("", "deadlift") == 0)
    }

    @Test(arguments: [
        ("Bench Press", "bench press"),
        ("  Bench   Press  ", "bench press"),
        ("Pull-Up!", "pull up"),
    ])
    func normalizationCollapsesNoise(_ c: (String, String)) {
        #expect(ExerciseLibrary.normalize(c.0) == c.1)
    }

    // MARK: - Loading

    @Test func missingFileFallsBackToSeed() {
        let lib = ExerciseLibrary.load(from: URL(fileURLWithPath: "/nonexistent/x.json"))
        #expect(lib.all.count == ExerciseDef.seed.count)
    }

    @Test func nilURLFallsBackToSeed() {
        #expect(ExerciseLibrary.load(from: nil).all.count == ExerciseDef.seed.count)
    }

    @Test func idLookupRoundTrips() {
        for def in lib.all {
            #expect(lib.exercise(id: def.id)?.id == def.id)
        }
    }
}

/// Verifies the generated catalogue itself, not just the loader.
@Suite("Bundled Exercise Catalogue")
struct BundledCatalogueTests {

    private func loadCatalogue() -> [ExerciseDef]? {
        // Walk up from this file to the repo root.
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            let candidate = dir.appendingPathComponent("Resources/ExerciseLibrary/exercises.json")
            if FileManager.default.fileExists(atPath: candidate.path),
               let data = try? Data(contentsOf: candidate) {
                return try? JSONDecoder().decode([ExerciseDef].self, from: data)
            }
            dir = dir.deletingLastPathComponent()
        }
        return nil
    }

    @Test func catalogueDecodesAndIsLarge() throws {
        guard let defs = loadCatalogue() else {
            Issue.record("exercises.json not found — run scripts/build_library.py")
            return
        }
        #expect(defs.count > 800, "expected the full library, got \(defs.count)")
    }

    @Test func idsAreUnique() throws {
        guard let defs = loadCatalogue() else { return }
        #expect(Set(defs.map(\.id)).count == defs.count, "duplicate ids in catalogue")
    }

    @Test func repRangesAreSane() throws {
        guard let defs = loadCatalogue() else { return }
        for d in defs {
            #expect(d.defaultRepRangeLow >= 1, "\(d.id) low=\(d.defaultRepRangeLow)")
            #expect(d.defaultRepRangeHigh >= d.defaultRepRangeLow, "\(d.id) inverted range")
            #expect(d.defaultRepRangeHigh <= 30, "\(d.id) high=\(d.defaultRepRangeHigh)")
            #expect(d.defaultIncrement > 0, "\(d.id) increment=\(d.defaultIncrement)")
        }
    }

    @Test func heavyCompoundsGetLowRepRanges() throws {
        guard let defs = loadCatalogue() else { return }
        let deadlifts = defs.filter { $0.name.lowercased().contains("deadlift") }
        #expect(!deadlifts.isEmpty)
        for d in deadlifts {
            #expect(d.defaultRepRangeHigh <= 12,
                    "\(d.name) should not be a high-rep movement (got \(d.defaultRepRangeHigh))")
        }
    }

    @Test func repProfilesAreCoherent() throws {
        guard let defs = loadCatalogue() else { return }
        for d in defs {
            let p = d.repProfile
            #expect(p.freqLow < p.freqHigh, "\(d.id) inverted frequency band")
            #expect(p.minRepDuration < p.maxRepDuration, "\(d.id) inverted duration bounds")
            #expect(p.amplitudeFloor > 0, "\(d.id) zero amplitude floor")
        }
    }

    @Test func commonLiftsAreResolvable() throws {
        guard let defs = loadCatalogue() else { return }
        let lib = ExerciseLibrary(exercises: defs)
        for phrase in ["deadlift", "squat", "bench", "rdl", "ohp"] {
            #expect(lib.exact(phrase) != nil || lib.match(phrase) != nil,
                    "\"\(phrase)\" does not resolve in the full catalogue")
        }
    }
}

@Suite("Display Names")
struct DisplayNameTests {

    private func def(_ name: String, equipment: String = "barbell") -> ExerciseDef {
        ExerciseDef(id: "x", name: name, equipment: equipment)
    }

    @Test(arguments: [
        ("Barbell Bench Press - Medium Grip", "Bench Press"),
        ("Barbell Squat", "Squat"),
        ("Barbell Deadlift", "Deadlift"),
        ("Dumbbell Curl", "Curl"),
        ("Cable Crossover", "Crossover"),
    ])
    func trimsRedundantWords(_ c: (String, String)) {
        #expect(def(c.0).shortName == c.1, "\(c.0)")
    }

    @Test(arguments: [
        "Barbell Incline Bench Press - Wide Grip",
        "Barbell Bench Press - Close Grip",
    ])
    func keepsMeaningfulGripQualifiers(_ name: String) {
        // A non-default grip changes the movement, so it must survive.
        #expect(def(name).shortName.contains("Grip"), "\(name)")
    }

    @Test func neverProducesAnEmptyName() {
        for d in ExerciseDef.seed {
            #expect(!d.shortName.isEmpty, "\(d.name) produced an empty short name")
        }
    }

    @Test func shortNameIsNeverLongerThanTheOriginal() {
        for d in ExerciseDef.seed {
            #expect(d.shortName.count <= d.name.count, "\(d.name)")
        }
    }

    @Test func doesNotOverTrimShortNames() {
        // "Barbell Row" must not collapse to "Row" losing all meaning...
        // it may, but it must still be a usable word.
        #expect(def("Barbell Row").shortName.count >= 3)
    }

    @Test func muscleSummaryIsBounded() {
        for d in ExerciseDef.seed {
            #expect(d.muscleSummary.split(separator: "·").count <= 3, "\(d.name)")
        }
    }
}

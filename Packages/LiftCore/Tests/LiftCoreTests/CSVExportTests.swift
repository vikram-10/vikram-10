import Foundation
import Testing
@testable import LiftCore

/// CSV export (BRIEF.md, Settings → export). A spreadsheet silently mangles a
/// bad row, so the quoting and the number format are pinned here.
@Suite("CSV Export")
struct CSVExportTests {

    private func session(
        startedAt: Date = Date(timeIntervalSince1970: 1_700_000_000),
        sets: [SetRecord]
    ) -> SessionRecord {
        var s = SessionRecord(id: "session-1", startedAt: startedAt, sets: sets)
        s.sets = sets
        return s
    }

    private var oneSet: SetRecord {
        var set = SetRecord(
            id: "set-1",
            exerciseID: "bench-press",
            order: 1,
            weight: 185,
            reps: 8,
            source: .voice,
            performedAt: Date(timeIntervalSince1970: 1_700_000_300)
        )
        set.repConfidence = 0.875
        set.repTimestamps = [0.5, 2.25, 4.0]
        set.concentricAvg = 1.2
        set.eccentricAvg = 2.0
        return set
    }

    // MARK: - Shape

    @Test func headerComesFirstAndMatchesFieldCount() {
        let csv = CSVExport.sets([session(sets: [oneSet])])
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        #expect(lines.first == CSVExport.setsHeader.joined(separator: ","))
        #expect(lines.count == 2)
        #expect(lines[1].split(separator: ",", omittingEmptySubsequences: false).count == CSVExport.setsHeader.count)
    }

    @Test func noSessionsStillExportsAHeader() {
        #expect(CSVExport.sets([]) == CSVExport.setsHeader.joined(separator: ",") + "\n")
    }

    @Test func fileEndsWithANewline() {
        #expect(CSVExport.sets([session(sets: [oneSet])]).hasSuffix("\n"))
    }

    @Test func newestSessionFirst() {
        let old = SessionRecord(id: "old", startedAt: Date(timeIntervalSince1970: 1_000), sets: [oneSet])
        let new = SessionRecord(id: "new", startedAt: Date(timeIntervalSince1970: 2_000), sets: [oneSet])
        let csv = CSVExport.sets([old, new])
        let newIndex = try? #require(csv.range(of: "new"))
        let oldIndex = try? #require(csv.range(of: "old"))
        #expect((newIndex?.lowerBound ?? csv.endIndex) < (oldIndex?.lowerBound ?? csv.startIndex))
    }

    @Test func setsAreOrderedWithinASession() {
        let second = { var s = oneSet; s.id = "set-2"; s.order = 2; return s }()
        let first = oneSet
        let csv = CSVExport.sets([session(sets: [second, first])])
        let rows = csv.split(separator: "\n").dropFirst().map(String.init)
        #expect(rows.first?.contains("set-1") == true)
    }

    // MARK: - Values

    @Test func wholeNumbersExportWithoutADecimalPoint() {
        #expect(CSVExport.number(185) == "185")
        #expect(CSVExport.number(0) == "0")
        #expect(CSVExport.number(-5) == "-5")
    }

    @Test func fractionsKeepThreeDecimals() {
        #expect(CSVExport.number(0.875) == "0.875")
        #expect(CSVExport.number(102.0583) == "102.058")
    }

    @Test func missingOptionalsExportAsEmptyFields() {
        let bare = SetRecord(exerciseID: "squat", order: 1, weight: 225, reps: 5)
        let csv = CSVExport.sets([session(sets: [bare])])
        let row = try? #require(csv.split(separator: "\n").dropFirst().first.map(String.init))
        let fields = (row ?? "").split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        #expect(fields.count == CSVExport.setsHeader.count)
        #expect(fields.last == "")
    }

    @Test func unknownExerciseIDsStillExport() {
        let orphan = SetRecord(exerciseID: "deleted-custom-lift", order: 1, weight: 100, reps: 10)
        let csv = CSVExport.sets([session(sets: [orphan])], library: .seedOnly)
        #expect(csv.contains("deleted-custom-lift"))
    }

    @Test func knownExerciseIDsResolveToNames() {
        let library = ExerciseLibrary.seedOnly
        let id = try? #require(library.all.first?.id)
        let name = try? #require(library.all.first?.name)
        let set = SetRecord(exerciseID: id ?? "", order: 1, weight: 100, reps: 10)
        let csv = CSVExport.sets([session(sets: [set])], library: library)
        #expect(csv.contains(name ?? ""))
    }

    @Test func datesAreISO8601() {
        let csv = CSVExport.sets([session(sets: [oneSet])])
        #expect(csv.contains("2023-11-14T"))
    }

    // MARK: - Quoting

    @Test(arguments: [
        ("plain", "plain"),
        ("has,comma", "\"has,comma\""),
        ("has\"quote", "\"has\"\"quote\""),
        ("has\nnewline", "\"has\nnewline\""),
        (" leading", "\" leading\""),
        ("trailing ", "\"trailing \""),
        ("", ""),
    ])
    func fieldsAreEscapedPerRFC4180(input: String, expected: String) {
        #expect(CSVExport.escape(input) == expected)
    }

    @Test func aCommaInAnExerciseNameDoesNotShiftColumns() {
        let csv = CSVExport.row(["a", "b,c", "d"])
        #expect(csv == "a,\"b,c\",d")
    }

    // MARK: - Rep timestamps

    @Test func repTimestampsExportOneRowPerRep() {
        let csv = CSVExport.reps(oneSet)
        let lines = csv.split(separator: "\n").map(String.init)
        #expect(lines.first == "rep,offset_s")
        #expect(lines.count == 4)
        #expect(lines[1] == "1,0.500")
    }

    @Test func aSetWithNoDetectedRepsExportsJustAHeader() {
        let csv = CSVExport.reps(SetRecord(exerciseID: "squat", order: 1, weight: 225, reps: 5))
        #expect(csv == "rep,offset_s\n")
    }

    @Test func filenameCarriesTheDate() {
        let name = CSVExport.suggestedFilename(now: Date(timeIntervalSince1970: 1_700_000_000))
        #expect(name == "spotter-sets-2023-11-14.csv")
    }
}

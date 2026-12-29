import Testing
import LiftCore
import LiftData
@testable import Overload

/// The offline path, which is what is left when no model is available.
@Suite("Machine Guesser")
struct MachineGuesserTests {
    @Test func offStillNamesTheMachine() async {
        let ids = await MachineGuesser.guess("the one where I pull the handles down", mode: .off)
        #expect(ids.first == "wide-grip-lat-pulldown")
        #expect(ids.count <= 5)
        #expect(Set(ids).count == ids.count)
    }

    @Test func nothingRecognisableDoesNotCrash() async {
        _ = await MachineGuesser.guess("", mode: .off)
        _ = await MachineGuesser.guess("zzz qqq", mode: .off)
    }
}

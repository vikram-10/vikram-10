import Testing
@testable import LiftCore

@Test func versionIsSet() {
    #expect(!LiftCoreInfo.version.isEmpty)
}

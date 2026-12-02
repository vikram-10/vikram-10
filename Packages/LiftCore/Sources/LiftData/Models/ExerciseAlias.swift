#if canImport(SwiftData)
import SwiftData
import Foundation

@Model
public final class ExerciseAlias {
    public var phrase: String = ""
    public var exerciseID: String = ""
    public var createdAt: Date = Date()
    public var useCount: Int = 0

    public init(phrase: String, exerciseID: String) {
        self.phrase = phrase.lowercased().trimmingCharacters(in: .whitespaces)
        self.exerciseID = exerciseID
        self.createdAt = Date()
        self.useCount = 1
    }
}
#endif

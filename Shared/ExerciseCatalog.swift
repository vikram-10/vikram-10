import Foundation
import LiftCore

/// App-wide access to the bundled exercise catalogue.
///
/// Loaded once, lazily. Falls back to the small seed list if the resource is
/// missing so the app still works rather than showing an empty library.
enum ExerciseCatalog {
    static let shared: ExerciseLibrary = {
        let url = Bundle.main.url(forResource: "exercises", withExtension: "json")
        return ExerciseLibrary.load(from: url)
    }()

    static var all: [ExerciseDef] { shared.all }
    static func find(id: String) -> ExerciseDef? { shared.exercise(id: id) }
    static func search(_ q: String) -> [ExerciseDef] { shared.search(q) }
}

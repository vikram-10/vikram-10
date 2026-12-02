#if canImport(SwiftData)
import SwiftData

public enum LiftDataSchema {
    public static let models: [any PersistentModel.Type] = [
        WorkoutSession.self,
        LoggedSet.self,
        ExerciseSettings.self,
        CustomExercise.self,
        ExerciseAlias.self,
        Routine.self,
        RoutineItem.self,
        UserPrefs.self,
    ]
}
#endif

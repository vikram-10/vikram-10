import LiftCore

extension ExerciseDef {
    static let seed: [ExerciseDef] = [
        ExerciseDef(id: "bench-press", name: "Bench Press",
                    aliases: ["bench", "chest press"],
                    equipment: "barbell", primaryMuscles: ["chest", "triceps", "front delt"],
                    bodyRegion: .upper, defaultRepRangeLow: 6, defaultRepRangeHigh: 10, defaultIncrement: 5),
        ExerciseDef(id: "squat", name: "Squat",
                    aliases: ["back squat", "barbell squat"],
                    equipment: "barbell", primaryMuscles: ["quads", "glutes", "hamstrings"],
                    bodyRegion: .lower, defaultRepRangeLow: 5, defaultRepRangeHigh: 8, defaultIncrement: 10),
        ExerciseDef(id: "deadlift", name: "Deadlift",
                    aliases: ["dl", "conventional deadlift"],
                    equipment: "barbell", primaryMuscles: ["hamstrings", "glutes", "back"],
                    bodyRegion: .full, repProfile: .deadlift,
                    defaultRepRangeLow: 3, defaultRepRangeHigh: 6, defaultIncrement: 10),
        ExerciseDef(id: "overhead-press", name: "Overhead Press",
                    aliases: ["ohp", "military press", "shoulder press"],
                    equipment: "barbell", primaryMuscles: ["front delt", "triceps"],
                    bodyRegion: .upper, defaultRepRangeLow: 6, defaultRepRangeHigh: 10, defaultIncrement: 5),
        ExerciseDef(id: "barbell-row", name: "Barbell Row",
                    aliases: ["bent over row", "pendlay row"],
                    equipment: "barbell", primaryMuscles: ["lats", "rhomboids", "biceps"],
                    bodyRegion: .upper, defaultRepRangeLow: 6, defaultRepRangeHigh: 10, defaultIncrement: 5),
        ExerciseDef(id: "pull-up", name: "Pull-up",
                    aliases: ["pullup", "chin up"],
                    equipment: "bodyweight", primaryMuscles: ["lats", "biceps"],
                    bodyRegion: .upper, defaultRepRangeLow: 5, defaultRepRangeHigh: 10, defaultIncrement: 2.5),
        ExerciseDef(id: "dumbbell-curl", name: "Dumbbell Curl",
                    aliases: ["bicep curl", "db curl"],
                    equipment: "dumbbell", primaryMuscles: ["biceps"],
                    bodyRegion: .upper, defaultRepRangeLow: 8, defaultRepRangeHigh: 12, defaultIncrement: 5),
        ExerciseDef(id: "rdl", name: "Romanian Deadlift",
                    aliases: ["rdl", "stiff leg deadlift"],
                    equipment: "barbell", primaryMuscles: ["hamstrings", "glutes"],
                    bodyRegion: .lower, defaultRepRangeLow: 8, defaultRepRangeHigh: 12, defaultIncrement: 5),
        ExerciseDef(id: "lat-pulldown", name: "Lat Pulldown",
                    aliases: ["lat pull down", "cable pulldown"],
                    equipment: "cable", primaryMuscles: ["lats", "biceps"],
                    bodyRegion: .upper, defaultRepRangeLow: 8, defaultRepRangeHigh: 12, defaultIncrement: 5),
        ExerciseDef(id: "calf-raise", name: "Calf Raise",
                    aliases: ["standing calf raise"],
                    equipment: "machine", primaryMuscles: ["calves"],
                    bodyRegion: .lower, repProfile: .calfRaise,
                    defaultRepRangeLow: 12, defaultRepRangeHigh: 20, defaultIncrement: 10),
    ]

    static func find(id: String) -> ExerciseDef? {
        seed.first { $0.id == id }
    }

    static func find(name: String) -> ExerciseDef? {
        let lower = name.lowercased()
        return seed.first {
            $0.name.lowercased() == lower || $0.aliases.contains { $0.lowercased() == lower }
        }
    }
}

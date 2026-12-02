public struct ExerciseDef: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var aliases: [String]
    public var equipment: String
    public var primaryMuscles: [String]
    public var bodyRegion: BodyRegion
    public var repProfile: RepProfile
    public var defaultRepRangeLow: Int
    public var defaultRepRangeHigh: Int
    public var defaultIncrement: Double

    public enum BodyRegion: String, Codable, Sendable {
        case upper, lower, core, full
    }

    public init(
        id: String,
        name: String,
        aliases: [String] = [],
        equipment: String = "barbell",
        primaryMuscles: [String] = [],
        bodyRegion: BodyRegion = .upper,
        repProfile: RepProfile = RepProfile(),
        defaultRepRangeLow: Int = 6,
        defaultRepRangeHigh: Int = 10,
        defaultIncrement: Double = 5
    ) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.equipment = equipment
        self.primaryMuscles = primaryMuscles
        self.bodyRegion = bodyRegion
        self.repProfile = repProfile
        self.defaultRepRangeLow = defaultRepRangeLow
        self.defaultRepRangeHigh = defaultRepRangeHigh
        self.defaultIncrement = defaultIncrement
    }
}

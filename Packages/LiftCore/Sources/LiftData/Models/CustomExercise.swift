#if canImport(SwiftData)
import SwiftData
import Foundation
import LiftCore

@Model
public final class CustomExercise {
    public var uuid: String = UUID().uuidString
    public var name: String = ""
    public var equipment: String = ""
    public var muscles: String = ""
    public var bodyRegion: String = "upper"
    public var repProfileData: Data? = nil
    public var modifiedAt: Date = Date()

    public init(
        uuid: String = UUID().uuidString,
        name: String,
        equipment: String = "",
        muscles: String = "",
        bodyRegion: String = "upper"
    ) {
        self.uuid = uuid
        self.name = name
        self.equipment = equipment
        self.muscles = muscles
        self.bodyRegion = bodyRegion
        self.repProfileData = nil
        self.modifiedAt = Date()
    }

    public var repProfile: RepProfile {
        get {
            guard let data = repProfileData,
                  let decoded = try? JSONDecoder().decode(RepProfile.self, from: data)
            else { return RepProfile() }
            return decoded
        }
        set {
            repProfileData = try? JSONEncoder().encode(newValue)
        }
    }

    public func toExerciseDef() -> ExerciseDef {
        ExerciseDef(
            id: uuid,
            name: name,
            equipment: equipment,
            primaryMuscles: muscles.split(separator: ",").map { String($0.trimmingCharacters(in: .whitespaces)) },
            bodyRegion: ExerciseDef.BodyRegion(rawValue: bodyRegion) ?? .upper,
            repProfile: repProfile
        )
    }
}
#endif

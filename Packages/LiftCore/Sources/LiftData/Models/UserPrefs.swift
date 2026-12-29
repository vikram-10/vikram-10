#if canImport(SwiftData)
import SwiftData
import Foundation
import LiftCore

@Model
public final class UserPrefs {
    public var units: String = "lb"
    public var defaultRestSeconds: Int = 120
    public var gymLatitude: Double? = nil
    public var gymLongitude: Double? = nil
    public var gymRadiusMeters: Double? = nil
    public var guesserMode: String = "ondevice"
    public var modifiedAt: Date = Date()

    public init() {}

    public enum GuesserMode: String, Sendable {
        case ondevice, cloud, off
    }

    public var unitsEnum: Units {
        get { Units(rawValue: units) ?? .lb }
        set { units = newValue.rawValue }
    }

    public var guesserModeEnum: GuesserMode {
        get { GuesserMode(rawValue: guesserMode) ?? .ondevice }
        set { guesserMode = newValue.rawValue }
    }
}
#endif

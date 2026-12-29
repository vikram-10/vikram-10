import CoreLocation
import Foundation
import UserNotifications

/// Prompts "Start a workout?" when you arrive at your gym (PLAN.md M7).
///
/// Uses region monitoring rather than continuous location so there is no
/// meaningful battery cost and no location history is retained — only the
/// single saved gym coordinate, which stays on device.
@Observable @MainActor
final class GymMonitor: NSObject, CLLocationManagerDelegate {

    nonisolated static let regionID = "milo.gym"

    private(set) var isMonitoring = false
    private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        authorizationStatus = manager.authorizationStatus
    }

    // MARK: - Configuration

    struct GymLocation: Codable, Equatable, Sendable {
        var latitude: Double
        var longitude: Double
        var radius: Double

        static let defaultRadius: Double = 120
    }

    private static let storageKey = "gymLocation"

    static var saved: GymLocation? {
        get {
            guard let data = UserDefaults.standard.data(forKey: storageKey) else { return nil }
            return try? JSONDecoder().decode(GymLocation.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: storageKey)
            }
        }
    }

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "gymArrivalEnabled") }
        set {
            UserDefaults.standard.set(newValue, forKey: "gymArrivalEnabled")
            newValue ? start() : stop()
        }
    }

    // MARK: - Lifecycle

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    /// Saves the current location as the gym and begins monitoring it.
    func setCurrentLocationAsGym() {
        guard let coord = manager.location?.coordinate else {
            manager.requestLocation()
            return
        }
        Self.saved = GymLocation(
            latitude: coord.latitude,
            longitude: coord.longitude,
            radius: GymLocation.defaultRadius
        )
        start()
    }

    func start() {
        guard let gym = Self.saved else { return }
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        guard authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse else {
            requestAuthorization()
            return
        }

        stop()
        let region = CLCircularRegion(
            center: CLLocationCoordinate2D(latitude: gym.latitude, longitude: gym.longitude),
            radius: gym.radius,
            identifier: Self.regionID
        )
        region.notifyOnEntry = true
        region.notifyOnExit = false
        manager.startMonitoring(for: region)
        isMonitoring = true
    }

    func stop() {
        for region in manager.monitoredRegions where region.identifier == Self.regionID {
            manager.stopMonitoring(for: region)
        }
        isMonitoring = false
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        Task { @MainActor in
            self.authorizationStatus = status
            if self.isEnabled { self.start() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier == Self.regionID else { return }
        Task { @MainActor in
            await self.promptToStartWorkout()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    // MARK: - Prompt

    private func promptToStartWorkout() async {
        let center = UNUserNotificationCenter.current()
        guard let granted = try? await center.requestAuthorization(options: [.alert, .sound]),
              granted else { return }

        let content = UNMutableNotificationContent()
        content.title = "At the gym?"
        content.body = "Start a workout on your Watch and Spotter will log it."
        content.sound = .default
        content.categoryIdentifier = NotificationCategory.gymArrival

        let request = UNNotificationRequest(
            identifier: "gym-arrival-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil   // deliver now
        )
        try? await center.add(request)
    }
}

enum NotificationCategory {
    static let gymArrival = "GYM_ARRIVAL"
    static let stepReminder = "STEP_REMINDER"
}

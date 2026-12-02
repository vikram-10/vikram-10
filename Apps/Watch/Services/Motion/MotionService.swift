import CoreMotion
import Foundation
import LiftCore

/// Streams wrist accelerometer data during a set and feeds it to the detector.
///
/// Battery policy from PLAN.md: high rate only while a set is armed, low rate
/// between sets, fully stopped when the workout ends.
@Observable @MainActor
final class MotionService {

    enum Rate {
        case armed      // during a set
        case idle       // between sets, just watching for movement
        case off

        var hz: Double {
            switch self {
            case .armed: 50
            case .idle: 10
            case .off: 0
            }
        }
    }

    private(set) var rate: Rate = .off
    private(set) var liveRepCount: Int = 0
    private(set) var isAvailable: Bool

    /// Rolling buffer of acceleration magnitude for the current set.
    private var buffer: [Double] = []
    private var bufferStart: Date = Date()
    private var profile: RepProfile = RepProfile()

    private let manager = CMMotionManager()
    private let queue = OperationQueue()

    /// Fires when the detector believes the set ended (bar racked).
    var onSetEnd: ((RepDetectionResult) -> Void)?
    /// Fires on each newly detected rep, for live coaching cues.
    var onRep: ((DetectedRep, RepDetectionResult) -> Void)?

    init() {
        isAvailable = manager.isAccelerometerAvailable
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
    }

    // MARK: - Lifecycle

    func beginSet(profile: RepProfile) {
        guard isAvailable else { return }
        self.profile = profile
        buffer.removeAll(keepingCapacity: true)
        bufferStart = Date()
        liveRepCount = 0
        start(at: .armed)
    }

    /// Ends the set and returns the final analysis of the whole buffer.
    func endSet() -> RepDetectionResult {
        let result = analyse()
        start(at: .idle)
        return result
    }

    func stop() {
        manager.stopAccelerometerUpdates()
        rate = .off
        buffer.removeAll()
    }

    // MARK: - Sampling

    private func start(at newRate: Rate) {
        guard isAvailable, newRate.hz > 0 else {
            manager.stopAccelerometerUpdates()
            rate = .off
            return
        }
        manager.stopAccelerometerUpdates()
        manager.accelerometerUpdateInterval = 1.0 / newRate.hz
        rate = newRate

        manager.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let x = data.acceleration.x
            let y = data.acceleration.y
            let z = data.acceleration.z
            let sumSq: Double = x * x + y * y + z * z
            let mag = sumSq.squareRoot()
            Task { @MainActor [weak self] in
                self?.ingest(mag)
            }
        }
    }

    private func ingest(_ magnitude: Double) {
        guard case .armed = rate else { return }
        buffer.append(magnitude)

        // Cap the buffer at 3 minutes — no real set runs longer, and this
        // bounds memory if a set is never explicitly ended.
        let maxSamples = Int(Rate.armed.hz * 180)
        if buffer.count > maxSamples { buffer.removeFirst(buffer.count - maxSamples) }

        // Re-analyse roughly twice a second rather than per sample.
        guard buffer.count % Int(Rate.armed.hz / 2) == 0 else { return }

        let result = analyse()
        if result.count > liveRepCount {
            liveRepCount = result.count
            if let newest = result.reps.last {
                onRep?(newest, result)
            }
        }
        if result.setEndTime != nil, result.count > 0 {
            onSetEnd?(result)
        }
    }

    private func analyse() -> RepDetectionResult {
        RepDetector(profile: profile, sampleRate: Rate.armed.hz)
            .detect(magnitude: buffer)
    }

    /// Raw buffer, for recording a set to disk for later replay/tuning.
    var currentBuffer: [Double] { buffer }
    var currentBufferStart: Date { bufferStart }
}

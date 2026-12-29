import CoreMotion
import Foundation
import LiftCore

/// Streams wrist motion during a set and feeds it to the rep detector.
///
/// Two sources run while a set is armed. Device motion at 100 Hz drives the
/// live count, because it arrives sample by sample. On watches that have them,
/// the 200 Hz batched sensors record the set for later tuning; they deliver
/// once a second, which would make the count on screen lag. Between sets it
/// drops to 10 Hz, only to notice sets nobody announced.
@Observable @MainActor
final class MotionService {

    private enum Mode { case off, idle, armed }

    struct Burst: Equatable { let date: Date; let reps: Int }

    /// What the detector sees, whatever the sensor's own rate.
    private static let detectorRate = 50.0
    private static let idleRate = 10.0
    private static let liveRate = 100.0

    private(set) var currentBufferStart = Date()
    /// Rhythmic movement between sets that looked like lifting.
    private(set) var forgotten: [Burst] = []

    /// Fires when the detector believes the set ended (bar racked).
    @ObservationIgnored var onSetEnd: (() -> Void)?
    /// Fires on each newly detected rep, for live coaching cues.
    @ObservationIgnored var onRep: ((RepDetectionResult) -> Void)?

    @ObservationIgnored private var mode = Mode.off
    @ObservationIgnored private var profile = RepProfile()
    @ObservationIgnored private var liveCount = 0
    /// Bumped whenever streaming restarts, so late samples from the previous
    /// set are recognised and dropped.
    @ObservationIgnored private var run = 0

    @ObservationIgnored private var buffer: [SetRecording.Sample] = []
    @ObservationIgnored private var pair: [SetRecording.Sample] = []
    @ObservationIgnored private var live: [SetRecording.Sample] = []
    @ObservationIgnored private var batched: [SetRecording.Sample] = []
    @ObservationIgnored private var idleBuffer: [SetRecording.Sample] = []
    @ObservationIgnored private var idleStart = Date()

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private let batchManager = CMBatchedSensorManager()
    @ObservationIgnored private let queue = OperationQueue()

    init() {
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
    }

    // MARK: - Lifecycle

    /// Watches for sets nobody announced. Call when the workout starts.
    func watchForForgottenSets() {
        forgotten = []
        start(.idle)
    }

    func beginSet(profile: RepProfile) {
        self.profile = profile
        buffer.removeAll(keepingCapacity: true)
        live.removeAll(keepingCapacity: true)
        batched.removeAll(keepingCapacity: true)
        pair = []
        liveCount = 0
        currentBufferStart = Date()
        start(.armed)
    }

    /// Ends the set and returns the final analysis of the whole buffer.
    func endSet() -> RepDetectionResult {
        guard mode == .armed else { return RepDetectionResult(reps: [], confidence: 0, setEndTime: nil) }
        let result = analyse()
        start(.idle)
        return result
    }

    func stop() { start(.off) }

    /// The last set's raw samples, at the best rate available.
    func recording(setID: String, exerciseID: String, reps: Int) -> SetRecording? {
        let fast = !batched.isEmpty
        let samples = fast ? batched : live
        guard samples.count > Int(Self.liveRate) else { return nil }
        return SetRecording(header: .init(setID: setID, exerciseID: exerciseID, reps: reps,
                                          sampleRate: fast ? Double(batchManager.deviceMotionDataFrequency) : Self.liveRate,
                                          startedAt: currentBufferStart), samples: samples)
    }

    // MARK: - Sampling

    private func start(_ new: Mode) {
        if mode == .idle { collectForgotten() }
        if mode == .armed, CMBatchedSensorManager.isDeviceMotionSupported { batchManager.stopDeviceMotionUpdates() }
        manager.stopDeviceMotionUpdates()
        run += 1
        mode = new
        idleStart = Date()
        guard new != .off, manager.isDeviceMotionAvailable else { return }

        let run = run
        manager.deviceMotionUpdateInterval = 1 / (new == .armed ? Self.liveRate : Self.idleRate)
        // Both handlers run off the main thread. Without @Sendable they are
        // assumed to be on the main actor and trap on the first sample.
        manager.startDeviceMotionUpdates(to: queue) { @Sendable [weak self] motion, _ in
            guard let sample = motion.map(SetRecording.Sample.init) else { return }
            Task { @MainActor [weak self] in self?.ingest(sample, run: run) }
        }
        if new == .armed, CMBatchedSensorManager.isDeviceMotionSupported {
            batchManager.startDeviceMotionUpdates { @Sendable [weak self] motions, _ in
                guard let samples = motions?.map(SetRecording.Sample.init) else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.run == run else { return }
                    self.batched += samples
                }
            }
        }
    }

    private func ingest(_ sample: SetRecording.Sample, run: Int) {
        guard run == self.run else { return }
        switch mode {
        case .off: return
        case .idle:
            idleBuffer.append(sample)
            // A long chat between sets shouldn't grow without end.
            if idleBuffer.count > Int(Self.idleRate * 600) { collectForgotten() }
        case .armed:
            // Bounds memory if a set is never ended. No real one runs this long.
            guard live.count < Int(Self.liveRate * 180) else { return }
            live.append(sample)
            pair.append(sample)
            guard pair.count == Int(Self.liveRate / Self.detectorRate) else { return }
            buffer += Decimator.average(pair, by: pair.count)
            pair.removeAll(keepingCapacity: true)
            // Twice a second is as often as the count can usefully change.
            guard buffer.count % Int(Self.detectorRate / 2) == 0 else { return }
            let result = analyse()
            if result.count > liveCount {
                liveCount = result.count
                onRep?(result)
            }
            // One stray bump while setting up isn't a set.
            if result.setEndTime != nil, result.count >= 2 { onSetEnd?() }
        }
    }

    private func analyse() -> RepDetectionResult {
        RepDetector(profile: profile, sampleRate: Self.detectorRate)
            .detect(magnitude: Movement.alongLift(buffer, sampleRate: Self.detectorRate, profile: profile))
    }

    private func collectForgotten() {
        forgotten += BurstDetector.detect(magnitude: Movement.alongLift(idleBuffer, sampleRate: Self.idleRate), sampleRate: Self.idleRate)
            .filter { $0.confidence >= 0.5 }
            .map { Burst(date: idleStart.addingTimeInterval($0.startTime), reps: $0.estimatedReps) }
        idleBuffer.removeAll(keepingCapacity: true)
        idleStart = Date()
    }
}

private extension SetRecording.Sample {
    init(_ m: CMDeviceMotion) {
        self.init(ax: Float(m.userAcceleration.x), ay: Float(m.userAcceleration.y), az: Float(m.userAcceleration.z),
                  dx: Float(m.gravity.x), dy: Float(m.gravity.y), dz: Float(m.gravity.z),
                  gx: Float(m.rotationRate.x), gy: Float(m.rotationRate.y), gz: Float(m.rotationRate.z))
    }
}

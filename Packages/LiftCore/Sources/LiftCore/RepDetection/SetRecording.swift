import Foundation

/// One set's raw motion, kept so the rep detector can be tuned on real lifts.
///
/// Layout: "SPT1", a little-endian UInt32 header length, a JSON header, then
/// nine little-endian Float32 per sample. Plain enough to read from any
/// language; the apps compress the whole file.
public struct SetRecording: Equatable, Sendable {

    public struct Sample: Equatable, Sendable {
        /// Acceleration in g, without gravity.
        public var ax, ay, az: Float
        /// Which way is down, as a unit vector.
        public var dx, dy, dz: Float
        /// Rotation in radians per second.
        public var gx, gy, gz: Float

        public init(ax: Float, ay: Float, az: Float, dx: Float, dy: Float, dz: Float, gx: Float = 0, gy: Float = 0, gz: Float = 0) {
            self.ax = ax; self.ay = ay; self.az = az
            self.dx = dx; self.dy = dy; self.dz = dz
            self.gx = gx; self.gy = gy; self.gz = gz
        }

        static func mean(_ s: ArraySlice<Sample>) -> Sample {
            let n = Float(s.count)
            func f(_ key: KeyPath<Sample, Float>) -> Float { s.reduce(0) { $0 + $1[keyPath: key] } / n }
            return Sample(ax: f(\.ax), ay: f(\.ay), az: f(\.az), dx: f(\.dx), dy: f(\.dy), dz: f(\.dz),
                          gx: f(\.gx), gy: f(\.gy), gz: f(\.gz))
        }
    }

    public struct Header: Codable, Equatable, Sendable {
        public var setID: String
        public var exerciseID: String
        /// What the lifter agreed to, which is what a detector is judged by.
        public var reps: Int
        public var sampleRate: Double
        public var startedAt: Date

        public init(setID: String, exerciseID: String, reps: Int, sampleRate: Double, startedAt: Date) {
            self.setID = setID
            self.exerciseID = exerciseID
            self.reps = reps
            self.sampleRate = sampleRate
            self.startedAt = startedAt
        }
    }

    public enum Failure: Error, Equatable { case notARecording, damaged }

    public var header: Header
    public var samples: [Sample]

    public init(header: Header, samples: [Sample]) {
        self.header = header
        self.samples = samples
    }

    private static let magic = Array("SPT1".utf8)
    private static let bytesPerSample = 36

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let json = try encoder.encode(header)
        var out = Data(Self.magic)
        out.reserveCapacity(8 + json.count + samples.count * Self.bytesPerSample)
        func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { out.append(contentsOf: $0) } }
        append(UInt32(json.count))
        out.append(json)
        for s in samples { for v in [s.ax, s.ay, s.az, s.dx, s.dy, s.dz, s.gx, s.gy, s.gz] { append(v.bitPattern) } }
        return out
    }

    public init(decoding data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count >= 8, Array(bytes[0..<4]) == Self.magic else { throw Failure.notARecording }
        func word(_ i: Int) -> UInt32 {
            UInt32(bytes[i]) | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]) << 16 | UInt32(bytes[i + 3]) << 24
        }
        let body = 8 + Int(word(4))
        guard body <= bytes.count, (bytes.count - body) % Self.bytesPerSample == 0 else { throw Failure.damaged }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let header = try? decoder.decode(Header.self, from: Data(bytes[8..<body])) else { throw Failure.damaged }
        self.header = header
        samples = stride(from: body, to: bytes.count, by: Self.bytesPerSample).map { i in
            func f(_ n: Int) -> Float { Float(bitPattern: word(i + n * 4)) }
            return Sample(ax: f(0), ay: f(1), az: f(2), dx: f(3), dy: f(4), dz: f(5), gx: f(6), gy: f(7), gz: f(8))
        }
    }

    /// Runs the detector the way the Watch does, at 50 Hz.
    public func replay(profile: RepProfile = RepProfile()) -> RepDetectionResult {
        let step = Swift.max(1, Int((header.sampleRate / 50).rounded()))
        let rate = header.sampleRate / Double(step)
        let lift = Movement.alongLift(Decimator.average(samples, by: step), sampleRate: rate, profile: profile)
        return RepDetector(profile: profile, sampleRate: rate).detect(magnitude: lift)
    }
}

/// Lowers a sample rate by averaging, which also keeps fast vibration from
/// folding down into the rep band.
public enum Decimator {
    public static func average(_ values: [SetRecording.Sample], by step: Int) -> [SetRecording.Sample] {
        guard step > 1 else { return values }
        return stride(from: 0, to: values.count - values.count % step, by: step).map { i in
            .mean(values[i..<(i + step)])
        }
    }
}

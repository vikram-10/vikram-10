import Foundation

/// Decides when someone has finished talking, from microphone level alone.
///
/// A gym is loud, so nothing here is an absolute level: speech is whatever
/// stands clear of the room, and the end is a drop back towards it.
public struct SpeechEndDetector: Sendable {
    public enum Verdict: Equatable, Sendable { case waiting, speaking, finished, heardNothing }

    /// Decibels above the room that count as a voice.
    public var margin = 10.0
    public var silence = 0.9
    /// Give up if nobody has spoken by now.
    public var patience = 4.0
    public var maxLength = 7.0

    private var room: Double?
    private var loudest = -160.0
    private var spokeAt: Double?
    private var quietSince: Double?

    public init() {}

    /// Feed levels in dBFS with the time since recording began.
    public mutating func hear(level: Double, at time: Double) -> Verdict {
        // The room can only be learnt downwards.
        room = Swift.min(room ?? level, level)
        guard let room else { return .waiting }
        loudest = Swift.max(loudest, level)

        // Talking from the very first moment sounds like the room, until it
        // stops: a clear drop means that was a voice.
        if spokeAt == nil, loudest - level >= margin * 1.5 { spokeAt = 0 }

        // Once speaking, "quiet" is nearer the room than the voice.
        let threshold = spokeAt == nil ? room + margin : Swift.max(room + margin, (room + loudest) / 2)
        if level >= threshold {
            if spokeAt == nil { spokeAt = time }
            quietSince = nil
        } else if spokeAt != nil, quietSince == nil {
            quietSince = time
        }

        if time >= maxLength { return .finished }
        if let quietSince, time - quietSince >= silence { return .finished }
        if spokeAt == nil { return time >= patience ? .heardNothing : .waiting }
        return .speaking
    }
}

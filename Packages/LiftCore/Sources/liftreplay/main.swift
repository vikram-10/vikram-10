import Foundation
import LiftCore

// Runs the rep detector over sets recorded on the Watch and compares its count
// with the one the lifter agreed to.
//
//   swift run liftreplay ~/Downloads/*.spotset

let paths = CommandLine.arguments.dropFirst()
guard !paths.isEmpty else {
    print("usage: liftreplay <file.spotset>...")
    exit(2)
}

func load(_ path: String) throws -> SetRecording {
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    #if canImport(Darwin)
    if let plain = try? (data as NSData).decompressed(using: .lzfse) as Data { return try SetRecording(decoding: plain) }
    #endif
    return try SetRecording(decoding: data)
}

var right = 0, total = 0
for path in paths {
    do {
        let recording = try load(path)
        let result = recording.replay()
        let off = result.count - recording.header.reps
        total += 1
        if off == 0 { right += 1 }
        print("\(off == 0 ? "ok  " : String(format: "%+3d ", off)) \(recording.header.exerciseID): counted \(result.count), was \(recording.header.reps)"
            + String(format: "  (%.0f Hz, confidence %.2f)", recording.header.sampleRate, result.confidence))
    } catch {
        print("skip \(path): \(error)")
    }
}
if total > 0 { print("\(right) of \(total) exact") }

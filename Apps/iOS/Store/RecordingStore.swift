import Foundation

/// Raw set recordings sent over by the Watch. They stay on this phone until
/// exported or deleted.
enum RecordingStore {
    static let fileExtension = "spotset"

    static var directory: URL {
        let url = URL.applicationSupportDirectory.appending(path: "SetRecordings")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var files: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? [])
            .filter { $0.pathExtension == fileExtension }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static var totalBytes: Int {
        files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// The system deletes a received file as soon as its callback returns, so
    /// this runs right there. A name from outside never picks the folder.
    static func adopt(_ received: URL) {
        guard received.pathExtension == fileExtension else { return }
        let destination = directory.appending(path: received.lastPathComponent)
        try? FileManager.default.removeItem(at: destination)
        try? FileManager.default.moveItem(at: received, to: destination)
    }

    static func deleteAll() { files.forEach { try? FileManager.default.removeItem(at: $0) } }
}

import SwiftUI
import SwiftData
import CoreTransferable
import UniformTypeIdentifiers
import LiftCore
import LiftData

/// Your data, out of the app in formats anything can open.
struct ExportSection: View {
    @State private var recordings: [URL] = []
    @State private var bytes = 0
    @State private var confirming = false

    var body: some View {
        Section {
            ShareLink(item: SetsCSV(), preview: SharePreview("Spotter sets", image: Image(systemName: "tablecells"))) {
                Label("Export sets as CSV", systemImage: "square.and.arrow.up")
            }
            if !recordings.isEmpty {
                ShareLink(items: recordings) {
                    Label("Export \(recordings.count) motion \(recordings.count == 1 ? "recording" : "recordings")", systemImage: "waveform.path")
                }
                Button("Delete motion recordings", role: .destructive) { confirming = true }
                    .confirmationDialog("Delete \(recordings.count) motion recordings?", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { RecordingStore.deleteAll(); refresh() }
                    } message: {
                        Text("Your sets and history stay. This can’t be undone.")
                    }
            }
        } header: {
            Text("Your Data")
        } footer: {
            Text(recordings.isEmpty
                 ? "Everything you’ve logged, one row per set."
                 : "Motion recordings are what your Watch felt during each set (\(ByteCountFormatStyle(style: .file).format(Int64(bytes)))). They only help tune rep counting and never leave this phone unless you export them.")
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        recordings = RecordingStore.files
        bytes = RecordingStore.totalBytes
    }
}

/// Written when the share sheet asks for it, so it is never stale.
struct SetsCSV: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { _ in
            SentTransferredFile(try await makeFile())
        }
        .suggestedFileName { _ in CSVExport.suggestedFilename() }
    }

    @MainActor
    static func makeFile(in context: ModelContext? = nil) throws -> URL {
        let context = context ?? PersistenceController.shared.container.mainContext
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        let csv = CSVExport.sets(sessions.map { $0.toSessionRecord() }, library: ExerciseCatalog.shared)
        let url = FileManager.default.temporaryDirectory.appending(path: CSVExport.suggestedFilename())
        try Data(csv.utf8).write(to: url, options: .atomic)
        return url
    }
}

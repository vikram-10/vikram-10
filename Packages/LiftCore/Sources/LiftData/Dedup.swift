#if canImport(SwiftData)
import SwiftData
import Foundation

/// Safety-net dedup: keeps the newest `modifiedAt` record per `uuid` across all SwiftData @Model types.
/// CloudKit syncs can create duplicates when the same record arrives on multiple devices before merge.
/// Call on app launch; runs in the main context.
@MainActor
public func runDedupPass(context: ModelContext) throws {
    try dedupSessions(context: context)
    try dedupSets(context: context)
    try dedupAliases(context: context)
}

@MainActor
private func dedupSessions(context: ModelContext) throws {
    let all = try context.fetch(FetchDescriptor<WorkoutSession>())
    var seen: [String: WorkoutSession] = [:]
    for s in all {
        if let existing = seen[s.uuid] {
            if s.modifiedAt > existing.modifiedAt {
                context.delete(existing)
                seen[s.uuid] = s
            } else {
                context.delete(s)
            }
        } else {
            seen[s.uuid] = s
        }
    }
}

@MainActor
private func dedupSets(context: ModelContext) throws {
    let all = try context.fetch(FetchDescriptor<LoggedSet>())
    var seen: [String: LoggedSet] = [:]
    for s in all {
        if let existing = seen[s.uuid] {
            if s.modifiedAt > existing.modifiedAt {
                context.delete(existing)
                seen[s.uuid] = s
            } else {
                context.delete(s)
            }
        } else {
            seen[s.uuid] = s
        }
    }
}

@MainActor
private func dedupAliases(context: ModelContext) throws {
    let all = try context.fetch(FetchDescriptor<ExerciseAlias>())
    var seen: [String: ExerciseAlias] = [:]
    for a in all {
        let key = "\(a.phrase):\(a.exerciseID)"
        if let existing = seen[key] {
            if a.useCount > existing.useCount {
                context.delete(existing)
                seen[key] = a
            } else {
                context.delete(a)
            }
        } else {
            seen[key] = a
        }
    }
}
#endif

import Foundation

struct SessionHistory {
    private(set) var past = [Project]()
    private(set) var future = [Project]()
    private var lastEdit: TimeInterval = -.infinity

    mutating func record(_ old: Project, continuous: Bool, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if !continuous || now - lastEdit > 0.35 || past.isEmpty {
            past.append(old)
            if past.count > 60 { past.removeFirst() }
        }
        future.removeAll()
        lastEdit = continuous ? now : -.infinity
    }

    mutating func undo(_ current: Project) -> Project? {
        guard let value = past.popLast() else { return nil }
        future.append(current)
        lastEdit = -.infinity
        return value
    }

    mutating func redo(_ current: Project) -> Project? {
        guard let value = future.popLast() else { return nil }
        past.append(current)
        lastEdit = -.infinity
        return value
    }

    /// Keep a bounded set of deleted/replaced clips for undo, including a full clear.
    mutating func prune(current: Project, clips: inout [UUID: Clip], extraFrames: Int = 6_000_000) {
        let active = Set(current.tracks.map(\.clipID))
        var keep = active
        var limit = max(extraFrames, active.reduce(0) { $0 + (clips[$1]?.frames ?? 0) })
        func accept(_ item: Project) -> Bool {
            let ids = Set(item.tracks.map(\.clipID)).subtracting(keep)
            let cost = ids.reduce(0) { $0 + (clips[$1]?.frames ?? 0) }
            guard cost <= limit || keep == active else { return false }
            keep.formUnion(ids)
            limit -= cost
            return true
        }
        past = Array(past.reversed().prefix(while: accept).reversed())
        future = Array(future.reversed().prefix(while: accept).reversed())
        clips = clips.filter { keep.contains($0.key) }
    }
}

enum RecordingPolicy {
    enum Failure: Error, Equatable { case permission, transformed, tracks, disk, capacity }

    static func budget(project: Project, clips: [UUID: Clip], armed: UUID?, cycles: Int,
                       freeBytes: Int64, allowed: Bool) throws -> Int {
        guard allowed else { throw Failure.permission }
        guard project.speed == 100, project.pitch == 0 else { throw Failure.transformed }
        guard project.tracks.count < 8 || project.tracks.contains(where: { $0.id == armed }) else {
            throw Failure.tracks
        }
        let retained = Set(project.tracks.filter { $0.id != armed }.map(\.clipID))
        let used = retained.reduce(0) { $0 + (clips[$1]?.frames ?? 0) }
        let minimum = max(Int(project.sampleRate / 5), max(1, cycles) * project.loopFrames)
        let available = min(33_554_432 - used, Int(project.sampleRate * 90))
        guard available >= minimum else { throw Failure.capacity }
        // Keep space for two writes and metadata during an atomic save.
        let disk = max(0, Int(freeBytes) - 16_777_216) / 16
        guard disk >= minimum else { throw Failure.disk }
        return min(available, disk)
    }
}

struct TapClock {
    private var taps = [TimeInterval]()

    mutating func tap(at time: TimeInterval) -> Double? {
        if let prior = taps.last, time - prior > 2 { taps.removeAll() }
        if let prior = taps.last, time - prior < 0.2 { return nil }
        taps.append(time)
        if taps.count > 6 { taps.removeFirst() }
        guard taps.count >= 2 else { return nil }
        return min(300, max(30, (60 * Double(taps.count - 1) / (time - taps[0])).rounded()))
    }
}

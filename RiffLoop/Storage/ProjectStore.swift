import Foundation
import CryptoKit

/// Called on the app's serial file queue. Each project owns immutable PCM files and two small
/// manifest generations. The current manifest is the commit point, published after the clips.
struct ProjectStore: Sendable {
    private let root: URL
    private let current = "project.json"
    private let previous = "previous.json"

    init(root: URL = URL.applicationSupportDirectory.appendingPathComponent("RiffLoop/Projects")) {
        self.root = root
    }

    private func folder(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func read(_ id: UUID, _ name: String) throws -> ProjectManifest {
        let url = folder(id).appendingPathComponent(name)
        let manifest = try ProjectManifest.decode(Data(contentsOf: url))
        guard manifest.project.id == id else { throw CocoaError(.fileReadCorruptFile) }
        return manifest
    }

    func list() throws -> [Project] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        return try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).compactMap { url in
            guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            return ((try? read(id, current)) ?? (try? read(id, previous)))?.project
        }
    }

    func load(_ id: UUID) throws -> (Project, [UUID: Clip]) {
        func materialize(_ name: String) throws -> (Project, [UUID: Clip]) {
            let manifest = try read(id, name)
            var clips: [UUID: Clip] = [:]
            for (key, asset) in manifest.assets {
                let url = folder(id).appendingPathComponent(key.uuidString + ".f32")
                let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
                clips[key] = try asset.decode(bytes)
            }
            return (manifest.project, clips)
        }
        do { return try materialize(current) } catch {
            // A transient read/permissions failure must not roll back a healthy project.
            let code = (error as? CocoaError)?.code
            guard error is DecodingError || code == .fileReadNoSuchFile || code == .fileReadCorruptFile,
                  let recovered = try? materialize(previous) else { throw error }
            // Restore the verified snapshot so the next autosave cannot promote corrupt metadata.
            let data = try Data(contentsOf: folder(id).appendingPathComponent(previous))
            try? data.write(to: folder(id).appendingPathComponent(current), options: .atomic)
            return recovered
        }
    }

    func save(_ project: Project, clips: [UUID: Clip]) throws {
        let dir = folder(project.id)
        let fm = FileManager.default
        // Edits made from the library may target a project whose PCM has never been opened.
        // Verify it before replacing either generation with metadata-only changes.
        if clips.isEmpty && !project.tracks.isEmpty {
            let (verified, _) = try load(project.id)
            guard verified.tracks == project.tracks else { throw CocoaError(.fileReadCorruptFile) }
        }
        let old = (try? read(project.id, current)) ?? (try? read(project.id, previous))
        var manifest = ProjectManifest(project: project)
        var pending: [UUID: Clip] = [:]
        for key in Set(project.tracks.map(\.clipID)) {
            let url = dir.appendingPathComponent(key.uuidString + ".f32")
            if let asset = old?.assets[key], fm.fileExists(atPath: url.path) {
                manifest.assets[key] = asset
            } else {
                guard let clip = clips[key] else { throw CocoaError(.fileReadNoSuchFile) }
                manifest.assets[key] = try ProjectManifest.Asset(clip)
                pending[key] = clip
            }
        }
        try manifest.validate()
        let data = try JSONEncoder().encode(manifest)
        guard data.count <= ProjectManifest.maxHeader else { throw CocoaError(.fileWriteInvalidFileName) }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.requireSpace(at: dir, bytes: pending.values.reduce(0) { $0 + $1.frames * 8 } + data.count)
        for (key, clip) in pending {
            let url = dir.appendingPathComponent(key.uuidString + ".f32")
            try clip.withPCMData { try $0.write(to: url, options: .atomic) }
        }
        if let old {
            try JSONEncoder().encode(old).write(to: dir.appendingPathComponent(previous), options: .atomic)
        }
        try data.write(to: dir.appendingPathComponent(current), options: .atomic)
        let kept = Set(manifest.assets.keys).union(old?.assets.keys.map { $0 } ?? [])
        for url in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension == "f32" {
            if let key = UUID(uuidString: url.deletingPathExtension().lastPathComponent), !kept.contains(key) {
                try? fm.removeItem(at: url)
            }
        }
    }

    func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: folder(id))
    }

    static func requireSpace(at url: URL, bytes: Int) throws {
        let size = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity
        if let size, size < bytes + 2 * 1024 * 1024 { throw CocoaError(.fileWriteOutOfSpace) }
    }
}

extension Clip {
    /// Little-endian Float32, L/R interleaved. The borrowed view cannot escape the closure.
    func withPCMData(_ body: (Data) throws -> Void) rethrows {
        try samples.withUnsafeBytes { bytes in
            guard let ptr = bytes.baseAddress else { return }
            try body(Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: ptr), count: bytes.count, deallocator: .none))
        }
    }
}

struct ProjectManifest: Codable {
    static let maxFrames = 33_554_432 // 256 MiB, counting shared clips once
    static let maxHeader = 1_048_576
    var version = 1
    var project: Project
    var assets: [UUID: Asset] = [:]

    struct Asset: Codable {
        let frames: Int
        let digest: Data

        init(_ clip: Clip) throws {
            guard clip.samples.count.isMultiple(of: 2), (1...maxFrames).contains(clip.frames),
                  clip.samples.allSatisfy({ (-32...32).contains($0) }) else { throw CocoaError(.fileReadCorruptFile) }
            frames = clip.frames
            digest = clip.samples.withUnsafeBytes { bytes in
                var hash = SHA256()
                hash.update(bufferPointer: bytes)
                return Data(hash.finalize())
            }
        }

        func decode(_ bytes: Data) throws -> Clip {
            guard bytes.count == frames * 8, Data(SHA256.hash(data: bytes)) == digest else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var samples = [Float](repeating: 0, count: frames * 2)
            _ = samples.withUnsafeMutableBytes { bytes.copyBytes(to: $0) }
            guard samples.allSatisfy({ (-32...32).contains($0) }) else { throw CocoaError(.fileReadCorruptFile) }
            return Clip(samples: samples)
        }
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maxHeader else { throw CocoaError(.fileReadCorruptFile) }
        let m = try JSONDecoder().decode(Self.self, from: data)
        try m.validate()
        return m
    }

    func validate() throws {
        let p = project
        let limit = Self.maxFrames
        let invalid = CocoaError(.fileReadCorruptFile)
        guard version == 1, p.tracks.count <= 8,
              p.name.utf8.count <= 4096, p.key.utf8.count <= 32,
              (-62_135_596_800...253_402_300_799).contains(p.modified.timeIntervalSince1970),
              Set(p.tracks.map(\.id)).count == p.tracks.count,
              Set(p.tracks.map(\.clipID)) == Set(assets.keys),
              (8_000...192_000).contains(p.sampleRate),
              (0...limit).contains(p.loopFrames), p.tracks.isEmpty == (p.loopFrames == 0),
              (25...200).contains(p.speed), (-12...12).contains(p.semitones), (-100...100).contains(p.cents),
              (20...400).contains(p.bpm), (1...32).contains(p.beats), [1,2,4,8,16,32].contains(p.denominator),
              (0...8).contains(p.countIn), (0...1).contains(p.clickVolume), (0...4).contains(p.master),
              (0...100).contains(p.crossfadeMS) else { throw invalid }
        var frames = 0
        for asset in assets.values {
            guard (1...limit).contains(asset.frames), asset.digest.count == 32 else { throw invalid }
            frames += asset.frames
        }
        guard frames <= limit else { throw CocoaError(.fileReadTooLarge) }
        for t in p.tracks {
            guard let asset = assets[t.clipID], t.name.utf8.count <= 4096, (0...31).contains(t.color),
                  (0...4).contains(t.volume), (-1...1).contains(t.pan), (1...16).contains(t.cycles),
                  t.start >= 0, t.start < t.end, t.end <= asset.frames, (-(limit * 16)...(limit * 16)).contains(t.offset), (-limit...limit).contains(t.originalOffset ?? 0),
                  (-(limit * 16)...(limit * 16)).contains(t.originalOffset ?? 0),
                  (0...asset.frames).contains(t.fadeIn), (0...asset.frames).contains(t.fadeOut),
                  t.waveform.count <= 4096, t.waveform.allSatisfy({ (0...1).contains($0) }) else { throw invalid }
        }
    }
}

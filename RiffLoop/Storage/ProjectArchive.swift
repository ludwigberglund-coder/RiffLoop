import Foundation
import CryptoKit

/// Magic, 32-bit little-endian header length, SHA-256 of header, JSON, then assets in UUID order.
/// No paths, executable data, nested archives, or decompression. Integrity is not authentication.
enum ProjectArchive {
    static let magic = Data("RIFFLOOP".utf8)

    static func write(_ project: Project, clips: [UUID: Clip], to url: URL) throws {
        var manifest = ProjectManifest(project: project)
        for id in Set(project.tracks.map(\.clipID)) {
            guard let clip = clips[id] else { throw CocoaError(.fileReadNoSuchFile) }
            manifest.assets[id] = try ProjectManifest.Asset(clip)
        }
        try manifest.validate()
        let header = try JSONEncoder().encode(manifest)
        guard header.count <= ProjectManifest.maxHeader else { throw CocoaError(.fileWriteInvalidFileName) }
        let bytes = manifest.assets.values.reduce(header.count + 44) { $0 + 8 * $1.frames }
        try ProjectStore.requireSpace(at: url.deletingLastPathComponent(), bytes: bytes)
        try magic.write(to: url, options: .withoutOverwriting)
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.seekToEnd()
        var length = UInt32(header.count).littleEndian
        try withUnsafeBytes(of: &length) { try file.write(contentsOf: Data($0)) }
        try file.write(contentsOf: Data(SHA256.hash(data: header)))
        try file.write(contentsOf: header)
        for id in manifest.assets.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            try clips[id]?.withPCMData { try file.write(contentsOf: $0) }
        }
        try file.synchronize()
    }
}

extension ProjectStore {
    func importArchive(_ url: URL) throws -> Project {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let invalid = CocoaError(.fileReadCorruptFile)
        guard url.isFileURL, try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        func readBytes(_ count: Int) throws -> Data {
            var bytes = Data()
            while bytes.count < count {
                guard let part = try file.read(upToCount: count - bytes.count), !part.isEmpty else { throw invalid }
                bytes.append(part)
            }
            return bytes
        }
        guard try readBytes(8) == ProjectArchive.magic else { throw invalid }
        let size = try readBytes(4).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        guard size <= ProjectManifest.maxHeader else { throw invalid }
        let hash = try readBytes(32)
        let header = try readBytes(size)
        guard Data(SHA256.hash(data: header)) == hash else { throw invalid }
        let m = try ProjectManifest.decode(header)
        let length = m.assets.values.reduce(44 + size) { $0 + 8 * $1.frames }
        guard try file.seekToEnd() == UInt64(length) else { throw invalid }
        try file.seek(toOffset: UInt64(44 + size))
        var clips: [UUID: Clip] = [:]
        for (id, asset) in m.assets.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            var samples = [Float](repeating: 0, count: asset.frames * 2)
            try samples.withUnsafeMutableBytes { bytes in
                var offset = 0
                while offset < bytes.count {
                    let part = try readBytes(min(1_048_576, bytes.count - offset))
                    _ = part.copyBytes(to: UnsafeMutableRawBufferPointer(rebasing: bytes[offset...]))
                    offset += part.count
                }
            }
            let clip = Clip(samples: samples)
            guard try ProjectManifest.Asset(clip).digest == asset.digest else { throw invalid }
            clips[id] = clip
        }
        var copy = m.project
        copy.id = UUID()
        copy.modified = Date()
        try save(copy, clips: clips)
        return copy
    }
}

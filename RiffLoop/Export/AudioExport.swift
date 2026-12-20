import Foundation
import AVFoundation

enum AudioExport {
    private static let block: AVAudioFrameCount = 2048

    /// The caller owns the temporary parent directory until the share sheet closes.
    static func write(_ kind: ExportKind, project: Project, clips: [UUID: Clip]) throws -> [URL] {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        do {
            let base = dir.appendingPathComponent(filename(project.name))
            if kind == .archive {
                let url = base.appendingPathExtension("riffloop")
                try ProjectArchive.write(project, clips: clips, to: url)
                return [url]
            }
            guard !project.tracks.isEmpty, project.loopFrames > 0, project.loopFrames <= ProjectManifest.maxFrames,
                  (25...200).contains(project.speed), (8_000...192_000).contains(project.sampleRate),
                  project.tracks.count <= 8 else { throw LoopError.invalid }
            // Export an integral number of every track's cycles, including non-dividing periods.
            var cycles = 1
            for t in project.tracks {
                guard (1...16).contains(t.cycles) else { throw LoopError.invalid }
                var a = cycles, b = t.cycles
                while b != 0 { (a, b) = (b, a % b) }
                cycles *= t.cycles / a
            }
            let frames = max(1, Int((Double(cycles * project.loopFrames) * 100 / Double(project.speed)).rounded()))
            let bytes = frames * 6 * (kind == .stems ? project.tracks.count : 1)
            guard Double(frames) <= 900 * project.sampleRate, bytes < 2_147_483_648 else { throw CocoaError(.fileReadTooLarge) }
            try ProjectStore.requireSpace(at: dir, bytes: bytes)
            let skew = try measuredOffset(project)
            var mix = project
            mix.metronome = false
            if kind == .stems {
                mix.master = 1
                mix.limiter = false
                return try project.tracks.enumerated().map { index, track in
                    var stem = track
                    stem.mute = false
                    stem.solo = false
                    mix.tracks = [stem]
                    let url = dir.appendingPathComponent("0\(index + 1) - " + filename(stem.name)).appendingPathExtension("wav")
                    try render(mix, clips, frames, url, skew)
                    return url
                }
            }
            let url = base.appendingPathExtension(kind == .m4a ? "m4a" : "wav")
            try render(mix, clips, frames, url, skew)
            return [url]
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }

    private static func filename(_ name: String) -> String {
        let valid = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let safe = String(name.unicodeScalars.filter(valid.contains).prefix(48)).trimmingCharacters(in: .whitespaces)
        return safe.isEmpty ? "Riff Loop" : safe
    }

    private static func render(_ p: Project, _ clips: [UUID: Clip], _ frames: Int, _ url: URL, _ skew: Int) throws {
        let renderer = LoopRenderer(sampleRate: p.sampleRate)
        let neutral = p.speed == 100 && p.pitch == 0
        // Start on the tail of the preceding cycle to avoid time-stretch startup silence.
        let preRoll = neutral ? 0 : Int(p.sampleRate / 4)
        var sourceMix = p
        for i in sourceMix.tracks.indices { sourceMix.tracks[i].offset += preRoll }
        try renderer.update(sourceMix, clips: clips)
        renderer.play()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: p.sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block),
              let channels = buffer.floatChannelData else { throw LoopError.invalid }
        var settings: [String: Any] = [AVSampleRateKey: p.sampleRate, AVNumberOfChannelsKey: 2]
        if url.pathExtension == "m4a" {
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            settings[AVEncoderBitRateKey] = 256_000
        } else {
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 24
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsBigEndianKey] = false
            settings[AVLinearPCMIsNonInterleaved] = false
        }
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        var remaining = frames
        if neutral {
            while remaining > 0 {
                let count = min(Int(block), remaining)
                buffer.frameLength = AVAudioFrameCount(count)
                renderer.render(left: channels[0], right: channels[1], frames: count)
                try file.write(from: buffer)
                remaining -= count
            }
            return
        }

        let skip = max(0, Int((Double(preRoll) * 100 / Double(p.speed)).rounded()) + skew)
        try transform(p, renderer: renderer, frames: frames, skip: skip) { try file.write(from: $0) }
    }

    /// The time-pitch unit can report zero latency even when its analysis windows shift
    /// transients. Measure median shift in a separate offline graph, once per export.
    /// No probe samples enter the project renderer or the file writer.
    private static func measuredOffset(_ p: Project) throws -> Int {
        guard p.speed != 100 || p.pitch != 0 else { return 0 }
        let interval = Int(p.sampleRate / 5)
        let n = 5 * interval
        var pcm = [Float](repeating: 0, count: n * 2)
        for i in 0..<5 {
            let frame = i * interval + interval / 2
            pcm[2 * frame] = 0.6
            pcm[2 * frame + 1] = 0.6
        }
        let key = UUID()
        let track = Track(clipID: key, name: "", color: 0, end: n)
        let probe = Project(name: "", sampleRate: p.sampleRate, loopFrames: n, tracks: [track])
        let renderer = LoopRenderer(sampleRate: p.sampleRate)
        try renderer.update(probe, clips: [key: Clip(samples: pcm)])
        renderer.play()
        var peaks = [Float](repeating: 0, count: 5)
        var offsets = [Int](repeating: 0, count: 5)
        var cursor = 0
        try transform(p, renderer: renderer, frames: n * 100 / p.speed, skip: 0) { block in
            guard let channel = block.floatChannelData?[0] else { throw LoopError.invalid }
            for i in 0..<Int(block.frameLength) {
                let frame = cursor + i
                let index = frame * p.speed / (100 * interval)
                if abs(channel[i]) > peaks[index] {
                    peaks[index] = abs(channel[i])
                    offsets[index] = frame - (index * interval + interval / 2) * 100 / p.speed
                }
            }
            cursor += Int(block.frameLength)
        }
        return offsets.sorted()[2]
    }

    private static func transform(_ p: Project, renderer: LoopRenderer, frames: Int, skip: Int,
                                  consume: (AVAudioPCMBuffer) throws -> Void) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: p.sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block) else { throw LoopError.invalid }
        let engine = AVAudioEngine()
        let unit = AVAudioUnitTimePitch()
        unit.rate = Float(p.speed) / 100
        unit.pitch = p.pitch
        let source = AVAudioSourceNode(format: format) { _, _, n, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2, let l = buffers[0].mData, let r = buffers[1].mData else { return kAudio_ParamError }
            renderer.render(left: l.assumingMemoryBound(to: Float.self), right: r.assumingMemoryBound(to: Float.self), frames: Int(n))
            return noErr
        }
        engine.attach(source)
        engine.attach(unit)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: block)
        engine.connect(source, to: unit, format: format)
        engine.connect(unit, to: engine.mainMixerNode, format: format)
        try engine.start()
        defer { engine.stop() }
        var discard = skip
        var remaining = frames
        var retries = 0
        while remaining > 0 {
            let count = min(Int(block), discard > 0 ? discard : remaining)
            switch try engine.renderOffline(AVAudioFrameCount(count), to: buffer) {
            case .success where buffer.frameLength > 0 && buffer.frameLength <= count:
                if discard > 0 {
                    discard -= Int(buffer.frameLength)
                } else {
                    try consume(buffer)
                    remaining -= Int(buffer.frameLength)
                }
                retries = 0
            case .cannotDoInCurrentContext where retries < 8:
                retries += 1
            default:
                throw CocoaError(.fileWriteUnknown)
            }
        }
    }
}

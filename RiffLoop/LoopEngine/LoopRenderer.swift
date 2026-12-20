import Foundation
import RiffKernel

/// Buffers exposed to the kernel have stable addresses. The control thread
/// owns them until the render thread acknowledges their replacement.
final class LoopBuffer {
    let pointer: UnsafeMutablePointer<Float>
    let frames: Int
    var revision: UInt64 = 0

    init(frames: Int) {
        self.frames = frames
        pointer = .allocate(capacity: frames * 2)
        pointer.initialize(repeating: 0, count: frames * 2)
    }

    deinit { pointer.deallocate() }
}

enum LoopError: LocalizedError {
    case route, busy, capacity, transformed, invalid, unavailable
    var errorDescription: String? {
        switch self {
        case .route: return "Ljudenheten är inte tillgänglig / Audio device unavailable"
        case .busy: return "Ljudmotorn är upptagen / Audio engine busy"
        case .capacity: return "Otillräckligt inspelningsutrymme / Not enough recording space"
        case .transformed: return "Återställ hastighet och tonhöjd / Reset speed and pitch to record"
        case .invalid: return "Ogiltigt spår / Invalid track"
        case .unavailable: return "Starta ljudmotorn / Start audio engine"
        }
    }
}

/// One renderer per live engine or offline export. All calls except render
/// and rl_input belong to one serial control thread.
final class LoopRenderer {
    let kernel: OpaquePointer
    private var revision: UInt64 = 0
    private var cache: [UUID: LoopBuffer] = [:]
    private var takes: [UInt64: LoopBuffer] = [:]
    private var serial: UInt64 = 0
    private var active: UInt64?
    private var delivered = false

    init(sampleRate: Double) {
        kernel = rl_create(sampleRate)!
    }
    deinit { rl_destroy(kernel) }

    func update(_ project: Project, clips: [UUID: Clip], monitoring: Bool = false) throws {
        guard project.tracks.count <= Int(RL_SLOTS), project.loopFrames >= 0,
              project.loopFrames <= 33_554_432 else { throw LoopError.invalid }
        var mix = RLMix()
        mix.length = Int64(project.loopFrames)
        mix.count = Int32(project.tracks.count)
        mix.bpm = project.bpm * Double(project.denominator) / 4
        mix.beats = Int32(clamping: project.beats)
        mix.crossfade = Int32(clamping: Int(project.sampleRate * project.crossfadeMS / 1_000))
        mix.click = project.metronome
        mix.accent = project.accent
        mix.clickVolume = project.clickVolume
        mix.volume = project.master
        mix.limiter = project.limiter
        mix.monitor = monitoring
        let solo = project.tracks.contains(where: { $0.solo })
        let next = revision + 1
        try withUnsafeMutableBytes(of: &mix.tracks) { bytes in
            let voices = bytes.bindMemory(to: RLVoice.self)
            for (i, track) in project.tracks.enumerated() {
                guard let clip = clips[track.clipID], track.start >= 0,
                      track.start < track.end, track.end <= clip.frames,
                      (1...16).contains(track.cycles), project.loopFrames > 0 else {
                    throw LoopError.invalid
                }
                let storage: LoopBuffer
                if let existing = cache[track.clipID] {
                    guard existing.frames == clip.frames else { throw LoopError.invalid }
                    storage = existing
                } else {
                    storage = LoopBuffer(frames: clip.frames)
                    clip.samples.withUnsafeBufferPointer {
                        storage.pointer.update(from: $0.baseAddress!, count: clip.frames * 2)
                    }
                    cache[track.clipID] = storage
                }
                storage.revision = next
                voices[i] = RLVoice(
                    pcm: UnsafePointer(storage.pointer), frames: Int64(clip.frames),
                    period: Int64(track.cycles * project.loopFrames),
                    start: Int64(track.start), end: Int64(track.end), offset: Int64(track.offset),
                    fadeIn: Int64(track.fadeIn), fadeOut: Int64(track.fadeOut),
                    gain: track.mute || (solo && !track.solo) ? 0 : track.volume, pan: track.pan
                )
            }
        }
        guard rl_mix(kernel, &mix, next, delivered) else { throw LoopError.busy }
        revision = next
        if delivered {
            active = nil
            delivered = false
        }
    }

    func play() { rl_play(kernel) }
    func stop() { rl_stop(kernel) }
    func pause() { rl_pause(kernel) }
    func finish() { rl_finish(kernel) }
    func cancel() {
        if rl_cancel(kernel) {
            active = nil
            delivered = false
        }
    }

    func begin(frames: Int, latency: Int, beats: Int, quantize: Bool, cycles: Int) throws {
        guard active == nil else { throw LoopError.busy }
        guard (1...33_554_432).contains(frames), (0...16).contains(cycles),
              (0...256).contains(beats) else { throw LoopError.invalid }
        let storage = LoopBuffer(frames: frames)
        serial += 1
        guard rl_begin(kernel, storage.pointer, Int64(frames), Int32(clamping: latency),
                       Int32(clamping: beats), quantize, Int32(clamping: cycles), serial)
        else { throw LoopError.busy }
        active = serial
        takes[serial] = storage
    }

    func read() -> RLReadout {
        let value = rl_read(kernel)
        if let active, active <= value.released {
            self.active = nil
            delivered = false
        }
        if cache.values.contains(where: { $0.revision < value.revision }) {
            cache = cache.filter { $0.value.revision >= value.revision }
        }
        if takes.keys.contains(where: { $0 <= value.released }) {
            takes = takes.filter { $0.key > value.released }
        }
        return value
    }

    func completed(_ status: RLReadout) -> (Clip, Int)? {
        guard !delivered, status.finished, status.token == active, let buffer = takes[status.token] else {
            return nil
        }
        delivered = true
        // Preserve the original linear capture. Timing is non-destructive
        // track metadata: the seam stays at the recorded endpoints.
        let pcm = Array(UnsafeBufferPointer(start: buffer.pointer, count: Int(status.recorded) * 2))
        return (Clip(samples: pcm), Int(status.cycles))
    }

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        rl_render(kernel, left, right, Int32(frames))
    }
}

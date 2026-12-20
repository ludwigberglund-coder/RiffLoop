import Foundation
import RiffKernel

// Test-only device: send deterministic mic samples directly into the real render kernel.
@MainActor final class Device: StudioAudio {
    var onTake: ((Clip, Int) -> Void)?
    var onInterruption: ((String) -> Void)?
    var takeOffset = 0
    var latencyMS = 0.0
    var hardwareRate = 48000.0
    var engine = LoopRenderer(sampleRate: 48000)
    var bars = 0
    var rateChanges = 0
    var active = false

    func configure(_ preferences: Preferences, sampleRate: Double) throws {
        engine = LoopRenderer(sampleRate: sampleRate)
        rateChanges += 1
        active = true
    }
    func sync(_ project: Project, clips: [UUID: Clip]) throws {
        try engine.update(project, clips: clips)
        bars = project.loopFrames
    }
    func record(cycles: Int, maxFrames: Int) throws {
        try engine.begin(frames: min(bars == 0 ? 24000 : bars * 2, maxFrames),
                         latency: 0, beats: 0, quantize: false, cycles: cycles)
    }
    func play() { engine.play() }
    func pause() { engine.pause() }
    func stop() { engine.stop() }
    func cancel() { engine.cancel() }
    func finish() { engine.finish() }
    func shutdown() {
        if active { engine.stop(); _ = process(0); _ = poll() }
        active = false
    }
    func poll() -> AudioSnapshot {
        let s = engine.read()
        if let (clip, passes) = engine.completed(s) {
            takeOffset = Int(s.offset)
            onTake?(clip, passes)
        }
        let states: [Transport] = [s.length == 0 ? .ready : .stopped, .playing, .paused, .counting, .recording, .overdubbing]
        return AudioSnapshot(state: states[Int(s.state)], frame: Int(s.cursor))
    }
    @discardableResult func process(_ count: Int, pulse: Float = 0) -> [Float] {
        var signal = [Float](repeating: 0, count: max(count, 1))
        signal[0] = pulse
        rl_input(engine.kernel, signal, signal, Int32(count))
        var l = signal, r = signal
        engine.render(left: &l, right: &r, frames: count)
        return l
    }
}

@main struct Integration {
    @MainActor static func main() async throws {
        let suite = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = ProjectStore(root: root)
        let device = Device()
        let m = StudioModel(store: store, defaults: defaults, engine: device)
        @MainActor func waitForSave() async throws {
            for _ in 0..<500 {
                if !m.busy && m.saved { return }
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            fatalError(m.message ?? "Transaction timeout")
        }
        m.start()
        try await waitForSave()
        let first = m.project.id
        m.project.crossfadeMS = 0
        m.beginTake()
        precondition(m.state == .recording)
        device.process(12000, pulse: 0.5)
        m.record()
        let returned = device.process(1000)
        m.tick()
        precondition(returned[0] > 0.3 && m.project.loopFrames == 12000 && m.state == .playing)
        m.beginTake()
        device.process(12000, pulse: 0.7)
        m.record()
        device.process(10)
        m.tick()
        precondition(m.project.tracks.count == 2 && m.project.tracks[1].offset == 1000)
        let original = m.project.tracks[1]
        m.armed = original.id
        m.beginTake()
        device.process(100, pulse: 0.4)
        m.project.metronome = true
        m.project.speed = 130
        precondition(m.project.speed == 100)
        device.onInterruption?("Route changed")
        precondition(m.state == .stopped && device.rateChanges == 1 && m.project.tracks[1].clipID != original.clipID)
        m.message = nil
        m.project.metronome = false
        m.undo()
        m.undo()
        precondition(m.project.tracks[1].clipID == original.clipID)
        m.redo()
        m.redo()
        precondition(m.frames(m.project.tracks[1]) == 100)
        m.deleteTrack(original.id)
        m.undo()
        precondition(m.project.tracks.count == 2)
        m.duplicateTrack(original.id)
        m.moveTrack(original.id, by: -1)
        precondition(m.project.tracks[0].id == original.id && m.project.tracks.count == 3)
        m.project.tracks[0].volume = 0.3
        m.project.tracks[0].offset = -5
        m.resetTrack(original.id)
        precondition(m.project.tracks[0].offset == 1010)
        m.rename(first, to: "Integration")
        m.newProject()
        try await waitForSave()
        precondition(m.project.id != first && m.projects.count == 2)
        m.open(first)
        try await waitForSave()
        precondition(m.project.name == "Integration" && m.project.tracks[0].volume == 0.3)
        m.export(.archive)
        try await waitForSave()
        let url = m.share!.urls[0]
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        m.loadArchive(url)
        try await waitForSave()
        precondition(m.project.id != first && m.project.tracks.count == 3)
        m.delete(m.project.id)
        try await waitForSave()
        precondition(m.projects.count == 2)
        m.favorite(first)
        try await waitForSave()
        let loaded = try store.load(first)
        precondition(loaded.0.favorite)
        m.duplicate(first)
        try await waitForSave()
        precondition(m.projects.count == 3)
        print("PASS • capture → immediate loop → overdub → interruption → undo/redo → edit → switch → export → import → library")
    }
}

import AVFoundation
import RiffKernel

struct AudioSnapshot {
    var state: Transport = .ready
    var frame = 0
    var input: Float = 0
    var left: Float = 0
    var right: Float = 0
    var levels: [Float] = []
    var remaining = 0
    var beat = 0
    var dropouts: UInt32 = 0
}

private enum AudioEndpoints {
    // Construct the blocks off the main actor. The closures retain the
    // renderer for the lifetime of AVAudioEngine's render resources.
    static func source(_ renderer: LoopRenderer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, count, data in
            let out = UnsafeMutableAudioBufferListPointer(data)
            guard out.count == 2, let left = out[0].mData, let right = out[1].mData else {
                return kAudio_ParamError
            }
            rl_render(renderer.kernel, left.assumingMemoryBound(to: Float.self),
                      right.assumingMemoryBound(to: Float.self), Int32(count))
            return noErr
        }
    }

    static func sink(_ renderer: LoopRenderer, stereo: Bool) -> AVAudioSinkNode {
        AVAudioSinkNode { _, count, data in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: data))
            guard !buffers.isEmpty, let left = buffers[0].mData else { return kAudio_ParamError }
            let right = stereo && buffers.count > 1 ? buffers[1].mData ?? left : left
            rl_input(renderer.kernel, left.assumingMemoryBound(to: Float.self),
                     right.assumingMemoryBound(to: Float.self), Int32(count))
            return noErr
        }
    }
}

@MainActor
final class LoopAudio {
    var onInterruption: ((String) -> Void)?
    var onTake: ((Clip, Int) -> Void)?
    private(set) var takeOffset = 0
    private(set) var latencyMS = 0.0
    private(set) var hardwareRate = 0.0
    private var engine: AVAudioEngine?
    private var processor: AVAudioUnitTimePitch?
    private var renderer: LoopRenderer?
    private var preferences = Preferences()
    private var project = Project(name: "")
    private var observers: [NSObjectProtocol] = []
    private var safeMonitoring = false
    private var inputEnabled = false

    func configure(_ preferences: Preferences, sampleRate: Double) throws {
        shutdown()
        self.preferences = preferences
        let engine = AVAudioEngine()
        let renderer = LoopRenderer(sampleRate: sampleRate)
        let pitch = AVAudioUnitTimePitch()
        pitch.bypass = true
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        inputEnabled = AVAudioApplication.shared.recordPermission == .granted
        let route = try AudioRoute.activate(preferences, input: inputEnabled)
        hardwareRate = route.rate
        safeMonitoring = route.safeMonitoring
        latencyMS = (session.outputLatency + session.inputLatency + session.ioBufferDuration) * 1_000
        #else
        hardwareRate = sampleRate
        inputEnabled = false
        #endif

        if inputEnabled {
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0,
                  format.commonFormat == .pcmFormatFloat32, !format.isInterleaved else {
                throw LoopError.route
            }
            rl_inputRate(renderer.kernel, format.sampleRate)
            let sink = AudioEndpoints.sink(renderer, stereo: preferences.stereo)
            engine.attach(sink)
            engine.connect(input, to: sink, format: format)
        }

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              engine.outputNode.inputFormat(forBus: 0).sampleRate > 0 else { throw LoopError.route }
        let source = AudioEndpoints.source(renderer, format: format)
        engine.attach(source)
        engine.attach(pitch)
        engine.connect(source, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()
        self.engine = engine
        self.renderer = renderer
        processor = pitch
        #if os(iOS)
        observeRoute(route, engine: engine)
        #endif
    }

    func sync(_ project: Project, clips: [UUID: Clip]) throws {
        guard let renderer else { throw LoopError.unavailable }
        let neutral = project.speed == 100 && project.pitch == 0
        try renderer.update(project, clips: clips,
                            monitoring: neutral && inputEnabled && safeMonitoring && preferences.monitoring)
        self.project = project
        if let processor {
            let speed = Float(project.speed) / 100
            if processor.rate != speed { processor.rate = speed }
            if processor.pitch != project.pitch { processor.pitch = project.pitch }
            if processor.bypass != neutral { processor.bypass = neutral }
        }
    }

    func record(cycles: Int, maxFrames: Int) throws {
        guard let renderer, inputEnabled else { throw LoopError.route }
        guard project.speed == 100, project.pitch == 0 else { throw LoopError.transformed }
        let length = project.loopFrames
        var capacity = min(maxFrames, Int(90 * project.sampleRate))
        if length > 0 {
            let passes = min(16, capacity / length)
            guard passes > 0, cycles <= passes, cycles >= 0 else { throw LoopError.capacity }
            capacity = (cycles == 0 ? passes : cycles) * length
        }
        guard capacity > 0 else { throw LoopError.capacity }
        let ms = preferences.latencyMS + (preferences.autoLatency ? latencyMS : 0)
        let latency = Int((ms * project.sampleRate / 1_000).rounded())
        try renderer.begin(frames: capacity, latency: latency, beats: project.countIn * project.beats,
                           quantize: project.quantize, cycles: length == 0 ? 0 : cycles)
    }

    func finish() { renderer?.finish() }
    func cancel() { renderer?.cancel() }
    func play() { renderer?.play() }
    func pause() { renderer?.pause() }
    func stop() { renderer?.stop() }

    func poll() -> AudioSnapshot {
        guard let renderer else { return AudioSnapshot() }
        var status = renderer.read()
        let state: Transport
        switch status.state {
        case 1: state = .playing
        case 2: state = .paused
        case 3: state = .counting
        case 4: state = .recording
        case 5: state = .overdubbing
        default: state = status.length == 0 ? .ready : .stopped
        }
        let levels = withUnsafeBytes(of: &status.peaks) {
            Array($0.bindMemory(to: Float.self).prefix(project.tracks.count))
        }
        if let (clip, cycles) = renderer.completed(status) {
            takeOffset = Int(status.offset)
            onTake?(clip, cycles)
        }
        return AudioSnapshot(state: state, frame: Int(status.cursor), input: status.input,
                             left: status.left, right: status.right, levels: levels,
                             remaining: Int(status.remaining), beat: Int(status.beat), dropouts: status.dropouts)
    }

    func shutdown() {
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
        engine?.stop()
        if let renderer {
            // Callback is now quiescent. Drain transport commands without
            // rendering another sample to preserve a partial interrupted take.
            renderer.stop()
            var l: Float = 0, r: Float = 0
            renderer.render(left: &l, right: &r, frames: 0)
            _ = poll()
        }
        #if os(iOS)
        if engine != nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
        #endif
        engine = nil
        renderer = nil
        processor = nil
        inputEnabled = false
    }

    #if os(iOS)
    private func observeRoute(_ route: AudioRoute, engine: AVAudioEngine) {
        let notifications: [Notification.Name] = [
            AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
            AVAudioSession.mediaServicesWereResetNotification, .AVAudioEngineConfigurationChange
        ]
        for name in notifications {
            let object = name == .AVAudioEngineConfigurationChange ? engine : nil
            let observer = NotificationCenter.default.addObserver(forName: name, object: object,
                                                                  queue: .main) { [weak self, weak engine] note in
                if name == AVAudioSession.interruptionNotification,
                   let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   type != AVAudioSession.InterruptionType.began.rawValue { return }
                Task { @MainActor in
                    guard let self, let engine, engine === self.engine else { return }
                    if name == AVAudioSession.routeChangeNotification,
                       route == AudioRoute(.sharedInstance()), engine.isRunning { return }
                    let message = self.preferences.english
                        ? "Audio interrupted or device changed. Press play or record to reconnect."
                        : "Ljudavbrott eller enhetsbyte. Tryck på spela eller spela in för att återansluta."
                    self.shutdown()
                    self.onInterruption?(message)
                }
            }
            observers.append(observer)
        }
    }
    #endif
}

import Foundation
import Combine
#if os(iOS)
import UIKit
import AVFAudio
#endif

struct ShareFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

@MainActor
final class StudioModel: ObservableObject {
    @Published var project: Project {
        didSet {
            guard !applying, project != oldValue else { return }
            if isCapturing {
                var allowed = oldValue
                allowed.metronome = project.metronome
                if allowed != project { assign(allowed) }
                guard allowed != oldValue else { return }
            }
            history.record(oldValue, continuous: oldValue.tracks.map(\.id) == project.tracks.map(\.id))
            changed()
        }
    }
    @Published var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            defaults.set(try? JSONEncoder().encode(preferences), forKey: "settings")
            updateDisplay()
            if oldValue.sampleRate != preferences.sampleRate, project.tracks.isEmpty {
                project.sampleRate = preferences.sampleRate
            }
            if oldValue.sampleRate != preferences.sampleRate || oldValue.bufferFrames != preferences.bufferFrames ||
                oldValue.stereo != preferences.stereo || oldValue.monitoring != preferences.monitoring ||
                oldValue.autoLatency != preferences.autoLatency || oldValue.latencyMS != preferences.latencyMS {
                shutdown()
                if !suppressRestart && (preferences.monitoring || project.metronome) { prepare() }
            }
            refreshDevices()
        }
    }
    @Published var state: Transport = .ready
    @Published var frame = 0
    @Published var input: Float = 0
    @Published var left: Float = 0
    @Published var right: Float = 0
    @Published var levels: [Float] = []
    @Published var remaining = 0
    @Published var beat = 0
    @Published var projects: [Project] = []
    @Published var saved = true
    @Published var busy = false
    @Published var armed: UUID?
    @Published var cycles = 0
    @Published var freeBytes: Int64 = 0
    @Published var route = ""
    @Published var warning = ""
    @Published var inputs: [String] = []
    @Published var selectedInput = ""
    @Published var gain: Float = 0
    @Published var canSetGain = false
    @Published var measuredLatency: Double = 0
    @Published var hardwareRate: Double = 0
    @Published var message: String?
    @Published var share: ShareFiles?
    @Published var importing = false
    private(set) var clips = [UUID: Clip]()
    private var history = SessionHistory()
    private var taps = TapClock()
    private var applying = false
    private var shuttingDown = false
    private var configured = false
    private var runningClock: Timer?
    private var stopAfterTake = false
    private var recordingTarget: UUID?
    private var isCapturing: Bool { [.recording, .overdubbing, .counting].contains(state) }
    var canUndo: Bool { !history.past.isEmpty }
    var canRedo: Bool { !history.future.isEmpty }

    private let audio: StudioAudio
    private var lastDropouts: UInt32 = 0
    @Published var dropoutWarning = false
    private var suppressRestart = false
    let defaults: UserDefaults
    let store: ProjectStore
    let disk = DispatchQueue(label: "RiffLoop.store", qos: .userInitiated)
    var saveTask: Task<Void, Never>?
    var revision = 0
    private var started = false
    private var active = true

    init(store: ProjectStore = ProjectStore(), defaults: UserDefaults = .standard,
         engine: StudioAudio? = nil) {
        audio = engine ?? LoopAudio()
        self.defaults = defaults
        self.store = store
        var prefs = defaults.data(forKey: "settings").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        // Never start monitoring automatically after a relaunch.
        prefs.monitoring = false
        preferences = prefs
        project = Project(name: prefs.english ? "My riff" : "Mitt riff", sampleRate: prefs.sampleRate)
        audio.onTake = { [weak self] clip, cycles in self?.accept(clip, cycles: cycles) }
        audio.onInterruption = { [weak self] detail in
            guard let self else { return }
            self.shutdown()
            self.suppressRestart = true
            self.preferences.monitoring = false
            self.suppressRestart = false
            self.refreshDevices()
            self.message = detail
        }
    }

    func t(_ sv: String, _ en: String) -> String { preferences.english ? en : sv }

    func start() {
        guard !started else { return }
        started = true
        refreshDevices()
        restore()
    }

    func setActive(_ value: Bool) {
        active = value
        updateDisplay()
        if value { refreshDevices() }
        else {
            // Complete the take on the audio thread before releasing the session.
            if isCapturing {
                if state == .counting { audio.cancel() }
                else { audio.finish() }
            }
            Task {
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !active else { return }
                if configured { tick() }
                shutdown()
                preferences.monitoring = false
                flush()
            }
        }
    }

    private func updateDisplay() {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = active && preferences.keepAwake
        #endif
    }

    func install(_ value: Project, clips data: [UUID: Clip], saved: Bool) {
        shutdown()
        saveTask?.cancel()
        revision += 1
        history = SessionHistory()
        taps = TapClock()
        armed = nil
        cycles = 0
        dropoutWarning = false
        self.clips = data
        assign(value)
        state = value.tracks.isEmpty ? .ready : .stopped
        self.saved = saved
        defaults.set(value.id.uuidString, forKey: "current")
        updateList()
        if !saved { flush() }
    }

    private func assign(_ value: Project) {
        applying = true
        project = value
        applying = false
    }

    func commit(_ value: Project) {
        guard value != project, !isCapturing else { return }
        history.record(project, continuous: false)
        assign(value)
        changed()
    }

    private func changed(immediate: Bool = false) {
        if let armed, !project.tracks.contains(where: { $0.id == armed }) { self.armed = nil }
        history.prune(current: project, clips: &clips)
        if project.tracks.isEmpty && !isCapturing {
            if state != .ready { audio.stop() }
            state = .ready
            frame = 0
        } else if state == .ready && !project.tracks.isEmpty { state = .stopped }
        if configured {
            do { try audio.sync(project, clips: clips) }
            catch { shutdown(); message = error.localizedDescription }
        } else if project.metronome && active && !shuttingDown { prepare() }
        scheduleSave(immediate: immediate)
    }

    func undo() {
        guard !isCapturing, let prior = history.undo(project) else { return }
        assign(prior)
        changed()
    }
    func redo() {
        guard !isCapturing, let next = history.redo(project) else { return }
        assign(next)
        changed()
    }
    func clear() {
        var next = project
        next.tracks = []
        next.loopFrames = 0
        next.key = ""
        next.keyConfident = false
        next.bpmConfident = false
        next.speed = 100
        next.semitones = 0
        next.cents = 0
        commit(next)
    }
    func frames(_ track: Track) -> Int { clips[track.clipID]?.frames ?? 0 }
    func duplicateTrack(_ id: UUID) {
        guard var track = project.tracks.first(where: { $0.id == id }) else { return }
        guard project.tracks.count < 8 else { show(.tracks); return }
        track.id = UUID()
        track.name = String(track.name.prefix(60)) + " 2"
        track.color = project.tracks.count
        var next = project
        next.tracks.append(track)
        commit(next)
    }
    func deleteTrack(_ id: UUID) {
        var next = project
        next.tracks.removeAll { $0.id == id }
        if next.tracks.isEmpty { clear() } else { commit(next) }
    }
    func resetTrack(_ id: UUID) {
        guard let i = project.tracks.firstIndex(where: { $0.id == id }) else { return }
        var next = project
        var track = next.tracks[i]
        track.start = 0
        track.end = frames(track)
        track.fadeIn = 0
        track.fadeOut = 0
        track.offset = track.originalOffset ?? 0
        next.tracks[i] = track
        commit(next)
    }
    func moveTrack(_ id: UUID, by step: Int) {
        guard let i = project.tracks.firstIndex(where: { $0.id == id }),
              project.tracks.indices.contains(i + step) else { return }
        var next = project
        next.tracks.swapAt(i, i + step)
        commit(next)
    }
    func setLoopFrames(_ frames: Int) {
        guard !project.tracks.isEmpty, (1...33_554_432).contains(frames) else { return }
        project.loopFrames = frames
    }
    func tapTempo() {
        if let bpm = taps.tap(at: ProcessInfo.processInfo.systemUptime) {
            var next = project
            next.bpm = bpm
            next.bpmConfident = true
            project = next
        }
    }

    private func show(_ error: RecordingPolicy.Failure) {
        switch error {
        case .permission:
            message = t("Tillåt mikrofonen i Inställningar → Integritet och säkerhet → Mikrofon.",
                        "Allow access in Settings → Privacy & Security → Microphone.")
        case .transformed:
            message = t("Återställ till 100 % och noll tonförskjutning för att spela in.",
                        "Reset speed to 100% and pitch to zero to record.")
        case .tracks: message = t("Åtta spår är max. Välj ett spår att ersätta.", "Eight tracks maximum. Arm a track to replace it.")
        case .disk: message = t("Frigör utrymme före inspelning.", "Free up space before recording.")
        case .capacity: message = t("Välj färre varv eller ett nytt projekt. Max 90 s per tagning och 256 MiB per projekt.",
                                    "Choose fewer cycles or a new project. Max 90 s per take and 256 MiB per project.")
        }
    }

    func record() {
        guard !busy else { return }
        feedback()
        switch state {
        case .stopped, .paused: playPause()
        case .recording, .overdubbing: audio.finish()
        case .counting: audio.cancel()
        case .ready, .playing:
            #if os(iOS)
            switch AVAudioApplication.shared.recordPermission {
            case .granted: beginTake()
            case .undetermined:
                busy = true
                AVAudioApplication.requestRecordPermission { [weak self] allowed in
                    Task { @MainActor in
                        guard let self else { return }
                        self.busy = false
                        guard allowed else { self.show(.permission); return }
                        let playing = self.state == .playing
                        self.shutdown()
                        if playing { self.playPause() }
                        self.beginTake()
                    }
                }
            default: show(.permission)
            }
            #else
            show(.permission)
            #endif
        }
    }

    func beginTake() {
        refreshSpace()
        let passes = project.tracks.isEmpty ? 0 : cycles
        do {
            let capacity = try RecordingPolicy.budget(project: project, clips: clips, armed: armed,
                                                      cycles: passes, freeBytes: freeBytes, allowed: true)
            guard prepare() else { return }
            dropoutWarning = false
            recordingTarget = armed
            stopAfterTake = false
            try audio.record(cycles: passes, maxFrames: capacity)
            state = project.countIn > 0 || (project.quantize && project.loopFrames > 0)
                ? .counting : (project.tracks.isEmpty ? .recording : .overdubbing)
        } catch let failure as RecordingPolicy.Failure { show(failure) }
        catch { message = error.localizedDescription }
    }

    private func accept(_ clip: Clip, cycles: Int) {
        guard clip.frames > 0 else { audio.cancel(); return }
        var next = project
        let first = next.tracks.isEmpty
        let index = next.tracks.firstIndex { $0.id == recordingTarget }
        let number = next.tracks.count + 1
        let key = UUID()
        clips[key] = clip
        var track = Track(clipID: key, name: t("Spår ", "Track ") + String(number),
                          color: number - 1, end: clip.frames, offset: audio.takeOffset,
                          originalOffset: audio.takeOffset, cycles: cycles,
                          waveform: Analyzer.waveform(clip))
        if let index {
            let original = next.tracks[index]
            track.id = original.id
            track.name = original.name
            track.color = original.color
            track.volume = original.volume
            track.pan = original.pan
            track.solo = original.solo
            next.tracks[index] = track
        } else { next.tracks.append(track) }
        if first { next.loopFrames = clip.frames }
        armed = nil
        recordingTarget = nil
        history.record(project, continuous: false)
        assign(next)
        state = .playing
        changed(immediate: true)
        if stopAfterTake { audio.stop(); stopAfterTake = false }
        if first {
            let rate = next.sampleRate
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let result = Analyzer.analyze(clip, sampleRate: rate)
                DispatchQueue.main.async {
                    guard let self, !self.busy, self.project.tracks.first?.clipID == key, !self.isCapturing else { return }
                    var edited = self.project
                    if !edited.bpmConfident && !edited.metronome && edited.countIn == 0 {
                        edited.bpm = result.bpm
                        edited.bpmConfident = result.bpmConfident
                    }
                    if edited.key.isEmpty {
                        edited.key = result.key
                        edited.keyConfident = result.keyConfident
                    }
                    self.assign(edited)
                    self.changed()
                }
            }
        }
    }

    func playPause() {
        guard !busy, !project.tracks.isEmpty, !isCapturing else { return }
        if state == .playing { audio.pause(); state = .paused }
        else if prepare() { audio.play(); state = .playing }
    }

    func stop() {
        feedback()
        if state == .recording || state == .overdubbing {
            stopAfterTake = true
            audio.stop()
        } else {
            if state == .counting { audio.cancel() }
            audio.stop()
            state = project.tracks.isEmpty ? .ready : .stopped
            frame = 0
        }
    }

    @discardableResult private func prepare() -> Bool {
        guard active, !shuttingDown else { return false }
        guard !configured else { return true }
        do {
            try audio.configure(preferences, sampleRate: project.sampleRate)
            try audio.sync(project, clips: clips)
            lastDropouts = 0
            configured = true
            measuredLatency = audio.latencyMS
            hardwareRate = audio.hardwareRate
            refreshDevices()
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            runningClock = timer
            return true
        } catch { shutdown(); message = error.localizedDescription; return false }
    }

    func tick() {
        let s = audio.poll()
        guard configured else { return }
        if s.dropouts > lastDropouts && isCapturing { dropoutWarning = true }
        lastDropouts = s.dropouts
        if state != s.state { state = s.state }
        if frame != s.frame { frame = s.frame }
        if input != s.input { input = s.input }
        if left != s.left { left = s.left }
        if right != s.right { right = s.right }
        if levels != s.levels { levels = s.levels }
        if remaining != s.remaining { remaining = s.remaining }
        if beat != s.beat { beat = s.beat }
    }

    private func shutdown() {
        guard !shuttingDown else { return }
        shuttingDown = true
        defer { shuttingDown = false }
        runningClock?.invalidate()
        runningClock = nil
        configured = false
        audio.shutdown()
        state = project.tracks.isEmpty ? .ready : .stopped
        frame = 0
        left = 0
        right = 0
        input = 0
        levels = []
        remaining = 0
    }

    func enableInput() {
        #if os(iOS)
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self, self.active else { return }
                guard granted else { self.show(.permission); return }
                self.shutdown()
                self.prepare()
            }
        }
        #endif
    }

    func monitor(_ enabled: Bool) {
        #if os(iOS)
        if enabled {
            guard AVAudioApplication.shared.recordPermission == .granted else {
                enableInput()
                return
            }
            guard AudioRoute(.sharedInstance()).safeMonitoring else {
                message = t("Anslut hörlurar eller ljudkort för medhörning.", "Connect headphones or an interface for monitoring.")
                return
            }
            guard project.speed == 100, project.pitch == 0 else { show(.transformed); return }
        }
        #endif
        preferences.monitoring = enabled
    }

    private func feedback() {
        #if os(iOS)
        if preferences.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        #endif
    }
}

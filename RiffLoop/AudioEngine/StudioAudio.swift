import Foundation

/// Control-thread interface. No UI, file or permission work is done on the render thread.
@MainActor protocol StudioAudio: AnyObject {
    var onTake: ((Clip, Int) -> Void)? { get set }
    var onInterruption: ((String) -> Void)? { get set }
    var takeOffset: Int { get }
    var latencyMS: Double { get }
    var hardwareRate: Double { get }
    func configure(_ preferences: Preferences, sampleRate: Double) throws
    func sync(_ project: Project, clips: [UUID: Clip]) throws
    func record(cycles: Int, maxFrames: Int) throws
    func play()
    func pause()
    func stop()
    func finish()
    func cancel()
    func shutdown()
    func poll() -> AudioSnapshot
}

extension LoopAudio: StudioAudio {}

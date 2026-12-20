import Foundation

/// Immutable interleaved stereo at the project sample rate.
struct Clip: Sendable {
    let samples: [Float]
    var frames: Int { samples.count / 2 }
}

struct Track: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var clipID: UUID
    var name: String
    var color: Int
    var volume: Float = 0.8
    var pan: Float = 0
    var mute = false
    var solo = false
    var start = 0
    var end: Int // exclusive source frame
    var offset = 0 // signed delay in frames
    var originalOffset: Int? = nil
    var fadeIn = 0 // frames
    var fadeOut = 0
    var cycles = 1 // repeat after this many master loops
    var waveform: [Float] = []
}

struct Project: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var modified = Date()
    var favorite = false
    var sampleRate: Double = 48000
    var loopFrames = 0
    var tracks: [Track] = []
    var bpm: Double = 120
    var bpmConfident = false
    var key: String = "" // C, C#m etc
    var keyConfident = false
    var speed = 100 // percent
    var semitones = 0
    var cents = 0
    var beats = 4
    var denominator = 4
    var metronome = false
    var clickVolume: Float = 0.45
    var accent = true
    var countIn = 0 // bars
    var quantize = false // overdub to next loop
    var crossfadeMS: Double = 3
    var master: Float = 0.9
    var limiter = true
    var duration: Double { Double(loopFrames) / sampleRate }
    var currentBPM: Double { bpm * Double(speed) / 100 }
    var pitch: Float { Float(semitones * 100 + cents) }
}

enum Transport: String, Sendable {
    case ready, counting, recording, playing, overdubbing, paused, stopped
}

struct Preferences: Codable, Equatable, Sendable {
    var english = Locale.preferredLanguages.first?.hasPrefix("sv") != true
    var haptics = true
    var keepAwake = true
    var sampleRate: Double = 48000
    var bufferFrames = 128
    var stereo = true
    var monitoring = false
    var latencyMS: Double = 0 // additional input compensation
    var autoLatency = true
}

enum ExportKind: CaseIterable, Sendable {
    case wav, m4a, stems, archive
}

import Foundation
import AVFoundation

private func check(_ condition: @autoclosure () throws -> Bool, _ label: String) throws {
    let ok = try condition()
    if !ok { fatalError("FAIL: \(label)") }
    print("ok • \(label)")
}

private func mustFail(_ label: String, _ operation: () throws -> Void) {
    do { try operation(); fatalError("FAIL: \(label)") } catch { print("ok • \(label)") }
}

private func signal(_ frequencies: [Double]) -> Clip {
    var values: [Float] = []
    for i in 0..<96_000 {
        let t = Double(i) * 2 * Double.pi / 48_000
        let v = frequencies.reduce(0.0) { $0 + 0.1 * sin($1 * t) }
        values.append(Float(v))
        values.append(Float(v))
    }
    return Clip(samples: values)
}

private func read(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: buffer)
    return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

private func zeroCrossingHz(_ samples: [Float]) -> Double {
    let a = samples.count / 4
    let b = samples.count - a
    var crossings = 0
    for i in a..<b where samples[i] > 0 && samples[i-1] <= 0 { crossings += 1 }
    return Double(crossings) * 48_000 / Double(b-a)
}

setbuf(stdout, nil)

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
var outputs = Set<URL>()
defer {
    try? fm.removeItem(at: root)
    for dir in outputs { try? fm.removeItem(at: dir) }
}
func export(_ kind: ExportKind, _ project: Project, _ clips: [UUID: Clip]) throws -> [URL] {
    let urls = try AudioExport.write(kind, project: project, clips: clips)
    for url in urls { outputs.insert(url.deletingLastPathComponent()) }
    return urls
}

var pcm = [Float](repeating: 0, count: 48_000 * 4 * 2)
for i in stride(from: 512, to: pcm.count, by: 48_000) {
    pcm[i] = 0.5
    pcm[i+1] = -0.5
}
let clip = Clip(samples: pcm)
let silent = Clip(samples: [Float](repeating: 0, count: 96_000))
let wave = Analyzer.waveform(clip)
try check(wave.count == 2048 && wave.max() == 0.5 && wave.min() == 0, "Stereo peaks on opposing phase impulses")
let tempo = Analyzer.analyze(clip, sampleRate: 48_000)
try check(tempo.bpm == 120 && tempo.bpmConfident, "120 BPM impulse train")
let quiet = Analyzer.analyze(silent, sampleRate: 48_000)
try check(!quiet.bpmConfident && !quiet.keyConfident && quiet.key == "", "Silence is uncertain")
var seed: UInt32 = 125
let noise = (0..<192_000).map { _ -> Float in
    seed = seed &* 1_664_525 &+ 1_013_904_223
    return Float(seed) / Float(UInt32.max) - 0.5
}
let unpitched = Analyzer.analyze(Clip(samples: noise), sampleRate: 48_000)
try check(!unpitched.keyConfident && !unpitched.bpmConfident, "Stationary noise is uncertain")
let major = Analyzer.analyze(signal([261.63, 329.63, 392]), sampleRate: 48_000)
let minor = Analyzer.analyze(signal([220, 261.63, 329.63]), sampleRate: 48_000)
try check(major.key == "C" && minor.key == "Am", "Isolated major/minor test tones")

let store = ProjectStore(root: root)
let id = UUID()
let clips = [id: clip]
let track = Track(clipID: id, name: "test", color: 2, volume: 1, end: clip.frames, waveform: wave)
var p = Project(name: "../test:", loopFrames: clip.frames, tracks: [track], metronome: true, master: 1)
try store.save(p, clips: clips)
let loaded = try store.load(p.id)
try check(loaded.0 == p && loaded.1[id]?.samples == pcm, "Project and Float32 bit-exact round trip")
let original = p
var changed = p
changed.name = "renamed"
try store.save(changed, clips: [:])
try check(try store.list() == [changed], "Metadata-only update")
let folder = root.appendingPathComponent(p.id.uuidString)
try Data([1]).write(to: folder.appendingPathComponent("project.json"))
try check(try store.load(p.id).0 == p, "Torn manifest recovery")
var changedTrack = track
changedTrack.clipID = UUID()
changedTrack.end = silent.frames

changed.tracks = [changedTrack]
try store.save(changed, clips: [changedTrack.clipID: silent])
try Data([1]).write(to: folder.appendingPathComponent(changedTrack.clipID.uuidString + ".f32"))
try check(try store.load(p.id).0 == p, "Corrupt new PCM falls back to intact project")
mustFail("Insufficient disk space") { try ProjectStore.requireSpace(at: root, bytes: 1 << 60) }
mustFail("Missing clip") { try store.save(Project(name: "missing", loopFrames: 100, tracks: [track]), clips: [:]) }
var second = track
second.id = UUID()
second.mute = true
second.cycles = 2
p.tracks.append(second)
let archive = try export(.archive, p, clips)[0]
try check(archive.lastPathComponent == "test.riffloop", "Safe path")
let copy = try store.importArchive(archive)
let restored = try store.load(copy.id)
try check(copy.id != p.id && restored.1.count == 1 && restored.1[id]?.samples == pcm && copy.tracks == p.tracks, "Archive restores shared assets, settings and new identity")
var damaged = try Data(contentsOf: archive)
damaged[damaged.count - 1] ^= 1
try damaged.write(to: archive)
mustFail("Bad PCM digest") { _ = try store.importArchive(archive) }
try damaged.dropLast().write(to: archive)
mustFail("Truncated archive") { _ = try store.importArchive(archive) }
try damaged.prefix(7).write(to: archive)
mustFail("Bad magic") { _ = try store.importArchive(archive) }
var invalid = p
invalid.tracks[0].offset = Int.min
mustFail("Unsafe offsets") { try store.save(invalid, clips: clips) }
invalid = p
invalid.tracks[0].originalOffset = Int.min
mustFail("Unsafe reset offsets") { try store.save(invalid, clips: clips) }
try store.delete(copy.id)
try check(try store.list() == [original], "Delete independent project")

let wav = try export(.wav, p, clips)[0]
let audio = try read(wav)
let expectedLeft = stride(from: 0, to: pcm.count, by: 2).map { pcm[$0] }
try check(audio == expectedLeft + expectedLeft, "WAV repeat exact, metronome excluded, mute honored")
let bits = try AVAudioFile(forReading: wav).fileFormat.settings[AVLinearPCMBitDepthKey] as? Int
try check(bits == 24 && audio.count == clip.frames * 2, "24-bit mix duration")
let stems = try export(.stems, p, clips)
let mutedStem = try read(stems[1])
try check(stems.count == 2 && mutedStem.count == audio.count && mutedStem[256] == 0.5 && mutedStem[clip.frames + 256] == 0, "Stems aligned, muted track included")
let m4a = try export(.m4a, p, clips)[0]
let aac = try read(m4a)
try check(abs(aac.count - audio.count) < 4096 && (aac.max() ?? 0) > 0.05, "AAC readable, correct duration within codec padding")
p.tracks = [track]
let sine = signal([440])
p.loopFrames = sine.frames
p.tracks[0].end = sine.frames
for (speed, pitch) in [(50, 0), (100, 12), (200, -12), (25, 0)] {
    p.speed = speed
    p.semitones = pitch
    let out = try read(export(.wav, p, [id: sine])[0])
    let actual = zeroCrossingHz(out)
    let expected = 440 * exp2(Double(pitch) / 12)
    try check(out.count == sine.frames * 100 / speed && abs(actual - expected) < 5, "Speed \(speed)% • pitch \(pitch) • measured \(actual) Hz • \(out.count) frames")
}
var impulses = [Float](repeating: 0, count: sine.frames * 2)
for i in [12500, 36500, 60500, 84500] {
    impulses[i * 2] = 0.6
    impulses[i * 2 + 1] = 0.6
}
for (speed, pitch) in [(25,0), (50,0), (100,12), (200,0), (200,-12)] {
    p.speed = speed
    p.semitones = pitch
    let out = try read(export(.wav, p, [id: Clip(samples: impulses)])[0])
    let chunk = out.count / 4
    let offsets = (0..<4).map { part -> Int in
        let peak = ((part * chunk)..<((part + 1) * chunk)).max { abs(out[$0]) < abs(out[$1]) }!
        return peak - (12500 + 24000 * part) * 100 / speed
    }
    try check(offsets.allSatisfy { abs($0) < 720 }, "Speed \(speed)% pitch \(pitch) transient offsets \(offsets) within 15 ms offline")
}

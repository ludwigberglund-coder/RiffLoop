import Foundation
import RiffKernel

// End-to-end tests across Swift transport, C++ render callbacks and the
// interleaved stereo project boundary. Inputs are impulses and seeded noise.
func process(_ renderer: LoopRenderer, _ left: [Float], right: [Float]? = nil) -> ([Float], [Float]) {
    let count = left.count
    var a = [Float](repeating: 0, count: max(count, 1))
    var b = a
    if count > 0 {
        left.withUnsafeBufferPointer { l in
            (right ?? left).withUnsafeBufferPointer { r in
                rl_input(renderer.kernel, l.baseAddress!, r.baseAddress!, Int32(count))
            }
        }
    }
    renderer.render(left: &a, right: &b, frames: count)
    return (a, b)
}
func idle(_ renderer: LoopRenderer, _ count: Int) -> [Float] {
    process(renderer, [Float](repeating: 0, count: count)).0
}
func project() -> Project {
    var p = Project(name: "Test")
    p.crossfadeMS = 0
    p.master = 1
    p.limiter = false
    return p
}
func firstRecording() throws {
    let engine = LoopRenderer(sampleRate: 48_000)
    var p = project()
    try engine.update(p, clips: [:])
    try engine.begin(frames: 100, latency: 23, beats: 0, quantize: false, cycles: 0)
    _ = process(engine, [1,0,0,0], right: [0,0,1,0])
    _ = process(engine, [0,0,0])
    precondition(engine.read().recorded == 7)
    engine.finish()
    let (a,b) = process(engine, [0,0,0])
    precondition(a == [0.8,0,0] && b == [0,0,0.8])  // immediate first wrap
    let status = engine.read()
    precondition(status.state == 1 && status.cursor == 3 && status.length == 7)
    let (clip, passes) = engine.completed(status)!
    precondition(passes == 1 && clip.frames == 7 && engine.completed(status) == nil)
    let id = UUID()
    p.loopFrames = 7
    p.tracks = [Track(clipID: id, name: "A", color: 0, end: 7)]
    try engine.update(p, clips: [id: clip])
    precondition(idle(engine, 6) == [0,0,0,0,0.8,0])
    engine.pause()
    precondition(idle(engine, 17) == [Float](repeating: 0, count: 17))
    precondition(engine.read().cursor == 9)
    engine.play()
    precondition(process(engine, [0]).1 == [0.8])
    engine.stop()
    _ = idle(engine, 0)
    precondition(engine.read().cursor == 0)
    engine.play()
    _ = idle(engine, 4)
    // Begin at absolute frame 4. Compensated by two frames, an impulse
    // recorded at the second sample must appear at frame 3.
    try engine.begin(frames: 14, latency: 2, beats: 0, quantize: false, cycles: 2)
    _ = process(engine, [0,1,0,0])
    _ = idle(engine, 5)
    _ = process(engine, [1,0,0,0,0])
    let two = engine.read()
    precondition(two.finished && two.recorded == 14 && two.cycles == 2 && two.offset == 2)
    let (layer, cycles) = engine.completed(two)!
    precondition(cycles == 2 && layer.samples[2] == 1 && layer.samples[18] == 1)
    let uid = UUID()
    p.tracks.append(Track(clipID: uid, name: "B", color: 1, end: 14, offset: Int(two.offset), cycles: cycles))
    try engine.update(p, clips: [id: clip, uid: layer])
    let mixed = idle(engine, 14)
    precondition(mixed[7] == 0.8 && mixed[13] == 0.8)
    // Partial interruption preserves a raw samples and phase metadata.
    try engine.begin(frames: 14, latency: 0, beats: 0, quantize: false, cycles: 0)
    _ = process(engine, [1,0,0])
    engine.stop()
    _ = idle(engine, 0)
    let stopped = engine.read()
    precondition(stopped.state == 0 && stopped.finished && stopped.recorded == 3)
    let (partial, _) = engine.completed(stopped)!
    precondition(partial.frames == 3 && partial.samples[0] == 1 && stopped.offset == 4)
}

func quantization() throws {
    let e = LoopRenderer(sampleRate: 8_000)
    var p = project()
    p.sampleRate = 8_000
    try e.update(p, clips: [:])
    try e.begin(frames: 100, latency: 0, beats: 2, quantize: false, cycles: 0)
    let click = idle(e, 3999)
    precondition(click[0] != 0 && click.last == 0 && e.read().remaining == 2)
    _ = idle(e,4000)
    precondition(e.read().remaining == 1 && e.read().recorded == 0)
    _ = process(e,[0,1,0])
    precondition(e.read().recorded == 2)
    e.cancel()
    _ = idle(e,0)
    precondition(!e.read().finished && e.read().state == 0)
    p.loopFrames = 9
    let id = UUID()
    p.tracks = [Track(clipID: id, name: "A", color: 0, end: 9)]
    try e.update(p, clips: [id: Clip(samples: [Float](repeating: 0, count: 18))])
    e.play()
    _ = idle(e,2)
    try e.begin(frames: 18, latency: 0, beats: 0, quantize: true, cycles: 0)
    _ = idle(e,5)
    precondition(e.read().state == 3)
    _ = idle(e,4)
    precondition(e.read().state == 5 && e.read().recorded == 2)
    e.finish()
    _ = idle(e,6)
    precondition(e.read().state == 5)
    _ = idle(e,1)
    precondition(e.read().recorded == 9 && e.read().finished)
    e.cancel()
    _ = idle(e,0)
    try e.begin(frames: 18, latency: 1, beats: 1, quantize: false, cycles: 0)
    _ = idle(e,1)
    e.stop()
    _ = idle(e,0)
    precondition(!e.read().finished)
    try e.begin(frames: 9, latency: 0, beats: 0, quantize: false, cycles: 1)
    _ = idle(e,9)
    precondition(e.read().finished)
}

func editsAndMix() throws {
    var p = project()
    let e = LoopRenderer(sampleRate: 48_000)
    let id = UUID()
    let clips = [id: Clip(samples: [9,9,1,1,2,2,3,3,4,4,5,5])]
    p.loopFrames = 8
    var track = Track(clipID: id, name: "A", color: 0, volume: 1, pan: -1,
                      start: 1, end: 6, offset: -1, fadeIn: 2, fadeOut: 2)
    p.tracks = [track]
    try e.update(p, clips: clips)
    e.play()
    let stereo = process(e,[Float](repeating: 0,count: 8))
    precondition(stereo.0 == [1,3,2,0,0,0,0,0] && stereo.1.allSatisfy { $0 == 0 })
    track.solo = true
    track.pan = 1
    p.tracks.append(track)
    try e.update(p, clips: clips)
    let solo = process(e, [Float](repeating: 0,count: 8))
    precondition(solo.1 == stereo.0 && solo.0 == stereo.1)
    p.tracks[1].mute = true
    try e.update(p, clips: clips)
    precondition(idle(e,8).allSatisfy { $0 == 0 })
    p.tracks.removeLast()
    p.limiter = true
    try e.update(p, clips: clips)
    precondition(idle(e,8).max()! < 1 && e.read().left == 3)
    p.loopFrames = 5
    p.crossfadeMS = 1
    p.limiter = false
    p.tracks[0].offset = 0
    p.tracks[0].fadeIn = 0
    p.tracks[0].fadeOut = 0
    try e.update(p, clips: clips)
    e.stop()
    e.play()
    let seam = idle(e,6)
    precondition(seam[0] == seam[4] && seam[0] == seam[5])
}

func driftAndBenchmark() throws {
    let e = LoopRenderer(sampleRate: 48_000)
    var p = project()
    p.loopFrames = 1031
    var clips = [UUID: Clip]()
    for i in 1...8 {
        let id = UUID()
        let frames = i * p.loopFrames
        var pcm = [Float](repeating: 0,count: 2*frames)
        var seed = UInt32(i*931)
        for j in 0..<frames {
            seed = 1664525 &* seed &+ 1013904223
            pcm[j*2+1] = Float(seed) / Float(UInt32.max) / 8
        }
        pcm[2*i] = 0.125
        clips[id] = Clip(samples: pcm)
        p.tracks.append(Track(clipID: id, name: "N", color: i-1, volume: 1, end: frames, cycles: i))
    }
    try e.update(p, clips: clips)
    e.play()
    var total = 0
    while total < 1000*p.loopFrames {
        let count = [73,512,311,128,95][total%5]
        let (l,r) = process(e,[Float](repeating: 0,count: count))
        for j in 0..<count {
            let frame = total+j
            let i = frame%p.loopFrames
            let pulse = (1...8).contains(i) && (frame / p.loopFrames)%i == 0
            precondition(l[j] == (pulse ? 0.125 : 0) && r[j] > 0)
        }
        total += count
        precondition(e.read().cursor == total)
    }
    print("Drift: 1,000 wraps × 1,031 frames, 8 stereo voices (periods 1...8), 0 misplaced impulses.")
    p.crossfadeMS = 3
    p.limiter = true
    p.metronome = true
    try e.update(p, clips: clips)
    let count = 128
    var a = [Float](repeating: 0, count: count)
    var b = a
    var times = [UInt64]()
    times.reserveCapacity(20_000)
    for _ in 0..<20_000 {
        let start = DispatchTime.now().uptimeNanoseconds
        rl_input(e.kernel, a, b, Int32(count))
        e.render(left: &a,right: &b,frames: count)
        times.append(DispatchTime.now().uptimeNanoseconds - start)
    }
    times.sort()
    print("20,000 × 128 frames, 8 tracks + mic ring + click + 3 ms seam + limiter (µs): median", Double(times[10_000])/1000, "p99", Double(times[19_800])/1000, "max", Double(times.last!)/1000)
}
try firstRecording()
try quantization()
try editsAndMix()
try driftAndBenchmark()
print("RiffKernel and LoopRenderer checks passed.")

import Foundation
import AVFoundation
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
func inputAlignmentAndBufferLifetime() throws {
    let e = LoopRenderer(sampleRate: 48_000)
    try e.update(project(), clips: [:])
    // A previous slower playback pull left the input ring ahead by 512
    // samples. The next take must start with the latest input quantum.
    let backlog = [Float](repeating: 0.125, count: 512)
    rl_input(e.kernel, backlog, backlog, 512)
    try e.begin(frames: 4, latency: 0, beats: 0, quantize: false, cycles: 0)
    _ = process(e,[0,0,1,0])
    let (fresh,_) = e.completed(e.read())!
    precondition(fresh.samples == [0,0,0,0,1,1,0,0])
    e.cancel()
    _ = idle(e, 0)
    rl_inputRate(e.kernel, 24_000)
    let input: [Float] = [1,0,0]
    let right: [Float] = [0,0,1]
    try e.begin(frames: 5, latency: 0, beats: 0, quantize: false, cycles: 0)
    rl_input(e.kernel,input,right,3)
    var l = [Float](repeating: 0,count: 5), r = l
    e.render(left: &l,right: &r,frames: 5)
    let (converted,_) = e.completed(e.read())!
    precondition(converted.samples == [1,0,0.5,0,0,0,0,0.5,0,1])
    e.cancel()
    rl_inputRate(e.kernel, 48_000)
    // Queue many mix replacements between render callbacks. Release
    // superseded clips only after the new revision crosses the mailbox.
    var p = project()
    p.loopFrames = 7
    for i in 1...4096 {
        let id = UUID()
        let gain = Float(i % 27) / 32
        let clip = Clip(samples: [Float](repeating: 1,count: 14))
        p.tracks = [Track(clipID: id, name: "test", color: 0, volume: gain, end: 7)]
        try e.update(p, clips: [id: clip])
        _ = e.read()
        if i%64 == 0 {
            e.play()
            precondition(idle(e,128).allSatisfy { $0 == gain })
            _ = e.read()
        }
    }
}

func metronomeContinuity() throws {
    let e = LoopRenderer(sampleRate: 8_000)
    var p = project()
    p.sampleRate = 8_000
    p.metronome = true
    try e.update(p, clips: [:])
    try e.begin(frames: 5003, latency: 0, beats: 0, quantize: false, cycles: 0)
    let signal = idle(e, 5003) + idle(e, 4999) + idle(e, 6000)
    let beats = signal.indices.filter { signal[$0] != 0 && ($0 == 0 || signal[$0-1] == 0) }
    precondition(beats == [0,4000,8000,12000,16000])
    print("Non-grid loop (5,003 frames): metronome onsets",beats)
}

func verifyBypass() throws {
    let renderer = LoopRenderer(sampleRate: 48_000)
    var p = project()
    let id = UUID()
    p.loopFrames = 257
    p.tracks = [Track(clipID: id,name: "impulse",color: 0,volume: 1,end: p.loopFrames)]
    var pcm = [Float](repeating: 0,count: p.loopFrames*2)
    pcm[0] = 0.5
    try renderer.update(p, clips: [id: Clip(samples: pcm)])
    renderer.play()
    let graph = AVAudioEngine()
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000,channels: 2)!
    let source = AudioEndpoints.source(renderer, format: format)
    graph.attach(source)
    try graph.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 128)
    graph.connect(source, to: graph.mainMixerNode, format: format)
    try graph.start()
    defer { graph.stop() }
    let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 128)!
    var impulses = [Int]()
    for i in 0..<32 {
        let result = try graph.renderOffline(128, to: out)
        precondition(result == .success && out.frameLength == 128)
        for j in 0..<128 where abs(out.floatChannelData![0][j]) > 0.2 { impulses.append(i*128+j) }
    }
    print("Direct AVAudioEngine, 4,096 offline frames, source cursor",renderer.read().cursor,"impulses",impulses)
    precondition(renderer.read().cursor == 4096 && impulses == Array(stride(from:0,to:4096,by:257)))
    p.speed = 75
    p.semitones = 2
    let unit = try AudioEndpoints.route(graph, source: source, format: format, previous: nil, project: p)
    precondition(unit?.rate == 0.75 && unit?.pitch == 200)
    for _ in 0..<32 {
        let result = try graph.renderOffline(128, to: out)
        precondition(result == .success)
    }
    p.speed = 100
    p.semitones = 0
    let direct = try AudioEndpoints.route(graph, source: source, format: format, previous: unit, project: p)
    let before = renderer.read().cursor
    let result = try graph.renderOffline(128, to: out)
    precondition(result == .success && direct == nil && renderer.read().cursor == before + 128)
    print("AVAudioEngine direct → 75%, +200 cents → direct passed.")
}
try metronomeContinuity()
if CommandLine.arguments.contains("--graph") { try verifyBypass() }
try inputAlignmentAndBufferLifetime()
try firstRecording()
try quantization()
try editsAndMix()
try driftAndBenchmark()
print("RiffKernel and LoopRenderer checks passed.")

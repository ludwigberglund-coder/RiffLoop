import Foundation
import Accelerate

enum Analyzer {
    static func waveform(_ clip: Clip) -> [Float] {
        let bins = min(2048, clip.frames)
        return clip.samples.withUnsafeBufferPointer { source in
            (0..<bins).map { i in
                let first = i * clip.frames / bins
                let last = (i + 1) * clip.frames / bins
                var peak: Float = 0
                vDSP_maxmgv(source.baseAddress! + first * 2, 1, &peak, vDSP_Length(2 * (last - first)))
                return min(1, peak)
            }
        }
    }

    static func analyze(_ clip: Clip, sampleRate: Double) -> (bpm: Double, bpmConfident: Bool, key: String, keyConfident: Bool) {
        guard (8_000...192_000).contains(sampleRate) else { return (120, false, "", false) }
        let tempo = estimateTempo(clip, rate: sampleRate)
        let key = estimateKey(clip, rate: sampleRate)
        return (tempo.0, tempo.1, key.0, key.1)
    }

    /// Correlate positive energy changes at ~200 Hz. Longer lags need support from repeated attacks.
    private static func estimateTempo(_ clip: Clip, rate: Double) -> (Double, Bool) {
        let hop = Int((rate / 200).rounded())
        let count = min(clip.frames / hop, 12_000)
        guard count >= 200 else { return (120, false) }
        var pulses = [Float](repeating: 0, count: count)
        var previous: Float = 0
        clip.samples.withUnsafeBufferPointer { samples in
            for i in 0..<count {
                var rms: Float = 0
                vDSP_rmsqv(samples.baseAddress! + 2 * hop * i, 1, &rms, vDSP_Length(2 * hop))
                let level = log1pf(100 * rms)
                pulses[i] = max(0, level - previous)
                previous = level
            }
        }
        let energy = pulses.reduce(0) { $0 + $1 * $1 }
        // Broad stationary noise raises the energy of near-random lags. Require sparse onsets.
        let sum = pulses.reduce(0, +)
        guard energy > 0.01, sum * sum < 0.2 * Float(count) * energy else { return (120, false) }
        let scale = 60 * rate / Double(hop)
        let low = Int(scale / 215), high = min(count - 2, Int(scale / 50))
        var scores = [Double](repeating: 0, count: high + 2)
        pulses.withUnsafeBufferPointer { p in
            for lag in (low-1)...(high+1) {
                var sum: Float = 0
                vDSP_dotpr(p.baseAddress!, 1, p.baseAddress! + lag, 1, &sum, vDSP_Length(count - lag))
                scores[lag] = Double(sum / energy)
            }
        }
        var best = 0.0, period = 0.0
        for lag in low...high where scores[lag] > 0 {
            let a = scores[lag-1], b = scores[lag], c = scores[lag+1]
            let prior = 1 - 0.15 * abs(log2(scale / Double(lag) / 110))
            let score = (b + (a + c) * 0.6) * prior
            if score > best {
                period = Double(lag) + (c - a) / (a + b + c)
                best = score
            }
        }
        guard best > 0.1 else { return (120, false) }
        return ((scale / period * 10).rounded() / 10, best > 0.38 && Double(count) >= period * 3)
    }

    /// Pearson correlation to major/minor tonal hierarchy profiles in each of 12 rotations.
    private static func estimateKey(_ clip: Clip, rate: Double) -> (String, Bool) {
        guard let chroma = PitchClasses.profile(clip, sampleRate: rate),
              let peak = chroma.max(), peak > 0 else { return ("", false) }
        let roots = ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]
        let major = [6.35,2.23,3.48,2.33,4.38,4.09,2.52,5.19,2.39,3.66,2.29,2.88]
        let minor = [6.33,2.68,3.52,5.38,2.60,3.53,2.54,4.75,3.98,2.69,3.34,3.17]
        func standardized(_ a: [Double]) -> [Double] {
            let mean = a.reduce(0, +) / 12
            let centered = a.map { $0 - mean }
            let norm = max(1e-10, sqrt(centered.reduce(0) { $0 + $1 * $1 }))
            return centered.map { $0 / norm }
        }
        let x = standardized(chroma)
        var results: [(String, Double)] = []
        for (profile, suffix) in [(major, ""), (minor, "m")] {
            let y = standardized(profile)
            for i in 0..<12 {
                var score = 0.0
                for j in 0..<12 { score += x[(i+j) % 12] * y[j] }
                results.append((roots[i] + suffix, score))
            }
        }
        results.sort { $0.1 > $1.1 }
        let winner = results[0]
        let certain = winner.1 > 0.68 && winner.1 - results[1].1 > 0.08 && chroma.filter { $0 > peak * 0.15 }.count >= 3
        return (winner.0, certain)
    }
}

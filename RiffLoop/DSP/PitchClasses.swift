import Accelerate
import Foundation

/// Local chroma estimate. Examine up to 64 Hann windows uniformly across the take.
/// Decimation keeps enough frequency resolution to distinguish the low guitar strings.
enum PitchClasses {
    static func profile(_ clip: Clip, sampleRate: Double) -> [Double]? {
        let n = 8192
        let step = max(1, Int(sampleRate / 8000))
        let frames = n * step
        guard clip.frames >= frames / 4,
              let fft = vDSP.FFT(log2n: 13, radix: .radix2, ofType: DSPSplitComplex.self) else { return nil }
        let window: [Float] = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: n, isHalfWindow: false)
        var histogram = [Double](repeating: 0, count: 12)
        var real = [Float](repeating: 0, count: n / 2)
        var imag = real, outR = real, outI = real, power = real
        let windows = min(64, max(1, clip.frames * 2 / frames - 1))
        let hz = sampleRate / Double(frames)
        for w in 0..<windows {
            let start = max(0, clip.frames - frames) * w / max(1, windows - 1)
            let pad = max(0, frames - clip.frames) / 2
            for i in 0..<n {
                let a = start + i * step - pad
                var value: Float = 0
                if a >= 0 && a + step <= clip.frames {
                    for j in a..<(a + step) { value += clip.samples[2*j] + clip.samples[2*j+1] }
                }
                value *= window[i] / Float(2 * step)
                if i.isMultiple(of: 2) { real[i/2] = value } else { imag[i/2] = value }
            }
            real.withUnsafeMutableBufferPointer { r in
                imag.withUnsafeMutableBufferPointer { i in
                    outR.withUnsafeMutableBufferPointer { ro in
                        outI.withUnsafeMutableBufferPointer { io in
                            let input = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                            var output = DSPSplitComplex(realp: ro.baseAddress!, imagp: io.baseAddress!)
                            fft.forward(input: input, output: &output)
                            vDSP_zvmags(&output, 1, &power, 1, vDSP_Length(n / 2))
                        }
                    }
                }
            }
            let band = max(1, Int(55 / hz))..<min(power.count - 1, Int(1500 / hz))
            guard let peak = power[band].max(), peak > 1, peak.isFinite else { continue }
            for i in band where power[i] > peak * 0.01 && power[i] > power[i-1] && power[i] >= power[i+1] {
                // Quadratic interpolation around each spectral peak, then reject badly detuned peaks.
                let d = 0.5 * (power[i-1] - power[i+1]) / (power[i-1] - 2*power[i] + power[i+1])
                let midi = 69 + 12 * log2((Double(i) + Double(d)) * hz / 440)
                guard midi.isFinite, abs(midi - midi.rounded()) < 0.38 else { continue }
                histogram[Int(midi.rounded()) % 12] += sqrt(Double(power[i] / peak))
            }
        }
        return histogram
    }
}

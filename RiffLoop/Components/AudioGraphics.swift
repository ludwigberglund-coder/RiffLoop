import SwiftUI

/// The peak envelope is computed outside SwiftUI. Keep playhead invalidations
/// separate from this path, especially when zoomed into a long recording.
struct PeakEnvelope: View, Equatable {
    let peaks: [Float]
    let color: Color
    var spacing: CGFloat = 2.5

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty, size.width > 0, size.height > 0 else { return }
            let count = min(peaks.count, max(1, Int(size.width / spacing)))
            let width = size.width / CGFloat(count)
            var path = Path()
            let mid = size.height / 2
            for index in 0..<count {
                let start = index * peaks.count / count
                let end = (index + 1) * peaks.count / count
                let peak = peaks[start..<end].max() ?? 0
                let height = max(0.5, CGFloat(sqrt(min(1, max(0, peak)))) * mid)
                let x = width * (CGFloat(index) + 0.5)
                path.move(to: CGPoint(x: x, y: mid - height))
                path.addLine(to: CGPoint(x: x, y: mid + height))
            }
            context.stroke(path, with: .color(color),
                           style: .init(lineWidth: min(width * 0.74, 3), lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

struct PeakMeter: View {
    let peak: Double
    var color = Ink.mint

    var body: some View {
        Canvas { context, size in
            let count = max(1, Int(size.width / 5))
            let width = size.width / CGFloat(count)
            let db = 20 * log10(max(peak, 0.001))
            for index in 0..<count {
                let threshold = Double(index + 1) / Double(count) * 60 - 60
                let ink = threshold >= 0 ? Ink.record : threshold > -9 ? Ink.dub : color
                let rect = CGRect(x: CGFloat(index) * width, y: 0, width: max(1, width - 1.5), height: size.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1),
                             with: .color(threshold <= db ? ink : Color.white.opacity(0.12)))
            }
        }
        .frame(height: 7)
        .accessibilityElement()
        .accessibilityLabel(levelDescription(peak))
    }
}

/// The same open ring and five vertical bars as the icon, drawn at view size.
struct LoopMark: View {
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.924)
                .stroke(style: .init(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-27))
                .padding(3)
            Image(systemName: "arrowtriangle.right.fill")
                .font(.system(size: 14))
                .rotationEffect(.degrees(38))
                .offset(x: 18, y: -21)
            HStack(spacing: 3) {
                ForEach([10, 25, 34, 12, 19], id: \.self) { height in
                    Capsule().frame(width: 5, height: CGFloat(height))
                }
            }
        }
    }
}

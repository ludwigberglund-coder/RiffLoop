import SwiftUI

struct MixerView: View {
    @ObservedObject var model: StudioModel

    var body: some View {
        Form {
            Section("Master") {
                VStack(spacing: 5) {
                    HStack {
                        Text("L")
                        PeakMeter(peak: Double(model.left))
                    }
                    HStack {
                        Text("R")
                        PeakMeter(peak: Double(model.right))
                    }
                    if max(model.left, model.right) >= 1 { Text("CLIP").foregroundStyle(Ink.record) }
                }
                .font(.caption.monospaced().bold())
                volume($model.project.master, color: Ink.mint)
                Toggle("Limiter", isOn: $model.project.limiter)
            }
            ForEach($model.project.tracks) { $track in
                let color = Ink.track(track.color)
                Section {
                    HStack {
                        Text(track.name).font(.headline).foregroundStyle(color)
                        Spacer()
                        ChannelSwitches(track: $track)
                    }
                    if let index = model.project.tracks.firstIndex(where: { $0.id == track.id }), model.levels.indices.contains(index) {
                        PeakMeter(peak: Double(model.levels[index]), color: color)
                    }
                    volume($track.volume, color: color)
                    HStack {
                        Text("L")
                        Slider(value: $track.pan, in: -1...1, step: 0.01) { Text("Pan") }.tint(color)
                        Text("R")
                        Button("\(Int((track.pan * 100).rounded()))") { track.pan = 0 }
                            .frame(width: 44, height: 44).monospacedDigit()
                            .accessibilityLabel(model.t("Centrera panorering", "Center pan"))
                    }
                }
            }
        }.navigationTitle("Mixer")
    }

    private func volume(_ value: Binding<Float>, color: Color) -> some View {
        HStack {
            Image(systemName: "speaker.wave.2")
            Slider(value: value, in: 0...1.5) { Text(model.t("Volym", "Volume")) }.tint(color)
            Text(levelDescription(Double(value.wrappedValue))).font(.caption.monospacedDigit())
                .frame(width: 70, alignment: .trailing)
        }
    }
}

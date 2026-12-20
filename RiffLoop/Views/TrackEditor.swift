import SwiftUI

struct TrackEditor: View {
    @ObservedObject var model: StudioModel
    let id: UUID
    @State private var zoom: CGFloat = 1

    private var current: Track? { model.project.tracks.first { $0.id == id } }

    var body: some View {
        VStack {
            HStack {
                ToolButton("arrow.uturn.backward", model.t("Ångra", "Undo"), action: model.undo)
                    .disabled(!model.canUndo)
                ToolButton("arrow.uturn.forward", model.t("Gör om", "Redo"), action: model.redo)
                    .disabled(!model.canRedo)
                Spacer()
                ToolButton(model.running ? "pause.fill" : "play.fill",
                           model.running ? model.t("Pausa","Pause") : model.t("Spela","Play"), action: model.playPause)
                    .disabled(model.project.tracks.isEmpty)
                ToolButton("plus.square.on.square", model.t("Duplicera","Duplicate")) { model.duplicateTrack(id) }
                    .disabled(current == nil || model.project.tracks.count >= 8)
            }.padding(.horizontal)
            if let track = current {
                let binding = Binding(get: { current ?? track }, set: { updated in
                    guard let index = model.project.tracks.firstIndex(where: { $0.id == id }) else { return }
                    var edited = updated
                    edited.name = String(edited.name.prefix(80))
                    model.project.tracks[index] = edited
                })
                let count = max(1, model.frames(track))
                Form {
                    Section {
                        TextField(model.t("Spårnamn", "Track name"), text: binding.name)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 0)], spacing: 0) {
                            ForEach(Ink.colors.indices, id: \.self) { i in
                                Button { binding.color.wrappedValue = i } label: {
                                    Circle().fill(Ink.track(i)).frame(width: 30, height: 30)
                                        .overlay {
                                            if i == track.color { Image(systemName: "checkmark").foregroundStyle(Ink.canvas) }
                                        }
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(TouchStyle())
                                .accessibilityLabel(model.t("Färg ", "Color ") + String(i + 1))
                                .accessibilityAddTraits(i == track.color ? .isSelected : [])
                            }
                        }
                    }
                    Section {
                        preview(track, count: count)
                        HStack {
                            Image(systemName: "minus.magnifyingglass")
                            Slider(value: $zoom, in: 1...12) { Text("Zoom") }
                            Image(systemName: "plus.magnifyingglass")
                        }
                        frameControl(model.t("Start","Start"), binding.start, 0...max(0, track.end - 1))
                        frameControl(model.t("Slut","End"), binding.end, (track.start + 1)...max(count, track.start + 1))
                        let period = max(1, model.project.loopFrames * track.cycles, abs(track.offset))
                        frameControl(model.t("Förskjutning", "Offset"), binding.offset, -period...period)
                        frameControl("Fade in", binding.fadeIn, 0...count)
                        frameControl("Fade out", binding.fadeOut, 0...count)
                        Button(model.t("Återställ original", "Restore original")) { model.resetTrack(id) }
                    }
                    Section {
                        let loop = Binding(get: { model.project.loopFrames }, set: model.setLoopFrames)
                        let limit = model.project.tracks.map { model.frames($0) }.max() ?? count
                        frameControl(model.t("Looplängd", "Loop length"), loop, 1...max(limit, model.project.loopFrames, 1))
                        Button(model.t("Anpassa till markering", "Fit to selection")) {
                            model.setLoopFrames(max(1, (track.end - track.start) / max(1, track.cycles)))
                        }
                    } header: {
                        Text(model.t("Masterloop", "Master loop"))
                    } footer: {
                        Text(model.t("Looplängden gäller för alla spår.", "Loop length applies to all tracks."))
                    }
                }
            } else {
                Text(model.t("Spåret är borttaget. Gör om för att återställa.", "Track removed. Redo to restore."))
                Spacer()
            }
        }
        .navigationTitle(model.t("Redigera spår", "Edit track"))
    }

    private func preview(_ track: Track, count: Int) -> some View {
        GeometryReader { geo in
            let width = geo.size.width * zoom
            let start = width * CGFloat(track.start) / CGFloat(count)
            let end = width * CGFloat(track.end) / CGFloat(count)
            ScrollView(.horizontal) {
                ZStack(alignment: .leading) {
                    PeakEnvelope(peaks: track.waveform, color: Ink.track(track.color))
                        .frame(width: width, height: 90)
                    Rectangle().fill(Ink.canvas.opacity(0.75)).frame(width: start)
                    Rectangle().fill(Ink.canvas.opacity(0.75)).frame(width: max(0, width - end)).offset(x: end)
                    Rectangle().strokeBorder(Ink.track(track.color), lineWidth: 2)
                        .frame(width: max(1, end - start)).offset(x: start)
                }.frame(width: width, height: 100)
            }
        }.frame(height: 110)
    }

    private func frameControl(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        let ms = Double(value.wrappedValue) * 1000 / model.project.sampleRate
        return VStack(alignment: .leading) {
            Stepper(value: value, in: range) {
                VStack(alignment: .leading) {
                    Text(title).font(.subheadline.bold())
                    Text(String(format: "%.2f ms  ·  %d", ms, value.wrappedValue))
                        .font(.caption.monospacedDigit()).foregroundStyle(Ink.muted)
                }
            }
            if range.lowerBound < range.upperBound {
                Slider(value: value.double, in: Double(range.lowerBound)...Double(range.upperBound), step: 1) {
                    Text(title)
                }
            }
        }
    }
}

import SwiftUI

struct TrackList: View {
    @ObservedObject var model: StudioModel
    let edit: (UUID) -> Void

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text("0:00.0")
                Spacer()
                if let armed = model.project.tracks.first(where: { $0.id == model.armed }) {
                    Text(model.t("Ersätt", "Replace") + " · " + armed.name).foregroundStyle(Ink.record)
                } else {
                    Image(systemName: "repeat")
                }
                Spacer()
                Text(loopTime(model.project.duration))
            }
            .font(.caption.monospacedDigit()).foregroundStyle(Ink.muted).lineLimit(1)
            ScrollView {
                LazyVStack(spacing: 9) {
                    ForEach($model.project.tracks) { $track in
                        lane($track)
                    }
                }
                .overlay {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(Ink.text.opacity(0.85)).frame(width: 1.5)
                            .overlay(alignment: .top) {
                                Circle().fill(Ink.text).frame(width: 7, height: 7)
                            }
                            .offset(x: (geo.size.width - 2) * model.position)
                    }
                    .allowsHitTesting(false)
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func lane(_ binding: Binding<Track>) -> some View {
        let track = binding.wrappedValue
        let color = Ink.track(track.color)
        let armed = model.armed == track.id
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ToolButton(armed ? "record.circle.fill" : "record.circle", model.t("Ersätt vid inspelning", "Arm to replace"),
                           color: armed ? Ink.record : color, size: 17) { model.armed = armed ? nil : track.id }
                Button { edit(track.id) } label: {
                    Text(track.name).font(.subheadline.bold()).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TouchStyle())
                if track.cycles > 1 {
                    Text("\(max(0, model.frame) / max(1, model.project.loopFrames) % track.cycles + 1)/\(track.cycles)")
                        .font(.caption2.monospacedDigit()).foregroundStyle(color)
                }
                ChannelSwitches(track: binding)
                Menu {
                    Button(model.t("Redigera", "Edit"), systemImage: "scissors") { edit(track.id) }
                    Button(model.t("Duplicera", "Duplicate"), systemImage: "plus.square.on.square") {
                        model.duplicateTrack(track.id)
                    }.disabled(model.project.tracks.count >= 8)
                    Button(model.t("Flytta upp", "Move up"), systemImage: "arrow.up") {
                        model.moveTrack(track.id, by: -1)
                    }.disabled(track.id == model.project.tracks.first?.id)
                    Button(model.t("Flytta ned", "Move down"), systemImage: "arrow.down") {
                        model.moveTrack(track.id, by: 1)
                    }.disabled(track.id == model.project.tracks.last?.id)
                    Button(model.t("Ta bort", "Delete"), systemImage: "trash", role: .destructive) {
                        model.deleteTrack(track.id)
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .tint(Ink.muted)
            }
            Button { edit(track.id) } label: {
                CycleEnvelope(track: track, frames: model.frames(track), period: model.project.loopFrames,
                              cycle: max(0, model.frame) / max(1, model.project.loopFrames) % max(1, track.cycles))
                    .equatable().frame(height: 52)
                    .background(color.opacity(0.08))
                    .opacity(track.mute || (!track.solo && model.project.tracks.contains(where: \.solo)) ? 0.32 : 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.t("Redigera", "Edit") + " " + track.name)
        }
        .background(Ink.panel).clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(armed ? Ink.record : Ink.line, lineWidth: 1) }
        .disabled(model.capturing)
    }
}

private struct CycleEnvelope: View, Equatable {
    let track: Track
    let frames: Int
    let period: Int
    let cycle: Int

    var body: some View {
        PeakEnvelope(peaks: cyclePeaks(), color: Ink.track(track.color))
            .padding(.vertical, 5)
    }

    private func cyclePeaks() -> [Float] {
        guard frames > 0, period > 0, track.cycles > 0, !track.waveform.isEmpty else { return [] }
        let length = period * track.cycles
        let bins = max(320, track.waveform.count)
        var result = [Float](repeating: 0, count: bins)
        for point in 0..<bins {
            let position = (period * cycle + period * point / bins - track.offset % length + length) % length
            let source = track.start + position
            guard source >= 0, source < min(frames, track.end) else { continue }
            let start = source * track.waveform.count / frames
            let stop = min(track.end, source + max(1, period / bins))
            let end = max(start + 1, stop * track.waveform.count / frames)
            var value = track.waveform[start..<end].max() ?? 0
            if position < track.fadeIn { value *= Float(position) / Float(track.fadeIn) }
            if track.end - source < track.fadeOut { value *= Float(track.end - source) / Float(track.fadeOut) }
            result[point] = value
        }
        return result
    }
}

struct ChannelSwitches: View {
    @Binding var track: Track

    var body: some View {
        HStack(spacing: 0) {
            channelButton("M", "Mute", $track.mute, Ink.dub)
            channelButton("S", "Solo", $track.solo, Ink.mint)
        }
    }

    private func channelButton(_ title: String, _ label: String, _ selected: Binding<Bool>, _ color: Color) -> some View {
        Button { selected.wrappedValue.toggle() } label: {
            Text(title).font(.caption.bold())
                .foregroundStyle(selected.wrappedValue ? Ink.canvas : Ink.muted)
                .frame(width: 32, height: 28)
                .background(selected.wrappedValue ? color : Ink.raised, in: RoundedRectangle(cornerRadius: 7))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(TouchStyle())
        .accessibilityLabel(label + " " + track.name)
        .accessibilityAddTraits(selected.wrappedValue ? .isSelected : [])
    }
}

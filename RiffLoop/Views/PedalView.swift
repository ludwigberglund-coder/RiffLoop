import SwiftUI

struct PedalButton: View {
    @ObservedObject var model: StudioModel

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            Button { model.record() } label: {
                ZStack {
                    Circle().fill(Ink.panel)
                    Circle().strokeBorder(Ink.raised, lineWidth: d * 0.045)
                    Circle().trim(from: 0, to: model.position)
                        .stroke(model.tint, style: .init(lineWidth: d * 0.04, lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(d * 0.024)
                    Circle().fill(model.state == .ready ? model.tint : model.tint.opacity(0.13))
                        .padding(d * 0.104)
                    if model.state == .counting {
                        Text(model.remaining > 0 ? "\(model.remaining)" : "…")
                            .font(.system(size: d * 0.34, weight: .heavy, design: .rounded))
                    } else if model.state != .ready {
                        Image(systemName: icon)
                            .font(.system(size: d * 0.31, weight: .bold))
                    }
                }
                .foregroundStyle(model.tint)
                .contentShape(Circle())
            }
            .buttonStyle(TouchStyle())
            .accessibilityLabel(model.pedalAction)
            .accessibilityIdentifier("pedal.record")
        }
    }

    private var icon: String {
        switch model.state {
        case .playing: return model.armed == nil ? "plus" : "arrow.triangle.2.circlepath"
        case .paused, .stopped: return "play.fill"
        default: return "stop.fill"
        }
    }
}

struct PedalView: View {
    @ObservedObject var model: StudioModel
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            VStack(spacing: 4) {
                HStack {
                    ToolButton("chevron.down", model.t("Till studion", "Back to studio"), action: close)
                        .accessibilityIdentifier("pedal.close")
                    Spacer()
                    Text("\(model.tempoLabel) BPM")
                    Spacer()
                    Label("\(model.project.tracks.count)", systemImage: "square.stack.3d.up")
                        .accessibilityLabel(model.t("Lager", "Layers") + " \(model.project.tracks.count)")
                    Spacer()
                    ToolButton(model.preferences.keepAwake ? "sun.max.fill" : "sun.max",
                               model.t("Håll skärmen aktiv", "Keep awake"),
                               color: model.preferences.keepAwake ? Ink.mint : Ink.muted) {
                        model.preferences.keepAwake.toggle()
                    }
                }
                .font(.title3.bold())
                let layout = wide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 18))
                layout {
                    VStack(spacing: 6) {
                        Text(model.caption).foregroundStyle(model.tint).font(.largeTitle.bold())
                        Text(loopTime(Double(model.frame) / model.project.sampleRate))
                            .font(.system(.title2, design: .monospaced).bold())
                        Text(model.pedalAction).font(.headline).foregroundStyle(Ink.muted)
                        if let track = model.project.tracks.first(where: { $0.id == model.armed }) {
                            Text(track.name).font(.headline).foregroundStyle(Ink.record)
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    PedalButton(model: model).aspectRatio(1, contentMode: .fit).layoutPriority(1)
                    let buttons = wide ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                    buttons {
                        pedalControl("arrow.uturn.backward", model.t("Ångra", "Undo"),
                                     enabled: model.canUndo && !model.capturing, action: model.undo)
                        pedalControl("stop.fill", model.t("Stopp", "Stop"),
                                     enabled: ![.ready, .stopped].contains(model.state), action: model.stop)
                    }
                    .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : 112)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                PeakMeter(peak: Double(model.input))
            }
            .padding(16)
        }
    }

    private func pedalControl(_ symbol: String, _ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack {
                Image(systemName: symbol).font(.title.bold())
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Ink.raised, in: RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(TouchStyle())
        .disabled(!enabled).opacity(enabled ? 1 : 0.35)
    }
}

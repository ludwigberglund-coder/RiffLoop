import SwiftUI

enum StudioSheet: Identifiable {
    case library, mixer, settings, tempo, export, editor(UUID)

    var id: String { String(describing: self) }
}

extension StudioModel {
    var capturing: Bool { [.counting, .recording, .overdubbing].contains(state) }
    var running: Bool { state == .playing || state == .overdubbing }
    var position: Double {
        let n = max(1, project.loopFrames)
        return Double(max(0, frame) % n) / Double(n)
    }

    var tint: Color {
        switch state {
        case .recording, .ready: return Ink.record
        case .playing: return Ink.play
        case .counting, .overdubbing: return Ink.dub
        default: return Ink.mint
        }
    }

    var caption: String {
        switch state {
        case .ready: return t("Redo", "Ready")
        case .recording: return t("Spelar in", "Recording")
        case .counting: return t("Väntar", "Stand by")
        case .overdubbing: return t("Lägger på", "Overdubbing")
        case .playing: return t("Spelar", "Playing")
        case .paused: return t("Pausad", "Paused")
        case .stopped: return t("Stoppad", "Stopped")
        }
    }

    var pedalAction: String {
        switch state {
        case .ready: return t("Spela in", "Record")
        case .recording, .overdubbing: return t("Avsluta inspelning", "Finish recording")
        case .counting: return t("Avbryt", "Cancel")
        case .playing: return armed == nil ? t("Lägg till lager", "Add layer") : t("Ersätt spår", "Replace track")
        case .paused, .stopped: return t("Spela", "Play")
        }
    }

    var keyLabel: String {
        if project.key.isEmpty { return "—" }
        let notes = ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]
        let minor = project.key.hasSuffix("m")
        let name = minor ? String(project.key.dropLast()) : project.key
        guard let i = notes.firstIndex(of: name) else { return project.key }
        return notes[(i + project.semitones + 12) % 12] + (minor ? "m" : "") + (project.keyConfident ? "" : "?")
    }

    var tempoLabel: String {
        "\(Int(project.currentBPM.rounded()))" + (project.tracks.isEmpty || project.bpmConfident ? "" : "?")
    }
}

struct StudioView: View {
    @ObservedObject var model: StudioModel
    @State private var sheet: StudioSheet?
    @State private var pedal = false
    @State private var clear = false
    @State private var pendingExport: ExportKind?
    @State private var exportID: UUID?
    @State private var pendingImport = false

    var body: some View {
        ZStack {
            Ink.canvas.ignoresSafeArea()
            if pedal {
                PedalView(model: model) { pedal = false }
            } else {
                GeometryReader { geo in
                    let wide = geo.size.width > geo.size.height
                    let tight = geo.size.height < 670
                    VStack(spacing: tight ? 6 : 12) {
                        header
                        if wide {
                            HStack(spacing: 20) {
                                VStack(spacing: 4) {
                                    strip
                                    timeline
                                }
                                transport(compact: true).frame(width: 290)
                            }
                        } else {
                            strip
                            timeline
                            transport(compact: tight)
                        }
                    }
                    .padding(.horizontal, tight ? 12 : 18)
                    .padding(.vertical, tight ? 4 : 10)
                }
            }
            if model.busy {
                Color.black.opacity(0.35).ignoresSafeArea()
                ProgressView().padding(24).background(Ink.raised, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .studioSurface()
        .sheet(item: $sheet, onDismiss: resumeAction) { page in
            NavigationStack {
                Group {
                    switch page {
                    case .library:
                        ProjectLibrary(model: model, export: { queue($0, id: $1) }, loadArchive: {
                            pendingImport = true
                            sheet = nil
                        })
                    case .mixer: MixerView(model: model)
                    case .settings: StudioSettings(model: model) { queue(.archive) }
                    case .tempo: TempoView(model: model)
                    case .export: List { ExportView(model: model) { queue($0) } }
                            .navigationTitle(model.t("Exportera", "Export"))
                    case .editor(let id): TrackEditor(model: model, id: id)
                    }
                }
                .compactTitle()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(model.t("Klar", "Done")) { sheet = nil }
                    }
                }
            }
            .studioSurface()
            .disabled(model.busy)
            .overlay { if model.busy { ProgressView().padding(20).background(Ink.raised, in: Circle()) } }
            .presentationDragIndicator(.visible)
            .studioError(model, visible: sheet != nil)
        }
        .studioError(model, visible: sheet == nil)
    }

    private func queue(_ kind: ExportKind, id: UUID? = nil) {
        exportID = id
        pendingExport = kind
        sheet = nil
    }

    private func resumeAction() {
        if let kind = pendingExport {
            pendingExport = nil
            model.export(kind, id: exportID)
        }
        if pendingImport {
            pendingImport = false
            model.importProject()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            ToolButton("folder", model.t("Projekt", "Projects"), color: Ink.mint) { sheet = .library }
                .accessibilityIdentifier("studio.library")
            VStack(alignment: .leading, spacing: 2) {
                Text(model.project.name).font(.title3.bold()).lineLimit(1)
                Label(model.saved ? model.t("Sparat", "Saved") : model.t("Osparat", "Unsaved"),
                      systemImage: model.saved ? "checkmark.circle" : "circle.dotted")
                    .font(.caption).foregroundStyle(Ink.muted)
            }
            .padding(.leading, 5)
            Spacer()
            ToolButton("square.and.arrow.up", model.t("Exportera", "Export")) { sheet = .export }
                .accessibilityIdentifier("studio.export")
                .disabled(model.project.tracks.isEmpty)
            ToolButton("gearshape", model.t("Inställningar", "Settings")) { sheet = .settings }
                .accessibilityIdentifier("studio.settings")
        }
        .disabled(model.capturing)
    }

    private var strip: some View {
        HStack(spacing: 0) {
            Button { sheet = .tempo } label: {
                HStack(spacing: 0) {
                    metric(model.tempoLabel, "BPM")
                    metric(model.keyLabel, model.t("Tonart", "Key"))
                    metric("\(model.project.speed)%", model.t("Tempo", "Speed"))
                    metric("\(model.project.beats)/\(model.project.denominator)", model.t("Takt", "Meter"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(TouchStyle()).accessibilityIdentifier("studio.tempo")
            .disabled(model.capturing)
            Rectangle().fill(Ink.line).frame(width: 1, height: 28)
            Button { model.project.metronome.toggle() } label: {
                Image(systemName: model.project.metronome ? "metronome.fill" : "metronome")
                    .font(.title3)
                    .foregroundStyle(model.project.metronome ? Ink.mint : Ink.muted)
                    .symbolEffect(.bounce, value: model.project.metronome ? model.beat : 0)
                    .frame(width: 54, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TouchStyle())
            .accessibilityLabel(model.t("Metronom", "Metronome"))
            .accessibilityValue(model.project.metronome ? model.t("På","On") : model.t("Av","Off"))
        }
        .padding(.vertical, 4)
        .background(Ink.panel, in: RoundedRectangle(cornerRadius: 16))
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(.headline, design: .rounded).bold()).monospacedDigit()
            Text(label).font(.caption2.weight(.medium)).foregroundStyle(Ink.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, minHeight: 44)
    }

    @ViewBuilder private var timeline: some View {
        if model.project.tracks.isEmpty {
            VStack(spacing: 12) {
                LoopMark()
                    .frame(width: 64, height: 64)
                    .foregroundStyle(model.capturing ? model.tint : Ink.mint)
                    .accessibilityHidden(true)
                if model.state == .counting {
                    Text(model.t("Inräkning", "Count-in")).font(.headline)
                } else {
                    Text(model.capturing ? model.t("Tryck igen för att loopa", "Tap again to loop")
                         : model.t("Tryck på ● för att spela in", "Tap ● to record"))
                        .font(.headline)
                }
                if !model.capturing {
                    Text(model.t("Första tagningen bestämmer längden.", "The first take sets the loop length."))
                        .font(.subheadline).foregroundStyle(Ink.muted)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            TrackList(model: model) { sheet = .editor($0) }
        }
    }

    private func transport(compact: Bool) -> some View {
        VStack(spacing: compact ? 4 : 12) {
            if model.dropoutWarning {
                Text(model.t("Ljudbortfall. Prova större buffert.", "Audio dropout. Try a larger buffer."))
                    .font(.caption).foregroundStyle(Ink.record)
            } else if !model.warning.isEmpty {
                Button { sheet = .settings } label: {
                    Text(model.warning).font(.caption).foregroundStyle(Ink.dub)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
                .buttonStyle(.plain)
                .disabled(model.capturing)
            }
            HStack(spacing: 10) {
                Image(systemName: "mic.fill").foregroundStyle(model.input >= 1 ? Ink.record : Ink.muted)
                PeakMeter(peak: Double(model.input))
                if model.input >= 1 { Text("CLIP").font(.caption.bold()).foregroundStyle(Ink.record) }
                Text(model.caption).foregroundStyle(model.tint)
                Text(loopTime(Double(model.frame) / model.project.sampleRate)).monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 6)
            HStack(spacing: 0) {
                ToolButton("arrow.uturn.backward", model.t("Ångra", "Undo")) { model.undo() }
                    .disabled(!model.canUndo || model.capturing)
                ToolButton(model.running ? "pause.fill" : "play.fill",
                           model.running ? model.t("Pausa", "Pause") : model.t("Spela", "Play")) { model.playPause() }
                    .disabled(model.capturing || model.project.tracks.isEmpty)
                Spacer(minLength: 0)
                PedalButton(model: model).frame(width: compact ? 96 : 126, height: compact ? 96 : 126)
                Spacer(minLength: 0)
                ToolButton("stop.fill", model.t("Stoppa", "Stop")) { model.stop() }
                    .accessibilityIdentifier("studio.stop")
                    .disabled(model.state == .ready || model.state == .stopped)
                ToolButton("slider.horizontal.3", "Mixer") { sheet = .mixer }
                    .accessibilityIdentifier("studio.mixer")
                    .disabled(model.capturing)
            }
            HStack(spacing: 4) {
                ToolButton("trash", model.t("Rensa", "Clear"), color: Ink.muted, size: 16) { clear = true }
                    .disabled(model.capturing || model.project.tracks.isEmpty)
                    .confirmationDialog(model.t("Rensa alla spår?", "Clear all tracks?"), isPresented: $clear,
                                        titleVisibility: .visible) {
                        Button(model.t("Rensa", "Clear"), role: .destructive) { model.clear() }
                    }
                Spacer(minLength: 0)
                Button { pedal = true } label: {
                    Label("Pedal Mode", systemImage: "rectangle.expand.vertical")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.mint)
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Ink.mint.opacity(0.10), in: Capsule())
                        .frame(minHeight: 44)
                }
                .buttonStyle(TouchStyle()).accessibilityIdentifier("studio.pedal")
                Spacer(minLength: 0)
                Menu {
                    Button(model.t("Nytt lager", "New layer")) { model.armed = nil }
                    Picker(model.t("Varv", "Cycles"), selection: $model.cycles) {
                        Text("Auto").tag(0)
                        ForEach(1...8, id: \.self) { Text("\($0) ×").tag($0) }
                    }
                    Button(model.t("Gör om", "Redo")) { model.redo() }.disabled(!model.canRedo)
                } label: {
                    Text(model.cycles == 0 ? "Auto" : "\(model.cycles)×")
                        .font(.caption.weight(.bold)).frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(model.t("Antal varv och lager", "Cycles and layers"))
                .disabled(model.capturing)
            }
        }
    }
}

private extension View {
    @MainActor func studioError(_ model: StudioModel, visible: Bool) -> some View {
        alert("Riff Loop", isPresented: Binding(get: { visible && model.message != nil },
                                              set: { if !$0 && visible { model.message = nil } })) {
            Button("OK") { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}

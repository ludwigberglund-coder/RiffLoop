import SwiftUI
#if os(iOS)
import AVKit

private struct OutputPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView { AVRoutePickerView() }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
#endif

struct StudioSettings: View {
    @ObservedObject var model: StudioModel
    let backup: () -> Void

    var body: some View {
        Form {
            Section {
                Picker(model.t("Ingång", "Input"), selection: Binding(get: { model.selectedInput }, set: model.selectInput)) {
                    ForEach(model.inputs, id: \.self) { Text($0).tag($0) }
                }.disabled(model.inputs.isEmpty)
                if model.canSetGain {
                    Slider(value: Binding(get: { model.gain }, set: model.setGain)) {
                        Text(model.t("Ingångsnivå", "Input gain"))
                    }
                }
                HStack {
                    Text(model.route)
                    Spacer()
                    #if os(iOS)
                    OutputPicker().frame(width: 44, height: 44)
                    #endif
                }
                Toggle(model.t("Medhörning", "Monitoring"), isOn: $model.preferences.monitoring)
                if !model.warning.isEmpty { Text(model.warning).foregroundStyle(Ink.dub) }
            } header: {
                Text(model.t("Ljudenheter", "Audio devices"))
            } footer: {
                Text(model.t("Använd hörlurar för att undvika rundgång. Bluetooth kan ge hög fördröjning.",
                             "Use headphones to avoid feedback. Bluetooth can add significant delay."))
            }
            Section {
                Picker(model.t("Samplingsfrekvens", "Sample rate"), selection: $model.preferences.sampleRate) {
                    Text("44.1 kHz").tag(44100.0)
                    Text("48 kHz").tag(48000.0)
                }
                Picker(model.t("Buffert", "Buffer"), selection: $model.preferences.bufferFrames) {
                    ForEach([64,128,256,512], id: \.self) { Text("\($0)").tag($0) }
                }
                Toggle(model.t("Stereo om möjligt", "Stereo when available"), isOn: $model.preferences.stereo)
                if model.hardwareRate > 0 {
                    LabeledContent(model.t("Aktiv frekvens", "Active rate"), value: "\(Int(model.hardwareRate)) Hz")
                }
            } header: {
                Text(model.t("Inspelning", "Recording"))
            } footer: {
                Text(model.t("Okomprimerat ljud, 32-bitars flyttal. Ljudenheten avgör möjliga format.",
                             "Uncompressed 32-bit float. Supported formats depend on your audio device."))
            }
            Section(model.t("Synkronisering", "Sync")) {
                Toggle(model.t("Automatisk latenskompensation", "Auto latency compensation"), isOn: $model.preferences.autoLatency)
                LabeledContent(model.t("Rapporterad latens", "Reported latency"),
                               value: String(format: "%.1f ms", model.measuredLatency))
                Stepper(String(format: "%@   %+.1f ms", model.t("Justering", "Offset"), model.preferences.latencyMS),
                        value: $model.preferences.latencyMS, in: -250...250, step: 0.1)
                Slider(value: $model.preferences.latencyMS, in: -250...250, step: 1) {
                    Text(model.t("Justering", "Offset"))
                }
                Toggle(model.t("Starta lager vid nästa varv", "Start layer on next cycle"), isOn: $model.project.quantize)
                Stepper(String(format: "Crossfade   %.1f ms", model.project.crossfadeMS),
                        value: $model.project.crossfadeMS, in: 0...20, step: 0.5)
            }
            MetronomeSettings(model: model)
            Section {
                Toggle(model.t("Haptisk respons", "Haptics"), isOn: $model.preferences.haptics)
                Toggle(model.t("Håll skärmen aktiv", "Keep screen awake"), isOn: $model.preferences.keepAwake)
                Picker(model.t("Språk", "Language"), selection: $model.preferences.english) {
                    Text("Svenska").tag(false)
                    Text("English").tag(true)
                }
                LabeledContent(model.t("Ledigt utrymme", "Free space"),
                               value: ByteCountFormatter.string(fromByteCount: model.freeBytes, countStyle: .file))
                Button(model.t("Säkerhetskopiera projekt", "Back up project"), action: backup)
                    .disabled(model.project.tracks.isEmpty)
            }
        }
        .navigationTitle(model.t("Inställningar", "Settings"))
        .onAppear(perform: model.refreshDevices)
    }
}

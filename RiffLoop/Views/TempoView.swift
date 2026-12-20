import SwiftUI

struct TempoView: View {
    @ObservedObject var model: StudioModel
    private let keys = ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(model.t("Hastighet", "Speed"))
                    Spacer()
                    TextField("%", value: Binding(get: { model.project.speed },
                                                   set: { model.project.speed = min(200, max(25, $0)) }), format: .number)
                        .numberPad().multilineTextAlignment(.trailing).frame(width: 65).font(.headline)
                    Text("%")
                }
                Slider(value: $model.project.speed.double, in: 25...200, step: 1) {
                    Text(model.t("Hastighet", "Speed"))
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                    ForEach([50,75,90,100,125,150], id: \.self) { value in
                        Button { model.project.speed = value } label: {
                            Text("\(value)%").font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(model.project.speed == value ? Ink.canvas : Ink.text)
                                .background(model.project.speed == value ? Ink.mint : Ink.raised, in: Capsule())
                        }.buttonStyle(TouchStyle())
                    }
                }
                LabeledContent(model.t("Aktuellt BPM", "Current BPM"), value: model.tempoLabel)
            } footer: {
                Text(model.t("Inspelning kräver 100 % hastighet och oförändrad tonhöjd.",
                             "Recording requires 100% speed and the original pitch."))
            }
            Section(model.t("Tonhöjd", "Pitch")) {
                Stepper(model.t("Halvtoner", "Semitones") + "   \(model.project.semitones)",
                        value: $model.project.semitones, in: -12...12)
                Stepper("Cent   \(model.project.cents)", value: $model.project.cents, in: -99...99)
                Slider(value: $model.project.cents.double, in: -99...99, step: 1) { Text("Cent") }
                LabeledContent(model.t("Aktuell tonart", "Current key"), value: model.keyLabel)
                Button(model.t("Återställ hastighet och tonhöjd", "Reset speed and pitch")) {
                    model.project.speed = 100
                    model.project.semitones = 0
                    model.project.cents = 0
                }
            }
            Section {
                let bpm = Binding(get: { model.project.bpm }, set: {
                    model.project.bpm = min(300, max(30, $0))
                    model.project.bpmConfident = true
                })
                Stepper("BPM   \(model.project.bpm.formatted(.number.precision(.fractionLength(0...1))))",
                        value: bpm, in: 30...300, step: 1)
                Slider(value: bpm, in: 30...300, step: 1) { Text("BPM") }
                Button("Tap tempo", action: model.tapTempo)
                Picker(model.t("Tonart", "Key"), selection: Binding(get: { model.project.key }, set: {
                    model.project.key = $0
                    model.project.keyConfident = !$0.isEmpty
                })) {
                    Text("—").tag("")
                    ForEach(keys + keys.map({ $0 + "m" }), id: \.self) { Text($0).tag($0) }
                }
            } header: {
                Text(model.t("Original", "Original"))
            } footer: {
                Text(model.t("? betyder osäker analys. Justera värdena här.",
                             "? indicates a low-confidence estimate. Correct it here."))
            }
            MetronomeSettings(model: model)
        }
        .navigationTitle(model.t("Tempo och tonart", "Tempo and key"))
    }
}

struct MetronomeSettings: View {
    @ObservedObject var model: StudioModel
    var body: some View {
        Section(model.t("Metronom", "Metronome")) {
            Toggle(model.t("Metronom", "Metronome"), isOn: $model.project.metronome)
            Stepper(model.t("Slag per takt", "Beats per bar") + "   \(model.project.beats)",
                    value: $model.project.beats, in: 1...12)
            Picker(model.t("Notvärde", "Beat unit"), selection: $model.project.denominator) {
                ForEach([2,4,8], id: \.self) { Text("1/\($0)").tag($0) }
            }
            Toggle(model.t("Accent på ettan", "Accent first beat"), isOn: $model.project.accent)
            HStack {
                Image(systemName: "speaker.wave.2")
                Slider(value: $model.project.clickVolume) { Text(model.t("Klickvolym", "Click volume")) }
            }
            Picker(model.t("Inräkning", "Count-in"), selection: $model.project.countIn) {
                Text(model.t("Av", "Off")).tag(0)
                Text(model.t("1 takt", "1 bar")).tag(1)
                Text(model.t("2 takter", "2 bars")).tag(2)
            }
        }
    }
}

extension Binding where Value == Int {
    var double: Binding<Double> {
        Binding<Double>(get: { Double(wrappedValue) }, set: { wrappedValue = Int($0.rounded()) })
    }
}

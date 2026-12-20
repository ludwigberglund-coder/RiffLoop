import Foundation
#if os(iOS)
import AVFAudio
#endif

extension StudioModel {
    func refreshDevices() {
        refreshSpace()
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        inputs = session.availableInputs?.map(\.portName) ?? []
        selectedInput = session.preferredInput?.portName ?? session.currentRoute.inputs.first?.portName ?? inputs.first ?? ""
        canSetGain = session.isInputGainSettable
        gain = session.inputGain
        let outlets = session.currentRoute.outputs
        route = outlets.map(\.portName).joined(separator: ", ")
        if outlets.contains(where: { [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .airPlay].contains($0.portType) }) {
            warning = t("Trådlöst ljud kan ge hög fördröjning", "Wireless audio can add significant delay")
        } else if outlets.contains(where: { [.builtInSpeaker, .builtInReceiver].contains($0.portType) }) {
            warning = t("Använd hörlurar så att loopen inte spelas in igen", "Use headphones to keep the loop out of the mic")
        } else { warning = "" }
        #endif
    }

    func selectInput(_ name: String) {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        guard let port = session.availableInputs?.first(where: { $0.portName == name }) else { return }
        do { try session.setPreferredInput(port); refreshDevices() }
        catch { message = error.localizedDescription }
        #endif
    }

    func setGain(_ value: Float) {
        #if os(iOS)
        do { try AVAudioSession.sharedInstance().setInputGain(value); gain = value }
        catch { message = error.localizedDescription }
        #endif
    }
}

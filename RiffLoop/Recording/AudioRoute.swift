import AVFoundation

#if os(iOS)
struct AudioRoute: Equatable {
    let ports: [String]
    let rate: Double
    let channels: Int
    let safeMonitoring: Bool

    init(_ session: AVAudioSession) {
        let route = session.currentRoute
        ports = (route.inputs + route.outputs).map(\.uid)
        rate = session.sampleRate
        channels = session.inputNumberOfChannels
        safeMonitoring = !route.outputs.isEmpty && route.outputs.allSatisfy {
            [.headphones, .bluetoothA2DP, .bluetoothHFP, .usbAudio, .lineOut].contains($0.portType)
        }
    }

    /// The OS arbitrates preferences. Inspect the active route before building
    /// either endpoint. Playback still works if permission was declined.
    static func activate(_ settings: Preferences, input: Bool) throws -> AudioRoute {
        let session = AVAudioSession.sharedInstance()
        if input {
            var options: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothA2DP]
            #if compiler(>=6.2)
            options.insert(.allowBluetoothHFP)
            #else
            options.insert(.allowBluetooth)
            #endif
            try session.setCategory(.playAndRecord, mode: .measurement, options: options)
        } else {
            try session.setCategory(.playback, mode: .default)
        }
        try? session.setPreferredSampleRate(settings.sampleRate)
        try? session.setPreferredIOBufferDuration(Double(settings.bufferFrames) / settings.sampleRate)
        try session.setActive(true)
        if input && session.maximumInputNumberOfChannels > 0 {
            let count = min(settings.stereo ? 2 : 1, session.maximumInputNumberOfChannels)
            try? session.setPreferredInputNumberOfChannels(count)
        }
        return AudioRoute(session)
    }
}
#endif

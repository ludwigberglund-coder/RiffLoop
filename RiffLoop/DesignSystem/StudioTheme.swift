import SwiftUI

enum Ink {
    static let canvas = Color(rgb: 0x0B0B0F)
    static let panel = Color(rgb: 0x15151B)
    static let raised = Color(rgb: 0x22222B)
    static let line = Color.white.opacity(0.09)
    static let text = Color(rgb: 0xF5F5F7)
    static let muted = Color(rgb: 0xACACB9)
    static let mint = Color(rgb: 0x56E6C1)
    static let record = Color(rgb: 0xFF453A)
    static let play = Color(rgb: 0x30D158)
    static let dub = Color(rgb: 0xFF9F0A)
    static let colors = [mint, dub, Color(rgb: 0xBF8CFF), Color(rgb: 0xFFD658),
                         Color(rgb: 0x64D2FF), Color(rgb: 0xFF80AD),
                         Color(rgb: 0xB9F76C), Color(rgb: 0xFF8077)]

    static func track(_ index: Int) -> Color {
        colors.indices.contains(index) ? colors[index] : mint
    }
}

private extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

extension View {
    func studioSurface() -> some View {
        self.tint(Ink.mint).foregroundStyle(Ink.text).preferredColorScheme(.dark)
    }

    @ViewBuilder func numberPad() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad)
        #else
        self
        #endif
    }

    @ViewBuilder func compactTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

struct TouchStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ToolButton: View {
    let symbol: String
    let label: String
    var color = Ink.text
    var size: CGFloat = 19
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(_ symbol: String, _ label: String, color: Color = Ink.text, size: CGFloat = 19,
         action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.color = color
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(color.opacity(enabled ? 1 : 0.32))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TouchStyle())
        .accessibilityLabel(label)
    }
}

func loopTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00.0" }
    let ticks = Int(min(seconds, 86400) * 10)
    return String(format: "%d:%02d.%d", ticks / 600, (ticks / 10) % 60, ticks % 10)
}

func levelDescription(_ value: Double) -> String {
    value > 0.0001 ? String(format: "%+.1f dB", 20 * log10(value)) : "−∞ dB"
}

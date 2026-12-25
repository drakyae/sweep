import SwiftUI

extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

/// Colours of the page. Light only, for now.
enum Ink {
    static let window = Color(hex: 0xf0f0ee)
    static let sheet = Color.white
    static let field = Color(hex: 0xf5f5f3)
    static let pane = Color(hex: 0xf6f6f4)
    static let hover = Color(hex: 0xe4e4e1)
    static let button = Color(hex: 0xe6e6e3)
    static let buttonHover = Color(hex: 0xdadad6)
    static let active = Color(hex: 0xe4ecfb)
    static let activeChecked = Color(hex: 0xd9e5fb)
    static let box = Color(hex: 0xdededa)
    static let text = Color(hex: 0x17181a)
    static let soft = Color(hex: 0x5d5f63)
    static let red = Color(hex: 0xd93a22), redDeep = Color(hex: 0xc02f19)
    static let redPale = Color(hex: 0xfde1da), redText = Color(hex: 0xa02711)
    static let green = Color(hex: 0x0f7d64), greenPale = Color(hex: 0xd3ece2), greenText = Color(hex: 0x0c5945)
}

extension Animation {
    private static var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private static func curve(_ time: Double) -> Animation {
        calm ? .linear(duration: 0.001) : .timingCurve(0.32, 0.72, 0, 1, duration: time)
    }
    /// One feel for everything that moves.
    static var slide: Animation { curve(0.44) }
    static var glide: Animation { curve(0.36) }
    /// A long way: the preview from its place to the whole window.
    static var flight: Animation { curve(0.52) }
    static var tint: Animation { .easeOut(duration: calm ? 0.001 : 0.2) }
}

extension AnyTransition {
    /// Menus slide down from the bar and back up, always the same size.
    static var menu: AnyTransition { .offset(y: -26).combined(with: .opacity) }
    static var lift: AnyTransition {
        .asymmetric(insertion: .offset(y: 14).combined(with: .opacity), removal: .opacity)
    }
}

/// Every button of the page: a colour that crosses over and a small press.
struct Press: ButtonStyle {
    var fill = Color.clear
    var over = Ink.hover
    var text = Ink.text
    var textOver: Color?
    var radius: CGFloat = 13

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, style: self) }

    private struct Face: View {
        let configuration: Configuration
        let style: Press
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .foregroundStyle(hover && enabled ? style.textOver ?? style.text : style.text)
                .background(hover && enabled ? style.over : style.fill, in: .rect(cornerRadius: style.radius, style: .continuous))
                .contentShape(.rect(cornerRadius: style.radius))
                .scaleEffect(configuration.isPressed ? 0.965 : 1)
                .animation(.tint, value: hover)
                .animation(.glide, value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

extension ButtonStyle where Self == Press {
    static var primary: Press { Press(fill: Ink.text, over: Color(hex: 0x303236), text: .white, radius: 14) }
    static var secondary: Press { Press(fill: Ink.button, over: Ink.buttonHover, radius: 14) }
    static var small: Press { Press(fill: Color(hex: 0xe9e9e6), over: Ink.box, radius: 9) }
    static var bin: Press { Press(fill: Ink.redPale, over: Ink.red, text: Ink.redText, textOver: .white, radius: 12) }
    static var keep: Press { Press(fill: Ink.greenPale, over: Ink.green, text: Ink.greenText, textOver: .white, radius: 12) }
}

extension View {
    /// Something above the page. The shadow belongs to the sheet alone, not to what is written on it.
    func floating(_ color: Color, radius: CGFloat, blur: CGFloat, drop: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(color)
                .shadow(color: .black.opacity(0.24), radius: blur, y: drop)
        }
    }
}

struct Key: View {
    let name: String
    var body: some View {
        Text(name).font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 20)
            .background(.black.opacity(0.08), in: .rect(cornerRadius: 6))
    }
}

/// A weight that changes rolls to its new value.
struct Weight: View, Animatable {
    var bytes: Double
    init(_ bytes: Int64) { self.bytes = Double(bytes) }
    nonisolated var animatableData: Double { get { bytes } set { bytes = newValue } }
    var body: some View { Text(Say.weight(Int64(max(0, bytes)))).monospacedDigit() }
}

struct Tick: View {
    let on: Bool
    var fill = Ink.box
    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Ink.text : fill)
            .frame(width: 20, height: 20)
            .overlay {
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0)
            }
            .animation(.tint, value: on)
    }
}

/// The small square with a folded corner, for the legend.
struct Dot: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([.init(x: r.minX, y: r.minY), .init(x: r.minX + r.width * 0.62, y: r.minY),
                        .init(x: r.maxX, y: r.minY + r.height * 0.38), .init(x: r.maxX, y: r.maxY), .init(x: r.minX, y: r.maxY)])
            p.closeSubpath()
        }
    }
}

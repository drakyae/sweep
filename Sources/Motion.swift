import SwiftUI

/// Where things are on the page, so something can travel from one place to another. Nobody redraws for this.
@MainActor
enum Frames {
    static var all: [String: CGRect] = [:]
    fileprivate static var owner: [String: UUID] = [:]
    nonisolated static let space = "page"
}

extension View {
    func tracked(_ key: String) -> some View { modifier(Tracked(key: key)) }

    /// Starts where another thing was and comes to its own place.
    func arriving(from: CGRect?) -> some View { modifier(Arriving(from: from)) }

    /// Comes in with a small rise, a moment after the one before.
    func rising(_ delay: Double) -> some View { modifier(Rising(delay: delay)) }
}

private struct Tracked: ViewModifier {
    let key: String
    @State private var me = UUID()
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Frames.space)) } action: { Frames.all[key] = $0; Frames.owner[key] = me }
            // A view that fades away leaves after the next one has come: it must not take that one's place with it.
            .onDisappear { if Frames.owner[key] == me { Frames.all[key] = nil; Frames.owner[key] = nil } }
    }
}

private struct Arriving: ViewModifier {
    @State private var from: CGRect?
    @State private var home: CGRect?
    @State private var landed = false
    init(from: CGRect?) { _from = State(initialValue: from) }

    func body(content: Content) -> some View {
        let away = landed ? nil : home.flatMap { home in from.map { (home, $0) } }
        content
            .scaleEffect(away.map { $0.1.width / max(1, $0.0.width) } ?? 1)
            .offset(x: away.map { $0.1.midX - $0.0.midX } ?? 0, y: away.map { $0.1.midY - $0.0.midY } ?? 0)
            .opacity(from != nil && home == nil ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Frames.space)) } action: { frame in
                guard home == nil else { return }
                home = frame
                withAnimation(.slide) { landed = true }
            }
    }
}

private struct Rising: ViewModifier {
    let delay: Double
    @State private var up = false
    func body(content: Content) -> some View {
        content.opacity(up ? 1 : 0).offset(y: up ? 0 : 14)
            .onAppear { withAnimation(.slide.delay(delay)) { up = true } }
    }
}

/// A binned file on its way to the Trash.
struct FlightView: View {
    let flight: Desk.Flight
    @State private var part = 0.0

    var body: some View {
        Face42(item: flight.item, badge: false)
            .modifier(Path(part: part, from: flight.from, to: flight.to))
            .onAppear {
                withAnimation(.timingCurve(0.5, 0, 0.3, 1, duration: 0.52).delay(flight.delay)) { part = 1 }
            }
            .allowsHitTesting(false)
    }

    private struct Path: ViewModifier, Animatable {
        var part: Double
        let from, to: CGRect
        nonisolated var animatableData: Double { get { part } set { part = newValue } }

        func body(content: Content) -> some View {
            let dx = to.midX - from.midX, dy = to.midY - from.midY, a = 2 * (1 - part) * part, b = part * part
            content
                .scaleEffect(1 - 0.65 * part * part)
                .opacity(part < 0.6 ? 1 : max(0, 1 - (part - 0.6) / 0.4))
                .position(x: from.midX + dx * (0.45 * a + b), y: from.midY + (dy * 0.7 - 30) * a + dy * b)
        }
    }
}

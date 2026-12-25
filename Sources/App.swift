import SwiftUI

@main
struct SweepApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var desk = Desk()

    var body: some Scene {
        Window("Sweep", id: "main") {
            Page(desk: desk)
                .onAppear { Keys.attach(to: desk); desk.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .undoRedo) {}
            CommandGroup(replacing: .newItem) {
                Button("Scegli una cartella") { desk.pickFolder() }.keyboardShortcut("o")
            }
        }
    }

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    }
}

import AppKit

/// The keyboard of the page. While you are typing it belongs to the search field.
@MainActor
enum Keys {
    private static var monitor: Any?

    static func attach(to desk: Desk) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let code = event.keyCode, command = event.modifierFlags.contains(.command), again = event.isARepeat, shift = event.modifierFlags.contains(.shift)
            let taken = MainActor.assumeIsolated { handle(code, command, again, desk, shift: shift) }
            return taken ? nil : event
        }
    }

    static func handle(_ code: UInt16, _ command: Bool, _ again: Bool, _ desk: Desk, shift: Bool = false) -> Bool {
        guard NSApp.modalWindow == nil, desk.stage != .welcome, desk.stage != .weighing else { return false }
        let writing = NSApp.keyWindow?.firstResponder is NSTextView

        if code == 53 { return again || escape(desk, writing) }
        guard desk.stage == .ready else { return false }
        if desk.zoomed != nil {
            if code == 49, !again { desk.zoom(nil) }
            return !command
        }
        if desk.asking || desk.comparing != nil { return !command }
        if command {
            if code == 3 { if shift { desk.look(everywhere: true) }; desk.wantsSearch += 1; return true }
            if code == 0, !writing { desk.selectAll(); return true }
            return false
        }
        // From the search field the arrows go to the list, everything else is text.
        if writing, code != 125, code != 126 { return false }
        guard desk.menu == nil else { return false }
        if desk.mode == .swipe, !desk.inBin {
            switch code {
            case 123: if !again { desk.decide(.trash) }; return true
            case 124: if !again { desk.decide(.keep) }; return true
            case 2: if !again { desk.decide(.postpone) }; return true
            case 49: if !again, let item = desk.focused { desk.zoom(item) }; return true
            default: return false
            }
        }

        switch code {
        case 126: desk.step(-1); return true
        case 125: desk.step(1); return true
        case 49: if !again, let item = desk.focused { desk.zoom(item) }; return true
        case 51 where !desk.inBin:
            // Holding the key down never bins a second file.
            if !again { if desk.selection.isEmpty { desk.decide(.trash) } else { desk.decideSelection(.trash) } }
            return true
        default: return false
        }
    }

    private static func escape(_ desk: Desk, _ writing: Bool) -> Bool {
        if desk.zoomed != nil { desk.zoom(nil) }
        else if desk.asking { desk.ask(false) }
        else if desk.comparing != nil { desk.compare(nil) }
        else if desk.menu != nil { desk.show(nil) }
        else if !desk.selection.isEmpty { desk.clearSelection() }
        else if desk.everywhere, !desk.inBin { desk.look(everywhere: false); desk.search(""); NSApp.keyWindow?.makeFirstResponder(nil) }
        else if writing { desk.search(""); NSApp.keyWindow?.makeFirstResponder(nil) }
        else if desk.parentName != nil, !desk.inBin { desk.leave() }
        else { return false }
        return true
    }
}

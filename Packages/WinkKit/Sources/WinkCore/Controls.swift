import AppKit
import SwiftUI

/// Click it, press the keys you want, done. Esc leaves it as it was.
public struct ShortcutField: View {
    let label: String
    @Binding var shortcut: Shortcut
    @State private var monitor: Any?

    public init(label: String, shortcut: Binding<Shortcut>) {
        self.label = label
        _shortcut = shortcut
    }

    public var body: some View {
        Button { monitor == nil ? listen() : stop() } label: {
            Text(monitor == nil ? shortcut.display : "Type shortcut")
                .monospaced(monitor == nil)
                .frame(minWidth: 70)
        }
        .accessibilityLabel("Shortcut for \(label), \(shortcut.display)")
        .help("Click, then press the keys you want. Esc cancels.")
        .onDisappear(perform: stop)
    }

    private func listen() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
            if event.keyCode == 53 { stop(); return nil }
            // A plain letter would stop you typing it anywhere else.
            guard !flags.intersection([.control, .option, .command]).isEmpty,
                  let letter = event.charactersIgnoringModifiers?.uppercased(), !letter.isEmpty else { NSSound.beep(); return nil }
            shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: flags.rawValue, label: letter == " " ? "Space" : letter)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

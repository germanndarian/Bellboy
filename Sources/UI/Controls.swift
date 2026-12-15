import AppKit
import SwiftUI

/// Click it, press the keys you want, done. Esc leaves it as it was.
struct ShortcutField: View {
    let label: String
    @Binding var shortcut: Shortcut
    @State private var monitor: Any?

    var body: some View {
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

/// The coloured rounded square in front of each sidebar item, like System Settings.
struct SidebarIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(color.gradient, in: .rect(cornerRadius: 5, style: .continuous))
    }
}

/// Seven small buttons, one per weekday, in the order your Mac's calendar uses.
struct WeekdayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        let calendar = Calendar.current
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        HStack(spacing: 4) {
            ForEach(order, id: \.self) { day in
                let on = days.contains(day)
                Button(calendar.veryShortWeekdaySymbols[day - 1]) {
                    if on { days.remove(day) } else { days.insert(day) }
                }
                .buttonStyle(.borderless)
                .frame(width: 26, height: 26)
                .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: .circle)
                .foregroundStyle(on ? .white : .primary)
                .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

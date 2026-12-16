import AppKit
import Observation
import SwiftUI
import BellboyCore

/// One hidden app in the Blink bar.
struct BarApp: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: NSImage

    static func == (a: BarApp, b: BarApp) -> Bool { a.id == b.id && a.name == b.name }

    /// Made-up apps for test runs and pictures, so nobody's own apps end up in them.
    static let samples: [BarApp] = [
        ("Clouds", "cloud.fill", NSColor.systemBlue), ("Keys", "key.fill", .systemGray), ("Parcels", "shippingbox.fill", .systemBrown),
        ("Notes", "note.text", .systemYellow), ("Radio", "dot.radiowaves.left.and.right", .systemPink),
    ].map { name, symbol, color in
        let icon = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 5), xRadius: 13, yRadius: 13).fill()
            let look = NSImage.SymbolConfiguration(pointSize: 26, weight: .semibold).applying(.init(paletteColors: [.white]))
            if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) {
                glyph.draw(in: NSRect(x: rect.midX - glyph.size.width / 2, y: rect.midY - glyph.size.height / 2, width: glyph.size.width, height: glyph.size.height))
            }
            return true
        }
        return BarApp(id: "sample.\(name)", name: name, icon: icon)
    }
}

/// Which apps match what you typed: names that start with it first, then names that contain it.
nonisolated enum BarSearch {
    static func filter<T>(_ items: [T], name: (T) -> String, query: String) -> [T] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return items }
        let starts = items.filter { name($0).range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        let contains = items.filter { item in
            name(item).range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                && !starts.contains { name($0) == name(item) }
        }
        return starts + contains
    }
}

@Observable
final class BarModel {
    var query = ""
    var apps: [BarApp] = []
    var shown: [BarApp] { BarSearch.filter(apps, name: \.name, query: query) }
}

/// A small glass panel under the menu bar with the apps whose icons Blink hides.
/// Type to find one, click it or press Return to open its icon.
final class BlinkBar {
    private let window = PopupWindow(size: NSSize(width: 300, height: 200))
    private let model = BarModel()
    var open: (String) -> Void = { _ in }
    var showAll: () -> Void = {}
    var openSettings: () -> Void = {}

    init() {
        let host = NSHostingView(rootView: BarView(model: model,
                                                   open: { [weak self] id in self?.choose(id) },
                                                   showAll: { [weak self] in self?.window.dismiss(); self?.showAll() },
                                                   settings: { [weak self] in self?.window.dismiss(); self?.openSettings() },
                                                   resize: { [weak self] size in self?.resize(size) }))
        host.sizingOptions = [.intrinsicContentSize]
        window.contentView = host
    }

    var isOpen: Bool { window.isVisible }
    var justClosedByClick: Bool { window.justClosedByClick }

    func toggle(under anchor: NSRect, apps: [BarApp]) {
        if isOpen { window.dismiss(); return }
        model.query = ""
        model.apps = apps
        window.present(under: anchor)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKey()
    }

    func close() { window.dismiss() }

    private func choose(_ id: String) {
        window.dismiss()
        open(id)
    }

    private func resize(_ size: CGSize) {
        guard size.height > 0 else { return }
        if window.isVisible { window.place(size: size) } else { window.setContentSize(size) }
    }
}

private struct BarView: View {
    @Bindable var model: BarModel
    let open: (String) -> Void
    let showAll: () -> Void
    let settings: () -> Void
    let resize: (CGSize) -> Void
    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Find a hidden icon", text: $model.query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onSubmit { if let first = model.shown.first { open(first.id) } }
            if model.apps.isEmpty {
                Text("No icons are hidden. Pick apps to hide in Blink's settings.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else if model.shown.isEmpty {
                Text("Nothing matches “\(model.query)”.").font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(model.shown) { app in
                            BarRow(app: app, isFirst: app.id == model.shown.first?.id && !model.query.isEmpty) { open(app.id) }
                        }
                    }
                }
                .frame(maxHeight: 8 * 30)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("Show All in the Menu Bar", action: showAll).buttonStyle(.borderless)
                Spacer()
                Button("Settings…", action: settings).buttonStyle(.borderless)
            }
            .font(.callout)
        }
        .padding(12)
        .frame(width: 300)
        .fixedSize(horizontal: true, vertical: true)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
        .onGeometryChange(for: CGSize.self, of: \.size, action: resize)
        .onAppear { searching = true }
    }
}

private struct BarRow: View {
    let app: BarApp
    let isFirst: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                Text(app.name).lineLimit(1)
                Spacer()
                if isFirst { Text("↩").foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(hovered || isFirst ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel("Open \(app.name)'s menu bar icon")
    }
}

/// Opens an app's menu bar icon the way a click would, through Accessibility.
nonisolated enum MenuExtras {
    static var allowed: Bool { AXIsProcessTrusted() }

    static func askForAccess() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// True if the app has at least one menu bar icon. Needs Accessibility.
    static func hasIcon(pid: pid_t) -> Bool { firstIcon(pid: pid) != nil }

    @discardableResult
    static func press(pid: pid_t) -> Bool {
        guard let icon = firstIcon(pid: pid) else { return false }
        return AXUIElementPerformAction(icon, kAXPressAction as CFString) == .success
    }

    private static func firstIcon(pid: pid_t) -> AXUIElement? {
        guard allowed else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var bar: CFTypeRef?
        // An undocumented attribute, so check what came back before treating it as an element.
        guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &bar) == .success, let bar,
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return nil }
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success else { return nil }
        return (children as? [AXUIElement])?.first
    }
}

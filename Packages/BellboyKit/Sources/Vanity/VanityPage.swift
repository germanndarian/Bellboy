import AppKit
import SwiftUI
import BellboyCore

/// Vanity's page in Settings.
struct VanityPage: View {
    @Bindable var settings: VanitySettings
    let cameras: CameraList

    var body: some View {
        Group {
        Section {
            Picker("Camera", selection: $settings.camera) {
                Text("Choose for me").tag("")
                ForEach(cameras.cameras) { Text($0.name).tag($0.id) }
                if !settings.camera.isEmpty, !cameras.cameras.contains(where: { $0.id == settings.camera }) {
                    Text("Not connected").tag(settings.camera)
                }
            }
            Toggle("Flip like a mirror", isOn: $settings.mirrorFlip)
            Picker("Zoom", selection: $settings.mirrorZoom) {
                ForEach([1.0, 1.25, 1.5, 2.0], id: \.self) { Text(MirrorController.zoomTitle($0)).tag($0) }
            }
        } header: {
            Text("Camera")
        } footer: {
            Text("Choose for me uses the MacBook's camera, or an external one when the lid is closed. Turn off Flip to see yourself the way others see you on a call.").foregroundStyle(.secondary)
        }

        Section {
            Picker("Shape", selection: $settings.mirrorShape) {
                ForEach(MirrorShape.allCases) { Text($0.title).tag($0) }
            }
            Picker("Size", selection: sizeBinding) {
                // The sizes are stored as Double, so the tags must be Double too or nothing matches.
                ForEach(MirrorController.presets, id: \.1) { Text($0.0).tag(Double($0.1)) }
                if !MirrorController.presets.contains(where: { Double($0.1) == settings.mirrorWidth }) {
                    Text("Your size").tag(settings.mirrorWidth)
                }
            }
            Picker("Light ring", selection: $settings.mirrorLight) {
                ForEach(MirrorLight.allCases) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Look")
        } footer: {
            Text("Drag the mirror's edges or pinch on it for any size in between. The light ring is a white glow that brightens your face in a dark room.").foregroundStyle(.secondary)
        }

        Section {
            Toggle("Close when I click somewhere else", isOn: $settings.mirrorClosesOnClick)
            Picker("Close by itself after", selection: $settings.mirrorAutoClose) {
                Text("Never").tag(0)
                Text("10 seconds").tag(10)
                Text("30 seconds").tag(30)
                Text("1 minute").tag(60)
            }
            Toggle("Keep it open as a window I can move", isOn: $settings.mirrorFloats)
            Toggle("Save photos to Pictures › Bellboy", isOn: $settings.savePhotos)
            LabeledContent("Shortcut") { ShortcutField(label: "Mirror", shortcut: $settings.mirrorShortcut) }
        } header: {
            Text("Opening and closing")
        } footer: {
            Text("As a window, the mirror stays on top until you close it, and you can drag it anywhere. Press Space while the mirror is open to take a photo of exactly what it shows. Photos always go to the clipboard. Right-click the mirror for all of this, and for Apple's Video Effects.").foregroundStyle(.secondary)
        }
        }
    }

    private var sizeBinding: Binding<Double> {
        Binding(get: { settings.mirrorWidth }, set: { settings.mirrorWidth = $0 })
    }
}

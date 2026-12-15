import AVFoundation
import AppKit
import BellboyCore
import Observation
import SwiftUI

/// The camera for the setup's preview. It runs only while the preview is on screen,
/// and never asks for permission itself: without it, nothing starts.
@Observable
final class CameraPreviewModel {
    enum State: Equatable { case idle, starting, running, noCamera, failed(String) }
    private(set) var state = State.idle

    @ObservationIgnored let feed = CameraFeed()
    @ObservationIgnored private let settings: VanitySettings
    @ObservationIgnored private let cameras: CameraList
    /// Goes up on every start and stop, so a slow camera can't report into a preview that is already gone.
    @ObservationIgnored private var turn = 0

    init(settings: VanitySettings, cameras: CameraList) {
        self.settings = settings
        self.cameras = cameras
    }

    var flip: Bool { settings.mirrorFlip }

    func start() {
        guard state != .starting, state != .running,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        turn += 1
        let mine = turn
        cameras.refresh()
        guard let camera = Camera.choose(from: cameras.cameras, preferred: settings.camera, lidClosed: Mac.lidClosed) else {
            state = .noCamera
            return
        }
        state = .starting
        feed.start(camera.id) { [weak self] running in
            guard let self, mine == turn else { return }
            state = running ? .running : .failed(camera.name)
        }
    }

    /// Lets go of the camera, so its light goes out.
    func stop() {
        turn += 1
        if state == .starting || state == .running { feed.stop() }
        state = .idle
    }
}

/// A small live picture in the mirror's own shape, so you see the camera works before you ever open the mirror.
struct SetupCameraPreview: View {
    let model: CameraPreviewModel

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Color(hex: 0x2A2C30)
                CameraLayerView(session: model.feed.session, isRunning: model.state == .running, flip: model.flip)
                    .opacity(model.state == .running ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: model.state)
                switch model.state {
                case .idle, .starting: ProgressView().controlSize(.small).colorScheme(.dark)
                case .running: EmptyView()
                case .noCamera: message(Mac.lidClosed ? "Open the lid or plug in a camera to see yourself here." : "No camera found.")
                case .failed(let name): message("\(name) didn't start.")
                }
            }
            .frame(width: 224, height: 126)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.primary.opacity(0.12), lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.state == .running ? "Live picture from your camera" : "Camera preview")
            Text("This is what the mirror shows. The camera turns off when you continue.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.white).multilineTextAlignment(.center).padding(14)
    }
}

/// The camera's picture, drawn by AVFoundation itself.
private struct CameraLayerView: NSViewRepresentable {
    let session: AVCaptureSession
    let isRunning: Bool
    let flip: Bool

    func makeNSView(context: Context) -> LayerHost { LayerHost(session: session) }

    func updateNSView(_ view: LayerHost, context: Context) {
        // The connection only exists once the camera runs. Flipped, it moves like a real mirror.
        guard isRunning, let connection = view.preview.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = flip
    }

    final class LayerHost: NSView {
        let preview = AVCaptureVideoPreviewLayer()

        init(session: AVCaptureSession) {
            super.init(frame: .zero)
            // Give the view its layer first, so the camera's layer has somewhere to go right away.
            let root = CALayer()
            layer = root
            wantsLayer = true
            preview.session = session
            preview.videoGravity = .resizeAspectFill
            root.addSublayer(preview)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
        }
    }
}

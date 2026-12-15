import AVFoundation
import CoreImage
import Observation
import BellboyCore

nonisolated struct Camera: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case builtIn, external, phone }
    let id: String
    let name: String
    let kind: Kind

    /// Your pick if it can see you, otherwise the best one that can.
    /// The MacBook's own camera sees nothing with the lid closed.
    static func choose(from cameras: [Camera], preferred: String, lidClosed: Bool) -> Camera? {
        let usable = cameras.filter { !(lidClosed && $0.kind == .builtIn) }
        if let pick = usable.first(where: { $0.id == preferred }) { return pick }
        let order: [Kind] = lidClosed ? [.external, .phone] : [.builtIn, .external, .phone]
        return order.lazy.compactMap { kind in usable.first { $0.kind == kind } }.first
    }
}

/// Keeps the list of connected cameras up to date.
@Observable
final class CameraList {
    private(set) var cameras: [Camera] = []

    init(sample: [Camera]) { cameras = sample }

    init() {
        refresh()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    func refresh() {
        let search = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video, position: .unspecified)
        cameras = search.devices.map { device in
            let kind: Camera.Kind = switch device.deviceType {
            case .builtInWideAngleCamera: .builtIn
            case .continuityCamera: .phone
            default: .external
            }
            return Camera(id: device.uniqueID, name: device.localizedName, kind: kind)
        }
    }
}

/// Runs the camera off the main thread, because starting one can take a second.
/// Also hands out single frames for photos. Frames are only looked at when a photo is asked for.
nonisolated final class CameraFeed: NSObject, @unchecked Sendable, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Bellboy.camera")
    private let frames = AVCaptureVideoDataOutput()
    private let renderer = CIContext()
    /// Waiting photo requests. Only touched on `queue`.
    private var waiting: [@MainActor @Sendable (CGImage?) -> Void] = []

    override init() {
        super.init()
        frames.alwaysDiscardsLateVideoFrames = true
        frames.setSampleBufferDelegate(self, queue: queue)
    }

    func start(_ id: String, done: @escaping @MainActor (Bool) -> Void) {
        queue.async { [self] in
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.sessionPreset = .high
            var ready = false
            if let device = AVCaptureDevice(uniqueID: id), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                ready = true
            }
            if !session.outputs.contains(frames), session.canAddOutput(frames) { session.addOutput(frames) }
            session.commitConfiguration()
            if ready { session.startRunning() }
            let running = session.isRunning
            Task { @MainActor in done(running) }
        }
    }

    /// The next frame from the camera, as the camera sees it (not flipped). Nil if none comes.
    func grab(_ done: @escaping @MainActor @Sendable (CGImage?) -> Void) {
        queue.async { [self] in
            guard session.isRunning else { Task { @MainActor in done(nil) }; return }
            waiting.append(done)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !waiting.isEmpty, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let picture = CIImage(cvPixelBuffer: pixels)
        let image = renderer.createCGImage(picture, from: picture.extent)
        let calls = waiting
        waiting = []
        Task { @MainActor in calls.forEach { $0(image) } }
    }

    /// Lets go of the camera completely, so its light goes out.
    func stop() {
        queue.async { [self] in
            session.stopRunning()
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.commitConfiguration()
            let calls = waiting
            waiting = []
            Task { @MainActor in calls.forEach { $0(nil) } }
        }
    }
}

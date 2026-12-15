import AVFoundation
import AppKit
import Testing
import BellboyCore
@testable import Vanity

struct CameraTests {
    private let mac = Camera(id: "mac", name: "MacBook", kind: .builtIn)
    private let webcam = Camera(id: "c922", name: "C922", kind: .external)
    private let phone = Camera(id: "phone", name: "iPhone", kind: .phone)

    @Test func choosesACameraThatCanSeeYou() {
        let all = [phone, webcam, mac]
        #expect(Camera.choose(from: all, preferred: "", lidClosed: false) == mac)
        #expect(Camera.choose(from: all, preferred: "", lidClosed: true) == webcam)
        #expect(Camera.choose(from: [mac, phone], preferred: "", lidClosed: true) == phone)
        #expect(Camera.choose(from: all, preferred: "phone", lidClosed: false) == phone)
        #expect(Camera.choose(from: all, preferred: "mac", lidClosed: true) == webcam)
        #expect(Camera.choose(from: all, preferred: "gone", lidClosed: false) == mac)
        #expect(Camera.choose(from: [mac], preferred: "", lidClosed: true) == nil)
    }
}

struct VanityShapeTests {
    @Test func circleMirrorIsSquare() {
        #expect(MirrorController.size(width: 220, shape: .circle) == NSSize(width: 220, height: 220))
        #expect(MirrorController.size(width: 100, shape: .circle).width == 160)
        #expect(MirrorController.zoomTitle(1) == "Actual Size")
        #expect(MirrorController.zoomTitle(1.5) == "1.5×")
    }

    @Test func photoMatchesWhatTheMirrorShowed() {
        // A 1920 × 1080 camera in a 16:9 mirror: the whole frame.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 300, height: 169), zoom: 1).width >= 1916)
        // The same camera in a circle: the middle square.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 220, height: 220), zoom: 1) == CGRect(x: 420, y: 0, width: 1080, height: 1080))
        // Zoomed 2×: half of that, still in the middle.
        #expect(Photo.crop(image: CGSize(width: 1920, height: 1080), view: CGSize(width: 220, height: 220), zoom: 2) == CGRect(x: 690, y: 270, width: 540, height: 540))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9, minute: 10, second: 22))!
        #expect(Photo.fileName(for: date, calendar: calendar) == "Bellboy 2026-12-15 at 09.10.22.jpg")
    }
}

@MainActor struct VanityWindowTests {
    @Test func popupsStayOnScreen() {
        let area = NSRect(x: 0, y: 0, width: 1512, height: 950), size = NSSize(width: 328, height: 400)
        let middle = PopupWindow.frame(size: size, under: NSRect(x: 700, y: 950, width: 30, height: 30), in: area)
        #expect(middle.midX == 715 && middle.maxY == 944)
        let edge = PopupWindow.frame(size: size, under: NSRect(x: 1490, y: 950, width: 30, height: 30), in: area)
        #expect(edge.maxX == 1504)
    }

    @Test func iconClickThatClosedAPopupDoesNotReopenIt() {
        #expect(PopupWindow.isSameClick(closedAt: 100, now: 100.15))
        #expect(!PopupWindow.isSameClick(closedAt: 100, now: 101))
        #expect(!PopupWindow.isSameClick(closedAt: 100, now: 99))
        #expect(!PopupWindow.isSameClick(closedAt: nil, now: 100))
    }

    @Test func mirrorKeepsItsShapeAndLimits() {
        #expect(MirrorController.size(width: 300) == NSSize(width: 300, height: 169))
        #expect(MirrorController.size(width: 50) == NSSize(width: 160, height: 90))
        #expect(MirrorController.size(width: 5000).width == 960)
    }

    @Test func mirrorEdgesResizeTheRightWay() throws {
        let bounds = NSRect(x: 0, y: 0, width: 300, height: 169)
        #expect(MirrorEdge(at: NSPoint(x: 150, y: 80), in: bounds) == nil)
        #expect(MirrorEdge(at: NSPoint(x: 150, y: 165), in: bounds) == nil)
        let corner = try #require(MirrorEdge(at: NSPoint(x: 295, y: 4), in: bounds))
        #expect(corner == MirrorEdge(right: true, bottom: true))
        // Dragging the right edge 50 points out grows the centred mirror by 100.
        #expect(MirrorEdge(right: true).width(from: 300, moved: NSPoint(x: 50, y: 0)) == 400)
        #expect(MirrorEdge(left: true).width(from: 300, moved: NSPoint(x: 50, y: 0)) == 200)
        // Dragging the bottom down 90 points makes it 160 wider.
        #expect(MirrorEdge(bottom: true).width(from: 300, moved: NSPoint(x: 0, y: -90)) == 460)
    }
}

@MainActor struct CameraPreviewTests {
    /// The setup's preview must never be what asks for the camera: without permission it stays off.
    @Test func previewStaysOffWithoutPermission() {
        guard AVCaptureDevice.authorizationStatus(for: .video) != .authorized else { return }
        let defaults = UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "bellboy-tests-\(UUID().uuidString)").path)!
        let model = CameraPreviewModel(settings: VanitySettings(defaults: defaults), cameras: CameraList(sample: []))
        model.start()
        #expect(model.state == .idle)
        model.stop()
        #expect(model.state == .idle)
    }
}

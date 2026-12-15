import CoreGraphics
import Foundation
import IOKit
import BellboyCore

/// Talks to a monitor over its cable (DDC/CI), the same way its own buttons would.
/// Apple has no public call for this, so the functions are looked up by name.
nonisolated enum DDC {
    static let brightness: UInt8 = 0x10
    static let contrast: UInt8 = 0x12
    static let volume: UInt8 = 0x62
    private static let chip: UInt32 = 0x37
    private static let host: UInt8 = 0x51

    struct Reading: Equatable {
        var current: Int
        var max: Int
    }

    // MARK: Messages

    static func readRequest(_ code: UInt8, strict: Bool) -> [UInt8] {
        // Many monitors expect this checksum to leave out the host address. Others follow the standard.
        seal([0x82, 0x01, code], start: strict ? 0x6E ^ host : 0x6E)
    }

    static func writeRequest(_ code: UInt8, value: Int) -> [UInt8] {
        let value = UInt16(clamping: value)
        return seal([0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)], start: 0x6E ^ host)
    }

    private static func seal(_ body: [UInt8], start: UInt8) -> [UInt8] {
        body + [body.reduce(start, ^)]
    }

    /// Reads a monitor's answer, or nil if it is damaged or about something else.
    static func parse(_ reply: [UInt8], code: UInt8) -> Reading? {
        guard reply.count == 11, reply[2] == 0x02, reply[3] == 0x00, reply[4] == code,
              reply.dropLast().reduce(0x50, ^) == reply[10] else { return nil }
        let reading = Reading(current: Int(reply[8]) << 8 | Int(reply[9]), max: Int(reply[6]) << 8 | Int(reply[7]))
        return reading.max > 0 ? reading : nil
    }

    // MARK: Connection

    /// An open line to one monitor. Only ever used from BrightnessWorker's queue.
    final class Line: @unchecked Sendable {
        private let service: CFTypeRef
        init(service: CFTypeRef) { self.service = service }

        func read(_ code: UInt8) -> Reading? {
            for attempt in 0..<6 {
                guard send(DDC.readRequest(code, strict: attempt % 2 == 1)) else { usleep(20_000); continue }
                usleep(50_000)
                var reply = [UInt8](repeating: 0, count: 11)
                if Calls.read?(service, DDC.chip, 0, &reply, UInt32(reply.count)) == KERN_SUCCESS,
                   let reading = DDC.parse(reply, code: code) { return reading }
                usleep(20_000)
            }
            return nil
        }

        @discardableResult
        func write(_ code: UInt8, value: Int) -> Bool { send(DDC.writeRequest(code, value: value)) }

        private func send(_ message: [UInt8]) -> Bool {
            var message = message, sent = false
            for _ in 0..<2 {
                usleep(10_000)
                if Calls.write?(service, DDC.chip, UInt32(DDC.host), &message, UInt32(message.count)) == KERN_SUCCESS { sent = true }
            }
            return sent
        }
    }

    private enum Calls {
        typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
        typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> kern_return_t
        static let create = find("IOAVServiceCreateWithService", as: Create.self)
        static let read = find("IOAVServiceReadI2C", as: Transfer.self)
        static let write = find("IOAVServiceWriteI2C", as: Transfer.self)

        static func find<T>(_ name: String, as type: T.Type) -> T? {
            dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
        }
    }

    // MARK: Matching monitors to lines

    /// Opens a line for every external display that has one.
    /// macOS names a display's picture output "dispext0" and its control line "dcpext0", so the numbers pair them up.
    static func lines(for displays: [CGDirectDisplayID]) -> [CGDirectDisplayID: Line] {
        let services = externalServices()
        var lines: [CGDirectDisplayID: Line] = [:]
        for display in displays {
            if let output = outputNumber(of: display), let service = services[output] { lines[display] = Line(service: service) }
        }
        if lines.isEmpty, displays.count == 1, services.count == 1, let only = services.values.first {
            lines[displays[0]] = Line(service: only)
        }
        return lines
    }

    static func number(after prefix: String, in path: String) -> Int? {
        guard let range = path.range(of: prefix) else { return nil }
        return Int(path[range.upperBound...].prefix(while: \.isNumber))
    }

    private static func outputNumber(of display: CGDirectDisplayID) -> Int? {
        typealias Info = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?
        guard let library = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW),
              let symbol = dlsym(library, "CoreDisplay_DisplayCreateInfoDictionary"),
              let info = unsafeBitCast(symbol, to: Info.self)(display)?.takeRetainedValue() as? [String: Any],
              let location = info["IODisplayLocation"] as? String else { return nil }
        return number(after: "dispext", in: location)
    }

    private static func externalServices() -> [Int: CFTypeRef] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }
        var found: [Int: CFTypeRef] = [:]
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard location == "External",
                  let path = IORegistryEntryCopyPath(entry, kIOServicePlane)?.takeRetainedValue() as String?,
                  let number = number(after: "dcpext", in: path),
                  let service = Calls.create?(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
            found[number] = service
        }
        return found
    }
}

import Foundation
import IOKit
import Synchronization

/// One value of the SMC, the chip that runs the fans and reads the sensors: its type and its raw bytes.
public struct SMCValue: Equatable, Sendable {
    public let type: String
    public let bytes: [UInt8]

    public init(type: String, bytes: [UInt8]) {
        self.type = type
        self.bytes = bytes
    }

    /// The number in it, for the types fans and temperatures use.
    public var number: Double? {
        switch type {
        case "flt ":
            guard bytes.count == 4 else { return nil }
            let value = Float(bitPattern: bytes.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) })
            return value.isFinite ? Double(value) : nil
        case "ui8 ", "ui16", "ui32":
            guard !bytes.isEmpty, bytes.count <= 4 else { return nil }
            return Double(bytes.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
        case "fpe2":
            guard bytes.count == 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        case "sp78":
            guard bytes.count == 2 else { return nil }
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256
        default:
            return nil
        }
    }

    /// The bytes for a number in this value's type, or nil for a type that is never written.
    public func encoding(_ number: Double) -> [UInt8]? {
        guard number.isFinite, number >= 0 else { return nil }
        switch type {
        case "flt ":
            let bits = Float(number).bitPattern
            return (0..<4).map { UInt8(truncatingIfNeeded: bits >> (8 * UInt32($0))) }
        case "ui8 ":
            return number <= 255 ? [UInt8(number)] : nil
        case "fpe2":
            guard number < 16384 else { return nil }
            let raw = UInt16(number * 4)
            return [UInt8(raw >> 8), UInt8(raw & 0xff)]
        default:
            return nil
        }
    }
}

/// Reading and writing SMC values. The tests pass a made-up one, so they never touch a real fan.
public protocol SMCAccess: Sendable {
    func read(_ key: String) -> SMCValue?
    /// Only works as root, so only the helper ever gets a true here.
    func write(_ key: String, _ bytes: [UInt8]) -> Bool
    /// Every key this Mac has. Slow (a few thousand calls), so ask once and keep the answer.
    func allKeys() -> [String]
}

/// The Mac's real SMC. Anyone may read it; macOS refuses writes from anyone but root.
public final class SMC: SMCAccess, @unchecked Sendable {
    private struct Info { var size: UInt32, type: UInt32 }
    private static let structSize = 80
    private let connection: io_connect_t
    private let infos = Mutex<[String: Info]>([:])

    /// Nil when this Mac has no SMC to talk to.
    public init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    public func read(_ key: String) -> SMCValue? {
        guard let code = Self.code(key), let info = info(key, code) else { return nil }
        var input = Self.request(code, command: 5)
        Self.put(info.size, in: &input, at: 28)
        guard let output = call(input) else { return nil }
        return SMCValue(type: Self.name(info.type), bytes: Array(output[48..<48 + Int(info.size)]))
    }

    public func write(_ key: String, _ bytes: [UInt8]) -> Bool {
        guard let code = Self.code(key), let info = info(key, code), bytes.count == Int(info.size) else { return false }
        var input = Self.request(code, command: 6)
        Self.put(info.size, in: &input, at: 28)
        input.replaceSubrange(48..<48 + bytes.count, with: bytes)
        return call(input) != nil
    }

    public func allKeys() -> [String] {
        guard let count = read("#KEY")?.number else { return [] }
        return (0..<UInt32(count)).compactMap { index in
            var input = Self.request(0, command: 8)
            Self.put(index, in: &input, at: 44)
            return call(input).map { Self.name(Self.get($0, at: 0)) }
        }
    }

    private func info(_ key: String, _ code: UInt32) -> Info? {
        if let known = infos.withLock({ $0[key] }) { return known }
        guard let output = call(Self.request(code, command: 9)) else { return nil }
        let info = Info(size: Self.get(output, at: 28), type: Self.get(output, at: 32))
        guard (1...32).contains(info.size) else { return nil }
        infos.withLock { $0[key] = info }
        return info
    }

    /// The driver takes and returns one 80-byte record. Byte 40 of the answer is 0 when it worked.
    private func call(_ input: [UInt8]) -> [UInt8]? {
        var output = [UInt8](repeating: 0, count: Self.structSize), size = Self.structSize
        guard IOConnectCallStructMethod(connection, 2, input, input.count, &output, &size) == KERN_SUCCESS, output[40] == 0 else { return nil }
        return output
    }

    private static func request(_ key: UInt32, command: UInt8) -> [UInt8] {
        var record = [UInt8](repeating: 0, count: structSize)
        put(key, in: &record, at: 0)
        record[42] = command
        return record
    }

    private static func put(_ value: UInt32, in record: inout [UInt8], at offset: Int) {
        record.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }

    private static func get(_ record: [UInt8], at offset: Int) -> UInt32 {
        record.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private static func code(_ key: String) -> UInt32? {
        let bytes = Array(key.utf8)
        return bytes.count == 4 ? bytes.reduce(0) { $0 << 8 | UInt32($1) } : nil
    }

    private static func name(_ code: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
    }
}

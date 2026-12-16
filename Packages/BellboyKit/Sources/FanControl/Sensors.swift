import Foundation

/// The temperatures that matter next to the fans, in °C. Nil where this Mac has no such sensor.
public struct Temperatures: Equatable, Sendable {
    public var cpu: Double?
    public var gpu: Double?
    public var battery: Double?

    public init(cpu: Double? = nil, gpu: Double? = nil, battery: Double? = nil) {
        self.cpu = cpu
        self.gpu = gpu
        self.battery = battery
    }

    /// The hotter of CPU and GPU.
    public var chip: Double? { [cpu, gpu].compactMap(\.self).max() }
}

/// Which SMC keys belong to the CPU, the GPU and the battery. Apple names them differently on every chip
/// and documents none of it, so they are found by their names once, when Breeze first looks.
public struct SensorKeys: Equatable, Sendable {
    public var cpu: [String] = []
    public var gpu: [String] = []
    public var battery: [String] = []

    public init(cpu: [String] = [], gpu: [String] = [], battery: [String] = []) {
        self.cpu = cpu
        self.gpu = gpu
        self.battery = battery
    }

    /// `superCores` is true on chips like the M5 Pro, whose second group of CPU cores reports as "Tm".
    /// On other chips "Tm" is something else.
    public init(sorting keys: [String], superCores: Bool) {
        func starting(_ prefixes: String...) -> [String] { keys.filter { key in prefixes.contains { key.hasPrefix($0) } } }
        battery = starting("TB").filter { $0.hasSuffix("T") }
        let cores = starting("Tp")
        if !cores.isEmpty {
            cpu = cores + starting("Te") + (superCores ? starting("Tm") : [])
            gpu = starting("Tg")
        } else if !starting("Te").isEmpty {
            // The M3 family puts its fast cores and its GPU under the same two letters.
            cpu = starting("Te", "Tf0", "Tf4")
            gpu = starting("Tf1", "Tf2")
        } else {
            // Intel.
            cpu = starting("TC").filter { $0.hasSuffix("C") || $0.hasSuffix("P") }
            gpu = starting("TG").filter { $0.hasSuffix("D") || $0.hasSuffix("P") }
        }
    }

    public static func find(with smc: some SMCAccess) -> SensorKeys {
        var name = [CChar](repeating: 0, count: 64), size = 64
        let known = sysctlbyname("hw.perflevel0.name", &name, &size, nil, 0) == 0
        let level = known ? String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) : ""
        return SensorKeys(sorting: smc.allKeys().filter { $0.hasPrefix("T") }, superCores: level == "Super")
    }

    /// The hottest sensor of each group right now.
    public func read(with smc: some SMCAccess) -> Temperatures {
        func hottest(_ keys: [String]) -> Double? {
            // Sensors that are switched off report 0 or nonsense.
            keys.compactMap { smc.read($0)?.number }.filter { $0 > 5 && $0 < 130 }.max()
        }
        return Temperatures(cpu: hottest(cpu), gpu: hottest(gpu), battery: hottest(battery))
    }
}

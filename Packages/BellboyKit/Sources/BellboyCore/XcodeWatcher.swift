import Foundation

public nonisolated enum Processes {
    public static func name(of pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    public static func parent(of pid: pid_t) -> pid_t {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 0 }
        return pid_t(info.pbi_ppid)
    }

    public static func anyRunning(named names: Set<String>) -> Bool {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return false }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(Int(max(0, filled))).contains { names.contains(name(of: $0)) }
    }
}

/// Notices Xcode builds by the compilers they start.
public final class XcodeWatcher {
    private static let tools: Set<String> = ["swift-frontend", "clang", "ld", "xcodebuild", "actool", "ibtoold"]
    private var lastSeen = Date.distantPast

    public init() {}

    /// Compilers come and go during a build, so a short gap doesn't count as finished.
    public func check() -> Bool {
        if Processes.anyRunning(named: Self.tools) { lastSeen = .now }
        return Date.now.timeIntervalSince(lastSeen) < 30
    }
}

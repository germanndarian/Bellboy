import CoreServices
import Foundation
import IOKit.pwr_mgt
import BellboyCore

nonisolated enum Processes {
    static func name(of pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static func parent(of pid: pid_t) -> pid_t {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 0 }
        return pid_t(info.pbi_ppid)
    }

    static func anyRunning(named names: Set<String>) -> Bool {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return false }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(Int(max(0, filled))).contains { names.contains(name(of: $0)) }
    }
}

/// Notices when Claude Code is working. It only looks at when session logs change, never at what is in them.
final class ClaudeWatcher {
    private let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects")
    private var stream: FSEventStreamRef?
    private(set) var lastWrite = Date.distantPast

    var isWorking: Bool {
        ClaudeActivity.isWorking(quietFor: Date.now.timeIntervalSince(lastWrite), holdsAwake: Self.claudeHoldsAwake)
    }

    func start() {
        guard stream == nil, FileManager.default.fileExists(atPath: folder.path) else { return }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer
        stream = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info else { return }
            let changed = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            guard changed.contains(where: { $0.hasSuffix(".jsonl") }) else { return }
            let watcher = Unmanaged<ClaudeWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.lastWrite = .now }
        }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 2, FSEventStreamCreateFlags(flags))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        catchUp()
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
        lastWrite = .distantPast
    }

    /// Claude may already be busy when Bellboy opens, so look once at the newest log.
    private func catchUp() {
        let folder = folder
        Task {
            let newest = await Self.newestLog(in: folder)
            if newest > lastWrite { lastWrite = newest }
        }
    }

    @concurrent nonisolated private static func newestLog(in folder: URL) async -> Date {
        let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        var newest = Date.distantPast
        while let file = walker?.nextObject() as? URL {
            guard file.pathExtension == "jsonl",
                  let date = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
            newest = max(newest, date)
        }
        return newest
    }

    /// True if Claude, or a `caffeinate` it started, is asking macOS to stay awake.
    nonisolated static func claudeHoldsAwake() -> Bool {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let holders = result?.takeRetainedValue() as? [NSNumber: Any] else { return false }
        return holders.keys.contains { key in
            let pid = pid_t(key.int32Value)
            let name = Processes.name(of: pid).lowercased()
            if name.contains("claude") { return true }
            return name == "caffeinate" && Processes.name(of: Processes.parent(of: pid)).lowercased().contains("claude")
        }
    }
}

/// Notices Xcode builds by the compilers they start.
final class XcodeWatcher {
    private static let tools: Set<String> = ["swift-frontend", "clang", "ld", "xcodebuild", "actool", "ibtoold"]
    private var lastSeen = Date.distantPast

    /// Compilers come and go during a build, so a short gap doesn't count as finished.
    func check() -> Bool {
        if Processes.anyRunning(named: Self.tools) { lastSeen = .now }
        return Date.now.timeIntervalSince(lastSeen) < 30
    }
}

/// Notices unfinished browser downloads in the Downloads folder. Only file names are read.
final class DownloadWatcher {
    private let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    private var lastSeen = Date.distantPast

    /// A download that pauses for a moment still counts as running.
    func check() -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        if names.contains(where: Downloads.isUnfinished) { lastSeen = .now }
        return Date.now.timeIntervalSince(lastSeen) < 30
    }
}

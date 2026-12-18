import CoreServices
import Foundation
import IOKit
import IOKit.pwr_mgt
import BellboyCore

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

/// Says the moment the lid opens or closes. macOS can lock so soon after a close that looking every few seconds is too late.
final class LidWatcher {
    private let changed: () -> Void
    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0

    /// kIOPMMessageClamshellStateChange, a macro Swift can't read.
    nonisolated private static let lidMessage: UInt32 = 0xE003_4100

    init(changed: @escaping () -> Void) { self.changed = changed }

    func start() {
        guard port == nil, let new = IONotificationPortCreate(kIOMainPortDefault) else { return }
        port = new
        IONotificationPortSetDispatchQueue(new, .main)
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        IOServiceAddInterestNotification(new, root, kIOGeneralInterest, { info, _, message, _ in
            guard let info, message == LidWatcher.lidMessage else { return }
            let watcher = Unmanaged<LidWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.changed() }
        }, Unmanaged.passUnretained(self).toOpaque(), &notifier)
    }

    func stop() {
        guard let port else { return }
        IOObjectRelease(notifier)
        IONotificationPortDestroy(port)
        self.port = nil
        notifier = 0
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

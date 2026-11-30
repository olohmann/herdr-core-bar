import CoreServices
import Foundation

/// Reports which Copilot CLI session folders change, through FSEvents.
nonisolated enum SessionStateWatcher {
    enum Change: Sendable, Equatable {
        /// These session folders (by id) changed.
        case sessions(Set<String>)
        /// Events were dropped or the folder itself changed; rescan everything.
        case everything
    }

    /// Changes under `root`, coalesced over `latency` seconds. Stops when the consumer goes away.
    static func changes(in root: URL, latency: TimeInterval = 2) -> AsyncStream<Change> {
        AsyncStream(bufferingPolicy: .bufferingNewest(8)) { continuation in
            let rootPath = root.resolvingSymlinksInPath().path(percentEncoded: false)
            let box = Box(root: rootPath.hasSuffix("/") ? rootPath : rootPath + "/", continuation: continuation)
            var context = FSEventStreamContext(
                version: 0, info: Unmanaged.passRetained(box).toOpaque(), retain: nil,
                release: { info in
                    guard let info else { return }
                    Unmanaged<Box>.fromOpaque(info).release()
                }, copyDescription: nil)
            let flags = FSEventStreamCreateFlags(
                kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                    | kFSEventStreamCreateFlagWatchRoot)
            guard
                let stream = FSEventStreamCreate(
                    nil, callback, &context, [rootPath] as CFArray,
                    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
            else {
                continuation.finish()
                return
            }
            let queue = DispatchQueue(label: "com.olohmann.herdr-core-bar.usage-watcher")
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
            let handle = StreamHandle(stream: stream)
            continuation.onTermination = { _ in
                queue.async {
                    FSEventStreamStop(handle.stream)
                    FSEventStreamInvalidate(handle.stream)
                    FSEventStreamRelease(handle.stream)
                }
            }
        }
    }

    /// The session id for a path below `root` ("<root>/<id>/events.jsonl" → "<id>").
    static func sessionID(for path: String, root: String) -> String? {
        guard path.hasPrefix(root) else { return nil }
        let id = path.dropFirst(root.count).split(separator: "/").first.map(String.init)
        return id?.isEmpty == false ? id : nil
    }

    private final class Box: Sendable {
        let root: String
        let continuation: AsyncStream<Change>.Continuation

        init(root: String, continuation: AsyncStream<Change>.Continuation) {
            self.root = root
            self.continuation = continuation
        }

        func handle(paths: [String], flags: [FSEventStreamEventFlags]) {
            let rescan = FSEventStreamEventFlags(
                kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged
                    | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped)
            var ids: Set<String> = []
            for (path, flag) in zip(paths, flags) {
                if flag & rescan != 0 {
                    continuation.yield(.everything)
                    return
                }
                if let id = SessionStateWatcher.sessionID(for: path, root: root) { ids.insert(id) }
            }
            if !ids.isEmpty { continuation.yield(.sessions(ids)) }
        }
    }

    private struct StreamHandle: @unchecked Sendable {
        let stream: FSEventStreamRef
    }

    private static let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
        guard let info else { return }
        let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
        let list = (Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String]) ?? []
        box.handle(paths: list, flags: Array(UnsafeBufferPointer(start: flags, count: count)))
    }
}

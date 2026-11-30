import Darwin
import Foundation

/// A local terminal whose foreground program may be Copilot CLI.
public struct UsageTerminal: Sendable, Hashable {
    public var address: String
    public var pid: Int32

    public init(address: String, pid: Int32) {
        self.address = address
        self.pid = pid
    }
}

/// What the agents spent: per terminal (its current session), the sum of those sessions, and today on this Mac.
public struct UsageReport: Sendable, Hashable {
    public var byAddress: [String: AICredits]
    public var live: AICredits
    public var today: AICredits

    public init(byAddress: [String: AICredits] = [:], live: AICredits = .zero, today: AICredits = .zero) {
        self.byAddress = byAddress
        self.live = live
        self.today = today
    }
}

/// Copilot CLI sessions under `$COPILOT_HOME/session-state` and the AI credits their `events.jsonl` record.
///
/// A terminal maps to the session whose `inuse.<pid>.lock` a process in its tree holds. A process that switched
/// sessions (`/new`, `/resume`) keeps the old locks, so the session written to most recently wins.
public actor CopilotUsageIndex {
    struct Session {
        var directoryModified: Date
        var eventsModified: Date?
        var log: CopilotUsageLog?
    }

    public nonisolated let root: URL
    private let calendar: Calendar
    private let processes: any ProcessInspecting
    private var sessions: [String: Session] = [:]
    private var hasScanned = false

    public init(
        root: URL = CopilotUsageIndex.defaultRoot(), calendar: Calendar = .current,
        processes: any ProcessInspecting = ProcessTree()
    ) {
        self.root = root
        self.calendar = calendar
        self.processes = processes
    }

    /// `$COPILOT_HOME/session-state`, where `COPILOT_HOME` defaults to `~/.copilot`.
    public static func defaultRoot(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let custom = environment["COPILOT_HOME"]?.trimmingCharacters(in: .whitespaces)
        let base =
            custom.flatMap { $0.isEmpty ? nil : URL(filePath: SocketLocator.expandTilde($0, home: home)) }
            ?? home.appending(path: ".copilot", directoryHint: .isDirectory)
        return base.appending(path: "session-state", directoryHint: .isDirectory)
    }

    /// Lists every session and reads the logs written today. False when the folder doesn't exist.
    @discardableResult
    public func rescan(now: Date) -> Bool {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
        else {
            sessions = [:]
            hasScanned = false
            return false
        }
        var next: [String: Session] = [:]
        for url in entries {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isDirectory == true else { continue }
            let id = url.lastPathComponent
            var session = sessions[id] ?? Session(directoryModified: .distantPast)
            session.directoryModified = values.contentModificationDate ?? .distantPast
            session.eventsModified = Self.modificationDate(eventsURL(id))
            next[id] = session
        }
        sessions = next
        hasScanned = true
        let today = calendar.startOfDay(for: now)
        for (id, session) in sessions where session.log != nil || (session.eventsModified ?? .distantPast) >= today {
            load(id)
        }
        return true
    }

    /// Re-reads sessions whose folders changed.
    public func update(sessionIDs: Set<String>) {
        guard hasScanned else { return }
        for id in sessionIDs {
            guard let modified = Self.modificationDate(root.appending(path: id, directoryHint: .isDirectory)) else {
                sessions[id] = nil
                continue
            }
            var session = sessions[id] ?? Session(directoryModified: modified)
            session.directoryModified = modified
            session.eventsModified = Self.modificationDate(eventsURL(id))
            sessions[id] = session
            load(id)
        }
    }

    /// Credits per terminal, live and today; nil before a successful `rescan`.
    public func report(for terminals: [UsageTerminal], now: Date) -> UsageReport? {
        guard hasScanned else { return nil }
        var report = UsageReport()
        if !terminals.isEmpty {
            let trees = terminals.map { ($0, processes.levels(from: $0.pid)) }
            let starts = trees.flatMap { $0.1.joined() }.compactMap { processes.startDate(of: $0) }
            let fallback = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)) ?? now
            let holders = lockHolders(modifiedSince: (starts.min() ?? fallback).addingTimeInterval(-5))
            var live: Set<String> = []
            for (terminal, levels) in trees {
                guard let id = activeSession(levels, holders: holders) else { continue }
                if sessions[id]?.log == nil { load(id) }
                guard let total = sessions[id]?.log?.total else { continue }
                report.byAddress[terminal.address] = total
                live.insert(id)
            }
            report.live = live.reduce(.zero) { $0 + (sessions[$1]?.log?.total ?? .zero) }
        }
        report.today = sessions.values.reduce(.zero) { $0 + ($1.log?.credits(on: now, calendar: calendar) ?? .zero) }
        return report
    }

    // MARK: - Helpers

    private func eventsURL(_ id: String) -> URL {
        root.appending(components: id, "events.jsonl")
    }

    private func load(_ id: String) {
        guard var session = sessions[id], session.eventsModified != nil else { return }
        var log = session.log ?? CopilotUsageLog()
        do {
            try log.read(eventsURL(id), calendar: calendar)
        } catch {
            return
        }
        session.log = log
        sessions[id] = session
    }

    /// Which sessions each process holds a lock on, looking only at folders changed since `date`.
    private func lockHolders(modifiedSince date: Date) -> [Int32: [String]] {
        var holders: [Int32: [String]] = [:]
        for (id, session) in sessions where session.directoryModified >= date {
            let path = root.appending(path: id, directoryHint: .isDirectory).path(percentEncoded: false)
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { continue }
            for name in names where name.hasPrefix("inuse.") && name.hasSuffix(".lock") {
                guard let pid = Int32(name.dropFirst("inuse.".count).dropLast(".lock".count)) else { continue }
                holders[pid, default: []].append(id)
            }
        }
        return holders
    }

    /// The most recently written session held by the shallowest process that holds any.
    private func activeSession(_ levels: [[Int32]], holders: [Int32: [String]]) -> String? {
        for level in levels {
            let candidates = level.flatMap { holders[$0] ?? [] }
            guard !candidates.isEmpty else { continue }
            return candidates.max { lhs, rhs in
                let left = sessions[lhs]?.eventsModified ?? .distantPast
                let right = sessions[rhs]?.eventsModified ?? .distantPast
                return left == right ? lhs < rhs : left < right
            }
        }
        return nil
    }

    static func modificationDate(_ url: URL) -> Date? {
        var info = stat()
        guard stat(url.path(percentEncoded: false), &info) == 0 else { return nil }
        let spec = info.st_mtimespec
        return Date(timeIntervalSince1970: TimeInterval(spec.tv_sec) + TimeInterval(spec.tv_nsec) / 1e9)
    }
}

import Darwin
import Foundation

/// Looks at local processes; abstracted so tests can describe a process tree.
public protocol ProcessInspecting: Sendable {
    func children(of pid: Int32) -> [Int32]
    func startDate(of pid: Int32) -> Date?
}

/// Process lookups through libproc.
public struct ProcessTree: ProcessInspecting {
    public init() {}

    public func children(of pid: Int32) -> [Int32] {
        guard pid > 0 else { return [] }
        var buffer = [pid_t](repeating: 0, count: 256)
        let count = buffer.withUnsafeMutableBytes { proc_listchildpids(pid, $0.baseAddress, Int32($0.count)) }
        guard count > 0 else { return [] }
        return buffer.prefix(min(Int(count), buffer.count)).filter { $0 > 0 }
    }

    public func startDate(of pid: Int32) -> Date? {
        guard pid > 0 else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Date(
            timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec) + TimeInterval(info.pbi_start_tvusec) / 1e6)
    }
}

extension ProcessInspecting {
    /// `pid` and its descendants, grouped by depth (`[0]` is `[pid]`), at most `maxDepth` levels below it.
    func levels(from pid: Int32, maxDepth: Int = 3) -> [[Int32]] {
        var levels: [[Int32]] = [[pid]]
        var seen: Set<Int32> = [pid]
        while levels.count <= maxDepth, let last = levels.last {
            let next = last.flatMap { children(of: $0) }.filter { seen.insert($0).inserted }
            guard !next.isEmpty else { break }
            levels.append(next)
        }
        return levels
    }
}

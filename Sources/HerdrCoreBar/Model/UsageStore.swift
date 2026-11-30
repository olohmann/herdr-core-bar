import Foundation
import HerdrCoreKit
import OSLog
import Observation

/// AI credits for the local Copilot CLI agents, kept current from their session logs.
@Observable
final class UsageStore {
    /// Nil while stopped, or when Copilot CLI keeps no sessions on this Mac.
    private(set) var report: UsageReport?

    @ObservationIgnored private let index: CopilotUsageIndex?
    @ObservationIgnored private let fixedReport: UsageReport?
    @ObservationIgnored private var terminals: [UsageTerminal] = []
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let log = Logger(subsystem: "com.olohmann.herdr-core-bar", category: "usage")

    static let rescanInterval: Duration = .seconds(60)

    init(index: CopilotUsageIndex? = CopilotUsageIndex()) {
        self.index = index
        fixedReport = nil
    }

    /// A store that always shows `report`, for previews and screenshots.
    init(preview report: UsageReport) {
        index = nil
        fixedReport = report
    }

    var isRunning: Bool { !tasks.isEmpty || (fixedReport != nil && report != nil) }

    func start() {
        guard !isRunning else { return }
        if let fixedReport {
            report = fixedReport
            return
        }
        guard let index else { return }
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled, await !index.rescan(now: Date()) {
                    try? await Task.sleep(for: Self.rescanInterval)
                }
                guard !Task.isCancelled else { return }
                await self?.refresh()
                for await change in SessionStateWatcher.changes(in: index.root) {
                    switch change {
                    case .everything: await index.rescan(now: Date())
                    case .sessions(let ids): await index.update(sessionIDs: ids)
                    }
                    await self?.refresh()
                }
            })
        // Catches midnight and anything FSEvents missed.
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.rescanInterval)
                    await self?.refresh()
                }
            })
    }

    func stop() {
        for task in tasks { task.cancel() }
        tasks = []
        generation += 1
        report = nil
    }

    /// Follows the local Copilot terminals in `terminals`; refreshes when that set changes.
    func track(_ terminals: some Sequence<Terminal>) {
        let next = terminals.compactMap(UsageTerminal.init(copilot:)).sorted { $0.address < $1.address }
        guard next != self.terminals else { return }
        self.terminals = next
        guard !tasks.isEmpty else { return }
        Task { await refresh() }
    }

    func refresh() async {
        guard let index, !tasks.isEmpty else { return }
        generation += 1
        let current = generation
        let next = await index.report(for: terminals, now: Date())
        guard current == generation, !tasks.isEmpty, next != report else { return }
        report = next
        if let next {
            log.debug("Usage: live \(next.live.credits), today \(next.today.credits)")
        }
    }
}

extension UsageTerminal {
    /// A live, local Copilot CLI agent and the process to look for its session under.
    init?(copilot terminal: Terminal) {
        guard terminal.isLive, terminal.isAgent, terminal.machine == nil,
            terminal.appName.lowercased().contains("copilot")
        else { return nil }
        let pid = terminal.foreground.map(\.pid).flatMap { $0 > 0 ? $0 : nil } ?? terminal.pid
        guard let pid, pid > 0, let pid32 = Int32(exactly: pid) else { return nil }
        self.init(address: terminal.address, pid: pid32)
    }
}

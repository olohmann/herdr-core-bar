import Foundation
import Testing

@testable import HerdrCoreKit

@Suite("Copilot usage")
struct CopilotUsageTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func usageLine(_ nano: Int64, at timestamp: String = "2026-11-28T18:00:42.254Z") -> String {
        #"{"type":"session.usage_record","data":{"usage":{"model":"m","copilotUsage":{"tokenDetails":[],"totalNanoAiu":\#(nano)}}},"id":"x","timestamp":"\#(timestamp)"}"#
    }

    static let otherLine =
        #"{"type":"tool.execution_complete","data":{"result":"grep \"session.usage_record\" events.jsonl"},"timestamp":"2026-11-28T18:00:42.254Z"}"#

    @Test func parsesUsageRecordsOnly() throws {
        let record = try #require(CopilotUsageRecord.parse(Data(Self.usageLine(2_940_000_000).utf8)))
        #expect(record.credits == AICredits(nano: 2_940_000_000))
        #expect(record.credits.credits == 2.94)
        #expect(abs(record.credits.usd - 0.0294) < 1e-12)
        #expect(abs(record.timestamp.timeIntervalSince1970 - 1_795_888_842.254) < 0.001)
        #expect(CopilotUsageRecord.parse(Data(Self.otherLine.utf8)) == nil)
        #expect(CopilotUsageRecord.parse(Data(#"{"type":"session.usage_record","data":{"#.utf8)) == nil)
    }

    @Test func readsAppendedLinesIncrementally() throws {
        let url = try temporaryFile()
        let first = [Self.usageLine(1_000_000_000), Self.otherLine, Self.usageLine(2_000_000_000)]
        let tail = Self.usageLine(4_000_000_000)
        try (first.joined(separator: "\n") + "\n" + tail.prefix(30)).write(to: url, atomically: false, encoding: .utf8)

        var log = CopilotUsageLog()
        try log.read(url, calendar: Self.calendar)
        #expect(log.total == AICredits(credits: 3))
        let boundary = log.offset

        try append(String(tail.dropFirst(30)) + "\n", to: url)
        try log.read(url, calendar: Self.calendar)
        #expect(log.total == AICredits(credits: 7))
        #expect(log.offset > boundary)

        try log.read(url, calendar: Self.calendar)
        #expect(log.total == AICredits(credits: 7))
    }

    @Test func startsOverWhenTheFileIsReplaced() throws {
        let url = try temporaryFile()
        try (Self.usageLine(5_000_000_000) + "\n" + Self.usageLine(5_000_000_000) + "\n")
            .write(to: url, atomically: false, encoding: .utf8)
        var log = CopilotUsageLog()
        try log.read(url, calendar: Self.calendar)
        #expect(log.total == AICredits(credits: 10))

        try (Self.usageLine(1_000_000_000) + "\n").write(to: url, atomically: true, encoding: .utf8)
        try log.read(url, calendar: Self.calendar)
        #expect(log.total == AICredits(credits: 1))
    }

    @Test func bucketsByLocalDay() throws {
        let url = try temporaryFile()
        let lines = [
            Self.usageLine(1_000_000_000, at: "2026-11-27T23:59:59Z"),
            Self.usageLine(2_000_000_000, at: "2026-11-28T00:00:00.5Z"),
            Self.usageLine(3_000_000_000, at: "2026-11-28T12:00:00Z"),
        ]
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: false, encoding: .utf8)
        var log = CopilotUsageLog()
        try log.read(url, calendar: Self.calendar)
        let noon28 = Date(timeIntervalSince1970: 1_795_867_200)
        #expect(log.credits(on: noon28, calendar: Self.calendar) == AICredits(credits: 5))
        #expect(log.credits(on: noon28.addingTimeInterval(-86_400), calendar: Self.calendar) == AICredits(credits: 1))
        #expect(log.total == AICredits(credits: 6))
    }

    @Test func mapsTerminalsToTheirActiveSession() async throws {
        let root = try temporaryDirectory()
        let now = Date()
        let today = ISO8601DateFormatter().string(from: now)
        // The wrapper (100) runs copilot (101), which resumed `old` and then switched to `new`.
        try writeSession(root, "old", lines: [Self.usageLine(50_000_000_000, at: today)], locks: [101])
        try writeSession(root, "new", lines: [Self.usageLine(3_000_000_000, at: today)], locks: [101])
        try writeSession(root, "other", lines: [Self.usageLine(7_000_000_000, at: today)], locks: [301])
        try writeSession(root, "outside", lines: [Self.usageLine(1_000_000_000, at: today)], locks: [])
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-600)],
            ofItemAtPath: root.appending(path: "old/events.jsonl").path)

        let processes = FakeProcesses(
            children: [100: [101], 300: [301]], started: now.addingTimeInterval(-3_600))
        let index = CopilotUsageIndex(root: root, calendar: Self.calendar, processes: processes)
        #expect(await index.report(for: [], now: now) == nil)
        #expect(await index.rescan(now: now))

        let report = try #require(
            await index.report(
                for: [
                    UsageTerminal(address: "t1", pid: 100), UsageTerminal(address: "t2", pid: 101),
                    UsageTerminal(address: "t3", pid: 300), UsageTerminal(address: "t4", pid: 999),
                ], now: now))
        #expect(
            report.byAddress == ["t1": AICredits(credits: 3), "t2": AICredits(credits: 3), "t3": AICredits(credits: 7)])
        #expect(report.live == AICredits(credits: 10))
        #expect(report.today == AICredits(credits: 61))
    }

    @Test func picksUpChangedSessions() async throws {
        let root = try temporaryDirectory()
        let now = Date()
        let stamp = ISO8601DateFormatter().string(from: now)
        try writeSession(root, "a", lines: [Self.usageLine(1_000_000_000, at: stamp)], locks: [])
        let index = CopilotUsageIndex(root: root, calendar: Self.calendar, processes: FakeProcesses())
        await index.rescan(now: now)
        #expect(await index.report(for: [], now: now)?.today == AICredits(credits: 1))

        try append(Self.usageLine(2_000_000_000, at: stamp) + "\n", to: root.appending(path: "a/events.jsonl"))
        try writeSession(root, "b", lines: [Self.usageLine(4_000_000_000, at: stamp)], locks: [])
        await index.update(sessionIDs: ["a", "b"])
        #expect(await index.report(for: [], now: now)?.today == AICredits(credits: 7))
    }

    @Test func missingFolderReportsNothing() async {
        let index = CopilotUsageIndex(
            root: URL(filePath: "/nonexistent/\(UUID().uuidString)"), processes: FakeProcesses())
        #expect(await !index.rescan(now: Date()))
        #expect(await index.report(for: [], now: Date()) == nil)
    }

    @Test func defaultRootHonorsCopilotHome() {
        let home = URL(filePath: "/Users/sam")
        #expect(
            CopilotUsageIndex.defaultRoot(environment: [:], home: home).path(percentEncoded: false)
                == "/Users/sam/.copilot/session-state/")
        #expect(
            CopilotUsageIndex.defaultRoot(environment: ["COPILOT_HOME": "~/cfg"], home: home)
                .path(percentEncoded: false) == "/Users/sam/cfg/session-state/")
    }

    // MARK: - Helpers

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "hcbar-usage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func temporaryFile() throws -> URL {
        try temporaryDirectory().appending(path: "events.jsonl")
    }

    private func append(_ text: String, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    private func writeSession(_ root: URL, _ id: String, lines: [String], locks: [Int32]) throws {
        let directory = root.appending(path: id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + "\n").write(
            to: directory.appending(path: "events.jsonl"), atomically: false, encoding: .utf8)
        for pid in locks {
            try "\(pid)".write(to: directory.appending(path: "inuse.\(pid).lock"), atomically: false, encoding: .utf8)
        }
    }
}

private struct FakeProcesses: ProcessInspecting {
    var children: [Int32: [Int32]] = [:]
    var started: Date?

    func children(of pid: Int32) -> [Int32] { children[pid] ?? [] }
    func startDate(of pid: Int32) -> Date? { started }
}

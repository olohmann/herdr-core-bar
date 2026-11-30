import Foundation

/// One `session.usage_record` line of a Copilot CLI `events.jsonl`: when a model call happened and what it cost.
public struct CopilotUsageRecord: Sendable, Hashable {
    public var timestamp: Date
    public var credits: AICredits

    public init(timestamp: Date, credits: AICredits) {
        self.timestamp = timestamp
        self.credits = credits
    }

    /// The bytes every usage line contains; cheap to search for before decoding JSON.
    static let marker = Array(#""session.usage_record""#.utf8)

    /// Decodes a line; nil for other event types, malformed JSON or records without `totalNanoAiu`.
    public static func parse(_ line: Data) -> CopilotUsageRecord? {
        guard let event = try? JSONDecoder().decode(Line.self, from: line), event.type == "session.usage_record",
            let nano = event.data?.usage?.copilotUsage?.totalNanoAiu,
            let stamp = event.timestamp, let timestamp = parseDate(stamp)
        else { return nil }
        return CopilotUsageRecord(timestamp: timestamp, credits: AICredits(nano: nano))
    }

    private static func parseDate(_ string: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string))
            ?? (try? Date.ISO8601FormatStyle().parse(string))
    }

    private struct Line: Decodable {
        var type: String
        var timestamp: String?
        var data: Payload?

        struct Payload: Decodable { var usage: Usage? }
        struct Usage: Decodable { var copilotUsage: CopilotUsage? }

        struct CopilotUsage: Decodable {
            var totalNanoAiu: Int64?

            private enum CodingKeys: String, CodingKey { case totalNanoAiu }

            init(from decoder: any Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                if let value = try? c.decodeIfPresent(Int64.self, forKey: .totalNanoAiu) {
                    totalNanoAiu = value
                } else if let value = try? c.decodeIfPresent(Double.self, forKey: .totalNanoAiu) {
                    totalNanoAiu = Int64(value.rounded())
                } else {
                    totalNanoAiu = nil
                }
            }
        }
    }
}

/// The AI credits recorded in one Copilot CLI `events.jsonl`, read incrementally as the file grows.
public struct CopilotUsageLog: Sendable, Hashable {
    /// Everything this session spent, subagents included.
    public private(set) var total = AICredits.zero
    /// Spending per local day, keyed by the day's start.
    public private(set) var byDay: [Date: AICredits] = [:]
    /// Bytes consumed so far; always at a line boundary.
    public private(set) var offset: UInt64 = 0
    private var fileNumber: UInt64?

    static let chunkSize = 4 << 20

    public init() {}

    public func credits(on day: Date, calendar: Calendar) -> AICredits {
        byDay[calendar.startOfDay(for: day)] ?? .zero
    }

    /// Reads the lines appended since the last call. Starts over if the file shrank or was replaced.
    public mutating func read(_ url: URL, calendar: Calendar) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let number = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        if number != fileNumber || size < offset {
            self = CopilotUsageLog()
            fileNumber = number
        }
        guard size > offset else { return }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: offset)
        var pending = Data()
        while let chunk = try handle.read(upToCount: Self.chunkSize), !chunk.isEmpty {
            pending.append(chunk)
            guard let newline = pending.lastIndex(of: 0x0A) else { continue }
            let complete = pending[pending.startIndex...newline]
            for record in Self.records(in: complete) { add(record, calendar: calendar) }
            offset += UInt64(complete.count)
            pending = Data(pending[pending.index(after: newline)...])
        }
    }

    mutating func add(_ record: CopilotUsageRecord, calendar: Calendar) {
        total += record.credits
        byDay[calendar.startOfDay(for: record.timestamp), default: .zero] += record.credits
    }

    /// Finds the usage lines in complete, newline-separated `bytes` without splitting every line.
    static func records(in bytes: Data) -> [CopilotUsageRecord] {
        var found: [CopilotUsageRecord] = []
        bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            let count = raw.count
            var position = 0
            while position < count {
                let hit = CopilotUsageRecord.marker.withUnsafeBytes { needle in
                    memmem(base + position, count - position, needle.baseAddress, needle.count)
                }
                guard let hit else { break }
                let index = base.distance(to: UnsafeRawPointer(hit))
                var start = index
                while start > 0, raw[start - 1] != 0x0A { start -= 1 }
                let end =
                    memchr(base + index, 0x0A, count - index).map { base.distance(to: UnsafeRawPointer($0)) } ?? count
                if let record = CopilotUsageRecord.parse(Data(raw[start..<end])) { found.append(record) }
                position = end + 1
            }
        }
        return found
    }
}

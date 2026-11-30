import Foundation

/// An amount of GitHub AI credits, kept in the nano units Copilot CLI records (1 credit = 10⁹ nano, US$0.01).
public struct AICredits: Sendable, Hashable, Comparable, AdditiveArithmetic {
    public static let nanoPerCredit: Int64 = 1_000_000_000
    public static let usdPerCredit = 0.01

    public var nano: Int64

    public init(nano: Int64) {
        self.nano = nano
    }

    public init(credits: Double) {
        nano = Int64((credits * Double(Self.nanoPerCredit)).rounded())
    }

    public static let zero = AICredits(nano: 0)

    public var credits: Double { Double(nano) / Double(Self.nanoPerCredit) }
    public var usd: Double { credits * Self.usdPerCredit }

    public static func + (lhs: AICredits, rhs: AICredits) -> AICredits { AICredits(nano: lhs.nano &+ rhs.nano) }
    public static func - (lhs: AICredits, rhs: AICredits) -> AICredits { AICredits(nano: lhs.nano &- rhs.nano) }
    public static func < (lhs: AICredits, rhs: AICredits) -> Bool { lhs.nano < rhs.nano }
}

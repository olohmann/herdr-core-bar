import Foundation
import HerdrCoreKit
import Testing

@testable import HerdrCoreBar

@Suite struct UsageTests {
    private let english = Locale(identifier: "en_US")

    @Test func compactCredits() {
        func text(_ credits: Double) -> String {
            UsageFormat.compact(AICredits(credits: credits), unit: .credits, locale: english)
        }
        #expect(text(0) == "0 cr")
        #expect(text(2.94) == "2.9 cr")
        #expect(text(42.6) == "43 cr")
        #expect(text(1_234) == "1.2K cr")
        #expect(text(12_352.5) == "12.4K cr")
    }

    @Test func compactDollars() {
        func text(_ credits: Double) -> String {
            UsageFormat.compact(AICredits(credits: credits), unit: .usd, locale: english)
        }
        #expect(text(2.94) == "$0.03")
        #expect(text(4_210) == "$42.10")
        #expect(text(123_456) == "$1,235")
        #expect(text(2_500_000) == "$25K")
    }

    @Test func spokenAmounts() {
        #expect(UsageFormat.spoken(AICredits(credits: 1), unit: .credits, locale: english) == "1 AI credit")
        #expect(UsageFormat.spoken(AICredits(credits: 42.55), unit: .credits, locale: english) == "42.6 AI credits")
        #expect(UsageFormat.spoken(AICredits(credits: 42), unit: .usd, locale: english) == "$0.42")
    }

    @Test func tracksOnlyLiveLocalCopilotAgents() {
        var copilot = agent("t1", .working, app: "copilot")
        copilot.foreground = Foreground(argv: ["node", "copilot"], name: "node", pid: 4_242)
        copilot.pid = 4_000
        var noForeground = agent("t2", .idle, app: "copilot")
        noForeground.pid = 5_000
        var remote = agent("mini/t3", .working, app: "copilot")
        remote.pid = 6_000
        var claude = agent("t4", .working, app: "claude")
        claude.pid = 7_000
        var finished = agent("t5", .done, app: "copilot", lifecycle: .finished)
        finished.pid = 8_000

        #expect(UsageTerminal(copilot: copilot) == UsageTerminal(address: "t1", pid: 4_242))
        #expect(UsageTerminal(copilot: noForeground) == UsageTerminal(address: "t2", pid: 5_000))
        #expect(UsageTerminal(copilot: remote) == nil)
        #expect(UsageTerminal(copilot: claude) == nil)
        #expect(UsageTerminal(copilot: finished) == nil)
    }

    @Test func watcherMapsPathsToSessions() {
        let root = "/Users/sam/.copilot/session-state/"
        #expect(SessionStateWatcher.sessionID(for: root + "abc/events.jsonl", root: root) == "abc")
        #expect(SessionStateWatcher.sessionID(for: root + "abc", root: root) == "abc")
        #expect(SessionStateWatcher.sessionID(for: root, root: root) == nil)
        #expect(SessionStateWatcher.sessionID(for: "/elsewhere/abc", root: root) == nil)
    }

    @Test func rowUsageRespectsPreference() {
        let preferences = Preferences(defaults: makeDefaults())
        let model = AppModel(
            preferences: preferences, backend: PreviewCore(), focuser: PreviewFocuser(),
            notifications: NotificationService(isAvailable: false), updater: UpdaterService(enabled: false),
            loginItem: LoginItemService(isAvailable: false),
            usage: UsageStore(preview: UsageReport(byAddress: ["t1": AICredits(credits: 5), "t2": .zero])),
            isPreview: true)
        model.usage.start()
        #expect(model.usage(for: agent("t1", .working)) == AICredits(credits: 5))
        #expect(model.usage(for: agent("t2", .working)) == nil)
        preferences.showUsage = false
        #expect(model.usage(for: agent("t1", .working)) == nil)
    }
}

import AppKit
import Testing

@testable import HerdrCoreBar

@Suite struct AgentLogoTests {
    @Test func mapsReportedAppNames() {
        #expect(AgentLogo(app: "copilot") == .copilot)
        #expect(AgentLogo(app: " Claude ") == .claude)
        #expect(AgentLogo(app: "cursor-agent") == .cursor)
        #expect(AgentLogo(app: "CODEX") == .codex)
        #expect(AgentLogo(app: "hermes") == .hermes)
        #expect(AgentLogo(app: "pi") == .pi)
        #expect(AgentLogo(app: "aider") == nil)
        #expect(AgentLogo(app: "") == nil)
    }

    @Test func everyLogoRendersCroppedToItsMark() throws {
        for logo in AgentLogo.allCases {
            #expect(AgentLogo.render(logo.svg)?.isTemplate == true, "\(logo) did not render")
            let bitmap = try #require(AgentLogo.bitmap(logo.svg))
            // Big enough to stay sharp at avatar size (about 26 px on Retina).
            #expect(min(bitmap.width, bitmap.height) > 100, "\(logo) is \(bitmap.width)×\(bitmap.height)")
        }
        // The Blossom sits in a wide margin; cropping drops it.
        let blossom = try #require(AgentLogo.bitmap(AgentLogo.codex.svg))
        #expect(blossom.width < 256 * 6 / 10)
    }
}

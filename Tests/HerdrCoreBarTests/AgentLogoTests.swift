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
            let image = try #require(AgentLogo.render(logo.svg), "\(logo) did not render")
            #expect(image.isTemplate)
            let cg = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
            // Big enough to stay sharp at avatar size (about 26 px on Retina).
            #expect(min(cg.width, cg.height) > 64, "\(logo) is \(cg.width)×\(cg.height)")
        }
        // The Blossom sits in a wide margin; cropping drops it.
        let blossom = try #require(AgentLogo.render(AgentLogo.codex.svg))
        #expect(blossom.size.width < 256 / 4 * 0.6)
    }
}

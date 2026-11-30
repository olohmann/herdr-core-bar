import AppKit
import SwiftUI

/// The official mark of a coding agent, drawn in the label color (black or white) inside its avatar.
nonisolated enum AgentLogo: String, CaseIterable {
    case copilot, claude, gemini, cursor, opencode, codex, hermes, pi

    /// The logo for a reported app name such as `copilot` or `cursor-agent`; nil for agents without one.
    init?(app: String) {
        let name = app.trimmingCharacters(in: .whitespaces).lowercased()
        let aliases: [String: AgentLogo] = [
            "github-copilot": .copilot, "claude-code": .claude, "gemini-cli": .gemini, "cursor-agent": .cursor,
            "hermes-agent": .hermes, "pi-coding-agent": .pi,
        ]
        guard let logo = AgentLogo(rawValue: name) ?? aliases[name] else { return nil }
        self = logo
    }

    var svg: String { AgentLogoData.svg[rawValue] ?? "" }
}

extension AgentLogo {
    private static var cache: [AgentLogo: NSImage] = [:]

    /// A template image cropped to the mark's visible pixels, so every logo fills its avatar alike.
    var image: NSImage? {
        if let cached = Self.cache[self] { return cached }
        guard let image = Self.render(svg) else { return nil }
        Self.cache[self] = image
        return image
    }

    static func render(_ svg: String, side: Int = 256) -> NSImage? {
        guard let cropped = bitmap(svg, side: side) else { return nil }
        let image = NSImage(
            cgImage: cropped, size: NSSize(width: CGFloat(cropped.width) / 4, height: CGFloat(cropped.height) / 4))
        image.isTemplate = true
        return image
    }

    /// The mark drawn with its longer side `side` pixels, then cropped to its visible pixels.
    static func bitmap(_ svg: String, side: Int = 256) -> CGImage? {
        guard let source = NSImage(data: Data(svg.utf8)), source.size.width > 0, source.size.height > 0 else {
            return nil
        }
        let scale = CGFloat(side) / max(source.size.width, source.size.height)
        let width = max(1, Int((source.size.width * scale).rounded()))
        let height = max(1, Int((source.size.height * scale).rounded()))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        source.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        guard let full = context.makeImage(), let bounds = opaqueBounds(context, width: width, height: height) else {
            return nil
        }
        return full.cropping(to: bounds)
    }

    /// The smallest rectangle, in image coordinates (top-left origin), holding every visible pixel.
    private static func opaqueBounds(_ context: CGContext, width: Int, height: Int) -> CGRect? {
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var (minX, minY, maxX, maxY) = (width, height, -1, -1)
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}

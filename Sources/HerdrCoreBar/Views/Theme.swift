import AppKit
import HerdrCoreKit
import SwiftUI

extension EnvironmentValues {
    /// True while rendering with `ImageRenderer`: no materials, scroll views or AppKit-backed controls.
    @Entry var isSnapshot = false
}

/// Shared spacing and colors.
enum Theme {
    static let popoverWidth: CGFloat = 380
    static let popoverMaxHeight: CGFloat = 560
    static let rowCorner: CGFloat = 8

    static let blocked = Color.orange
    static let error = Color.red
    static let done = Color.green
    static let working = adaptive(.systemBlue)
    /// The accent color, lifted in dark mode like `working`.
    static let accent = adaptive(.controlAccentColor)

    /// `light` as is in light mode, mixed with white in dark mode, where saturated blues and violets read poorly
    /// on the dark glass.
    static func adaptive(_ light: NSColor, darkLift: CGFloat = 0.35) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                guard appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua else { return light }
                return light.usingColorSpace(.sRGB)?.blended(withFraction: darkLift, of: .white) ?? light
            })
    }

    /// Solid stand-in for the window's glass material in snapshots.
    static func snapshotBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.13, green: 0.13, blue: 0.15) : Color(red: 0.965, green: 0.965, blue: 0.975)
    }

    static func appColor(_ app: String) -> Color {
        adaptive(appNSColor(app), darkLift: 0.45)
    }

    private static func appNSColor(_ app: String) -> NSColor {
        switch app.lowercased() {
        case "copilot": return NSColor(srgbRed: 0.42, green: 0.36, blue: 0.95, alpha: 1)
        case "claude": return NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)
        case "codex": return NSColor(srgbRed: 0.16, green: 0.62, blue: 0.56, alpha: 1)
        case "pi": return NSColor(srgbRed: 0.20, green: 0.55, blue: 0.85, alpha: 1)
        case "gemini": return NSColor(srgbRed: 0.26, green: 0.52, blue: 0.96, alpha: 1)
        default:
            let palette: [NSColor] = [
                .systemPurple, .systemPink, .systemTeal, .systemIndigo, .systemMint, .systemCyan, .systemBrown,
            ]
            let hash = app.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            return palette[hash % palette.count]
        }
    }
}

extension AgentAttention {
    var tint: Color {
        switch self {
        case .blocked: Theme.blocked
        case .error: Theme.error
        case .doneUnread: Theme.done
        case .working: Theme.working
        case .doneSeen, .idle, .plain: Color.secondary
        }
    }

    /// Small badge on the avatar for states that need a glance.
    var badgeSymbol: String? {
        switch self {
        case .blocked: "exclamationmark"
        case .error: "xmark"
        case .doneUnread: "checkmark"
        case .working, .doneSeen, .idle, .plain: nil
        }
    }
}

extension View {
    /// Liquid Glass in the live UI, a flat tinted fill in snapshots (which can't render materials).
    @ViewBuilder
    func adaptiveGlass(tint: Color? = nil, in shape: some Shape = Capsule(), snapshot: Bool, interactive: Bool = false)
        -> some View
    {
        if snapshot {
            background(shape.fill((tint ?? Color.primary).opacity(tint == nil ? 0.07 : 0.16)))
        } else {
            glassEffect(
                interactive
                    ? Glass.regular.tint(tint?.opacity(0.25)).interactive() : Glass.regular.tint(tint?.opacity(0.25)),
                in: shape)
        }
    }
}

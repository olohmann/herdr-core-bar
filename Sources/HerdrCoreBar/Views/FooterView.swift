import HerdrCoreKit
import SwiftUI

/// Mark all read, AI credit usage, sorting, the agents-only filter and the app menu.
struct FooterView: View {
    let unreadCount: Int
    var usage: UsageReport?
    var usageUnit: UsageUnit = .credits
    @Binding var sortOrder: TerminalSort
    @Binding var agentsOnly: Bool
    var onMarkAllRead: () -> Void = {}
    var onSettings: () -> Void = {}
    var onAbout: () -> Void = {}
    var onCheckForUpdates: () -> Void = {}
    var canCheckForUpdates = true

    @Environment(\.isSnapshot) private var isSnapshot

    var body: some View {
        HStack(spacing: 4) {
            if unreadCount > 0 {
                Button(action: onMarkAllRead) {
                    Label("Mark All Read", systemImage: "checkmark.circle")
                        .contentTransition(.numericText())
                }
                .buttonStyle(FooterButtonStyle())
                .help("Mark \(unreadCount) finished \(unreadCount == 1 ? "agent" : "agents") as read")
                .transition(.opacity.combined(with: .move(edge: .leading)))
            }
            Spacer(minLength: 8)
            if let usage {
                UsageSummaryView(report: usage, unit: usageUnit)
            }
            sortMenu
            Button {
                agentsOnly.toggle()
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .symbolVariant(agentsOnly ? .fill : .none)
                    .foregroundStyle(agentsOnly ? Theme.accent : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(FooterButtonStyle(iconOnly: true))
            .help(agentsOnly ? "Showing agents only. Click to include shells." : "Showing all terminals.")
            .accessibilityLabel("Agents only")
            .accessibilityValue(agentsOnly ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
            gearMenu
        }
        .labelStyle(.titleAndIcon)
    }

    @ViewBuilder
    private var sortMenu: some View {
        let icon = Image(systemName: "arrow.up.arrow.down").foregroundStyle(.secondary)
        if isSnapshot {
            icon.modifier(FooterButtonStyle.Chrome(iconOnly: true, isPressed: false))
        } else {
            Menu {
                Picker("Sort", selection: $sortOrder) {
                    ForEach(TerminalSort.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                icon
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(FooterButtonStyle(iconOnly: true))
            .fixedSize()
            .help("Sorted \(sortOrder == .recent ? "by most recent use" : "by space"). Click to change.")
            .accessibilityLabel("Sort")
            .accessibilityValue(sortOrder.title)
        }
    }

    @ViewBuilder
    private var gearMenu: some View {
        let icon = Image(systemName: "gearshape").foregroundStyle(.secondary)
        if isSnapshot {
            icon.modifier(FooterButtonStyle.Chrome(iconOnly: true, isPressed: false))
        } else {
            Menu {
                Button("Settings…", action: onSettings)
                    .keyboardShortcut(",", modifiers: .command)
                Button("Check for Updates…", action: onCheckForUpdates)
                    .disabled(!canCheckForUpdates)
                Button("About Herdr Core Bar", action: onAbout)
                Divider()
                Button("Quit Herdr Core Bar") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            } label: {
                icon
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(FooterButtonStyle(iconOnly: true))
            .fixedSize()
            .help("Settings and more")
            .accessibilityLabel("More")
        }
    }
}

/// "Live 128 cr · Today 412 cr", dropping "Live" when space is short or no Copilot agent is listed.
struct UsageSummaryView: View {
    let report: UsageReport
    let unit: UsageUnit

    private var showsLive: Bool { !report.byAddress.isEmpty }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if showsLive {
                HStack(spacing: 6) {
                    figure("Live", report.live)
                    Text("·").foregroundStyle(.tertiary)
                    figure("Today", report.today)
                }
            }
            figure("Today", report.today)
        }
        .font(.caption)
        .lineLimit(1)
        .padding(.horizontal, 4)
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func figure(_ title: String, _ amount: AICredits) -> some View {
        HStack(spacing: 3) {
            Text(title).foregroundStyle(.secondary)
            Text(UsageFormat.compact(amount, unit: unit))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .fixedSize()
    }

    private var help: String {
        var lines: [String] = []
        if showsLive {
            lines.append(
                "Live: \(UsageFormat.spoken(report.live, unit: unit)) in the current sessions of the Copilot agents listed here."
            )
        }
        lines.append(
            "Today: \(UsageFormat.spoken(report.today, unit: unit)) across all Copilot CLI sessions on this Mac.")
        lines.append("From Copilot CLI's session logs. 1 AI credit = US$0.01.")
        return lines.joined(separator: "\n")
    }

    private var accessibilityText: String {
        var parts: [String] = []
        if showsLive { parts.append("Live usage \(UsageFormat.spoken(report.live, unit: unit))") }
        parts.append("Today \(UsageFormat.spoken(report.today, unit: unit))")
        return parts.joined(separator: ", ")
    }
}

/// Quiet footer buttons with a hover highlight, drawn entirely in SwiftUI.
struct FooterButtonStyle: ButtonStyle {
    var iconOnly = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(Chrome(iconOnly: iconOnly, isPressed: configuration.isPressed))
    }

    struct Chrome: ViewModifier {
        let iconOnly: Bool
        let isPressed: Bool
        @State private var isHovered = false

        func body(content: Content) -> some View {
            content
                .font(iconOnly ? .body : .callout)
                .padding(.horizontal, iconOnly ? 6 : 8)
                .padding(.vertical, 5)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(isPressed ? 0.14 : isHovered ? 0.08 : 0))
                }
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .onHover { isHovered = $0 }
        }
    }
}

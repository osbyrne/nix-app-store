import AppKit
import SwiftUI

enum PillButtonVariant {
    case accent
    case neutral
    case destructive
}

/// Unified Applite-style capsule button used across Discover, Installed, Updates, and Setup.
struct TintedCapsuleButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var variant: PillButtonVariant = .accent
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(
            configuration: configuration,
            tint: tint,
            variant: variant,
            compact: compact
        )
    }

    private struct PillButtonBody: View {
        let configuration: Configuration
        let tint: Color
        let variant: PillButtonVariant
        let compact: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .foregroundColor(foregroundColor)
                .padding(.horizontal, compact ? 12 : 15)
                .padding(.vertical, compact ? 5 : 6.5)
                .background(
                    Capsule()
                        .fill(backgroundColor)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .onHover { hovering in
                    isHovered = hovering
                }
        }

        private var activeTint: Color {
            switch variant {
            case .accent: return tint
            case .neutral: return .primary
            case .destructive: return .red
            }
        }

        private var foregroundColor: Color {
            guard isEnabled else { return .secondary }
            switch variant {
            case .accent: return tint
            case .neutral: return .primary.opacity(0.88)
            case .destructive: return .red
            }
        }

        private var backgroundColor: Color {
            guard isEnabled else { return Color.secondary.opacity(0.10) }
            switch variant {
            case .accent, .destructive:
                if configuration.isPressed { return activeTint.opacity(0.28) }
                if isHovered { return activeTint.opacity(0.24) }
                return activeTint.opacity(0.17)
            case .neutral:
                if configuration.isPressed { return Color.primary.opacity(0.16) }
                if isHovered { return Color.primary.opacity(0.12) }
                return Color.primary.opacity(0.08)
            }
        }
    }
}

/// Subtle icon-only button for overflow `…` or inline trash actions, matching Applite rows.
struct SubtleIconButtonStyle: ButtonStyle {
    var tint: Color = .secondary

    func makeBody(configuration: Configuration) -> some View {
        SubtleIconButtonBody(configuration: configuration, tint: tint)
    }

    private struct SubtleIconButtonBody: View {
        let configuration: Configuration
        let tint: Color
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundColor(isEnabled ? (isHovered ? .primary : tint) : .secondary.opacity(0.45))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(
                            configuration.isPressed
                                ? Color.primary.opacity(0.14)
                                : (isHovered ? Color.primary.opacity(0.08) : Color.clear)
                        )
                )
                .contentShape(Circle())
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .onHover { hovering in
                    isHovered = hovering
                }
        }
    }
}

/// Substantial, congruent pill segmented control matching TintedCapsuleButtonStyle.
struct PillSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? Color.accentColor : .secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }
}

/// Congruent capsule search field for inline filtering.
struct CapsuleFilterField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6.5)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            Capsule()
                .stroke(Color.primary.opacity(0.09), lineWidth: 0.75)
        )
    }
}

/// Configures the hosting NSWindow so content scrolls smoothly under a unified translucent titlebar.
struct SeamlessWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.titlebarSeparatorStyle = .automatic
                window.titleVisibility = .visible
                window.styleMask.insert(.fullSizeContentView)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                window.titlebarSeparatorStyle = .automatic
            }
        }
    }
}

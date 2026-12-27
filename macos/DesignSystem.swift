import AppKit
import SwiftUI

enum PillButtonVariant {
    case accent
    case neutral
    case destructive
    case queued
}

/// Refined capsule action button with macOS 26 Liquid Glass feel and clean macOS 15 fallback.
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
                .overlay(
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: 0.75)
                )
                .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.14), value: isHovered)
                .onHover { hovering in
                    isHovered = hovering
                }
        }

        private var activeTint: Color {
            switch variant {
            case .accent: return tint
            case .neutral: return .primary
            case .destructive: return .red
            case .queued: return .secondary
            }
        }

        private var foregroundColor: Color {
            guard isEnabled else { return .secondary }
            switch variant {
            case .accent: return tint
            case .neutral: return .primary.opacity(0.9)
            case .destructive: return .red
            case .queued: return isHovered ? .primary : .secondary
            }
        }

        private var backgroundColor: Color {
            guard isEnabled else { return Color.secondary.opacity(0.08) }
            switch variant {
            case .accent, .destructive:
                if configuration.isPressed { return activeTint.opacity(0.30) }
                if isHovered { return activeTint.opacity(0.24) }
                return activeTint.opacity(0.16)
            case .neutral:
                if configuration.isPressed { return Color.primary.opacity(0.16) }
                if isHovered { return Color.primary.opacity(0.12) }
                return Color.primary.opacity(0.07)
            case .queued:
                if configuration.isPressed { return Color.primary.opacity(0.14) }
                if isHovered { return Color.primary.opacity(0.10) }
                return Color.secondary.opacity(0.12)
            }
        }

        private var borderColor: Color {
            guard isEnabled else { return Color.primary.opacity(0.05) }
            switch variant {
            case .accent, .destructive:
                return activeTint.opacity(isHovered ? 0.34 : 0.20)
            case .neutral, .queued:
                return Color.primary.opacity(isHovered ? 0.16 : 0.10)
            }
        }
    }
}

/// Subtle icon-only button for overflow `…` or inline trash actions.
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
                                ? Color.primary.opacity(0.16)
                                : (isHovered ? Color.primary.opacity(0.09) : Color.clear)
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

/// Congruent capsule segmented control matching our Liquid Glass aesthetic.
struct PillSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? Color.accentColor : .secondary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5.5)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.accentColor.opacity(0.24) : Color.clear,
                                    lineWidth: 0.75
                                )
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
        )
    }
}

// MARK: - Liquid Glass Surface Modifiers

extension View {
    /// Translucent grouped surface for Settings cards and inline banners.
    @ViewBuilder
    func translucentSurface(cornerRadius: CGFloat = 14, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background {
                if let tint {
                    shape
                        .fill(tint.opacity(0.10))
                        .overlay(shape.fill(.ultraThinMaterial).opacity(0.45))
                } else {
                    shape
                        .fill(Color.primary.opacity(0.045))
                }
            }
            .overlay(
                shape.strokeBorder(
                    (tint ?? Color.primary).opacity(tint != nil ? 0.28 : 0.09),
                    lineWidth: 0.75
                )
            )
            .clipShape(shape)
    }

    /// True Liquid Glass floating surface for overlays, bottom activity pill, and interactive inputs.
    @ViewBuilder
    func liquidGlassSurface(cornerRadius: CGFloat = 22, interactive: Bool = false, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    self.glassEffect(.regular.tint(tint), in: shape)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: shape)
                } else {
                    self.glassEffect(.regular, in: shape)
                }
            }
        } else {
            fallbackGlassSurface(shape: shape, tint: tint)
        }
        #else
        fallbackGlassSurface(shape: shape, tint: tint)
        #endif
    }

    private func fallbackGlassSurface(shape: RoundedRectangle, tint: Color?) -> some View {
        self
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay {
                        if let tint {
                            shape.fill(tint.opacity(0.12))
                        }
                    }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.28),
                            Color.white.opacity(0.08)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            )
            .shadow(color: Color.black.opacity(0.22), radius: 18, x: 0, y: 8)
    }

    /// Soft edge blur beneath toolbar and bottom overlay on macOS 26+.
    @ViewBuilder
    func softScrollEdgeEffects() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

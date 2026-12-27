import SwiftUI

struct FloatingActivityPill: View {
    @ObservedObject var viewModel: StoreViewModel
    @State private var isExpanded: Bool = false

    private var isVisible: Bool {
        viewModel.isInspectingDmg
            || !viewModel.activeOperations.isEmpty
            || !viewModel.queuedOperations.isEmpty
            || viewModel.phase != .idle
    }

    private var hasQueueOrActivity: Bool {
        viewModel.isInspectingDmg
            || !viewModel.activeOperations.isEmpty
            || !viewModel.queuedOperations.isEmpty
            || viewModel.phase.isBusy
    }

    var body: some View {
        Group {
            if isVisible {
                #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    GlassEffectContainer(spacing: 10) {
                        pillStack
                    }
                } else {
                    pillStack
                }
                #else
                pillStack
                #endif
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .animation(.spring(response: 0.34, dampingFraction: 0.84), value: isVisible)
        .animation(.spring(response: 0.30, dampingFraction: 0.84), value: isExpanded)
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: viewModel.queuedOperations.count)
        .onChange(of: hasQueueOrActivity) { _, active in
            if !active {
                isExpanded = false
            }
        }
    }

    private var pillStack: some View {
        VStack(spacing: 8) {
            if isExpanded && hasQueueOrActivity {
                expandedQueueCard
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            compactPill
        }
    }

    private var compactPill: some View {
        HStack(spacing: 10) {
            statusLeadingIcon

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(primaryStatusTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(primaryStatusColor)
                        .lineLimit(1)

                    if !viewModel.queuedOperations.isEmpty {
                        Text("+\(viewModel.queuedOperations.count) queued")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }

                if hasQueueOrActivity, !viewModel.latestLogLine.isEmpty, viewModel.latestLogLine != primaryStatusTitle {
                    Text(viewModel.latestLogLine)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 320, alignment: .leading)
                }
            }

            if hasQueueOrActivity {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
                .help(isExpanded ? "Hide activity queue" : "Show activity queue")
            } else {
                if case .failed = viewModel.phase {
                    Button("Logs") {
                        viewModel.selectedTab = .settings
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                }

                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                        viewModel.dismissPhase()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .liquidGlassSurface(cornerRadius: 24, interactive: true, tint: pillTint)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            if hasQueueOrActivity {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    isExpanded.toggle()
                }
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var expandedQueueCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Activity")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if viewModel.queuedOperations.count > 1 {
                    Button("Clear Queue") {
                        viewModel.clearQueuedOperations()
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                }
                Button("Logs") {
                    isExpanded = false
                    viewModel.selectedTab = .settings
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundColor(.accentColor)
            }

            if !viewModel.activeOperations.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(viewModel.activeOperations) { op in
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.mini)
                            Text(op.title)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text("Running")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.accentColor)
                        }
                    }
                }
            } else if viewModel.isInspectingDmg {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text("Inspecting disk image…")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                }
            }

            if !viewModel.queuedOperations.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(viewModel.queuedOperations) { op in
                        HStack(spacing: 8) {
                            Image(systemName: "clock")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text(op.title)
                                .font(.system(size: 12.5))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                viewModel.cancelQueuedOperation(id: op.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Cancel queued task")
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 390)
        .liquidGlassSurface(cornerRadius: 18)
    }

    @ViewBuilder
    private var statusLeadingIcon: some View {
        if viewModel.isInspectingDmg || viewModel.phase.isBusy || !viewModel.activeOperations.isEmpty {
            ProgressView()
                .controlSize(.small)
                .frame(width: 16, height: 16)
        } else if case .succeeded = viewModel.phase {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.green)
        } else if case .failed = viewModel.phase {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.red)
        }
    }

    private var primaryStatusTitle: String {
        if viewModel.isInspectingDmg {
            return "Inspecting .dmg…"
        }
        if viewModel.activeOperations.count > 1 {
            return "Moving \(viewModel.activeOperations.count) apps to Nix…"
        }
        if let first = viewModel.activeOperations.first {
            return "\(first.title)…"
        }
        switch viewModel.phase {
        case .idle:
            return ""
        case .checking:
            return "Checking for updates…"
        case .installing(let name):
            return "Installing \(name)…"
        case .removing(let name):
            return "Removing \(name)…"
        case .updating(let target):
            return "Updating \(target)…"
        case .bootstrapping(let tool):
            return "Setting up \(tool)…"
        case .succeeded(let message):
            return message
        case .failed(let message):
            return message
        }
    }

    private var primaryStatusColor: Color {
        if hasQueueOrActivity { return .primary }
        switch viewModel.phase {
        case .succeeded: return .primary
        case .failed: return .red
        default: return .primary
        }
    }

    private var pillTint: Color? {
        if hasQueueOrActivity { return nil }
        switch viewModel.phase {
        case .failed: return .red
        case .succeeded: return .green
        default: return nil
        }
    }
}

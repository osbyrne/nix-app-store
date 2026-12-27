import AppKit
import SwiftUI

struct InstallConfirmationSheet: View {
    let request: InstallRequest
    let onConfirm: () -> Void
    let onCancel: () -> Void

    private var kindLabel: String {
        switch request.kind {
        case .nixpkgs: return "Official nixpkgs Package"
        case .flake: return "Third-Party Nix Flake"
        case .githubRelease: return "GitHub Release (Hash-Verified Binary)"
        case .directDmg: return "macOS Disk Image (.dmg)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill((request.resolvedIsThirdParty ? Color.purple : Color.accentColor).opacity(0.15))
                    Image(systemName: request.resolvedIsThirdParty ? "link.circle.fill" : "shippingbox.fill")
                        .font(.title)
                        .foregroundColor(request.resolvedIsThirdParty ? .purple : .accentColor)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Install \(request.displayName)?")
                        .font(.title2.bold())
                    Text(kindLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(request.resolvedIsThirdParty ? .purple : .accentColor)
                }
            }

            if let desc = request.description, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                detailRow(label: "Target", value: request.resolvedTargetSummary)
                if let repo = request.githubRepo, !repo.isEmpty {
                    detailRow(label: "GitHub", value: repo)
                }
                if let asset = request.assetName, !asset.isEmpty {
                    detailRow(label: "Asset", value: asset)
                }
                if let sha = request.assetSha256, !sha.isEmpty {
                    detailRow(label: "SHA-256", value: sha)
                }
                if let flakeUrl = request.flakeUrl, !flakeUrl.isEmpty {
                    detailRow(label: "Flake URL", value: flakeUrl)
                }
                if let out = request.outputAttr, !out.isEmpty {
                    detailRow(label: "Output", value: out == "default" ? "default-bin if available, otherwise default" : out)
                }
                if let source = request.sourceUrl, !source.isEmpty {
                    detailRow(label: "Link", value: source)
                }
            }
            .padding(12)
            .translucentSurface(cornerRadius: 10)

            if request.resolvedIsThirdParty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundColor(.orange)
                    Text(
                        request.kind == .githubRelease
                            ? "Only install GitHub Releases from publishers you trust. Nix App Store will download the Apple Silicon macOS build, verify its published SHA-256 hash, and install it via Nix without compiling."
                            : request.kind == .directDmg
                                ? "Only install disk images from publishers you trust. Nix App Store will unpack the app declaratively into your Nix configuration."
                                : "Only install third-party flakes from publishers you trust. Nix App Store will lock this flake in your flake.lock and apply it via Nix."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(10)
                .translucentSurface(cornerRadius: 10, tint: .orange)
            }

            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                .keyboardShortcut(.cancelAction)

                Button("Install with Nix App Store") {
                    onConfirm()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 470)
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .frame(width: 68, alignment: .trailing)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct DmgInstallSheet: View {
    let inspection: DmgInspectionResult
    let onInstall: (DmgInstallStrategy) -> Void
    let onOpenDiskImageMounter: () -> Void
    let onCancel: () -> Void

    @State private var selectedStrategy: DmgInstallStrategy?

    init(
        inspection: DmgInspectionResult,
        onInstall: @escaping (DmgInstallStrategy) -> Void,
        onOpenDiskImageMounter: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.inspection = inspection
        self.onInstall = onInstall
        self.onOpenDiskImageMounter = onOpenDiskImageMounter
        self.onCancel = onCancel
        _selectedStrategy = State(initialValue: inspection.recommendedStrategy)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let icon = inspection.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 56, height: 56)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.accentColor.opacity(0.16))
                        Image(systemName: "externaldrive.fill")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundColor(.accentColor)
                    }
                    .frame(width: 56, height: 56)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(inspection.hasAppBundle ? "Install \(inspection.appName)?" : inspection.fileName)
                        .font(.title2.bold())
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(inspection.fileName)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        if let ver = inspection.version, !ver.isEmpty {
                            Text("· v\(ver)")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            if !inspection.hasAppBundle {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(.accentColor)
                    Text("No macOS .app bundle was found inside this disk image. You can mount it normally with macOS DiskImageMounter.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(12)
                .translucentSurface(cornerRadius: 12)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Installation Source")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)

                    ForEach(inspection.availableStrategies) { strategy in
                        strategyRow(strategy)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    if let url = inspection.directDownloadURL, !url.isEmpty {
                        detailRow(label: "Source", value: url)
                    }
                    detailRow(label: "SHA-256", value: String(inspection.sha256.prefix(24)) + "…")
                }
                .padding(10)
                .translucentSurface(cornerRadius: 10)
            }

            HStack(spacing: 10) {
                if inspection.hasAppBundle {
                    Button("Mount with DiskImageMounter") {
                        onOpenDiskImageMounter()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                }

                Spacer()

                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                .keyboardShortcut(.cancelAction)

                if let chosen = selectedStrategy, inspection.hasAppBundle {
                    Button("Install with Nix") {
                        onInstall(chosen)
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Open with DiskImageMounter") {
                        onOpenDiskImageMounter()
                    }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(22)
        .frame(width: 510)
    }

    private func strategyRow(_ strategy: DmgInstallStrategy) -> some View {
        let isSelected = selectedStrategy == strategy
        let isRecommended = inspection.recommendedStrategy == strategy

        return Button {
            selectedStrategy = strategy
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(isSelected ? .accentColor : .secondary)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(strategyTitle(strategy))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.primary)
                        if isRecommended {
                            Text("Recommended")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                                .foregroundColor(.accentColor)
                        }
                    }
                    Text(strategySubtitle(strategy))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                Spacer()
            }
            .padding(11)
            .translucentSurface(cornerRadius: 12, tint: isSelected ? .accentColor : nil)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func strategyTitle(_ strategy: DmgInstallStrategy) -> String {
        switch strategy {
        case .nixpkgs:
            return "Official nixpkgs (\(inspection.matchedNixpkgsApp?.attr ?? ""))"
        case .githubRelease:
            return "GitHub Release (\(inspection.githubRepo ?? ""))"
        case .directUrl:
            return "Declarative Download URL (Hash-Verified)"
        case .localDmg:
            return "Local .dmg in Nix Store Flake"
        }
    }

    private func strategySubtitle(_ strategy: DmgInstallStrategy) -> String {
        switch strategy {
        case .nixpkgs:
            return "Installs the official nixpkgs package with automatic update checks."
        case .githubRelease:
            return "Tracks this repository's GitHub Releases with SHA-256 verification and automatic updates."
        case .directUrl:
            return "Pins the detected browser download URL and SHA-256 in apps.json for reproducible Nix rebuilds."
        case .localDmg:
            return "No download URL metadata found. Copies this .dmg into your Nix App Store flake so Nix manages the app."
        }
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .frame(width: 58, alignment: .trailing)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

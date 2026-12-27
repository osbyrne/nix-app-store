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
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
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
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            if request.resolvedIsThirdParty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundColor(.orange)
                    Text(
                        request.kind == .githubRelease
                            ? "Only install GitHub Releases from publishers you trust. Nix App Store will download the Apple Silicon macOS build, verify its published SHA-256 hash, and install it via Nix without compiling."
                            : "Only install third-party flakes from publishers you trust. Nix App Store will lock this flake in your flake.lock and apply it via Nix."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                .padding(10)
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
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

private final class CustomFlakeSheetState: ObservableObject {
    @Published var inputText: String = ""
    @Published var customName: String = ""
    @Published var validationError: String?
    @Published var submitting: Bool = false
}

struct CustomFlakeInstallSheet: View {
    @ObservedObject var viewModel: StoreViewModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state = CustomFlakeSheetState()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Install from GitHub Release, Flake, or Link")
                .font(.title3.bold())

            Text("Paste a GitHub repo (owner/repo or https://github.com/owner/repo), a flake reference (github:owner/repo#app), a nixpkgs package, or a nix-app-store:// URL.")
                .font(.caption)
                .foregroundColor(.secondary)

            TextField("owner/repo, github:owner/repo#default, or nix-app-store://...", text: $state.inputText)
                .textFieldStyle(.roundedBorder)

            TextField("Display Name (optional)", text: $state.customName)
                .textFieldStyle(.roundedBorder)

            if let validationError = state.validationError {
                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.red)
            }

            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                .keyboardShortcut(.cancelAction)

                Button("Continue") {
                    submit()
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                .keyboardShortcut(.defaultAction)
                .disabled(state.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || state.submitting)
            }
        }
        .padding(20)
        .frame(width: 470)
    }

    private func submit() {
        let input = state.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = state.customName.trimmingCharacters(in: .whitespacesAndNewlines)
        state.validationError = nil
        state.submitting = true

        Task {
            defer { state.submitting = false }
            do {
                let parsed = try await viewModel.parseCustomInstallInput(input, customName: name)
                dismiss()
                viewModel.applyParsedLink(parsed)
            } catch {
                state.validationError = error.localizedDescription
            }
        }
    }
}

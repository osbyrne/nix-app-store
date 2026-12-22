import NixAppStoreCore
import SwiftUI

struct InstallConfirmationSheet: View {
    let request: InstallRequest
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill((request.isThirdPartyFlake ? Color.purple : Color.accentColor).opacity(0.15))
                    Image(systemName: request.isThirdPartyFlake ? "link.circle.fill" : "shippingbox.fill")
                        .font(.title)
                        .foregroundColor(request.isThirdPartyFlake ? .purple : .accentColor)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Install \(request.displayName)?")
                        .font(.title2.bold())
                    Text(request.isThirdPartyFlake ? "Third-Party Nix Flake" : "Official nixpkgs Package")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(request.isThirdPartyFlake ? .purple : .accentColor)
                }
            }

            if let desc = request.description, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                detailRow(label: "Target", value: request.targetSummary)
                if let flakeUrl = request.flakeUrl {
                    detailRow(label: "Flake URL", value: flakeUrl)
                }
                if let out = request.outputAttr {
                    detailRow(label: "Output", value: out == "default" ? "default-bin if available, otherwise default" : out)
                }
                if let source = request.sourceURLString {
                    detailRow(label: "Link", value: source)
                }
            }
            .padding(12)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)

            if request.isThirdPartyFlake {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundColor(.orange)
                    Text("Only install third-party flakes from publishers you trust. Nix App Store will lock this flake in your flake.lock and apply it via nix-darwin.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(10)
                .background(Color.orange.opacity(0.1))
                .cornerRadius(8)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Button("Install with Nix App Store") {
                    onConfirm()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 460)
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
}

struct CustomFlakeInstallSheet: View {
    @ObservedObject var viewModel: StoreViewModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state = CustomFlakeSheetState()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Install from Flake or nix-app-store:// Link")
                .font(.title3.bold())

            Text("Paste a flake reference (e.g. github:owner/repo#app), a nixpkgs package name, or a nix-app-store:// URL.")
                .font(.caption)
                .foregroundColor(.secondary)

            TextField("github:owner/repo#default or nix-app-store://install?...", text: $state.inputText)
                .textFieldStyle(.roundedBorder)

            TextField("Display Name (optional)", text: $state.customName)
                .textFieldStyle(.roundedBorder)

            if let validationError = state.validationError {
                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Continue") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(state.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func submit() {
        let trimmed = state.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        state.validationError = nil

        if trimmed.lowercased().hasPrefix("nix-app-store://") {
            guard let url = URL(string: trimmed) else {
                state.validationError = "Invalid URL format."
                return
            }
            dismiss()
            viewModel.handleIncomingURL(url)
            return
        }

        let nameTrimmed = state.customName.trimmingCharacters(in: .whitespacesAndNewlines)

        // Check if it looks like a flake reference
        let flakePrefixes = ["github:", "gitlab:", "sourcehut:", "https://", "git+https://"]
        if flakePrefixes.contains(where: { trimmed.lowercased().hasPrefix($0) }) {
            let parts = URLSchemeHandler.splitFlakeReference(trimmed)
            do {
                try URLSchemeHandler.validateFlakeURL(parts.flakeUrl)
                let outAttr = parts.outputAttr ?? "default"
                try URLSchemeHandler.validateOutputAttr(outAttr)
                let urlString = URLSchemeHandler.buildFlakeInstallURL(
                    flake: parts.flakeUrl,
                    pkg: outAttr,
                    name: nameTrimmed.isEmpty ? nil : nameTrimmed
                )
                if let url = URL(string: urlString) {
                    dismiss()
                    viewModel.handleIncomingURL(url)
                }
            } catch {
                state.validationError = error.localizedDescription
            }
            return
        }

        // Otherwise treat as a nixpkgs package attribute
        do {
            try URLSchemeHandler.validatePackageAttr(trimmed)
            let urlString = URLSchemeHandler.buildNixpkgsInstallURL(
                pkg: trimmed,
                name: nameTrimmed.isEmpty ? nil : nameTrimmed
            )
            if let url = URL(string: urlString) {
                dismiss()
                viewModel.handleIncomingURL(url)
            }
        } catch {
            state.validationError = error.localizedDescription
        }
    }
}

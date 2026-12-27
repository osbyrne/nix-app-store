import AppKit
import SwiftUI

private final class ExternalSourceFormState: ObservableObject {
    @Published var name = ""
    @Published var kind: ExternalSourceKind = .nixBuild
    @Published var sourcePath = ""
    @Published var outputAttr = ""
    @Published var packageAttr = "paths"
    @Published var profilePath = ""
    @Published var updateCommand = ""
    @Published var errorMessage: String?
    @Published var saving = false

    func reset() {
        name = ""
        kind = .nixBuild
        sourcePath = ""
        outputAttr = ""
        packageAttr = "paths"
        profilePath = ""
        updateCommand = ""
        errorMessage = nil
    }
}

struct ExternalSourceSheet: View {
    @ObservedObject var viewModel: StoreViewModel
    @StateObject private var form = ExternalSourceFormState()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Track External Nix Installation")
                .font(.title2.bold())
            Text("Follow a flake output or a standalone Nix build profile. Nix App Store will compare the active profile with the source's current packages without modifying your configuration.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            PillSegmentedControl(
                options: ExternalSourceKind.allCases,
                selection: $form.kind
            ) { kind in
                switch kind {
                case .nixBuild: return "Nix Build Profile"
                case .flake: return "Flake Output"
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                labeledField("Name", text: $form.name, prompt: "Water Tools")
                HStack {
                    labeledField("Source Path", text: $form.sourcePath, prompt: sourcePrompt)
                    Button("Choose...") { pickSource() }
                        .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
                }
                if form.kind == .flake {
                    labeledField("Output Attr", text: $form.outputAttr, prompt: "packages.aarch64-darwin.my-package")
                } else {
                    labeledField("Package Attr", text: $form.packageAttr, prompt: "paths (optional, for buildEnv)")
                }
                labeledField("Active Profile", text: $form.profilePath, prompt: "~/.local/share/water-tools (optional)")
                labeledField("Update Command", text: $form.updateCommand, prompt: "./install.sh (optional)")
            }

            Text(helpText)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let error = form.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral))
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add Source") { addSource() }
                    .buttonStyle(TintedCapsuleButtonStyle(variant: .accent))
                    .keyboardShortcut(.defaultAction)
                    .disabled(form.saving
                        || form.name.trimmingCharacters(in: .whitespaces).isEmpty
                        || form.sourcePath.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private var sourcePrompt: String {
        switch form.kind {
        case .nixBuild: return "~/code/me/dotfiles/nix/hosts/water/mac/default.nix"
        case .flake: return "~/code/me/dotfiles"
        }
    }

    private var helpText: String {
        switch form.kind {
        case .nixBuild:
            return "For a buildEnv/profile, set Package Attr to `paths` and Active Profile to the symlink created by `nix-build -o`. Leave Update Command empty to let Nix App Store rebuild the same expression into the profile; set it to your dotfiles install script if needed."
        case .flake:
            return "Set Output Attr to the package you want to track. If Active Profile is set, Nix App Store reads the active versions from that profile; otherwise it can still show the source's packages without marking them installed."
        }
    }

    private func labeledField(_ label: String, text: Binding<String>, prompt: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .frame(width: 110, alignment: .trailing)
            TextField(prompt, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func pickSource() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            form.sourcePath = url.path
            if form.name.isEmpty {
                form.name = url.deletingPathExtension().lastPathComponent
            }
        }
    }

    private func addSource() {
        form.saving = true
        form.errorMessage = nil
        Task {
            defer { form.saving = false }
            do {
                try await viewModel.addExternalSource(
                    name: form.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    kind: form.kind,
                    sourcePath: form.sourcePath.trimmingCharacters(in: .whitespacesAndNewlines),
                    outputAttr: form.kind == .flake ? form.outputAttr.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                    packageAttr: form.kind == .nixBuild ? form.packageAttr.trimmingCharacters(in: .whitespacesAndNewlines) : "",
                    profilePath: form.profilePath.trimmingCharacters(in: .whitespacesAndNewlines),
                    updateCommand: form.updateCommand.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                form.reset()
                dismiss()
            } catch {
                form.errorMessage = error.localizedDescription
            }
        }
    }
}

struct ExternalSourcesSection: View {
    @ObservedObject var viewModel: StoreViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Externally Managed Nix Installations")
                    .font(.headline)
                Spacer()
                Button {
                    viewModel.showExternalSourceSheet = true
                } label: {
                    Label("Add External Source", systemImage: "plus")
                }
                .buttonStyle(TintedCapsuleButtonStyle(variant: .neutral, compact: true))
            }

            Text("Track packages from flake outputs or standalone Nix build profiles (for example a `water-tools` buildEnv). These are read-only unless you choose to update them.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if viewModel.externalSources.isEmpty {
                Text("No external sources configured.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(viewModel.externalSources) { source in
                        HStack(spacing: 10) {
                            Image(systemName: source.kind == .flake ? "link.circle.fill" : "shippingbox.fill")
                                .foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.name)
                                    .font(.body.weight(.medium))
                                Text(source.sourceSummary)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            if let profile = source.profilePath, !profile.isEmpty {
                                Text(profile)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: 220, alignment: .trailing)
                            }
                            Button(role: .destructive) {
                                viewModel.pendingExternalSourceRemoval = source
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                            }
                            .buttonStyle(SubtleIconButtonStyle(tint: .secondary))
                            .disabled(viewModel.isBusy)
                        }
                        .padding(8)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(8)
                    }
                }
            }
        }
    }
}

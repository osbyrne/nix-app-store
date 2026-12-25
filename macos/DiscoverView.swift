import AppKit
import SwiftUI

struct DiscoverView: View {
    @ObservedObject var viewModel: StoreViewModel

    private let columns = [
        GridItem(.adaptive(minimum: 290, maximum: 420), spacing: 24)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerSection

                if !viewModel.envStatus.isReady {
                    setupReminderBanner
                }

                if viewModel.isSearchingNixpkgs {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Searching nixpkgs for \"\(viewModel.searchQuery)\"...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                } else if let searchError = viewModel.searchError {
                    Label(searchError, systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                if !viewModel.liveSearchResults.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("nixpkgs Search Results (\(viewModel.liveSearchResults.count))")
                                .font(.headline)
                            Spacer()
                            Button("Clear") {
                                viewModel.liveSearchResults = []
                                viewModel.searchError = nil
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }

                        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                            ForEach(viewModel.liveSearchResults) { app in
                                AppCatalogCard(app: app, viewModel: viewModel)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(viewModel.selectedCategory == "All" ? "Featured Mac Apps" : viewModel.selectedCategory)
                            .font(.headline)
                        Spacer()
                        if !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && !viewModel.isSearchingNixpkgs
                            && viewModel.liveSearchResults.isEmpty
                        {
                            Button("Search all of nixpkgs") {
                                viewModel.searchNixpkgsNow()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                            .foregroundColor(.accentColor)
                        } else {
                            Text("\(viewModel.filteredCuratedApps.count) apps")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    if viewModel.filteredCuratedApps.isEmpty {
                        VStack(spacing: 10) {
                            Text("No featured apps matched \"\(viewModel.searchQuery)\".")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            if !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button {
                                    viewModel.searchNixpkgsNow()
                                } label: {
                                    Label("Search nixpkgs for \"\(viewModel.searchQuery)\"", systemImage: "magnifyingglass")
                                }
                                .buttonStyle(TintedCapsuleButtonStyle(tint: .accentColor))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                            ForEach(viewModel.filteredCuratedApps) { app in
                                AppCatalogCard(app: app, viewModel: viewModel)
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Discover")
                    .font(.largeTitle.bold())
                Text("Declarative macOS apps from nixpkgs, Nix flakes, and hash-verified GitHub Releases.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                Picker("Category", selection: $viewModel.selectedCategory) {
                    ForEach(appCategories, id: \.self) { category in
                        Text(category).tag(category)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()

                Button {
                    viewModel.showCustomFlakeSheet = true
                } label: {
                    Label("GitHub / Flake", systemImage: "plus")
                }
                .help("Install from a GitHub Release or Nix flake")
                .disabled(viewModel.isBusy)
            }
        }
    }

    private var setupReminderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundColor(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Finish setting up Nix App Store")
                    .font(.headline)
                Text("Install Determinate Nix and bootstrap nix-darwin before installing apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Open Setup") {
                viewModel.selectedTab = .setup
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(10)
    }
}

struct TintedCapsuleButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(isEnabled ? tint : .secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(
                        isEnabled
                            ? tint.opacity(configuration.isPressed ? 0.26 : (isHovered ? 0.22 : 0.15))
                            : Color.secondary.opacity(0.10)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

struct AppCatalogCard: View {
    let app: CatalogApp
    @ObservedObject var viewModel: StoreViewModel

    private var installed: Bool {
        viewModel.isInstalled(attr: app.attr)
    }

    private var bundlePath: String? {
        viewModel.bundlePath(forAttr: app.attr, name: app.name)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            AppIconView(
                cacheKey: app.id,
                bundlePath: bundlePath,
                iconUrls: app.iconUrls ?? [],
                fallbackSymbol: app.resolvedSymbol,
                size: 52
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)

                Text(app.summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            actionButton
        }
        .padding(.vertical, 4)
        .help(app.attr)
    }

    @ViewBuilder
    private var actionButton: some View {
        if installed {
            if let path = bundlePath {
                Button {
                    viewModel.openApp(at: path)
                } label: {
                    Text("Open")
                }
                .buttonStyle(TintedCapsuleButtonStyle(tint: .accentColor))
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                    Text("Installed")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundColor(.green)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.green.opacity(0.14)))
            }
        } else {
            Button {
                viewModel.promptInstall(catalogApp: app)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 11, weight: .bold))
                    Text("Install")
                }
            }
            .buttonStyle(TintedCapsuleButtonStyle(tint: .accentColor))
            .disabled(viewModel.isBusy)
        }
    }
}

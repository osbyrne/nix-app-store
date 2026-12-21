import AppKit
import NixAppStoreCore
import SwiftUI

struct DiscoverView: View {
    @ObservedObject var viewModel: StoreViewModel

    private let columns = [
        GridItem(.adaptive(minimum: 270, maximum: 420), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerSection
                searchBarSection
                categoryPills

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
                    .padding(.vertical, 8)
                } else if let searchError = viewModel.searchError {
                    Label(searchError, systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                if !viewModel.liveSearchResults.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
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

                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(viewModel.liveSearchResults) { app in
                                AppCatalogCard(app: app, viewModel: viewModel)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(viewModel.selectedCategory == .all ? "Featured Mac Apps" : viewModel.selectedCategory.rawValue)
                            .font(.headline)
                        Spacer()
                        Text("\(viewModel.filteredCuratedApps.count) apps")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if viewModel.filteredCuratedApps.isEmpty {
                        VStack(spacing: 8) {
                            Text("No curated apps matched \"\(viewModel.searchQuery)\".")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            if !viewModel.searchQuery.isEmpty {
                                Button("Search all of nixpkgs for \"\(viewModel.searchQuery)\"") {
                                    viewModel.searchNixpkgsNow()
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .background(Color(NSColor.controlBackgroundColor))
                        .cornerRadius(10)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(viewModel.filteredCuratedApps) { app in
                                AppCatalogCard(app: app, viewModel: viewModel)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Discover")
                    .font(.largeTitle.bold())
                Text("Declarative macOS apps powered by Determinate Nix and nix-darwin.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                viewModel.showCustomFlakeSheet = true
            } label: {
                Label("Install from Flake", systemImage: "link.badge.plus")
            }
            .disabled(viewModel.isBusy)
        }
    }

    private var searchBarSection: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Filter featured apps or press Return to search nixpkgs...", text: $viewModel.searchQuery)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        viewModel.searchNixpkgsNow()
                    }
                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                        viewModel.liveSearchResults = []
                        viewModel.searchError = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(NSColor.textBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
            )
            .cornerRadius(8)

            Button("Search nixpkgs") {
                viewModel.searchNixpkgsNow()
            }
            .disabled(viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSearchingNixpkgs)
        }
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AppCategory.allCases) { category in
                    let isSelected = viewModel.selectedCategory == category
                    Button {
                        viewModel.selectedCategory = category
                    } label: {
                        Label(category.rawValue, systemImage: category.symbolName)
                            .font(.caption.weight(isSelected ? .semibold : .regular))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(isSelected ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                            .foregroundColor(isSelected ? .white : .primary)
                            .cornerRadius(16)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var setupReminderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Finish setting up Nix App Store")
                    .font(.subheadline.weight(.semibold))
                Text("Install Determinate Nix and bootstrap nix-darwin before installing apps.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("Open Setup") {
                viewModel.selectedTab = .setup
            }
            .buttonStyle(.borderedProminent)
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
        HStack(alignment: .top, spacing: 12) {
            appIconView
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(app.name)
                        .font(.headline)
                        .lineLimit(1)
                    if let version = app.version {
                        Text(version)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Text(app.summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Text(app.attr)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(4)

                    Spacer()

                    if installed {
                        if let path = bundlePath {
                            Button("Open") {
                                viewModel.openApp(at: path)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else {
                            Label("Installed", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.medium))
                                .foregroundColor(.green)
                        }
                    } else {
                        Button("Get") {
                            viewModel.promptInstall(catalogApp: app)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(viewModel.isBusy)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .background(Color(NSColor.controlBackgroundColor))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
        )
        .cornerRadius(12)
    }

    @ViewBuilder
    private var appIconView: some View {
        if let path = bundlePath {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(0.14))
                Image(systemName: app.symbolName)
                    .font(.title2)
                    .foregroundColor(.accentColor)
            }
        }
    }
}

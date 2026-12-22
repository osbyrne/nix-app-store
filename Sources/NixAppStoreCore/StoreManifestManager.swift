import Foundation

public struct ManifestSnapshot: Sendable {
    public let manifestData: Data?
    public let flakeData: Data?
    public let lockData: Data?
}

public enum ManifestError: LocalizedError, Equatable {
    case alreadyInstalled(String)
    case notFound(String)
    case invalidEntry(String)

    public var errorDescription: String? {
        switch self {
        case .alreadyInstalled(let name):
            return "\(name) is already installed in Nix App Store."
        case .notFound(let id):
            return "App \(id) was not found in apps.json."
        case .invalidEntry(let detail):
            return "Invalid app entry: \(detail)"
        }
    }
}

public final class StoreManifestManager {
    public let flakeDirectoryURL: URL

    public var manifestURL: URL {
        flakeDirectoryURL.appendingPathComponent("apps.json")
    }

    public var flakeURL: URL {
        flakeDirectoryURL.appendingPathComponent("flake.nix")
    }

    public init(flakeDirectoryURL: URL) {
        self.flakeDirectoryURL = flakeDirectoryURL
    }

    public func loadManifest() -> StoreManifest {
        (try? readManifest()) ?? StoreManifest()
    }

    func readManifest() throws -> StoreManifest {
        let data = try Data(contentsOf: manifestURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(StoreManifest.self, from: data)
    }

    public func saveManifest(_ manifest: StoreManifest) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: flakeDirectoryURL, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private var lockURL: URL { flakeDirectoryURL.appendingPathComponent("flake.lock") }

    // Older bootstrap runs let root create the lock in the user's managed directory.
    func prepareManagedLock() throws {
        let fm = FileManager.default
        guard StoreFlakeGenerator.isManagedStoreFlake(at: flakeURL),
              fm.fileExists(atPath: lockURL.path),
              !fm.isWritableFile(atPath: lockURL.path) else { return }
        let attrs = try fm.attributesOfItem(atPath: lockURL.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular,
              attrs[.ownerAccountID] as? Int == 0,
              try fm.attributesOfItem(atPath: flakeDirectoryURL.path)[.ownerAccountID] as? Int == Int(getuid())
        else { return }
        let bytes = try Data(contentsOf: lockURL)
        try bytes.write(to: lockURL, options: .atomic)
    }

    public func takeSnapshot() throws -> ManifestSnapshot {
        let lock = FileManager.default.fileExists(atPath: lockURL.path) ? try Data(contentsOf: lockURL) : nil
        return ManifestSnapshot(
            manifestData: try? Data(contentsOf: manifestURL),
            flakeData: try? Data(contentsOf: flakeURL),
            lockData: lock
        )
    }

    public func restoreSnapshot(_ snapshot: ManifestSnapshot) {
        let fm = FileManager.default
        if let lock = snapshot.lockData {
            if (try? Data(contentsOf: lockURL)) != lock {
                try? lock.write(to: lockURL, options: .atomic)
            }
        } else {
            try? fm.removeItem(at: lockURL)
        }
        if let manifestData = snapshot.manifestData {
            try? manifestData.write(to: manifestURL, options: .atomic)
        } else {
            try? fm.removeItem(at: manifestURL)
        }

        if let flakeData = snapshot.flakeData {
            try? flakeData.write(to: flakeURL, options: .atomic)
        } else {
            try? fm.removeItem(at: flakeURL)
        }
    }

    public func makeEntry(from request: InstallRequest, existingApps: [StoreAppEntry]) throws -> StoreAppEntry {
        switch request.kind {
        case .nixpkgs:
            guard let attr = request.nixpkgsAttr, !attr.isEmpty else {
                throw ManifestError.invalidEntry("Missing nixpkgs attribute.")
            }
            let id = "nixpkgs:\(attr)"
            if existingApps.contains(where: { $0.id == id }) {
                throw ManifestError.alreadyInstalled(request.displayName)
            }
            return StoreAppEntry(
                id: id,
                name: request.displayName,
                kind: .nixpkgs,
                attr: attr,
                description: request.description,
                installedAt: Date()
            )

        case .flake:
            guard let flakeUrl = request.flakeUrl, !flakeUrl.isEmpty else {
                throw ManifestError.invalidEntry("Missing flake URL.")
            }
            let outputAttr = (request.outputAttr?.isEmpty == false) ? request.outputAttr! : "default"
            let id = "flake:\(flakeUrl)#\(outputAttr)"
            if existingApps.contains(where: { $0.id == id }) {
                throw ManifestError.alreadyInstalled(request.displayName)
            }

            // Reuse existing inputName if the same flakeUrl is already referenced by another output
            let inputName: String
            if let existingSameFlake = existingApps.first(where: { $0.kind == .flake && $0.flakeUrl == flakeUrl }),
               let existingInput = existingSameFlake.inputName {
                inputName = existingInput
            } else {
                let existingInputs = Set(existingApps.compactMap { $0.inputName })
                inputName = Self.uniqueInputName(for: flakeUrl, existing: existingInputs)
            }

            return StoreAppEntry(
                id: id,
                name: request.displayName,
                kind: .flake,
                flakeUrl: flakeUrl,
                outputAttr: outputAttr,
                inputName: inputName,
                description: request.description,
                installedAt: Date()
            )
        }
    }

    @discardableResult
    public func addApp(from request: InstallRequest) throws -> (StoreManifest, StoreAppEntry) {
        var manifest = loadManifest()
        let entry = try makeEntry(from: request, existingApps: manifest.apps)
        manifest.apps.append(entry)
        manifest.apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        try saveManifest(manifest)
        return (manifest, entry)
    }

    @discardableResult
    public func removeApp(id: String) throws -> (StoreManifest, StoreAppEntry) {
        var manifest = loadManifest()
        guard let idx = manifest.apps.firstIndex(where: { $0.id == id }) else {
            throw ManifestError.notFound(id)
        }
        let removed = manifest.apps.remove(at: idx)
        try saveManifest(manifest)
        return (manifest, removed)
    }

    public static func sanitizeInputName(from flakeUrl: String) -> String {
        var stripped = flakeUrl
        for prefix in ["github:", "gitlab:", "sourcehut:", "git+https://", "https://", "http://"] {
            if stripped.lowercased().hasPrefix(prefix) {
                stripped = String(stripped.dropFirst(prefix.count))
                break
            }
        }
        let allowed = CharacterSet.alphanumerics
        var parts: [String] = []
        var current = ""
        for scalar in stripped.lowercased().unicodeScalars {
            if allowed.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                parts.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            parts.append(current)
        }

        let joined = parts.prefix(4).joined(separator: "_")
        let base = joined.isEmpty ? "custom" : String(joined.prefix(40))
        return "app_\(base)"
    }

    public static func uniqueInputName(for flakeUrl: String, existing: Set<String>) -> String {
        let base = sanitizeInputName(from: flakeUrl)
        if !existing.contains(base) {
            return base
        }
        var counter = 2
        while existing.contains("\(base)_\(counter)") {
            counter += 1
        }
        return "\(base)_\(counter)"
    }
}

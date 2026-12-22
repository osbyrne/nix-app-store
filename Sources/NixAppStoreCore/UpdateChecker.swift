import Foundation

public struct UpdateCheckerError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }

    public init(message: String) {
        self.message = message
    }
}

public final class UpdateChecker {
    private let config: AppConfig

    private static var cacheURL: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let dir = caches.appendingPathComponent("NixAppStore", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("last-check.json")
    }

    public init(config: AppConfig) {
        self.config = config
    }

    public static func loadCachedResult() -> CheckResult? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(CheckResult.self, from: data)
    }

    public static func saveCachedResult(_ result: CheckResult) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(result) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    public func checkForUpdates(log: @escaping (String) -> Void) async throws -> CheckResult {
        let fm = FileManager.default
        let sourceURL = config.flakeDirectoryURL

        guard fm.fileExists(atPath: sourceURL.appendingPathComponent("flake.nix").path) else {
            throw UpdateCheckerError(message: "No flake.nix found at \(config.flakePath)")
        }

        let cachesDir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("NixAppStore", isDirectory: true)
        let tempDir = cachesDir.appendingPathComponent("check-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        log("Preparing isolated copy of flake in \(tempDir.path)...")
        try copyFlakeWorkspace(from: sourceURL, to: tempDir)

        let lockURL = tempDir.appendingPathComponent("flake.lock")
        let originalLockData = try? Data(contentsOf: lockURL)

        log("Evaluating currently locked packages for #\(config.hostName)...")
        let currentPackages = try evaluatePackages(flakeDir: tempDir, log: log)

        log("Running nix flake update in temporary directory...")
        let updateExit = try ProcessRunner.runStreaming(
            executable: config.nixBin,
            arguments: ["flake", "update", "--flake", "path:\(tempDir.path)"],
            workingDirectory: tempDir,
            log: log
        )
        guard updateExit == 0 else {
            throw UpdateCheckerError(message: "nix flake update failed with exit code \(updateExit)")
        }

        let updatedLockData = try? Data(contentsOf: lockURL)
        let lockChanged = originalLockData != updatedLockData

        let updatedPackages: [RawNixPkg]
        if lockChanged {
            log("flake.lock changed; evaluating available package versions...")
            updatedPackages = try evaluatePackages(flakeDir: tempDir, log: log)
        } else {
            log("flake.lock is already up to date.")
            updatedPackages = currentPackages
        }

        let installedBundles = discoverInstalledGUIAppBundles()
        let manifest = StoreManifestManager(flakeDirectoryURL: sourceURL).loadManifest()

        let updatedByKey = Dictionary(
            updatedPackages.map { ("\($0.source):\($0.pname)", $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var seenKeys = Set<String>()
        var items: [AppUpdateItem] = []

        for pkg in currentPackages {
            let key = "\(pkg.source):\(pkg.pname)"
            guard !seenKeys.contains(key) else { continue }
            seenKeys.insert(key)

            let available = updatedByKey[key]?.version ?? pkg.version
            let bundlePath = installedBundles[pkg.pname] ?? installedBundles[pkg.pname.lowercased()]
            let isGUI = bundlePath != nil

            let matchedEntry = matchManifestEntry(forPname: pkg.pname, in: manifest)
            let inputName: String? = {
                if let entry = matchedEntry {
                    return entry.kind == .flake ? entry.inputName : "nixpkgs"
                }
                return nil
            }()

            items.append(
                AppUpdateItem(
                    pname: pkg.pname,
                    currentVersion: pkg.version,
                    availableVersion: available,
                    source: pkg.source,
                    isGUIApp: isGUI,
                    appBundlePath: bundlePath,
                    manifestEntryID: matchedEntry?.id,
                    flakeInputName: inputName
                )
            )
        }

        // Sort: updates first, then GUI apps, then alphabetical
        items.sort { lhs, rhs in
            if lhs.hasUpdate != rhs.hasUpdate { return lhs.hasUpdate }
            if lhs.isGUIApp != rhs.isGUIApp { return lhs.isGUIApp }
            return lhs.pname.localizedCaseInsensitiveCompare(rhs.pname) == .orderedAscending
        }

        let result = CheckResult(
            checkedAt: Date(),
            items: items,
            flakeLockChanged: lockChanged
        )
        UpdateChecker.saveCachedResult(result)
        return result
    }

    private func matchManifestEntry(forPname pname: String, in manifest: StoreManifest) -> StoreAppEntry? {
        let lowered = pname.lowercased()
        return manifest.apps.first { entry in
            if let attr = entry.attr {
                let leaf = attr.components(separatedBy: ".").last?.lowercased() ?? attr.lowercased()
                if leaf == lowered || attr.lowercased() == lowered {
                    return true
                }
                // Handle common nixpkgs -bin / -desktop suffixes
                let strippedLeaf = leaf
                    .replacingOccurrences(of: "-bin", with: "")
                    .replacingOccurrences(of: "-desktop", with: "")
                if strippedLeaf == lowered {
                    return true
                }
            }
            if let outAttr = entry.outputAttr, outAttr.lowercased() == lowered {
                return true
            }
            if entry.name.lowercased() == lowered {
                return true
            }
            return false
        }
    }

    private func copyFlakeWorkspace(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let entries = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
        for entry in entries {
            let name = entry.lastPathComponent
            if name == ".git" || name == "result" || name.hasPrefix("result-") {
                continue
            }
            let target = destination.appendingPathComponent(name)
            try fm.copyItem(at: entry, to: target)
        }
    }

    private struct RawNixPkg: Decodable {
        let pname: String
        let version: String
        let source: String
    }

    private func evaluatePackages(flakeDir: URL, log: @escaping (String) -> Void) throws -> [RawNixPkg] {
        let applyExpr = """
        cfg:
        let
          extract = source: pkgsList:
            builtins.filter (x: x != null) (map (p:
              if builtins.isAttrs p && (p ? pname || p ? name) then
                let
                  parsed = builtins.parseDrvName (p.name or (p.pname or "unknown"));
                in {
                  pname = p.pname or parsed.name;
                  version = p.version or parsed.version;
                  inherit source;
                }
              else null
            ) pkgsList);
          sysPkgs = extract "system" (cfg.environment.systemPackages or []);
          hmUsers = cfg.home-manager.users or {};
          hmPkgs = builtins.concatLists (map (u: extract "home" (u.home.packages or [])) (builtins.attrValues hmUsers));
        in sysPkgs ++ hmPkgs
        """

        let attr = "path:\(flakeDir.path)#darwinConfigurations.\(config.hostName).config"
        let result = try ProcessRunner.runCapturingOutput(
            executable: config.nixBin,
            arguments: ["eval", "--json", attr, "--apply", applyExpr],
            workingDirectory: flakeDir
        )

        if !result.stderr.isEmpty {
            for line in result.stderr.split(separator: "\n") {
                log(String(line))
            }
        }

        guard result.exitCode == 0 else {
            throw UpdateCheckerError(message: "nix eval failed (exit \(result.exitCode)): \(result.stderr)")
        }

        guard let data = result.stdout.data(using: .utf8) else {
            throw UpdateCheckerError(message: "Failed to decode nix eval output as UTF-8")
        }

        return try JSONDecoder().decode([RawNixPkg].self, from: data)
    }

    /// Scans /Applications/Nix Apps and ~/Applications/Home Manager Apps to map
    /// Nix package names to their installed `.app` bundle path.
    public func discoverInstalledGUIAppBundles() -> [String: String] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let appDirs = [
            "/Applications/Nix Apps",
            SystemUpdater.userProfile.appendingPathComponent("Applications").path,
            "\(home)/Applications/Home Manager Apps"
        ]

        var bundles: [String: String] = [:]
        for dir in appDirs {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for entry in entries where entry.hasSuffix(".app") {
                let fullPath = "\(dir)/\(entry)"
                let resolved = (try? fm.destinationOfSymbolicLink(atPath: fullPath)) ?? fullPath
                // Store path looks like: /nix/store/<32-char-hash>-<pname>-<version>/Applications/Foo.app
                if let storeComponent = resolved.components(separatedBy: "/").first(where: { $0.count > 33 && $0.dropFirst(32).hasPrefix("-") }) {
                    let drvName = String(storeComponent.dropFirst(33))
                    if let dashIdx = drvName.lastIndex(of: "-") {
                        let suffix = drvName[drvName.index(after: dashIdx)...]
                        if suffix.first?.isNumber == true {
                            let stripped = String(drvName[..<dashIdx])
                            bundles[stripped] = fullPath
                            bundles[stripped.lowercased()] = fullPath
                        }
                    }
                    bundles[drvName] = fullPath
                    bundles[drvName.lowercased()] = fullPath
                }
                let appDisplay = String(entry.dropLast(4)).lowercased()
                bundles[appDisplay] = fullPath
            }
        }
        return bundles
    }
}

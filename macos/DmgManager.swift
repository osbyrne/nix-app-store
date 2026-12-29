import AppKit
import CryptoKit
import Darwin
import Foundation
import UniformTypeIdentifiers

enum DmgDefaultHandler {
    static let diskImageMounterURL = URL(fileURLWithPath: "/System/Library/CoreServices/DiskImageMounter.app")
    static let udifType = UTType("com.apple.disk-image-udif") ?? UTType(filenameExtension: "dmg") ?? .data
    static let dmgExtensionType = UTType(filenameExtension: "dmg") ?? udifType

    static var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    static var isDefaultForDmg: Bool {
        guard isBundledApp else { return false }
        let selfID = Bundle.main.bundleIdentifier?.lowercased()
        let selfPath = Bundle.main.bundleURL.resolvingSymlinksInPath().path

        for type in [udifType, dmgExtensionType] {
            if let handlerURL = NSWorkspace.shared.urlForApplication(toOpen: type) {
                let handlerPath = handlerURL.resolvingSymlinksInPath().path
                if handlerPath == selfPath {
                    return true
                }
                if let selfID,
                   let handlerID = Bundle(url: handlerURL)?.bundleIdentifier?.lowercased(),
                   handlerID == selfID {
                    return true
                }
            }
        }
        return false
    }

    static var currentHandlerName: String {
        if let handlerURL = NSWorkspace.shared.urlForApplication(toOpen: udifType)
            ?? NSWorkspace.shared.urlForApplication(toOpen: dmgExtensionType) {
            return handlerURL.deletingPathExtension().lastPathComponent
        }
        return "DiskImageMounter"
    }

    static func setSelfAsDefault() async throws {
        guard isBundledApp else {
            throw CoreError(message: "Default .dmg handling requires running Nix App Store as a .app bundle.")
        }
        let target = Bundle.main.bundleURL
        let types = uniqueTypes([udifType, dmgExtensionType])
        var lastError: Error?
        var succeeded = false
        for type in types {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: target, toOpen: type)
                succeeded = true
            } catch {
                lastError = error
            }
        }
        if !succeeded, let lastError {
            throw lastError
        }
    }

    static func restoreDiskImageMounter() async throws {
        guard FileManager.default.fileExists(atPath: diskImageMounterURL.path) else {
            throw CoreError(message: "Could not locate macOS DiskImageMounter.app.")
        }
        let types = uniqueTypes([udifType, dmgExtensionType])
        var lastError: Error?
        var succeeded = false
        for type in types {
            do {
                try await NSWorkspace.shared.setDefaultApplication(at: diskImageMounterURL, toOpen: type)
                succeeded = true
            } catch {
                lastError = error
            }
        }
        if !succeeded, let lastError {
            throw lastError
        }
    }

    static func openWithDiskImageMounter(_ dmgURL: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([dmgURL], withApplicationAt: diskImageMounterURL, configuration: config) { _, _ in }
    }

    private static func uniqueTypes(_ types: [UTType]) -> [UTType] {
        var seen = Set<String>()
        var result: [UTType] = []
        for t in types where seen.insert(t.identifier).inserted {
            result.append(t)
        }
        return result
    }
}

enum DmgInstallStrategy: String, CaseIterable, Identifiable {
    case githubRelease
    case nixpkgs
    case directUrl
    case localDmg

    var id: String { rawValue }
}

struct DmgInspectionResult: Identifiable {
    let id = UUID()
    let dmgURL: URL
    let fileName: String
    let sha256: String
    let hasAppBundle: Bool
    let appName: String
    let bundleIdentifier: String?
    let version: String?
    let appIcon: NSImage?
    let whereFromURLs: [String]
    let directDownloadURL: String?
    let githubRepo: String?
    let matchedNixpkgsApp: CatalogApp?

    var availableStrategies: [DmgInstallStrategy] {
        var out: [DmgInstallStrategy] = []
        if let repo = githubRepo, !repo.isEmpty {
            out.append(.githubRelease)
        }
        if matchedNixpkgsApp != nil {
            out.append(.nixpkgs)
        }
        if hasAppBundle {
            if let url = directDownloadURL, !url.isEmpty {
                out.append(.directUrl)
            } else {
                out.append(.localDmg)
            }
        }
        return out
    }

    var recommendedStrategy: DmgInstallStrategy? {
        if matchedNixpkgsApp != nil { return .nixpkgs }
        if let repo = githubRepo, !repo.isEmpty { return .githubRelease }
        if hasAppBundle {
            if let url = directDownloadURL, !url.isEmpty { return .directUrl }
            return .localDmg
        }
        return nil
    }

    func buildInstallRequest(strategy: DmgInstallStrategy) -> InstallRequest? {
        switch strategy {
        case .nixpkgs:
            guard let app = matchedNixpkgsApp else { return nil }
            return InstallRequest(
                displayName: app.name,
                kind: .nixpkgs,
                targetSummary: "nixpkgs#\(app.attr)",
                isThirdParty: false,
                nixpkgsAttr: app.attr,
                sourceDmgPath: dmgURL.path,
                description: app.summary
            )
        case .githubRelease:
            guard let repo = githubRepo, !repo.isEmpty else { return nil }
            return InstallRequest(
                displayName: appName,
                kind: .githubRelease,
                targetSummary: "github:\(repo) (Release)",
                isThirdParty: true,
                githubRepo: repo,
                sourceDmgPath: dmgURL.path,
                description: "Installed from GitHub Release (\(repo))"
            )
        case .directUrl:
            guard let url = directDownloadURL, !url.isEmpty else { return nil }
            return InstallRequest(
                displayName: appName,
                kind: .directDmg,
                targetSummary: url,
                isThirdParty: true,
                assetName: fileName,
                assetUrl: url,
                assetSha256: sha256,
                releaseVersion: version,
                sourceDmgPath: dmgURL.path,
                description: "Installed from downloaded .dmg (\(fileName))"
            )
        case .localDmg:
            return InstallRequest(
                displayName: appName,
                kind: .directDmg,
                targetSummary: "Local DMG: \(fileName)",
                isThirdParty: true,
                assetName: fileName,
                assetSha256: sha256,
                releaseVersion: version,
                localDmgPath: dmgURL.path,
                sourceDmgPath: dmgURL.path,
                description: "Installed from local .dmg (\(fileName))"
            )
        }
    }
}

enum DmgInspector {
    static func inspect(dmgURL: URL, curatedApps: [CatalogApp]) async throws -> DmgInspectionResult {
        try await Task.detached(priority: .userInitiated) {
            guard FileManager.default.fileExists(atPath: dmgURL.path) else {
                throw CoreError(message: "DMG file does not exist: \(dmgURL.path)")
            }

            let fileName = dmgURL.lastPathComponent
            let whereFroms = readWhereFromURLs(at: dmgURL)
            let sha256 = try computeSHA256(for: dmgURL)
            let githubRepo = extractGithubRepo(from: whereFroms)
            let directURL = extractDirectDownloadURL(from: whereFroms)

            let bundleInfo = inspectAppInsideDmg(at: dmgURL)
            let fallbackName = dmgURL.deletingPathExtension().lastPathComponent
            let resolvedName = bundleInfo?.displayName ?? fallbackName
            let matchedNixpkgs = matchCuratedApp(
                appName: resolvedName,
                bundleName: bundleInfo?.bundleFilename,
                bundleID: bundleInfo?.bundleIdentifier,
                curatedApps: curatedApps
            )

            return DmgInspectionResult(
                dmgURL: dmgURL,
                fileName: fileName,
                sha256: sha256,
                hasAppBundle: bundleInfo != nil,
                appName: resolvedName,
                bundleIdentifier: bundleInfo?.bundleIdentifier,
                version: bundleInfo?.version,
                appIcon: bundleInfo?.icon,
                whereFromURLs: whereFroms,
                directDownloadURL: directURL,
                githubRepo: githubRepo,
                matchedNixpkgsApp: matchedNixpkgs
            )
        }.value
    }

    private struct MountedAppBundleInfo {
        let displayName: String
        let bundleFilename: String
        let bundleIdentifier: String?
        let version: String?
        let icon: NSImage?
    }

    private static func readWhereFromURLs(at url: URL) -> [String] {
        let attrName = "com.apple.metadata:kMDItemWhereFroms"
        let size = getxattr(url.path, attrName, nil, 0, 0, 0)
        guard size > 0 else { return [] }
        var data = Data(count: size)
        let readCount = data.withUnsafeMutableBytes { buf -> ssize_t in
            guard let ptr = buf.baseAddress else { return -1 }
            return getxattr(url.path, attrName, ptr, size, 0, 0)
        }
        guard readCount > 0 else { return [] }
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let urls = plist as? [String] else {
            return []
        }
        return urls
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func computeSHA256(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func extractGithubRepo(from urls: [String]) -> String? {
        for raw in urls {
            guard let url = URL(string: raw),
                  let host = url.host?.lowercased(),
                  host == "github.com" || host == "www.github.com" else {
                continue
            }
            let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            if parts.count >= 2 {
                let owner = parts[0]
                let repo = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
                if !owner.isEmpty && !repo.isEmpty {
                    return "\(owner)/\(repo)"
                }
            }
        }
        return nil
    }

    private static func extractDirectDownloadURL(from urls: [String]) -> String? {
        // First URL in kMDItemWhereFroms is typically the actual downloaded asset URL
        for raw in urls {
            let lower = raw.lowercased()
            if (lower.hasPrefix("https://") || lower.hasPrefix("http://")),
               !lower.contains("objects.githubusercontent.com") {
                return raw
            }
        }
        return nil
    }

    private static func inspectAppInsideDmg(at dmgURL: URL) -> MountedAppBundleInfo? {
        let mountDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("nix-app-store-dmg-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        defer {
            let detach = Process()
            detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            detach.arguments = ["detach", mountDir.path, "-force", "-quiet"]
            try? detach.run()
            detach.waitUntilExit()
            try? FileManager.default.removeItem(at: mountDir)
        }

        let attach = Process()
        attach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        attach.arguments = [
            "attach",
            dmgURL.path,
            "-nobrowse",
            "-readonly",
            "-noverify",
            "-noautoopen",
            "-mountpoint",
            mountDir.path
        ]
        attach.standardOutput = Pipe()
        attach.standardError = Pipe()
        // Provide "Y\n" in case a DMG has an interactive license agreement prompt
        let inPipe = Pipe()
        attach.standardInput = inPipe
        do {
            try attach.run()
            inPipe.fileHandleForWriting.write(Data("Y\n".utf8))
            try? inPipe.fileHandleForWriting.close()
            attach.waitUntilExit()
        } catch {
            return nil
        }
        guard attach.terminationStatus == 0 else { return nil }

        guard let appURL = findFirstAppBundle(in: mountDir) else { return nil }
        let bundle = Bundle(url: appURL)
        let info = bundle?.infoDictionary ?? [:]
        let stem = appURL.deletingPathExtension().lastPathComponent
        let displayName = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? stem
        let bundleID = info["CFBundleIdentifier"] as? String
        let version = (info["CFBundleShortVersionString"] as? String)
            ?? (info["CFBundleVersion"] as? String)

        // Materialize a copy of the icon into memory before unmounting the volume
        let rawIcon = NSWorkspace.shared.icon(forFile: appURL.path)
        let copiedIcon = materializeIcon(rawIcon)

        return MountedAppBundleInfo(
            displayName: displayName,
            bundleFilename: stem,
            bundleIdentifier: bundleID,
            version: version,
            icon: copiedIcon
        )
    }

    private static func findFirstAppBundle(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let top = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        // Check top-level first (standard macOS DMG layout)
        if let direct = top.first(where: { $0.pathExtension.lowercased() == "app" }) {
            return direct
        }
        // Check one level deeper
        for child in top {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: child.path, isDirectory: &isDir), isDir.boolValue {
                if let sub = try? fm.contentsOfDirectory(at: child, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]),
                   let nested = sub.first(where: { $0.pathExtension.lowercased() == "app" }) {
                    return nested
                }
            }
        }
        return nil
    }

    private static func materializeIcon(_ image: NSImage) -> NSImage {
        let size = NSSize(width: 128, height: 128)
        let copy = NSImage(size: size)
        copy.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: size))
        copy.unlockFocus()
        return copy
    }

    private static func matchCuratedApp(
        appName: String,
        bundleName: String?,
        bundleID: String?,
        curatedApps: [CatalogApp]
    ) -> CatalogApp? {
        let keys = [appName, bundleName ?? ""]
            .map { normalizeName($0) }
            .filter { !$0.isEmpty }
        guard !keys.isEmpty else { return nil }

        for app in curatedApps {
            let catName = normalizeName(app.name)
            let catAttr = normalizeName(
                app.attr
                    .replacingOccurrences(of: "-bin", with: "")
                    .replacingOccurrences(of: "-desktop", with: "")
                    .replacingOccurrences(of: "-macos", with: "")
            )
            if keys.contains(catName) || keys.contains(catAttr) {
                return app
            }
            if let bid = bundleID?.lowercased(), !catAttr.isEmpty, catAttr.count >= 4,
               bid.hasSuffix(".\(catAttr)") {
                return app
            }
        }
        return nil
    }

    private static func normalizeName(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: ".app", with: "")
            .filter { $0.isLetter || $0.isNumber }
    }
}

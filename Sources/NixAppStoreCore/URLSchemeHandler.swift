import Foundation

public enum URLSchemeError: LocalizedError, Equatable {
    case unsupportedScheme(String)
    case unsupportedAction(String)
    case missingTarget
    case invalidPackageAttr(String)
    case invalidFlakeURL(String)
    case invalidOutputAttr(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedScheme(let scheme):
            return "Unsupported URL scheme: \(scheme). Expected nix-app-store://."
        case .unsupportedAction(let action):
            return "Unsupported nix-app-store:// action: \(action)."
        case .missingTarget:
            return "Missing package (pkg) or flake URL in nix-app-store://install link."
        case .invalidPackageAttr(let attr):
            return "Invalid nixpkgs attribute: \(attr)."
        case .invalidFlakeURL(let url):
            return "Unsupported or unsafe flake URL: \(url). Allowed schemes: github:, gitlab:, sourcehut:, https://, git+https://."
        case .invalidOutputAttr(let attr):
            return "Invalid flake package output attribute: \(attr)."
        }
    }
}

public enum URLSchemeHandler {
    public static let scheme = "nix-app-store"

    /// Parses and strictly validates `nix-app-store://` deep links.
    ///
    /// Supported forms:
    /// - `nix-app-store://install?pkg=raycast&name=Raycast`
    /// - `nix-app-store://install/raycast`
    /// - `nix-app-store://install?flake=github:owner/repo#my-app&name=My%20App`
    /// - `nix-app-store://install?flake=github:owner/repo&pkg=my-app`
    /// - `nix-app-store://updates`
    /// - `nix-app-store://installed`
    /// - `nix-app-store://setup`
    /// - `nix-app-store://search?q=terminal`
    public static func parse(_ url: URL) throws -> StoreDeepLink {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw URLSchemeError.missingTarget
        }
        guard let urlScheme = components.scheme?.lowercased(), urlScheme == scheme else {
            throw URLSchemeError.unsupportedScheme(components.scheme ?? "")
        }

        let action = (components.host ?? "").lowercased()
        var queryItems = components.queryItems ?? []

        // Handle unencoded `#attr&name=...` in landing page URLs where RFC 3986 puts
        // `attr&name=...` into `components.fragment`.
        var effectiveFragment = components.fragment
        if let rawFragment = components.fragment, rawFragment.contains("&") {
            let parts = rawFragment.split(separator: "&", maxSplits: 1, omittingEmptySubsequences: false)
            effectiveFragment = String(parts[0])
            if parts.count == 2 {
                var extra = URLComponents()
                extra.percentEncodedQuery = String(parts[1]).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
                if let extraItems = extra.queryItems {
                    queryItems.append(contentsOf: extraItems)
                }
            }
        }

        func queryValue(_ key: String) -> String? {
            queryItems.first(where: { $0.name.lowercased() == key })?.value?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        switch action {
        case "updates":
            return .openUpdates
        case "installed":
            return .openInstalled
        case "setup", "settings":
            return .openSetup
        case "search":
            return .search(queryValue("q") ?? queryValue("query") ?? "")
        case "install", "":
            let rawFlake = queryValue("flake")
            let rawPkg = queryValue("pkg") ?? queryValue("package") ?? queryValue("attr")
            let rawName = queryValue("name")
            let rawDesc = queryValue("description") ?? queryValue("desc")
            let pathPkg = components.path
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if let flakeParam = rawFlake, !flakeParam.isEmpty {
                let (flakeBase, fragmentAttr) = splitFlakeReference(flakeParam, fallbackFragment: effectiveFragment)
                try validateFlakeURL(flakeBase)

                let resolvedOutAttr: String
                if let explicitPkg = rawPkg, !explicitPkg.isEmpty {
                    try validateOutputAttr(explicitPkg)
                    resolvedOutAttr = explicitPkg
                } else if let frag = fragmentAttr, !frag.isEmpty {
                    try validateOutputAttr(frag)
                    resolvedOutAttr = frag
                } else {
                    resolvedOutAttr = "default"
                }

                let inferredName = rawName?.isEmpty == false
                    ? rawName!
                    : inferDisplayName(fromFlake: flakeBase, outputAttr: resolvedOutAttr)

                return .install(
                    InstallRequest(
                        displayName: sanitizeDisplayName(inferredName),
                        kind: .flake,
                        flakeUrl: flakeBase,
                        outputAttr: resolvedOutAttr,
                        description: rawDesc,
                        sourceURLString: url.absoluteString
                    )
                )
            }

            let candidatePkg = (rawPkg?.isEmpty == false) ? rawPkg! : pathPkg
            guard !candidatePkg.isEmpty else {
                throw URLSchemeError.missingTarget
            }
            try validatePackageAttr(candidatePkg)

            let displayName = (rawName?.isEmpty == false)
                ? sanitizeDisplayName(rawName!)
                : prettifyPackageName(candidatePkg)

            return .install(
                InstallRequest(
                    displayName: displayName,
                    kind: .nixpkgs,
                    nixpkgsAttr: candidatePkg,
                    description: rawDesc,
                    sourceURLString: url.absoluteString
                )
            )

        default:
            throw URLSchemeError.unsupportedAction(action)
        }
    }

    /// Splits a flake reference like `github:owner/repo#my-app` into (`github:owner/repo`, `my-app`).
    /// Also handles when `#my-app` was parsed as the URL's own fragment by `URLComponents`.
    public static func splitFlakeReference(
        _ flakeRef: String,
        fallbackFragment: String? = nil
    ) -> (flakeUrl: String, outputAttr: String?) {
        if let hashIdx = flakeRef.firstIndex(of: "#") {
            let base = String(flakeRef[..<hashIdx])
            let attr = String(flakeRef[flakeRef.index(after: hashIdx)...])
            return (base, attr.isEmpty ? nil : attr)
        }
        if let frag = fallbackFragment, !frag.isEmpty {
            return (flakeRef, frag)
        }
        return (flakeRef, nil)
    }

    public static func validatePackageAttr(_ attr: String) throws {
        guard !attr.isEmpty, attr.count <= 128 else {
            throw URLSchemeError.invalidPackageAttr(attr)
        }
        guard !attr.contains(".."), !attr.hasPrefix("."), !attr.hasSuffix(".") else {
            throw URLSchemeError.invalidPackageAttr(attr)
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._+-")
        guard attr.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw URLSchemeError.invalidPackageAttr(attr)
        }
    }

    public static func validateOutputAttr(_ attr: String) throws {
        guard !attr.isEmpty, attr.count <= 128 else {
            throw URLSchemeError.invalidOutputAttr(attr)
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._+-")
        guard attr.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw URLSchemeError.invalidOutputAttr(attr)
        }
    }

    public static func validateFlakeURL(_ flakeUrl: String) throws {
        guard !flakeUrl.isEmpty, flakeUrl.count <= 300 else {
            throw URLSchemeError.invalidFlakeURL(flakeUrl)
        }

        let lowered = flakeUrl.lowercased()
        let allowedPrefixes = [
            "github:",
            "gitlab:",
            "sourcehut:",
            "https://",
            "git+https://"
        ]
        guard allowedPrefixes.contains(where: { lowered.hasPrefix($0) }) else {
            throw URLSchemeError.invalidFlakeURL(flakeUrl)
        }

        // Reject shell/Nix injection characters and whitespace
        let forbidden = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "\"'`$;|&<>\\{}()[]!"))
        guard flakeUrl.unicodeScalars.allSatisfy({ !forbidden.contains($0) }) else {
            throw URLSchemeError.invalidFlakeURL(flakeUrl)
        }

        if lowered.hasPrefix("github:") || lowered.hasPrefix("gitlab:") {
            let body = String(flakeUrl.dropFirst(flakeUrl.firstIndex(of: ":")!.utf16Offset(in: flakeUrl) + 1))
            let segments = body.split(separator: "/")
            guard segments.count >= 2, !segments[0].isEmpty, !segments[1].isEmpty else {
                throw URLSchemeError.invalidFlakeURL(flakeUrl)
            }
        }
    }

    public static func buildNixpkgsInstallURL(pkg: String, name: String? = nil) -> String {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "install"
        var items = [URLQueryItem(name: "pkg", value: pkg)]
        if let name, !name.isEmpty {
            items.append(URLQueryItem(name: "name", value: name))
        }
        components.queryItems = items
        return components.string ?? "nix-app-store://install?pkg=\(pkg)"
    }

    public static func buildFlakeInstallURL(flake: String, pkg: String? = nil, name: String? = nil) -> String {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "install"
        var items = [URLQueryItem(name: "flake", value: flake)]
        if let pkg, !pkg.isEmpty, pkg != "default" {
            items.append(URLQueryItem(name: "pkg", value: pkg))
        }
        if let name, !name.isEmpty {
            items.append(URLQueryItem(name: "name", value: name))
        }
        components.queryItems = items
        return components.string ?? "nix-app-store://install?flake=\(flake)"
    }

    public static func buildLandingPageHTMLSnippet(installURL: String, appName: String) -> String {
        let safeName = appName
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return """
        <a href="\(installURL)" style="display:inline-flex;align-items:center;gap:8px;padding:10px 18px;border-radius:10px;background:#5277C3;color:#fff;font-family:-apple-system,BlinkMacSystemFont,sans-serif;font-weight:600;text-decoration:none;">
          Download \(safeName) with Nix App Store
        </a>
        """
    }

    private static func sanitizeDisplayName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(80))
    }

    private static func prettifyPackageName(_ attr: String) -> String {
        let leaf = attr.components(separatedBy: ".").last ?? attr
        let cleaned = leaf
            .replacingOccurrences(of: "-bin", with: "")
            .replacingOccurrences(of: "-desktop", with: "")
            .replacingOccurrences(of: "-macos", with: "")
        return cleaned
            .split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    private static func inferDisplayName(fromFlake flakeUrl: String, outputAttr: String) -> String {
        if outputAttr != "default" {
            return prettifyPackageName(outputAttr)
        }
        let cleaned = flakeUrl
            .replacingOccurrences(of: "github:", with: "")
            .replacingOccurrences(of: "gitlab:", with: "")
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "git+https://", with: "")
        let parts = cleaned.split(separator: "/")
        if parts.count >= 2 {
            return prettifyPackageName(String(parts[1]))
        }
        return prettifyPackageName(cleaned)
    }
}

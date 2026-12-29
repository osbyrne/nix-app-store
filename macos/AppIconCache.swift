import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppIconStore {
    static let shared = AppIconStore()

    private let memoryCache = NSCache<NSString, NSImage>()
    private let bundleIconCache = NSCache<NSString, NSImage>()
    private var failedKeys = Set<String>()
    private var inFlight: [String: Task<NSImage?, Never>] = [:]
    private let cacheDirectory: URL
    private let session: URLSession
    private let missTTL: TimeInterval = 60 * 60 * 24

    private init() {
        memoryCache.countLimit = 256
        bundleIconCache.countLimit = 256
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        cacheDirectory = base
            .appendingPathComponent("NixAppStore", isDirectory: true)
            .appendingPathComponent("icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.httpMaximumConnectionsPerHost = 8
        session = URLSession(configuration: config)
    }

    func bundleIcon(forPath path: String) -> NSImage {
        #if WEBSITE_CAPTURE
        if let icon = NSImage(contentsOfFile: path) { return icon }
        #endif
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let key = resolved as NSString
        if let hit = bundleIconCache.object(forKey: key) {
            return hit
        }
        let icon = NSWorkspace.shared.icon(forFile: resolved)
        bundleIconCache.setObject(icon, forKey: key)
        return icon
    }

    func cachedImage(for key: String) -> NSImage? {
        if let hit = memoryCache.object(forKey: key as NSString) {
            return hit
        }
        let fileURL = diskURL(for: key, ext: "png")
        if let data = try? Data(contentsOf: fileURL), let image = NSImage(data: data) {
            memoryCache.setObject(image, forKey: key as NSString)
            return image
        }
        return nil
    }

    func loadImage(for key: String, urls: [String]) async -> NSImage? {
        if let cached = cachedImage(for: key) {
            return cached
        }
        guard !urls.isEmpty else { return nil }
        if failedKeys.contains(key) || hasFreshMissMarker(for: key) {
            failedKeys.insert(key)
            return nil
        }
        if let existing = inFlight[key] {
            return await existing.value
        }

        let pngURL = diskURL(for: key, ext: "png")
        let missURL = diskURL(for: key, ext: "miss")
        let urlSession = session

        let task = Task<NSImage?, Never> {
            let fetchedData: Data? = await Task.detached(priority: .utility) {
                for raw in urls {
                    guard let url = URL(string: raw) else { continue }
                    var request = URLRequest(url: url)
                    request.setValue("NixAppStore/0.9", forHTTPHeaderField: "User-Agent")
                    do {
                        let (data, response) = try await urlSession.data(for: request)
                        guard let http = response as? HTTPURLResponse,
                              http.statusCode == 200,
                              !data.isEmpty,
                              NSImage(data: data) != nil else {
                            continue
                        }
                        try? data.write(to: pngURL, options: .atomic)
                        try? FileManager.default.removeItem(at: missURL)
                        return data
                    } catch {
                        continue
                    }
                }
                try? Data().write(to: missURL, options: .atomic)
                return nil
            }.value

            guard let data = fetchedData, let image = NSImage(data: data) else {
                return nil
            }
            return image
        }

        inFlight[key] = task
        let image = await task.value
        inFlight[key] = nil

        if let image {
            memoryCache.setObject(image, forKey: key as NSString)
        } else {
            failedKeys.insert(key)
        }
        return image
    }

    private func diskURL(for key: String, ext: String) -> URL {
        let safe = key.map { ch -> Character in
            (ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_")) ? ch : "_"
        }
        let stem = safe.isEmpty ? "icon" : String(safe)
        return cacheDirectory.appendingPathComponent("\(stem).\(ext)")
    }

    private func hasFreshMissMarker(for key: String) -> Bool {
        let missURL = diskURL(for: key, ext: "miss")
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: missURL.path),
              let modified = attrs[.modificationDate] as? Date else {
            return false
        }
        return Date().timeIntervalSince(modified) < missTTL
    }
}

struct AppIconView: View {
    let cacheKey: String
    let bundlePath: String?
    let iconUrls: [String]
    let fallbackSymbol: String
    let size: CGFloat

    @State private var remoteImage: NSImage?

    var body: some View {
        Group {
            if let path = bundlePath {
                Image(nsImage: AppIconStore.shared.bundleIcon(forPath: path))
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else if let image = remoteImage ?? AppIconStore.shared.cachedImage(for: cacheKey) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: fallbackSymbol)
                        .font(.system(size: size * 0.48))
                        .foregroundColor(.accentColor)
                }
            }
        }
        .frame(width: size, height: size)
        .task(id: "\(cacheKey)|\(bundlePath ?? "")|\(iconUrls.first ?? "")") {
            guard bundlePath == nil else {
                remoteImage = nil
                return
            }
            if let cached = AppIconStore.shared.cachedImage(for: cacheKey) {
                remoteImage = cached
                return
            }
            remoteImage = nil
            if let loaded = await AppIconStore.shared.loadImage(for: cacheKey, urls: iconUrls) {
                withAnimation(.easeIn(duration: 0.14)) {
                    remoteImage = loaded
                }
            }
        }
    }
}

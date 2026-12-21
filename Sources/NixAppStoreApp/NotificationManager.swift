import Foundation
import NixAppStoreCore
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let updateCategoryID = "NIX_APP_STORE_UPDATES_AVAILABLE"
    static let updateAllActionID = "UPDATE_ALL_ACTION"

    var onUpdateAllRequested: (() -> Void)?
    var onOpenRequested: (() -> Void)?

    /// UserNotifications crashes if accessed when running an unbundled binary (e.g. `swift run`).
    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    func configure() {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let updateAction = UNNotificationAction(
            identifier: Self.updateAllActionID,
            title: "Update All",
            options: [.foreground]
        )

        let category = UNNotificationCategory(
            identifier: Self.updateCategoryID,
            actions: [updateAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([category])
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        guard isBundledApp else { return false }
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func notifyUpdatesAvailable(_ result: CheckResult) async {
        guard isBundledApp else { return }
        _ = await requestAuthorizationIfNeeded()

        let updates = result.updatesAvailable
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = Self.updateCategoryID
        content.sound = .default

        if !updates.isEmpty {
            let count = updates.count
            content.title = count == 1 ? "1 Nix App Store update available" : "\(count) Nix App Store updates available"
            let preview = updates.prefix(4).map { "\($0.pname) (\($0.currentVersion) -> \($0.availableVersion))" }
            var body = preview.joined(separator: ", ")
            if count > 4 {
                body += ", and \(count - 4) more"
            }
            content.body = body
        } else if result.flakeLockChanged {
            content.title = "Nix App Store update available"
            content.body = "Flake inputs have newer revisions available."
        } else {
            return
        }

        let request = UNNotificationRequest(
            identifier: "dev.osbyrne.nix-app-store.updates-available",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    func notifyOperationFinished(title: String, message: String) async {
        guard isBundledApp else { return }
        _ = await requestAuthorizationIfNeeded()

        let content = UNMutableNotificationContent()
        content.sound = .default
        content.title = title
        content.body = message

        let request = UNNotificationRequest(
            identifier: "dev.osbyrne.nix-app-store.op-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run {
            if response.actionIdentifier == Self.updateAllActionID {
                self.onUpdateAllRequested?()
            } else {
                self.onOpenRequested?()
            }
        }
    }
}

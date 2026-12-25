import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let updateCategoryID = "NIX_APP_STORE_UPDATES_AVAILABLE"
    static let updateAllActionID = "UPDATE_ALL_ACTION"

    var onUpdateAllRequested: (() -> Void)?
    var onOpenRequested: (() -> Void)?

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
        [.banner, .sound]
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

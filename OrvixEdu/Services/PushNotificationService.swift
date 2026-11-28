import Foundation
import Combine
import UserNotifications
import UIKit

@MainActor
final class PushNotificationService: ObservableObject {
    static let shared = PushNotificationService()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var deviceTokenHex: String = ""

    private let tokenKey = "orvix_apns_device_token"
    private let anonKeyStorage = "fcm_anon_key"

    private init() {
        deviceTokenHex = KeychainService.shared.read(forKey: tokenKey) ?? ""
    }

    func refreshPermissionStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestPermissionAndRegister() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            await refreshPermissionStatus()
            if granted {
                UIApplication.shared.registerForRemoteNotifications()
            }
        } catch {
            // Ignored: user may deny permission
        }
    }

    func didRegisterDeviceToken(_ deviceToken: Data, scopeKey: String, email: String?, newFilesEnabled: Bool) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        deviceTokenHex = hex
        KeychainService.shared.save(hex, forKey: tokenKey)
        Task {
            await syncTokenToWorker(scopeKey: scopeKey, email: email, newFilesEnabled: newFilesEnabled)
        }
    }

    func pushIdentityKey(email: String?) -> String {
        if let email, !email.isEmpty {
            return email.replacingOccurrences(of: ".", with: "_")
        }
        if let existing = UserDefaults.standard.string(forKey: anonKeyStorage), !existing.isEmpty {
            return existing
        }
        let created = "device_\(UUID().uuidString.prefix(10))"
        UserDefaults.standard.set(created, forKey: anonKeyStorage)
        return created
    }

    func syncTokenToWorker(scopeKey: String, email: String?, newFilesEnabled: Bool, oldScopeKey: String? = nil) async {
        let token = deviceTokenHex
        guard !token.isEmpty else { return }
        let safeKey = pushIdentityKey(email: email)
        try? await WorkerAPIService.shared.registerPushToken(
            scopeKey: scopeKey,
            oldScopeKey: oldScopeKey,
            safeKey: safeKey,
            token: token,
            newFilesEnabled: newFilesEnabled
        )
    }

    func setNewFilesPreference(scopeKey: String, email: String?, enabled: Bool) async {
        let safeKey = pushIdentityKey(email: email)
        try? await WorkerAPIService.shared.updateNewFilesAlertToggle(
            scopeKey: scopeKey,
            safeKey: safeKey,
            enabled: enabled
        )
    }
}

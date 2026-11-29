import Foundation
import SwiftUI
import Combine

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    // MARK: - Published State
    @Published var showSplash: Bool = true
    @Published var user: OrvixUser?
    @Published var scope: AcademicScope = .defaultScope
    @Published var config: ScopeConfig = ScopeConfig()

    @Published var language: AppLanguage = .arabic
    @Published var isDarkMode: Bool = true
    @Published var accentHex: String = "#3b82f6"
    @Published var biometricLockEnabled: Bool = false
    @Published var isAppLocked: Bool = false
    @Published var offlineSettings: OfflineSettings = OfflineSettings()
    @Published var newFilesAlertsEnabled: Bool = true

    @Published var isSyncing: Bool = false
    @Published var forceUpdateInfo: AppVersionResponse?
    @Published var favorites: [FavoriteFile] = []
    @Published var showAuthSheet: Bool = false
    @Published var showScopeSelector: Bool = false

    private var syncTimer: Timer?
    private var lastConfigHash: Int?
    private var syncGeneration: Int = 0
    private let defaults = UserDefaults.standard

    private let authStorageKey = "orvix_user_auth_v1"
    private let passwordKeychainKey = "orvix_user_password_v1"
    private let scopeStorageKey = "uniBot_scope_v1"
    private let langStorageKey = "orvix_lang_v1"
    private let accentStorageKey = "orvix_personal_accent_v1"
    private let settingsStorageKey = "orvix_user_settings_v1"
    private let biometricStorageKey = "orvix_biometric_lock_v1"

    private init() {
        loadPersistedState()
    }

    // MARK: - Computed Permissions
    var isAuthenticated: Bool {
        guard let u = user else { return false }
        return u.verified && !u.email.isEmpty
    }

    var currentEmail: String {
        user?.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    }

    var currentPassword: String {
        KeychainService.shared.read(forKey: passwordKeychainKey) ?? ""
    }

    var isOwnerUser: Bool {
        !currentEmail.isEmpty && AppConfig.ownerEmails.contains(currentEmail)
    }

    var isScopeAdminUser: Bool {
        if isOwnerUser { return true }
        guard !currentEmail.isEmpty else { return false }
        return config.admins.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == currentEmail }
    }

    /// `nil` means unrestricted (Owner or Whole-Scope Admin). Empty/populated array means Subject Admin.
    var allowedAdminSubjects: [String]? {
        if isOwnerUser || isScopeAdminUser { return nil }
        guard !currentEmail.isEmpty else { return [] }
        var subjects = Set(config.subjectAdmins[currentEmail] ?? [])
        for entry in config.subjectAdminEntries where entry.email == currentEmail {
            if let sub = entry.subject, !sub.isEmpty { subjects.insert(sub) }
        }
        return Array(subjects).sorted()
    }

    var hasAdminAccess: Bool {
        guard !currentEmail.isEmpty else { return false }
        if isOwnerUser || isScopeAdminUser { return true }
        if user?.isTeacher == true { return true }
        return !(allowedAdminSubjects ?? []).isEmpty
    }

    var canManageWholeScope: Bool {
        isOwnerUser || isScopeAdminUser
    }

    func scopedKey(_ base: String) -> String {
        "\(base)__\(scope.scopeKey)"
    }

    func t(_ key: String) -> String {
        L10n.t(key, lang: language)
    }

    // MARK: - Lifecycle & Boot
    func bootstrap() async {
        Task { await checkAppVersion() }
        if isAuthenticated {
            if biometricLockEnabled && BiometricService.shared.isAvailable {
                isAppLocked = true
            }
            loadCachedConfigForCurrentScope()
            await refreshUserFromCloud()
            await fetchConfigNow(force: true)
            startPeriodicSync()
            await PushNotificationService.shared.requestPermissionAndRegister()
        } else {
            showAuthSheet = true
        }
        try? await Task.sleep(nanoseconds: 900_000_000)
        withAnimation(.easeOut(duration: 0.35)) {
            showSplash = false
        }
        if isAppLocked {
            await unlockWithBiometrics()
        }
    }

    func unlockWithBiometrics() async {
        let ok = await BiometricService.shared.authenticate(reason: t("unlock_title"))
        if ok {
            HapticService.notify(.success)
            withAnimation { isAppLocked = false }
        }
    }

    func checkAppVersion() async {
        guard NetworkMonitor.shared.isConnected else { return }
        if let info = try? await WorkerAPIService.shared.checkAppVersion(),
           let remote = info.versionCode, remote > AppConfig.versionCode {
            forceUpdateInfo = info
        }
    }

    // MARK: - Session Persistence
    private func loadPersistedState() {
        if let langRaw = defaults.string(forKey: langStorageKey), let lang = AppLanguage(rawValue: langRaw) {
            language = lang
        }
        if let accent = defaults.string(forKey: accentStorageKey), !accent.isEmpty {
            accentHex = accent
        }
        biometricLockEnabled = defaults.bool(forKey: biometricStorageKey)

        if let scopeData = defaults.data(forKey: scopeStorageKey),
           let decodedScope = try? JSONDecoder().decode(AcademicScope.self, from: scopeData) {
            scope = decodedScope
        }
        if let userData = defaults.data(forKey: authStorageKey),
           let decodedUser = try? JSONDecoder().decode(OrvixUser.self, from: userData) {
            user = decodedUser
        }
        if let setData = defaults.data(forKey: settingsStorageKey),
           let decodedSet = try? JSONDecoder().decode(OfflineSettings.self, from: setData) {
            offlineSettings = decodedSet
        }
        loadDarkModeForScope()
        loadFavoritesForScope()
        loadNewFilesToggleForScope()
    }

    func saveAuthenticatedUser(_ newUser: OrvixUser, password: String?) {
        user = newUser
        if let data = try? JSONEncoder().encode(newUser) {
            defaults.set(data, forKey: authStorageKey)
        }
        if let password, !password.isEmpty {
            KeychainService.shared.save(password, forKey: passwordKeychainKey)
        }
        if let s = newUser.scope {
            applyScope(s, migratePush: false)
        }
        showAuthSheet = false
        loadCachedConfigForCurrentScope()
        startPeriodicSync()
        Task {
            await fetchConfigNow(force: true)
            await PushNotificationService.shared.requestPermissionAndRegister()
        }
    }

    func signOut() {
        stopPeriodicSync()
        defaults.removeObject(forKey: authStorageKey)
        KeychainService.shared.delete(forKey: passwordKeychainKey)
        user = nil
        config = ScopeConfig()
        showAuthSheet = true
        HapticService.notify(.warning)
    }

    func applyScope(_ newScope: AcademicScope, migratePush: Bool = true) {
        let oldKey = scope.scopeKey
        let normalized = AcademicScope(
            department: newScope.department,
            program: newScope.program,
            year: AcademicScope.isPreparatory(newScope.department) ? "prep" : newScope.year,
            term: newScope.term
        )
        scope = normalized
        if let data = try? JSONEncoder().encode(normalized) {
            defaults.set(data, forKey: scopeStorageKey)
        }
        if var u = user {
            u.scope = normalized
            u.scopeKey = normalized.scopeKey
            user = u
            if let data = try? JSONEncoder().encode(u) {
                defaults.set(data, forKey: authStorageKey)
            }
        }
        lastConfigHash = nil
        syncGeneration += 1
        config = ScopeConfig(botName: normalized.displayBotName)
        loadDarkModeForScope()
        loadFavoritesForScope()
        loadNewFilesToggleForScope()
        loadCachedConfigForCurrentScope()
        Task {
            await fetchConfigNow(force: true)
            if migratePush && oldKey != normalized.scopeKey {
                await PushNotificationService.shared.syncTokenToWorker(
                    scopeKey: normalized.scopeKey,
                    email: user?.email,
                    newFilesEnabled: newFilesAlertsEnabled,
                    oldScopeKey: oldKey
                )
            }
        }
    }

    // MARK: - Settings & Theme
    func setLanguage(_ newLang: AppLanguage) {
        language = newLang
        defaults.set(newLang.rawValue, forKey: langStorageKey)
        HapticService.selection()
    }

    func setDarkMode(_ dark: Bool) {
        isDarkMode = dark
        defaults.set(dark, forKey: scopedKey("uniBot_darkMode"))
        HapticService.selection()
    }

    func setAccentHex(_ hex: String) {
        accentHex = hex
        defaults.set(hex, forKey: accentStorageKey)
        HapticService.selection()
    }

    func saveOfflineSettings(_ settings: OfflineSettings) {
        offlineSettings = settings
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: settingsStorageKey)
        }
    }

    func setBiometricLock(_ enabled: Bool) {
        biometricLockEnabled = enabled
        defaults.set(enabled, forKey: biometricStorageKey)
    }

    func toggleNewFilesAlerts(_ enabled: Bool) {
        newFilesAlertsEnabled = enabled
        defaults.set(enabled, forKey: scopedKey("uniBot_newFilesToggle"))
        Task {
            await PushNotificationService.shared.setNewFilesPreference(
                scopeKey: scope.scopeKey,
                email: user?.email,
                enabled: enabled
            )
        }
    }

    private func loadDarkModeForScope() {
        let key = scopedKey("uniBot_darkMode")
        if defaults.object(forKey: key) == nil {
            isDarkMode = true
        } else {
            isDarkMode = defaults.bool(forKey: key)
        }
    }

    private func loadNewFilesToggleForScope() {
        let key = scopedKey("uniBot_newFilesToggle")
        if defaults.object(forKey: key) == nil {
            newFilesAlertsEnabled = true
        } else {
            newFilesAlertsEnabled = defaults.bool(forKey: key)
        }
    }

    // MARK: - Favorites
    private func loadFavoritesForScope() {
        let key = scopedKey("fav_files")
        guard let data = defaults.data(forKey: key),
              let list = try? JSONDecoder().decode([FavoriteFile].self, from: data) else {
            favorites = []
            return
        }
        favorites = list
    }

    func isFavorite(id: String) -> Bool {
        favorites.contains { $0.id == id }
    }

    func toggleFavorite(item: CourseItem) {
        guard let link = item.link, link != "#" else { return }
        if let idx = favorites.firstIndex(where: { $0.id == item.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(FavoriteFile(id: item.id, name: item.name, link: link), at: 0)
        }
        if let data = try? JSONEncoder().encode(favorites) {
            defaults.set(data, forKey: scopedKey("fav_files"))
        }
        HapticService.impact(.light)
    }

    func removeFavorite(id: String) {
        favorites.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(favorites) {
            defaults.set(data, forKey: scopedKey("fav_files"))
        }
    }

    // MARK: - Cloud Sync & Cache
    private func cachedConfigFileURL() -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("uniBot_db_\(scope.scopeKey).json")
    }

    func loadCachedConfigForCurrentScope() {
        if let data = try? Data(contentsOf: cachedConfigFileURL()),
           let decoded = try? JSONDecoder().decode(ScopeConfig.self, from: data) {
            config = decoded
        }
    }

    func saveCachedConfig(_ cfg: ScopeConfig) {
        if let data = try? JSONEncoder().encode(cfg) {
            try? data.write(to: cachedConfigFileURL(), options: .atomic)
        }
    }

    func startPeriodicSync() {
        stopPeriodicSync()
        syncTimer = Timer.scheduledTimer(withTimeInterval: AppConfig.syncIntervalSeconds, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.fetchConfigNow()
            }
        }
    }

    func stopPeriodicSync() {
        syncTimer?.invalidate()
        syncTimer = nil
    }

    func fetchConfigNow(force: Bool = false) async {
        guard NetworkMonitor.shared.isConnected else { return }
        if !force && isSyncing { return }
        let targetScopeKey = scope.scopeKey
        let targetGen = syncGeneration
        isSyncing = true
        defer {
            if syncGeneration == targetGen {
                isSyncing = false
            }
        }

        do {
            let (fetched, hash) = try await FirebaseRTDBService.shared.fetchScopeConfig(scopeKey: targetScopeKey)
            guard scope.scopeKey == targetScopeKey, syncGeneration == targetGen else { return }
            if force || hash != lastConfigHash {
                lastConfigHash = hash
                config = fetched
                saveCachedConfig(fetched)
                Task {
                    await OfflineStorageManager.shared.runBackgroundSync(database: fetched.database, settings: offlineSettings)
                }
            }
        } catch {
            // Keep cached data if network request fails
        }
    }

    func saveConfigToCloud(_ updated: ScopeConfig) async throws {
        let dict = FirebaseRTDBService.shared.serializeScopeConfig(updated)
        try await WorkerAPIService.shared.saveAdminConfig(
            scopeKey: scope.scopeKey,
            adminEmail: currentEmail,
            adminPassword: currentPassword,
            configDict: dict
        )
        config = updated
        saveCachedConfig(updated)
        lastConfigHash = nil
    }

    func refreshUserFromCloud() async {
        guard let cur = user else { return }
        guard let cloud = try? await FirebaseRTDBService.shared.fetchUserCloudProfile(safeUsername: cur.safeUsernameKey) else { return }
        var updated = cur
        var changed = false
        if let role = cloud["role"] as? String, role != cur.role {
            updated.role = role
            changed = true
        }
        if let photo = cloud["photo"] as? String, !photo.isEmpty, photo != cur.photo {
            updated.photo = photo
            changed = true
        }
        if changed {
            user = updated
            if let data = try? JSONEncoder().encode(updated) {
                defaults.set(data, forKey: authStorageKey)
            }
        }
    }
}

import Foundation
import Combine
import CryptoKit

@MainActor
final class GradeTrackerViewModel: ObservableObject {
    @Published var studentCode: String = ""
    @Published var password: String = ""
    @Published var loggedStudentCode: String?
    @Published var scores: [String: Double] = [:]
    @Published var statusMessage: String = ""
    @Published var isLoading: Bool = false

    private let maxAttempts = 5
    private let lockDurationMs: Double = 5 * 60 * 1000

    func safeKey(_ value: String) -> String {
        var s = value.trimmingCharacters(in: .whitespacesAndNewlines)
        for ch in [".", "#", "$", "/", "[", "]"] {
            s = s.replacingOccurrences(of: ch, with: "_")
        }
        return s
    }

    func sha256Hex(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func loadSavedSession(appState: AppState) async {
        let savedCode = UserDefaults.standard.string(forKey: appState.scopedKey("gt_student_code"))
        if let savedCode, !savedCode.isEmpty {
            loggedStudentCode = savedCode
            studentCode = savedCode
            loadCachedScores(appState: appState)
            await refreshScores(scopeKey: appState.scope.scopeKey, appState: appState)
        }
    }

    func login(appState: AppState) async {
        let code = studentCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let pass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, !pass.isEmpty else {
            statusMessage = "Enter student code and password"
            return
        }
        isLoading = true
        defer { isLoading = false }

        let codeKey = safeKey(code)
        do {
            guard let authRec = try await FirebaseRTDBService.shared.fetchGradeAuth(scopeKey: appState.scope.scopeKey, studentCodeKey: codeKey),
                  let storedHash = authRec.passHash else {
                statusMessage = "Account not found"
                return
            }

            let nowMs = Date().timeIntervalSince1970 * 1000
            if let lockUntil = authRec.lockUntil, lockUntil > nowMs {
                let leftSec = Int(ceil((lockUntil - nowMs) / 1000))
                statusMessage = "Locked: try again in \(leftSec)s"
                return
            }

            let hash = sha256Hex(pass)
            if storedHash != hash {
                let attempts = (authRec.failedAttempts ?? 0) + 1
                let locked = attempts >= maxAttempts
                let newLock = locked ? (nowMs + lockDurationMs) : 0
                try? await FirebaseRTDBService.shared.patchGradeAuth(
                    scopeKey: appState.scope.scopeKey,
                    studentCodeKey: codeKey,
                    updates: ["failedAttempts": attempts, "lockUntil": newLock, "updatedAt": nowMs]
                )
                statusMessage = locked ? "Too many attempts. Locked for 5 minutes." : "Wrong password (\(attempts)/\(maxAttempts))"
                HapticService.notify(.error)
                return
            }

            if (authRec.failedAttempts ?? 0) > 0 || (authRec.lockUntil ?? 0) > 0 {
                try? await FirebaseRTDBService.shared.patchGradeAuth(
                    scopeKey: appState.scope.scopeKey,
                    studentCodeKey: codeKey,
                    updates: ["failedAttempts": 0, "lockUntil": 0, "updatedAt": nowMs]
                )
            }

            let fetchedScores = try await FirebaseRTDBService.shared.fetchStudentGrades(scopeKey: appState.scope.scopeKey, studentCodeKey: codeKey)
            scores = fetchedScores
            loggedStudentCode = code
            UserDefaults.standard.set(code, forKey: appState.scopedKey("gt_student_code"))
            saveCachedScores(fetchedScores, appState: appState)
            statusMessage = "Logged as \(code)"
            HapticService.notify(.success)
        } catch {
            statusMessage = "Login failed: \(error.localizedDescription)"
        }
    }

    func refreshScores(scopeKey: String, appState: AppState) async {
        guard let code = loggedStudentCode else { return }
        if let fetched = try? await FirebaseRTDBService.shared.fetchStudentGrades(scopeKey: scopeKey, studentCodeKey: safeKey(code)) {
            scores = fetched
            saveCachedScores(fetched, appState: appState)
        }
    }

    func logout(appState: AppState) {
        loggedStudentCode = nil
        scores = [:]
        password = ""
        statusMessage = "Not logged in"
        UserDefaults.standard.removeObject(forKey: appState.scopedKey("gt_student_code"))
        UserDefaults.standard.removeObject(forKey: appState.scopedKey("gt_server_scores"))
    }

    private func saveCachedScores(_ s: [String: Double], appState: AppState) {
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: appState.scopedKey("gt_server_scores"))
        }
    }

    private func loadCachedScores(appState: AppState) {
        if let data = UserDefaults.standard.data(forKey: appState.scopedKey("gt_server_scores")),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: data) {
            scores = decoded
        }
    }
}

import Foundation
import Combine

@MainActor
final class AttendanceViewModel: ObservableObject {
    @Published var mode: String = "lectures" // "lectures" or "sections"
    @Published var selectedSubject: String = ""
    @Published var selectedSection: String = "1"
    @Published var selectedDate: Date = Date()
    @Published var maxStudents: Int = 60
    @Published var presentNumbers: Set<Int> = []

    @Published var studentSessions: [(date: String, present: Bool)] = []
    @Published var statusText: String = ""
    @Published var isLoading: Bool = false

    func keyify(_ value: String) -> String {
        let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.replacingOccurrences(of: "[^a-z0-9\\u0600-\\u06FF]+", with: "_", options: .regularExpression)
    }

    var dateString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.locale = Locale(identifier: "en_US_POSIX")
        return fmt.string(from: selectedDate)
    }

    var bucket: String {
        mode == "sections" ? "sec_\(keyify(selectedSection))" : "all"
    }

    var basePath: String {
        "attendanceRecords/\(mode)/\(bucket)/\(keyify(selectedSubject))"
    }

    func datePath() -> String {
        "\(basePath)/\(dateString)"
    }

    private func parseInt(_ raw: Any?) -> Int {
        if let n = raw as? NSNumber { return n.intValue }
        if let s = raw as? String, let v = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return v }
        return 0
    }

    func load(appState: AppState) async {
        let subjects = appState.config.database.keys.sorted()
        if selectedSubject.isEmpty || !subjects.contains(selectedSubject) {
            selectedSubject = subjects.first ?? ""
        }
        guard !selectedSubject.isEmpty else { return }
        if appState.hasAdminAccess {
            await loadAdminSheet(scopeKey: appState.scope.scopeKey)
        } else {
            await loadStudentView(appState: appState)
        }
    }

    func loadAdminSheet(scopeKey: String) async {
        isLoading = true
        defer { isLoading = false }
        let rec = try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: scopeKey, path: datePath())
        let presentDict = rec?["present"] as? [String: Any] ?? [:]
        presentNumbers = Set(presentDict.keys.compactMap { Int($0) })
        statusText = "Loaded \(presentNumbers.count) present for \(dateString)"
    }

    func saveAdminSheet(appState: AppState) async {
        guard appState.hasAdminAccess else { return }
        var presentDict: [String: Bool] = [:]
        for n in presentNumbers { presentDict["\(n)"] = true }
        let updates: [String: Any] = [
            datePath(): [
                "ts": Date().timeIntervalSince1970 * 1000,
                "by": appState.currentEmail.isEmpty ? "admin" : appState.currentEmail,
                "present": presentDict
            ]
        ]
        do {
            try await FirebaseRTDBService.shared.patchScopeRoot(scopeKey: appState.scope.scopeKey, updates: updates)
            statusText = "Saved \(presentNumbers.count) present students"
            HapticService.notify(.success)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func exportCSV(appState: AppState) async -> URL? {
        guard appState.hasAdminAccess else { return nil }
        let records = (try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: appState.scope.scopeKey, path: basePath)) ?? [:]
        let students = (try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: appState.scope.scopeKey, path: "attendanceStudents")) ?? [:]
        let dates = records.keys.sorted()
        guard !dates.isEmpty else {
            statusText = "No attendance records"
            return nil
        }

        var rows: [[String]] = [["number", "code"] + dates]
        let parsedStudents: [(num: Int, code: String)] = students.values.compactMap { val in
            guard let obj = val as? [String: Any] else { return nil }
            let n = parseInt(obj["number"]) > 0 ? parseInt(obj["number"]) : parseInt(obj["studentNo"])
            let c = (obj["code"] as? String) ?? (obj["studentCode"] as? String) ?? ""
            guard n > 0, !c.isEmpty else { return nil }
            return (n, c)
        }.sorted { $0.num < $1.num }

        for s in parsedStudents {
            var r = ["\(s.num)", s.code]
            for d in dates {
                let dayObj = records[d] as? [String: Any]
                let pres = dayObj?["present"] as? [String: Any]
                let isHere = (pres?["\(s.num)"] as? Bool) == true
                r.append(isHere ? "✅" : "❌")
            }
            rows.append(r)
        }

        let csv = rows.map { $0.joined(separator: ",") }.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("attendance_\(mode)_\(bucket).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func loadStudentView(appState: AppState) async {
        isLoading = true
        defer { isLoading = false }
        guard let code = UserDefaults.standard.string(forKey: appState.scopedKey("gt_student_code")), !code.isEmpty else {
            studentSessions = []
            statusText = "Login to Grade Tracker first to view attendance."
            return
        }
        let codeKey = keyify(code)
        let attProfile = try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: appState.scope.scopeKey, path: "attendanceStudents/\(codeKey)")
        let profile: [String: Any]
        if let attProfile {
            profile = attProfile
        } else {
            profile = (try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: appState.scope.scopeKey, path: "gradeAuth/\(codeKey)")) ?? [:]
        }
        let studentNo = parseInt(profile["number"]) > 0 ? parseInt(profile["number"]) : parseInt(profile["studentNo"])
        guard studentNo > 0 else {
            studentSessions = []
            statusText = "Student number not linked yet."
            return
        }

        let records = (try? await FirebaseRTDBService.shared.fetchAttendanceJSON(scopeKey: appState.scope.scopeKey, path: basePath)) ?? [:]
        let dates = records.keys.sorted()
        studentSessions = dates.map { d in
            let dayObj = records[d] as? [String: Any]
            let pres = dayObj?["present"] as? [String: Any]
            return (d, (pres?["\(studentNo)"] as? Bool) == true)
        }
        statusText = "Student #\(studentNo) • \(dates.count) records"
    }
}

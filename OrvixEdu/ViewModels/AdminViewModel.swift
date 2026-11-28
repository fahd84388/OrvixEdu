import Foundation
import Combine
import CryptoKit

enum AdminTab: Int, CaseIterable, Identifiable {
    case settings = 0
    case notifications = 1
    case broadcast = 2
    case data = 3
    case appSettings = 4
    case grades = 5
    case vote = 6
    case links = 7
    case ops = 8
    case chatMembers = 9
    case admins = 10
    case audit = 11
    case users = 12

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .settings: return "Settings"
        case .notifications: return "Notif"
        case .broadcast: return "Broadcast"
        case .data: return "Data"
        case .appSettings: return "App"
        case .grades: return "Grades"
        case .vote: return "Vote"
        case .links: return "Links"
        case .ops: return "Ops"
        case .chatMembers: return "Chat"
        case .admins: return "Admins"
        case .audit: return "Audit"
        case .users: return "Users"
        }
    }
}

@MainActor
final class AdminViewModel: ObservableObject {
    @Published var selectedTab: AdminTab = .settings
    @Published var statusMessage: String = ""
    @Published var isBusy: Bool = false

    // Data Tab Navigation
    @Published var selectedSubject: String = ""
    @Published var selectedDoctor: String = ""
    @Published var folderStack: [String] = []
    @Published var teacherScopes: [(scopeKey: String, displayName: String, subjects: [String])] = []

    // Operations / Chat / Audit / Users / Admins
    @Published var chatMembers: [ChatMember] = []
    @Published var auditEntries: [AdminAuditEntry] = []
    @Published var userDirectoryScopes: [UsersDirectoryScopeGroup] = []
    @Published var totalRegisteredUsers: Int = 0
    @Published var selectedUserDirScope: String = ""

    // Admins Management (Owner)
    @Published var availableScopeKeys: [String] = []
    @Published var managedScopeKey: String = ""
    @Published var managedAdmins: [String] = []
    @Published var managedSubjectAdmins: [String: [String]] = [:]
    @Published var managedScopeSubjects: [String] = []
    @Published var waBindings: [WhatsAppAdminBinding] = []

    // Grades Management
    @Published var gradeAudit: [GradeAuditEntry] = []
    @Published var gradeReleasePublished: Bool = true
    @Published var latestSnapshotTime: String = "No snapshots yet."

    func visibleTabs(appState: AppState) -> [AdminTab] {
        let canScope = appState.canManageWholeScope
        let isOwner = appState.isOwnerUser
        let canGrades = appState.hasAdminAccess
        return AdminTab.allCases.filter { tab in
            switch tab {
            case .settings, .broadcast, .vote, .links, .chatMembers, .users:
                return canScope
            case .notifications, .data, .grades, .ops, .audit:
                return canGrades
            case .appSettings, .admins:
                return isOwner
            }
        }
    }

    func initialize(appState: AppState) async {
        let tabs = visibleTabs(appState: appState)
        if !tabs.contains(selectedTab), let first = tabs.first {
            selectedTab = first
        }
        syncDataSelection(appState: appState)
        if !appState.canManageWholeScope {
            await loadTeacherScopes(appState: appState)
        }
    }

    func syncDataSelection(appState: AppState) {
        let allSubs = appState.config.database.keys.sorted()
        let allowed = appState.allowedAdminSubjects
        let visible = allowed.map { allow in allSubs.filter { allow.contains($0) } } ?? allSubs
        if !visible.contains(selectedSubject) {
            selectedSubject = visible.first ?? ""
            selectedDoctor = ""
            folderStack = []
        }
        if !selectedSubject.isEmpty {
            let docs = appState.config.database[selectedSubject]?.doctors ?? []
            if !docs.contains(selectedDoctor) {
                selectedDoctor = docs.first ?? ""
                folderStack = []
            }
        }
    }

    func loadTeacherScopes(appState: AppState) async {
        let email = appState.currentEmail
        guard !email.isEmpty else { return }
        let keys = (try? await FirebaseRTDBService.shared.fetchAllScopeKeys()) ?? [appState.scope.scopeKey]
        var found: [(scopeKey: String, displayName: String, subjects: [String])] = []
        for sk in keys {
            if let (cfg, _) = try? await FirebaseRTDBService.shared.fetchScopeConfig(scopeKey: sk) {
                let subs = cfg.subjectAdmins[email] ?? []
                if !subs.isEmpty {
                    found.append((sk, cfg.botName, subs))
                }
            }
        }
        teacherScopes = found
    }

    func currentFolderItems(in database: [String: SubjectNode]) -> [CourseItem] {
        guard !selectedSubject.isEmpty, !selectedDoctor.isEmpty,
              var items = database[selectedSubject]?.doctorRoots[selectedDoctor] else { return [] }
        for f in folderStack {
            if let match = items.first(where: { $0.isFolder && $0.name == f }) {
                items = match.children ?? []
            } else {
                return []
            }
        }
        return items
    }

    // MARK: - Data CRUD
    func createSubject(name: String, appState: AppState) async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, appState.allowedAdminSubjects == nil else { return }
        var cfg = appState.config
        guard cfg.database[clean] == nil else { return }
        cfg.database[clean] = SubjectNode()
        do {
            try await appState.saveConfigToCloud(cfg)
            selectedSubject = clean
            selectedDoctor = ""
            folderStack = []
            await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "ADD_SUBJECT", target: clean, details: "Created subject \"\(clean)\"")
            statusMessage = "Created subject \(clean)"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func deleteSubject(_ sub: String, appState: AppState) async {
        guard appState.allowedAdminSubjects == nil else { return }
        var cfg = appState.config
        cfg.database.removeValue(forKey: sub)
        do {
            try await appState.saveConfigToCloud(cfg)
            syncDataSelection(appState: appState)
            await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "DELETE_SUBJECT", target: sub, details: "Deleted subject \"\(sub)\"")
        } catch { statusMessage = error.localizedDescription }
    }

    func createDoctor(name: String, appState: AppState) async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !selectedSubject.isEmpty else { return }
        var cfg = appState.config
        var subNode = cfg.database[selectedSubject] ?? SubjectNode()
        guard !subNode.doctors.contains(clean) else { return }
        subNode.doctors.append(clean)
        subNode.doctorRoots[clean] = []
        cfg.database[selectedSubject] = subNode
        do {
            try await appState.saveConfigToCloud(cfg)
            selectedDoctor = clean
            folderStack = []
            await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "ADD_DOCTOR", target: "\(selectedSubject) › \(clean)", details: "Added doctor \"\(clean)\"")
        } catch { statusMessage = error.localizedDescription }
    }

    func deleteDoctor(_ doc: String, appState: AppState) async {
        guard !selectedSubject.isEmpty else { return }
        var cfg = appState.config
        guard var subNode = cfg.database[selectedSubject] else { return }
        subNode.doctors.removeAll { $0 == doc }
        subNode.doctorRoots.removeValue(forKey: doc)
        cfg.database[selectedSubject] = subNode
        do {
            try await appState.saveConfigToCloud(cfg)
            syncDataSelection(appState: appState)
            await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "DELETE_DOCTOR", target: "\(selectedSubject) › \(doc)", details: "Deleted doctor \"\(doc)\"")
        } catch { statusMessage = error.localizedDescription }
    }

    func createFolder(name: String, appState: AppState) async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !selectedSubject.isEmpty, !selectedDoctor.isEmpty else { return }
        let newFolder = CourseItem(id: "\(Int(Date().timeIntervalSince1970))", name: clean, type: "folder", ts: Date().timeIntervalSince1970 * 1000, children: [])
        await mutateCurrentList(appState: appState) { list in
            guard !list.contains(where: { $0.name == clean }) else { return }
            list.append(newFolder)
        }
        await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "ADD_FOLDER", target: "\(selectedSubject) › \(selectedDoctor) › \(clean)", details: "Created folder \"\(clean)\"")
    }

    func deleteCourseItem(_ item: CourseItem, appState: AppState) async {
        await mutateCurrentList(appState: appState) { list in
            list.removeAll { $0.id == item.id && $0.name == item.name }
        }
        await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: item.isFolder ? "DELETE_FOLDER" : "DELETE_FILE", target: "\(selectedSubject) › \(selectedDoctor) › \(item.name)", details: "Deleted \"\(item.name)\"")
    }

    func uploadFile(data: Data, fileName: String, mimeType: String, appState: AppState) async {
        guard !selectedSubject.isEmpty, !selectedDoctor.isEmpty else {
            statusMessage = "Select subject and doctor first"
            return
        }
        isBusy = true
        defer { isBusy = false }
        statusMessage = "Uploading to Google Drive..."
        do {
            let link = try await WorkerAPIService.shared.uploadCourseFile(
                scopeKey: appState.scope.scopeKey,
                subject: selectedSubject,
                doctor: selectedDoctor,
                folderPath: folderStack.joined(separator: "/"),
                fileName: fileName,
                mimeType: mimeType,
                fileData: data,
                adminEmail: appState.currentEmail,
                adminPassword: appState.currentPassword
            )
            let newItem = CourseItem(
                id: "\(Int(Date().timeIntervalSince1970 * 1000))",
                name: fileName,
                type: "file",
                link: link,
                ts: Date().timeIntervalSince1970 * 1000
            )
            await mutateCurrentList(appState: appState) { list in
                list.append(newItem)
            }
            await WorkerAPIService.shared.logAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, auditAction: "UPLOAD_FILE", target: "\(selectedSubject) › \(selectedDoctor) › \(fileName)", details: "Uploaded file \"\(fileName)\"")
            statusMessage = "✅ Uploaded \(fileName)"
            HapticService.notify(.success)
        } catch {
            statusMessage = "❌ Upload failed: \(error.localizedDescription)"
            HapticService.notify(.error)
        }
    }

    private func mutateCurrentList(appState: AppState, transform: (inout [CourseItem]) -> Void) async {
        var cfg = appState.config
        guard var subNode = cfg.database[selectedSubject] else { return }
        var root = subNode.doctorRoots[selectedDoctor] ?? []
        if folderStack.isEmpty {
            transform(&root)
        } else {
            root = mutateNested(items: root, path: folderStack, transform: transform)
        }
        subNode.doctorRoots[selectedDoctor] = root
        cfg.database[selectedSubject] = subNode
        do {
            try await appState.saveConfigToCloud(cfg)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func mutateNested(items: [CourseItem], path: [String], transform: (inout [CourseItem]) -> Void) -> [CourseItem] {
        guard let head = path.first else { return items }
        return items.map { item in
            guard item.isFolder, item.name == head else { return item }
            var copy = item
            var kids = copy.children ?? []
            if path.count == 1 {
                transform(&kids)
            } else {
                kids = mutateNested(items: kids, path: Array(path.dropFirst()), transform: transform)
            }
            copy.children = kids
            return copy
        }
    }

    // MARK: - Notifications & Broadcast & Poll & Links
    func sendDoctorNotification(subject: String, doctor: String, message: String, appState: AppState) async {
        let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !subject.isEmpty, !doctor.isEmpty, !clean.isEmpty else { return }
        var cfg = appState.config
        let ts = Date().timeIntervalSince1970 * 1000
        let updateId = "\(Int(ts))_\(UUID().uuidString.prefix(5))"
        var subNode = cfg.database[subject] ?? SubjectNode()
        var root = subNode.doctorRoots[doctor] ?? []

        let notifItem = CourseItem(id: updateId, name: clean, type: "notif", ts: ts, date: DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short), fullDate: ts)
        if let idx = root.firstIndex(where: { $0.isFolder && $0.name == "🔔 Notifications" }) {
            var folder = root[idx]
            var kids = folder.children ?? []
            kids.insert(notifItem, at: 0)
            folder.children = kids
            root[idx] = folder
        } else {
            root.append(CourseItem(id: "def_notif", name: "🔔 Notifications", type: "folder", children: [notifItem]))
        }
        subNode.doctorRoots[doctor] = root
        cfg.database[subject] = subNode
        cfg.recentUpdates.insert(RecentUpdate(id: updateId, doctor: doctor, subject: subject, timestamp: ts, message: clean), at: 0)
        if cfg.recentUpdates.count > 5 { cfg.recentUpdates = Array(cfg.recentUpdates.prefix(5)) }
        cfg.latestNotificationUpdate = ts

        do {
            try await appState.saveConfigToCloud(cfg)
            try? await WorkerAPIService.shared.sendNotification(
                scopeKey: appState.scope.scopeKey,
                adminEmail: appState.currentEmail,
                adminPassword: appState.currentPassword,
                subject: subject,
                title: "📢 \(subject) — \(doctor)",
                body: clean,
                data: ["type": "doctor_notif", "subject": subject, "doctor": doctor]
            )
            statusMessage = "✅ Notification sent"
            HapticService.notify(.success)
        } catch { statusMessage = error.localizedDescription }
    }

    func postBroadcast(title: String, body: String, appState: AppState) async {
        var cfg = appState.config
        cfg.generalBroadcast = GeneralBroadcast(active: true, title: title, body: body, timestamp: Date().timeIntervalSince1970 * 1000)
        do {
            try await appState.saveConfigToCloud(cfg)
            try? await WorkerAPIService.shared.sendNotification(
                scopeKey: appState.scope.scopeKey,
                adminEmail: appState.currentEmail,
                adminPassword: appState.currentPassword,
                subject: "",
                title: "📣 \(title)",
                body: body,
                data: ["type": "broadcast"]
            )
            statusMessage = "✅ Broadcast posted"
        } catch { statusMessage = error.localizedDescription }
    }

    func deleteBroadcast(appState: AppState) async {
        var cfg = appState.config
        cfg.generalBroadcast = GeneralBroadcast()
        try? await appState.saveConfigToCloud(cfg)
    }

    func sendPoll(question: String, options: [String], durationSeconds: Int, appState: AppState) async {
        let valid = options.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !question.isEmpty, valid.count >= 2 else { return }
        var cfg = appState.config
        cfg.activePoll = ActivePoll(
            id: "poll_\(Int(Date().timeIntervalSince1970))",
            question: question,
            options: valid.map { PollOptionRaw(text: $0, votes: 0) },
            endsAt: (Date().timeIntervalSince1970 + Double(durationSeconds)) * 1000,
            ended: false
        )
        do {
            try await appState.saveConfigToCloud(cfg)
            try? await WorkerAPIService.shared.sendNotification(
                scopeKey: appState.scope.scopeKey,
                adminEmail: appState.currentEmail,
                adminPassword: appState.currentPassword,
                subject: "",
                title: "🗳️ New Poll — Vote Now!",
                body: question,
                data: ["type": "poll"]
            )
            statusMessage = "✅ Poll published"
        } catch { statusMessage = error.localizedDescription }
    }

    func endPollNow(appState: AppState) async {
        var cfg = appState.config
        cfg.activePoll?.ended = true
        try? await appState.saveConfigToCloud(cfg)
    }

    func addQuickLink(icon: String, title: String, desc: String, url: String, appState: AppState) async {
        var cfg = appState.config
        cfg.quickLinks.append(QuickLinkItem(id: Date().timeIntervalSince1970 * 1000, icon: icon, title: title, desc: desc, url: url))
        try? await appState.saveConfigToCloud(cfg)
    }

    func deleteQuickLink(id: Double, appState: AppState) async {
        var cfg = appState.config
        cfg.quickLinks.removeAll { $0.id == id }
        try? await appState.saveConfigToCloud(cfg)
    }

    // MARK: - Chat Members, Audit, Users, Admins
    func loadChatMembers(appState: AppState) async {
        chatMembers = (try? await WorkerAPIService.shared.fetchChatMembers(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)) ?? []
    }

    func loadAudit(appState: AppState) async {
        let entries = (try? await WorkerAPIService.shared.fetchAdminAudit(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)) ?? []
        if let allowed = appState.allowedAdminSubjects {
            auditEntries = entries.filter { ent in
                let tgt = ent.target ?? ""
                return allowed.contains { tgt == $0 || tgt.hasPrefix("\($0) ›") || tgt.hasPrefix("\($0)/") }
            }
        } else {
            auditEntries = entries
        }
    }

    func restoreAudit(_ id: String, appState: AppState) async {
        do {
            try await WorkerAPIService.shared.restoreAuditEntry(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, entryId: id)
            await appState.fetchConfigNow()
            await loadAudit(appState: appState)
            statusMessage = "✅ Item restored"
        } catch { statusMessage = error.localizedDescription }
    }

    func loadUsersDirectory(appState: AppState) async {
        do {
            let res = try await WorkerAPIService.shared.fetchAdminUsersDirectory(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)
            totalRegisteredUsers = res.totalCount
            userDirectoryScopes = res.scopes
            if selectedUserDirScope.isEmpty || !res.scopes.contains(where: { $0.scopeKey == selectedUserDirScope }) {
                selectedUserDirScope = res.scopes.first(where: { $0.scopeKey == appState.scope.scopeKey })?.scopeKey ?? res.scopes.first?.scopeKey ?? ""
            }
        } catch { statusMessage = error.localizedDescription }
    }

    func loadAdminsManagement(appState: AppState) async {
        guard appState.isOwnerUser else { return }
        let keys = (try? await FirebaseRTDBService.shared.fetchAllScopeKeys()) ?? [appState.scope.scopeKey]
        availableScopeKeys = Array(Set([appState.scope.scopeKey] + keys)).sorted()
        if managedScopeKey.isEmpty { managedScopeKey = appState.scope.scopeKey }
        await loadManagedScopePermissions()
        waBindings = (try? await WorkerAPIService.shared.fetchWhatsAppAdminBindings(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)) ?? []
    }

    func loadManagedScopePermissions() async {
        guard !managedScopeKey.isEmpty else { return }
        if let (cfg, _) = try? await FirebaseRTDBService.shared.fetchScopeConfig(scopeKey: managedScopeKey) {
            managedAdmins = cfg.admins
            managedSubjectAdmins = cfg.subjectAdmins
            managedScopeSubjects = cfg.database.keys.sorted()
        }
    }

    func saveAdminPermission(email: String, level: String, chosenSubjects: [String], appState: AppState) async {
        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return }
        if level == "scope" {
            if !managedAdmins.contains(clean) { managedAdmins.append(clean) }
            managedSubjectAdmins.removeValue(forKey: clean)
        } else {
            guard !chosenSubjects.isEmpty else { statusMessage = "Select at least one subject"; return }
            managedAdmins.removeAll { $0 == clean }
            managedSubjectAdmins[clean] = chosenSubjects
        }
        do {
            try await WorkerAPIService.shared.saveAdminPermissions(scopeKey: managedScopeKey, admins: managedAdmins, subjectAdmins: managedSubjectAdmins, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)
            statusMessage = "✅ Saved \(clean)"
        } catch { statusMessage = error.localizedDescription }
    }

    func revokeAdmin(email: String, level: String, appState: AppState) async {
        if level == "scope" { managedAdmins.removeAll { $0 == email } }
        else { managedSubjectAdmins.removeValue(forKey: email) }
        try? await WorkerAPIService.shared.saveAdminPermissions(scopeKey: managedScopeKey, admins: managedAdmins, subjectAdmins: managedSubjectAdmins, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword)
    }

    // MARK: - Grades Admin
    func loadGradeAuditAndStatus(subjectName: String, appState: AppState) async {
        gradeAudit = (try? await FirebaseRTDBService.shared.fetchGradeAudit(scopeKey: appState.scope.scopeKey)) ?? []
        if !subjectName.isEmpty {
            let key = GradeTrackerViewModel().safeKey(subjectName)
            gradeReleasePublished = (try? await FirebaseRTDBService.shared.fetchGradeReleaseState(scopeKey: appState.scope.scopeKey, subjectKey: key)) ?? true
            let snaps = (try? await FirebaseRTDBService.shared.fetchGradeSnapshots(scopeKey: appState.scope.scopeKey, subjectKey: key)) ?? []
            latestSnapshotTime = snaps.first?.time ?? "No snapshots yet."
        }
    }

    func importAccountsCSV(_ csvText: String, appState: AppState) async {
        let lines = csvText.split(whereSeparator: \.isNewline).map(String.init)
        var entries: [[String: Any]] = []
        for (idx, line) in lines.enumerated() {
            let cols = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if idx == 0 && cols.contains(where: { $0.lowercased() == "code" || $0.lowercased() == "password" }) { continue }
            guard cols.count >= 3 else { continue }
            let num = cols[0], code = cols[1], pass = cols[2]
            guard !code.isEmpty, !pass.isEmpty else { continue }
            let hash = SHA256.hash(data: Data(pass.utf8)).map { String(format: "%02x", $0) }.joined()
            entries.append(["codeKey": GradeTrackerViewModel().safeKey(code), "number": num, "code": code, "passHash": hash])
        }
        guard !entries.isEmpty else { statusMessage = "No valid rows found"; return }
        do {
            _ = try await WorkerAPIService.shared.callAdminGrades(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, payload: ["action": "import_auth", "entries": entries])
            statusMessage = "✅ Imported \(entries.count) accounts"
        } catch { statusMessage = error.localizedDescription }
    }

    func importGradesCSV(_ csvText: String, subjectName: String, appState: AppState) async {
        guard !subjectName.isEmpty else { return }
        let lines = csvText.split(whereSeparator: \.isNewline).map(String.init)
        var entries: [[String: Any]] = []
        for (idx, line) in lines.enumerated() {
            let cols = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if idx == 0 && cols.contains(where: { $0.lowercased() == "code" || $0.lowercased() == "score" }) { continue }
            guard cols.count >= 2, let score = Double(cols[1]) else { continue }
            entries.append(["codeKey": GradeTrackerViewModel().safeKey(cols[0]), "score": score])
        }
        guard !entries.isEmpty else { statusMessage = "No valid rows found"; return }
        do {
            _ = try await WorkerAPIService.shared.callAdminGrades(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, payload: [
                "action": "import_grades",
                "subjectName": subjectName,
                "subjectKey": GradeTrackerViewModel().safeKey(subjectName),
                "entries": entries,
                "accumulate": true
            ])
            await loadGradeAuditAndStatus(subjectName: subjectName, appState: appState)
            statusMessage = "✅ Accumulated \(entries.count) grades"
        } catch { statusMessage = error.localizedDescription }
    }

    func setSubjectRelease(_ released: Bool, subjectName: String, appState: AppState) async {
        guard !subjectName.isEmpty else { return }
        do {
            _ = try await WorkerAPIService.shared.callAdminGrades(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, payload: [
                "action": "set_release",
                "subjectName": subjectName,
                "subjectKey": GradeTrackerViewModel().safeKey(subjectName),
                "released": released
            ])
            await loadGradeAuditAndStatus(subjectName: subjectName, appState: appState)
        } catch { statusMessage = error.localizedDescription }
    }

    func rollbackGrades(subjectName: String, appState: AppState) async {
        guard !subjectName.isEmpty else { return }
        do {
            _ = try await WorkerAPIService.shared.callAdminGrades(scopeKey: appState.scope.scopeKey, adminEmail: appState.currentEmail, adminPassword: appState.currentPassword, payload: [
                "action": "rollback",
                "subjectName": subjectName,
                "subjectKey": GradeTrackerViewModel().safeKey(subjectName)
            ])
            await loadGradeAuditAndStatus(subjectName: subjectName, appState: appState)
            statusMessage = "✅ Rollback completed"
        } catch { statusMessage = error.localizedDescription }
    }
}

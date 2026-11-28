import Foundation

/// Communicates with Firebase Realtime Database REST API using the exact scope paths
/// and nested JSON unwrapping behavior of the web application.
final class FirebaseRTDBService {
    static let shared = FirebaseRTDBService()
    private let client = APIClient.shared

    private init() {}

    func scopeBaseURL(scopeKey: String) -> URL {
        let encoded = scopeKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? scopeKey
        return AppConfig.firebaseRootURL.appendingPathComponent("scopes").appendingPathComponent(encoded)
    }

    // MARK: - Scope Config & Database
    func fetchScopeConfig(scopeKey: String) async throws -> (config: ScopeConfig, rawHash: Int) {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent(".json")
        let (data, http) = try await client.requestData(url: url, timeout: 12)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, "Failed to sync scope data")
        }
        let rawObj = try JSONSerialization.jsonObject(with: data)
        let parsed = parseScopeConfig(from: rawObj, scopeKey: scopeKey)
        return (parsed, data.hashValue)
    }

    func fetchAllScopeKeys() async throws -> [String] {
        var comps = URLComponents(url: AppConfig.firebaseRootURL.appendingPathComponent("scopes.json"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "shallow", value: "true")]
        let (data, http) = try await client.requestData(url: comps.url!)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, "Failed to list scopes")
        }
        let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return Array(dict.keys).sorted()
    }

    func fetchUserCloudProfile(safeUsername: String) async throws -> [String: Any]? {
        let encoded = safeUsername.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? safeUsername
        let url = AppConfig.firebaseRootURL.appendingPathComponent("orvix_students").appendingPathComponent("\(encoded).json")
        let (data, http) = try await client.requestData(url: url)
        guard (200...299).contains(http.statusCode) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: - Grade Tracker REST
    func fetchGradeAuth(scopeKey: String, studentCodeKey: String) async throws -> GradeAuthRecord? {
        let encoded = studentCodeKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? studentCodeKey
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAuth").appendingPathComponent("\(encoded).json")
        let (data, http) = try await client.requestData(url: url)
        guard (200...299).contains(http.statusCode) else { return nil }
        if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "null" { return nil }
        return try? JSONDecoder().decode(GradeAuthRecord.self, from: data)
    }

    func patchGradeAuth(scopeKey: String, studentCodeKey: String, updates: [String: Any]) async throws {
        let encoded = studentCodeKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? studentCodeKey
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAuth").appendingPathComponent("\(encoded).json")
        let body = try JSONSerialization.data(withJSONObject: updates)
        _ = try await client.requestData(url: url, method: "PATCH", headers: ["Content-Type": "application/json"], body: body)
    }

    func fetchStudentGrades(scopeKey: String, studentCodeKey: String) async throws -> [String: Double] {
        let encoded = studentCodeKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? studentCodeKey
        let scoresURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRecords").appendingPathComponent("\(encoded).json")
        let releaseURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRelease.json")

        async let scoresTask = client.requestData(url: scoresURL)
        async let releaseTask = client.requestData(url: releaseURL)

        let (scoresData, _) = try await scoresTask
        let (releaseData, _) = try await releaseTask

        let scoresObj = (try? JSONSerialization.jsonObject(with: scoresData)) as? [String: Any] ?? [:]
        let releaseObj = (try? JSONSerialization.jsonObject(with: releaseData)) as? [String: Any] ?? [:]

        var filtered: [String: Double] = [:]
        for (subjectKey, val) in scoresObj {
            if let released = releaseObj[subjectKey] as? Bool, released == false {
                continue
            }
            if let num = val as? Double {
                filtered[subjectKey] = num
            } else if let num = val as? Int {
                filtered[subjectKey] = Double(num)
            }
        }
        return filtered
    }

    func fetchGradeReleaseState(scopeKey: String, subjectKey: String) async throws -> Bool {
        let encoded = subjectKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? subjectKey
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRelease").appendingPathComponent("\(encoded).json")
        let (data, _) = try await client.requestData(url: url)
        let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return str != "false"
    }

    func fetchGradeAudit(scopeKey: String) async throws -> [GradeAuditEntry] {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAudit.json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let list: [GradeAuditEntry] = dict.values.compactMap { raw in
            guard let itemData = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
            return try? JSONDecoder().decode(GradeAuditEntry.self, from: itemData)
        }
        return list.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }
    }

    func fetchGradeSnapshots(scopeKey: String, subjectKey: String) async throws -> [GradeSnapshotEntry] {
        let encoded = subjectKey.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? subjectKey
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeSnapshots").appendingPathComponent("\(encoded).json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var items: [GradeSnapshotEntry] = []
        for (k, v) in dict {
            guard let obj = v as? [String: Any] else { continue }
            items.append(GradeSnapshotEntry(
                id: k,
                ts: obj["ts"] as? Double,
                time: obj["time"] as? String,
                data: obj["data"] as? [String: Double]
            ))
        }
        return items.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }
    }

    func fetchAllGradeRecords(scopeKey: String) async throws -> [String: [String: Double]] {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRecords.json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var result: [String: [String: Double]] = [:]
        for (codeKey, v) in dict {
            if let subMap = v as? [String: Any] {
                var parsed: [String: Double] = [:]
                for (sk, sv) in subMap {
                    if let d = sv as? Double { parsed[sk] = d }
                    else if let i = sv as? Int { parsed[sk] = Double(i) }
                }
                result[codeKey] = parsed
            }
        }
        return result
    }

    // MARK: - Attendance REST
    func fetchAttendanceJSON(scopeKey: String, path: String) async throws -> [String: Any]? {
        let components = path.split(separator: "/").map(String.init)
        var url = scopeBaseURL(scopeKey: scopeKey)
        for comp in components.dropLast() {
            url = url.appendingPathComponent(comp)
        }
        if let last = components.last {
            url = url.appendingPathComponent("\(last).json")
        } else {
            url = url.appendingPathComponent(".json")
        }
        let (data, _) = try await client.requestData(url: url)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    func patchScopeRoot(scopeKey: String, updates: [String: Any]) async throws {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent(".json")
        let body = try JSONSerialization.data(withJSONObject: updates)
        let (_, http) = try await client.requestData(url: url, method: "PATCH", headers: ["Content-Type": "application/json"], body: body)
        if !(200...299).contains(http.statusCode) {
            throw APIError.httpError(http.statusCode, "Failed to save attendance")
        }
    }

    // MARK: - Schedule REST
    func fetchScheduleBundle(scopeKey: String) async throws -> ScheduleBundle {
        let bundleURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("sch_bundle.json")
        let (data, http) = try await client.requestData(url: bundleURL)
        if (200...299).contains(http.statusCode),
           let bundle = try? JSONDecoder().decode(ScheduleBundle.self, from: data),
           bundle.data != nil || bundle.meta != nil {
            return bundle
        }

        let legacyURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("sch_data.json")
        let (legacyData, _) = try await client.requestData(url: legacyURL)
        if let legacyMap = try? JSONDecoder().decode([String: [ScheduleItem]].self, from: legacyData) {
            let meta = ScheduleMeta(days: Array(legacyMap.keys), sections: ["1", "2", "3"], boards: ScheduleMeta.default.boards, activeBoard: "lectures")
            return ScheduleBundle(meta: meta, data: legacyMap, simpleData: [:])
        }
        return ScheduleBundle(meta: .default, data: [:], simpleData: [:])
    }

    func saveScheduleBundle(scopeKey: String, bundle: ScheduleBundle) async throws {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("sch_bundle.json")
        let body = try JSONEncoder().encode(bundle)
        let (_, http) = try await client.requestData(url: url, method: "PUT", headers: ["Content-Type": "application/json"], body: body)
        if !(200...299).contains(http.statusCode) {
            throw APIError.httpError(http.statusCode, "Failed to save schedule")
        }
    }

    // MARK: - Scope Config Parser (handles nested stringified `data` + `CONFIG` node)
    func parseScopeConfig(from raw: Any, scopeKey: String) -> ScopeConfig {
        let rawDict = raw as? [String: Any] ?? [:]
        var cloudData: Any = rawDict
        while let dict = cloudData as? [String: Any], let dataStr = dict["data"] as? String,
              let innerData = dataStr.data(using: .utf8),
              let innerObj = try? JSONSerialization.jsonObject(with: innerData) {
            cloudData = innerObj
        }
        if let dict = cloudData as? [String: Any], let innerObj = dict["data"] as? [String: Any] {
            cloudData = innerObj
        }

        let d = cloudData as? [String: Any] ?? [:]
        let cfgNode = rawDict["CONFIG"] as? [String: Any] ?? [:]

        var config = ScopeConfig()
        let rawBotName = (d["botName"] as? String) ?? ""
        if rawBotName.isEmpty || rawBotName.lowercased().hasPrefix("university library") {
            config.botName = AcademicScope.buildDisplayName(scopeKey: scopeKey)
        } else {
            config.botName = rawBotName
        }
        config.botStatus = (d["botStatus"] as? String) ?? "Online"
        config.botIcon = (d["botIcon"] as? String) ?? "🎓"
        config.botImage = (d["botImage"] as? String) ?? ""
        config.bgImage = (d["bgImage"] as? String) ?? ""
        config.appName = (d["appName"] as? String) ?? "ORVIX EDU"
        config.appIcon = (d["appIcon"] as? String) ?? ""
        config.appVersion = (d["appVersion"] as? Int) ?? 1
        config.themeColor = (d["themeColor"] as? String) ?? "#3b82f6"
        config.englishFont = (d["englishFont"] as? String) ?? "'Inter', sans-serif"
        config.arabicFont = (d["arabicFont"] as? String) ?? "'Cairo', sans-serif"
        config.welcomeMessage = (d["welcomeMessage"] as? String) ?? ""
        config.latestNotificationUpdate = (d["latestNotificationUpdate"] as? Double) ?? 0

        // Admins (merge cloudData.admins + CONFIG.admins)
        var wholeAdmins = Set<String>()
        var subAdminEntries: [AdminEntry] = []
        for source in [d["admins"], cfgNode["admins"]] {
            if let arr = source as? [Any] {
                for item in arr {
                    if let email = item as? String {
                        wholeAdmins.insert(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                    } else if let obj = item as? [String: Any], let email = obj["email"] as? String {
                        let clean = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let type = (obj["type"] as? String) ?? "general"
                        if type == "subject", let sub = obj["subject"] as? String {
                            subAdminEntries.append(AdminEntry(email: clean, type: "subject", subject: sub))
                        } else {
                            wholeAdmins.insert(clean)
                        }
                    }
                }
            }
        }
        config.admins = Array(wholeAdmins)
        config.subjectAdminEntries = subAdminEntries

        // SubjectAdmins map (comma->dot email unescaping)
        var mergedSubAdmins: [String: Set<String>] = [:]
        for source in [d["subjectAdmins"], cfgNode["subjectAdmins"]] {
            if let map = source as? [String: Any] {
                for (rawKey, val) in map {
                    let emailKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: ",", with: ".")
                    if let list = val as? [String] {
                        mergedSubAdmins[emailKey, default: []].formUnion(list)
                    }
                }
            }
        }
        config.subjectAdmins = mergedSubAdmins.mapValues { Array($0).sorted() }

        // Broadcast
        if let gb = d["generalBroadcast"] as? [String: Any] {
            config.generalBroadcast = GeneralBroadcast(
                active: (gb["active"] as? Bool) ?? false,
                title: (gb["title"] as? String) ?? "",
                body: (gb["body"] as? String) ?? "",
                timestamp: (gb["timestamp"] as? Double) ?? 0
            )
        }

        // Recent updates
        if let arr = d["recentUpdates"] as? [[String: Any]] {
            config.recentUpdates = arr.compactMap { obj in
                RecentUpdate(
                    id: (obj["id"] as? String) ?? UUID().uuidString,
                    doctor: (obj["doctor"] as? String) ?? "",
                    subject: (obj["subject"] as? String) ?? "",
                    timestamp: (obj["timestamp"] as? Double) ?? 0,
                    message: (obj["message"] as? String) ?? ""
                )
            }
        }

        // Quick Links
        if let arr = d["quickLinks"] as? [[String: Any]] {
            config.quickLinks = arr.compactMap { obj in
                guard let title = obj["title"] as? String, let url = obj["url"] as? String else { return nil }
                return QuickLinkItem(
                    id: (obj["id"] as? Double) ?? Date().timeIntervalSince1970,
                    icon: (obj["icon"] as? String) ?? "🔗",
                    title: title,
                    desc: obj["desc"] as? String,
                    url: url
                )
            }
        }

        // Active Poll
        if let pollObj = d["activePoll"] as? [String: Any],
           let pollData = try? JSONSerialization.data(withJSONObject: pollObj),
           let poll = try? JSONDecoder().decode(ActivePoll.self, from: pollData) {
            config.activePoll = poll
        }

        // Weekly Tasks
        if let wtObj = d["weeklyTasks"] as? [String: Any],
           let tasksObj = wtObj["tasks"] as? [String: [[String: Any]]] {
            var parsedWT: [String: [WeeklyTaskItem]] = [:]
            for (sec, items) in tasksObj {
                parsedWT[sec] = items.map { obj in
                    WeeklyTaskItem(
                        id: (obj["id"] as? String) ?? UUID().uuidString,
                        text: (obj["text"] as? String) ?? "",
                        deadline: obj["deadline"] as? String,
                        link: obj["link"] as? String,
                        active: obj["active"] as? Bool,
                        createdAt: obj["createdAt"] as? Double
                    )
                }
            }
            config.weeklyTasks = parsedWT
        }

        // Grade Config
        if let gc = d["gradeConfig"] as? [String: Any] {
            var parsedGC: [String: Int] = [:]
            for (k, v) in gc {
                if let i = v as? Int { parsedGC[k] = i }
                else if let dbl = v as? Double { parsedGC[k] = Int(dbl) }
            }
            config.gradeConfig = parsedGC
        }

        // Database Tree: database[subjectName] -> { doctors: [...], doctorName: { root: [...] } }
        if let dbObj = d["database"] as? [String: Any] {
            var parsedDB: [String: SubjectNode] = [:]
            for (subjectName, rawSub) in dbObj {
                guard let subDict = rawSub as? [String: Any] else { continue }
                let doctors = (subDict["doctors"] as? [String]) ?? []
                var doctorRoots: [String: [CourseItem]] = [:]
                for docName in doctors {
                    if let docDict = subDict[docName] as? [String: Any] {
                        if let rootArr = docDict["root"] as? [[String: Any]] {
                            doctorRoots[docName] = rootArr.compactMap(parseCourseItem)
                        } else {
                            // Legacy migration fallback
                            var legacyItems: [CourseItem] = []
                            for (folderName, val) in docDict where folderName != "root" {
                                if let childrenArr = val as? [[String: Any]] {
                                    legacyItems.append(CourseItem(
                                        id: UUID().uuidString,
                                        name: folderName,
                                        type: "folder",
                                        children: childrenArr.compactMap(parseCourseItem)
                                    ))
                                }
                            }
                            doctorRoots[docName] = legacyItems
                        }
                    }
                }
                parsedDB[subjectName] = SubjectNode(doctors: doctors, doctorRoots: doctorRoots)
            }
            config.database = parsedDB
        }

        return config
    }

    private func parseCourseItem(_ obj: [String: Any]) -> CourseItem? {
        guard let name = obj["name"] as? String else { return nil }
        let id = (obj["id"] as? String) ?? UUID().uuidString
        let type = (obj["type"] as? String) ?? "file"
        let childrenRaw = obj["children"] as? [[String: Any]]
        return CourseItem(
            id: id,
            name: name,
            type: type,
            link: obj["link"] as? String,
            ts: obj["ts"] as? Double,
            date: obj["date"] as? String,
            fullDate: obj["fullDate"] as? Double,
            children: childrenRaw?.compactMap(parseCourseItem)
        )
    }

    /// Serializes `ScopeConfig` back to JSON-compatible dictionary for `POST /admin/config`.
    func serializeScopeConfig(_ config: ScopeConfig) -> [String: Any] {
        var dbDict: [String: Any] = [:]
        for (subName, subNode) in config.database {
            var subDict: [String: Any] = ["doctors": subNode.doctors]
            for docName in subNode.doctors {
                let items = subNode.doctorRoots[docName] ?? []
                subDict[docName] = ["root": items.map(serializeCourseItem)]
            }
            dbDict[subName] = subDict
        }

        var adminsList: [Any] = config.admins
        for entry in config.subjectAdminEntries {
            adminsList.append(["email": entry.email, "type": "subject", "subject": entry.subject ?? ""])
        }

        var dict: [String: Any] = [
            "botName": config.botName,
            "botStatus": config.botStatus,
            "botIcon": config.botIcon,
            "botImage": config.botImage,
            "bgImage": config.bgImage,
            "appName": config.appName,
            "appIcon": config.appIcon,
            "appVersion": config.appVersion,
            "themeColor": config.themeColor,
            "englishFont": config.englishFont,
            "arabicFont": config.arabicFont,
            "welcomeMessage": config.welcomeMessage,
            "admins": adminsList,
            "subjectAdmins": config.subjectAdmins,
            "latestNotificationUpdate": config.latestNotificationUpdate,
            "recentUpdates": config.recentUpdates.map { [
                "id": $0.id, "doctor": $0.doctor, "subject": $0.subject,
                "timestamp": $0.timestamp, "message": $0.message
            ] },
            "generalBroadcast": [
                "active": config.generalBroadcast.active,
                "title": config.generalBroadcast.title,
                "body": config.generalBroadcast.body,
                "timestamp": config.generalBroadcast.timestamp
            ],
            "quickLinks": config.quickLinks.map { q in
                var m: [String: Any] = ["id": q.id, "icon": q.icon, "title": q.title, "url": q.url]
                if let desc = q.desc { m["desc"] = desc }
                return m
            },
            "weeklyTasks": [
                "tasks": config.weeklyTasks.mapValues { list in
                    list.map { t -> [String: Any] in
                        var m: [String: Any] = ["id": t.id, "text": t.text]
                        if let d = t.deadline { m["deadline"] = d }
                        if let l = t.link { m["link"] = l }
                        if let a = t.active { m["active"] = a }
                        if let c = t.createdAt { m["createdAt"] = c }
                        return m
                    }
                }
            ],
            "gradeConfig": config.gradeConfig,
            "database": dbDict
        ]

        if let poll = config.activePoll {
            dict["activePoll"] = [
                "id": poll.id,
                "question": poll.question,
                "options": poll.options.map { ["text": $0.text, "votes": $0.votes] },
                "endsAt": poll.endsAt,
                "ended": poll.ended
            ]
        }

        return dict
    }

    private func serializeCourseItem(_ item: CourseItem) -> [String: Any] {
        var m: [String: Any] = [
            "id": item.id,
            "name": item.name,
            "type": item.type
        ]
        if let link = item.link { m["link"] = link }
        if let ts = item.ts { m["ts"] = ts }
        if let date = item.date { m["date"] = date }
        if let fullDate = item.fullDate { m["fullDate"] = fullDate }
        if let children = item.children {
            m["children"] = children.map(serializeCourseItem)
        }
        return m
    }
}

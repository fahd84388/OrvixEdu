import Foundation

/// Communicates with Firebase Realtime Database REST API using the exact scope paths
/// and nested JSON unwrapping behavior of the web application.
final class FirebaseRTDBService {
    static let shared = FirebaseRTDBService()
    private let client = APIClient.shared

    private init() {}

    private func safeSegment(_ key: String) -> String {
        key.replacingOccurrences(of: "/", with: "_")
    }

    func scopeBaseURL(scopeKey: String) -> URL {
        // Note: URL.appendingPathComponent automatically percent-encodes Unicode path segments once.
        AppConfig.firebaseRootURL.appendingPathComponent("scopes").appendingPathComponent(safeSegment(scopeKey))
    }

    // MARK: - Scope Config & Database
    func fetchScopeConfig(scopeKey: String) async throws -> (config: ScopeConfig, rawHash: Int) {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent(".json")
        let (data, http) = try await client.requestData(url: url, timeout: 12)
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, "Failed to sync scope data")
        }
        let rawObj = try JSONSerialization.jsonObject(with: data, options: [.allowFragments])
        if rawObj is NSNull {
            return (ScopeConfig(botName: AcademicScope.buildDisplayName(scopeKey: scopeKey)), data.hashValue)
        }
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
        let dict = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        return Array(dict.keys).sorted()
    }

    func fetchUserCloudProfile(safeUsername: String) async throws -> [String: Any]? {
        let url = AppConfig.firebaseRootURL.appendingPathComponent("orvix_students").appendingPathComponent("\(safeSegment(safeUsername)).json")
        let (data, http) = try await client.requestData(url: url)
        guard (200...299).contains(http.statusCode) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any]
    }

    // MARK: - Grade Tracker REST
    func fetchGradeAuth(scopeKey: String, studentCodeKey: String) async throws -> GradeAuthRecord? {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAuth").appendingPathComponent("\(safeSegment(studentCodeKey)).json")
        let (data, http) = try await client.requestData(url: url)
        guard (200...299).contains(http.statusCode) else { return nil }
        if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "null" { return nil }
        return try? JSONDecoder().decode(GradeAuthRecord.self, from: data)
    }

    func patchGradeAuth(scopeKey: String, studentCodeKey: String, updates: [String: Any]) async throws {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAuth").appendingPathComponent("\(safeSegment(studentCodeKey)).json")
        let body = try JSONSerialization.data(withJSONObject: updates)
        _ = try await client.requestData(url: url, method: "PATCH", headers: ["Content-Type": "application/json"], body: body)
    }

    func fetchStudentGrades(scopeKey: String, studentCodeKey: String) async throws -> [String: Double] {
        let scoresURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRecords").appendingPathComponent("\(safeSegment(studentCodeKey)).json")
        let releaseURL = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRelease.json")

        async let scoresTask = client.requestData(url: scoresURL)
        async let releaseTask = client.requestData(url: releaseURL)

        let (scoresData, _) = try await scoresTask
        let (releaseData, _) = try await releaseTask

        let scoresObj = (try? JSONSerialization.jsonObject(with: scoresData, options: [.allowFragments])) as? [String: Any] ?? [:]
        let releaseObj = (try? JSONSerialization.jsonObject(with: releaseData, options: [.allowFragments])) as? [String: Any] ?? [:]

        var filtered: [String: Double] = [:]
        for (subjectKey, val) in scoresObj {
            if let released = releaseObj[subjectKey] as? Bool, released == false {
                continue
            }
            if let num = val as? NSNumber {
                filtered[subjectKey] = num.doubleValue
            }
        }
        return filtered
    }

    func fetchGradeReleaseState(scopeKey: String, subjectKey: String) async throws -> Bool {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRelease").appendingPathComponent("\(safeSegment(subjectKey)).json")
        let (data, _) = try await client.requestData(url: url)
        let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return str != "false"
    }

    func fetchGradeAudit(scopeKey: String) async throws -> [GradeAuditEntry] {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeAudit.json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        let list: [GradeAuditEntry] = dict.values.compactMap { raw in
            guard let itemData = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
            return try? JSONDecoder().decode(GradeAuditEntry.self, from: itemData)
        }
        return list.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }
    }

    func fetchGradeSnapshots(scopeKey: String, subjectKey: String) async throws -> [GradeSnapshotEntry] {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeSnapshots").appendingPathComponent("\(safeSegment(subjectKey)).json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        var items: [GradeSnapshotEntry] = []
        for (k, v) in dict {
            guard let obj = v as? [String: Any] else { continue }
            items.append(GradeSnapshotEntry(
                id: k,
                ts: (obj["ts"] as? NSNumber)?.doubleValue,
                time: obj["time"] as? String,
                data: obj["data"] as? [String: Double]
            ))
        }
        return items.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }
    }

    func fetchAllGradeRecords(scopeKey: String) async throws -> [String: [String: Double]] {
        let url = scopeBaseURL(scopeKey: scopeKey).appendingPathComponent("gradeRecords.json")
        let (data, _) = try await client.requestData(url: url)
        let dict = (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any] ?? [:]
        var result: [String: [String: Double]] = [:]
        for (codeKey, v) in dict {
            if let subMap = v as? [String: Any] {
                var parsed: [String: Double] = [:]
                for (sk, sv) in subMap {
                    if let n = sv as? NSNumber { parsed[sk] = n.doubleValue }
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
        return (try? JSONSerialization.jsonObject(with: data, options: [.allowFragments])) as? [String: Any]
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
           var bundle = try? JSONDecoder().decode(ScheduleBundle.self, from: data),
           bundle.data != nil || bundle.meta != nil || bundle.boards != nil {
            var meta = bundle.meta ?? .default
            if (meta.boards?.isEmpty ?? true), let topBoards = bundle.boards, !topBoards.isEmpty {
                meta.boards = topBoards
            }
            if (meta.activeBoard?.isEmpty ?? true), let topActive = bundle.activeBoard {
                meta.activeBoard = topActive
            }
            bundle.meta = meta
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

    private func asObjectArray(_ raw: Any?) -> [[String: Any]] {
        if let arr = raw as? [[String: Any]] { return arr }
        if let dict = raw as? [String: Any] {
            let sortedKeys = dict.keys.sorted { (Int($0) ?? Int.max) < (Int($1) ?? Int.max) }
            return sortedKeys.compactMap { dict[$0] as? [String: Any] }
        }
        return []
    }

    private func asStringArray(_ raw: Any?) -> [String] {
        if let arr = raw as? [String] { return arr }
        if let arr = raw as? [Any] { return arr.compactMap { $0 as? String } }
        if let dict = raw as? [String: Any] {
            let sortedKeys = dict.keys.sorted { (Int($0) ?? Int.max) < (Int($1) ?? Int.max) }
            return sortedKeys.compactMap { dict[$0] as? String }
        }
        return []
    }

    private func asDouble(_ raw: Any?) -> Double? {
        if let n = raw as? NSNumber { return n.doubleValue }
        if let s = raw as? String { return Double(s) }
        return nil
    }

    // MARK: - Scope Config Parser (handles nested stringified `data` + `CONFIG` node)
    func parseScopeConfig(from raw: Any, scopeKey: String) -> ScopeConfig {
        let rawDict = raw as? [String: Any] ?? [:]
        var cloudData: Any = rawDict
        while let dict = cloudData as? [String: Any], let dataStr = dict["data"] as? String,
              let innerData = dataStr.data(using: .utf8),
              let innerObj = try? JSONSerialization.jsonObject(with: innerData, options: [.allowFragments]) {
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
        config.appVersion = (d["appVersion"] as? NSNumber)?.intValue ?? 1
        config.themeColor = (d["themeColor"] as? String) ?? "#3b82f6"
        config.englishFont = (d["englishFont"] as? String) ?? "'Inter', sans-serif"
        config.arabicFont = (d["arabicFont"] as? String) ?? "'Cairo', sans-serif"
        config.welcomeMessage = (d["welcomeMessage"] as? String) ?? ""
        config.latestNotificationUpdate = asDouble(d["latestNotificationUpdate"]) ?? 0

        // Admins (merge cloudData.admins + CONFIG.admins)
        var wholeAdmins = Set<String>()
        var subAdminEntries: [AdminEntry] = []
        for source in [d["admins"], cfgNode["admins"]] {
            let list: [Any] = (source as? [Any]) ?? ((source as? [String: Any]).map { Array($0.values) } ?? [])
            for item in list {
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
        config.admins = Array(wholeAdmins)
        config.subjectAdminEntries = subAdminEntries

        // SubjectAdmins map (comma->dot email unescaping)
        var mergedSubAdmins: [String: Set<String>] = [:]
        for source in [d["subjectAdmins"], cfgNode["subjectAdmins"]] {
            if let map = source as? [String: Any] {
                for (rawKey, val) in map {
                    let emailKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: ",", with: ".")
                    let subs = asStringArray(val)
                    if !subs.isEmpty {
                        mergedSubAdmins[emailKey, default: []].formUnion(subs)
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
                timestamp: asDouble(gb["timestamp"]) ?? 0
            )
        }

        // Recent updates
        config.recentUpdates = asObjectArray(d["recentUpdates"]).enumerated().map { idx, obj in
            RecentUpdate(
                id: (obj["id"] as? String) ?? "upd_\(idx)_\((obj["timestamp"] as? NSNumber)?.intValue ?? 0)",
                doctor: (obj["doctor"] as? String) ?? "",
                subject: (obj["subject"] as? String) ?? "",
                timestamp: asDouble(obj["timestamp"]) ?? 0,
                message: (obj["message"] as? String) ?? ""
            )
        }

        // Quick Links
        config.quickLinks = asObjectArray(d["quickLinks"]).enumerated().compactMap { idx, obj in
            guard let title = obj["title"] as? String, let url = obj["url"] as? String else { return nil }
            return QuickLinkItem(
                id: asDouble(obj["id"]) ?? Double(idx + 1),
                icon: (obj["icon"] as? String) ?? "🔗",
                title: title,
                desc: obj["desc"] as? String,
                url: url
            )
        }

        // Active Poll (ignore empty shell polls where question or options are empty)
        if let pollObj = d["activePoll"] as? [String: Any],
           let pollData = try? JSONSerialization.data(withJSONObject: pollObj),
           let poll = try? JSONDecoder().decode(ActivePoll.self, from: pollData),
           !poll.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !poll.options.isEmpty {
            config.activePoll = poll
        }

        // Weekly Tasks (supports string createdAt, missing id, and dynamic sections)
        if let wtObj = d["weeklyTasks"] as? [String: Any] {
            config.weeklyTaskSections = asStringArray(wtObj["sections"])
            if let tasksObj = wtObj["tasks"] as? [String: Any] {
                var parsedWT: [String: [WeeklyTaskItem]] = [:]
                for (sec, rawItems) in tasksObj {
                    let objs = asObjectArray(rawItems)
                    parsedWT[sec] = objs.enumerated().map { idx, obj in
                        let text = (obj["text"] as? String) ?? ""
                        let stableId = (obj["id"] as? String) ?? "wt_\(sec)_\(idx)_\(abs(text.hashValue))"
                        return WeeklyTaskItem(
                            id: stableId,
                            text: text,
                            deadline: obj["deadline"] as? String,
                            link: obj["link"] as? String,
                            active: obj["active"] as? Bool,
                            createdAt: asDouble(obj["createdAt"]),
                            createdAtText: obj["createdAt"] as? String
                        )
                    }
                }
                config.weeklyTasks = parsedWT
            }
        }

        // Grade Config
        if let gc = d["gradeConfig"] as? [String: Any] {
            var parsedGC: [String: Int] = [:]
            for (k, v) in gc {
                if let n = v as? NSNumber { parsedGC[k] = n.intValue }
                else if let s = v as? String, let i = Int(s) { parsedGC[k] = i }
            }
            config.gradeConfig = parsedGC
        }

        // Database Tree: database[subjectName] -> { doctors: [...], doctorName: { root: [...] } }
        if let dbObj = d["database"] as? [String: Any] {
            var parsedDB: [String: SubjectNode] = [:]
            for (subjectName, rawSub) in dbObj {
                guard let subDict = rawSub as? [String: Any] else { continue }
                let doctors = asStringArray(subDict["doctors"])
                var doctorRoots: [String: [CourseItem]] = [:]
                for docName in doctors {
                    if let docDict = subDict[docName] as? [String: Any] {
                        if let rootRaw = docDict["root"] {
                            doctorRoots[docName] = asObjectArray(rootRaw).compactMap(parseCourseItem)
                        } else {
                            // Legacy migration fallback
                            var legacyItems: [CourseItem] = []
                            for (folderName, val) in docDict where folderName != "root" {
                                let children = asObjectArray(val).compactMap(parseCourseItem)
                                if !children.isEmpty {
                                    legacyItems.append(CourseItem(
                                        id: "leg_\(docName)_\(folderName)",
                                        name: folderName,
                                        type: "folder",
                                        children: children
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
        let id = (obj["id"] as? String) ?? ((obj["id"] as? NSNumber)?.stringValue) ?? "item_\(abs(name.hashValue))"
        let type = (obj["type"] as? String) ?? "file"
        let childrenObjs = asObjectArray(obj["children"])
        let children = childrenObjs.isEmpty && obj["children"] == nil ? nil : childrenObjs.compactMap(parseCourseItem)
        return CourseItem(
            id: id,
            name: name,
            type: type,
            link: obj["link"] as? String,
            ts: asDouble(obj["ts"]),
            date: obj["date"] as? String,
            fullDate: asDouble(obj["fullDate"]),
            children: children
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

        var wtDict: [String: Any] = [
            "tasks": config.weeklyTasks.mapValues { list in
                list.map { t -> [String: Any] in
                    var m: [String: Any] = ["id": t.id, "text": t.text]
                    if let d = t.deadline { m["deadline"] = d }
                    if let l = t.link { m["link"] = l }
                    if let a = t.active { m["active"] = a }
                    if let cText = t.createdAtText { m["createdAt"] = cText }
                    else if let c = t.createdAt { m["createdAt"] = c }
                    return m
                }
            }
        ]
        if !config.weeklyTaskSections.isEmpty {
            wtDict["sections"] = config.weeklyTaskSections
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
            "weeklyTasks": wtDict,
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

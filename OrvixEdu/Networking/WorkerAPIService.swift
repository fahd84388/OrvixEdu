import Foundation

/// Client for all Cloudflare Worker API endpoints (`AppConfig.workerBaseURL`) and Cloudinary uploads.
final class WorkerAPIService {
    static let shared = WorkerAPIService()
    private let client = APIClient.shared
    private let base = AppConfig.workerBaseURL

    private init() {}

    // MARK: - App Version
    func checkAppVersion() async throws -> AppVersionResponse {
        var comps = URLComponents(url: base.appendingPathComponent("app-version"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "t", value: "\(Int(Date().timeIntervalSince1970))")]
        return try await client.requestJSON(url: comps.url!, timeout: 10)
    }

    // MARK: - Auth & OTP
    func sendOTP(email: String) async throws {
        let json = try await client.postJSONObject(url: base.appendingPathComponent("send-otp"), payload: ["email": email])
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Could not send verification code.")
        }
    }

    func verifyOTP(email: String, code: String) async throws {
        let json = try await client.postJSONObject(url: base.appendingPathComponent("verify-otp"), payload: ["email": email, "code": code])
        guard (json["verified"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Incorrect verification code.")
        }
    }

    func register(user: OrvixUser, password: String) async throws -> OrvixUser {
        var payload: [String: Any] = [
            "name": user.name,
            "username": user.username,
            "email": user.email,
            "phone": user.phone,
            "password": password,
            "gender": user.gender,
            "accountType": user.accountType,
            "department": user.department,
            "program": user.program,
            "year": user.year,
            "photo": user.photo,
            "verified": true,
            "scopeKey": user.scopeKey ?? AcademicScope.defaultScope.scopeKey,
            "registeredAt": user.registeredAt ?? (Date().timeIntervalSince1970 * 1000)
        ]
        if let scope = user.scope {
            payload["scope"] = [
                "department": scope.department,
                "program": scope.program ?? "",
                "year": scope.year,
                "term": scope.term
            ]
        }
        let json = try await client.postJSONObject(url: base.appendingPathComponent("auth/register"), payload: payload)
        if let rawUser = json["user"] as? [String: Any],
           let data = try? JSONSerialization.data(withJSONObject: rawUser),
           let decoded = try? JSONDecoder().decode(OrvixUser.self, from: data) {
            return decoded
        }
        return user
    }

    func login(email: String, password: String) async throws -> OrvixUser {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("auth/login"),
            payload: ["email": email, "password": password]
        )
        guard (json["ok"] as? Bool) == true, let rawUser = json["user"] as? [String: Any] else {
            throw APIError.serverError((json["error"] as? String) ?? "Invalid email or password.")
        }
        let data = try JSONSerialization.data(withJSONObject: rawUser)
        var user = try JSONDecoder().decode(OrvixUser.self, from: data)
        user.verified = true
        return user
    }

    func updateProfile(email: String, password: String, updates: [String: Any]) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("auth/update-profile"),
            payload: ["email": email, "password": password, "updates": updates]
        )
    }

    // MARK: - Push Notifications
    func registerPushToken(scopeKey: String, oldScopeKey: String? = nil, safeKey: String, token: String, newFilesEnabled: Bool) async throws {
        var payload: [String: Any] = [
            "scopeKey": scopeKey,
            "safeKey": safeKey,
            "token": token,
            "newFilesEnabled": newFilesEnabled
        ]
        if let oldScopeKey, !oldScopeKey.isEmpty {
            payload["oldScopeKey"] = oldScopeKey
        }
        _ = try await client.postJSONObject(url: base.appendingPathComponent("register-token"), payload: payload)
    }

    func updateNewFilesAlertToggle(scopeKey: String, safeKey: String, enabled: Bool) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("register-token"),
            payload: ["action": "set_new_files", "scopeKey": scopeKey, "safeKey": safeKey, "newFilesEnabled": enabled]
        )
    }

    func sendNotification(scopeKey: String, adminEmail: String, adminPassword: String, subject: String, title: String, body: String, data: [String: Any]) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("send-notification"),
            payload: [
                "scopeKey": scopeKey,
                "adminEmail": adminEmail,
                "adminPassword": adminPassword,
                "subject": subject,
                "title": title,
                "body": body,
                "data": data
            ]
        )
    }

    // MARK: - Polls
    func votePoll(scopeKey: String, pollId: String, optionIndex: Int) async throws -> ActivePoll? {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("vote-poll"),
            payload: ["scopeKey": scopeKey, "pollId": pollId, "optionIndex": optionIndex]
        )
        if let pollObj = json["activePoll"] as? [String: Any],
           let data = try? JSONSerialization.data(withJSONObject: pollObj) {
            return try? JSONDecoder().decode(ActivePoll.self, from: data)
        }
        return nil
    }

    // MARK: - Admin Mutations
    func saveAdminConfig(scopeKey: String, adminEmail: String, adminPassword: String, configDict: [String: Any]) async throws {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/config"),
            payload: [
                "scopeKey": scopeKey,
                "adminEmail": adminEmail,
                "adminPassword": adminPassword,
                "config": configDict
            ]
        )
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Failed to save configuration.")
        }
    }

    func uploadCourseFile(
        scopeKey: String,
        subject: String,
        doctor: String,
        folderPath: String,
        fileName: String,
        mimeType: String,
        fileData: Data,
        adminEmail: String,
        adminPassword: String
    ) async throws -> String {
        let fields: [String: String] = [
            "scopeKey": scopeKey,
            "subject": subject,
            "doctor": doctor,
            "folder_path": folderPath,
            "notify": "true",
            "adminEmail": adminEmail,
            "adminPassword": adminPassword
        ]
        let json = try await client.uploadMultipart(
            url: base.appendingPathComponent("upload-file"),
            fields: fields,
            fileField: "file",
            fileName: fileName,
            mimeType: mimeType,
            fileData: fileData
        )
        guard (json["success"] as? Bool) == true, let link = json["link"] as? String else {
            throw APIError.serverError((json["error"] as? String) ?? "Upload rejected.")
        }
        return link
    }

    func fetchAdminAudit(scopeKey: String, adminEmail: String, adminPassword: String) async throws -> [AdminAuditEntry] {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/audit"),
            payload: ["scopeKey": scopeKey, "adminEmail": adminEmail, "adminPassword": adminPassword, "action": "list"]
        )
        guard let rawEntries = json["entries"] as? [[String: Any]] else { return [] }
        return rawEntries.map { obj in
            AdminAuditEntry(
                id: (obj["id"] as? String) ?? UUID().uuidString,
                action: obj["action"] as? String,
                target: obj["target"] as? String,
                details: obj["details"] as? String,
                actor: obj["actor"] as? String,
                time: obj["time"] as? String,
                restored: obj["restored"] as? Bool,
                hasRestoreData: obj["restoreData"] != nil
            )
        }
    }

    func logAdminAudit(scopeKey: String, adminEmail: String, adminPassword: String, auditAction: String, target: String, details: String) async {
        _ = try? await client.postJSONObject(
            url: base.appendingPathComponent("admin/audit"),
            payload: [
                "scopeKey": scopeKey,
                "adminEmail": adminEmail,
                "adminPassword": adminPassword,
                "action": "log",
                "auditAction": auditAction,
                "target": target,
                "details": details
            ]
        )
    }

    func restoreAuditEntry(scopeKey: String, adminEmail: String, adminPassword: String, entryId: String) async throws {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/audit"),
            payload: [
                "scopeKey": scopeKey,
                "adminEmail": adminEmail,
                "adminPassword": adminPassword,
                "action": "restore",
                "entryId": entryId
            ]
        )
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Restore failed.")
        }
    }

    func fetchAdminUsersDirectory(scopeKey: String, adminEmail: String, adminPassword: String) async throws -> (totalCount: Int, scopes: [UsersDirectoryScopeGroup]) {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/users"),
            payload: ["scopeKey": scopeKey, "adminEmail": adminEmail, "adminPassword": adminPassword]
        )
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Failed to load users.")
        }
        let total = (json["totalCount"] as? Int) ?? 0
        let rawScopes = json["scopes"] as? [[String: Any]] ?? []
        let data = try JSONSerialization.data(withJSONObject: rawScopes)
        let scopes = try JSONDecoder().decode([UsersDirectoryScopeGroup].self, from: data)
        return (total, scopes)
    }

    func saveAdminPermissions(scopeKey: String, admins: [String], subjectAdmins: [String: [String]], adminEmail: String, adminPassword: String) async throws {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/permissions"),
            payload: [
                "scopeKey": scopeKey,
                "admins": admins,
                "subjectAdmins": subjectAdmins,
                "adminEmail": adminEmail,
                "adminPassword": adminPassword
            ]
        )
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Failed to update permissions.")
        }
    }

    func fetchWhatsAppAdminBindings(scopeKey: String, adminEmail: String, adminPassword: String) async throws -> [WhatsAppAdminBinding] {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("admin/wa-bindings"),
            payload: ["scopeKey": scopeKey, "adminEmail": adminEmail, "adminPassword": adminPassword]
        )
        let raw = json["admins"] as? [[String: Any]] ?? []
        let data = try JSONSerialization.data(withJSONObject: raw)
        return (try? JSONDecoder().decode([WhatsAppAdminBinding].self, from: data)) ?? []
    }

    func callAdminGrades(scopeKey: String, adminEmail: String, adminPassword: String, payload: [String: Any]) async throws -> [String: Any] {
        var body = payload
        body["scopeKey"] = scopeKey
        body["adminEmail"] = adminEmail
        body["adminPassword"] = adminPassword
        let json = try await client.postJSONObject(url: base.appendingPathComponent("admin/grades"), payload: body)
        guard (json["ok"] as? Bool) == true else {
            throw APIError.serverError((json["error"] as? String) ?? "Grade admin operation failed.")
        }
        return json
    }

    // MARK: - Community Chat
    func fetchChatConfig() async throws -> (cloudName: String, uploadPreset: String) {
        let (data, _) = try await client.requestData(url: base.appendingPathComponent("chat/config"))
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((json["cloudinaryCloudName"] as? String) ?? "", (json["cloudinaryUploadPreset"] as? String) ?? "")
    }

    func fetchChatGroups(scopeKey: String) async throws -> [ChatGroup] {
        var comps = URLComponents(url: base.appendingPathComponent("chat/groups"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "scopeKey", value: scopeKey)]
        let (data, _) = try await client.requestData(url: comps.url!)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let arr = json["groups"] as? [[String: Any]] ?? [["id": "general", "name": "General"]]
        let d = try JSONSerialization.data(withJSONObject: arr)
        return (try? JSONDecoder().decode([ChatGroup].self, from: d)) ?? [ChatGroup(id: "general", name: "General")]
    }

    func fetchChatGroupState(scopeKey: String, groupId: String) async throws -> (isLocked: Bool, membersInScope: Int) {
        var comps = URLComponents(url: base.appendingPathComponent("chat/group-state"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "scopeKey", value: scopeKey),
            URLQueryItem(name: "groupId", value: groupId)
        ]
        let (data, _) = try await client.requestData(url: comps.url!)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((json["isLocked"] as? Bool) ?? false, (json["membersInScope"] as? Int) ?? 0)
    }

    func fetchChatMessages(scopeKey: String, groupId: String, limit: Int = 80) async throws -> [ChatMessage] {
        var comps = URLComponents(url: base.appendingPathComponent("chat/messages"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "scopeKey", value: scopeKey),
            URLQueryItem(name: "groupId", value: groupId),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        let (data, _) = try await client.requestData(url: comps.url!)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let arr = json["messages"] as? [[String: Any]] ?? []
        let d = try JSONSerialization.data(withJSONObject: arr)
        return (try? JSONDecoder().decode([ChatMessage].self, from: d)) ?? []
    }

    func registerChatMember(scopeKey: String, name: String, phone: String, studentCode: String) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("chat/register"),
            payload: ["scopeKey": scopeKey, "name": name, "phone": phone, "studentCode": studentCode]
        )
    }

    func sendChatMessage(scopeKey: String, groupId: String, senderName: String, senderPhone: String, text: String, mediaURL: String) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("chat/messages"),
            payload: [
                "scopeKey": scopeKey,
                "groupId": groupId,
                "senderName": senderName,
                "senderPhone": senderPhone,
                "messageType": mediaURL.isEmpty ? "text" : "media",
                "messageText": text,
                "mediaUrl": mediaURL
            ]
        )
    }

    func reactToChatMessage(scopeKey: String, groupId: String, messageId: String, phone: String, reaction: String) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("chat/reactions"),
            payload: ["scopeKey": scopeKey, "groupId": groupId, "messageId": messageId, "phone": phone, "reaction": reaction]
        )
    }

    func markChatMessagesRead(scopeKey: String, groupId: String, phone: String, messageIds: [String]) async {
        _ = try? await client.postJSONObject(
            url: base.appendingPathComponent("chat/read"),
            payload: ["scopeKey": scopeKey, "groupId": groupId, "phone": phone, "messageIds": messageIds]
        )
    }

    func deleteChatMessage(scopeKey: String, groupId: String, messageId: String, phone: String) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("chat/messages/delete"),
            payload: ["scopeKey": scopeKey, "groupId": groupId, "messageId": messageId, "phone": phone]
        )
    }

    func setChatGroupLock(scopeKey: String, groupId: String, isLocked: Bool) async throws {
        _ = try await client.postJSONObject(
            url: base.appendingPathComponent("chat/group-lock"),
            payload: ["scopeKey": scopeKey, "groupId": groupId, "isLocked": isLocked]
        )
    }

    func fetchChatMembers(scopeKey: String, adminEmail: String, adminPassword: String) async throws -> [ChatMember] {
        var comps = URLComponents(url: base.appendingPathComponent("chat/members"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "scopeKey", value: scopeKey)]
        let (data, http) = try await client.requestData(
            url: comps.url!,
            headers: ["X-Admin-Email": adminEmail, "X-Admin-Password": adminPassword]
        )
        guard (200...299).contains(http.statusCode) else {
            throw APIError.httpError(http.statusCode, "Failed to load chat members")
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let arr = json["members"] as? [[String: Any]] ?? []
        let d = try JSONSerialization.data(withJSONObject: arr)
        return (try? JSONDecoder().decode([ChatMember].self, from: d)) ?? []
    }

    func uploadToCloudinary(cloudName: String, uploadPreset: String, fileData: Data, fileName: String, mimeType: String, isVideo: Bool) async throws -> String {
        guard !cloudName.isEmpty, !uploadPreset.isEmpty else {
            throw APIError.serverError("Cloudinary not configured")
        }
        let resourceType = isVideo ? "video" : "image"
        guard let url = URL(string: "https://api.cloudinary.com/v1_1/\(cloudName)/\(resourceType)/upload") else {
            throw APIError.invalidURL
        }
        let json = try await client.uploadMultipart(
            url: url,
            fields: ["upload_preset": uploadPreset],
            fileField: "file",
            fileName: fileName,
            mimeType: mimeType,
            fileData: fileData
        )
        guard let secureURL = json["secure_url"] as? String else {
            throw APIError.serverError("Cloudinary upload failed")
        }
        return secureURL
    }

    // MARK: - Shoubra AI & Voice Notes
    func sendAIChat(systemPrompt: String, messages: [[String: Any]]) async throws -> String {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("chat"),
            payload: ["system": systemPrompt, "messages": messages],
            timeout: 60
        )
        return (json["reply"] as? String) ?? "Sorry, something went wrong."
    }

    func transcribeAudio(fileData: Data, fileName: String, mimeType: String) async throws -> String {
        let json = try await client.uploadMultipart(
            url: base.appendingPathComponent("transcribe"),
            fields: [:],
            fileField: "file",
            fileName: fileName,
            mimeType: mimeType,
            fileData: fileData,
            timeout: 120
        )
        guard let text = json["text"] as? String else {
            throw APIError.serverError("Transcription failed")
        }
        return text
    }

    func summarizeTranscript(_ text: String) async throws -> String {
        let json = try await client.postJSONObject(
            url: base.appendingPathComponent("summarize"),
            payload: ["text": text],
            timeout: 60
        )
        guard let summary = json["summary"] as? String else {
            throw APIError.serverError("Summarization failed")
        }
        return summary
    }
}

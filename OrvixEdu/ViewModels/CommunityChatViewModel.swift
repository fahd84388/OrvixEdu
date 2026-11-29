import Foundation
import Combine

@MainActor
final class CommunityChatViewModel: ObservableObject {
    @Published var groups: [ChatGroup] = [ChatGroup(id: "general", name: "General")]
    @Published var selectedGroupId: String = "general"
    @Published var messages: [ChatMessage] = []
    @Published var isLocked: Bool = false
    @Published var membersInScope: Int = 0

    @Published var profileName: String = ""
    @Published var profilePhone: String = ""
    @Published var isJoined: Bool = false

    @Published var composerText: String = ""
    @Published var pendingMediaData: Data?
    @Published var pendingMediaName: String = ""
    @Published var pendingMediaMime: String = "image/jpeg"
    @Published var pendingIsVideo: Bool = false

    @Published var statusText: String = ""
    @Published var isSending: Bool = false

    private var cloudName: String = ""
    private var uploadPreset: String = ""
    private var pollTimer: Timer?

    func onOpen(appState: AppState) async {
        loadSavedProfile(appState: appState)
        async let cfgTask = try? WorkerAPIService.shared.fetchChatConfig()
        if let cfg = await cfgTask {
            cloudName = cfg.cloudName
            uploadPreset = cfg.uploadPreset
        }
        await loadGroups(appState: appState)
        await loadMessages(scopeKey: appState.scope.scopeKey)
        startPolling(scopeKey: appState.scope.scopeKey)
    }

    func onClose() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func loadSavedProfile(appState: AppState) {
        let key = appState.scopedKey("chat_profile")
        if let data = UserDefaults.standard.data(forKey: key),
           let prof = try? JSONDecoder().decode(ChatProfile.self, from: data) {
            profileName = prof.name
            profilePhone = prof.phone
            isJoined = !prof.name.isEmpty && !prof.phone.isEmpty
        } else if let user = appState.user {
            profileName = user.name
            profilePhone = user.phone
            isJoined = false
        } else {
            isJoined = false
        }
    }

    func register(appState: AppState) async {
        let n = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = profilePhone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !p.isEmpty else {
            statusText = "Enter name and phone"
            return
        }
        let studentCode = UserDefaults.standard.string(forKey: appState.scopedKey("gt_student_code")) ?? ""
        do {
            try await WorkerAPIService.shared.registerChatMember(scopeKey: appState.scope.scopeKey, name: n, phone: p, studentCode: studentCode)
            if let data = try? JSONEncoder().encode(ChatProfile(name: n, phone: p)) {
                UserDefaults.standard.set(data, forKey: appState.scopedKey("chat_profile"))
            }
            isJoined = true
            statusText = "Joined successfully"
            HapticService.notify(.success)
            await loadMessages(scopeKey: appState.scope.scopeKey)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func loadGroups(appState: AppState) async {
        do {
            var loaded = try await WorkerAPIService.shared.fetchChatGroups(scopeKey: appState.scope.scopeKey)
            if let allowed = appState.allowedAdminSubjects, let firstSub = allowed.first {
                loaded = loaded.filter { $0.id == "general" || $0.id == "subject::\(firstSub)" }
            }
            groups = loaded
        } catch {
            // Keep existing groups
        }
    }

    func selectGroup(_ groupId: String, scopeKey: String) async {
        selectedGroupId = groupId
        await loadMessages(scopeKey: scopeKey)
    }

    func loadMessages(scopeKey: String) async {
        do {
            async let msgsTask = WorkerAPIService.shared.fetchChatMessages(scopeKey: scopeKey, groupId: selectedGroupId)
            async let stateTask = WorkerAPIService.shared.fetchChatGroupState(scopeKey: scopeKey, groupId: selectedGroupId)
            let (msgs, st) = try await (msgsTask, stateTask)
            messages = msgs
            isLocked = st.isLocked
            membersInScope = st.membersInScope
            if isJoined, !msgs.isEmpty {
                await WorkerAPIService.shared.markChatMessagesRead(
                    scopeKey: scopeKey,
                    groupId: selectedGroupId,
                    phone: profilePhone,
                    messageIds: msgs.map(\.id)
                )
            }
        } catch {
            // Ignore transient poll errors
        }
    }

    func sendMessage(scopeKey: String) async {
        guard isJoined else {
            statusText = "Join chat first"
            return
        }
        let text = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || pendingMediaData != nil else { return }

        isSending = true
        defer { isSending = false }

        var mediaURL = ""
        if let mediaData = pendingMediaData {
            do {
                statusText = "Uploading media..."
                mediaURL = try await WorkerAPIService.shared.uploadToCloudinary(
                    cloudName: cloudName,
                    uploadPreset: uploadPreset,
                    fileData: mediaData,
                    fileName: pendingMediaName,
                    mimeType: pendingMediaMime,
                    isVideo: pendingIsVideo
                )
            } catch {
                statusText = "Upload failed: \(error.localizedDescription)"
                return
            }
        }

        do {
            try await WorkerAPIService.shared.sendChatMessage(
                scopeKey: scopeKey,
                groupId: selectedGroupId,
                senderName: profileName,
                senderPhone: profilePhone,
                text: text,
                mediaURL: mediaURL
            )
            composerText = ""
            pendingMediaData = nil
            pendingMediaName = ""
            statusText = ""
            HapticService.impact(.light)
            await loadMessages(scopeKey: scopeKey)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func react(messageId: String, emoji: String, scopeKey: String) async {
        guard isJoined else { return }
        try? await WorkerAPIService.shared.reactToChatMessage(scopeKey: scopeKey, groupId: selectedGroupId, messageId: messageId, phone: profilePhone, reaction: emoji)
        await loadMessages(scopeKey: scopeKey)
    }

    func deleteMessage(id: String, scopeKey: String) async {
        guard isJoined else { return }
        do {
            try await WorkerAPIService.shared.deleteChatMessage(scopeKey: scopeKey, groupId: selectedGroupId, messageId: id, phone: profilePhone)
            await loadMessages(scopeKey: scopeKey)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func toggleLock(appState: AppState) async {
        guard appState.hasAdminAccess else {
            statusText = "Only admin/owner can lock groups"
            return
        }
        do {
            try await WorkerAPIService.shared.setChatGroupLock(scopeKey: appState.scope.scopeKey, groupId: selectedGroupId, isLocked: !isLocked)
            await loadMessages(scopeKey: appState.scope.scopeKey)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func isMuted(appState: AppState) -> Bool {
        UserDefaults.standard.bool(forKey: appState.scopedKey("chat_ui_mute_\(selectedGroupId)"))
    }

    func toggleMute(appState: AppState) {
        let key = appState.scopedKey("chat_ui_mute_\(selectedGroupId)")
        UserDefaults.standard.set(!isMuted(appState: appState), forKey: key)
        objectWillChange.send()
    }

    func isPinned(appState: AppState) -> Bool {
        UserDefaults.standard.bool(forKey: appState.scopedKey("chat_ui_pin_\(selectedGroupId)"))
    }

    func togglePin(appState: AppState) {
        let key = appState.scopedKey("chat_ui_pin_\(selectedGroupId)")
        UserDefaults.standard.set(!isPinned(appState: appState), forKey: key)
        objectWillChange.send()
    }

    private func startPolling(scopeKey: String) {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: AppConfig.chatPollIntervalSeconds, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if NetworkMonitor.shared.isConnected {
                    await self.loadMessages(scopeKey: scopeKey)
                }
            }
        }
    }
}

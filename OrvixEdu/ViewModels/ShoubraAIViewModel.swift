import Foundation
import Combine

@MainActor
final class ShoubraAIViewModel: ObservableObject {
    @Published var conversations: [AIConversation] = []
    @Published var currentConversationId: String?
    @Published var inputText: String = ""
    @Published var attachments: [AIMessageAttachment] = []
    @Published var aiLanguage: AppLanguage = .arabic
    @Published var isTyping: Bool = false

    private var storageKey: String = "shoubraAI_chats__default"

    var currentConversation: AIConversation? {
        conversations.first { $0.id == currentConversationId }
    }

    func configure(scopeKey: String, identityKey: String) {
        storageKey = "shoubraAI_chats__\(scopeKey)__\(identityKey)"
        loadConversations()
        if currentConversationId == nil {
            if let first = conversations.first {
                currentConversationId = first.id
            } else {
                createNewChat()
            }
        }
    }

    func loadConversations() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([AIConversation].self, from: data) else {
            conversations = []
            return
        }
        conversations = decoded
    }

    private func saveConversations() {
        if let data = try? JSONEncoder().encode(conversations) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func createNewChat() {
        let conv = AIConversation(id: "chat_\(Int(Date().timeIntervalSince1970 * 1000))", title: "New Chat", messages: [], ts: Date().timeIntervalSince1970)
        conversations.insert(conv, at: 0)
        currentConversationId = conv.id
        saveConversations()
    }

    func deleteConversation(id: String) {
        conversations.removeAll { $0.id == id }
        if currentConversationId == id {
            currentConversationId = conversations.first?.id
            if currentConversationId == nil { createNewChat() }
        }
        saveConversations()
    }

    func clearAllConversations() {
        conversations = []
        currentConversationId = nil
        createNewChat()
    }

    func addAttachment(name: String, mimeType: String, data: Data) {
        let b64 = data.base64EncodedString()
        attachments.append(AIMessageAttachment(name: name, mimeType: mimeType, base64Data: b64))
    }

    func removeAttachment(id: String) {
        attachments.removeAll { $0.id == id }
    }

    func send(promptOverride: String? = nil, appState: AppState) async {
        let text = (promptOverride ?? inputText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!text.isEmpty || !attachments.isEmpty), !isTyping else { return }

        if promptOverride == nil { inputText = "" }
        if currentConversation == nil { createNewChat() }
        guard let idx = conversations.firstIndex(where: { $0.id == currentConversationId }) else { return }

        let currentAttachments = attachments
        attachments = []

        let userMsg = AIChatMessage(
            role: "user",
            text: text,
            attachmentNames: currentAttachments.map { ($0.mimeType.contains("image") ? "🖼️ " : "📄 ") + $0.name }
        )
        conversations[idx].messages.append(userMsg)
        if conversations[idx].title == "New Chat", !text.isEmpty {
            conversations[idx].title = String(text.prefix(40))
        }
        saveConversations()

        isTyping = true
        defer { isTyping = false }

        let subjects = Array(appState.config.database.keys)
        var sys = "You are ORVIX AI, a helpful academic assistant for \(appState.scope.displayBotName) students at Shoubra Faculty of Engineering. "
        if !subjects.isEmpty { sys += "Available subjects: \(subjects.joined(separator: ", ")). " }
        if !appState.config.recentUpdates.isEmpty {
            let updates = appState.config.recentUpdates.prefix(3).map { "\($0.doctor) (\($0.subject)): \($0.message)" }.joined(separator: " | ")
            sys += "Recent notifications: \(updates). "
        }
        if aiLanguage == .arabic { sys += "Please respond in Arabic. " }
        sys += "Format your answers using simple Markdown suited for a mobile chat bubble. Never use LaTeX syntax — write equations as plain readable text."

        var history: [[String: Any]] = conversations[idx].messages.dropLast().suffix(9).map { m in
            ["role": m.role == "user" ? "user" : "assistant", "content": m.text]
        }

        if currentAttachments.isEmpty {
            history.append(["role": "user", "content": text])
        } else {
            var parts: [[String: Any]] = []
            for att in currentAttachments {
                if att.mimeType.contains("image") {
                    parts.append(["type": "image", "source": ["type": "base64", "media_type": att.mimeType, "data": att.base64Data]])
                } else {
                    parts.append(["type": "document", "source": ["type": "base64", "media_type": "application/pdf", "data": att.base64Data]])
                }
            }
            if !text.isEmpty {
                parts.append(["type": "text", "text": text])
            }
            history.append(["role": "user", "content": parts])
        }

        do {
            let reply = try await WorkerAPIService.shared.sendAIChat(systemPrompt: sys, messages: history)
            conversations[idx].messages.append(AIChatMessage(role: "assistant", text: reply))
            HapticService.impact(.light)
        } catch {
            conversations[idx].messages.append(AIChatMessage(role: "assistant", text: "Connection error: \(error.localizedDescription)"))
        }
        saveConversations()
    }
}

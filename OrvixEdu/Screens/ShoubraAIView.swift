import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

struct ShoubraAIView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = ShoubraAIViewModel()

    @State private var showHistorySheet = false
    @State private var showPhotoPicker = false
    @State private var showPDFPicker = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            if let conv = vm.currentConversation, !conv.messages.isEmpty {
                                LazyVStack(spacing: 12) {
                                    ForEach(conv.messages) { msg in
                                        messageBubble(msg)
                                            .id(msg.id)
                                    }
                                    if vm.isTyping {
                                        HStack {
                                            ProgressView().padding(12)
                                            Spacer()
                                        }
                                        .id("typing")
                                    }
                                }
                                .padding(14)
                            } else {
                                welcomeSection
                            }
                        }
                        .onChange(of: vm.currentConversation?.messages.count ?? 0) { _, _ in
                            if let lastId = vm.currentConversation?.messages.last?.id {
                                withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                            }
                        }
                    }

                    if !(vm.currentConversation?.messages.isEmpty ?? true) {
                        suggestionsBar
                    }

                    if !vm.attachments.isEmpty {
                        attachmentsPreviewBar
                    }

                    composerBar
                }
            }
            .navigationTitle("Shoubra AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showHistorySheet = true
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button("العربية") { vm.aiLanguage = .arabic }
                        Button("English") { vm.aiLanguage = .english }
                    } label: {
                        Text(vm.aiLanguage == .arabic ? "AR" : "EN")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(theme.accent.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    Button {
                        vm.createNewChat()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $pickedPhoto, matching: .images)
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        vm.addAttachment(name: "image_\(Int(Date().timeIntervalSince1970)).jpg", mimeType: "image/jpeg", data: data)
                    }
                }
            }
            .fileImporter(isPresented: $showPDFPicker, allowedContentTypes: [.pdf]) { result in
                if case .success(let url) = result {
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        vm.addAttachment(name: url.lastPathComponent, mimeType: "application/pdf", data: data)
                    }
                }
            }
            .sheet(isPresented: $showHistorySheet) {
                NavigationStack {
                    List {
                        ForEach(vm.conversations) { conv in
                            Button {
                                vm.currentConversationId = conv.id
                                showHistorySheet = false
                            } label: {
                                HStack {
                                    Image(systemName: "bubble.left")
                                    Text(conv.title)
                                        .lineLimit(1)
                                    Spacer()
                                    if conv.id == vm.currentConversationId {
                                        Image(systemName: "checkmark").foregroundStyle(theme.accent)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                vm.deleteConversation(id: vm.conversations[idx].id)
                            }
                        }
                    }
                    .navigationTitle("AI Chats")
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Clear All", role: .destructive) { vm.clearAllConversations() }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(appState.t("close")) { showHistorySheet = false }
                        }
                    }
                }
            }
            .onAppear {
                let idKey = appState.user?.safeUsernameKey ?? "guest"
                vm.configure(scopeKey: appState.scope.scopeKey, identityKey: idKey)
            }
            .onChange(of: appState.scope.scopeKey) { _, newKey in
                let idKey = appState.user?.safeUsernameKey ?? "guest"
                vm.configure(scopeKey: newKey, identityKey: idKey)
            }
        }
    }

    private var welcomeSection: some View {
        let subjects = Array(appState.config.database.keys.sorted().prefix(3))
        return VStack(spacing: 16) {
            Spacer().frame(height: 24)
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundStyle(theme.accent)
            Text("ORVIX AI")
                .font(.title2.weight(.heavy))
                .foregroundStyle(theme.textPrimary)
            Text(appState.language == .arabic ? "اسألني عن أي مادة أو ارفع صورة أو PDF للشرح والتحليل" : "Ask me anything about your subjects, or attach images & PDFs to analyze")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                if subjects.isEmpty {
                    quickCard(icon: "📘", title: "Summarize Topic", prompt: "Summarize a key topic from my current subjects")
                    quickCard(icon: "🧮", title: "Solve Problem", prompt: "Help me solve an engineering problem step by step")
                } else {
                    ForEach(subjects, id: \.self) { sub in
                        quickCard(icon: "📘", title: sub, prompt: "Explain \(sub) basics")
                    }
                }
                quickCard(icon: "🔔", title: "Notifications", prompt: "What are the latest notifications from doctors?")
            }
            .padding(.horizontal, 14)
        }
    }

    private func quickCard(icon: String, title: String, prompt: String) -> some View {
        Button {
            Task { await vm.send(promptOverride: prompt, appState: appState) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(icon).font(.title3)
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
        }
    }

    private func messageBubble(_ msg: AIChatMessage) -> some View {
        let isUser = msg.role == "user"
        return HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                if !msg.attachmentNames.isEmpty {
                    Text(msg.attachmentNames.joined(separator: " • "))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isUser ? Color.white.opacity(0.85) : theme.accent)
                }
                Text(LocalizedStringKey(msg.text))
                    .font(.subheadline)
                    .foregroundStyle(isUser ? .white : theme.textPrimary)
                    .textSelection(.enabled)

                if !isUser {
                    Button {
                        UIPasteboard.general.string = msg.text
                        HapticService.notify(.success)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
            }
            .padding(12)
            .background(isUser ? theme.accent : theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isUser ? Color.clear : theme.border))
            if !isUser { Spacer(minLength: 40) }
        }
    }

    private var suggestionsBar: some View {
        let sugs = vm.aiLanguage == .arabic
            ? ["اشرح أكتر", "مثال محلول", "ملخص سريع"]
            : ["Explain more", "Solved example", "Summarize"]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sugs, id: \.self) { s in
                    Button(s) {
                        Task { await vm.send(promptOverride: s, appState: appState) }
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(theme.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(theme.border))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
    }

    private var attachmentsPreviewBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.attachments) { att in
                    HStack(spacing: 6) {
                        Text(att.name).font(.caption).lineLimit(1)
                        Button {
                            vm.removeAttachment(id: att.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(theme.accent.opacity(0.16))
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
        }
    }

    private var composerBar: some View {
        HStack(spacing: 8) {
            Menu {
                Button { showPhotoPicker = true } label: { Label("Photo", systemImage: "photo") }
                Button { showPDFPicker = true } label: { Label("PDF Document", systemImage: "doc.richtext") }
            } label: {
                Image(systemName: "paperclip.circle.fill")
                    .font(.title2)
                    .foregroundStyle(theme.accent)
            }

            TextField(vm.aiLanguage == .arabic ? "اسأل عن أي حاجة..." : "Ask anything...", text: $vm.inputText, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(theme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 18))

            Button {
                Task { await vm.send(appState: appState) }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title)
                    .foregroundStyle(theme.accent)
            }
            .disabled(vm.isTyping)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.surface)
        .overlay(Divider(), alignment: .top)
    }
}
